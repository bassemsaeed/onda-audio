package com.onda.onda

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.onda.onda.engine.NativeAudioEngine
import com.onda.onda.engine.NativeDownloadEngine
import com.onda.onda.engine.OndaDataSaverConfig
import com.onda.onda.engine.OndaEngineRegistry
import com.onda.onda.engine.OndaStreamCache
import com.onda.onda.engine.OndaVideoActivity
import com.onda.onda.engine.SecureKeyStore
import com.onda.onda.engine.SubtitleEngine
import com.onda.onda.engine.YoutubeExtractorEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {

    private val bridgeScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var activeSearchJob: Job? = null

    private var pendingExportContent: String? = null
    private var pendingExportResult: SafeResult? = null
    private var pendingImportResult: SafeResult? = null
    private var pendingFolderResult: SafeResult? = null
    private var pendingVideoResult: SafeResult? = null
    private var pendingSharedUrl: String? = null
    private var intentEventSink: EventChannel.EventSink? = null

    private lateinit var youtubeEngine: YoutubeExtractorEngine
    private lateinit var audioEngine: NativeAudioEngine
    private lateinit var downloadEngine: NativeDownloadEngine
    private lateinit var subtitleEngine: SubtitleEngine

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        OndaDataSaverConfig.hydrate(this)
        enableHighRefreshRate()
        requestNotificationPermissionIfNeeded()
        captureIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureIncomingIntent(intent)
    }

    private fun captureIncomingIntent(incoming: Intent?) {
        if (incoming == null) return
        val raw = when (incoming.action) {
            Intent.ACTION_SEND -> incoming.getStringExtra(Intent.EXTRA_TEXT)
            Intent.ACTION_VIEW -> incoming.dataString
            else -> null
        } ?: return

        val url = extractAllowedYoutubeUrl(raw) ?: return
        val sink = intentEventSink
        if (sink != null) {
            sink.success(url)
        } else {
            pendingSharedUrl = url
        }
    }

    private fun extractAllowedYoutubeUrl(text: String): String? {
        val regex = Regex(
            "https?://(?:www\\.|m\\.|music\\.)?(?:youtube\\.com|youtu\\.be)/[^\\s<>\"']+",
            RegexOption.IGNORE_CASE,
        )
        return regex.find(text)?.value?.trimEnd('.', ',', ';', ')', ']')
    }

    private fun enableHighRefreshRate() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val currentDisplay = display ?: return
            val bestMode = currentDisplay.supportedModes
                .maxByOrNull { it.refreshRate } ?: return
            val params = window.attributes
            params.preferredDisplayModeId = bestMode.modeId
            window.attributes = params
        }
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQ_POST_NOTIFICATIONS,
                )
            }
        }
    }

    private fun safeReply(result: MethodChannel.Result): SafeResult = SafeResult(result)

    private class SafeResult(private val delegate: MethodChannel.Result) {
        private val replied = AtomicBoolean(false)

        fun success(value: Any?) {
            if (replied.compareAndSet(false, true)) {
                delegate.success(value)
            }
        }

        fun error(code: String, message: String?, details: Any? = null) {
            if (replied.compareAndSet(false, true)) {
                delegate.error(code, message, details)
            }
        }
    }

    @Deprecated("Handled via Activity result for SAF pickers")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        when (requestCode) {
            REQ_EXPORT_BACKUP -> {
                val reply = pendingExportResult
                val payload = pendingExportContent
                pendingExportResult = null
                pendingExportContent = null
                if (reply == null) return

                if (resultCode == Activity.RESULT_OK && data?.data != null && payload != null) {
                    val uri = data.data!!
                    runCatching {
                        contentResolver.openOutputStream(uri)?.use { out ->
                            out.write(payload.toByteArray(Charsets.UTF_8))
                            out.flush()
                        }
                        reply.success(uri.toString())
                    }.onFailure { e ->
                        reply.error("EXPORT_ERROR", e.message)
                    }
                } else {
                    reply.success(null)
                }
            }

            REQ_IMPORT_BACKUP -> {
                val reply = pendingImportResult
                pendingImportResult = null
                if (reply == null) return

                if (resultCode == Activity.RESULT_OK && data?.data != null) {
                    val uri = data.data!!
                    runCatching {
                        val content = contentResolver.openInputStream(uri)?.use { input ->
                            input.bufferedReader(Charsets.UTF_8).readText()
                        }
                        reply.success(content)
                    }.onFailure { e ->
                        reply.error("IMPORT_ERROR", e.message)
                    }
                } else {
                    reply.success(null)
                }
            }

            REQ_PICK_FOLDER -> {
                val reply = pendingFolderResult
                pendingFolderResult = null
                if (reply == null) return

                if (resultCode == Activity.RESULT_OK && data?.data != null) {
                    val uri = data.data!!
                    runCatching {
                        val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                        contentResolver.takePersistableUriPermission(uri, flags)
                    }
                    val resolved = resolveTreeUriToPath(uri)
                    reply.success(resolved)
                } else {
                    reply.success(null)
                }
            }

            REQ_VIDEO_PLAYER -> {
                val reply = pendingVideoResult
                pendingVideoResult = null
                if (reply == null) return

                if (resultCode == Activity.RESULT_OK && data != null) {
                    reply.success(
                        mapOf(
                            "positionMs" to data.getLongExtra(OndaVideoActivity.RESULT_POSITION_MS, 0L),
                            "switchToAudio" to data.getBooleanExtra(OndaVideoActivity.RESULT_SWITCH_TO_AUDIO, false),
                            "audioTrackKey" to data.getStringExtra(OndaVideoActivity.RESULT_AUDIO_TRACK_KEY),
                            "speed" to data.getFloatExtra(OndaVideoActivity.RESULT_SPEED, 1.0f).toDouble(),
                            "completed" to data.getBooleanExtra(OndaVideoActivity.RESULT_COMPLETED, false),
                            "error" to data.getStringExtra(OndaVideoActivity.RESULT_ERROR),
                        ),
                    )
                } else {
                    reply.success(null)
                }
            }
        }
    }

    /** Best-effort conversion of a primary storage SAF tree URI into a writable File path. */
    private fun resolveTreeUriToPath(uri: Uri): String? {
        val lastSeg = uri.lastPathSegment ?: return null
        if (lastSeg.startsWith("primary:")) {
            val rel = lastSeg.removePrefix("primary:")
            val path = File(Environment.getExternalStorageDirectory(), rel)
            return path.absolutePath
        }
        return null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        youtubeEngine = OndaEngineRegistry.youtubeEngine()
        audioEngine = NativeAudioEngine(this)
        downloadEngine = NativeDownloadEngine(this, youtubeEngine)
        subtitleEngine = OndaEngineRegistry.subtitleEngine(this)
        val inlineVideoEngine = OndaEngineRegistry.inlineVideoEngine(this)

        flutterEngine.platformViewsController.registry.registerViewFactory(
            com.onda.onda.engine.OndaInlineVideoEngine.VIEW_TYPE,
            com.onda.onda.engine.OndaInlineVideoEngine.ViewFactory(inlineVideoEngine),
        )

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // 1. Native YouTube search, channels, discovery & stream extraction
        MethodChannel(messenger, CHANNEL_YOUTUBE).setMethodCallHandler { call, result ->
            val reply = safeReply(result)
            when (call.method) {
                "search" -> {
                    val query = call.argument<String>("query") ?: ""
                    val contentType = call.argument<String>("contentType")
                    activeSearchJob?.cancel()
                    activeSearchJob = bridgeScope.launch {
                        try {
                            val items = youtubeEngine.searchVideos(query, contentType)
                            reply.success(items)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("YOUTUBE_SEARCH_ERROR", e.message)
                        }
                    }
                }

                "searchChannels" -> {
                    val query = call.argument<String>("query") ?: ""
                    activeSearchJob?.cancel()
                    activeSearchJob = bridgeScope.launch {
                        try {
                            val items = youtubeEngine.searchChannels(query)
                            reply.success(items)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("YOUTUBE_CHANNEL_SEARCH_ERROR", e.message)
                        }
                    }
                }

                "channelVideos" -> {
                    val channelUrl = call.argument<String>("channelUrl") ?: ""
                    bridgeScope.launch {
                        try {
                            val data = youtubeEngine.fetchChannelVideos(channelUrl)
                            reply.success(data)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("YOUTUBE_CHANNEL_ERROR", e.message)
                        }
                    }
                }

                "discovery" -> {
                    val contentType = call.argument<String>("contentType")
                    bridgeScope.launch {
                        try {
                            val items = youtubeEngine.fetchLiveDiscovery(contentType)
                            reply.success(items)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("YOUTUBE_DISCOVERY_ERROR", e.message)
                        }
                    }
                }

                "resolveStreams" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    bridgeScope.launch {
                        try {
                            val info = youtubeEngine.resolveStreams(videoId)
                            reply.success(info)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("YOUTUBE_RESOLVE_ERROR", e.message)
                        }
                    }
                }

                "fetchVideoItem" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    bridgeScope.launch {
                        try {
                            val item = youtubeEngine.fetchVideoItem(videoId)
                            reply.success(item)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("YOUTUBE_VIDEO_ERROR", e.message)
                        }
                    }
                }

                "importPlaylist" -> {
                    val url = call.argument<String>("url") ?: ""
                    bridgeScope.launch {
                        try {
                            val data = youtubeEngine.importPlaylist(url)
                            reply.success(data)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("YOUTUBE_PLAYLIST_ERROR", e.message)
                        }
                    }
                }

                "engineInfo" -> {
                    reply.success(
                        mapOf(
                            "extractor" to "NewPipeExtractor v0.27.2 (Original Audio + Chapters)",
                            "player" to "Media3 1.11.2 (SimpleCache/EQ/Preamp)",
                            "downloader" to "OkHttp 4.12 + ML Kit 17.0.3",
                        ),
                    )
                }

                else -> result.notImplemented()
            }
        }

        // 2. Native Media3 background audio channel
        MethodChannel(messenger, CHANNEL_PLAYER).setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    val trackId = call.argument<String>("trackId") ?: ""
                    val streamUrl = call.argument<String>("streamUrl") ?: ""
                    val title = call.argument<String>("title") ?: "Onda Audio"
                    val artist = call.argument<String>("artist") ?: ""
                    val artworkUrl = call.argument<String>("artworkUrl")
                    val isLocal = call.argument<Boolean>("isLocal") ?: false
                    val startPositionMs = (call.argument<Number>("startPositionMs") ?: 0L).toLong()
                    val mimeType = call.argument<String>("mimeType")
                    val audioTrackKey = call.argument<String>("audioTrackKey")
                    val rawFallbacks = call.argument<List<Map<String, String>>>("fallbackStreams")
                        ?: emptyList()
                    audioEngine.playStream(
                        trackId = trackId,
                        streamUrl = streamUrl,
                        title = title,
                        artist = artist,
                        artworkUrl = artworkUrl,
                        isLocal = isLocal,
                        startPositionMs = startPositionMs,
                        mimeType = mimeType,
                        fallbackStreams = rawFallbacks,
                        audioTrackKey = audioTrackKey,
                    )
                    result.success(true)
                }

                "pause" -> {
                    audioEngine.pause()
                    result.success(true)
                }

                "resume" -> {
                    audioEngine.resume()
                    result.success(true)
                }

                "seekTo" -> {
                    val positionMs = (call.argument<Number>("positionMs") ?: 0L).toLong()
                    audioEngine.seekTo(positionMs)
                    result.success(true)
                }

                "setSpeed" -> {
                    val speed = (call.argument<Number>("speed") ?: 1.0).toFloat()
                    audioEngine.setSpeed(speed)
                    result.success(true)
                }

                "setEqPreset" -> {
                    val preset = call.argument<String>("preset") ?: "flat"
                    audioEngine.setEqPreset(preset)
                    result.success(true)
                }

                "setPreampDb" -> {
                    val db = call.argument<Int>("preampDb") ?: 0
                    audioEngine.setPreampDb(db)
                    result.success(true)
                }

                "stop" -> {
                    audioEngine.stop()
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, CHANNEL_PLAYER_EVENTS).setStreamHandler(audioEngine)

        // 3. Native OkHttp download engine channel
        MethodChannel(messenger, CHANNEL_DOWNLOADER).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val downloadId = call.argument<String>("downloadId") ?: ""
                    val streamUrl = call.argument<String>("streamUrl") ?: ""
                    val fileName = call.argument<String>("fileName") ?: "media.m4a"
                    val category = call.argument<String>("category") ?: "video"
                    val folderName = call.argument<String>("folderName")
                    val videoId = call.argument<String>("videoId")
                    val format = call.argument<String>("format")
                    val resolution = call.argument<String>("resolution")
                    val bitrateKbps = call.argument<Int>("bitrateKbps") ?: 0
                    val muxAudioUrl = call.argument<String>("muxAudioUrl")
                    val localPath = downloadEngine.startDownload(
                        downloadId = downloadId,
                        streamUrl = streamUrl,
                        fileName = fileName,
                        category = category,
                        folderName = folderName,
                        videoId = videoId,
                        format = format,
                        resolution = resolution,
                        bitrateKbps = bitrateKbps,
                        muxAudioUrl = muxAudioUrl,
                    )
                    result.success(localPath)
                }

                "writePlaylistManifest" -> {
                    val folderName = call.argument<String>("folderName") ?: "playlist"
                    val entries = call.argument<List<Map<String, String>>>("entries") ?: emptyList()
                    result.success(downloadEngine.writePlaylistManifest(folderName, entries))
                }

                "saveSubtitleFile" -> {
                    val baseFileName = call.argument<String>("baseFileName") ?: "subtitles"
                    val content = call.argument<String>("content") ?: ""
                    val extension = call.argument<String>("extension") ?: "srt"
                    val category = call.argument<String>("category") ?: "subtitles"
                    val folderName = call.argument<String>("folderName")
                    val siblingMediaPath = call.argument<String>("siblingMediaPath")
                    result.success(
                        downloadEngine.saveSubtitleFile(
                            baseFileName = baseFileName,
                            content = content,
                            extension = extension,
                            category = category,
                            folderName = folderName,
                            siblingMediaPath = siblingMediaPath,
                        ),
                    )
                }

                "pause" -> {
                    val downloadId = call.argument<String>("downloadId") ?: ""
                    downloadEngine.pauseDownload(downloadId)
                    result.success(true)
                }

                "delete" -> {
                    val downloadId = call.argument<String>("downloadId") ?: ""
                    val localPath = call.argument<String>("localPath")
                    val deleted = downloadEngine.deleteDownload(downloadId, localPath)
                    result.success(deleted)
                }

                "configureStorage" -> {
                    val rootPath = call.argument<String>("rootPath")
                    val useSubfolders = call.argument<Boolean>("useSubfolders") ?: true
                    downloadEngine.configureStorage(rootPath, useSubfolders)
                    result.success(downloadEngine.getEffectiveDownloadDir().absolutePath)
                }

                "storageInfo" -> {
                    result.success(downloadEngine.getStorageInfo())
                }

                "clearCache" -> {
                    result.success(downloadEngine.clearTempCache())
                }

                "clearStreamCache" -> {
                    result.success(OndaStreamCache.clear(this))
                }

                "configureDataSaver" -> {
                    val dataSaver = call.argument<Boolean>("dataSaverEnabled") ?: true
                    val cacheMb = call.argument<Int>("streamCacheMb") ?: 250
                    val wifiOnly = call.argument<Boolean>("mlKitWifiOnly") ?: true
                    OndaDataSaverConfig.update(this, dataSaver, cacheMb, wifiOnly)
                    result.success(true)
                }

                "presetPaths" -> {
                    val appExternal = File(getExternalFilesDir(null) ?: filesDir, "Onda")
                    val downloads = File(
                        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                        "Onda",
                    )
                    val music = File(
                        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
                        "Onda",
                    )
                    result.success(
                        mapOf(
                            "app" to appExternal.absolutePath,
                            "downloads" to downloads.absolutePath,
                            "music" to music.absolutePath,
                        ),
                    )
                }

                "probePartialBytes" -> {
                    val fileName = call.argument<String>("fileName") ?: ""
                    val category = call.argument<String>("category") ?: "video"
                    val folderName = call.argument<String>("folderName")
                    result.success(downloadEngine.probePartialBytes(fileName, category, folderName))
                }

                "isWifiConnected" -> {
                    result.success(downloadEngine.isWifiConnected())
                }

                "writeAutoBackup" -> {
                    val content = call.argument<String>("content") ?: ""
                    result.success(downloadEngine.writeAutoBackup(content))
                }

                "readAutoBackup" -> {
                    result.success(downloadEngine.readAutoBackup())
                }

                "findCompanionSubtitle" -> {
                    val mediaPath = call.argument<String>("mediaPath") ?: ""
                    result.success(downloadEngine.findCompanionSubtitle(mediaPath))
                }

                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, CHANNEL_DOWNLOAD_EVENTS).setStreamHandler(downloadEngine)

        // 4. Native SAF Backup & Folder Picker channel
        MethodChannel(messenger, CHANNEL_STORAGE).setMethodCallHandler { call, result ->
            val reply = safeReply(result)
            when (call.method) {
                "exportBackup" -> {
                    val fileName = call.argument<String>("fileName") ?: "onda_backup.json"
                    val content = call.argument<String>("content") ?: "{}"
                    pendingExportContent = content
                    pendingExportResult = reply
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    runCatching {
                        startActivityForResult(intent, REQ_EXPORT_BACKUP)
                    }.onFailure { e ->
                        pendingExportResult = null
                        pendingExportContent = null
                        reply.error("EXPORT_UNAVAILABLE", e.message)
                    }
                }

                "importBackup" -> {
                    pendingImportResult = reply
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                    }
                    runCatching {
                        startActivityForResult(intent, REQ_IMPORT_BACKUP)
                    }.onFailure { e ->
                        pendingImportResult = null
                        reply.error("IMPORT_UNAVAILABLE", e.message)
                    }
                }

                "pickFolder" -> {
                    pendingFolderResult = reply
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                    runCatching {
                        startActivityForResult(intent, REQ_PICK_FOLDER)
                    }.onFailure { e ->
                        pendingFolderResult = null
                        reply.error("FOLDER_PICKER_UNAVAILABLE", e.message)
                    }
                }

                else -> result.notImplemented()
            }
        }

        // 5. Native Subtitles, ML Kit On-Device Translation & Optional Keystore AI Polish
        MethodChannel(messenger, CHANNEL_SUBTITLES).setMethodCallHandler { call, result ->
            val reply = safeReply(result)
            when (call.method) {
                "fetchTranscript" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    val targetLang = call.argument<String>("targetLang") ?: "ar"
                    val sourceLang = call.argument<String>("sourceLang")
                    val forceRefresh = call.argument<Boolean>("forceRefresh") ?: false
                    bridgeScope.launch {
                        try {
                            val payload = subtitleEngine.fetchTranscript(
                                videoIdOrUrl = videoId,
                                targetLang = targetLang,
                                preferredSourceLang = sourceLang,
                                forceRefresh = forceRefresh,
                            )
                            reply.success(payload)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("SUBTITLE_ERROR", e.message)
                        }
                    }
                }

                "polishTranscript" -> {
                    val videoId = call.argument<String>("videoId") ?: ""
                    val targetLang = call.argument<String>("targetLang") ?: "ar"
                    bridgeScope.launch {
                        try {
                            val payload = subtitleEngine.polishWithAi(
                                videoIdOrUrl = videoId,
                                targetLang = targetLang,
                            )
                            reply.success(payload)
                        } catch (_: CancellationException) {
                            reply.success(null)
                        } catch (e: Exception) {
                            reply.error("AI_POLISH_ERROR", e.message)
                        }
                    }
                }

                "listModels" -> {
                    bridgeScope.launch {
                        reply.success(subtitleEngine.getDownloadedModelTags())
                    }
                }

                "downloadModel" -> {
                    val langCode = call.argument<String>("langCode") ?: "ar"
                    bridgeScope.launch {
                        try {
                            reply.success(subtitleEngine.downloadModel(langCode))
                        } catch (e: Exception) {
                            reply.error("MODEL_DOWNLOAD_ERROR", e.message)
                        }
                    }
                }

                "deleteModel" -> {
                    val langCode = call.argument<String>("langCode") ?: "ar"
                    bridgeScope.launch {
                        try {
                            reply.success(subtitleEngine.deleteModel(langCode))
                        } catch (e: Exception) {
                            reply.error("MODEL_DELETE_ERROR", e.message)
                        }
                    }
                }

                "cancelModel" -> {
                    val langCode = call.argument<String>("langCode") ?: "ar"
                    reply.success(subtitleEngine.cancelModelDownload(langCode))
                }

                "saveAiKey" -> {
                    val apiKey = call.argument<String>("apiKey") ?: ""
                    reply.success(SecureKeyStore.saveApiKey(this, apiKey))
                }

                "hasAiKey" -> {
                    reply.success(SecureKeyStore.hasApiKey(this))
                }

                "clearAiKey" -> {
                    SecureKeyStore.clearApiKey(this)
                    reply.success(true)
                }

                else -> result.notImplemented()
            }
        }

        // 6. Incoming Share Sheet / YouTube Link intents channel
        MethodChannel(messenger, CHANNEL_INTENTS).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPendingUrl" -> {
                    val url = pendingSharedUrl
                    pendingSharedUrl = null
                    result.success(url)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, CHANNEL_INTENT_EVENTS).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    intentEventSink = events
                    val url = pendingSharedUrl
                    if (url != null && events != null) {
                        pendingSharedUrl = null
                        events.success(url)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    intentEventSink = null
                }
            },
        )

        // 7. Native Media3 ad-free fullscreen video player channel
        MethodChannel(messenger, CHANNEL_VIDEO).setMethodCallHandler { call, result ->
            val reply = safeReply(result)
            when (call.method) {
                "openVideo" -> {
                    pendingVideoResult?.success(null)
                    pendingVideoResult = reply
                    val intent = Intent(this, OndaVideoActivity::class.java).apply {
                        putExtra(OndaVideoActivity.EXTRA_VIDEO_ID, call.argument<String>("videoId") ?: "")
                        putExtra(OndaVideoActivity.EXTRA_TITLE, call.argument<String>("title") ?: "Onda Video")
                        putExtra(OndaVideoActivity.EXTRA_CHANNEL, call.argument<String>("channel") ?: "")
                        putExtra(OndaVideoActivity.EXTRA_IS_LOCAL, call.argument<Boolean>("isLocal") ?: false)
                        putExtra(OndaVideoActivity.EXTRA_LOCAL_PATH, call.argument<String>("localPath"))
                        putExtra(OndaVideoActivity.EXTRA_COMPANION_SRT, call.argument<String>("companionSrt"))
                        putExtra(
                            OndaVideoActivity.EXTRA_POSITION_MS,
                            (call.argument<Number>("positionMs") ?: 0L).toLong(),
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_SPEED,
                            (call.argument<Number>("speed") ?: 1.0).toFloat(),
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_PREAMP_DB,
                            (call.argument<Number>("preampDb") ?: 0).toInt(),
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_AUDIO_TRACK_KEY,
                            call.argument<String>("audioTrackKey") ?: "",
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_WIFI_MAX_HEIGHT,
                            (call.argument<Number>("wifiMaxHeight") ?: 720).toInt(),
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_CELLULAR_MAX_HEIGHT,
                            (call.argument<Number>("cellularMaxHeight") ?: 360).toInt(),
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_PREFER_CODEC,
                            call.argument<String>("preferCodec") ?: "auto",
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_SKIP_SECONDS,
                            (call.argument<Number>("skipSeconds") ?: 10).toInt(),
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_SUBTITLE_LANG,
                            call.argument<String>("subtitleLang") ?: "ar",
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_SUBTITLE_FONT_SIZE,
                            (call.argument<Number>("subtitleFontSize") ?: 16.0).toFloat(),
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_SUBTITLE_BG_OPACITY,
                            (call.argument<Number>("subtitleBgOpacity") ?: 0.72).toFloat(),
                        )
                        putExtra(
                            OndaVideoActivity.EXTRA_SPONSORBLOCK_JSON,
                            call.argument<String>("sponsorBlockJson") ?: "{}",
                        )
                    }
                    runCatching {
                        startActivityForResult(intent, REQ_VIDEO_PLAYER)
                    }.onFailure { e ->
                        pendingVideoResult = null
                        reply.error("VIDEO_PLAYER_ERROR", e.message)
                    }
                }

                else -> result.notImplemented()
            }
        }

        // 8. Inline Media3 Video (plays inside NowPlayingSheet thumbnail slot!)
        MethodChannel(messenger, CHANNEL_INLINE_VIDEO).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    inlineVideoEngine.start(
                        videoId = call.argument<String>("videoId") ?: "",
                        isLocal = call.argument<Boolean>("isLocal") ?: false,
                        localPath = call.argument<String>("localPath"),
                        positionMs = (call.argument<Number>("positionMs") ?: 0L).toLong(),
                        speed = (call.argument<Number>("speed") ?: 1.0).toFloat(),
                        preampDb = (call.argument<Number>("preampDb") ?: 0).toInt(),
                        audioTrackKey = call.argument<String>("audioTrackKey") ?: "",
                        wifiCap = (call.argument<Number>("wifiMaxHeight") ?: 720).toInt(),
                        cellularCap = (call.argument<Number>("cellularMaxHeight") ?: 360).toInt(),
                        codec = call.argument<String>("preferCodec") ?: "auto",
                        sponsorBlockJson = call.argument<String>("sponsorBlockJson") ?: "{}",
                    )
                    result.success(true)
                }

                "pause" -> {
                    inlineVideoEngine.pause()
                    result.success(true)
                }

                "resume" -> {
                    inlineVideoEngine.resume()
                    result.success(true)
                }

                "seekTo" -> {
                    inlineVideoEngine.seekTo((call.argument<Number>("positionMs") ?: 0L).toLong())
                    result.success(true)
                }

                "setSpeed" -> {
                    inlineVideoEngine.setSpeed((call.argument<Number>("speed") ?: 1.0).toFloat())
                    result.success(true)
                }

                "setPreampDb" -> {
                    inlineVideoEngine.setPreampDb((call.argument<Number>("preampDb") ?: 0).toInt())
                    result.success(true)
                }

                "selectQuality" -> {
                    inlineVideoEngine.selectQuality(
                        height = (call.argument<Number>("height") ?: 0).toInt(),
                        codec = call.argument<String>("codec"),
                    )
                    result.success(true)
                }

                "skipSponsor" -> {
                    inlineVideoEngine.skipSponsorSegment(
                        segmentId = call.argument<String>("id") ?: "",
                        endMs = (call.argument<Number>("endMs") ?: 0L).toLong(),
                    )
                    result.success(true)
                }

                "stop" -> {
                    val lastPos = inlineVideoEngine.stopAndRelease()
                    result.success(lastPos)
                }

                "positionMs" -> {
                    result.success(inlineVideoEngine.getCurrentPositionMs())
                }

                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, CHANNEL_INLINE_VIDEO_EVENTS)
            .setStreamHandler(inlineVideoEngine)

        EventChannel(messenger, CHANNEL_SUBTITLE_MODEL_EVENTS)
            .setStreamHandler(subtitleEngine.modelProgressHandler)
    }

    override fun onDestroy() {
        activeSearchJob?.cancel()
        bridgeScope.cancel()
        pendingExportResult = null
        pendingImportResult = null
        pendingFolderResult = null
        pendingVideoResult = null
        intentEventSink = null
        if (!isChangingConfigurations) {
            OndaEngineRegistry.releaseInlineVideo()
        }
        if (::audioEngine.isInitialized) audioEngine.release()
        if (::downloadEngine.isInitialized) downloadEngine.release()
        super.onDestroy()
    }

    companion object {
        private const val REQ_POST_NOTIFICATIONS = 1001
        private const val REQ_EXPORT_BACKUP = 1002
        private const val REQ_IMPORT_BACKUP = 1003
        private const val REQ_PICK_FOLDER = 1004
        private const val REQ_VIDEO_PLAYER = 1005

        private const val CHANNEL_YOUTUBE = "com.onda.app/youtube"
        private const val CHANNEL_PLAYER = "com.onda.app/player"
        private const val CHANNEL_PLAYER_EVENTS = "com.onda.app/player_events"
        private const val CHANNEL_DOWNLOADER = "com.onda.app/downloader"
        private const val CHANNEL_DOWNLOAD_EVENTS = "com.onda.app/download_events"
        private const val CHANNEL_STORAGE = "com.onda.app/storage"
        private const val CHANNEL_SUBTITLES = "com.onda.app/subtitles"
        private const val CHANNEL_SUBTITLE_MODEL_EVENTS = "com.onda.app/subtitle_model_events"
        private const val CHANNEL_INTENTS = "com.onda.app/intents"
        private const val CHANNEL_INTENT_EVENTS = "com.onda.app/intent_events"
        private const val CHANNEL_VIDEO = "com.onda.app/video"
        private const val CHANNEL_INLINE_VIDEO = "com.onda.app/inline_video_ctrl"
        private const val CHANNEL_INLINE_VIDEO_EVENTS = "com.onda.app/inline_video_events"
    }
}
