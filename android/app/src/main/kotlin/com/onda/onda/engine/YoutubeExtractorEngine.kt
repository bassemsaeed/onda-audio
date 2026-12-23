package com.onda.onda.engine

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import java.util.Locale

/**
 * Native Kotlin YouTube search and direct stream extraction engine powered by
 * NewPipeExtractor. Resolves direct audio-only streams for live playback
 * without downloading, plus selectable audio/video streams for offline saving.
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
        val searchExtractor = youtube.getSearchExtractor(sanitizedQuery)
        searchExtractor.fetchPage()

        val items = searchExtractor.initialPage.items
            .filterIsInstance<StreamInfoItem>()
            .take(25)

        items.map { item ->
            val videoId = extractVideoId(item.url)
            val durationSeconds = item.duration.coerceAtLeast(0L)
            val inferredType = inferContentType(
                title = item.name ?: "",
                channel = item.uploaderName ?: "",
                durationSeconds = durationSeconds,
                hint = contentTypeHint,
            )

            mapOf(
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
    }

    suspend fun resolveStreams(videoUrlOrId: String): Map<String, Any?> =
        withContext(Dispatchers.IO) {
            val fullUrl = if (videoUrlOrId.startsWith("http")) {
                videoUrlOrId
            } else {
                "https://www.youtube.com/watch?v=$videoUrlOrId"
            }

            val info = StreamInfo.getInfo(ServiceList.YouTube, fullUrl)

            val audioStreams = info.audioStreams
                .filter { !it.content.isNullOrBlank() }
                .sortedByDescending { it.averageBitrate }
                .map { stream ->
                    mapOf(
                        "url" to stream.content,
                        "bitrateKbps" to stream.averageBitrate,
                        "format" to (stream.format?.suffix ?: "m4a"),
                        "mimeType" to (stream.format?.mimeType ?: "audio/mp4"),
                        "qualityLabel" to "${stream.averageBitrate} kbps ${(stream.format?.suffix ?: "M4A").uppercase(Locale.US)}",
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
                    mapOf(
                        "url" to stream.content,
                        "resolution" to (stream.resolution ?: "360p"),
                        "format" to (stream.format?.suffix ?: "mp4"),
                        "mimeType" to (stream.format?.mimeType ?: "video/mp4"),
                        "qualityLabel" to "${stream.resolution ?: "360p"} ${(stream.format?.suffix ?: "MP4").uppercase(Locale.US)}",
                        "estimatedBytes" to estimateBytes(
                            durationSeconds = info.duration,
                            bitrateKbps = approxBitrate,
                        ),
                    )
                }

            val bestAudioUrl = audioStreams.firstOrNull()?.get("url") as? String
                ?: info.hlsUrl.orEmpty()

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
