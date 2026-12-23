package com.onda.onda.engine

import android.content.Context
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import java.io.File
import java.io.IOException

/**
 * Process-wide bounded LRU disk cache for Media3 audio streaming.
 *
 * Critical bug fixes over v1.4.0:
 * - Never calls `cache.release()` while ExoPlayer may still be reading from it
 *   (which caused CacheException / infinite stalls).
 * - Clears entries safely via `removeResource(key)` instead of deleting live files.
 * - Bypasses SimpleCache automatically for HLS/DASH/live manifests.
 */
@OptIn(UnstableApi::class)
object OndaStreamCache {
    private const val TAG = "OndaStreamCache"
    private const val DIR_NAME = "onda_stream_cache"

    @Volatile
    private var cache: SimpleCache? = null

    @Synchronized
    fun getOrCreate(context: Context): SimpleCache? {
        cache?.let { return it }
        val desiredBytes = OndaDataSaverConfig.streamCacheMb.toLong().coerceIn(50L, 2048L) * 1024L * 1024L
        return runCatching {
            val dir = File(context.applicationContext.cacheDir, DIR_NAME)
            if (!dir.exists()) dir.mkdirs()
            val evictor = LeastRecentlyUsedCacheEvictor(desiredBytes)
            val dbProvider = StandaloneDatabaseProvider(context.applicationContext)
            SimpleCache(dir, evictor, dbProvider).also {
                cache = it
            }
        }.onFailure { e ->
            Log.w(TAG, "SimpleCache unavailable, streaming uncached", e)
        }.getOrNull()
    }

    fun wrapDataSourceFactory(
        context: Context,
        upstream: DataSource.Factory,
    ): DataSource.Factory {
        val simpleCache = getOrCreate(context) ?: return upstream
        val cachedFactory = CacheDataSource.Factory()
            .setCache(simpleCache)
            .setUpstreamDataSourceFactory(upstream)
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)

        return DataSource.Factory {
            val rawDs = upstream.createDataSource()
            val cachedDs = cachedFactory.createDataSource()
            RoutingCacheDataSource(cachedDs, rawDs)
        }
    }

    fun cacheSpaceBytes(context: Context): Long {
        val existing = cache
        if (existing != null) {
            return runCatching { existing.cacheSpace }.getOrDefault(0L)
        }
        val dir = File(context.applicationContext.cacheDir, DIR_NAME)
        if (!dir.exists()) return 0L
        return runCatching {
            dir.walkTopDown().filter { it.isFile }.sumOf { it.length() }
        }.getOrDefault(0L)
    }

    /** Thread-safe live cache eviction without tearing down SimpleCache underneath ExoPlayer. */
    @Synchronized
    fun clear(context: Context): Long {
        val existing = cache
        if (existing != null) {
            val before = runCatching { existing.cacheSpace }.getOrDefault(0L)
            runCatching {
                val keys = existing.keys.toList()
                for (key in keys) {
                    runCatching { existing.removeResource(key) }
                }
            }
            return before
        }
        val dir = File(context.applicationContext.cacheDir, DIR_NAME)
        if (!dir.exists()) return 0L
        val before = runCatching {
            dir.walkTopDown().filter { it.isFile }.sumOf { it.length() }
        }.getOrDefault(0L)
        runCatching { dir.deleteRecursively() }
        return before
    }

    /** Skips disk caching for HLS/DASH/live manifests so they never stall or pollute LRU space. */
    private class RoutingCacheDataSource(
        private val cached: DataSource,
        private val direct: DataSource,
    ) : DataSource {
        private var active: DataSource = direct

        override fun addTransferListener(transferListener: TransferListener) {
            cached.addTransferListener(transferListener)
            direct.addTransferListener(transferListener)
        }

        @Throws(IOException::class)
        override fun open(dataSpec: DataSpec): Long {
            val url = dataSpec.uri.toString().lowercase()
            val shouldBypass = dataSpec.uri.scheme == "file" ||
                dataSpec.uri.scheme == "content" ||
                url.contains("m3u8") ||
                url.contains(".mpd") ||
                url.contains("manifest") ||
                url.contains("/hls/") ||
                url.contains("/dash/")
            active = if (shouldBypass) direct else cached
            return active.open(dataSpec)
        }

        @Throws(IOException::class)
        override fun read(buffer: ByteArray, offset: Int, length: Int): Int =
            active.read(buffer, offset, length)

        override fun getUri() = active.uri

        override fun getResponseHeaders(): Map<String, List<String>> = active.responseHeaders

        @Throws(IOException::class)
        override fun close() = active.close()
    }
}
