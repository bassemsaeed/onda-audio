package com.onda.onda.engine

import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import okhttp3.Request
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.ConcurrentHashMap

/**
 * Native Kotlin Coroutines + OkHttp media download engine with lossless MP4 muxing.
 *
 * Reliability features:
 * - 2 MB chunked HTTP Range downloads for `googlevideo.com` (prevents HTTP 403 & CDN throttling)
 * - Automatic single URL refresh via [YoutubeExtractorEngine] on HTTP 403/410
 * - Zero-reencode native Android `MediaExtractor` + `MediaMuxer` for HD H.264 + Original AAC MP4
 * - Atomic `.part` temp files (renamed on completion; cleaned up on delete)
 * - Unicode/Arabic-safe list folder support + atomic `.m3u` & `.srt`/`.txt` writers
 */
class NativeDownloadEngine(
    private val context: Context,
    private val youtubeEngine: YoutubeExtractorEngine? = null,
) : EventChannel.StreamHandler {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val activeJobs = ConcurrentHashMap<String, Job>()
    private val knownTotals = ConcurrentHashMap<String, Long>()
    private val lastPercents = ConcurrentHashMap<String, Int>()
    private val client = OndaHttpClient.downloadClient

    @Volatile
    private var released = false
    @Volatile
    private var customRootPath: String? = null
    @Volatile
    private var autoSubfolders: Boolean = true
    private var eventSink: EventChannel.EventSink? = null

    fun configureStorage(rootPath: String?, useSubfolders: Boolean) {
        customRootPath = rootPath?.takeIf { it.isNotBlank() }
        autoSubfolders = useSubfolders
    }

    fun getEffectiveDownloadDir(): File {
        val chosen = customRootPath?.let { File(it) }
        val base = if (chosen != null && (chosen.exists() || chosen.mkdirs()) && chosen.canWrite()) {
            chosen
        } else {
            val downloadsDir = android.os.Environment.getExternalStoragePublicDirectory(
                android.os.Environment.DIRECTORY_DOWNLOADS,
            )
            val ondaPublic = File(downloadsDir, "Onda")
            if ((ondaPublic.exists() || ondaPublic.mkdirs()) && ondaPublic.canWrite()) {
                ondaPublic
            } else {
                File(context.getExternalFilesDir(null) ?: context.filesDir, "Onda")
            }
        }
        if (!base.exists()) base.mkdirs()
        return base
    }

    fun getStorageInfo(): Map<String, Any> {
        val root = getEffectiveDownloadDir()
        val streamCacheBytes = OndaStreamCache.cacheSpaceBytes(context)
        val cacheBytes = dirSizeBytes(context.cacheDir) +
            (context.externalCacheDir?.let { dirSizeBytes(it) } ?: 0L)
        val downloadsBytes = dirSizeBytes(root)
        val freeBytes = runCatching { root.usableSpace }.getOrDefault(0L)
        return mapOf(
            "downloadPath" to root.absolutePath,
            "cacheBytes" to cacheBytes,
            "streamCacheBytes" to streamCacheBytes,
            "downloadsBytes" to downloadsBytes,
            "freeBytes" to freeBytes,
        )
    }

    fun clearTempCache(): Long {
        val streamBefore = OndaStreamCache.clear(context)
        val before = dirSizeBytes(context.cacheDir) +
            (context.externalCacheDir?.let { dirSizeBytes(it) } ?: 0L)
        runCatching { context.cacheDir.deleteRecursively() }
        runCatching { context.externalCacheDir?.deleteRecursively() }
        val after = dirSizeBytes(context.cacheDir) +
            (context.externalCacheDir?.let { dirSizeBytes(it) } ?: 0L)
        return (streamBefore + (before - after)).coerceAtLeast(0L)
    }

    private fun dirSizeBytes(dir: File?): Long {
        if (dir == null || !dir.exists()) return 0L
        return runCatching {
            dir.walkTopDown().filter { it.isFile }.sumOf { it.length() }
        }.getOrDefault(0L)
    }

    fun startDownload(
        downloadId: String,
        streamUrl: String,
        fileName: String,
        category: String,
        folderName: String? = null,
        videoId: String? = null,
        format: String? = null,
        resolution: String? = null,
        bitrateKbps: Int = 0,
        muxAudioUrl: String? = null,
    ): String {
        val targetFile = resolveTargetFile(
            category = category,
            fileName = fileName,
            folderName = folderName,
        )
        val partFile = File(targetFile.parentFile, "${targetFile.name}.part")
        val videoPartFile = File(targetFile.parentFile, "${targetFile.name}.video.part")
        val audioPartFile = File(targetFile.parentFile, "${targetFile.name}.audio.part")
        val muxTmpFile = File(targetFile.parentFile, "${targetFile.name}.mux.tmp")

        activeJobs.remove(downloadId)?.cancel()
        lastPercents.remove(downloadId)

        // If the final file already exists and is non-empty, report completed immediately!
        if (targetFile.exists() && targetFile.length() > 0L) {
            val size = targetFile.length()
            mainHandler.post {
                emitProgress(
                    downloadId = downloadId,
                    status = "completed",
                    downloadedBytes = size,
                    totalBytes = size,
                    speedBytesPerSec = 0L,
                    localPath = targetFile.absolutePath,
                    progressPercent = 100,
                )
            }
            return targetFile.absolutePath
        }

        val job = scope.launch {
            var resolvedTotal = knownTotals[downloadId] ?: 0L
            try {
                var activeUrl = streamUrl
                var activeMuxAudioUrl = muxAudioUrl?.takeIf { it.isNotBlank() }
                val effectiveFormat = format ?: if (activeMuxAudioUrl != null) "video" else "audio"

                // Attempt download (with 1 automatic URL refresh retry on HTTP 403/410).
                var refreshed = false
                while (isActive) {
                    try {
                        if (activeMuxAudioUrl != null) {
                            // Adaptive HD video (0..72%) + Original M4A audio (72..90%)
                            // -> lossless interleaved MediaMuxer MP4 (90..99%).
                            val vResult = downloadStreamToPart(
                                downloadId = downloadId,
                                streamUrl = activeUrl,
                                partFile = videoPartFile,
                                targetPath = targetFile.absolutePath,
                                progressScale = 0.72,
                                progressOffset = 0.0,
                                phaseLabel = "Downloading video…",
                                baseExistingBytes = 0L,
                            )
                            if (vResult == null || !isActive) return@launch

                            val aResult = downloadStreamToPart(
                                downloadId = downloadId,
                                streamUrl = activeMuxAudioUrl,
                                partFile = audioPartFile,
                                targetPath = targetFile.absolutePath,
                                progressScale = 0.18,
                                progressOffset = 0.72,
                                phaseLabel = "Downloading audio…",
                                baseExistingBytes = vResult,
                            )
                            if (aResult == null || !isActive) return@launch

                            val combinedBytes = vResult + aResult
                            emitProgress(
                                downloadId = downloadId,
                                status = "muxing",
                                downloadedBytes = combinedBytes,
                                totalBytes = combinedBytes,
                                speedBytesPerSec = 0L,
                                localPath = targetFile.absolutePath,
                                progressPercent = monotonicPercent(downloadId, 90),
                                phaseLabel = "Merging video & audio…",
                            )

                            muxMp4Files(
                                downloadId = downloadId,
                                videoFile = videoPartFile,
                                audioFile = audioPartFile,
                                outputFile = muxTmpFile,
                                targetPath = targetFile.absolutePath,
                                combinedBytes = combinedBytes,
                            )
                            if (!isActive) {
                                runCatching { muxTmpFile.delete() }
                                emitProgress(
                                    downloadId = downloadId,
                                    status = "paused",
                                    downloadedBytes = bestExistingBytes(partFile, videoPartFile, audioPartFile),
                                    totalBytes = knownTotals[downloadId] ?: combinedBytes,
                                    speedBytesPerSec = 0L,
                                    localPath = targetFile.absolutePath,
                                    progressPercent = lastPercents[downloadId] ?: 90,
                                )
                                return@launch
                            }
                            if (!muxTmpFile.exists() || muxTmpFile.length() <= 0L) {
                                throw IllegalStateException("Merged MP4 output was empty")
                            }

                            finalizePartFile(muxTmpFile, targetFile)
                            runCatching { videoPartFile.delete() }
                            runCatching { audioPartFile.delete() }

                            val finalSize = targetFile.length().coerceAtLeast(combinedBytes)
                            knownTotals.remove(downloadId)
                            lastPercents.remove(downloadId)
                            emitProgress(
                                downloadId = downloadId,
                                status = "completed",
                                downloadedBytes = finalSize,
                                totalBytes = finalSize,
                                speedBytesPerSec = 0L,
                                localPath = targetFile.absolutePath,
                                progressPercent = 100,
                            )
                            return@launch
                        } else {
                            // Single audio or progressive muxed video stream (0..99%).
                            val downloaded = downloadStreamToPart(
                                downloadId = downloadId,
                                streamUrl = activeUrl,
                                partFile = partFile,
                                targetPath = targetFile.absolutePath,
                                progressScale = 0.99,
                                progressOffset = 0.0,
                                phaseLabel = "Downloading…",
                                baseExistingBytes = 0L,
                            )
                            if (downloaded == null || !isActive) return@launch
                            if (downloaded <= 0L) {
                                emitProgress(
                                    downloadId = downloadId,
                                    status = "failed",
                                    downloadedBytes = 0L,
                                    totalBytes = 0L,
                                    speedBytesPerSec = 0L,
                                    localPath = targetFile.absolutePath,
                                    error = "Empty file received",
                                )
                                return@launch
                            }
                            finalizePartFile(partFile, targetFile)
                            val finalSize = targetFile.length().coerceAtLeast(downloaded)
                            knownTotals.remove(downloadId)
                            lastPercents.remove(downloadId)
                            emitProgress(
                                downloadId = downloadId,
                                status = "completed",
                                downloadedBytes = finalSize,
                                totalBytes = finalSize,
                                speedBytesPerSec = 0L,
                                localPath = targetFile.absolutePath,
                                progressPercent = 100,
                            )
                            return@launch
                        }
                    } catch (e: HttpStatusException) {
                        if ((e.code == 403 || e.code == 410) && !refreshed && !videoId.isNullOrBlank() && youtubeEngine != null) {
                            refreshed = true
                            val fresh = runCatching {
                                youtubeEngine.refreshDownloadUrls(
                                    videoId = videoId,
                                    format = effectiveFormat,
                                    resolution = resolution,
                                    bitrateKbps = bitrateKbps,
                                )
                            }.getOrNull()
                            val freshUrl = fresh?.get("url").orEmpty()
                            if (freshUrl.isNotEmpty()) {
                                activeUrl = freshUrl
                                val freshAudio = fresh?.get("muxAudioUrl").orEmpty()
                                if (freshAudio.isNotEmpty()) {
                                    activeMuxAudioUrl = freshAudio
                                }
                                continue
                            }
                        }
                        emitProgress(
                            downloadId = downloadId,
                            status = "failed",
                            downloadedBytes = bestExistingBytes(partFile, videoPartFile, audioPartFile),
                            totalBytes = knownTotals[downloadId] ?: resolvedTotal,
                            speedBytesPerSec = 0L,
                            localPath = targetFile.absolutePath,
                            error = "HTTP ${e.code}",
                            progressPercent = lastPercents[downloadId] ?: 0,
                        )
                        return@launch
                    }
                }
            } catch (_: CancellationException) {
                runCatching { muxTmpFile.delete() }
                emitProgress(
                    downloadId = downloadId,
                    status = "paused",
                    downloadedBytes = bestExistingBytes(partFile, videoPartFile, audioPartFile),
                    totalBytes = knownTotals[downloadId] ?: resolvedTotal,
                    speedBytesPerSec = 0L,
                    localPath = targetFile.absolutePath,
                    progressPercent = lastPercents[downloadId] ?: 0,
                )
            } catch (e: Exception) {
                runCatching { muxTmpFile.delete() }
                emitProgress(
                    downloadId = downloadId,
                    status = "failed",
                    downloadedBytes = bestExistingBytes(partFile, videoPartFile, audioPartFile),
                    totalBytes = knownTotals[downloadId] ?: resolvedTotal,
                    speedBytesPerSec = 0L,
                    localPath = targetFile.absolutePath,
                    error = e.message ?: "Download failed",
                    progressPercent = lastPercents[downloadId] ?: 0,
                )
            } finally {
                activeJobs.remove(downloadId)
            }
        }

        activeJobs[downloadId] = job
        return targetFile.absolutePath
    }

    private class HttpStatusException(val code: Int) : RuntimeException("HTTP $code")

    private fun bestExistingBytes(vararg files: File): Long =
        files.sumOf { if (it.exists()) it.length() else 0L }

    private fun monotonicPercent(downloadId: String, candidate: Int): Int {
        val clamped = candidate.coerceIn(0, 99)
        val prev = lastPercents[downloadId] ?: 0
        val next = maxOf(prev, clamped)
        lastPercents[downloadId] = next
        return next
    }

    /**
     * Downloads [streamUrl] into [partFile] using 2 MB HTTP `Range` chunks on
     * `googlevideo.com` URLs (matching [YoutubeChunkingDataSource] to avoid CDN
     * 403/throttling), resuming cleanly from any existing `.part` length.
     */
    private suspend fun downloadStreamToPart(
        downloadId: String,
        streamUrl: String,
        partFile: File,
        targetPath: String,
        progressScale: Double,
        progressOffset: Double,
        phaseLabel: String,
        baseExistingBytes: Long,
    ): Long? {
        val ctx = currentCoroutineContext()
        var downloaded = if (partFile.exists()) partFile.length() else 0L
        var totalLength = -1L
        val useChunking = streamUrl.contains("googlevideo.com", ignoreCase = true) &&
            !streamUrl.contains("range=", ignoreCase = true)
        var forcePlainGet = !useChunking

        var lastEmitTime = System.currentTimeMillis()
        var bytesSinceLastEmit = 0L

        while (ctx.isActive) {
            if (totalLength > 0L && downloaded >= totalLength) {
                break
            }

            val reqBuilder = Request.Builder().url(streamUrl)
            if (!forcePlainGet) {
                val chunkEnd = if (totalLength > 0L) {
                    minOf(downloaded + DOWNLOAD_CHUNK_BYTES - 1L, totalLength - 1L)
                } else {
                    downloaded + DOWNLOAD_CHUNK_BYTES - 1L
                }
                reqBuilder.header("Range", "bytes=$downloaded-$chunkEnd")
            } else if (downloaded > 0L) {
                reqBuilder.header("Range", "bytes=$downloaded-")
            }

            var retryPlain = false
            client.newCall(reqBuilder.build()).execute().use { response ->
                if (response.code == 416 && downloaded > 0L) {
                    totalLength = downloaded
                    return@use
                }

                // If a chunked Range request is rejected on an edge CDN node, fall back once to plain GET.
                if (!forcePlainGet && (response.code == 400 || response.code == 403) && downloaded == 0L) {
                    forcePlainGet = true
                    retryPlain = true
                    return@use
                }

                if (!response.isSuccessful && response.code != 206) {
                    throw HttpStatusException(response.code)
                }

                val isResumed = response.code == 206
                if (!isResumed && downloaded > 0L) {
                    // Server ignored Range and sent full file from byte 0.
                    downloaded = 0L
                }

                val body = response.body ?: return null
                val contentRangeTotal = response.header("Content-Range")
                    ?.substringAfter("/", "")
                    ?.trim()
                    ?.toLongOrNull()
                    ?.takeIf { it > 0L }
                val bodyLen = body.contentLength()
                if (totalLength <= 0L) {
                    totalLength = contentRangeTotal
                        ?: if (bodyLen > 0L) {
                            if (isResumed) downloaded + bodyLen else bodyLen
                        } else {
                            -1L
                        }
                    if (totalLength > 0L) {
                        // Estimate full combined total only once per phase accurately.
                        val estTotal = if (progressScale >= 0.98) {
                            totalLength
                        } else {
                            (baseExistingBytes + totalLength).coerceAtLeast(knownTotals[downloadId] ?: 0L)
                        }
                        knownTotals[downloadId] = estTotal
                        val bytesNeeded = (totalLength - downloaded).coerceAtLeast(0L) + (2L * 1024L * 1024L)
                        val usable = runCatching { partFile.parentFile?.usableSpace ?: Long.MAX_VALUE }
                            .getOrDefault(Long.MAX_VALUE)
                        if (usable in 1 until bytesNeeded) {
                            throw IllegalStateException("Not enough storage space")
                        }
                    }
                }

                FileOutputStream(partFile, isResumed && downloaded > 0L).use { output ->
                    val buffer = ByteArray(32 * 1024)
                    body.byteStream().use { input ->
                        while (ctx.isActive) {
                            val read = input.read(buffer)
                            if (read == -1) break
                            output.write(buffer, 0, read)
                            downloaded += read
                            bytesSinceLastEmit += read

                            val now = System.currentTimeMillis()
                            val elapsed = now - lastEmitTime
                            if (elapsed >= 250L) {
                                val speed = (bytesSinceLastEmit * 1000L) / elapsed.coerceAtLeast(1L)
                                val realDone = baseExistingBytes + downloaded
                                val rawFrac = if (totalLength > 0L) {
                                    (progressOffset + (downloaded.toDouble() / totalLength.toDouble()) * progressScale)
                                        .coerceIn(0.0, 0.99)
                                } else {
                                    progressOffset.coerceIn(0.0, 0.99)
                                }
                                val pct = monotonicPercent(downloadId, (rawFrac * 100.0).toInt())
                                val reportedTotal = if (pct > 0 && realDone > 0L) {
                                    maxOf(baseExistingBytes + totalLength.coerceAtLeast(0L), (realDone * 100L) / pct.toLong())
                                } else {
                                    knownTotals[downloadId] ?: 0L
                                }
                                emitProgress(
                                    downloadId = downloadId,
                                    status = "downloading",
                                    downloadedBytes = realDone,
                                    totalBytes = reportedTotal,
                                    speedBytesPerSec = speed,
                                    localPath = targetPath,
                                    progressPercent = pct,
                                    phaseLabel = phaseLabel,
                                )
                                lastEmitTime = now
                                bytesSinceLastEmit = 0L
                            }
                        }
                    }
                    output.flush()
                }

                if (forcePlainGet) {
                    totalLength = downloaded
                } else if (totalLength <= 0L && bodyLen in 1 until DOWNLOAD_CHUNK_BYTES) {
                    totalLength = downloaded
                }
            }

            if (retryPlain) continue
        }

        // Emit end-of-phase tick cleanly so UI reflects exact boundary (e.g., 72% after video, 90% after audio).
        if (ctx.isActive) {
            val endPct = monotonicPercent(downloadId, ((progressOffset + progressScale) * 100.0).toInt())
            val realDone = baseExistingBytes + downloaded
            emitProgress(
                downloadId = downloadId,
                status = "downloading",
                downloadedBytes = realDone,
                totalBytes = maxOf(knownTotals[downloadId] ?: 0L, realDone),
                speedBytesPerSec = 0L,
                localPath = targetPath,
                progressPercent = endPct,
                phaseLabel = phaseLabel,
            )
        }

        return downloaded
    }

    /**
     * Lossless native Android MP4 remuxing (zero re-encoding, timestamp-interleaved).
     *
     * Fixes v1.6.1 stall at 100%: previously ALL video samples were written before
     * ANY audio sample, forcing MediaMuxer to buffer the entire track in RAM and
     * stall massively on long videos. Interleaving samples by presentationTimeUs
     * keeps memory flat and finishes long HD videos in seconds.
     */
    private suspend fun muxMp4Files(
        downloadId: String,
        videoFile: File,
        audioFile: File,
        outputFile: File,
        targetPath: String,
        combinedBytes: Long,
    ) {
        val ctx = currentCoroutineContext()
        if (outputFile.exists()) outputFile.delete()
        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        try {
            videoExtractor.setDataSource(videoFile.absolutePath)
            audioExtractor.setDataSource(audioFile.absolutePath)

            val vTrackIndex = findTrackIndex(videoExtractor, "video/")
                ?: throw IllegalStateException("No video track found to mux")
            val aTrackIndex = findTrackIndex(audioExtractor, "audio/")
                ?: throw IllegalStateException("No audio track found to mux")

            videoExtractor.selectTrack(vTrackIndex)
            audioExtractor.selectTrack(aTrackIndex)

            val vFormat = videoExtractor.getTrackFormat(vTrackIndex)
            val aFormat = audioExtractor.getTrackFormat(aTrackIndex)

            val vDurUs = safeDurationUs(vFormat)
            val aDurUs = safeDurationUs(aFormat)
            val totalDurationUs = maxOf(vDurUs, aDurUs)

            muxer = MediaMuxer(outputFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val outVideoTrack = muxer.addTrack(vFormat)
            val outAudioTrack = muxer.addTrack(aFormat)
            muxer.start()

            var bufferCapacity = maxOf(
                safeMaxInputSize(vFormat),
                safeMaxInputSize(aFormat),
                1024 * 1024,
            ).coerceAtMost(4 * 1024 * 1024)
            var buffer = ByteBuffer.allocateDirect(bufferCapacity)
            val info = MediaCodec.BufferInfo()

            var videoDone = false
            var audioDone = false
            var lastVideoPts = -1L
            var lastAudioPts = -1L
            var lastEmitMs = System.currentTimeMillis()
            var lastWrittenPtsUs = 0L

            while (ctx.isActive && (!videoDone || !audioDone)) {
                val vPts = if (!videoDone) videoExtractor.sampleTime else Long.MAX_VALUE
                val aPts = if (!audioDone) audioExtractor.sampleTime else Long.MAX_VALUE

                if (vPts < 0L && !videoDone) {
                    if (!videoExtractor.advance()) {
                        videoDone = true
                    }
                    continue
                }
                if (aPts < 0L && !audioDone) {
                    if (!audioExtractor.advance()) {
                        audioDone = true
                    }
                    continue
                }

                val pickVideo = if (videoDone) {
                    false
                } else if (audioDone) {
                    true
                } else {
                    vPts <= aPts
                }

                val extractor = if (pickVideo) videoExtractor else audioExtractor
                val outTrack = if (pickVideo) outVideoTrack else outAudioTrack
                val rawPts = if (pickVideo) vPts else aPts

                buffer.clear()
                val sampleSize = try {
                    extractor.readSampleData(buffer, 0)
                } catch (_: IllegalArgumentException) {
                    // Grow buffer safely (up to 8 MB) for unexpectedly large HD keyframes.
                    if (bufferCapacity >= 8 * 1024 * 1024) {
                        throw IllegalStateException("Video keyframe exceeds mux buffer")
                    }
                    bufferCapacity = (bufferCapacity * 2).coerceAtMost(8 * 1024 * 1024)
                    buffer = ByteBuffer.allocateDirect(bufferCapacity)
                    extractor.readSampleData(buffer, 0)
                }

                if (sampleSize < 0) {
                    if (pickVideo) videoDone = true else audioDone = true
                    continue
                }

                val safePts = if (pickVideo) {
                    val s = if (lastVideoPts >= 0L && rawPts < lastVideoPts) lastVideoPts + 1L else rawPts
                    lastVideoPts = s
                    s
                } else {
                    val s = if (lastAudioPts >= 0L && rawPts < lastAudioPts) lastAudioPts + 1L else rawPts
                    lastAudioPts = s
                    s
                }

                info.offset = 0
                info.size = sampleSize
                info.presentationTimeUs = safePts
                info.flags = if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                } else {
                    0
                }

                muxer.writeSampleData(outTrack, buffer, info)
                if (safePts > lastWrittenPtsUs) lastWrittenPtsUs = safePts

                val advanced = extractor.advance()
                if (!advanced) {
                    if (pickVideo) videoDone = true else audioDone = true
                }

                val now = System.currentTimeMillis()
                if (now - lastEmitMs >= 350L) {
                    val muxFrac = if (totalDurationUs > 0L) {
                        (lastWrittenPtsUs.toDouble() / totalDurationUs.toDouble()).coerceIn(0.0, 1.0)
                    } else {
                        0.5
                    }
                    val pct = monotonicPercent(downloadId, (90.0 + muxFrac * 9.0).toInt())
                    emitProgress(
                        downloadId = downloadId,
                        status = "muxing",
                        downloadedBytes = combinedBytes,
                        totalBytes = combinedBytes,
                        speedBytesPerSec = 0L,
                        localPath = targetPath,
                        progressPercent = pct,
                        phaseLabel = "Merging video & audio…",
                    )
                    lastEmitMs = now
                }
            }

            if (ctx.isActive) {
                muxer.stop()
            }
        } finally {
            runCatching { muxer?.release() }
            runCatching { videoExtractor.release() }
            runCatching { audioExtractor.release() }
        }
    }

    private fun findTrackIndex(extractor: MediaExtractor, mimePrefix: String): Int? {
        for (i in 0 until extractor.trackCount) {
            val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME).orEmpty()
            if (mime.startsWith(mimePrefix)) return i
        }
        return null
    }

    private fun safeDurationUs(format: MediaFormat): Long {
        return runCatching {
            if (format.containsKey(MediaFormat.KEY_DURATION)) {
                format.getLong(MediaFormat.KEY_DURATION)
            } else {
                0L
            }
        }.getOrDefault(0L).coerceAtLeast(0L)
    }

    private fun safeMaxInputSize(format: MediaFormat): Int {
        return runCatching {
            if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
            } else {
                0
            }
        }.getOrDefault(0)
    }

    /** Writes a standard `.m3u` playlist manifest atomically inside a downloaded list folder. */
    fun writePlaylistManifest(folderName: String, entries: List<Map<String, String>>): String? {
        return runCatching {
            val dir = resolveListFolder(folderName)
            val safeName = sanitizeFolderName(folderName)
            val m3uFile = File(dir, "$safeName.m3u")
            val tmpFile = File(dir, "$safeName.m3u.tmp")
            val content = buildString {
                appendLine("#EXTM3U")
                for (entry in entries) {
                    val rawFile = entry["fileName"].orEmpty()
                    if (rawFile.isBlank()) continue
                    val safeFile = sanitizeFileName(rawFile)
                    val safeTitle = entry["title"].orEmpty()
                        .replace(Regex("[\\r\\n]+"), " ")
                        .trim()
                    val dur = entry["durationSeconds"]?.toIntOrNull() ?: -1
                    appendLine("#EXTINF:$dur,$safeTitle")
                    appendLine(safeFile)
                }
            }
            tmpFile.writeText(content, Charsets.UTF_8)
            finalizePartFile(tmpFile, m3uFile)
            m3uFile.absolutePath
        }.getOrNull()
    }

    /**
     * Atomically writes a `.srt` or `.txt` subtitle file next to a downloaded
     * video/list (or inside `subtitles/` when no downloaded file path exists).
     */
    fun saveSubtitleFile(
        baseFileName: String,
        content: String,
        extension: String,
        category: String = "subtitles",
        folderName: String? = null,
        siblingMediaPath: String? = null,
    ): String? {
        return runCatching {
            val safeExt = when (extension.lowercase()) {
                "txt" -> "txt"
                else -> "srt"
            }
            val targetDir = if (!siblingMediaPath.isNullOrBlank()) {
                val mediaParent = File(siblingMediaPath).parentFile
                if (mediaParent != null && (mediaParent.exists() || mediaParent.mkdirs()) && mediaParent.canWrite()) {
                    mediaParent
                } else {
                    resolveTargetFile(category = category, fileName = "x.$safeExt", folderName = folderName).parentFile!!
                }
            } else {
                resolveTargetFile(category = category, fileName = "x.$safeExt", folderName = folderName).parentFile!!
            }
            val rawName = if (baseFileName.endsWith(".$safeExt", ignoreCase = true)) {
                baseFileName
            } else {
                "${baseFileName.substringBeforeLast('.')}.$safeExt"
            }
            val finalFile = File(targetDir, sanitizeFileName(rawName))
            val tmpFile = File(targetDir, "${finalFile.name}.tmp")
            tmpFile.writeText(content, Charsets.UTF_8)
            finalizePartFile(tmpFile, finalFile)
            finalFile.absolutePath
        }.getOrNull()
    }

    fun probePartialBytes(
        fileName: String,
        category: String,
        folderName: String? = null,
    ): Map<String, Any> {
        val targetFile = resolveTargetFile(
            category = category,
            fileName = fileName,
            folderName = folderName,
        )
        val completed = targetFile.exists() && targetFile.length() > 0L
        val finalBytes = if (completed) targetFile.length() else 0L
        val parent = targetFile.parentFile
        val partBytes = listOf(".part", ".video.part", ".audio.part").sumOf { suffix ->
            val f = File(parent, "${targetFile.name}$suffix")
            if (f.exists()) f.length() else 0L
        }
        return mapOf(
            "exists" to (completed || partBytes > 0L),
            "completed" to completed,
            "localPath" to targetFile.absolutePath,
            "finalBytes" to finalBytes,
            "partialBytes" to partBytes,
        )
    }

    fun isWifiConnected(): Boolean {
        return runCatching {
            val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return@runCatching false
            val network = cm.activeNetwork ?: return@runCatching false
            val caps = cm.getNetworkCapabilities(network) ?: return@runCatching false
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ||
                !cm.isActiveNetworkMetered
        }.getOrDefault(false)
    }

    private fun resolveAutoBackupFile(): File {
        val root = getEffectiveDownloadDir()
        val backupDir = File(root, "backups")
        if (!backupDir.exists()) backupDir.mkdirs()
        return File(backupDir, AUTO_BACKUP_FILE_NAME)
    }

    /**
     * Atomically writes the JSON backup to `<effectiveDownloadDir>/backups/onda_auto_backup.json`
     * with `.tmp` -> `.bak` rotation so uninstalling/reinstalling debug-signed APKs
     * never loses user lists, history, channels, notes, settings, or unfinished downloads.
     */
    fun writeAutoBackup(content: String): String? {
        if (content.isBlank()) return null
        return runCatching {
            val target = resolveAutoBackupFile()
            val dir = target.parentFile ?: return@runCatching null
            if (!dir.exists() && !dir.mkdirs()) return@runCatching null
            val tmp = File(dir, "${target.name}.tmp")
            val bak = File(dir, "${target.name}.bak")
            tmp.writeText(content, Charsets.UTF_8)
            if (target.exists() && target.length() > 2L) {
                runCatching {
                    target.copyTo(bak, overwrite = true)
                }
            }
            finalizePartFile(tmp, target)
            target.absolutePath
        }.getOrNull()
    }

    fun readAutoBackup(): String? {
        return runCatching {
            val target = resolveAutoBackupFile()
            val bak = File(target.parentFile, "${target.name}.bak")
            val primaryText = if (target.exists() && target.length() > 2L) {
                runCatching { target.readText(Charsets.UTF_8) }.getOrNull()
            } else {
                null
            }
            if (!primaryText.isNullOrBlank() && primaryText.trimStart().startsWith("{")) {
                return@runCatching primaryText
            }
            val bakText = if (bak.exists() && bak.length() > 2L) {
                runCatching { bak.readText(Charsets.UTF_8) }.getOrNull()
            } else {
                null
            }
            if (!bakText.isNullOrBlank() && bakText.trimStart().startsWith("{")) {
                bakText
            } else {
                null
            }
        }.getOrNull()
    }

    fun findCompanionSubtitle(mediaPath: String): String? {
        if (mediaPath.isBlank()) return null
        return runCatching {
            val mediaFile = File(mediaPath)
            val parent = mediaFile.parentFile ?: return@runCatching null
            if (!parent.exists() || !parent.isDirectory) return@runCatching null
            val stem = mediaFile.nameWithoutExtension
            val exact = File(parent, "$stem.srt")
            if (exact.exists() && exact.length() > 0L) return@runCatching exact.absolutePath
            parent.listFiles()
                ?.firstOrNull { f ->
                    f.isFile &&
                        f.extension.equals("srt", ignoreCase = true) &&
                        (f.nameWithoutExtension.equals(stem, ignoreCase = true) ||
                            f.nameWithoutExtension.startsWith("${stem}_", ignoreCase = true) ||
                            f.nameWithoutExtension.startsWith("$stem.", ignoreCase = true))
                }
                ?.absolutePath
        }.getOrNull()
    }

    fun pauseDownload(downloadId: String) {
        activeJobs.remove(downloadId)?.cancel()
    }

    fun deleteDownload(downloadId: String, localPath: String?): Boolean {
        activeJobs.remove(downloadId)?.cancel()
        knownTotals.remove(downloadId)
        lastPercents.remove(downloadId)
        if (localPath.isNullOrBlank()) return true
        val file = File(localPath)
        val parent = file.parentFile
        listOf(".part", ".video.part", ".audio.part", ".mux.tmp").forEach { suffix ->
            val tmp = File(parent, "${file.name}$suffix")
            if (tmp.exists()) runCatching { tmp.delete() }
        }
        return !file.exists() || file.delete()
    }

    fun release() {
        released = true
        scope.cancel()
        activeJobs.clear()
        knownTotals.clear()
        lastPercents.clear()
        mainHandler.removeCallbacksAndMessages(null)
        eventSink = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun finalizePartFile(partFile: File, targetFile: File) {
        if (!partFile.exists()) return
        if (targetFile.exists()) targetFile.delete()
        if (!partFile.renameTo(targetFile)) {
            partFile.copyTo(targetFile, overwrite = true)
            partFile.delete()
        }
    }

    private fun resolveListFolder(folderName: String): File {
        val safeFolder = sanitizeFolderName(folderName)
        val root = getEffectiveDownloadDir()
        val candidate = File(File(root, "lists"), safeFolder)
        if ((candidate.exists() || candidate.mkdirs()) && candidate.canWrite()) {
            return candidate
        }
        val fallback = File(File(context.getExternalFilesDir(null) ?: context.filesDir, "Onda/lists"), safeFolder)
        if (!fallback.exists()) fallback.mkdirs()
        return fallback
    }

    private fun resolveTargetFile(
        category: String,
        fileName: String,
        folderName: String? = null,
    ): File {
        val baseDir = if (!folderName.isNullOrBlank()) {
            resolveListFolder(folderName)
        } else {
            val safeCategory = category.replace(Regex("[^a-zA-Z0-9_-]"), "").ifEmpty { "general" }
            val root = getEffectiveDownloadDir()
            val dir = if (autoSubfolders) File(root, safeCategory) else root
            if (!dir.exists()) dir.mkdirs()
            dir
        }

        val safeFileName = sanitizeFileName(fileName)
        return File(baseDir, safeFileName)
    }

    /** Preserves Unicode/Arabic letters while blocking path traversal & reserved chars. */
    private fun sanitizeFolderName(raw: String): String {
        val cleaned = raw
            .replace("..", "")
            .replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()
            .trim('.', ' ')
            .take(60)
        return cleaned.ifEmpty { "playlist" }
    }

    private fun sanitizeFileName(raw: String): String {
        val dot = raw.lastIndexOf('.')
        val ext = if (dot in 1 until raw.length - 1) {
            raw.substring(dot + 1).replace(Regex("[^a-zA-Z0-9]"), "").take(8)
        } else {
            "m4a"
        }
        val stem = (if (dot > 0) raw.substring(0, dot) else raw)
            .replace("..", "")
            .replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_")
            .replace(Regex("\\s+"), "_")
            .trim('.', '_', ' ')
            .take(110)
            .ifEmpty { "onda_media" }
        return "$stem.$ext"
    }

    private fun emitProgress(
        downloadId: String,
        status: String,
        downloadedBytes: Long,
        totalBytes: Long,
        speedBytesPerSec: Long,
        localPath: String,
        error: String? = null,
        progressPercent: Int? = null,
        phaseLabel: String? = null,
    ) {
        if (released || eventSink == null) return
        val payload = mapOf(
            "downloadId" to downloadId,
            "status" to status,
            "downloadedBytes" to downloadedBytes,
            "totalBytes" to totalBytes,
            "speedBytesPerSec" to speedBytesPerSec,
            "localPath" to localPath,
            "error" to error,
            "progressPercent" to progressPercent,
            "phaseLabel" to phaseLabel,
        )
        mainHandler.post {
            if (!released) {
                eventSink?.success(payload)
            }
        }
    }

    companion object {
        private const val DOWNLOAD_CHUNK_BYTES = 2L * 1024L * 1024L // 2 MB fast burst chunks
        const val AUTO_BACKUP_FILE_NAME = "onda_auto_backup.json"
    }
}
