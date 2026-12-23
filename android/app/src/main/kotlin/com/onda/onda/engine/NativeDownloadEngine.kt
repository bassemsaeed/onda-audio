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
import okhttp3.Request
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ConcurrentHashMap

/**
 * Native Kotlin Coroutines + OkHttp media download engine.
 *
 * Reliability features:
 * - Writes to `.part` temp file and atomically renames on completion (no corrupt half-files)
 * - Supports custom list subfolders (`<root>/lists/<SafeUnicodeFolderName>/`) preserving Arabic names
 * - Path-traversal-safe filename & folder sanitization with fallback to app-private storage
 * - Generates `.m3u` playlist manifests inside downloaded list folders
 * - Preserves totalBytes on pause/error, handles HTTP 416 completed files cleanly
 */
class NativeDownloadEngine(
    private val context: Context,
) : EventChannel.StreamHandler {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val activeJobs = ConcurrentHashMap<String, Job>()
    private val knownTotals = ConcurrentHashMap<String, Long>()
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
    ): String {
        val targetFile = resolveTargetFile(
            category = category,
            fileName = fileName,
            folderName = folderName,
        )
        val partFile = File(targetFile.parentFile, "${targetFile.name}.part")

        activeJobs.remove(downloadId)?.cancel()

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
                )
            }
            return targetFile.absolutePath
        }

        val job = scope.launch {
            var resolvedTotal = knownTotals[downloadId] ?: 0L
            try {
                val existingBytes = if (partFile.exists()) partFile.length() else 0L
                val requestBuilder = Request.Builder()
                    .url(streamUrl)
                    .addHeader("User-Agent", OndaHttpClient.USER_AGENT)

                if (existingBytes > 0L) {
                    requestBuilder.addHeader("Range", "bytes=$existingBytes-")
                }

                client.newCall(requestBuilder.build()).execute().use { response ->
                    if (response.code == 416 && existingBytes > 0L) {
                        finalizePartFile(partFile, targetFile)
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
                        val bytesNeeded = (resolvedTotal - existingBytes).coerceAtLeast(0L) + (2L * 1024L * 1024L)
                        val usable = runCatching { targetFile.parentFile?.usableSpace ?: Long.MAX_VALUE }
                            .getOrDefault(Long.MAX_VALUE)
                        if (usable in 1 until bytesNeeded) {
                            emitProgress(
                                downloadId = downloadId,
                                status = "failed",
                                downloadedBytes = existingBytes,
                                totalBytes = resolvedTotal,
                                speedBytesPerSec = 0L,
                                localPath = targetFile.absolutePath,
                                error = "Not enough storage space",
                            )
                            return@launch
                        }
                    }

                    var downloaded = if (isResumed) existingBytes else 0L
                    var lastEmitTime = System.currentTimeMillis()
                    var bytesSinceLastEmit = 0L

                    FileOutputStream(partFile, isResumed).use { output ->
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
                        output.flush()
                    }

                    if (isActive) {
                        val finalSize = if (resolvedTotal > 0L) resolvedTotal else downloaded
                        if (downloaded <= 0L) {
                            emitProgress(
                                downloadId = downloadId,
                                status = "failed",
                                downloadedBytes = 0L,
                                totalBytes = finalSize,
                                speedBytesPerSec = 0L,
                                localPath = targetFile.absolutePath,
                                error = "Empty file received",
                            )
                            return@launch
                        }
                        finalizePartFile(partFile, targetFile)
                        knownTotals.remove(downloadId)
                        emitProgress(
                            downloadId = downloadId,
                            status = "completed",
                            downloadedBytes = downloaded,
                            totalBytes = finalSize,
                            speedBytesPerSec = 0L,
                            localPath = targetFile.absolutePath,
                        )
                    }
                }
            } catch (_: CancellationException) {
                emitProgress(
                    downloadId = downloadId,
                    status = "paused",
                    downloadedBytes = if (partFile.exists()) partFile.length() else 0L,
                    totalBytes = resolvedTotal,
                    speedBytesPerSec = 0L,
                    localPath = targetFile.absolutePath,
                )
            } catch (e: Exception) {
                emitProgress(
                    downloadId = downloadId,
                    status = "failed",
                    downloadedBytes = if (partFile.exists()) partFile.length() else 0L,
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

    fun pauseDownload(downloadId: String) {
        activeJobs.remove(downloadId)?.cancel()
    }

    fun deleteDownload(downloadId: String, localPath: String?): Boolean {
        activeJobs.remove(downloadId)?.cancel()
        knownTotals.remove(downloadId)
        if (localPath.isNullOrBlank()) return true
        val file = File(localPath)
        val part = File(file.parentFile, "${file.name}.part")
        if (part.exists()) runCatching { part.delete() }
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
