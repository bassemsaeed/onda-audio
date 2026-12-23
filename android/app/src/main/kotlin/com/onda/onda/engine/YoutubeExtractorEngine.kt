package com.onda.onda.engine

import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.channel.ChannelInfo
import org.schabi.newpipe.extractor.channel.ChannelInfoItem
import org.schabi.newpipe.extractor.channel.tabs.ChannelTabInfo
import org.schabi.newpipe.extractor.linkhandler.ListLinkHandler
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory
import org.schabi.newpipe.extractor.stream.AudioStream
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import java.util.Locale
import kotlin.math.abs

/**
 * Native Kotlin YouTube search (videos & channels), channel videos browser,
 * live discovery feed, StreamInfo TTL cache, size-matched thumbnails, and
 * Opus-first content-aware stream extraction powered by NewPipeExtractor v0.27.2.
 */
class YoutubeExtractorEngine {

    private data class CachedStreamInfo(
        val info: StreamInfo,
        val fetchedAtMs: Long,
    )

    private val streamInfoCache = object : LinkedHashMap<String, CachedStreamInfo>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, CachedStreamInfo>?): Boolean {
            return size > MAX_CACHE_ENTRIES
        }
    }

    init {
        ensureInitialized()
    }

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
        }

        val info = try {
            StreamInfo.getInfo(ServiceList.YouTube, fullUrl)
        } catch (e: Exception) {
            Log.e(TAG, "StreamInfo extraction failed for $videoUrlOrId", e)
            throw e
        }

        synchronized(streamInfoCache) {
            streamInfoCache[key] = CachedStreamInfo(info, now)
        }
        info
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

    suspend fun resolveStreams(videoUrlOrId: String): Map<String, Any?> =
        withContext(Dispatchers.IO) {
            val info = getOrFetchStreamInfo(videoUrlOrId)
            val inferredType = inferContentType(
                title = info.name ?: "",
                channel = info.uploaderName ?: "",
                durationSeconds = info.duration.coerceAtLeast(0L),
                hint = null,
            )
            val isVoiceHeavy = inferredType == "lecture" || inferredType == "podcast"
            val saveData = OndaDataSaverConfig.dataSaverEnabled

            val rawAudio = info.audioStreams.filter { !it.content.isNullOrBlank() }

            // Opus-first sorting saves 35–55% internet data at equivalent perceived quality.
            // When Data Saver is on for voice-heavy lectures/podcasts, prefer the ~64 kbps Opus sweet spot.
            val sortedAudio = sortAudioStreams(rawAudio, saveData = saveData, isVoiceHeavy = isVoiceHeavy)

            val audioStreams = sortedAudio.map { stream ->
                val suffix = stream.format?.suffix ?: "m4a"
                mapOf(
                    "url" to stream.content,
                    "bitrateKbps" to stream.averageBitrate,
                    "format" to suffix,
                    "mimeType" to (stream.format?.mimeType ?: "audio/mp4"),
                    "qualityLabel" to "${stream.averageBitrate} kbps ${suffix.uppercase(Locale.US)}",
                    "estimatedBytes" to estimateBytes(
                        durationSeconds = info.duration,
                        bitrateKbps = stream.averageBitrate.coerceAtLeast(48),
                    ),
                )
            }

            val videoStreams = info.videoStreams
                .filter { !it.content.isNullOrBlank() }
                .sortedByDescending { parseResolutionHeight(it.resolution) }
                .map { stream ->
                    val height = parseResolutionHeight(stream.resolution)
                    val approxBitrate = when {
                        height >= 1080 -> 3200
                        height >= 720 -> 1800
                        height >= 480 -> 900
                        else -> 500
                    }
                    val suffix = stream.format?.suffix ?: "mp4"
                    mapOf(
                        "url" to stream.content,
                        "resolution" to (stream.resolution ?: "360p"),
                        "format" to suffix,
                        "mimeType" to (stream.format?.mimeType ?: "video/mp4"),
                        "qualityLabel" to "${stream.resolution ?: "360p"} ${suffix.uppercase(Locale.US)}",
                        "estimatedBytes" to estimateBytes(
                            durationSeconds = info.duration,
                            bitrateKbps = approxBitrate,
                        ),
                    )
                }

            val bestAudioUrl = sortedAudio.firstOrNull()?.content
                ?.takeIf { it.isNotBlank() }
                ?: info.hlsUrl?.takeIf { it.isNotBlank() }
                ?: info.dashMpdUrl?.takeIf { it.isNotBlank() }
                ?: (videoStreams.firstOrNull()?.get("url") as? String).orEmpty()

            if (bestAudioUrl.isBlank()) {
                throw IllegalStateException("No playable audio stream found for this video")
            }

            mapOf(
                "id" to info.id,
                "title" to info.name,
                "channel" to info.uploaderName,
                "durationSeconds" to info.duration.coerceAtLeast(0L).toInt(),
                "bestAudioUrl" to bestAudioUrl,
                "audioStreams" to audioStreams,
                "videoStreams" to videoStreams,
            )
        }

    private fun sortAudioStreams(
        raw: List<AudioStream>,
        saveData: Boolean,
        isVoiceHeavy: Boolean,
    ): List<AudioStream> {
        fun isOpus(s: AudioStream): Boolean {
            val mime = s.format?.mimeType?.lowercase(Locale.US).orEmpty()
            val suffix = s.format?.suffix?.lowercase(Locale.US).orEmpty()
            return mime.contains("webm") || mime.contains("opus") || suffix == "webm" || suffix == "opus"
        }

        if (!saveData) {
            return raw.sortedWith(
                compareByDescending<AudioStream> { isOpus(it) }
                    .thenByDescending { it.averageBitrate },
            )
        }

        val targetKbps = if (isVoiceHeavy) 64 else 128
        return raw.sortedWith(
            compareByDescending<AudioStream> { isOpus(it) }
                .thenBy { abs(it.averageBitrate.coerceAtLeast(48) - targetKbps) }
                .thenByDescending { it.averageBitrate },
        )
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
