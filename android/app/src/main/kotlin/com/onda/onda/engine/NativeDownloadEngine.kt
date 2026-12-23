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
 * Supports downloading any YouTube audio or video stream, organized by
 * content category (lecture, podcast, video, fun), with HTTP Range resume
 * and real-time byte-level telemetry pushed to Flutter over an EventChannel.
 */
class NativeDownloadEngine(
    private val context: Context,
) : EventChannel.StreamHandler {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val activeJobs = ConcurrentHashMap<String, Job>()
    private val client = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .followRedirects(true)
        .build()

    private var eventSink: EventChannel.EventSink? = null

    fun startDownload(
        downloadId: String,
        streamUrl: String,
        fileName: String,
        category: String,
    ): String {
        val targetFile = resolveTargetFile(category = category, fileName = fileName)

        activeJobs[downloadId]?.cancel()
        val job = scope.launch {
            try {
                val existingBytes = if (targetFile.exists()) targetFile.length() else 0L
                val requestBuilder = Request.Builder()
                    .url(streamUrl)
                    .addHeader("User-Agent", "OndaAudio/1.0 (Android)")

                if (existingBytes > 0L) {
                    requestBuilder.addHeader("Range", "bytes=$existingBytes-")
                }

                client.newCall(requestBuilder.build()).execute().use { response ->
                    if (!response.isSuccessful && response.code != 206) {
                        emitProgress(
                            downloadId = downloadId,
                            status = "failed",
                            downloadedBytes = existingBytes,
                            totalBytes = 0L,
                            speedBytesPerSec = 0L,
                            localPath = targetFile.absolutePath,
                            error = "HTTP ${response.code}",
                        )
                        return@launch
                    }

                    val isResumed = response.code == 206
                    val body = response.body ?: return@launch
                    val contentLength = body.contentLength()
                    val totalBytes = if (contentLength > 0L) {
                        if (isResumed) existingBytes + contentLength else contentLength
                    } else {
                        0L
                    }

                    var downloaded = if (isResumed) existingBytes else 0L
                    var lastEmitTime = System.currentTimeMillis()
                    var bytesSinceLastEmit = 0L

                    FileOutputStream(targetFile, isResumed).use { output ->
                        val buffer = ByteArray(16 * 1024)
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
                                        totalBytes = totalBytes,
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
                        emitProgress(
                            downloadId = downloadId,
                            status = "completed",
                            downloadedBytes = downloaded,
                            totalBytes = if (totalBytes > 0L) totalBytes else downloaded,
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
                    totalBytes = 0L,
                    speedBytesPerSec = 0L,
                    localPath = targetFile.absolutePath,
                )
            } catch (e: Exception) {
                emitProgress(
                    downloadId = downloadId,
                    status = "failed",
                    downloadedBytes = if (targetFile.exists()) targetFile.length() else 0L,
                    totalBytes = 0L,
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
        if (localPath.isNullOrBlank()) return true
        val file = File(localPath)
        return !file.exists() || file.delete()
    }

    fun release() {
        scope.cancel()
        activeJobs.clear()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun resolveTargetFile(category: String, fileName: String): File {
        val safeCategory = category.replace(Regex("[^a-zA-Z0-9_-]"), "").ifEmpty { "general" }
        val safeFileName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_").take(120)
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
        val sink = eventSink ?: return
        val payload = mapOf(
            "downloadId" to downloadId,
            "status" to status,
            "downloadedBytes" to downloadedBytes,
            "totalBytes" to totalBytes,
            "speedBytesPerSec" to speedBytesPerSec,
            "localPath" to localPath,
            "error" to error,
        )
        mainHandler.post { sink.success(payload) }
    }
}
