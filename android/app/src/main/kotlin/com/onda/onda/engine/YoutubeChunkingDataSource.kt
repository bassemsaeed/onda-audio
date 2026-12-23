package com.onda.onda.engine

import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import java.io.IOException

/**
 * Chunked HTTP Range DataSource for YouTube `googlevideo.com` progressive streams.
 *
 * YouTube's CDN heavily throttles single open-ended GET requests (especially on
 * long lectures/podcasts). Fetching in bounded ~2 MB byte-range chunks keeps
 * full CDN burst speed on startup, seeking, and sustained playback, while
 * remaining 100% transparent to Media3's [androidx.media3.datasource.cache.CacheDataSource].
 */
@OptIn(UnstableApi::class)
class YoutubeChunkingDataSource(
    private val upstream: DataSource,
    private val chunkSizeBytes: Long = DEFAULT_CHUNK_SIZE_BYTES,
) : DataSource {

    private var rootSpec: DataSpec? = null
    private var chunkingActive = false
    private var currentPosition = 0L
    private var remainingTotal = C.LENGTH_UNSET.toLong()
    private var remainingInChunk = 0L
    private var opened = false

    override fun addTransferListener(transferListener: TransferListener) {
        upstream.addTransferListener(transferListener)
    }

    @Throws(IOException::class)
    override fun open(dataSpec: DataSpec): Long {
        rootSpec = dataSpec
        currentPosition = dataSpec.position
        chunkingActive = shouldChunk(dataSpec)

        if (!chunkingActive) {
            opened = true
            remainingTotal = upstream.open(dataSpec)
            remainingInChunk = remainingTotal
            return remainingTotal
        }

        // Request the first chunk cleanly.
        val firstChunkLen = if (dataSpec.length != C.LENGTH_UNSET.toLong()) {
            minOf(dataSpec.length, chunkSizeBytes)
        } else {
            chunkSizeBytes
        }

        val chunkSpec = dataSpec.buildUpon()
            .setPosition(currentPosition)
            .setLength(firstChunkLen)
            .build()

        val chunkOpenedLen = upstream.open(chunkSpec)
        opened = true

        val discoveredTotal = parseTotalLengthFromHeaders(upstream.responseHeaders)
        remainingTotal = when {
            dataSpec.length != C.LENGTH_UNSET.toLong() -> dataSpec.length
            discoveredTotal != null && discoveredTotal > currentPosition ->
                discoveredTotal - currentPosition
            else -> C.LENGTH_UNSET.toLong()
        }

        remainingInChunk = when {
            chunkOpenedLen != C.LENGTH_UNSET.toLong() -> chunkOpenedLen
            else -> firstChunkLen
        }

        return remainingTotal
    }

    @Throws(IOException::class)
    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        if (!chunkingActive) {
            return upstream.read(buffer, offset, length)
        }

        var attempt = 0
        while (attempt < 2) {
            attempt++
            if (remainingTotal == 0L) return C.RESULT_END_OF_INPUT
            if (remainingInChunk == 0L && !openNextChunk()) {
                return C.RESULT_END_OF_INPUT
            }

            val bytesToRead = if (remainingInChunk > 0L) {
                minOf(length.toLong(), remainingInChunk).toInt()
            } else {
                length
            }

            val read = upstream.read(buffer, offset, bytesToRead)
            if (read == C.RESULT_END_OF_INPUT) {
                if (remainingTotal == C.LENGTH_UNSET.toLong() || remainingTotal > 0L) {
                    if (!openNextChunk()) return C.RESULT_END_OF_INPUT
                    continue
                }
                return C.RESULT_END_OF_INPUT
            }

            if (read > 0) {
                currentPosition += read
                if (remainingInChunk > 0L) remainingInChunk -= read
                if (remainingTotal != C.LENGTH_UNSET.toLong()) {
                    remainingTotal = (remainingTotal - read).coerceAtLeast(0L)
                }
            }
            return read
        }
        return C.RESULT_END_OF_INPUT
    }

    @Throws(IOException::class)
    private fun openNextChunk(): Boolean {
        val baseSpec = rootSpec ?: return false
        if (remainingTotal == 0L) return false

        closeQuietly()
        val nextLen = if (remainingTotal != C.LENGTH_UNSET.toLong()) {
            minOf(remainingTotal, chunkSizeBytes)
        } else {
            chunkSizeBytes
        }

        val nextSpec = baseSpec.buildUpon()
            .setPosition(currentPosition)
            .setLength(nextLen)
            .build()

        val openedLen = try {
            upstream.open(nextSpec)
        } catch (e: IOException) {
            // If we hit EOF cleanly with unknown total length, finish gracefully.
            if (remainingTotal == C.LENGTH_UNSET.toLong()) {
                remainingTotal = 0L
                return false
            }
            throw e
        }
        opened = true
        if (openedLen == 0L) {
            remainingTotal = 0L
            return false
        }
        remainingInChunk = if (openedLen != C.LENGTH_UNSET.toLong()) openedLen else nextLen
        return true
    }

    override fun getUri(): Uri? = upstream.uri

    override fun getResponseHeaders(): Map<String, List<String>> = upstream.responseHeaders

    @Throws(IOException::class)
    override fun close() {
        rootSpec = null
        chunkingActive = false
        remainingTotal = C.LENGTH_UNSET.toLong()
        remainingInChunk = 0L
        closeQuietly()
    }

    private fun closeQuietly() {
        if (opened) {
            opened = false
            runCatching { upstream.close() }
        }
    }

    private fun shouldChunk(spec: DataSpec): Boolean {
        val uri = spec.uri
        val host = uri.host?.lowercase() ?: return false
        if (!host.contains("googlevideo.com")) return false
        val pathAndQuery = uri.toString().lowercase()
        if (pathAndQuery.contains("hls") ||
            pathAndQuery.contains("m3u8") ||
            pathAndQuery.contains("mpd") ||
            pathAndQuery.contains("manifest") ||
            pathAndQuery.contains("range=")
        ) {
            return false
        }
        // Small bounded reads (e.g., container index headers) pass straight through.
        if (spec.length != C.LENGTH_UNSET.toLong() && spec.length <= chunkSizeBytes) {
            return false
        }
        return true
    }

    private fun parseTotalLengthFromHeaders(headers: Map<String, List<String>>): Long? {
        val contentRange = headers.entries
            .firstOrNull { it.key.equals("Content-Range", ignoreCase = true) }
            ?.value
            ?.firstOrNull()
            ?: return null
        val totalStr = contentRange.substringAfter("/", "").trim()
        return totalStr.toLongOrNull()?.takeIf { it > 0L }
    }

    class Factory(
        private val upstreamFactory: DataSource.Factory,
        private val chunkSizeBytes: Long = DEFAULT_CHUNK_SIZE_BYTES,
    ) : DataSource.Factory {
        override fun createDataSource(): DataSource {
            return YoutubeChunkingDataSource(
                upstream = upstreamFactory.createDataSource(),
                chunkSizeBytes = chunkSizeBytes,
            )
        }
    }

    companion object {
        const val DEFAULT_CHUNK_SIZE_BYTES = 2L * 1024L * 1024L // 2 MB fast burst chunks
    }
}
