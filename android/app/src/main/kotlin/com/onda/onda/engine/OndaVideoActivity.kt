package com.onda.onda.engine

import android.app.Activity
import android.app.Dialog
import android.app.PictureInPictureParams
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.media.audiofx.LoudnessEnhancer
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.util.Log
import android.util.Rational
import android.util.TypedValue
import android.view.GestureDetector
import android.view.Gravity
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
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
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File
import java.util.Locale
import kotlin.math.abs

/**
 * Fullscreen ad-free native Media3 video player for Onda.
 *
 * Features:
 * - Zero ads, zero WebView, zero YouTube SDK — native Media3 1.11.2 + SurfaceView
 * - MergingMediaSource pairing adaptive video (H.264/VP9/AV1) with Original audio
 * - Seamless Audio <-> Video handoff returning exact positionMs, trackKey & speed
 * - SponsorBlock (off/prompt/autoSkip) with colored seek markers, Undo & anti-loop guard
 * - Pro gestures: brightness (L), volume (R), horizontal scrub w/ chapter preview,
 *   double-tap skip, long-press 2x hold, pinch-to-zoom (1x-3x)
 * - True Android Picture-in-Picture (API 26+)
 * - Live Arabic RTL / Bilingual subtitle overlay + offline companion `.srt` parser
 * - Aspect modes (Fit/Fill/Zoom/Stretch/16:9), rotation lock, Chapters, A-B loop,
 *   Sleep timer, Speed (0.5x-2.5x), Audio track picker, LoudnessEnhancer Preamp Boost
 */
@OptIn(UnstableApi::class)
class OndaVideoActivity : Activity() {

    private data class VideoOption(
        val url: String,
        val height: Int,
        val resolution: String,
        val codec: String,
        val fps: Int,
        val bitrateKbps: Int,
        val mimeType: String,
        val isVideoOnly: Boolean,
    )

    private data class AudioTrackOption(
        val id: String,
        val label: String,
        val language: String,
        val isOriginal: Boolean,
        val url: String,
        val mimeType: String,
    )

    private data class ChapterMark(
        val title: String,
        val startMs: Long,
    )

    private data class SubtitleCue(
        val startMs: Long,
        val endMs: Long,
        val original: String,
        val translated: String,
    )

    private enum class AspectMode(val label: String) {
        FIT("Fit"),
        FILL("Fill"),
        ZOOM("Zoom"),
        STRETCH("Stretch"),
        RATIO_16_9("16:9"),
    }

    private enum class SubtitleDisplay(val label: String) {
        TRANSLATED("Sub"),
        BILINGUAL("Dual"),
        ORIGINAL("Orig"),
        OFF("Off"),
    }

    // Coroutines & timing
    private val activityScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val mainHandler = Handler(Looper.getMainLooper())

    // Media3 stack
    private var player: ExoPlayer? = null
    private var mediaSourceFactory: DefaultMediaSourceFactory? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null
    private var currentAudioSessionId: Int = C.AUDIO_SESSION_ID_UNSET

    // Launch configuration
    private var videoId: String = ""
    private var titleText: String = "Onda Video"
    private var channelText: String = ""
    private var isLocal: Boolean = false
    private var localPath: String? = null
    private var companionSrtPath: String? = null
    private var resumePositionMs: Long = 0L
    private var playbackSpeed: Float = 1.0f
    private var preampDb: Int = 0
    private var preferredAudioTrackKey: String = ""
    private var wifiMaxHeight: Int = 720
    private var cellularMaxHeight: Int = 360
    private var preferCodec: String = "auto" // auto | h264 | vp9
    private var skipSeconds: Int = 10
    private var subtitleTargetLang: String = "ar"
    private var subtitleFontSizeSp: Float = 16f
    private var subtitleBgOpacity: Float = 0.72f
    private var sponsorBlockModes: Map<String, String> = emptyMap()

    // Runtime streams & state
    private var videoOptions: List<VideoOption> = emptyList()
    private var audioTracks: List<AudioTrackOption> = emptyList()
    private var selectedVideoOption: VideoOption? = null
    private var selectedAudioTrack: AudioTrackOption? = null
    private var qualityModeAuto: Boolean = true
    private var chapters: List<ChapterMark> = emptyList()
    private var sponsorSegments: List<SponsorBlockClient.Segment> = emptyList()
    private val skippedSegmentIds = HashSet<String>()
    private var lastSponsorUndoSegment: SponsorBlockClient.Segment? = null
    private var activePromptSegment: SponsorBlockClient.Segment? = null
    private var subtitleCues: List<SubtitleCue> = emptyList()
    private var subtitleMode: SubtitleDisplay = SubtitleDisplay.TRANSLATED
    private var aspectMode: AspectMode = AspectMode.FIT
    private var rotationLockedLandscape: Boolean = false
    private var videoWidth: Int = 16
    private var videoHeight: Int = 9
    private var zoomScale: Float = 1.0f
    private var loopAMs: Long? = null
    private var loopBMs: Long? = null
    private var sleepTimerDeadlineMs: Long = 0L
    private var hudVisible: Boolean = true
    private var tempSpeedHolding: Boolean = false
    private var speedBeforeHold: Float = 1.0f
    private var videoCompleted: Boolean = false
    private var lastSubtitleText: String = ""
    private var failedFallbackCount: Int = 0

    // Touch / gesture state
    private var audioManager: AudioManager? = null
    private var gestureMode: Int = GESTURE_NONE
    private var gestureStartX: Float = 0f
    private var gestureStartY: Float = 0f
    private var gestureStartBrightness: Float = 0.5f
    private var gestureStartVolume: Int = 0
    private var gestureStartPosMs: Long = 0L
    private var gesturePendingSeekMs: Long = -1L
    private lateinit var gestureDetector: GestureDetector
    private lateinit var scaleDetector: ScaleGestureDetector

    // Views
    private lateinit var rootLayout: FrameLayout
    private lateinit var surfaceContainer: FrameLayout
    private lateinit var surfaceView: SurfaceView
    private lateinit var hudOverlay: FrameLayout
    private lateinit var bufferingSpinner: ProgressBar
    private lateinit var subtitleOverlay: TextView
    private lateinit var gesturePill: TextView
    private lateinit var sponsorPill: LinearLayout
    private lateinit var sponsorPillLabel: TextView
    private lateinit var sponsorPillAction: TextView
    private lateinit var titleView: TextView
    private lateinit var subtitleMetaView: TextView
    private lateinit var currentTimeView: TextView
    private lateinit var totalTimeView: TextView
    private lateinit var seekBar: OndaVideoSeekBar
    private lateinit var playPauseBtn: ImageView
    private lateinit var qualityChip: TextView
    private lateinit var aspectChip: TextView
    private lateinit var subChip: TextView
    private lateinit var speedChip: TextView
    private lateinit var abChip: TextView

    private val hideHudRunnable = Runnable { setHudVisible(false) }
    private val hideGesturePillRunnable = Runnable { gesturePill.visibility = View.GONE }
    private val hideSponsorPillRunnable = Runnable {
        sponsorPill.visibility = View.GONE
        activePromptSegment = null
        lastSponsorUndoSegment = null
    }

    private val tickerRunnable = object : Runnable {
        override fun run() {
            if (isFinishing || isDestroyed) return
            try {
                val p = player ?: return
                val pos = p.currentPosition.coerceAtLeast(0L)
                val dur = p.duration.let { if (it == C.TIME_UNSET) 0L else it }.coerceAtLeast(0L)
                val buf = p.bufferedPosition.coerceAtLeast(0L)

                if (gestureMode != GESTURE_SEEK) {
                    currentTimeView.text = formatDuration(pos)
                    totalTimeView.text = formatDuration(dur)
                    seekBar.updateState(
                        positionMs = pos,
                        bufferedMs = buf,
                        durationMs = dur,
                        segments = sponsorSegments,
                        chapterPositionsMs = chapters.map { it.startMs },
                        loopAMs = loopAMs,
                        loopBMs = loopBMs,
                    )
                }

                // A-B loop check
                val a = loopAMs
                val b = loopBMs
                if (a != null && b != null && b > a + 500L && pos >= b) {
                    p.seekTo(a)
                }

                // Sleep timer check
                if (sleepTimerDeadlineMs > 0L && System.currentTimeMillis() >= sleepTimerDeadlineMs) {
                    sleepTimerDeadlineMs = 0L
                    p.pause()
                    showGesturePill("Sleep timer ended", autoHideMs = 2500L)
                }

                // SponsorBlock check
                if (!isLocal && sponsorSegments.isNotEmpty() && p.isPlaying) {
                    checkSponsorBlock(pos, p)
                }

                // Live subtitle update
                updateSubtitleOverlay(pos)
            } catch (t: Throwable) {
                Log.w(TAG, "Ticker error", t)
            }
            if (!isFinishing && !isDestroyed) {
                mainHandler.postDelayed(this, 250L)
            }
        }
    }

    private val playerListener = object : Player.Listener {
        override fun onPlaybackStateChanged(playbackState: Int) {
            if (isFinishing || isDestroyed || !::bufferingSpinner.isInitialized) return
            bufferingSpinner.visibility =
                if (playbackState == Player.STATE_BUFFERING) View.VISIBLE else View.GONE
            if (playbackState == Player.STATE_ENDED) {
                videoCompleted = true
                playPauseBtn.setImageDrawable(OndaVideoIcons.replay())
                setHudVisible(true)
            }
            updatePlayPauseGlyph()
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            if (isFinishing || isDestroyed || !::playPauseBtn.isInitialized) return
            updatePlayPauseGlyph()
            if (isPlaying) {
                scheduleHudAutoHide()
            } else {
                mainHandler.removeCallbacks(hideHudRunnable)
            }
        }

        override fun onVideoSizeChanged(size: VideoSize) {
            if (isFinishing || isDestroyed || !::rootLayout.isInitialized) return
            if (size.width > 0 && size.height > 0) {
                videoWidth = size.width
                videoHeight = size.height
                rootLayout.post {
                    if (!isFinishing && !isDestroyed) applyAspectMode()
                }
            }
        }

        override fun onPlayerError(error: PlaybackException) {
            Log.e(TAG, "Media3 player error: ${error.errorCodeName}", error)
            if (isFinishing || isDestroyed || !::bufferingSpinner.isInitialized) return
            bufferingSpinner.visibility = View.GONE
            if (!isLocal && failedFallbackCount < 3) {
                failedFallbackCount++
                val currentH = selectedVideoOption?.height ?: 1080
                val lowerOption = videoOptions.firstOrNull { it.height < currentH }
                    ?: videoOptions.firstOrNull { !it.isVideoOnly && it.url != selectedVideoOption?.url }
                if (lowerOption != null) {
                    val pos = player?.currentPosition?.coerceAtLeast(0L) ?: resumePositionMs
                    selectedVideoOption = lowerOption
                    qualityChip.text = "${lowerOption.height}p"
                    showGesturePill("Switching to ${lowerOption.height}p…", autoHideMs = 2000L)
                    playCurrentSelection(pos)
                    return
                }
            }
            showGesturePill("Stream error — tap Audio to switch", autoHideMs = 3500L)
            setHudVisible(true)
        }
    }

    private val analyticsListener = object : AnalyticsListener {
        override fun onAudioSessionIdChanged(
            eventTime: AnalyticsListener.EventTime,
            audioSessionId: Int,
        ) {
            if (audioSessionId != C.AUDIO_SESSION_ID_UNSET && audioSessionId > 0) {
                currentAudioSessionId = audioSessionId
                applyPreampGain()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            parseLaunchExtras(intent)
            buildUi()
            // CRITICAL: hideSystemBars() uses window.insetsController on API 30+,
            // which MUST only run AFTER setContentView(rootLayout) attaches DecorView!
            rootLayout.post {
                if (!isFinishing && !isDestroyed) {
                    hideSystemBars()
                }
            }
            initGestures()
            initPlayer()

            mainHandler.post(tickerRunnable)
            loadInitialMedia()
        } catch (t: Throwable) {
            Log.e(TAG, "Video player failed to initialize", t)
            val data = Intent().apply {
                putExtra(RESULT_POSITION_MS, resumePositionMs)
                putExtra(RESULT_SWITCH_TO_AUDIO, false)
                putExtra(RESULT_ERROR, "${t.javaClass.simpleName}: ${t.message ?: "Video failed to open"}")
            }
            setResult(Activity.RESULT_OK, data)
            finish()
        }
    }

    private fun parseLaunchExtras(src: Intent) {
        videoId = src.getStringExtra(EXTRA_VIDEO_ID).orEmpty()
        titleText = src.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() } ?: "Onda Video"
        channelText = src.getStringExtra(EXTRA_CHANNEL).orEmpty()
        isLocal = src.getBooleanExtra(EXTRA_IS_LOCAL, false)
        localPath = src.getStringExtra(EXTRA_LOCAL_PATH)
        companionSrtPath = src.getStringExtra(EXTRA_COMPANION_SRT)
        resumePositionMs = src.getLongExtra(EXTRA_POSITION_MS, 0L).coerceAtLeast(0L)
        playbackSpeed = src.getFloatExtra(EXTRA_SPEED, 1.0f)
            .let { if (it.isNaN() || it.isInfinite()) 1.0f else it }
            .coerceIn(0.5f, 2.5f)
        preampDb = src.getIntExtra(EXTRA_PREAMP_DB, 0).coerceIn(0, 9)
        preferredAudioTrackKey = src.getStringExtra(EXTRA_AUDIO_TRACK_KEY).orEmpty()
        wifiMaxHeight = src.getIntExtra(EXTRA_WIFI_MAX_HEIGHT, 720).coerceIn(144, 2160)
        cellularMaxHeight = src.getIntExtra(EXTRA_CELLULAR_MAX_HEIGHT, 360).coerceIn(144, 2160)
        preferCodec = src.getStringExtra(EXTRA_PREFER_CODEC)?.lowercase(Locale.US) ?: "auto"
        skipSeconds = src.getIntExtra(EXTRA_SKIP_SECONDS, 10).coerceIn(5, 60)
        subtitleTargetLang = src.getStringExtra(EXTRA_SUBTITLE_LANG)?.ifBlank { "ar" } ?: "ar"
        subtitleFontSizeSp = src.getFloatExtra(EXTRA_SUBTITLE_FONT_SIZE, 16f)
            .let { if (it.isNaN() || it.isInfinite()) 16f else it }
            .coerceIn(12f, 28f)
        subtitleBgOpacity = src.getFloatExtra(EXTRA_SUBTITLE_BG_OPACITY, 0.72f)
            .let { if (it.isNaN() || it.isInfinite()) 0.72f else it }
            .coerceIn(0f, 1f)
        val sbJson = src.getStringExtra(EXTRA_SPONSORBLOCK_JSON).orEmpty()
        sponsorBlockModes = parseSponsorBlockModes(sbJson)
    }

    private fun parseSponsorBlockModes(raw: String): Map<String, String> {
        if (raw.isBlank()) return defaultSponsorModes()
        return runCatching {
            val obj = JSONObject(raw)
            val map = linkedMapOf<String, String>()
            for (cat in SponsorBlockClient.SUPPORTED_CATEGORIES) {
                val mode = obj.optString(cat, defaultSponsorModes()[cat] ?: "off")
                map[cat] = when (mode) {
                    "autoSkip", "prompt", "off" -> mode
                    else -> "off"
                }
            }
            map
        }.getOrDefault(defaultSponsorModes())
    }

    private fun defaultSponsorModes(): Map<String, String> = mapOf(
        "sponsor" to "autoSkip",
        "intro" to "prompt",
        "outro" to "prompt",
        "selfpromo" to "prompt",
        "interaction" to "off",
    )

    private fun buildUi() {
        rootLayout = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            keepScreenOn = true
        }

        // Video Surface container (centered, aspect-scaled, pinch-zoomed)
        surfaceContainer = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                Gravity.CENTER,
            )
        }
        surfaceView = SurfaceView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                Gravity.CENTER,
            )
        }
        surfaceContainer.addView(surfaceView)
        rootLayout.addView(surfaceContainer)

        // Buffering spinner
        bufferingSpinner = ProgressBar(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(46), dp(46), Gravity.CENTER)
            visibility = View.VISIBLE
        }
        rootLayout.addView(bufferingSpinner)

        // Live Subtitle Overlay (Arabic RTL aware!)
        subtitleOverlay = TextView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
            ).apply {
                bottomMargin = dp(86)
                marginStart = dp(24)
                marginEnd = dp(24)
            }
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, subtitleFontSizeSp)
            gravity = Gravity.CENTER
            textAlignment = View.TEXT_ALIGNMENT_CENTER
            setPadding(dp(12), dp(6), dp(12), dp(6))
            background = GradientDrawable().apply {
                setColor(Color.argb((subtitleBgOpacity * 255).toInt().coerceIn(0, 255), 10, 12, 16))
                cornerRadius = dp(10).toFloat()
            }
            visibility = View.GONE
        }
        rootLayout.addView(subtitleOverlay)

        // Transient gesture feedback pill (brightness / volume / scrub / 2x hold)
        gesturePill = TextView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            )
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            setPadding(dp(18), dp(10), dp(18), dp(10))
            background = roundedBg(Color.argb(215, 16, 20, 26), 24f)
            visibility = View.GONE
        }
        rootLayout.addView(gesturePill)

        // SponsorBlock Skip / Undo pill
        sponsorPill = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(8), dp(10), dp(8))
            background = roundedBg(Color.argb(230, 16, 22, 28), 22f, Color.argb(120, 255, 255, 255))
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM or Gravity.END,
            ).apply {
                bottomMargin = dp(104)
                marginEnd = dp(20)
            }
            visibility = View.GONE
        }
        sponsorPillLabel = TextView(this).apply {
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            setPadding(0, 0, dp(10), 0)
        }
        sponsorPillAction = TextView(this).apply {
            setTextColor(Color.BLACK)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            setPadding(dp(12), dp(5), dp(12), dp(5))
            background = roundedBg(0xFF00D46A.toInt(), 16f)
        }
        sponsorPill.addView(sponsorPillLabel)
        sponsorPill.addView(sponsorPillAction)
        rootLayout.addView(sponsorPill)

        // HUD Overlay
        hudOverlay = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }

        // Top Bar (Modern YouTube-grade glassmorphic header)
        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(14), dp(14), dp(16))
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(Color.argb(215, 5, 7, 10), Color.TRANSPARENT),
            )
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP,
            )
        }
        val backBtn = makeVectorCircleBtn(OndaVideoIcons.chevronDown(), 40, 10, false) {
            finishWithResult(switchToAudio = false)
        }
        val titleCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginStart = dp(10)
                marginEnd = dp(10)
            }
        }
        titleView = TextView(this).apply {
            text = titleText
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        subtitleMetaView = TextView(this).apply {
            text = channelText
            setTextColor(Color.argb(195, 220, 228, 238))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        titleCol.addView(titleView)
        titleCol.addView(subtitleMetaView)

        // Connected Audio | Video pill switcher (matches inline NowPlayingSheet!)
        val modeSwitcher = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(3), dp(3), dp(3), dp(3))
            background = roundedBg(Color.argb(170, 18, 22, 30), 22f, Color.argb(48, 255, 255, 255))
        }
        val audioSeg = TextView(this).apply {
            text = "Audio"
            setTextColor(Color.argb(215, 235, 240, 248))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            setPadding(dp(11), dp(5), dp(11), dp(5))
            setOnClickListener { finishWithResult(switchToAudio = true) }
        }
        val videoSeg = TextView(this).apply {
            text = "Video"
            setTextColor(0xFF0B1014.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            setPadding(dp(11), dp(5), dp(11), dp(5))
            background = roundedBg(0xFF7CF0D6.toInt(), 18f)
        }
        modeSwitcher.addView(audioSeg)
        modeSwitcher.addView(videoSeg)

        val pipBtn = makeVectorCircleBtn(OndaVideoIcons.pip(), 38, 9, true) {
            enterPipMode()
        }
        val moreBtn = makeVectorCircleBtn(OndaVideoIcons.settings(), 38, 9, true) {
            showMoreMenu()
        }

        topBar.addView(backBtn)
        topBar.addView(titleCol)
        topBar.addView(modeSwitcher)
        topBar.addView(space(dp(6)))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            topBar.addView(pipBtn)
            topBar.addView(space(dp(6)))
        }
        topBar.addView(moreBtn)
        hudOverlay.addView(topBar)

        // Center transport controls (sleek translucent vector circles)
        val centerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            )
        }
        val rewindBtn = makeSkipControl(forward = false, seconds = skipSeconds) {
            seekRelative(-skipSeconds * 1000L)
        }
        playPauseBtn = makeVectorCircleBtn(OndaVideoIcons.pause(), 68, 16, true, fillAlpha = 185) {
            togglePlayPause()
        }
        val forwardBtn = makeSkipControl(forward = true, seconds = skipSeconds) {
            seekRelative(skipSeconds * 1000L)
        }
        centerRow.addView(rewindBtn)
        centerRow.addView(space(dp(28)))
        centerRow.addView(playPauseBtn)
        centerRow.addView(space(dp(28)))
        centerRow.addView(forwardBtn)
        hudOverlay.addView(centerRow)

        // Bottom Bar
        val bottomBar = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(14))
            background = GradientDrawable(
                GradientDrawable.Orientation.BOTTOM_TOP,
                intArrayOf(Color.argb(215, 0, 0, 0), Color.TRANSPARENT),
            )
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM,
            )
        }

        // Time + Seek bar row
        val timeSeekRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        currentTimeView = TextView(this).apply {
            text = "0:00"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            fontFeatureSettings = "tnum"
        }
        totalTimeView = TextView(this).apply {
            text = "0:00"
            setTextColor(Color.argb(190, 255, 255, 255))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            fontFeatureSettings = "tnum"
        }
        seekBar = OndaVideoSeekBar(this) { targetMs ->
            player?.seekTo(targetMs)
            scheduleHudAutoHide()
        }.apply {
            layoutParams = LinearLayout.LayoutParams(0, dp(30), 1f).apply {
                marginStart = dp(10)
                marginEnd = dp(10)
            }
        }
        timeSeekRow.addView(currentTimeView)
        timeSeekRow.addView(seekBar)
        timeSeekRow.addView(totalTimeView)
        bottomBar.addView(timeSeekRow)

        // Quick action chips row (horizontally scrollable on narrow portrait screens)
        val chipScroll = HorizontalScrollView(this).apply {
            isHorizontalScrollBarEnabled = false
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            )
        }
        val chipRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(6), 0, 0)
        }
        qualityChip = makePillChip(if (isLocal) "Local" else "Auto") {
            if (!isLocal) showQualityPicker()
        }
        subChip = makePillChip(subtitleMode.label) { cycleSubtitleMode() }
        speedChip = makePillChip(formatSpeed(playbackSpeed)) { showSpeedPicker() }
        aspectChip = makePillChip(aspectMode.label) { cycleAspectMode() }
        abChip = makePillChip("A–B") { cycleAbLoop() }
        val rotateChip = makePillChip("Rotate") { toggleRotationLock() }

        chipRow.addView(qualityChip)
        chipRow.addView(space(dp(6)))
        chipRow.addView(subChip)
        chipRow.addView(space(dp(6)))
        chipRow.addView(speedChip)
        chipRow.addView(space(dp(6)))
        chipRow.addView(aspectChip)
        chipRow.addView(space(dp(6)))
        chipRow.addView(abChip)
        chipRow.addView(space(dp(6)))
        chipRow.addView(rotateChip)
        chipScroll.addView(chipRow)
        bottomBar.addView(chipScroll)

        hudOverlay.addView(bottomBar)
        rootLayout.addView(hudOverlay)

        // Touch interceptor view sits right above surfaceView, below HUD buttons
        val touchLayer = View(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
            setOnTouchListener { _, ev -> handleSurfaceTouch(ev) }
        }
        rootLayout.addView(touchLayer, 1)

        setContentView(rootLayout)
    }

    private fun initGestures() {
        scaleDetector = ScaleGestureDetector(
            this,
            object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
                override fun onScale(detector: ScaleGestureDetector): Boolean {
                    zoomScale = (zoomScale * detector.scaleFactor).coerceIn(1.0f, 3.0f)
                    surfaceContainer.scaleX = zoomScale
                    surfaceContainer.scaleY = zoomScale
                    showGesturePill(String.format(Locale.US, "%.1f×", zoomScale), 900L)
                    return true
                }
            },
        )

        gestureDetector = GestureDetector(
            this,
            object : GestureDetector.SimpleOnGestureListener() {
                override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                    setHudVisible(!hudVisible)
                    return true
                }

                override fun onDoubleTap(e: MotionEvent): Boolean {
                    val isRight = e.x > rootLayout.width / 2f
                    val deltaMs = (if (isRight) skipSeconds else -skipSeconds) * 1000L
                    seekRelative(deltaMs)
                    showGesturePill(if (isRight) "+${skipSeconds}s" else "-${skipSeconds}s", 800L)
                    return true
                }

                override fun onLongPress(e: MotionEvent) {
                    val p = player ?: return
                    if (!p.isPlaying || tempSpeedHolding) return
                    tempSpeedHolding = true
                    speedBeforeHold = playbackSpeed
                    p.playbackParameters = PlaybackParameters(2.0f)
                    showGesturePill("2× Hold", autoHideMs = 0L)
                }
            },
        )
    }

    private fun handleSurfaceTouch(ev: MotionEvent): Boolean {
        scaleDetector.onTouchEvent(ev)
        gestureDetector.onTouchEvent(ev)
        if (scaleDetector.isInProgress) {
            gestureMode = GESTURE_NONE
            return true
        }

        when (ev.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                gestureMode = GESTURE_NONE
                gestureStartX = ev.x
                gestureStartY = ev.y
                gestureStartBrightness = window.attributes.screenBrightness.let {
                    if (it <= 0f) 0.5f else it
                }
                gestureStartVolume = audioManager?.getStreamVolume(AudioManager.STREAM_MUSIC) ?: 0
                gestureStartPosMs = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
                gesturePendingSeekMs = -1L
            }

            MotionEvent.ACTION_MOVE -> {
                if (tempSpeedHolding) return true
                val dx = ev.x - gestureStartX
                val dy = ev.y - gestureStartY
                val slop = dp(18).toFloat()

                if (gestureMode == GESTURE_NONE && (abs(dx) > slop || abs(dy) > slop)) {
                    gestureMode = if (abs(dx) > abs(dy) * 1.2f) {
                        GESTURE_SEEK
                    } else if (gestureStartX < rootLayout.width / 2f) {
                        GESTURE_BRIGHTNESS
                    } else {
                        GESTURE_VOLUME
                    }
                }

                when (gestureMode) {
                    GESTURE_BRIGHTNESS -> {
                        val delta = -dy / (rootLayout.height * 0.65f)
                        val next = (gestureStartBrightness + delta).coerceIn(0.02f, 1.0f)
                        val lp = window.attributes
                        lp.screenBrightness = next
                        window.attributes = lp
                        showGesturePill("Brightness ${(next * 100).toInt()}%", autoHideMs = 0L)
                    }

                    GESTURE_VOLUME -> {
                        val am = audioManager ?: return true
                        val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        val delta = (-dy / (rootLayout.height * 0.65f)) * maxVol
                        val next = (gestureStartVolume + delta).toInt().coerceIn(0, maxVol)
                        am.setStreamVolume(AudioManager.STREAM_MUSIC, next, 0)
                        val pct = (next * 100) / maxVol
                        showGesturePill("Volume $pct%", autoHideMs = 0L)
                    }

                    GESTURE_SEEK -> {
                        val p = player ?: return true
                        val dur = p.duration.let { if (it == C.TIME_UNSET) 0L else it }
                        if (dur <= 0L) return true
                        val spanMs = minOf(dur, 180_000L) // full width swipe ~3 min scrub
                        val offsetMs = ((dx / rootLayout.width.coerceAtLeast(1)) * spanMs).toLong()
                        val target = (gestureStartPosMs + offsetMs).coerceIn(0L, dur)
                        gesturePendingSeekMs = target
                        currentTimeView.text = formatDuration(target)
                        seekBar.updateState(
                            positionMs = target,
                            bufferedMs = p.bufferedPosition.coerceAtLeast(0L),
                            durationMs = dur,
                            segments = sponsorSegments,
                            chapterPositionsMs = chapters.map { it.startMs },
                            loopAMs = loopAMs,
                            loopBMs = loopBMs,
                        )
                        val chapterName = chapters.lastOrNull { it.startMs <= target }?.title
                        val label = if (!chapterName.isNullOrBlank()) {
                            "${formatDuration(target)} · $chapterName"
                        } else {
                            formatDuration(target)
                        }
                        showGesturePill(label, autoHideMs = 0L)
                    }
                }
            }

            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (tempSpeedHolding) {
                    tempSpeedHolding = false
                    player?.playbackParameters = PlaybackParameters(speedBeforeHold)
                    gesturePill.visibility = View.GONE
                }
                if (gestureMode == GESTURE_SEEK && gesturePendingSeekMs >= 0L) {
                    player?.seekTo(gesturePendingSeekMs)
                    gesturePendingSeekMs = -1L
                }
                if (gestureMode != GESTURE_NONE) {
                    mainHandler.removeCallbacks(hideGesturePillRunnable)
                    mainHandler.postDelayed(hideGesturePillRunnable, 650L)
                }
                gestureMode = GESTURE_NONE
            }
        }
        return true
    }

    private fun initPlayer() {
        val httpFactory = OkHttpDataSource.Factory(OndaHttpClient.mediaClient)
            .setUserAgent(OndaHttpClient.USER_AGENT)
        val chunkedFactory = YoutubeChunkingDataSource.Factory(httpFactory)
        val cachedFactory = OndaStreamCache.wrapDataSourceFactory(this, chunkedFactory)
        val dataSourceFactory = DefaultDataSource.Factory(this, cachedFactory)
        val extractorsFactory = DefaultExtractorsFactory().setConstantBitrateSeekingEnabled(true)

        val msFactory = DefaultMediaSourceFactory(dataSourceFactory, extractorsFactory)
        mediaSourceFactory = msFactory

        val loadControl = DefaultLoadControl.Builder()
            .setBufferDurationsMs(12_000, 45_000, 800, 1_800)
            .setBackBuffer(15_000, true)
            .build()

        val exo = ExoPlayer.Builder(this)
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

        exo.setVideoSurfaceView(surfaceView)
        exo.playbackParameters = PlaybackParameters(playbackSpeed)
        exo.addListener(playerListener)
        exo.addAnalyticsListener(analyticsListener)
        player = exo
    }

    private fun loadInitialMedia() {
        if (isLocal && !localPath.isNullOrBlank()) {
            val file = File(localPath!!)
            if (!file.exists()) {
                showGesturePill("Downloaded file not found", autoHideMs = 3000L)
                return
            }
            qualityChip.text = "Offline"
            val item = MediaItem.fromUri(Uri.fromFile(file))
            player?.setMediaItem(item, resumePositionMs)
            player?.prepare()
            player?.playWhenReady = true
            loadOfflineCompanionSubtitles(file)
            return
        }

        if (videoId.isBlank()) {
            showGesturePill("Missing video ID", autoHideMs = 2500L)
            return
        }

        activityScope.launch {
            try {
                val yt = OndaEngineRegistry.youtubeEngine()
                val resolved = yt.resolveStreams(videoId)
                if (isFinishing || isDestroyed) return@launch

                @Suppress("UNCHECKED_CAST")
                val rawVideoOpts = (resolved["videoPlaybackOptions"] as? List<Map<String, Any?>>).orEmpty()
                videoOptions = rawVideoOpts.mapNotNull { m ->
                    val url = m["url"] as? String ?: return@mapNotNull null
                    VideoOption(
                        url = url,
                        height = (m["height"] as? Number)?.toInt() ?: 0,
                        resolution = (m["resolution"] as? String) ?: "Auto",
                        codec = (m["codec"] as? String) ?: "h264",
                        fps = (m["fps"] as? Number)?.toInt() ?: 30,
                        bitrateKbps = (m["bitrateKbps"] as? Number)?.toInt() ?: 0,
                        mimeType = (m["mimeType"] as? String) ?: "video/mp4",
                        isVideoOnly = (m["isVideoOnly"] as? Boolean) ?: true,
                    )
                }

                @Suppress("UNCHECKED_CAST")
                val rawTracks = (resolved["audioTracks"] as? List<Map<String, Any?>>).orEmpty()
                audioTracks = rawTracks.mapNotNull { m ->
                    val url = m["url"] as? String ?: return@mapNotNull null
                    AudioTrackOption(
                        id = (m["id"] as? String) ?: "orig",
                        label = (m["label"] as? String) ?: "Original",
                        language = (m["language"] as? String) ?: "",
                        isOriginal = (m["isOriginal"] as? Boolean) ?: false,
                        url = url,
                        mimeType = (m["mimeType"] as? String) ?: "audio/mp4",
                    )
                }

                @Suppress("UNCHECKED_CAST")
                val rawChapters = (resolved["chapters"] as? List<Map<String, Any?>>).orEmpty()
                chapters = rawChapters.mapNotNull { m ->
                    val t = (m["title"] as? String)?.trim().orEmpty()
                    val sec = (m["startSeconds"] as? Number)?.toLong() ?: return@mapNotNull null
                    if (t.isEmpty()) null else ChapterMark(t, sec * 1000L)
                }

                selectedAudioTrack = audioTracks.firstOrNull {
                    preferredAudioTrackKey.isNotEmpty() && it.id == preferredAudioTrackKey
                } ?: audioTracks.firstOrNull { it.isOriginal } ?: audioTracks.firstOrNull()

                selectedVideoOption = pickAutoVideoOption()
                if (selectedVideoOption == null) {
                    showGesturePill("No video stream available", autoHideMs = 3000L)
                    bufferingSpinner.visibility = View.GONE
                    return@launch
                }
                qualityChip.text = "Auto · ${selectedVideoOption!!.height}p"
                playCurrentSelection(resumePositionMs)

                // Fetch SponsorBlock & Subtitles in parallel without blocking video start!
                launch { loadSponsorBlockSegments() }
                launch { loadOnlineSubtitles() }
            } catch (t: Throwable) {
                Log.e(TAG, "Failed to load video stream", t)
                if (!isFinishing && !isDestroyed && ::bufferingSpinner.isInitialized) {
                    bufferingSpinner.visibility = View.GONE
                    showGesturePill("Failed to load video stream", autoHideMs = 3000L)
                }
            }
        }
    }

    private fun pickAutoVideoOption(): VideoOption? {
        if (videoOptions.isEmpty()) return null
        val maxCap = if (isOnUnmeteredWifi()) wifiMaxHeight else cellularMaxHeight
        val underCap = videoOptions.filter { it.height <= maxCap }
        val pool = if (underCap.isNotEmpty()) underCap else listOf(videoOptions.last())
        val maxHeight = pool.maxOf { it.height }
        val topTier = pool.filter { it.height == maxHeight }
        return topTier.sortedWith(
            compareBy<VideoOption> {
                when (preferCodec) {
                    "h264" -> if (it.codec == "h264") 0 else 1
                    "vp9" -> if (it.codec == "vp9" || it.codec == "av1") 0 else 1
                    else -> if (it.codec == "h264") 0 else if (it.codec == "vp9") 1 else 2
                }
            }.thenByDescending { it.isVideoOnly },
        ).firstOrNull()
    }

    private fun playCurrentSelection(startPosMs: Long) {
        val exo = player ?: return
        val factory = mediaSourceFactory ?: return
        val vOpt = selectedVideoOption ?: return
        val safePos = startPosMs.coerceAtLeast(0L)

        try {
            val videoItem = MediaItem.Builder()
                .setUri(vOpt.url)
                .setMimeType(vOpt.mimeType)
                .setCustomCacheKey("ondav_${videoId}_${vOpt.height}_${vOpt.codec}")
                .build()
            val videoSource = factory.createMediaSource(videoItem)

            val aTrack = selectedAudioTrack
            val source = if (vOpt.isVideoOnly && aTrack != null) {
                val audioItem = MediaItem.Builder()
                    .setUri(aTrack.url)
                    .setMimeType(aTrack.mimeType)
                    .setCustomCacheKey("onda_${videoId}_${aTrack.id}_v")
                    .build()
                val audioSource = factory.createMediaSource(audioItem)
                MergingMediaSource(true, videoSource, audioSource)
            } else {
                videoSource
            }

            exo.setMediaSource(source, safePos)
            exo.prepare()
            exo.playWhenReady = true
        } catch (t: Throwable) {
            Log.e(TAG, "playCurrentSelection failed", t)
            bufferingSpinner.visibility = View.GONE
            showGesturePill("Stream failed: ${t.message ?: "error"}", autoHideMs = 3000L)
            setHudVisible(true)
        }
    }

    private suspend fun loadSponsorBlockSegments() {
        val activeCats = sponsorBlockModes.filterValues { it != "off" }.keys
        if (activeCats.isEmpty()) return
        val segments = SponsorBlockClient.fetchSegments(
            videoId = videoId,
            categories = activeCats,
            durationMs = player?.duration?.takeIf { it != C.TIME_UNSET } ?: 0L,
        )
        sponsorSegments = segments
    }

    private fun checkSponsorBlock(posMs: Long, exo: ExoPlayer) {
        for (seg in sponsorSegments) {
            if (posMs < seg.startMs || posMs >= seg.endMs - 300L) continue
            if (seg.id in skippedSegmentIds) continue
            val mode = sponsorBlockModes[seg.category] ?: "off"
            if (mode == "autoSkip") {
                skippedSegmentIds.add(seg.id)
                lastSponsorUndoSegment = seg
                activePromptSegment = null
                exo.seekTo(seg.endMs)
                showSponsorPill(
                    label = "Skipped ${SponsorBlockClient.displayLabel(seg.category)}",
                    actionText = "Undo",
                    color = SponsorBlockClient.markerColor(seg.category),
                    autoHideMs = 3800L,
                ) {
                    val back = lastSponsorUndoSegment ?: return@showSponsorPill
                    exo.seekTo(back.startMs)
                    sponsorPill.visibility = View.GONE
                }
                return
            } else if (mode == "prompt") {
                if (activePromptSegment?.id == seg.id) return
                activePromptSegment = seg
                lastSponsorUndoSegment = null
                showSponsorPill(
                    label = SponsorBlockClient.displayLabel(seg.category),
                    actionText = "Skip",
                    color = SponsorBlockClient.markerColor(seg.category),
                    autoHideMs = 8000L,
                ) {
                    val target = activePromptSegment ?: return@showSponsorPill
                    skippedSegmentIds.add(target.id)
                    exo.seekTo(target.endMs)
                    sponsorPill.visibility = View.GONE
                    activePromptSegment = null
                }
                return
            }
        }
    }

    private fun showSponsorPill(
        label: String,
        actionText: String,
        color: Int,
        autoHideMs: Long,
        onAction: () -> Unit,
    ) {
        sponsorPillLabel.text = label
        sponsorPillAction.text = actionText
        sponsorPillAction.background = roundedBg(color, 16f)
        sponsorPillAction.setOnClickListener { onAction() }
        sponsorPill.visibility = View.VISIBLE
        mainHandler.removeCallbacks(hideSponsorPillRunnable)
        mainHandler.postDelayed(hideSponsorPillRunnable, autoHideMs)
    }

    private suspend fun loadOnlineSubtitles() {
        val result = runCatching {
            OndaEngineRegistry.subtitleEngine(this@OndaVideoActivity).fetchTranscript(
                videoIdOrUrl = videoId,
                targetLang = subtitleTargetLang,
            )
        }.getOrNull() ?: return
        @Suppress("UNCHECKED_CAST")
        val rawCues = (result["cues"] as? List<Map<String, Any?>>).orEmpty()
        subtitleCues = rawCues.mapNotNull { m ->
            val start = (m["startMs"] as? Number)?.toLong() ?: return@mapNotNull null
            val end = (m["endMs"] as? Number)?.toLong() ?: (start + 3000L)
            val orig = ((m["text"] as? String) ?: (m["originalText"] as? String)).orEmpty().trim()
            val trans = (m["translatedText"] as? String).orEmpty().trim()
            if (orig.isEmpty() && trans.isEmpty()) null else SubtitleCue(start, end, orig, trans)
        }
    }

    private fun loadOfflineCompanionSubtitles(mediaFile: File) {
        activityScope.launch {
            val cues = withContext(Dispatchers.IO) {
                val explicit = companionSrtPath?.let { File(it) }?.takeIf { it.exists() }
                val candidate = explicit ?: run {
                    val stem = mediaFile.nameWithoutExtension
                    val exact = File(mediaFile.parentFile, "$stem.srt")
                    if (exact.exists()) exact else mediaFile.parentFile?.listFiles()?.firstOrNull {
                        it.isFile && it.extension.equals("srt", ignoreCase = true) &&
                            it.nameWithoutExtension.startsWith(stem, ignoreCase = true)
                    }
                } ?: return@withContext emptyList<SubtitleCue>()
                parseSrt(runCatching { candidate.readText(Charsets.UTF_8) }.getOrDefault(""))
            }
            subtitleCues = cues
        }
    }

    private fun parseSrt(raw: String): List<SubtitleCue> {
        if (raw.isBlank()) return emptyList()
        val timeRegex = Regex("(\\d{2}):(\\d{2}):(\\d{2})[,.](\\d{3})\\s*-->\\s*(\\d{2}):(\\d{2}):(\\d{2})[,.](\\d{3})")
        val out = mutableListOf<SubtitleCue>()
        for (block in raw.replace("\r\n", "\n").split(Regex("\n\\s*\n"))) {
            val lines = block.lines().map { it.trim() }.filter { it.isNotEmpty() }
            if (lines.size < 2) continue
            val tsIdx = lines.indexOfFirst { timeRegex.containsMatchIn(it) }
            if (tsIdx == -1 || tsIdx + 1 >= lines.size) continue
            val m = timeRegex.find(lines[tsIdx]) ?: continue
            val start = hmsToMs(m.groupValues[1], m.groupValues[2], m.groupValues[3], m.groupValues[4])
            val end = hmsToMs(m.groupValues[5], m.groupValues[6], m.groupValues[7], m.groupValues[8])
            val text = lines.drop(tsIdx + 1).joinToString("\n").replace(Regex("<[^>]+>"), "")
            if (text.isNotBlank() && end > start) {
                out.add(SubtitleCue(start, end, text, text))
            }
        }
        return out
    }

    private fun hmsToMs(h: String, m: String, s: String, ms: String): Long =
        (h.toLongOrNull() ?: 0L) * 3_600_000L +
            (m.toLongOrNull() ?: 0L) * 60_000L +
            (s.toLongOrNull() ?: 0L) * 1_000L +
            (ms.toLongOrNull() ?: 0L)

    private fun updateSubtitleOverlay(posMs: Long) {
        if (subtitleMode == SubtitleDisplay.OFF || subtitleCues.isEmpty() || isCurrentlyInPip()) {
            if (subtitleOverlay.visibility != View.GONE) {
                subtitleOverlay.visibility = View.GONE
            }
            return
        }
        val cue = subtitleCues.firstOrNull { posMs in it.startMs..it.endMs }
        val text = when {
            cue == null -> ""
            subtitleMode == SubtitleDisplay.ORIGINAL -> cue.original.ifBlank { cue.translated }
            subtitleMode == SubtitleDisplay.TRANSLATED -> cue.translated.ifBlank { cue.original }
            else -> {
                if (cue.translated.isNotBlank() && cue.original.isNotBlank() && cue.translated != cue.original) {
                    "${cue.translated}\n${cue.original}"
                } else {
                    cue.translated.ifBlank { cue.original }
                }
            }
        }
        if (text != lastSubtitleText) {
            lastSubtitleText = text
            if (text.isEmpty()) {
                subtitleOverlay.visibility = View.GONE
            } else {
                val hasArabic = text.any { it in '\u0600'..'\u06FF' }
                subtitleOverlay.textDirection =
                    if (hasArabic) View.TEXT_DIRECTION_RTL else View.TEXT_DIRECTION_LTR
                subtitleOverlay.text = text
                subtitleOverlay.visibility = View.VISIBLE
            }
        }
    }

    private fun showModernSheet(
        title: String,
        rows: List<Triple<String, String?, Boolean>>,
        onPick: (Int) -> Unit,
    ) {
        val dialog = Dialog(this)
        dialog.window?.apply {
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            setGravity(Gravity.BOTTOM)
            attributes = attributes?.apply {
                width = ViewGroup.LayoutParams.MATCH_PARENT
                height = ViewGroup.LayoutParams.WRAP_CONTENT
            }
        }
        val sheet = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(18), dp(12), dp(18), dp(22))
            background = GradientDrawable().apply {
                setColor(0xFF14181F.toInt())
                cornerRadii = floatArrayOf(
                    dp(28).toFloat(), dp(28).toFloat(),
                    dp(28).toFloat(), dp(28).toFloat(),
                    0f, 0f, 0f, 0f,
                )
            }
        }
        // Drag handle
        sheet.addView(
            View(this).apply {
                layoutParams = LinearLayout.LayoutParams(dp(40), dp(4)).apply {
                    gravity = Gravity.CENTER_HORIZONTAL
                    bottomMargin = dp(14)
                }
                background = roundedBg(Color.argb(90, 255, 255, 255), 4f)
            },
        )
        sheet.addView(
            TextView(this).apply {
                text = title
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
                typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
                setPadding(dp(6), 0, dp(6), dp(12))
            },
        )
        val scroll = ScrollView(this)
        val listCol = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        rows.forEachIndexed { idx, (label, subtitle, selected) ->
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(14), dp(13), dp(14), dp(13))
                background = if (selected) {
                    roundedBg(Color.argb(38, 124, 240, 214), 16f, Color.argb(90, 124, 240, 214))
                } else {
                    roundedBg(Color.argb(14, 255, 255, 255), 16f)
                }
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                ).apply {
                    bottomMargin = dp(7)
                }
                setOnClickListener {
                    dialog.dismiss()
                    onPick(idx)
                }
            }
            val textCol = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            }
            textCol.addView(
                TextView(this).apply {
                    text = label
                    setTextColor(if (selected) 0xFF7CF0D6.toInt() else Color.WHITE)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
                    typeface = Typeface.create("sans-serif-medium", if (selected) Typeface.BOLD else Typeface.NORMAL)
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.END
                },
            )
            if (!subtitle.isNullOrBlank()) {
                textCol.addView(
                    TextView(this).apply {
                        text = subtitle
                        setTextColor(Color.argb(165, 210, 218, 228))
                        setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                        maxLines = 1
                        ellipsize = TextUtils.TruncateAt.END
                    },
                )
            }
            row.addView(textCol)
            if (selected) {
                row.addView(
                    TextView(this).apply {
                        text = "Active"
                        setTextColor(0xFF0B1014.toInt())
                        setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
                        typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
                        setPadding(dp(9), dp(3), dp(9), dp(3))
                        background = roundedBg(0xFF7CF0D6.toInt(), 12f)
                    },
                )
            }
            listCol.addView(row)
        }
        scroll.addView(listCol)
        sheet.addView(
            scroll,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ),
        )
        dialog.setContentView(sheet)
        dialog.window?.setLayout(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
        )
        dialog.show()
    }

    private fun showQualityPicker() {
        val options = mutableListOf<Triple<String, String?, VideoOption?>>()
        options.add(
            Triple(
                "Auto",
                if (isOnUnmeteredWifi()) "Wi-Fi cap ${wifiMaxHeight}p" else "Data cap ${cellularMaxHeight}p",
                null,
            ),
        )
        videoOptions.forEach { opt ->
            val fpsTag = if (opt.fps > 30) " · ${opt.fps}fps" else ""
            options.add(
                Triple(
                    "${opt.height}p$fpsTag",
                    "${opt.codec.uppercase(Locale.US)}${if (opt.bitrateKbps > 0) " · ${opt.bitrateKbps} kbps" else ""}",
                    opt,
                ),
            )
        }
        val rows = options.map { (title, sub, opt) ->
            Triple(title, sub, if (opt == null) qualityModeAuto else (!qualityModeAuto && opt == selectedVideoOption))
        }
        showModernSheet("Quality & Codec", rows) { idx ->
            val pos = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
            val chosen = options[idx].third
            if (chosen == null) {
                qualityModeAuto = true
                selectedVideoOption = pickAutoVideoOption()
                qualityChip.text = "Auto · ${selectedVideoOption?.height ?: 0}p"
            } else {
                qualityModeAuto = false
                selectedVideoOption = chosen
                qualityChip.text = "${chosen.height}p ${chosen.codec.uppercase(Locale.US)}"
            }
            failedFallbackCount = 0
            playCurrentSelection(pos)
        }
    }

    private fun showSpeedPicker() {
        val speeds = listOf(0.5f, 0.75f, 1.0f, 1.25f, 1.5f, 1.75f, 2.0f, 2.5f)
        val rows = speeds.map { spd ->
            Triple(formatSpeed(spd), if (abs(spd - 1.0f) < 0.01f) "Normal" else null, abs(spd - playbackSpeed) < 0.01f)
        }
        showModernSheet("Playback Speed", rows) { idx ->
            playbackSpeed = speeds[idx]
            player?.playbackParameters = PlaybackParameters(playbackSpeed)
            speedChip.text = formatSpeed(playbackSpeed)
        }
    }

    private fun showMoreMenu() {
        val sleepSummary = if (sleepTimerDeadlineMs > 0L) {
            val minsLeft = ((sleepTimerDeadlineMs - System.currentTimeMillis()) / 60_000L).coerceAtLeast(1L)
            "${minsLeft}m remaining"
        } else {
            "Off"
        }
        val rows = listOf(
            Triple("Audio Track", selectedAudioTrack?.label ?: "Original", false),
            Triple("Volume Boost", if (preampDb == 0) "Off (0 dB)" else "+$preampDb dB Preamp", preampDb > 0),
            Triple("Chapters", if (chapters.isEmpty()) "None" else "${chapters.size} markers", chapters.isNotEmpty()),
            Triple("Sleep Timer", sleepSummary, sleepTimerDeadlineMs > 0L),
            Triple("Subtitles", subtitleMode.label, subtitleMode != SubtitleDisplay.OFF),
            Triple("Aspect Ratio", aspectMode.label, aspectMode != AspectMode.FIT),
            Triple("Switch to Audio", "Continue listening in background", false),
        )
        showModernSheet("Playback Options", rows) { idx ->
            when (idx) {
                0 -> showAudioTrackPicker()
                1 -> showPreampPicker()
                2 -> showChaptersPicker()
                3 -> showSleepTimerPicker()
                4 -> cycleSubtitleMode()
                5 -> cycleAspectMode()
                6 -> finishWithResult(switchToAudio = true)
            }
        }
    }

    private fun showAudioTrackPicker() {
        if (audioTracks.isEmpty()) {
            showGesturePill("Only one audio track", 1500L)
            return
        }
        val rows = audioTracks.map {
            Triple(it.label, if (it.isOriginal) "Original creator audio" else it.language.uppercase(Locale.US), it.id == selectedAudioTrack?.id)
        }
        showModernSheet("Audio Track", rows) { idx ->
            selectedAudioTrack = audioTracks[idx]
            preferredAudioTrackKey = audioTracks[idx].id
            val pos = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
            playCurrentSelection(pos)
            showGesturePill(audioTracks[idx].label, 1400L)
        }
    }

    private fun showPreampPicker() {
        val dbs = listOf(0, 3, 6, 9)
        val rows = dbs.map { db ->
            Triple(if (db == 0) "Off" else "+$db dB", if (db == 0) "Standard loudness" else "Hardware LoudnessEnhancer", db == preampDb)
        }
        showModernSheet("Volume Boost (Preamp)", rows) { idx ->
            preampDb = dbs[idx]
            applyPreampGain()
            showGesturePill(if (preampDb == 0) "Boost Off" else "+$preampDb dB Boost", 1200L)
        }
    }

    private fun showChaptersPicker() {
        if (chapters.isEmpty()) {
            showGesturePill("No chapters for this video", 1500L)
            return
        }
        val pos = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
        val currentIdx = chapters.indexOfLast { it.startMs <= pos }
        val rows = chapters.mapIndexed { i, ch ->
            Triple(ch.title, formatDuration(ch.startMs), i == currentIdx)
        }
        showModernSheet("Chapters", rows) { idx ->
            player?.seekTo(chapters[idx].startMs)
        }
    }

    private fun showSleepTimerPicker() {
        val mins = listOf(0, 15, 30, 45, 60)
        val sheetTitle = if (sleepTimerDeadlineMs > 0L) {
            val minsLeft = ((sleepTimerDeadlineMs - System.currentTimeMillis()) / 60_000L).coerceAtLeast(1L)
            "Sleep Timer · ${minsLeft}m left"
        } else {
            "Sleep Timer"
        }
        val rows = mins.map { m ->
            Triple(
                if (m == 0) "Off" else "$m minutes",
                if (m == 0 && sleepTimerDeadlineMs > 0L) "Cancel active timer" else null,
                m == 0 && sleepTimerDeadlineMs == 0L,
            )
        }
        showModernSheet(sheetTitle, rows) { idx ->
            val m = mins[idx]
            sleepTimerDeadlineMs = if (m == 0) 0L else System.currentTimeMillis() + m * 60_000L
            showGesturePill(if (m == 0) "Sleep Timer Off" else "Sleep in ${m}m", 1500L)
        }
    }

    private fun cycleSubtitleMode() {
        val next = when (subtitleMode) {
            SubtitleDisplay.TRANSLATED -> SubtitleDisplay.BILINGUAL
            SubtitleDisplay.BILINGUAL -> SubtitleDisplay.ORIGINAL
            SubtitleDisplay.ORIGINAL -> SubtitleDisplay.OFF
            SubtitleDisplay.OFF -> SubtitleDisplay.TRANSLATED
        }
        subtitleMode = next
        subChip.text = next.label
        lastSubtitleText = "__force__"
        updateSubtitleOverlay(player?.currentPosition ?: 0L)
        showGesturePill("Subtitles: ${next.label}", 1000L)
    }

    private fun cycleAspectMode() {
        val values = AspectMode.values()
        aspectMode = values[(aspectMode.ordinal + 1) % values.size]
        aspectChip.text = aspectMode.label
        zoomScale = 1.0f
        surfaceContainer.scaleX = 1.0f
        surfaceContainer.scaleY = 1.0f
        applyAspectMode()
        showGesturePill(aspectMode.label, 900L)
    }

    private fun applyAspectMode() {
        val parentW = rootLayout.width.takeIf { it > 0 } ?: return
        val parentH = rootLayout.height.takeIf { it > 0 } ?: return
        val vRatio = if (aspectMode == AspectMode.RATIO_16_9) {
            16f / 9f
        } else {
            videoWidth.toFloat() / videoHeight.coerceAtLeast(1).toFloat()
        }
        val pRatio = parentW.toFloat() / parentH.toFloat()

        val (w, h) = when (aspectMode) {
            AspectMode.STRETCH -> parentW to parentH
            AspectMode.FILL, AspectMode.ZOOM -> {
                val mult = if (aspectMode == AspectMode.ZOOM) 1.15f else 1.0f
                if (vRatio > pRatio) {
                    ((parentH * vRatio) * mult).toInt() to (parentH * mult).toInt()
                } else {
                    (parentW * mult).toInt() to ((parentW / vRatio) * mult).toInt()
                }
            }
            AspectMode.FIT, AspectMode.RATIO_16_9 -> {
                if (vRatio > pRatio) {
                    parentW to (parentW / vRatio).toInt()
                } else {
                    (parentH * vRatio).toInt() to parentH
                }
            }
        }
        surfaceContainer.layoutParams = FrameLayout.LayoutParams(w, h, Gravity.CENTER)
    }

    private fun cycleAbLoop() {
        val pos = player?.currentPosition?.coerceAtLeast(0L) ?: 0L
        when {
            loopAMs == null -> {
                loopAMs = pos
                abChip.text = "A→"
                showGesturePill("Loop A: ${formatDuration(pos)}", 1200L)
            }
            loopBMs == null -> {
                if (pos > (loopAMs ?: 0L) + 500L) {
                    loopBMs = pos
                    abChip.text = "A–B✓"
                    showGesturePill("Loop ${formatDuration(loopAMs!!)}–${formatDuration(pos)}", 1400L)
                } else {
                    showGesturePill("B must be after A", 1200L)
                }
            }
            else -> {
                loopAMs = null
                loopBMs = null
                abChip.text = "A–B"
                showGesturePill("Loop cleared", 1000L)
            }
        }
    }

    private fun toggleRotationLock() {
        rotationLockedLandscape = !rotationLockedLandscape
        requestedOrientation = if (rotationLockedLandscape) {
            ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        } else {
            ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
        showGesturePill(if (rotationLockedLandscape) "Landscape locked" else "Auto-rotate", 1100L)
    }

    private fun applyPreampGain() {
        val gainMb = (preampDb * 100).coerceIn(0, 900)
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

    private fun togglePlayPause() {
        val p = player ?: return
        if (p.playbackState == Player.STATE_ENDED) {
            videoCompleted = false
            p.seekTo(0L)
            p.play()
        } else if (p.isPlaying) {
            p.pause()
        } else {
            p.play()
        }
        updatePlayPauseGlyph()
    }

    private fun updatePlayPauseGlyph() {
        val p = player ?: return
        if (p.playbackState != Player.STATE_ENDED) {
            playPauseBtn.setImageDrawable(
                if (p.isPlaying) OndaVideoIcons.pause() else OndaVideoIcons.play(),
            )
        }
    }

    private fun seekRelative(deltaMs: Long) {
        val p = player ?: return
        val dur = p.duration.let { if (it == C.TIME_UNSET) Long.MAX_VALUE else it }
        val next = (p.currentPosition + deltaMs).coerceIn(0L, dur)
        p.seekTo(next)
        scheduleHudAutoHide()
    }

    private fun setHudVisible(visible: Boolean) {
        hudVisible = visible && !isCurrentlyInPip()
        hudOverlay.visibility = if (hudVisible) View.VISIBLE else View.GONE
        mainHandler.removeCallbacks(hideHudRunnable)
        if (hudVisible && player?.isPlaying == true) {
            scheduleHudAutoHide()
        }
    }

    private fun scheduleHudAutoHide() {
        mainHandler.removeCallbacks(hideHudRunnable)
        mainHandler.postDelayed(hideHudRunnable, 3500L)
    }

    private fun showGesturePill(text: String, autoHideMs: Long) {
        gesturePill.text = text
        gesturePill.visibility = View.VISIBLE
        mainHandler.removeCallbacks(hideGesturePillRunnable)
        if (autoHideMs > 0L) {
            mainHandler.postDelayed(hideGesturePillRunnable, autoHideMs)
        }
    }

    private fun enterPipMode() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val w = videoWidth.coerceAtLeast(1)
            val h = videoHeight.coerceAtLeast(1)
            val ratio = (w.toFloat() / h.toFloat()).coerceIn(0.42f, 2.38f)
            val rational = Rational((ratio * 1000).toInt(), 1000)
            runCatching {
                setHudVisible(false)
                subtitleOverlay.visibility = View.GONE
                enterPictureInPictureMode(
                    PictureInPictureParams.Builder()
                        .setAspectRatio(rational)
                        .build(),
                )
            }
        }
    }

    private fun isCurrentlyInPip(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && isInPictureInPictureMode

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: android.content.res.Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        if (isInPictureInPictureMode) {
            hudOverlay.visibility = View.GONE
            subtitleOverlay.visibility = View.GONE
        } else {
            hideSystemBars()
            setHudVisible(true)
        }
    }

    private fun isOnUnmeteredWifi(): Boolean {
        return runCatching {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return@runCatching false
            val net = cm.activeNetwork ?: return@runCatching false
            val caps = cm.getNetworkCapabilities(net) ?: return@runCatching false
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ||
                !cm.isActiveNetworkMetered
        }.getOrDefault(false)
    }

    private fun hideSystemBars() {
        val decor = window.peekDecorView() ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val controller = runCatching { window.insetsController }.getOrNull()
                ?: runCatching { decor.windowInsetsController }.getOrNull()
            if (controller != null) {
                runCatching {
                    controller.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                    controller.systemBarsBehavior =
                        WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                }
            }
        } else {
            @Suppress("DEPRECATION")
            runCatching {
                decor.systemUiVisibility = (
                    View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                        View.SYSTEM_UI_FLAG_FULLSCREEN or
                        View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                        View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                        View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                        View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    )
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && !isCurrentlyInPip()) {
            hideSystemBars()
        }
    }

    private fun finishWithResult(switchToAudio: Boolean) {
        val posMs = player?.currentPosition?.coerceAtLeast(0L) ?: resumePositionMs
        val data = Intent().apply {
            putExtra(RESULT_POSITION_MS, posMs)
            putExtra(RESULT_SWITCH_TO_AUDIO, switchToAudio)
            putExtra(RESULT_AUDIO_TRACK_KEY, selectedAudioTrack?.id ?: preferredAudioTrackKey)
            putExtra(RESULT_SPEED, playbackSpeed)
            putExtra(RESULT_COMPLETED, videoCompleted)
        }
        setResult(Activity.RESULT_OK, data)
        finish()
    }

    @Deprecated("Uses activity handoff result")
    override fun onBackPressed() {
        finishWithResult(switchToAudio = false)
    }

    override fun onResume() {
        super.onResume()
        if (!isCurrentlyInPip() && ::rootLayout.isInitialized) {
            rootLayout.post {
                if (!isFinishing && !isDestroyed) hideSystemBars()
            }
        }
        if (::rootLayout.isInitialized) {
            rootLayout.post {
                if (!isFinishing && !isDestroyed) applyAspectMode()
            }
        }
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        if (::rootLayout.isInitialized) {
            rootLayout.post {
                if (!isFinishing && !isDestroyed) applyAspectMode()
            }
        }
    }

    override fun onPause() {
        super.onPause()
        // Keep playing when shrinking into Picture-in-Picture!
        if (!isCurrentlyInPip()) {
            player?.pause()
        }
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        activityScope.cancel()
        runCatching { loudnessEnhancer?.release() }
        loudnessEnhancer = null
        player?.removeListener(playerListener)
        player?.removeAnalyticsListener(analyticsListener)
        player?.release()
        player = null
        super.onDestroy()
    }

    // UI Helpers
    private fun makePillChip(label: String, onClick: () -> Unit): TextView =
        TextView(this).apply {
            text = label
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            setPadding(dp(11), dp(6), dp(11), dp(6))
            background = roundedBg(Color.argb(145, 22, 26, 34), 16f, Color.argb(65, 255, 255, 255))
            setOnClickListener {
                onClick()
                scheduleHudAutoHide()
            }
        }

    private fun makeVectorCircleBtn(
        icon: Drawable,
        sizeDp: Int,
        padDp: Int,
        outlined: Boolean,
        fillAlpha: Int = 140,
        onClick: () -> Unit,
    ): ImageView = ImageView(this).apply {
        setImageDrawable(icon)
        scaleType = ImageView.ScaleType.FIT_CENTER
        setPadding(dp(padDp), dp(padDp), dp(padDp), dp(padDp))
        layoutParams = LinearLayout.LayoutParams(dp(sizeDp), dp(sizeDp))
        background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.argb(fillAlpha, 14, 18, 26))
            if (outlined) setStroke(dp(1), Color.argb(72, 255, 255, 255))
        }
        setOnClickListener {
            onClick()
            scheduleHudAutoHide()
        }
    }

    private fun makeSkipControl(
        forward: Boolean,
        seconds: Int,
        onClick: () -> Unit,
    ): FrameLayout = FrameLayout(this).apply {
        val size = dp(52)
        layoutParams = LinearLayout.LayoutParams(size, size)
        background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.argb(128, 14, 18, 26))
            setStroke(dp(1), Color.argb(56, 255, 255, 255))
        }
        addView(
            ImageView(this@OndaVideoActivity).apply {
                setImageDrawable(OndaVideoIcons.seekSkip(forward = forward))
                scaleType = ImageView.ScaleType.FIT_CENTER
                setPadding(dp(6), dp(6), dp(6), dp(6))
                layoutParams = FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT,
                )
            },
        )
        addView(
            TextView(this@OndaVideoActivity).apply {
                text = "$seconds"
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 10.5f)
                typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
                fontFeatureSettings = "tnum"
                gravity = Gravity.CENTER
                setPadding(0, dp(2), 0, 0)
                layoutParams = FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    Gravity.CENTER,
                )
            },
        )
        setOnClickListener {
            onClick()
            scheduleHudAutoHide()
        }
    }

    private fun roundedBg(fill: Int, radiusDp: Float, stroke: Int = 0): GradientDrawable =
        GradientDrawable().apply {
            setColor(fill)
            cornerRadius = dp(radiusDp.toInt()).toFloat()
            if (stroke != 0) setStroke(dp(1), stroke)
        }

    private fun space(widthPx: Int): View = View(this).apply {
        layoutParams = LinearLayout.LayoutParams(widthPx, 1)
    }

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics,
        ).toInt()

    private fun formatSpeed(speed: Float): String {
        val rounded = (speed * 100).toInt()
        return if (rounded % 100 == 0) "${rounded / 100}×"
        else String.format(Locale.US, "%.2g×", speed)
    }

    private fun formatDuration(ms: Long): String {
        val totalSec = (ms / 1000L).coerceAtLeast(0L)
        val h = totalSec / 3600L
        val m = (totalSec % 3600L) / 60L
        val s = totalSec % 60L
        return if (h > 0) String.format(Locale.US, "%d:%02d:%02d", h, m, s)
        else String.format(Locale.US, "%d:%02d", m, s)
    }

    /** Custom Canvas SeekBar rendering buffered range, SponsorBlock colored segments, chapters, & A-B loop. */
    private class OndaVideoSeekBar(
        context: Context,
        private val onSeekCommitted: (Long) -> Unit,
    ) : View(context) {
        private var positionMs: Long = 0L
        private var bufferedMs: Long = 0L
        private var durationMs: Long = 0L
        private var segments: List<SponsorBlockClient.Segment> = emptyList()
        private var chapterPositionsMs: List<Long> = emptyList()
        private var loopAMs: Long? = null
        private var loopBMs: Long? = null
        private var dragging = false
        private var dragFraction = 0f

        private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(95, 255, 255, 255) }
        private val bufferPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(140, 255, 255, 255) }
        private val progressPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF7CF0D6.toInt() }
        private val thumbPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
        private val segmentPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(220, 12, 16, 22) }
        private val abPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFB74D.toInt() }
        private val rect = RectF()

        fun updateState(
            positionMs: Long,
            bufferedMs: Long,
            durationMs: Long,
            segments: List<SponsorBlockClient.Segment>,
            chapterPositionsMs: List<Long>,
            loopAMs: Long?,
            loopBMs: Long?,
        ) {
            if (!dragging) this.positionMs = positionMs
            this.bufferedMs = bufferedMs
            this.durationMs = durationMs
            this.segments = segments
            this.chapterPositionsMs = chapterPositionsMs
            this.loopAMs = loopAMs
            this.loopBMs = loopBMs
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val pad = height * 0.35f
            val left = pad
            val right = width - pad
            val barW = (right - left).coerceAtLeast(1f)
            val centerY = height / 2f
            val barH = resources.displayMetrics.density * 4f
            val top = centerY - barH / 2f
            val bottom = centerY + barH / 2f
            val radius = barH / 2f

            // Background track
            rect.set(left, top, right, bottom)
            canvas.drawRoundRect(rect, radius, radius, trackPaint)

            if (durationMs > 0L) {
                val bufFrac = (bufferedMs.toFloat() / durationMs.toFloat()).coerceIn(0f, 1f)
                rect.set(left, top, left + barW * bufFrac, bottom)
                canvas.drawRoundRect(rect, radius, radius, bufferPaint)

                // A-B loop span
                val a = loopAMs
                val b = loopBMs
                if (a != null && b != null && b > a) {
                    val ax = left + barW * (a.toFloat() / durationMs).coerceIn(0f, 1f)
                    val bx = left + barW * (b.toFloat() / durationMs).coerceIn(0f, 1f)
                    rect.set(ax, top - 2f, bx, bottom + 2f)
                    canvas.drawRoundRect(rect, radius, radius, abPaint)
                }

                // SponsorBlock colored segments
                for (seg in segments) {
                    segmentPaint.color = SponsorBlockClient.markerColor(seg.category)
                    val sx = left + barW * (seg.startMs.toFloat() / durationMs).coerceIn(0f, 1f)
                    val ex = left + barW * (seg.endMs.toFloat() / durationMs).coerceIn(0f, 1f)
                    rect.set(sx, top - 1.5f, maxOf(ex, sx + 4f), bottom + 1.5f)
                    canvas.drawRoundRect(rect, radius, radius, segmentPaint)
                }

                // Played progress
                val frac = if (dragging) dragFraction else (positionMs.toFloat() / durationMs.toFloat()).coerceIn(0f, 1f)
                rect.set(left, top, left + barW * frac, bottom)
                canvas.drawRoundRect(rect, radius, radius, progressPaint)

                // Chapter tick dividers
                for (chMs in chapterPositionsMs) {
                    if (chMs <= 0L || chMs >= durationMs) continue
                    val cx = left + barW * (chMs.toFloat() / durationMs).coerceIn(0f, 1f)
                    canvas.drawRect(cx - 1.5f, top - 1f, cx + 1.5f, bottom + 1f, tickPaint)
                }

                // Thumb with subtle drag halo
                val thumbX = left + barW * frac
                val density = resources.displayMetrics.density
                if (dragging) {
                    segmentPaint.color = Color.argb(72, 124, 240, 214)
                    canvas.drawCircle(thumbX, centerY, density * 13f, segmentPaint)
                }
                val thumbR = density * if (dragging) 7.5f else 5.5f
                canvas.drawCircle(thumbX, centerY, thumbR, thumbPaint)
            }
        }

        override fun onTouchEvent(event: MotionEvent): Boolean {
            if (durationMs <= 0L) return false
            val pad = height * 0.35f
            val barW = (width - pad * 2f).coerceAtLeast(1f)
            val frac = ((event.x - pad) / barW).coerceIn(0f, 1f)
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    dragging = true
                    dragFraction = frac
                    parent?.requestDisallowInterceptTouchEvent(true)
                    invalidate()
                    return true
                }
                MotionEvent.ACTION_MOVE -> {
                    dragFraction = frac
                    invalidate()
                    return true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    dragging = false
                    val targetMs = (frac * durationMs).toLong()
                    positionMs = targetMs
                    onSeekCommitted(targetMs)
                    invalidate()
                    return true
                }
            }
            return super.onTouchEvent(event)
        }
    }

    companion object {
        private const val TAG = "OndaVideo"
        private const val GESTURE_NONE = 0
        private const val GESTURE_BRIGHTNESS = 1
        private const val GESTURE_VOLUME = 2
        private const val GESTURE_SEEK = 3

        const val EXTRA_VIDEO_ID = "videoId"
        const val EXTRA_TITLE = "title"
        const val EXTRA_CHANNEL = "channel"
        const val EXTRA_IS_LOCAL = "isLocal"
        const val EXTRA_LOCAL_PATH = "localPath"
        const val EXTRA_COMPANION_SRT = "companionSrt"
        const val EXTRA_POSITION_MS = "positionMs"
        const val EXTRA_SPEED = "speed"
        const val EXTRA_PREAMP_DB = "preampDb"
        const val EXTRA_AUDIO_TRACK_KEY = "audioTrackKey"
        const val EXTRA_WIFI_MAX_HEIGHT = "wifiMaxHeight"
        const val EXTRA_CELLULAR_MAX_HEIGHT = "cellularMaxHeight"
        const val EXTRA_PREFER_CODEC = "preferCodec"
        const val EXTRA_SKIP_SECONDS = "skipSeconds"
        const val EXTRA_SUBTITLE_LANG = "subtitleLang"
        const val EXTRA_SUBTITLE_FONT_SIZE = "subtitleFontSize"
        const val EXTRA_SUBTITLE_BG_OPACITY = "subtitleBgOpacity"
        const val EXTRA_SPONSORBLOCK_JSON = "sponsorBlockJson"

        const val RESULT_POSITION_MS = "positionMs"
        const val RESULT_SWITCH_TO_AUDIO = "switchToAudio"
        const val RESULT_AUDIO_TRACK_KEY = "audioTrackKey"
        const val RESULT_SPEED = "speed"
        const val RESULT_COMPLETED = "completed"
        const val RESULT_ERROR = "error"
    }
}
