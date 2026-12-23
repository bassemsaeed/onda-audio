package com.onda.onda.engine

import android.content.Context
import android.content.Intent
import android.media.audiofx.LoudnessEnhancer
import android.net.ConnectivityManager
import android.os.Bundle
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionResult
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

/**
 * Foreground MediaSessionService powered by AndroidX Media3 1.11.2.
 *
 * Performance & reliability stack:
 * - Shared [OndaHttpClient.mediaClient] pool (tight 10s/15s timeouts)
 * - [YoutubeChunkingDataSource] (2 MB byte-range chunks defeat CDN throttling on long videos)
 * - Safe [OndaStreamCache] LRU disk cache (0 bytes on replay/seek-back, bypassed for HLS/DASH)
 * - Fast-start [DefaultLoadControl] (600 ms startup buffer + 15 s back-buffer for instant rewinds)
 */
class OndaPlaybackService : MediaSessionService() {

    private var mediaSession: MediaSession? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null
    private var currentPreset: String = "flat"
    private var currentPreampDb: Int = 0
    private var currentAudioSessionId: Int = C.AUDIO_SESSION_ID_UNSET

    private val analyticsListener = object : AnalyticsListener {
        @OptIn(UnstableApi::class)
        override fun onAudioSessionIdChanged(
            eventTime: AnalyticsListener.EventTime,
            audioSessionId: Int,
        ) {
            if (audioSessionId != C.AUDIO_SESSION_ID_UNSET && audioSessionId > 0) {
                currentAudioSessionId = audioSessionId
                applyAudioGain()
            }
        }
    }

    private val sessionCallback = object : MediaSession.Callback {
        override fun onConnect(
            session: MediaSession,
            controller: MediaSession.ControllerInfo,
        ): MediaSession.ConnectionResult {
            val sessionCommands = MediaSession.ConnectionResult.DEFAULT_SESSION_COMMANDS
                .buildUpon()
                .add(SessionCommand(CMD_SET_EQ_PRESET, Bundle.EMPTY))
                .add(SessionCommand(CMD_SET_PREAMP, Bundle.EMPTY))
                .build()
            return MediaSession.ConnectionResult.AcceptedResultBuilder(session)
                .setAvailableSessionCommands(sessionCommands)
                .build()
        }

        override fun onCustomCommand(
            session: MediaSession,
            controller: MediaSession.ControllerInfo,
            customCommand: SessionCommand,
            args: Bundle,
        ): ListenableFuture<SessionResult> {
            when (customCommand.customAction) {
                CMD_SET_EQ_PRESET -> {
                    currentPreset = args.getString(ARG_EQ_PRESET, "flat")
                    applyAudioGain()
                    return Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
                }
                CMD_SET_PREAMP -> {
                    currentPreampDb = args.getInt(ARG_PREAMP_DB, 0).coerceIn(0, 9)
                    applyAudioGain()
                    return Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
                }
            }
            return super.onCustomCommand(session, controller, customCommand, args)
        }
    }

    @OptIn(UnstableApi::class)
    override fun onCreate() {
        super.onCreate()
        OndaDataSaverConfig.hydrate(this)

        val httpFactory = OkHttpDataSource.Factory(OndaHttpClient.mediaClient)
            .setUserAgent(OndaHttpClient.USER_AGENT)
        val chunkedHttpFactory = YoutubeChunkingDataSource.Factory(httpFactory)
        val cachedHttpFactory = OndaStreamCache.wrapDataSourceFactory(this, chunkedHttpFactory)
        val dataSourceFactory = DefaultDataSource.Factory(this, cachedHttpFactory)

        val extractorsFactory = DefaultExtractorsFactory()
            .setConstantBitrateSeekingEnabled(true)

        val isMetered = runCatching {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            cm?.isActiveNetworkMetered ?: false
        }.getOrDefault(false)

        val saveData = OndaDataSaverConfig.dataSaverEnabled || isMetered
        val loadControl = DefaultLoadControl.Builder()
            .setBufferDurationsMs(
                /* minBufferMs = */ if (saveData) 10_000 else 15_000,
                /* maxBufferMs = */ if (saveData) 25_000 else 50_000,
                /* bufferForPlaybackMs = */ 600,
                /* bufferForPlaybackAfterRebufferMs = */ 1_500,
            )
            .setBackBuffer(/* backBufferDurationMs = */ 15_000, /* retainBackBufferFromKeyframe = */ true)
            .setPrioritizeTimeOverSizeThresholds(true)
            .build()

        val player = ExoPlayer.Builder(this)
            .setMediaSourceFactory(DefaultMediaSourceFactory(dataSourceFactory, extractorsFactory))
            .setLoadControl(loadControl)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
                    .build(),
                /* handleAudioFocus = */ true,
            )
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .build()

        player.addAnalyticsListener(analyticsListener)

        mediaSession = MediaSession.Builder(this, player)
            .setCallback(sessionCallback)
            .build()
    }

    private fun applyAudioGain() {
        val eqGainMb = when (currentPreset) {
            "voice_boost" -> 450
            "deep_bass" -> 300
            "late_night" -> 180
            else -> 0
        }
        // Safe cap at +12 dB combined so LoudnessEnhancer never clips harshly.
        val totalGainMb = (eqGainMb + currentPreampDb * 100).coerceIn(0, 1200)

        if (totalGainMb == 0) {
            runCatching { loudnessEnhancer?.enabled = false }
            return
        }

        val sessionId = currentAudioSessionId
        if (sessionId == C.AUDIO_SESSION_ID_UNSET || sessionId <= 0) {
            return
        }

        runCatching {
            if (loudnessEnhancer == null) {
                loudnessEnhancer = LoudnessEnhancer(sessionId)
            }
            loudnessEnhancer?.setTargetGain(totalGainMb)
            loudnessEnhancer?.enabled = true
        }
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? {
        return mediaSession
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = mediaSession?.player
        if (player == null || !player.playWhenReady || player.mediaItemCount == 0) {
            stopSelf()
        }
    }

    @OptIn(UnstableApi::class)
    override fun onDestroy() {
        runCatching { loudnessEnhancer?.release() }
        loudnessEnhancer = null

        mediaSession?.run {
            (player as? ExoPlayer)?.removeAnalyticsListener(analyticsListener)
            player.release()
            release()
            mediaSession = null
        }

        super.onDestroy()
    }

    companion object {
        const val CMD_SET_EQ_PRESET = "com.onda.onda.SET_EQ_PRESET"
        const val ARG_EQ_PRESET = "preset"
        const val CMD_SET_PREAMP = "com.onda.onda.SET_PREAMP"
        const val ARG_PREAMP_DB = "preampDb"
    }
}
