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
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import java.util.Locale

/**
 * Native Kotlin YouTube search (videos & channels), channel videos browser,
 * live discovery feed, and direct stream extraction powered by
 * NewPipeExtractor v0.27.2 (with Rhino JS deobfuscation preserved in R8).
 */
class YoutubeExtractorEngine {

    init {
        ensureInitialized()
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
                    "avatarUrl" to (ch.thumbnails.maxByOrNull { it.width }?.url ?: ""),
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
            "avatarUrl" to (info.avatars.maxByOrNull { it.width }?.url ?: ""),
            "bannerUrl" to (info.banners.maxByOrNull { it.width }?.url ?: ""),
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
            val fullUrl = if (videoUrlOrId.startsWith("http")) {
                videoUrlOrId
            } else {
                "https://www.youtube.com/watch?v=$videoUrlOrId"
            }

            val info = try {
                StreamInfo.getInfo(ServiceList.YouTube, fullUrl)
            } catch (e: Exception) {
                Log.e(TAG, "StreamInfo extraction failed for $videoUrlOrId", e)
                throw e
            }

            val rawAudio = info.audioStreams
                .filter { !it.content.isNullOrBlank() }

            // Prefer M4A/AAC first (universal Android hardware decoding), then Opus/WebM by bitrate
            val sortedAudio = rawAudio.sortedWith(
                compareByDescending<org.schabi.newpipe.extractor.stream.AudioStream> {
                    it.format?.suffix?.equals("m4a", ignoreCase = true) == true
                }.thenByDescending { it.averageBitrate },
            )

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
                        bitrateKbps = stream.averageBitrate.coerceAtLeast(96),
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
            "thumbnailUrl" to bestThumbnail(item),
            "viewCount" to item.viewCount,
            "publishedText" to (item.textualUploadDate ?: ""),
            "isLive" to (item.streamType.name.contains("LIVE", ignoreCase = true)),
            "contentType" to inferredType,
        )
    }

    private fun bestThumbnail(item: StreamInfoItem): String {
        val thumbs = item.thumbnails
        return thumbs.maxByOrNull { it.width }?.url
            ?: "https://i.ytimg.com/vi/${extractVideoId(item.url)}/hqdefault.jpg"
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
