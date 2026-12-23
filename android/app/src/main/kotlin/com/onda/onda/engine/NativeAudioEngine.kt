package com.onda.onda.engine

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.atomic.AtomicLong

/**
 * Race-condition-free controller for [OndaPlaybackService].
 *
 * Key fixes:
 * - Atomic `player.setMediaItem(mediaItem, startPositionMs)` BEFORE `prepare()`
 *   (no double-download from byte 0 on resumed long videos).
 * - Explicit MIME types + `customCacheKey(trackId)` for instant container detection
 *   and cache hits across signed URL rotations.
 * - Automatic stream fallback queue (M4A -> Opus -> HLS -> DASH) on error OR
 *   12-second zero-progress buffering stall watchdog.
 * - Clean ticker teardown on errors, completion, pause, and stop.
 */
class NativeAudioEngine(
    context: Context,
) : EventChannel.StreamHandler {

    data class StreamCandidate(
        val url: String,
        val mimeType: String? = null,
    )

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val playSequence = AtomicLong(0L)

    @Volatile
    private var released = false

    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var controller: MediaController? = null
    private var eventSink: EventChannel.EventSink? = null

    private var currentTrackId: String? = null
    private var currentTitle: String = "Onda Audio"
    private var currentArtist: String = ""
    private var currentArtworkUrl: String? = null
    private var isLocalSource: Boolean = false
    private var currentAudioTrackKey: String = "orig"
    private var candidateQueue: List<StreamCandidate> = emptyList()
    private var candidateIndex: Int = 0
    private var lastObservedBufferedMs: Long = -1L
    private var lastBufferProgressTimeMs: Long = 0L

    private var pendingCommand: ((MediaController) -> Unit)? = null
    private var pendingEqPreset: String? = null
    private var pendingPreampDb: Int? = null

    private val playerListener = object : Player.Listener {
        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_READY) {
                lastBufferProgressTimeMs = System.currentTimeMillis()
            }
            emitState()
            when (playbackState) {
                Player.STATE_READY -> {
                    if (controller?.isPlaying == true) scheduleTicker()
                }
                Player.STATE_BUFFERING -> {
                    lastBufferProgressTimeMs = System.currentTimeMillis()
                    lastObservedBufferedMs = controller?.bufferedPosition ?: -1L
                    scheduleTicker()
                }
                Player.STATE_ENDED, Player.STATE_IDLE -> {
                    mainHandler.removeCallbacks(progressTicker)
                }
            }
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            emitState()
            if (isPlaying) {
                scheduleTicker()
            } else if (controller?.playbackState != Player.STATE_BUFFERING) {
                mainHandler.removeCallbacks(progressTicker)
            }
        }

        override fun onPlayerError(error: PlaybackException) {
            mainHandler.post {
                if (released) return@post
                val seq = playSequence.get()
                if (tryNextFallback(seq, resumePosMs = controller?.currentPosition ?: 0L)) {
                    return@post
                }
                mainHandler.removeCallbacks(progressTicker)
                eventSink?.success(
                    mapOf(
                        "type" to "error",
                        "trackId" to currentTrackId,
                        "message" to (error.errorCodeName + ": " + (error.message ?: "Audio stream failed")),
                    ),
                )
            }
        }
    }

    private val progressTicker = object : Runnable {
        override fun run() {
            if (released) return
            val c = controller ?: return

            if (c.playbackState == Player.STATE_BUFFERING && c.playWhenReady && !isLocalSource) {
                val now = System.currentTimeMillis()
                val buf = c.bufferedPosition.coerceAtLeast(0L)
                if (buf > lastObservedBufferedMs + 1_000L) {
                    lastObservedBufferedMs = buf
                    lastBufferProgressTimeMs = now
                } else if (lastBufferProgressTimeMs > 0L && now - lastBufferProgressTimeMs >= STALL_TIMEOUT_MS) {
                    // Stream stalled with zero buffer progress — switch to fallback candidate!
                    val seq = playSequence.get()
                    if (tryNextFallback(seq, resumePosMs = c.currentPosition.coerceAtLeast(0L))) {
                        return
                    }
                }
            }

            emitState()
            if (c.isPlaying || (c.playbackState == Player.STATE_BUFFERING && c.playWhenReady)) {
                mainHandler.postDelayed(this, 350L)
            }
        }
    }

    init {
        connectController()
    }

    private fun connectController() {
        val token = SessionToken(
            appContext,
            ComponentName(appContext, OndaPlaybackService::class.java),
        )
        val future = MediaController.Builder(appContext, token).buildAsync()
        controllerFuture = future
        future.addListener(
            {
                if (released) {
                    MediaController.releaseFuture(future)
                    return@addListener
                }
                runCatching { future.get() }.onSuccess { mediaController ->
                    if (released) {
                        mediaController.release()
                        return@onSuccess
                    }
                    controller = mediaController
                    mediaController.addListener(playerListener)
                    pendingEqPreset?.let { preset ->
                        sendEqCommand(mediaController, preset)
                        pendingEqPreset = null
                    }
                    pendingPreampDb?.let { db ->
                        sendPreampCommand(mediaController, db)
                        pendingPreampDb = null
                    }
                    pendingCommand?.invoke(mediaController)
                    pendingCommand = null
                    emitState()
                }
            },
            ContextCompat.getMainExecutor(appContext),
        )
    }

    fun playStream(
        trackId: String,
        streamUrl: String,
        title: String,
        artist: String,
        artworkUrl: String?,
        isLocal: Boolean = false,
        startPositionMs: Long = 0L,
        mimeType: String? = null,
        fallbackStreams: List<Map<String, String>> = emptyList(),
        audioTrackKey: String? = null,
    ) {
        if (released) return
        val seq = playSequence.incrementAndGet()
        mainHandler.post {
            if (released || seq != playSequence.get()) return@post
            currentTrackId = trackId
            currentTitle = title
            currentArtist = artist
            currentArtworkUrl = artworkUrl
            isLocalSource = isLocal
            currentAudioTrackKey = audioTrackKey
                ?.replace(Regex("[^a-zA-Z0-9_-]"), "_")
                ?.take(32)
                ?.ifEmpty { "orig" }
                ?: "orig"

            val queue = mutableListOf<StreamCandidate>()
            if (streamUrl.isNotBlank()) {
                queue.add(StreamCandidate(streamUrl, mimeType))
            }
            for (fb in fallbackStreams) {
                val u = fb["url"].orEmpty()
                if (u.isNotBlank() && queue.none { it.url == u }) {
                    queue.add(StreamCandidate(u, fb["mimeType"]))
                }
            }
            candidateQueue = queue
            candidateIndex = 0
            lastObservedBufferedMs = -1L
            lastBufferProgressTimeMs = System.currentTimeMillis()

            val candidate = candidateQueue.firstOrNull() ?: return@post
            prepareAndPlay(seq, candidate, startPositionMs)
        }
    }

    private fun tryNextFallback(seq: Long, resumePosMs: Long): Boolean {
        if (released || seq != playSequence.get() || isLocalSource) return false
        val nextIdx = candidateIndex + 1
        if (nextIdx >= candidateQueue.size) return false
        candidateIndex = nextIdx
        lastObservedBufferedMs = -1L
        lastBufferProgressTimeMs = System.currentTimeMillis()
        prepareAndPlay(seq, candidateQueue[nextIdx], resumePosMs)
        return true
    }

    private fun prepareAndPlay(
        seq: Long,
        candidate: StreamCandidate,
        startPositionMs: Long,
    ) {
        val metadata = MediaMetadata.Builder()
            .setTitle(currentTitle)
            .setArtist(currentArtist)
            .apply {
                if (!currentArtworkUrl.isNullOrBlank()) {
                    setArtworkUri(Uri.parse(currentArtworkUrl))
                }
            }
            .build()

        val resolvedMime = resolveMimeType(candidate.url, candidate.mimeType, isLocalSource)
        val itemBuilder = MediaItem.Builder()
            .setMediaId(currentTrackId.orEmpty())
            .setUri(candidate.url)
            .setMediaMetadata(metadata)

        if (!resolvedMime.isNullOrBlank()) {
            itemBuilder.setMimeType(resolvedMime)
        }
        // Cache key includes audioTrackKey so switching Original <-> Dubbed never replays stale cached bytes!
        if (!isLocalSource &&
            !currentTrackId.isNullOrBlank() &&
            resolvedMime != MimeTypes.APPLICATION_M3U8 &&
            resolvedMime != MimeTypes.APPLICATION_MPD
        ) {
            itemBuilder.setCustomCacheKey("onda_${currentTrackId}_${currentAudioTrackKey}_${candidateIndex}")
        }

        val mediaItem = itemBuilder.build()
        val action: (MediaController) -> Unit = { player ->
            if (!released && seq == playSequence.get()) {
                val safeStart = startPositionMs.coerceAtLeast(0L)
                // Atomic setMediaItem(item, startPositionMs) BEFORE prepare() avoids fetching byte 0 twice!
                player.setMediaItem(mediaItem, safeStart)
                player.prepare()
                player.playWhenReady = true
                scheduleTicker()
                emitState()
            }
        }

        val existing = controller
        if (existing != null) {
            action(existing)
        } else {
            pendingCommand = action
        }
    }

    private fun resolveMimeType(url: String, hint: String?, isLocal: Boolean): String? {
        if (!hint.isNullOrBlank()) {
            val h = hint.lowercase()
            return when {
                h.contains("m3u8") || h.contains("mpegurl") -> MimeTypes.APPLICATION_M3U8
                h.contains("mpd") || h.contains("dash") -> MimeTypes.APPLICATION_MPD
                h.contains("webm") || h.contains("opus") -> MimeTypes.AUDIO_WEBM
                h.contains("mp4") || h.contains("m4a") || h.contains("aac") -> MimeTypes.AUDIO_MP4
                else -> hint
            }
        }
        val lower = url.lowercase()
        return when {
            lower.contains("m3u8") || lower.contains("/hls/") -> MimeTypes.APPLICATION_M3U8
            lower.contains(".mpd") || lower.contains("/dash/") -> MimeTypes.APPLICATION_MPD
            lower.contains("mime=audio%2fwebm") || lower.contains("mime=audio/webm") || lower.endsWith(".webm") -> MimeTypes.AUDIO_WEBM
            lower.contains("mime=audio%2fmp4") || lower.contains("mime=audio/mp4") || lower.endsWith(".m4a") -> MimeTypes.AUDIO_MP4
            isLocal && lower.endsWith(".mp4") -> MimeTypes.VIDEO_MP4
            else -> null
        }
    }

    fun pause() {
        mainHandler.post {
            if (released) return@post
            mainHandler.removeCallbacks(progressTicker)
            controller?.pause()
            emitState()
        }
    }

    fun resume() {
        mainHandler.post {
            if (released) return@post
            lastBufferProgressTimeMs = System.currentTimeMillis()
            controller?.play()
            scheduleTicker()
            emitState()
        }
    }

    fun seekTo(positionMs: Long) {
        mainHandler.post {
            if (released) return@post
            lastBufferProgressTimeMs = System.currentTimeMillis()
            lastObservedBufferedMs = -1L
            controller?.seekTo(positionMs.coerceAtLeast(0L))
            emitState()
        }
    }

    fun setSpeed(speed: Float) {
        mainHandler.post {
            if (released) return@post
            controller?.playbackParameters = PlaybackParameters(speed.coerceIn(0.5f, 2.5f))
            emitState()
        }
    }

    fun setEqPreset(preset: String) {
        mainHandler.post {
            if (released) return@post
            val existing = controller
            if (existing != null) {
                sendEqCommand(existing, preset)
            } else {
                pendingEqPreset = preset
            }
        }
    }

    fun setPreampDb(db: Int) {
        val safeDb = db.coerceIn(0, 9)
        mainHandler.post {
            if (released) return@post
            val existing = controller
            if (existing != null) {
                sendPreampCommand(existing, safeDb)
            } else {
                pendingPreampDb = safeDb
            }
        }
    }

    private fun sendEqCommand(player: MediaController, preset: String) {
        val args = Bundle().apply {
            putString(OndaPlaybackService.ARG_EQ_PRESET, preset)
        }
        player.sendCustomCommand(
            SessionCommand(OndaPlaybackService.CMD_SET_EQ_PRESET, Bundle.EMPTY),
            args,
        )
    }

    private fun sendPreampCommand(player: MediaController, db: Int) {
        val args = Bundle().apply {
            putInt(OndaPlaybackService.ARG_PREAMP_DB, db.coerceIn(0, 9))
        }
        player.sendCustomCommand(
            SessionCommand(OndaPlaybackService.CMD_SET_PREAMP, Bundle.EMPTY),
            args,
        )
    }

    fun stop() {
        playSequence.incrementAndGet()
        mainHandler.post {
            if (released) return@post
            mainHandler.removeCallbacks(progressTicker)
            controller?.stop()
            currentTrackId = null
            candidateQueue = emptyList()
            candidateIndex = 0
            emitState()
        }
    }

    fun release() {
        released = true
        playSequence.incrementAndGet()
        mainHandler.removeCallbacksAndMessages(null)
        pendingCommand = null
        pendingEqPreset = null
        pendingPreampDb = null
        eventSink = null
        controller?.removeListener(playerListener)
        controllerFuture?.let { MediaController.releaseFuture(it) }
        controllerFuture = null
        controller = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        emitState()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun scheduleTicker() {
        mainHandler.removeCallbacks(progressTicker)
        mainHandler.post(progressTicker)
    }

    private fun emitState() {
        if (released) return
        val player = controller ?: return
        if (eventSink == null) return

        val status = when (player.playbackState) {
            Player.STATE_BUFFERING -> "buffering"
            Player.STATE_ENDED -> "completed"
            Player.STATE_READY -> if (player.isPlaying) "playing" else "paused"
            else -> "idle"
        }

        val durationMs = player.duration.let { if (it == C.TIME_UNSET) 0L else it }
        val payload = mapOf(
            "type" to "state",
            "trackId" to currentTrackId,
            "status" to status,
            "isLocal" to isLocalSource,
            "positionMs" to player.currentPosition.coerceAtLeast(0L),
            "bufferedMs" to player.bufferedPosition.coerceAtLeast(0L),
            "durationMs" to durationMs.coerceAtLeast(0L),
            "speed" to player.playbackParameters.speed.toDouble(),
        )
        mainHandler.post {
            if (!released) {
                eventSink?.success(payload)
            }
        }
    }

    companion object {
        private const val STALL_TIMEOUT_MS = 12_000L
    }
}
