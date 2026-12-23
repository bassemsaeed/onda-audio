package com.onda.onda

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.onda.onda.engine.NativeAudioEngine
import com.onda.onda.engine.NativeDownloadEngine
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
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {

    private val bridgeScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var activeSearchJob: Job? = null

    private lateinit var youtubeEngine: YoutubeExtractorEngine
    private lateinit var audioEngine: NativeAudioEngine
    private lateinit var downloadEngine: NativeDownloadEngine

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableHighRefreshRate()
        requestNotificationPermissionIfNeeded()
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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        youtubeEngine = YoutubeExtractorEngine()
        audioEngine = NativeAudioEngine(this)
        downloadEngine = NativeDownloadEngine(this)

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // 1. Native YouTube search & stream resolution channel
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

                "engineInfo" -> {
                    reply.success(
                        mapOf(
                            "extractor" to "NewPipeExtractor v0.27.2 + Rhino JS",
                            "player" to "Media3 1.11.2 (HLS/DASH/OkHttp/EQ)",
                            "downloader" to "OkHttp 4.12 + Coroutines (Range Resume)",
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
                    audioEngine.playStream(
                        trackId = trackId,
                        streamUrl = streamUrl,
                        title = title,
                        artist = artist,
                        artworkUrl = artworkUrl,
                        isLocal = isLocal,
                        startPositionMs = startPositionMs,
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
                    val localPath = downloadEngine.startDownload(
                        downloadId = downloadId,
                        streamUrl = streamUrl,
                        fileName = fileName,
                        category = category,
                    )
                    result.success(localPath)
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

                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, CHANNEL_DOWNLOAD_EVENTS).setStreamHandler(downloadEngine)
    }

    override fun onDestroy() {
        activeSearchJob?.cancel()
        bridgeScope.cancel()
        if (::audioEngine.isInitialized) audioEngine.release()
        if (::downloadEngine.isInitialized) downloadEngine.release()
        super.onDestroy()
    }

    companion object {
        private const val REQ_POST_NOTIFICATIONS = 1001
        private const val CHANNEL_YOUTUBE = "com.onda.app/youtube"
        private const val CHANNEL_PLAYER = "com.onda.app/player"
        private const val CHANNEL_PLAYER_EVENTS = "com.onda.app/player_events"
        private const val CHANNEL_DOWNLOADER = "com.onda.app/downloader"
        private const val CHANNEL_DOWNLOAD_EVENTS = "com.onda.app/download_events"
    }
}
