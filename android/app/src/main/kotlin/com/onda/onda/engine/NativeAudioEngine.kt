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
 * Guards controller binding against teardown races via [released], guards every
 * play command with a monotonic [AtomicLong] sequence token, and dispatches EQ
 * presets directly to the service's real ExoPlayer audio session ID.
 */
class NativeAudioEngine(
    context: Context,
) : EventChannel.StreamHandler {

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val playSequence = AtomicLong(0L)

    @Volatile
    private var released = false

    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var controller: MediaController? = null
    private var eventSink: EventChannel.EventSink? = null

    private var currentTrackId: String? = null
    private var isLocalSource: Boolean = false
    private var pendingCommand: ((MediaController) -> Unit)? = null
    private var pendingEqPreset: String? = null

    private val playerListener = object : Player.Listener {
        override fun onPlaybackStateChanged(playbackState: Int) {
            emitState()
            if (playbackState == Player.STATE_READY || playbackState == Player.STATE_BUFFERING) {
                scheduleTicker()
            }
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            emitState()
            if (isPlaying) {
                scheduleTicker()
            } else {
                mainHandler.removeCallbacks(progressTicker)
            }
        }

        override fun onPlayerError(error: PlaybackException) {
            mainHandler.post {
                if (released) return@post
                eventSink?.success(
                    mapOf(
                        "type" to "error",
                        "trackId" to currentTrackId,
                        "message" to (error.message ?: "Native audio stream error"),
                    ),
                )
            }
        }
    }

    private val progressTicker = object : Runnable {
        override fun run() {
            if (released) return
            emitState()
            val c = controller
            if (c != null && (c.isPlaying || c.playbackState == Player.STATE_BUFFERING)) {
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
    ) {
        if (released) return
        val seq = playSequence.incrementAndGet()
        mainHandler.post {
            if (released || seq != playSequence.get()) return@post
            currentTrackId = trackId
            isLocalSource = isLocal

            val metadata = MediaMetadata.Builder()
                .setTitle(title)
                .setArtist(artist)
                .apply {
                    if (!artworkUrl.isNullOrBlank()) {
                        setArtworkUri(Uri.parse(artworkUrl))
                    }
                }
                .build()

            val mediaItem = MediaItem.Builder()
                .setMediaId(trackId)
                .setUri(streamUrl)
                .setMediaMetadata(metadata)
                .build()

            val action: (MediaController) -> Unit = { player ->
                if (!released && seq == playSequence.get()) {
                    player.setMediaItem(mediaItem)
                    player.prepare()
                    if (startPositionMs > 0L) {
                        player.seekTo(startPositionMs)
                    }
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
    }

    fun pause() {
        mainHandler.post {
            if (released) return@post
            controller?.pause()
            emitState()
        }
    }

    fun resume() {
        mainHandler.post {
            if (released) return@post
            controller?.play()
            scheduleTicker()
            emitState()
        }
    }

    fun seekTo(positionMs: Long) {
        mainHandler.post {
            if (released) return@post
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

    private fun sendEqCommand(player: MediaController, preset: String) {
        val args = Bundle().apply {
            putString(OndaPlaybackService.ARG_EQ_PRESET, preset)
        }
        player.sendCustomCommand(
            SessionCommand(OndaPlaybackService.CMD_SET_EQ_PRESET, Bundle.EMPTY),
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
            emitState()
        }
    }

    fun release() {
        released = true
        playSequence.incrementAndGet()
        mainHandler.removeCallbacksAndMessages(null)
        pendingCommand = null
        pendingEqPreset = null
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
}
