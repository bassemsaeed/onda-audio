package com.onda.onda.engine

import android.content.Context
import android.graphics.Color
import android.media.audiofx.LoudnessEnhancer
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.extractor.DefaultExtractorsFactory
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.io.File
import java.util.Locale
import java.util.concurrent.atomic.AtomicLong

/**
 * Native Media3 inline video player rendered directly into a Flutter [TextureView]
 * `PlatformView` ("com.onda.app/inline_video") right inside the thumbnail slot
 * of `NowPlayingSheet` — zero WebView, zero ads, instant Audio <-> Video switching!
 */
@OptIn(UnstableApi::class)
class OndaInlineVideoEngine(context: Context) : EventChannel.StreamHandler {

    private data class VideoOption(
        val url: String,
        val height: Int,
        val resolution: String,
        val codec: String,
        val fps: Int,
        val mimeType: String,
        val isVideoOnly: Boolean,
    )

    private data class AudioOption(
        val id: String,
        val label: String,
        val isOriginal: Boolean,
        val url: String,
        val mimeType: String,
    )

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val loadSeq = AtomicLong(0L)

    private var eventSink: EventChannel.EventSink? = null
    private var loadJob: Job? = null
    private var player: ExoPlayer? = null
    private var mediaSourceFactory: DefaultMediaSourceFactory? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null
    private var currentAudioSessionId: Int = C.AUDIO_SESSION_ID_UNSET
    private var attachedTextureView: TextureView? = null
    private var attachedContainer: FrameLayout? = null

    private var currentVideoId: String = ""
    private var currentLocalPath: String? = null
    private var isLocalMode: Boolean = false
    private var videoOptions: List<VideoOption> = emptyList()
    private var audioOptions: List<AudioOption> = emptyList()
    private var selectedVideo: VideoOption? = null
    private var selectedAudio: AudioOption? = null
    private var sponsorSegments: List<SponsorBlockClient.Segment> = emptyList()
    private val skippedIds = HashSet<String>()
    private var sponsorModes: Map<String, String> = emptyMap()
    private var currentSpeed: Float = 1.0f
    private var currentPreampDb: Int = 0
    private var videoWidth: Int = 16
    private var videoHeight: Int = 9
    private var failedFallbackCount: Int = 0
    private var wifiMaxHeight: Int = 720
    private var cellularMaxHeight: Int = 360
    private var preferCodec: String = "auto"
    private var lastSponsorEventKey: String = ""

    private val playerListener = object : Player.Listener {
        override fun onPlaybackStateChanged(playbackState: Int) {
            emitState()
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            emitState()
            if (isPlaying) {
                mainHandler.removeCallbacks(tickerRunnable)
                mainHandler.post(tickerRunnable)
            }
        }

        override fun onVideoSizeChanged(size: VideoSize) {
            if (size.width > 0 && size.height > 0) {
                videoWidth = size.width
                videoHeight = size.height
                fitTextureView()
                emitState()
            }
        }

        override fun onPlayerError(error: PlaybackException) {
            Log.e(TAG, "Inline video error: ${error.errorCodeName}", error)
            if (!isLocalMode && failedFallbackCount < 3) {
                failedFallbackCount++
                val curH = selectedVideo?.height ?: 1080
                val fallback = videoOptions.firstOrNull { it.height < curH }
                    ?: videoOptions.firstOrNull { !it.isVideoOnly && it.url != selectedVideo?.url }
                if (fallback != null) {
                    val pos = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
                    selectedVideo = fallback
                    prepareCurrentSelection(pos)
                    return
                }
            }
            emitMap(
                mapOf(
                    "type" to "error",
                    "videoId" to currentVideoId,
                    "message" to (error.errorCodeName + ": " + (error.message ?: "Video error")),
                ),
            )
        }
    }

    private val analyticsListener = object : AnalyticsListener {
        override fun onAudioSessionIdChanged(
            eventTime: AnalyticsListener.EventTime,
            audioSessionId: Int,
        ) {
            if (audioSessionId != C.AUDIO_SESSION_ID_UNSET && audioSessionId > 0) {
                currentAudioSessionId = audioSessionId
                applyPreamp()
            }
        }
    }

    private val tickerRunnable = object : Runnable {
        override fun run() {
            val p = player ?: return
            val pos = p.currentPosition.coerceAtLeast(0L)
            if (!isLocalMode && sponsorSegments.isNotEmpty() && p.isPlaying) {
                checkSponsorBlock(pos, p)
            }
            emitState()
            if (p.isPlaying || p.playbackState == Player.STATE_BUFFERING) {
                mainHandler.postDelayed(this, 300L)
            }
        }
    }

    private val layoutListener = View.OnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
        fitTextureView()
    }

    fun attachSurface(container: FrameLayout, textureView: TextureView) {
        mainHandler.post {
            attachedContainer?.removeOnLayoutChangeListener(layoutListener)
            attachedContainer = container
            attachedTextureView = textureView
            player?.setVideoTextureView(textureView)
            fitTextureView()
            container.addOnLayoutChangeListener(layoutListener)
        }
    }

    fun detachSurface(textureView: TextureView) {
        mainHandler.post {
            if (attachedTextureView === textureView) {
                attachedContainer?.removeOnLayoutChangeListener(layoutListener)
                runCatching { player?.clearVideoTextureView(textureView) }
                attachedTextureView = null
                attachedContainer = null
            }
        }
    }

    private fun fitTextureView() {
        val container = attachedContainer ?: return
        val tv = attachedTextureView ?: return
        val cw = container.width
        val ch = container.height
        if (cw <= 0 || ch <= 0 || videoWidth <= 0 || videoHeight <= 0) return
        val vRatio = videoWidth.toFloat() / videoHeight.toFloat()
        val cRatio = cw.toFloat() / ch.toFloat()
        val (w, h) = if (vRatio > cRatio) {
            cw to (cw / vRatio).toInt().coerceAtLeast(1)
        } else {
            (ch * vRatio).toInt().coerceAtLeast(1) to ch
        }
        tv.layoutParams = FrameLayout.LayoutParams(w, h, Gravity.CENTER)
    }

    private fun ensurePlayer(): ExoPlayer {
        player?.let { return it }
        val httpFactory = OkHttpDataSource.Factory(OndaHttpClient.mediaClient)
            .setUserAgent(OndaHttpClient.USER_AGENT)
        val chunkedFactory = YoutubeChunkingDataSource.Factory(httpFactory)
        val cachedFactory = OndaStreamCache.wrapDataSourceFactory(appContext, chunkedFactory)
        val dataSourceFactory = DefaultDataSource.Factory(appContext, cachedFactory)
        val extractorsFactory = DefaultExtractorsFactory().setConstantBitrateSeekingEnabled(true)
        val msFactory = DefaultMediaSourceFactory(dataSourceFactory, extractorsFactory)
        mediaSourceFactory = msFactory

        val loadControl = DefaultLoadControl.Builder()
            .setBufferDurationsMs(10_000, 35_000, 650, 1_500)
            .setBackBuffer(15_000, true)
            .build()

        return ExoPlayer.Builder(appContext)
            .setMediaSourceFactory(msFactory)
            .setLoadControl(loadControl)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                    .build(),
                true,
            )
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .build()
            .also { exo ->
                exo.playbackParameters = PlaybackParameters(currentSpeed)
                exo.addListener(playerListener)
                exo.addAnalyticsListener(analyticsListener)
                attachedTextureView?.let { exo.setVideoTextureView(it) }
                player = exo
            }
    }

    fun start(
        videoId: String,
        isLocal: Boolean,
        localPath: String?,
        positionMs: Long,
        speed: Float,
        preampDb: Int,
        audioTrackKey: String,
        wifiCap: Int,
        cellularCap: Int,
        codec: String,
        sponsorBlockJson: String,
    ) {
        val seq = loadSeq.incrementAndGet()
        loadJob?.cancel()
        currentVideoId = videoId
        isLocalMode = isLocal
        currentLocalPath = localPath
        currentSpeed = speed.coerceIn(0.5f, 2.5f)
        currentPreampDb = preampDb.coerceIn(0, 9)
        wifiMaxHeight = wifiCap.coerceIn(144, 2160)
        cellularMaxHeight = cellularCap.coerceIn(144, 2160)
        preferCodec = codec.lowercase(Locale.US)
        sponsorModes = parseSponsorModes(sponsorBlockJson)
        skippedIds.clear()
        sponsorSegments = emptyList()
        failedFallbackCount = 0
        lastSponsorEventKey = ""

        mainHandler.post {
            if (seq != loadSeq.get()) return@post
            val exo = runCatching { ensurePlayer() }.getOrElse { err ->
                emitMap(
                    mapOf(
                        "type" to "error",
                        "videoId" to videoId,
                        "message" to (err.message ?: "Could not start video engine"),
                    ),
                )
                return@post
            }
            exo.playbackParameters = PlaybackParameters(currentSpeed)
            emitMap(mapOf("type" to "state", "videoId" to videoId, "status" to "buffering", "positionMs" to positionMs))

            if (isLocal && !localPath.isNullOrBlank()) {
                val file = File(localPath)
                if (!file.exists()) {
                    emitMap(mapOf("type" to "error", "videoId" to videoId, "message" to "Downloaded video not found"))
                    return@post
                }
                exo.setMediaItem(MediaItem.fromUri(Uri.fromFile(file)), positionMs.coerceAtLeast(0L))
                exo.prepare()
                exo.playWhenReady = true
                mainHandler.post(tickerRunnable)
                return@post
            }

            loadJob = scope.launch {
                try {
                    val resolved = OndaEngineRegistry.youtubeEngine().resolveStreams(videoId)
                    if (seq != loadSeq.get()) return@launch

                    @Suppress("UNCHECKED_CAST")
                    val rawV = (resolved["videoPlaybackOptions"] as? List<Map<String, Any?>>).orEmpty()
                    videoOptions = rawV.mapNotNull { m ->
                        val url = m["url"] as? String ?: return@mapNotNull null
                        VideoOption(
                            url = url,
                            height = (m["height"] as? Number)?.toInt() ?: 0,
                            resolution = (m["resolution"] as? String) ?: "Auto",
                            codec = (m["codec"] as? String) ?: "h264",
                            fps = (m["fps"] as? Number)?.toInt() ?: 30,
                            mimeType = (m["mimeType"] as? String) ?: "video/mp4",
                            isVideoOnly = (m["isVideoOnly"] as? Boolean) ?: true,
                        )
                    }

                    @Suppress("UNCHECKED_CAST")
                    val rawA = (resolved["audioTracks"] as? List<Map<String, Any?>>).orEmpty()
                    audioOptions = rawA.mapNotNull { m ->
                        val url = m["url"] as? String ?: return@mapNotNull null
                        AudioOption(
                            id = (m["id"] as? String) ?: "orig",
                            label = (m["label"] as? String) ?: "Original",
                            isOriginal = (m["isOriginal"] as? Boolean) ?: false,
                            url = url,
                            mimeType = (m["mimeType"] as? String) ?: "audio/mp4",
                        )
                    }

                    selectedAudio = audioOptions.firstOrNull { audioTrackKey.isNotEmpty() && it.id == audioTrackKey }
                        ?: audioOptions.firstOrNull { it.isOriginal }
                        ?: audioOptions.firstOrNull()

                    selectedVideo = pickAutoOption()
                    if (selectedVideo == null) {
                        emitMap(mapOf("type" to "error", "videoId" to videoId, "message" to "No video stream available"))
                        return@launch
                    }

                    prepareCurrentSelection(positionMs)

                    // Fetch SponsorBlock in background without delaying video start
                    launch {
                        val activeCats = sponsorModes.filterValues { it != "off" }.keys
                        if (activeCats.isNotEmpty()) {
                            val segs = SponsorBlockClient.fetchSegments(videoId, activeCats)
                            if (seq == loadSeq.get()) {
                                sponsorSegments = segs
                                emitState()
                            }
                        }
                    }
                } catch (t: Throwable) {
                    if (seq != loadSeq.get()) return@launch
                    Log.e(TAG, "Inline resolve failed", t)
                    emitMap(mapOf("type" to "error", "videoId" to videoId, "message" to (t.message ?: "Failed to load video")))
                }
            }
        }
    }

    fun selectQuality(height: Int, codec: String?) {
        mainHandler.post {
            if (videoOptions.isEmpty()) return@post
            val pos = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
            val next = if (height <= 0) {
                pickAutoOption()
            } else {
                videoOptions.firstOrNull {
                    it.height == height && (codec.isNullOrBlank() || it.codec.equals(codec, ignoreCase = true))
                } ?: videoOptions.minByOrNull { kotlin.math.abs(it.height - height) }
            } ?: return@post
            selectedVideo = next
            failedFallbackCount = 0
            prepareCurrentSelection(pos)
            emitState()
        }
    }

    fun pause() {
        mainHandler.post {
            mainHandler.removeCallbacks(tickerRunnable)
            player?.pause()
            emitState()
        }
    }

    fun resume() {
        mainHandler.post {
            player?.play()
            mainHandler.removeCallbacks(tickerRunnable)
            mainHandler.post(tickerRunnable)
            emitState()
        }
    }

    fun seekTo(positionMs: Long) {
        mainHandler.post {
            lastSponsorEventKey = ""
            player?.seekTo(positionMs.coerceAtLeast(0L))
            emitState()
        }
    }

    fun setSpeed(speed: Float) {
        currentSpeed = speed.coerceIn(0.5f, 2.5f)
        mainHandler.post {
            player?.playbackParameters = PlaybackParameters(currentSpeed)
            emitState()
        }
    }

    fun setPreampDb(db: Int) {
        currentPreampDb = db.coerceIn(0, 9)
        mainHandler.post { applyPreamp() }
    }

    fun skipSponsorSegment(segmentId: String, endMs: Long) {
        skippedIds.add(segmentId)
        lastSponsorEventKey = ""
        seekTo(endMs)
    }

    fun stopAndRelease(): Long {
        val lastPos = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
        loadSeq.incrementAndGet()
        loadJob?.cancel()
        loadJob = null
        val releaseBlock = {
            mainHandler.removeCallbacks(tickerRunnable)
            runCatching { loudnessEnhancer?.release() }
            loudnessEnhancer = null
            player?.run {
                attachedTextureView?.let { runCatching { clearVideoTextureView(it) } }
                removeListener(playerListener)
                removeAnalyticsListener(analyticsListener)
                release()
            }
            player = null
            mediaSourceFactory = null
            currentVideoId = ""
            sponsorSegments = emptyList()
            lastSponsorEventKey = ""
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            releaseBlock()
        } else {
            mainHandler.post(releaseBlock)
        }
        return lastPos
    }

    fun getCurrentPositionMs(): Long = player?.currentPosition?.coerceAtLeast(0L) ?: 0L

    fun getAvailableQualities(): List<Map<String, Any>> {
        return videoOptions
            .groupBy { it.height }
            .entries
            .sortedByDescending { it.key }
            .mapNotNull { (h, list) ->
                val best = list.firstOrNull { it.codec == "h264" } ?: list.firstOrNull() ?: return@mapNotNull null
                mapOf(
                    "height" to h,
                    "label" to "${h}p ${best.codec.uppercase(Locale.US)}",
                    "codec" to best.codec,
                    "fps" to best.fps,
                )
            }
    }

    private fun pickAutoOption(): VideoOption? {
        if (videoOptions.isEmpty()) return null
        val cap = if (isWifi()) wifiMaxHeight else cellularMaxHeight
        val under = videoOptions.filter { it.height <= cap }
        val pool = if (under.isNotEmpty()) under else listOf(videoOptions.last())
        val topH = pool.maxOf { it.height }
        return pool.filter { it.height == topH }.sortedWith(
            compareBy<VideoOption> {
                when (preferCodec) {
                    "h264" -> if (it.codec == "h264") 0 else 1
                    "vp9" -> if (it.codec == "vp9" || it.codec == "av1") 0 else 1
                    else -> if (it.codec == "h264") 0 else if (it.codec == "vp9") 1 else 2
                }
            }.thenByDescending { it.isVideoOnly },
        ).firstOrNull()
    }

    private fun prepareCurrentSelection(startPosMs: Long) {
        val exo = player ?: return
        val factory = mediaSourceFactory ?: return
        val vOpt = selectedVideo ?: return
        try {
            val vItem = MediaItem.Builder()
                .setUri(vOpt.url)
                .setMimeType(vOpt.mimeType)
                .setCustomCacheKey("ondav_${currentVideoId}_${vOpt.height}_${vOpt.codec}")
                .build()
            val vSrc = factory.createMediaSource(vItem)
            val aOpt = selectedAudio
            val src = if (vOpt.isVideoOnly && aOpt != null) {
                val aItem = MediaItem.Builder()
                    .setUri(aOpt.url)
                    .setMimeType(aOpt.mimeType)
                    .setCustomCacheKey("onda_${currentVideoId}_${aOpt.id}_iv")
                    .build()
                MergingMediaSource(true, vSrc, factory.createMediaSource(aItem))
            } else {
                vSrc
            }
            exo.setMediaSource(src, startPosMs.coerceAtLeast(0L))
            exo.prepare()
            exo.playWhenReady = true
            mainHandler.removeCallbacks(tickerRunnable)
            mainHandler.post(tickerRunnable)
        } catch (t: Throwable) {
            Log.e(TAG, "prepareCurrentSelection failed", t)
            emitMap(mapOf("type" to "error", "videoId" to currentVideoId, "message" to (t.message ?: "Stream error")))
        }
    }

    private fun checkSponsorBlock(posMs: Long, exo: ExoPlayer) {
        for (seg in sponsorSegments) {
            if (posMs < seg.startMs || posMs >= seg.endMs - 300L) continue
            if (seg.id in skippedIds) continue
            val mode = sponsorModes[seg.category] ?: "off"
            if (mode == "autoSkip") {
                skippedIds.add(seg.id)
                exo.seekTo(seg.endMs)
                emitMap(
                    mapOf(
                        "type" to "sponsor",
                        "action" to "skipped",
                        "id" to seg.id,
                        "category" to seg.category,
                        "label" to SponsorBlockClient.displayLabel(seg.category),
                        "startMs" to seg.startMs,
                        "endMs" to seg.endMs,
                        "color" to SponsorBlockClient.markerColor(seg.category),
                    ),
                )
                return
            } else if (mode == "prompt") {
                val key = "prompt_${seg.id}"
                if (lastSponsorEventKey == key) return
                lastSponsorEventKey = key
                emitMap(
                    mapOf(
                        "type" to "sponsor",
                        "action" to "prompt",
                        "id" to seg.id,
                        "category" to seg.category,
                        "label" to SponsorBlockClient.displayLabel(seg.category),
                        "startMs" to seg.startMs,
                        "endMs" to seg.endMs,
                        "color" to SponsorBlockClient.markerColor(seg.category),
                    ),
                )
                return
            }
        }
    }

    private fun parseSponsorModes(raw: String): Map<String, String> {
        val defaults = mapOf(
            "sponsor" to "autoSkip",
            "intro" to "prompt",
            "outro" to "prompt",
            "selfpromo" to "prompt",
            "interaction" to "off",
        )
        if (raw.isBlank()) return defaults
        return runCatching {
            val obj = JSONObject(raw)
            SponsorBlockClient.SUPPORTED_CATEGORIES.associateWith { cat ->
                when (val m = obj.optString(cat, defaults[cat] ?: "off")) {
                    "autoSkip", "prompt", "off" -> m
                    else -> "off"
                }
            }
        }.getOrDefault(defaults)
    }

    private fun applyPreamp() {
        val gainMb = (currentPreampDb * 100).coerceIn(0, 900)
        if (gainMb == 0) {
            runCatching { loudnessEnhancer?.enabled = false }
            return
        }
        val sid = currentAudioSessionId
        if (sid == C.AUDIO_SESSION_ID_UNSET || sid <= 0) return
        runCatching {
            if (loudnessEnhancer == null) {
                loudnessEnhancer = LoudnessEnhancer(sid)
            }
            loudnessEnhancer?.setTargetGain(gainMb)
            loudnessEnhancer?.enabled = true
        }
    }

    private fun isWifi(): Boolean = runCatching {
        val cm = appContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return@runCatching false
        val net = cm.activeNetwork ?: return@runCatching false
        val caps = cm.getNetworkCapabilities(net) ?: return@runCatching false
        caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ||
            !cm.isActiveNetworkMetered
    }.getOrDefault(false)

    private fun emitState() {
        val p = player ?: return
        val status = when (p.playbackState) {
            Player.STATE_BUFFERING -> "buffering"
            Player.STATE_ENDED -> "completed"
            Player.STATE_READY -> if (p.isPlaying) "playing" else "paused"
            else -> "idle"
        }
        val dur = p.duration.let { if (it == C.TIME_UNSET) 0L else it }.coerceAtLeast(0L)
        emitMap(
            mapOf(
                "type" to "state",
                "videoId" to currentVideoId,
                "status" to status,
                "positionMs" to p.currentPosition.coerceAtLeast(0L),
                "bufferedMs" to p.bufferedPosition.coerceAtLeast(0L),
                "durationMs" to dur,
                "speed" to p.playbackParameters.speed.toDouble(),
                "width" to videoWidth,
                "height" to videoHeight,
                "qualityLabel" to (selectedVideo?.let { "${it.height}p ${it.codec.uppercase(Locale.US)}" } ?: "Auto"),
                "qualities" to getAvailableQualities(),
                "audioTrackKey" to (selectedAudio?.id ?: ""),
                "sponsorSegments" to sponsorSegments.map {
                    mapOf(
                        "id" to it.id,
                        "category" to it.category,
                        "startMs" to it.startMs,
                        "endMs" to it.endMs,
                        "color" to SponsorBlockClient.markerColor(it.category),
                    )
                },
            ),
        )
    }

    private fun emitMap(payload: Map<String, Any?>) {
        if (eventSink == null) return
        mainHandler.post { eventSink?.success(payload) }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        emitState()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun releaseAll() {
        stopAndRelease()
        scope.cancel()
        eventSink = null
    }

    class ViewFactory(private val engine: OndaInlineVideoEngine) :
        PlatformViewFactory(StandardMessageCodec.INSTANCE) {
        override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
            return InlineVideoPlatformView(context, engine)
        }
    }

    private class InlineVideoPlatformView(
        context: Context,
        private val engine: OndaInlineVideoEngine,
    ) : PlatformView {
        private val container = FrameLayout(context).apply {
            setBackgroundColor(Color.BLACK)
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }
        private val textureView = TextureView(context).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                Gravity.CENTER,
            )
        }

        init {
            container.addView(textureView)
            engine.attachSurface(container, textureView)
        }

        override fun getView(): View = container

        override fun dispose() {
            engine.detachSurface(textureView)
        }
    }

    companion object {
        private const val TAG = "OndaInlineVideo"
        const val VIEW_TYPE = "com.onda.app/inline_video"
    }
}
