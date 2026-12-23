package com.onda.onda.engine

import android.content.Context
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import java.io.File

/**
 * Bounded LRU disk cache for Media3 audio streaming.
 * Every seek-back, A–B loop, replay, and revisit costs 0 extra internet bytes.
 */
@OptIn(UnstableApi::class)
object OndaStreamCache {
    private const val TAG = "OndaStreamCache"
    private const val DIR_NAME = "onda_stream_cache"

    @Volatile
    private var cache: SimpleCache? = null

    @Volatile
    private var currentMaxBytes: Long = 0L

    @Synchronized
    fun getOrCreate(context: Context): SimpleCache? {
        val desiredBytes = OndaDataSaverConfig.streamCacheMb.toLong() * 1024L * 1024L
        val existing = cache
        if (existing != null && currentMaxBytes == desiredBytes) {
            return existing
        }
        return runCatching {
            if (existing != null) {
                runCatching { existing.release() }
                cache = null
            }
            val dir = File(context.applicationContext.cacheDir, DIR_NAME)
            if (!dir.exists()) dir.mkdirs()
            val evictor = LeastRecentlyUsedCacheEvictor(desiredBytes)
            val dbProvider = StandaloneDatabaseProvider(context.applicationContext)
            SimpleCache(dir, evictor, dbProvider).also {
                cache = it
                currentMaxBytes = desiredBytes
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
        return CacheDataSource.Factory()
            .setCache(simpleCache)
            .setUpstreamDataSourceFactory(upstream)
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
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

    @Synchronized
    fun clear(context: Context): Long {
        val before = cacheSpaceBytes(context)
        runCatching {
            cache?.release()
            cache = null
            currentMaxBytes = 0L
            val dir = File(context.applicationContext.cacheDir, DIR_NAME)
            if (dir.exists()) dir.deleteRecursively()
        }
        return before
    }
}
