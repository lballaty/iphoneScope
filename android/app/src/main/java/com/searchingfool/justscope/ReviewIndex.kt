// File: android/app/src/main/java/com/searchingfool/justscope/ReviewIndex.kt
// Description: Review's photo index (Design/Review-Select-And-Filter.md section 3): what each photo carries (setup
//              record, exposure, position, aim; ReviewIndexEntry) read once per photo, off the main thread, in
//              batches, and kept in app storage (filesDir/review/photo-index.json). Incremental: only photos that are
//              new or changed (another modified time or size) are read; deleted photos are forgotten; "Rebuild photo
//              index" starts again. Also the filter's saved choices (SharedPreferences, kept across restarts) and
//              the phone's last known position for "Near here".
//              Logged: review.index (photos read, failed, entries, file size, time), counts only, never names or text.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter)
// Created: 2026-12-25

package com.searchingfool.justscope

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.SystemClock
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.yield
import java.io.File

/** Indexing progress shown in the panel: [done] of [total] (both 0 when idle). */
data class IndexProgress(val done: Int = 0, val total: Int = 0) {
    val running get() = total > 0 && done < total
}

/** One index per app run (the file is read once), shared by every Review screen. */
object ReviewIndex {
    private const val BATCH = 24
    private val mutex = Mutex()
    @Volatile private var loaded = false

    private val _entries = MutableStateFlow<Map<Long, ReviewIndexEntry>>(emptyMap())
    val entries: StateFlow<Map<Long, ReviewIndexEntry>> = _entries
    private val _progress = MutableStateFlow(IndexProgress())
    val progress: StateFlow<IndexProgress> = _progress

    private fun file(context: Context) = File(context.filesDir, "review/photo-index.json")

    private fun loadOnce(context: Context) {
        if (loaded) return
        val f = file(context)
        val t0 = SystemClock.elapsedRealtime()
        val text = try { if (f.isFile) f.readText() else null } catch (e: Exception) {
            DiagnosticsLog.warn("review.index_unreadable", mapOf("code" to "REVIEW_INDEX_UNREADABLE", "exception" to e.javaClass.simpleName))
            null
        }
        _entries.value = ReviewIndexMerge.fromJson(text)
        loaded = true
        DiagnosticsLog.info("review.index_loaded", mapOf("entries" to _entries.value.size, "bytes" to (if (f.isFile) f.length() else 0L),
            "ms" to SystemClock.elapsedRealtime() - t0))
    }

    private fun save(context: Context) {
        val f = file(context)
        try {
            f.parentFile?.mkdirs()
            val tmp = File(f.parentFile, "photo-index.tmp")
            tmp.writeText(ReviewIndexMerge.toJson(_entries.value))
            if (!tmp.renameTo(f)) { f.delete(); if (!tmp.renameTo(f)) throw java.io.IOException("could not replace the index") }
        } catch (e: Exception) {
            DiagnosticsLog.error("review.index_save_failed", mapOf("code" to "REVIEW_INDEX_SAVE_FAILED", "entries" to _entries.value.size), e)
        }
    }

    /**
     * Reads the photos of [photos] that are not indexed yet or changed, [BATCH] at a time, saving after each batch.
     * Cancelling (leaving Review, another source) keeps what was read.
     */
    suspend fun update(context: Context, lib: ReviewLibrary, photos: List<ReviewPhoto>) = withContext(Dispatchers.IO) {
        mutex.withLock {
            loadOnce(context)
            val byId = photos.associateBy { it.id }
            val todo = ReviewIndexMerge.needsRead(_entries.value, photos.map { it.id to ReviewIndexEntry.signature(it.modifiedS, it.bytes) })
            if (todo.isEmpty()) return@withLock
            val t0 = SystemClock.elapsedRealtime()
            var failed = 0; var failedKind: String? = null; var done = 0
            _progress.value = IndexProgress(0, todo.size)
            try {
                todo.chunked(BATCH).forEach { batch ->
                    val read = batch.mapNotNull { id ->
                        val p = byId[id] ?: return@mapNotNull null
                        try {
                            lib.indexEntry(p)
                        } catch (e: Exception) {
                            failed++; failedKind = e.javaClass.simpleName
                            // Kept with no record so it is not read again until it changes.
                            ReviewIndexEntry(p.id, ReviewIndexEntry.signature(p.modifiedS, p.bytes), ReviewNames.base(p.name))
                        }
                    }
                    _entries.value = ReviewIndexMerge.merge(_entries.value, read)
                    done += batch.size
                    _progress.value = IndexProgress(done, todo.size)
                    save(context)
                    yield()
                }
            } finally {
                _progress.value = IndexProgress()
                val details = mutableMapOf<String, Any?>("read" to done, "of" to todo.size, "failed" to failed, "entries" to _entries.value.size,
                    "bytes" to file(context).length(), "ms" to SystemClock.elapsedRealtime() - t0)
                if (failed > 0) {
                    details["code"] = "REVIEW_INDEX_READ_FAILED"; details["exception"] = failedKind
                    DiagnosticsLog.warn("review.index", details)
                } else DiagnosticsLog.info("review.index", details)
            }
        }
    }

    /** Forgets deleted photos. */
    suspend fun remove(context: Context, ids: Collection<Long>) = withContext(Dispatchers.IO) {
        mutex.withLock {
            loadOnce(context)
            if (ids.none { it in _entries.value }) return@withLock
            _entries.value = ReviewIndexMerge.merge(_entries.value, emptyList(), ids)
            save(context)
        }
    }

    /** "Rebuild photo index": forgets everything; the next update reads every photo again. */
    suspend fun clear(context: Context) = withContext(Dispatchers.IO) {
        mutex.withLock {
            val before = _entries.value.size
            _entries.value = emptyMap(); loaded = true
            if (file(context).exists() && !file(context).delete()) {
                DiagnosticsLog.warn("review.index_rebuild", mapOf("code" to "REVIEW_INDEX_DELETE_FAILED", "entries_before" to before))
            } else DiagnosticsLog.info("review.index_rebuild", mapOf("entries_before" to before))
        }
    }
}

/** The filter's choices, kept per device across restarts. */
object ReviewFilterStore {
    private const val KEY = "filter"
    fun load(context: Context): ReviewFilter =
        ReviewFilter.fromJson(context.getSharedPreferences("review", Context.MODE_PRIVATE).getString(KEY, null))

    fun save(context: Context, f: ReviewFilter) {
        context.getSharedPreferences("review", Context.MODE_PRIVATE).edit().putString(KEY, f.toJson()).apply()
    }
}

/** Where the phone is now, for "Near here": the newest last-known position, null without permission or fix. */
object ReviewHere {
    fun lastKnown(context: Context): Pair<Double, Double>? {
        val fine = context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (!fine && !coarse) return null
        return try {
            val lm = context.getSystemService(LocationManager::class.java) ?: return null
            lm.getProviders(true).mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }
                .maxByOrNull { it.time }?.let { it.latitude to it.longitude }
        } catch (e: SecurityException) {
            DiagnosticsLog.warn("review.here_failed", mapOf("code" to "REVIEW_HERE_FAILED", "exception" to e.javaClass.simpleName))
            null
        }
    }
}
