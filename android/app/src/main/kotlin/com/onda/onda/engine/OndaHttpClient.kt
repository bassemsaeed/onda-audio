package com.onda.onda.engine

import okhttp3.ConnectionPool
import okhttp3.OkHttpClient
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper
import java.util.Locale
import java.util.concurrent.TimeUnit

/**
 * Single shared OkHttpClient connection pool reused across NewPipeExtractor,
 * Media3 ExoPlayer streaming, OkHttp downloads, and SubtitleEngine.
 * Uses tight timeouts so stalled CDN sockets fail fast and trigger fallback.
 */
object OndaHttpClient {
    const val USER_AGENT =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:153.0) Gecko/20100101 Firefox/153.0"

    private const val IOS_USER_AGENT =
        "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"

    private const val ANDROID_USER_AGENT =
        "com.google.android.youtube/20.10.38 (Linux; U; Android 15) gzip"

    private val visionOsUserAgent: String by lazy {
        runCatching {
            YoutubeParsingHelper.getVisionOsUserAgent(Localization.DEFAULT)
        }.getOrDefault("com.google.visionos.youtube/1.02 (Apple Vision; U; CPU visionOS 2_0 like Mac OS X; GB)")
    }

    private val sharedPool = ConnectionPool(10, 5, TimeUnit.MINUTES)

    val base: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectionPool(sharedPool)
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .writeTimeout(20, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .retryOnConnectionFailure(true)
            .build()
    }

    /**
     * Derived client attaching client-consistent headers for YouTube CDN requests.
     *
     * Crucial: NewPipeExtractor v0.27.2 signs stream URLs using visionOS/Web clients.
     * Sending Firefox User-Agent + desktop Origin/Referer on a `c=VISIONOS` URL
     * triggers HTTP 403 Forbidden on downloads and past the 1 MiB playback wall!
     */
    val mediaClient: OkHttpClient by lazy {
        base.newBuilder()
            .addInterceptor { chain ->
                val original = chain.request()
                val host = original.url.host.lowercase(Locale.US)
                val builder = original.newBuilder()
                if (host.contains("googlevideo.com")) {
                    val clientTag = original.url.queryParameter("c")?.uppercase(Locale.US).orEmpty()
                    when {
                        clientTag.contains("VISIONOS") -> {
                            builder
                                .header("User-Agent", visionOsUserAgent)
                                .removeHeader("Origin")
                                .removeHeader("Referer")
                        }
                        clientTag.contains("IOS") -> {
                            builder
                                .header("User-Agent", IOS_USER_AGENT)
                                .removeHeader("Origin")
                                .removeHeader("Referer")
                        }
                        clientTag.contains("ANDROID") -> {
                            builder
                                .header("User-Agent", ANDROID_USER_AGENT)
                                .removeHeader("Origin")
                                .removeHeader("Referer")
                        }
                        else -> {
                            builder
                                .header("User-Agent", USER_AGENT)
                                .header("Origin", "https://www.youtube.com")
                                .header("Referer", "https://www.youtube.com/")
                                .header("Accept-Language", "en-US,en;q=0.9")
                        }
                    }
                } else if (host.contains("youtube.com")) {
                    builder
                        .header("User-Agent", USER_AGENT)
                        .header("Origin", "https://www.youtube.com")
                        .header("Referer", "https://www.youtube.com/")
                        .header("Accept-Language", "en-US,en;q=0.9")
                }
                chain.proceed(builder.build())
            }
            .build()
    }

    /** Longer-timeout client exclusively for OkHttp resumable downloads. */
    val downloadClient: OkHttpClient by lazy {
        mediaClient.newBuilder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .build()
    }
}
