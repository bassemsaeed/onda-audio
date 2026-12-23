package com.onda.onda.engine

import android.content.Context

/**
 * Lightweight native preferences shared between Flutter Settings,
 * OndaPlaybackService, YoutubeExtractorEngine, and SubtitleEngine.
 */
object OndaDataSaverConfig {
    private const val PREFS = "onda_data_saver_prefs"
    private const val KEY_DATA_SAVER = "data_saver_enabled"
    private const val KEY_STREAM_CACHE_MB = "stream_cache_mb"
    private const val KEY_MLKIT_WIFI_ONLY = "mlkit_wifi_only"

    @Volatile
    var dataSaverEnabled: Boolean = true
        private set

    @Volatile
    var streamCacheMb: Int = 250
        private set

    @Volatile
    var mlKitWifiOnly: Boolean = true
        private set

    fun hydrate(context: Context) {
        val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        dataSaverEnabled = prefs.getBoolean(KEY_DATA_SAVER, true)
        streamCacheMb = prefs.getInt(KEY_STREAM_CACHE_MB, 250).coerceIn(50, 2048)
        mlKitWifiOnly = prefs.getBoolean(KEY_MLKIT_WIFI_ONLY, true)
    }

    fun update(
        context: Context,
        dataSaver: Boolean,
        cacheMb: Int,
        wifiOnly: Boolean,
    ) {
        val clampedMb = cacheMb.coerceIn(50, 2048)
        dataSaverEnabled = dataSaver
        streamCacheMb = clampedMb
        mlKitWifiOnly = wifiOnly
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_DATA_SAVER, dataSaver)
            .putInt(KEY_STREAM_CACHE_MB, clampedMb)
            .putBoolean(KEY_MLKIT_WIFI_ONLY, wifiOnly)
            .apply()
    }
}
