package com.onda.onda.engine

import android.content.Context

/**
 * Process-wide registry sharing [YoutubeExtractorEngine] and [SubtitleEngine]
 * across [com.onda.onda.MainActivity] and [OndaVideoActivity] so stream
 * metadata, coalesced caches, and subtitle translations are never duplicated.
 */
object OndaEngineRegistry {
    @Volatile
    private var youtubeEngineInstance: YoutubeExtractorEngine? = null

    @Volatile
    private var subtitleEngineInstance: SubtitleEngine? = null

    @Volatile
    private var inlineVideoEngineInstance: OndaInlineVideoEngine? = null

    @Synchronized
    fun youtubeEngine(): YoutubeExtractorEngine {
        return youtubeEngineInstance ?: YoutubeExtractorEngine().also {
            youtubeEngineInstance = it
        }
    }

    @Synchronized
    fun subtitleEngine(context: Context): SubtitleEngine {
        return subtitleEngineInstance ?: SubtitleEngine(
            context.applicationContext,
            youtubeEngine(),
        ).also {
            subtitleEngineInstance = it
        }
    }

    @Synchronized
    fun inlineVideoEngine(context: Context): OndaInlineVideoEngine {
        return inlineVideoEngineInstance ?: OndaInlineVideoEngine(
            context.applicationContext,
        ).also {
            inlineVideoEngineInstance = it
        }
    }

    @Synchronized
    fun releaseInlineVideo() {
        inlineVideoEngineInstance?.releaseAll()
        inlineVideoEngineInstance = null
    }
}
