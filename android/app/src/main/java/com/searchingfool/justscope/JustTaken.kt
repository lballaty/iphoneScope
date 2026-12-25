// File: android/app/src/main/java/com/searchingfool/justscope/JustTaken.kt
// Description: "A photo just taken must already be there" (operator, 2026-12-14; counterpart of the iPhone app's
//              Review/JustTakenCheck.swift, branch release/build6). After every save the camera calls
//              JustTaken.check (or checkInBackground) with the saved photo's MediaStore URI: the item is looked up
//              every 250 ms until it exists and is no longer pending, for at most 10 s (JustTakenRule.LIMIT_MS):
//              - found: always-on line "just-taken: #id in the gallery, found N s after saving, M s after the
//                shutter", the photo joins Review's "Recent" and an open Review reloads;
//              - missing: an error line, and a result whose warning() the caller shows;
//              - not checkable (not a MediaStore URI): a warning line saying so.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb review worker, android-review)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.ContentUris
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.provider.MediaStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

object JustTaken {
    sealed class Result {
        /** In the gallery [afterSavingMs] after the check started. */
        data class Arrived(val afterSavingMs: Long) : Result()
        /** Not in the gallery after the limit; [errorRef] is the log reference to show. */
        data class Missing(val afterSavingMs: Long, val errorRef: String) : Result()
        data class NotCheckable(val reason: String) : Result()

        /** The warning to show the user, in the phone's language; null when there is nothing to warn about. */
        fun warning(context: Context): String? = when (this) {
            is Missing -> context.getString(R.string.review_just_taken_missing, errorRef)
            else -> null
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    /**
     * Checks that [uri] (just saved) is in the gallery and not pending. [takenAtMs]: the shutter time (epoch ms,
     * 0 when unknown). Call right after the save; suspends for at most about 10 s.
     */
    suspend fun check(context: Context, uri: Uri, takenAtMs: Long): Result = withContext(Dispatchers.IO) {
        val savedMs = System.currentTimeMillis()
        val id = try { ContentUris.parseId(uri) } catch (e: Exception) { -1L }
        if (uri.authority != MediaStore.AUTHORITY || id < 0) {
            val reason = "not a gallery item (${uri.scheme}://${uri.authority})"
            DiagnosticsLog.warn("review.just_taken", mapOf("result" to "not checkable", "reason" to reason))
            return@withContext Result.NotCheckable(reason)
        }
        val ref = ReviewRules.ref(id)
        val resolver = context.applicationContext.contentResolver
        val args = Bundle().apply { putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE) }
        var lastError: Exception? = null
        while (true) {
            val found = try {
                resolver.query(uri, arrayOf(MediaStore.MediaColumns._ID, MediaStore.MediaColumns.IS_PENDING), args, null)?.use { c ->
                    c.moveToFirst() && c.getInt(c.getColumnIndexOrThrow(MediaStore.MediaColumns.IS_PENDING)) == 0
                } ?: false
            } catch (e: Exception) {
                lastError = e
                false
            }
            val now = System.currentTimeMillis()
            when (JustTakenRule.verdict(found, now - savedMs)) {
                JustTakenRule.Verdict.ARRIVED -> {
                    DiagnosticsLog.info("review.just_taken", mapOf("result" to "found", "photo" to ref, "after_saving_ms" to now - savedMs,
                        "line" to JustTakenRule.arrivedLine(ref, takenAtMs, savedMs, now)))
                    ReviewSession.noteArrived(id)
                    return@withContext Result.Arrived(now - savedMs)
                }
                JustTakenRule.Verdict.MISSING -> {
                    val details = mutableMapOf<String, Any?>("code" to "JUST_TAKEN_MISSING", "photo" to ref, "after_saving_ms" to now - savedMs,
                        "line" to JustTakenRule.missingLine(ref, takenAtMs, savedMs, now))
                    val errorRef = DiagnosticsLog.error("review.just_taken", details, lastError)
                    return@withContext Result.Missing(now - savedMs, errorRef)
                }
                JustTakenRule.Verdict.WAITING -> delay(JustTakenRule.POLL_MS)
            }
        }
        @Suppress("UNREACHABLE_CODE") throw IllegalStateException()
    }

    /** Same as [check], without suspending the caller; [onResult] runs on the main thread. */
    fun checkInBackground(context: Context, uri: Uri, takenAtMs: Long, onResult: ((Result) -> Unit)? = null) {
        val app = context.applicationContext
        scope.launch {
            val r = check(app, uri, takenAtMs)
            if (onResult != null) withContext(Dispatchers.Main) { onResult(r) }
        }
    }
}
