package com.onda.onda.engine

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/**
 * Native Kotlin Coroutines + OkHttp media download engine.
 * Preserves totalBytes on pause/error, handles HTTP 416 completed files cleanly,
 * matches extractor User-Agent headers, and guards all callbacks after release.
 */
class NativeDownloadEngine(
    private val context: Context,
) : EventChannel.StreamHandler {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val activeJobs = ConcurrentHashMap<String, Job>()
    private val knownTotals = ConcurrentHashMap<String, Long>()
    private val client = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .followRedirects(true)
        .followSslRedirects(true)
        .build()

    @Volatile
    private var released = false
    private var eventSink: EventChannel.EventSink? = null

    fun startDownload(
        downloadId: String,
        streamUrl: String,
        fileName: String,
        category: String,
    ): String {
        val targetFile = resolveTargetFile(category = category, fileName = fileName)

        activeJobs.remove(downloadId)?.cancel()
        val job = scope.launch {
            var resolvedTotal = knownTotals[downloadId] ?: 0L
            try {
                val existingBytes = if (targetFile.exists()) targetFile.length() else 0L
                val requestBuilder = Request.Builder()
                    .url(streamUrl)
                    .addHeader("User-Agent", OndaOkHttpDownloader.USER_AGENT)

                if (existingBytes > 0L) {
                    requestBuilder.addHeader("Range", "bytes=$existingBytes-")
                }

                client.newCall(requestBuilder.build()).execute().use { response ->
                    // File already completely downloaded on disk
                    if (response.code == 416 && existingBytes > 0L) {
                        emitProgress(
                            downloadId = downloadId,
                            status = "completed",
                            downloadedBytes = existingBytes,
                            totalBytes = existingBytes,
                            speedBytesPerSec = 0L,
                            localPath = targetFile.absolutePath,
                        )
                        return@launch
                    }

                    if (!response.isSuccessful && response.code != 206) {
                        emitProgress(
                            downloadId = downloadId,
                            status = "failed",
                            downloadedBytes = existingBytes,
                            totalBytes = resolvedTotal,
                            speedBytesPerSec = 0L,
                            localPath = targetFile.absolutePath,
                            error = "HTTP ${response.code}",
                        )
                        return@launch
                    }

                    val isResumed = response.code == 206
                    val body = response.body ?: return@launch
                    val contentLength = body.contentLength()
                    resolvedTotal = if (contentLength > 0L) {
                        if (isResumed) existingBytes + contentLength else contentLength
                    } else {
                        resolvedTotal
                    }
                    if (resolvedTotal > 0L) {
                        knownTotals[downloadId] = resolvedTotal
                    }

                    var downloaded = if (isResumed) existingBytes else 0L
                    var lastEmitTime = System.currentTimeMillis()
                    var bytesSinceLastEmit = 0L

                    FileOutputStream(targetFile, isResumed).use { output ->
                        val buffer = ByteArray(32 * 1024)
                        body.byteStream().use { input ->
                            while (isActive) {
                                val read = input.read(buffer)
                                if (read == -1) break
                                output.write(buffer, 0, read)
                                downloaded += read
                                bytesSinceLastEmit += read

                                val now = System.currentTimeMillis()
                                val elapsed = now - lastEmitTime
                                if (elapsed >= 250L) {
                                    val speed = (bytesSinceLastEmit * 1000L) / elapsed.coerceAtLeast(1L)
                                    emitProgress(
                                        downloadId = downloadId,
                                        status = "downloading",
                                        downloadedBytes = downloaded,
                                        totalBytes = resolvedTotal,
                                        speedBytesPerSec = speed,
                                        localPath = targetFile.absolutePath,
                                    )
                                    lastEmitTime = now
                                    bytesSinceLastEmit = 0L
                                }
                            }
                        }
                    }

                    if (isActive) {
                        knownTotals.remove(downloadId)
                        emitProgress(
                            downloadId = downloadId,
                            status = "completed",
                            downloadedBytes = downloaded,
                            totalBytes = if (resolvedTotal > 0L) resolvedTotal else downloaded,
                            speedBytesPerSec = 0L,
                            localPath = targetFile.absolutePath,
                        )
                    }
                }
            } catch (_: CancellationException) {
                emitProgress(
                    downloadId = downloadId,
                    status = "paused",
                    downloadedBytes = if (targetFile.exists()) targetFile.length() else 0L,
                    totalBytes = resolvedTotal,
                    speedBytesPerSec = 0L,
                    localPath = targetFile.absolutePath,
                )
            } catch (e: Exception) {
                emitProgress(
                    downloadId = downloadId,
                    status = "failed",
                    downloadedBytes = if (targetFile.exists()) targetFile.length() else 0L,
                    totalBytes = resolvedTotal,
                    speedBytesPerSec = 0L,
                    localPath = targetFile.absolutePath,
                    error = e.message ?: "Download failed",
                )
            } finally {
                activeJobs.remove(downloadId)
            }
        }

        activeJobs[downloadId] = job
        return targetFile.absolutePath
    }

    fun pauseDownload(downloadId: String) {
        activeJobs.remove(downloadId)?.cancel()
    }

    fun deleteDownload(downloadId: String, localPath: String?): Boolean {
        activeJobs.remove(downloadId)?.cancel()
        knownTotals.remove(downloadId)
        if (localPath.isNullOrBlank()) return true
        val file = File(localPath)
        return !file.exists() || file.delete()
    }

    fun release() {
        released = true
        scope.cancel()
        activeJobs.clear()
        knownTotals.clear()
        mainHandler.removeCallbacksAndMessages(null)
        eventSink = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun resolveTargetFile(category: String, fileName: String): File {
        val safeCategory = category.replace(Regex("[^a-zA-Z0-9_-]"), "").ifEmpty { "general" }
        val safeFileName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
            .trimStart('.')
            .ifEmpty { "onda_media.m4a" }
            .take(120)
        val baseDir = File(context.getExternalFilesDir(null) ?: context.filesDir, "Onda/$safeCategory")
        if (!baseDir.exists()) {
            baseDir.mkdirs()
        }
        return File(baseDir, safeFileName)
    }

    private fun emitProgress(
        downloadId: String,
        status: String,
        downloadedBytes: Long,
        totalBytes: Long,
        speedBytesPerSec: Long,
        localPath: String,
        error: String? = null,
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
        )
        mainHandler.post {
            if (!released) {
                eventSink?.success(payload)
            }
        }
    }
}
