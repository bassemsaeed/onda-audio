package com.onda.onda.engine

import android.util.Log
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.channel.ChannelInfo
import org.schabi.newpipe.extractor.channel.ChannelInfoItem
import org.schabi.newpipe.extractor.channel.tabs.ChannelTabInfo
import org.schabi.newpipe.extractor.linkhandler.ListLinkHandler
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.playlist.PlaylistInfo
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory
import org.schabi.newpipe.extractor.stream.AudioStream
import org.schabi.newpipe.extractor.stream.AudioTrackType
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.abs

/**
 * Native Kotlin YouTube search (videos & channels), channel videos browser,
 * live discovery feed, coalesced StreamInfo TTL cache, size-matched thumbnails,
 * and smart M4A/Opus stream ranking with multi-stream fallback candidates.
 */
class YoutubeExtractorEngine {

    private data class CachedStreamInfo(
        val info: StreamInfo,
        val fetchedAtMs: Long,
    )

    private val inFlight = ConcurrentHashMap<String, CompletableDeferred<StreamInfo>>()
    private val streamInfoCache = object : LinkedHashMap<String, CachedStreamInfo>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, CachedStreamInfo>?): Boolean {
            return size > MAX_CACHE_ENTRIES
        }
    }

    init {
        ensureInitialized()
    }

    /** Coalesces concurrent requests for the same videoId so Playback + Subtitles share 1 HTTP fetch! */
    suspend fun getOrFetchStreamInfo(
        videoUrlOrId: String,
        forceRefresh: Boolean = false,
    ): StreamInfo = withContext(Dispatchers.IO) {
        val fullUrl = if (videoUrlOrId.startsWith("http")) {
            videoUrlOrId
        } else {
            "https://www.youtube.com/watch?v=$videoUrlOrId"
        }
        val key = extractVideoId(fullUrl)
        val now = System.currentTimeMillis()

        if (!forceRefresh) {
            synchronized(streamInfoCache) {
                val cached = streamInfoCache[key]
                if (cached != null && now - cached.fetchedAtMs < STREAM_CACHE_TTL_MS) {
                    return@withContext cached.info
                }
            }
            val existing = inFlight[key]
            if (existing != null) {
                return@withContext existing.await()
            }
        }

        val deferred = CompletableDeferred<StreamInfo>()
        val raceWinner = inFlight.putIfAbsent(key, deferred)
        if (!forceRefresh && raceWinner != null) {
            return@withContext raceWinner.await()
        }

        try {
            val info = StreamInfo.getInfo(ServiceList.YouTube, fullUrl)
            synchronized(streamInfoCache) {
                streamInfoCache[key] = CachedStreamInfo(info, System.currentTimeMillis())
            }
            deferred.complete(info)
            info
        } catch (e: Exception) {
            Log.e(TAG, "StreamInfo extraction failed for $videoUrlOrId", e)
            deferred.completeExceptionally(e)
            throw e
        } finally {
            inFlight.remove(key, deferred)
        }
    }

    suspend fun searchVideos(
        query: String,
        contentTypeHint: String? = null,
    ): List<Map<String, Any?>> = withContext(Dispatchers.IO) {
        val sanitizedQuery = query.trim()
        if (sanitizedQuery.isEmpty()) return@withContext emptyList()

        val youtube = ServiceList.YouTube
        val searchExtractor = youtube.getSearchExtractor(
            sanitizedQuery,
            listOf(YoutubeSearchQueryHandlerFactory.VIDEOS),
            "",
        )
        searchExtractor.fetchPage()

        val items = searchExtractor.initialPage.items
            .filterIsInstance<StreamInfoItem>()
            .take(30)

        items.map { item -> mapStreamItem(item, contentTypeHint) }
    }

    suspend fun searchChannels(
        query: String,
    ): List<Map<String, Any?>> = withContext(Dispatchers.IO) {
        val sanitizedQuery = query.trim()
        if (sanitizedQuery.isEmpty()) return@withContext emptyList()

        val youtube = ServiceList.YouTube
        val searchExtractor = youtube.getSearchExtractor(
            sanitizedQuery,
            listOf(YoutubeSearchQueryHandlerFactory.CHANNELS),
            "",
        )
        searchExtractor.fetchPage()

        searchExtractor.initialPage.items
            .filterIsInstance<ChannelInfoItem>()
            .take(25)
            .map { ch ->
                mapOf(
                    "id" to (ch.url ?: ch.name ?: ""),
                    "url" to (ch.url ?: ""),
                    "name" to (ch.name ?: "Channel"),
                    "avatarUrl" to pickThumbnailByTarget(ch.thumbnails, targetWidth = 176),
                    "subscriberCount" to ch.subscriberCount,
                    "description" to (ch.description ?: ""),
                    "verified" to ch.isVerified,
                )
            }
    }

    suspend fun fetchChannelVideos(
        channelUrl: String,
    ): Map<String, Any?> = withContext(Dispatchers.IO) {
        val info = ChannelInfo.getInfo(ServiceList.YouTube, channelUrl)

        val videoTab: ListLinkHandler? = info.tabs.firstOrNull { tab ->
            val types = tab.contentFilters
            types.any { it.equals("videos", ignoreCase = true) }
        } ?: info.tabs.firstOrNull()

        val videos = mutableListOf<Map<String, Any?>>()
        if (videoTab != null) {
            try {
                val tabInfo = ChannelTabInfo.getInfo(ServiceList.YouTube, videoTab)
                tabInfo.relatedItems
                    .filterIsInstance<StreamInfoItem>()
                    .take(40)
                    .forEach { item ->
                        videos.add(mapStreamItem(item, null))
                    }
            } catch (e: Exception) {
                Log.w(TAG, "Channel tab fetch failed for $channelUrl", e)
            }
        }

        mapOf(
            "url" to (info.url ?: channelUrl),
            "name" to (info.name ?: "Channel"),
            "avatarUrl" to pickThumbnailByTarget(info.avatars, targetWidth = 240),
            "bannerUrl" to pickThumbnailByTarget(info.banners, targetWidth = 960),
            "subscriberCount" to info.subscriberCount,
            "description" to (info.description ?: ""),
            "verified" to info.isVerified,
            "videos" to videos,
        )
    }

    suspend fun fetchLiveDiscovery(
        contentTypeHint: String? = null,
    ): List<Map<String, Any?>> = withContext(Dispatchers.IO) {
        val query = when (contentTypeHint) {
            "lecture" -> "university lecture full course"
            "podcast" -> "podcast full episode interview"
            "video" -> "documentary science engineering"
            "fun" -> "comedy standup music live session"
            else -> null
        }

        if (query != null) {
            return@withContext searchVideos(query, contentTypeHint)
        }

        try {
            val kiosk = ServiceList.YouTube.kioskList.defaultKioskExtractor
            kiosk.fetchPage()
            val items = kiosk.initialPage.items
                .filterIsInstance<StreamInfoItem>()
                .take(30)
            if (items.isNotEmpty()) {
                return@withContext items.map { item -> mapStreamItem(item, null) }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Kiosk unavailable, falling back to live YouTube search", e)
        }

        searchVideos("trending podcast music lecture 2026", null)
    }

    suspend fun fetchVideoItem(videoUrlOrId: String): Map<String, Any?> =
        withContext(Dispatchers.IO) {
            val info = getOrFetchStreamInfo(videoUrlOrId)
            val videoId = info.id?.takeIf { it.isNotBlank() } ?: extractVideoId(videoUrlOrId)
            val durationSeconds = info.duration.coerceAtLeast(0L)
            val inferredType = inferContentType(
                title = info.name ?: "",
                channel = info.uploaderName ?: "",
                durationSeconds = durationSeconds,
                hint = null,
            )
            val targetThumb = if (OndaDataSaverConfig.dataSaverEnabled) 480 else 720
            val thumb = pickThumbnailByTarget(info.thumbnails, targetWidth = targetThumb)
                .ifEmpty {
                    "https://i.ytimg.com/vi/$videoId/${if (OndaDataSaverConfig.dataSaverEnabled) "mqdefault" else "hqdefault"}.jpg"
                }
            mapOf(
                "id" to videoId,
                "url" to (info.url ?: "https://www.youtube.com/watch?v=$videoId"),
                "title" to (info.name ?: "YouTube Audio"),
                "channel" to (info.uploaderName ?: "YouTube"),
                "durationSeconds" to durationSeconds.toInt(),
                "thumbnailUrl" to thumb,
                "viewCount" to info.viewCount,
                "publishedText" to (info.textualUploadDate ?: ""),
                "isLive" to (info.streamType.name.contains("LIVE", ignoreCase = true)),
                "contentType" to inferredType,
            )
        }

    suspend fun importPlaylist(urlOrId: String): Map<String, Any?> =
        withContext(Dispatchers.IO) {
            val raw = urlOrId.trim()
            val listId = extractPlaylistId(raw)
                ?: throw IllegalArgumentException("Invalid YouTube playlist URL or ID")
            if (listId.startsWith("RD")) {
                throw IllegalArgumentException("Endless YouTube Mixes cannot be imported. Use a regular playlist URL.")
            }
            val canonicalUrl = "https://www.youtube.com/playlist?list=$listId"
            val info = PlaylistInfo.getInfo(ServiceList.YouTube, canonicalUrl)

            val seenIds = HashSet<String>()
            val items = mutableListOf<Map<String, Any?>>()
            fun addPage(pageItems: List<StreamInfoItem>) {
                for (streamItem in pageItems) {
                    if (items.size >= MAX_PLAYLIST_ITEMS) break
                    val vid = extractVideoId(streamItem.url)
                    if (vid.isBlank() || !seenIds.add(vid)) continue
                    items.add(mapStreamItem(streamItem, null))
                }
            }

            addPage(info.relatedItems.filterIsInstance<StreamInfoItem>())

            var nextPage = info.nextPage
            var pagesFetched = 0
            while (nextPage != null && pagesFetched < MAX_PLAYLIST_EXTRA_PAGES && items.size < MAX_PLAYLIST_ITEMS) {
                pagesFetched++
                val more = runCatching {
                    PlaylistInfo.getMoreItems(ServiceList.YouTube, canonicalUrl, nextPage)
                }.getOrNull() ?: break
                addPage(more.items.filterIsInstance<StreamInfoItem>())
                nextPage = more.nextPage
            }

            if (items.isEmpty()) {
                throw IllegalStateException("Playlist is empty, private, or unavailable")
            }

            mapOf(
                "name" to (info.name?.takeIf { it.isNotBlank() } ?: "Imported Playlist"),
                "url" to canonicalUrl,
                "uploaderName" to (info.uploaderName ?: ""),
                "itemCount" to items.size,
                "items" to items,
            )
        }

    suspend fun resolveStreams(videoUrlOrId: String): Map<String, Any?> =
        withContext(Dispatchers.IO) {
            val info = getOrFetchStreamInfo(videoUrlOrId)
            val inferredType = inferContentType(
                title = info.name ?: "",
                channel = info.uploaderName ?: "",
                durationSeconds = info.duration.coerceAtLeast(0L),
                hint = null,
            )
            val durationSec = info.duration.coerceAtLeast(0L)
            val isVoiceHeavy = inferredType == "lecture" || inferredType == "podcast"
            val isLongVideo = durationSec >= 900L // >= 15 min: prefer M4A hardware decode + fast sidx seeking
            val saveData = OndaDataSaverConfig.dataSaverEnabled
            val videoLang = info.languageInfo?.language?.lowercase(Locale.US)

            val rawAudio = info.audioStreams.filter { !it.content.isNullOrBlank() }
            val sortedAudio = sortAudioStreams(
                raw = rawAudio,
                saveData = saveData,
                isVoiceHeavy = isVoiceHeavy,
                preferM4a = isLongVideo,
                videoLang = videoLang,
            )

            val bestPriority = sortedAudio.firstOrNull()
                ?.let { audioTrackPriority(it, videoLang) }
                ?: Int.MAX_VALUE
            val primaryPool = sortedAudio.filter { audioTrackPriority(it, videoLang) == bestPriority }
            val downloadPool = if (primaryPool.isNotEmpty()) primaryPool else sortedAudio

            val audioTracks = buildAudioTrackOptions(
                sorted = sortedAudio,
                videoLang = videoLang,
                saveData = saveData,
                isVoiceHeavy = isVoiceHeavy,
                preferM4a = isLongVideo,
            )

            val audioStreams = downloadPool.map { stream ->
                val suffix = stream.format?.suffix ?: "m4a"
                val mime = stream.format?.mimeType ?: if (suffix == "webm") "audio/webm" else "audio/mp4"
                mapOf(
                    "url" to stream.content,
                    "bitrateKbps" to stream.averageBitrate,
                    "format" to suffix,
                    "mimeType" to mime,
                    "trackKey" to buildTrackKey(stream),
                    "trackLabel" to buildTrackLabel(stream),
                    "isOriginal" to (audioTrackPriority(stream, videoLang) <= 2),
                    "qualityLabel" to "${stream.averageBitrate} kbps ${suffix.uppercase(Locale.US)}",
                    "estimatedBytes" to estimateBytes(
                        durationSeconds = durationSec,
                        bitrateKbps = stream.averageBitrate.coerceAtLeast(48),
                    ),
                )
            }

            val videoStreams = buildVideoDownloadOptions(
                info = info,
                audioPool = downloadPool,
                durationSec = durationSec,
            )

            val videoPlaybackOptions = buildVideoPlaybackOptions(info)

            // Build fallback list strictly from the same original-track pool FIRST so we never
            // accidentally fall back into an auto-dubbed Arabic/foreign track!
            val candidates = mutableListOf<Map<String, String>>()
            fun addCandidate(url: String?, mime: String) {
                if (!url.isNullOrBlank() && candidates.none { it["url"] == url }) {
                    candidates.add(mapOf("url" to url, "mimeType" to mime))
                }
            }
            downloadPool.firstOrNull()?.let { s ->
                addCandidate(s.content, s.format?.mimeType ?: "audio/mp4")
            }
            val firstIsM4a = downloadPool.firstOrNull()?.let(::isM4aStream) ?: false
            downloadPool.firstOrNull { isM4aStream(it) != firstIsM4a }?.let { s ->
                addCandidate(s.content, s.format?.mimeType ?: if (firstIsM4a) "audio/webm" else "audio/mp4")
            }
            // Only add HLS/DASH/muxed if we don't have two original progressive streams, or as last-resort recovery.
            addCandidate(info.hlsUrl, "application/x-mpegURL")
            addCandidate(info.dashMpdUrl, "application/dash+xml")
            videoStreams.lastOrNull { (it["needsMux"] as? Boolean) != true }?.let { v ->
                addCandidate(v["url"] as? String, (v["mimeType"] as? String) ?: "video/mp4")
            }

            if (candidates.isEmpty()) {
                throw IllegalStateException("No playable audio stream found for this video")
            }

            val chapters = extractChapters(info, durationSec.toInt())
            val best = candidates.first()
            val bestTrackKey = downloadPool.firstOrNull()?.let(::buildTrackKey) ?: "orig"

            mapOf(
                "id" to info.id,
                "title" to info.name,
                "channel" to info.uploaderName,
                "durationSeconds" to durationSec.toInt(),
                "bestAudioUrl" to best["url"].orEmpty(),
                "bestAudioMimeType" to best["mimeType"].orEmpty(),
                "bestAudioTrackKey" to bestTrackKey,
                "fallbackStreams" to candidates.drop(1),
                "audioStreams" to audioStreams,
                "audioTracks" to audioTracks,
                "videoStreams" to videoStreams,
                "videoPlaybackOptions" to videoPlaybackOptions,
                "chapters" to chapters,
            )
        }

    /** Force-refreshes signed YouTube URLs on HTTP 403/410 during downloads. */
    suspend fun refreshDownloadUrls(
        videoId: String,
        format: String,
        resolution: String? = null,
        bitrateKbps: Int = 0,
    ): Map<String, String>? = withContext(Dispatchers.IO) {
        if (videoId.isBlank()) return@withContext null
        val info = getOrFetchStreamInfo(videoId, forceRefresh = true)
        val durationSec = info.duration.coerceAtLeast(0L)
        val videoLang = info.languageInfo?.language?.lowercase(Locale.US)
        val rawAudio = info.audioStreams.filter { !it.content.isNullOrBlank() }
        val sortedAudio = sortAudioStreams(
            raw = rawAudio,
            saveData = OndaDataSaverConfig.dataSaverEnabled,
            isVoiceHeavy = false,
            preferM4a = true,
            videoLang = videoLang,
        )
        val bestPriority = sortedAudio.firstOrNull()?.let { audioTrackPriority(it, videoLang) } ?: Int.MAX_VALUE
        val originalAudioPool = sortedAudio.filter { audioTrackPriority(it, videoLang) == bestPriority }
            .ifEmpty { sortedAudio }

        if (format.equals("video", ignoreCase = true)) {
            val options = buildVideoDownloadOptions(info, originalAudioPool, durationSec)
            val targetH = parseResolutionHeight(resolution)
            val match = if (targetH > 0) {
                options.minByOrNull { abs(parseResolutionHeight(it["resolution"] as? String) - targetH) }
            } else {
                options.firstOrNull()
            } ?: return@withContext null
            return@withContext mapOf(
                "url" to (match["url"] as? String).orEmpty(),
                "muxAudioUrl" to (match["muxAudioUrl"] as? String).orEmpty(),
                "muxAudioMimeType" to (match["muxAudioMimeType"] as? String).orEmpty(),
            ).takeIf { it["url"]!!.isNotEmpty() }
        }

        val audioMatch = if (bitrateKbps > 0) {
            originalAudioPool.minByOrNull { abs(it.averageBitrate - bitrateKbps) }
        } else {
            originalAudioPool.firstOrNull()
        } ?: return@withContext null

        mapOf("url" to audioMatch.content)
    }

    private fun buildVideoDownloadOptions(
        info: StreamInfo,
        audioPool: List<AudioStream>,
        durationSec: Long,
    ): List<Map<String, Any?>> {
        val muxAudioM4a = audioPool.firstOrNull(::isM4aStream)
        val muxAudioAny = muxAudioM4a ?: audioPool.firstOrNull()

        // 1. Progressive muxed streams (e.g. 360p MP4 — usually empty on modern YouTube).
        val muxedOptions = info.videoStreams
            .filter { !it.content.isNullOrBlank() }
            .groupBy { parseResolutionHeight(it.resolution) }
            .filterKeys { it > 0 }
            .mapValues { (height, list) ->
                val best = list.sortedWith(
                    compareByDescending<org.schabi.newpipe.extractor.stream.VideoStream> {
                        val m = it.format?.mimeType?.lowercase(Locale.US).orEmpty()
                        m.contains("mp4")
                    }.thenByDescending { it.itagItem?.codec?.startsWith("avc") == true },
                ).first()
                val suffix = best.format?.suffix ?: "mp4"
                val contentLen = best.itagItem?.contentLength ?: -1L
                val approxBytes = if (contentLen > 0L) {
                    contentLen
                } else {
                    estimateBytes(durationSec, approxVideoBitrateKbps(height))
                }
                mapOf<String, Any?>(
                    "url" to best.content,
                    "resolution" to (best.resolution ?: "${height}p"),
                    "format" to suffix,
                    "mimeType" to (best.format?.mimeType ?: "video/mp4"),
                    "qualityLabel" to "${best.resolution ?: "${height}p"} ${suffix.uppercase(Locale.US)}",
                    "estimatedBytes" to approxBytes,
                    "needsMux" to false,
                    "muxAudioUrl" to "",
                    "muxAudioMimeType" to "",
                )
            }

        // 2. Adaptive video-only streams (1080p, 720p, 480p, 360p...) paired with Original M4A/AAC
        //    for lossless native Android MediaMuxer remuxing into universal MP4!
        val adaptiveOptions = if (muxAudioAny == null) {
            emptyMap()
        } else {
            val m4aPair = muxAudioM4a
            info.videoOnlyStreams
                .filter { !it.content.isNullOrBlank() }
                .groupBy { parseResolutionHeight(it.resolution) }
                .filterKeys { it in 144..2160 }
                .mapNotNull { (height, list) ->
                    // Strongly prefer H.264/AVC MP4 for 100% universal MediaMuxer + gallery compatibility.
                    val h264Mp4 = list.filter {
                        val codec = it.itagItem?.codec?.lowercase(Locale.US).orEmpty()
                        val mime = it.format?.mimeType?.lowercase(Locale.US).orEmpty()
                        (mime.contains("mp4") || it.format?.suffix.equals("mp4", ignoreCase = true)) &&
                            (codec.startsWith("avc") || codec.isEmpty())
                    }.maxByOrNull { it.itagItem?.bitrate ?: 0 }

                    val pickedVideo = h264Mp4 ?: return@mapNotNull null
                    val pairedAudio = m4aPair ?: return@mapNotNull null

                    val vidLen = pickedVideo.itagItem?.contentLength ?: -1L
                    val audLen = pairedAudio.itagItem?.contentLength ?: -1L
                    val totalBytes = (if (vidLen > 0L) vidLen else estimateBytes(durationSec, approxVideoBitrateKbps(height))) +
                        (if (audLen > 0L) audLen else estimateBytes(durationSec, pairedAudio.averageBitrate.coerceAtLeast(64)))

                    height to mapOf<String, Any?>(
                        "url" to pickedVideo.content,
                        "resolution" to (pickedVideo.resolution ?: "${height}p"),
                        "format" to "mp4",
                        "mimeType" to "video/mp4",
                        "qualityLabel" to "${pickedVideo.resolution ?: "${height}p"} MP4",
                        "estimatedBytes" to totalBytes,
                        "needsMux" to true,
                        "muxAudioUrl" to pairedAudio.content,
                        "muxAudioMimeType" to (pairedAudio.format?.mimeType ?: "audio/mp4"),
                    )
                }
                .toMap()
        }

        // Merge: keep adaptive H.264+AAC MP4 for HD resolutions and progressive muxed where available.
        val merged = linkedMapOf<Int, Map<String, Any?>>()
        merged.putAll(adaptiveOptions)
        for ((h, opt) in muxedOptions) {
            if (!merged.containsKey(h)) {
                merged[h] = opt
            }
        }
        return merged.entries
            .sortedByDescending { it.key }
            .map { it.value }
    }

    /**
     * Exposes adaptive video-only streams (H.264, VP9, AV1) and progressive muxed
     * streams for [OndaVideoActivity] live quality & codec switching with `MergingMediaSource`.
     */
    private fun buildVideoPlaybackOptions(info: StreamInfo): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        val seen = HashSet<String>()

        fun addStream(
            s: org.schabi.newpipe.extractor.stream.VideoStream,
            isVideoOnly: Boolean,
        ) {
            val url = s.content?.takeIf { it.isNotBlank() } ?: return
            val h = parseResolutionHeight(s.resolution)
            if (h !in 144..2160) return
            val rawCodec = s.itagItem?.codec?.lowercase(Locale.US).orEmpty()
            val codecFamily = when {
                rawCodec.startsWith("avc") || rawCodec.contains("h264") -> "h264"
                rawCodec.startsWith("vp9") || rawCodec.startsWith("vp09") -> "vp9"
                rawCodec.startsWith("av01") || rawCodec.contains("av1") -> "av1"
                (s.format?.mimeType?.lowercase(Locale.US).orEmpty()).contains("webm") -> "vp9"
                else -> "h264"
            }
            val key = "${h}_${codecFamily}_${if (isVideoOnly) "vo" else "mx"}"
            if (!seen.add(key)) return
            val fps = s.fps.takeIf { it > 0 } ?: 30
            val bitrateKbps = ((s.itagItem?.averageBitrate ?: s.itagItem?.bitrate ?: 0) / 1000)
                .takeIf { it > 0 } ?: approxVideoBitrateKbps(h)
            val mime = s.format?.mimeType?.takeIf { it.isNotBlank() }
                ?: if (codecFamily == "h264") "video/mp4" else "video/webm"
            out.add(
                mapOf(
                    "url" to url,
                    "height" to h,
                    "resolution" to (s.resolution ?: "${h}p"),
                    "codec" to codecFamily,
                    "fps" to fps,
                    "bitrateKbps" to bitrateKbps,
                    "mimeType" to mime,
                    "isVideoOnly" to isVideoOnly,
                ),
            )
        }

        // Highest-bitrate per (height, codecFamily) first
        info.videoOnlyStreams
            .sortedByDescending { it.itagItem?.bitrate ?: 0 }
            .forEach { addStream(it, isVideoOnly = true) }

        info.videoStreams
            .sortedByDescending { it.itagItem?.bitrate ?: 0 }
            .forEach { addStream(it, isVideoOnly = false) }

        return out.sortedWith(
            compareByDescending<Map<String, Any?>> { (it["height"] as? Int) ?: 0 }
                .thenByDescending { (it["isVideoOnly"] as? Boolean) == true }
                .thenBy {
                    when (it["codec"] as? String) {
                        "h264" -> 0
                        "vp9" -> 1
                        "av1" -> 2
                        else -> 3
                    }
                },
        )
    }

    private fun approxVideoBitrateKbps(height: Int): Int = when {
        height >= 1440 -> 6000
        height >= 1080 -> 3200
        height >= 720 -> 1800
        height >= 480 -> 900
        else -> 500
    }

    /**
     * Strict track priority so YouTube auto-dubbed tracks (e.g., Arabic dub when
     * browsing from Egypt) are NEVER selected ahead of the creator's original audio.
     */
    private fun audioTrackPriority(s: AudioStream, videoLang: String?): Int {
        val type = s.audioTrackType
        if (type == AudioTrackType.ORIGINAL) return 0
        val meta = "${s.audioTrackName.orEmpty()} ${s.audioTrackId.orEmpty()}".lowercase(Locale.US)
        if (meta.contains("original")) return 1
        if (type == null) {
            val streamLang = s.audioLocale?.language?.lowercase(Locale.US)
            return if (!videoLang.isNullOrBlank() && streamLang == videoLang) 2 else 3
        }
        return when (type) {
            AudioTrackType.SECONDARY -> 4
            AudioTrackType.DESCRIPTIVE -> 5
            AudioTrackType.DUBBED -> 6
            else -> 3
        }
    }

    private fun buildTrackKey(s: AudioStream): String {
        val id = s.audioTrackId?.trim()
        if (!id.isNullOrEmpty()) return id
        val type = s.audioTrackType?.name?.lowercase(Locale.US) ?: "default"
        val lang = s.audioLocale?.toLanguageTag()?.takeIf { it.isNotBlank() } ?: "und"
        return "${type}_$lang"
    }

    private fun buildTrackLabel(s: AudioStream): String {
        val name = s.audioTrackName?.trim()
        if (!name.isNullOrEmpty()) return name
        val lang = s.audioLocale?.let { loc ->
            loc.getDisplayLanguage(loc).takeIf { it.isNotBlank() }
                ?: loc.displayLanguage.takeIf { it.isNotBlank() }
        }
        return when (s.audioTrackType) {
            AudioTrackType.ORIGINAL -> if (!lang.isNullOrBlank()) "$lang (Original)" else "Original"
            AudioTrackType.DUBBED -> if (!lang.isNullOrBlank()) "$lang (Dubbed)" else "Dubbed"
            AudioTrackType.DESCRIPTIVE -> if (!lang.isNullOrBlank()) "$lang (Descriptive)" else "Descriptive"
            AudioTrackType.SECONDARY -> if (!lang.isNullOrBlank()) "$lang (Alt)" else "Alternate"
            null -> lang?.replaceFirstChar { it.uppercaseChar() } ?: "Original"
        }
    }

    private fun buildAudioTrackOptions(
        sorted: List<AudioStream>,
        videoLang: String?,
        saveData: Boolean,
        isVoiceHeavy: Boolean,
        preferM4a: Boolean,
    ): List<Map<String, Any?>> {
        val grouped = sorted.groupBy(::buildTrackKey)
        if (grouped.isEmpty()) return emptyList()

        return grouped.entries
            .map { (key, streams) ->
                val ranked = sortAudioStreams(
                    raw = streams,
                    saveData = saveData,
                    isVoiceHeavy = isVoiceHeavy,
                    preferM4a = preferM4a,
                    videoLang = videoLang,
                )
                val primary = ranked.first()
                val firstIsM4a = isM4aStream(primary)
                val alt = ranked.firstOrNull { isM4aStream(it) != firstIsM4a }
                val suffix = primary.format?.suffix ?: "m4a"
                val mime = primary.format?.mimeType ?: if (suffix == "webm") "audio/webm" else "audio/mp4"
                val priority = audioTrackPriority(primary, videoLang)
                val fallbacks = if (alt != null) {
                    listOf(
                        mapOf(
                            "url" to alt.content,
                            "mimeType" to (alt.format?.mimeType ?: if (firstIsM4a) "audio/webm" else "audio/mp4"),
                        ),
                    )
                } else {
                    emptyList()
                }
                Triple(
                    priority,
                    key,
                    mapOf<String, Any?>(
                        "id" to key,
                        "label" to buildTrackLabel(primary),
                        "language" to (primary.audioLocale?.language ?: ""),
                        "isOriginal" to (priority <= 1),
                        "trackType" to (primary.audioTrackType?.name?.lowercase(Locale.US) ?: "default"),
                        "url" to primary.content,
                        "mimeType" to mime,
                        "bitrateKbps" to primary.averageBitrate,
                        "format" to suffix,
                        "fallbackStreams" to fallbacks,
                    ),
                )
            }
            .sortedBy { it.first }
            .map { it.third }
    }

    private fun extractChapters(info: StreamInfo, durationSeconds: Int): List<Map<String, Any>> {
        val segments = info.streamSegments
        if (segments.isNotEmpty()) {
            return segments
                .mapNotNull { seg ->
                    val start = seg.startTimeSeconds
                    val title = seg.title?.trim().orEmpty()
                    if (title.isEmpty() || start < 0 || (durationSeconds > 0 && start >= durationSeconds)) {
                        null
                    } else {
                        start to title
                    }
                }
                .distinctBy { it.first }
                .sortedBy { it.first }
                .take(80)
                .map { (start, title) ->
                    mapOf("title" to title, "startSeconds" to start)
                }
        }

        // Fallback: parse timestamp lines from video description (e.g., "00:00 Intro", "1:02:15 Q&A").
        val desc = info.description?.content ?: return emptyList()
        val lineRegex = Regex("^\\s*(?:[-•*]\\s*)?((?:\\d{1,2}:)?\\d{1,2}:\\d{2})\\s*[-–—|•:]?\\s*(.{2,90}?)\\s*$")
        val parsed = mutableListOf<Pair<Int, String>>()
        for (line in desc.lineSequence()) {
            val match = lineRegex.find(line) ?: continue
            val ts = parseTimestampSeconds(match.groupValues[1]) ?: continue
            val label = match.groupValues[2].trim()
            if (label.isEmpty() || (durationSeconds > 0 && ts >= durationSeconds)) continue
            parsed.add(ts to label)
        }
        val clean = parsed.distinctBy { it.first }.sortedBy { it.first }
        if (clean.size < 2) return emptyList()
        return clean.take(80).map { (start, title) ->
            mapOf("title" to title, "startSeconds" to start)
        }
    }

    private fun parseTimestampSeconds(raw: String): Int? {
        val parts = raw.split(':').mapNotNull { it.toIntOrNull() }
        return when (parts.size) {
            2 -> if (parts[1] in 0..59) parts[0] * 60 + parts[1] else null
            3 -> if (parts[1] in 0..59 && parts[2] in 0..59) parts[0] * 3600 + parts[1] * 60 + parts[2] else null
            else -> null
        }
    }

    private fun extractPlaylistId(raw: String): String? {
        val trimmed = raw.trim()
        if (Regex("^(PL|UU|OLAK5uy_|RD|FL)[A-Za-z0-9_-]{8,}$").matches(trimmed)) {
            return trimmed
        }
        return Regex("[?&]list=([A-Za-z0-9_-]{8,})").find(trimmed)?.groupValues?.getOrNull(1)
    }

    private fun isM4aStream(s: AudioStream): Boolean {
        val mime = s.format?.mimeType?.lowercase(Locale.US).orEmpty()
        val suffix = s.format?.suffix?.lowercase(Locale.US).orEmpty()
        return mime.contains("mp4") || mime.contains("m4a") || suffix == "m4a"
    }

    private fun isOpusStream(s: AudioStream): Boolean {
        val mime = s.format?.mimeType?.lowercase(Locale.US).orEmpty()
        val suffix = s.format?.suffix?.lowercase(Locale.US).orEmpty()
        return mime.contains("webm") || mime.contains("opus") || suffix == "webm" || suffix == "opus"
    }

    private fun sortAudioStreams(
        raw: List<AudioStream>,
        saveData: Boolean,
        isVoiceHeavy: Boolean,
        preferM4a: Boolean,
        videoLang: String? = null,
    ): List<AudioStream> {
        val targetKbps = if (saveData && isVoiceHeavy) 64 else 128
        return if (preferM4a) {
            // 1st priority ALWAYS: original audio track (never auto-dubbed!).
            // 2nd priority: fragmented M4A (sidx index + hardware AAC) avoids WebM/Opus seek stalls.
            raw.sortedWith(
                compareBy<AudioStream> { audioTrackPriority(it, videoLang) }
                    .thenByDescending { isM4aStream(it) }
                    .thenBy { abs(it.averageBitrate.coerceAtLeast(48) - targetKbps) }
                    .thenByDescending { it.averageBitrate },
            )
        } else if (saveData) {
            raw.sortedWith(
                compareBy<AudioStream> { audioTrackPriority(it, videoLang) }
                    .thenByDescending { isOpusStream(it) }
                    .thenBy { abs(it.averageBitrate.coerceAtLeast(48) - targetKbps) }
                    .thenByDescending { it.averageBitrate },
            )
        } else {
            raw.sortedWith(
                compareBy<AudioStream> { audioTrackPriority(it, videoLang) }
                    .thenByDescending { isM4aStream(it) }
                    .thenByDescending { it.averageBitrate },
            )
        }
    }

    private fun mapStreamItem(
        item: StreamInfoItem,
        contentTypeHint: String?,
    ): Map<String, Any?> {
        val videoId = extractVideoId(item.url)
        val durationSeconds = item.duration.coerceAtLeast(0L)
        val inferredType = inferContentType(
            title = item.name ?: "",
            channel = item.uploaderName ?: "",
            durationSeconds = durationSeconds,
            hint = contentTypeHint,
        )

        return mapOf(
            "id" to videoId,
            "url" to item.url,
            "title" to (item.name ?: "Untitled"),
            "channel" to (item.uploaderName ?: "Unknown"),
            "durationSeconds" to durationSeconds.toInt(),
            "thumbnailUrl" to bestThumbnail(item, videoId),
            "viewCount" to item.viewCount,
            "publishedText" to (item.textualUploadDate ?: ""),
            "isLive" to (item.streamType.name.contains("LIVE", ignoreCase = true)),
            "contentType" to inferredType,
        )
    }

    private fun bestThumbnail(item: StreamInfoItem, videoId: String): String {
        val target = if (OndaDataSaverConfig.dataSaverEnabled) 480 else 720
        val picked = pickThumbnailByTarget(item.thumbnails, targetWidth = target)
        return picked.ifEmpty {
            "https://i.ytimg.com/vi/$videoId/${if (OndaDataSaverConfig.dataSaverEnabled) "mqdefault" else "hqdefault"}.jpg"
        }
    }

    private fun pickThumbnailByTarget(
        thumbs: List<org.schabi.newpipe.extractor.Image>,
        targetWidth: Int,
    ): String {
        if (thumbs.isEmpty()) return ""
        val withWidth = thumbs.filter { it.width > 0 && !it.url.isNullOrBlank() }
        if (withWidth.isEmpty()) {
            return thumbs.firstOrNull { !it.url.isNullOrBlank() }?.url ?: ""
        }
        return withWidth.minByOrNull { abs(it.width - targetWidth) }?.url ?: ""
    }

    private fun extractVideoId(url: String): String {
        val regex = Regex("(?:v=|youtu\\.be/|shorts/|live/)([A-Za-z0-9_-]{11})")
        return regex.find(url)?.groupValues?.getOrNull(1) ?: url.hashCode().toString()
    }

    private fun parseResolutionHeight(resolution: String?): Int {
        if (resolution == null) return 0
        return Regex("(\\d+)").find(resolution)?.groupValues?.getOrNull(1)?.toIntOrNull() ?: 0
    }

    private fun estimateBytes(durationSeconds: Long, bitrateKbps: Int): Long {
        if (durationSeconds <= 0) return 0L
        return (durationSeconds * bitrateKbps * 1000L) / 8L
    }

    private fun inferContentType(
        title: String,
        channel: String,
        durationSeconds: Long,
        hint: String?,
    ): String {
        val text = "$title $channel".lowercase(Locale.US)
        return when {
            text.contains("lecture") ||
                text.contains("course") ||
                text.contains("mit ") ||
                text.contains("stanford") ||
                text.contains("cs50") ||
                text.contains("tutorial") ||
                text.contains("explained") -> "lecture"

            text.contains("podcast") ||
                text.contains("episode") ||
                text.contains("interview") ||
                text.contains("huberman") ||
                text.contains("lex fridman") ||
                durationSeconds >= 2700 -> "podcast"

            text.contains("comedy") ||
                text.contains("funny") ||
                text.contains("standup") ||
                text.contains("vlog") ||
                text.contains("challenge") ||
                text.contains("prank") -> "fun"

            !hint.isNullOrBlank() && hint != "all" -> hint
            else -> "video"
        }
    }

    companion object {
        private const val TAG = "OndaYoutubeExtractor"
        private const val STREAM_CACHE_TTL_MS = 4L * 60L * 60L * 1000L // 4 hours
        private const val MAX_CACHE_ENTRIES = 40
        private const val MAX_PLAYLIST_ITEMS = 150
        private const val MAX_PLAYLIST_EXTRA_PAGES = 2

        @Volatile
        private var initialized = false

        private fun ensureInitialized() {
            if (!initialized) {
                synchronized(this) {
                    if (!initialized) {
                        NewPipe.init(
                            OndaOkHttpDownloader.getInstance(),
                            Localization.DEFAULT,
                        )
                        initialized = true
                    }
                }
            }
        }
    }
}
