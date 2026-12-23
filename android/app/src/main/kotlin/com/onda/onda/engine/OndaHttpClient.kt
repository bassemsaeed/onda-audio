package com.onda.onda.engine

import okhttp3.ConnectionPool
import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit

/**
 * Single shared OkHttpClient connection pool reused across NewPipeExtractor,
 * Media3 ExoPlayer streaming, OkHttp downloads, and SubtitleEngine.
 * Uses tight timeouts so stalled CDN sockets fail fast and trigger fallback.
 */
object OndaHttpClient {
    const val USER_AGENT =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:153.0) Gecko/20100101 Firefox/153.0"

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

    /** Derived client attaching YouTube Origin/Referer/User-Agent headers for CDN requests. */
    val mediaClient: OkHttpClient by lazy {
        base.newBuilder()
            .addInterceptor { chain ->
                val original = chain.request()
                val host = original.url.host
                val builder = original.newBuilder()
                if (host.contains("googlevideo.com") || host.contains("youtube.com")) {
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
