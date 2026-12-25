package com.onda.onda.engine

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONArray
import java.net.URLEncoder
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/**
 * Lightweight SponsorBlock API client (https://sponsor.ajay.app).
 *
 * - Tight 5s timeout so slow networks never delay video start
 * - Graceful 404 / error handling (returns empty list)
 * - In-memory TTL cache (10 min, including negative 404 entries)
 * - Validates bounds and merges overlapping segments per category
 */
object SponsorBlockClient {

    data class Segment(
        val id: String,
        val category: String,
        val startMs: Long,
        val endMs: Long,
    )

    private data class CacheEntry(
        val segments: List<Segment>,
        val fetchedAtMs: Long,
    )

    private const val BASE_URL = "https://sponsor.ajay.app/api/skipSegments"
    private const val CACHE_TTL_MS = 10L * 60L * 1000L
    private const val MIN_SEGMENT_DURATION_MS = 500L

    private val client by lazy {
        OndaHttpClient.base.newBuilder()
            .connectTimeout(5, TimeUnit.SECONDS)
            .readTimeout(5, TimeUnit.SECONDS)
            .callTimeout(6, TimeUnit.SECONDS)
            .build()
    }

    private val cache = ConcurrentHashMap<String, CacheEntry>()

    suspend fun fetchSegments(
        videoId: String,
        categories: Collection<String>,
        durationMs: Long = 0L,
    ): List<Segment> = withContext(Dispatchers.IO) {
        val cleanId = videoId.trim()
        val allowed = categories
            .map { it.trim().lowercase() }
            .filter { it in SUPPORTED_CATEGORIES }
            .distinct()
            .sorted()

        if (cleanId.isEmpty() || allowed.isEmpty()) {
            return@withContext emptyList()
        }

        val cacheKey = "$cleanId|${allowed.joinToString(",")}"
        val now = System.currentTimeMillis()
        cache[cacheKey]?.let { entry ->
            if (now - entry.fetchedAtMs < CACHE_TTL_MS) {
                return@withContext filterByDuration(entry.segments, durationMs)
            }
        }

        val fetched = runCatching {
            val catJson = JSONArray(allowed).toString()
            val encodedCats = URLEncoder.encode(catJson, "UTF-8")
            val encodedId = URLEncoder.encode(cleanId, "UTF-8")
            val url = "$BASE_URL?videoID=$encodedId&categories=$encodedCats"
            val req = Request.Builder()
                .url(url)
                .header("Accept", "application/json")
                .build()

            client.newCall(req).execute().use { res ->
                if (res.code == 404 || !res.isSuccessful) {
                    return@use emptyList<Segment>()
                }
                val body = res.body?.string().orEmpty()
                if (body.isBlank()) return@use emptyList<Segment>()
                parseAndMergeSegments(body)
            }
        }.getOrDefault(emptyList())

        cache[cacheKey] = CacheEntry(fetched, System.currentTimeMillis())
        filterByDuration(fetched, durationMs)
    }

    internal fun parseAndMergeSegments(rawJson: String): List<Segment> {
        val array = runCatching { JSONArray(rawJson) }.getOrNull() ?: return emptyList()
        val parsed = mutableListOf<Segment>()
        for (i in 0 until array.length()) {
            val obj = array.optJSONObject(i) ?: continue
            val category = obj.optString("category", "").trim().lowercase()
            if (category !in SUPPORTED_CATEGORIES) continue
            val pair = obj.optJSONArray("segment") ?: continue
            if (pair.length() < 2) continue
            val startSec = pair.optDouble(0, -1.0)
            val endSec = pair.optDouble(1, -1.0)
            if (startSec.isNaN() || endSec.isNaN() || startSec < 0.0 || endSec <= startSec) {
                continue
            }
            val startMs = (startSec * 1000.0).toLong()
            val endMs = (endSec * 1000.0).toLong()
            if (endMs - startMs < MIN_SEGMENT_DURATION_MS) continue
            val uuid = obj.optString("UUID", "${category}_${startMs}_$endMs").ifBlank {
                "${category}_${startMs}_$endMs"
            }
            parsed.add(Segment(id = uuid, category = category, startMs = startMs, endMs = endMs))
        }

        if (parsed.size <= 1) return parsed

        // Merge overlapping segments within the same category so skip jumps cleanly once.
        val merged = mutableListOf<Segment>()
        for ((_, group) in parsed.groupBy { it.category }) {
            val sorted = group.sortedBy { it.startMs }
            var current = sorted.first()
            for (next in sorted.drop(1)) {
                if (next.startMs <= current.endMs + 250L) {
                    current = current.copy(
                        id = current.id,
                        endMs = maxOf(current.endMs, next.endMs),
                    )
                } else {
                    merged.add(current)
                    current = next
                }
            }
            merged.add(current)
        }
        return merged.sortedBy { it.startMs }
    }

    private fun filterByDuration(segments: List<Segment>, durationMs: Long): List<Segment> {
        if (durationMs <= 0L) return segments
        return segments.mapNotNull { seg ->
            if (seg.startMs >= durationMs) return@mapNotNull null
            val clampedEnd = seg.endMs.coerceAtMost(durationMs)
            if (clampedEnd - seg.startMs < MIN_SEGMENT_DURATION_MS) null
            else seg.copy(endMs = clampedEnd)
        }
    }

    fun displayLabel(category: String): String = when (category.lowercase()) {
        "sponsor" -> "Sponsor"
        "intro" -> "Intro"
        "outro" -> "Outro"
        "selfpromo" -> "Self-Promo"
        "interaction" -> "Reminder"
        else -> category.replaceFirstChar { it.uppercaseChar() }
    }

    fun markerColor(category: String): Int = when (category.lowercase()) {
        "sponsor" -> 0xFF00D46A.toInt()     // Emerald green
        "intro" -> 0xFF00C2E0.toInt()       // Cyan
        "outro" -> 0xFF8B7CFF.toInt()       // Soft violet
        "selfpromo" -> 0xFFFFC107.toInt()   // Amber
        "interaction" -> 0xFFFF5E99.toInt() // Coral pink
        else -> 0xFFE5A93C.toInt()
    }

    val SUPPORTED_CATEGORIES = setOf(
        "sponsor",
        "intro",
        "outro",
        "selfpromo",
        "interaction",
    )
}
