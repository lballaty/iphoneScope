// File: android/app/src/main/java/com/searchingfool/justscope/LastPhotoActions.kt
// Description: The last-photo hold menu's actions (Design/Press-And-Hold.md): Delete, Flag, Reject for the newest
//              justScope photo, from the camera screen's thumbnail or the browser remote's. Reuses the Review
//              module's gallery calls (ReviewLibrary.setFlagged / setRejected / deleted, the same MediaStore paths)
//              without changing them. Delete is recoverable: MediaStore.createTrashRequest (Android 11+, the system
//              shows what goes to the trash and asks), and only for a justScope photo (saved by this app or in a
//              justScope album). PhoneRequests carries system requests the remote asks for to the camera screen,
//              which shows them on the phone (the page cannot). Every action logs hold.thumbnail with its result;
//              failures carry a code and the log reference.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-hold)
// Created: 2026-12-25

package com.searchingfool.justscope

import android.content.ContentUris
import android.content.Context
import android.content.IntentSender
import android.net.Uri
import android.provider.MediaStore
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow

/** The last photo as the hold menu shows it: its gallery entry, its file name, and whether it is rejected. */
data class LastPhotoInfo(val photo: ReviewPhoto, val name: String, val rejected: Boolean) {
    /** Only justScope's own photos may be deleted from the hold menu (controller condition 2026-12-25). */
    val isJustScope get() = photo.owned || PhotoNamePattern.isAppFolder(photo.relativePath)
}

/** System requests (move to trash, flag another app's photo) the remote asked for, shown on the phone's screen. */
object PhoneRequests {
    class Request(val sender: IntentSender, val what: String, val onResult: (Boolean) -> Unit)

    private val flow = MutableSharedFlow<Request>(extraBufferCapacity = 4)
    val requests: SharedFlow<Request> = flow.asSharedFlow()

    /** False when no camera screen is there to show it (the caller reports that). */
    fun ask(r: Request): Boolean = flow.subscriptionCount.value > 0 && flow.tryEmit(r)
}

class LastPhotoActions(context: Context) {
    private val app = context.applicationContext
    private val lib by lazy { ReviewLibrary(app) }

    /** Reads the photo at [uri] (on a background thread); null when it is gone or unreadable (logged). */
    fun load(uri: Uri): LastPhotoInfo? = try {
        val id = ContentUris.parseId(uri)
        val stub = ReviewPhoto(id, uri.toString(), 0, 0, 0, 0, 0, false, false, null)
        val p = lib.refreshed(stub)
        if (p == null) null else LastPhotoInfo(p, displayName(uri) ?: ReviewRules.ref(id), lib.rejects.isRejected(id))
    } catch (e: Exception) {
        DiagnosticsLog.warn("hold.thumbnail_load_failed", mapOf("code" to "HOLD_LAST_PHOTO_UNREADABLE",
            "exception" to e.javaClass.simpleName, "message" to e.message))
        null
    }

    private fun displayName(uri: Uri): String? =
        app.contentResolver.query(uri, arrayOf(MediaStore.Images.Media.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        }

    /**
     * Carries out [action] on [info] (call off the main thread: it touches the gallery). [ask] shows a system request
     * (trash, flag of another app's photo) and reports whether it was allowed; [said] gets the message to show;
     * [trashed] runs when the photo went to the trash. [source]: "screen" or "remote: …".
     */
    fun run(action: LastPhotoAction, info: LastPhotoInfo, source: String, ask: (IntentSender, (Boolean) -> Unit) -> Unit,
            said: (String) -> Unit, trashed: (Uri) -> Unit) {
        val p = info.photo
        fun log(result: String, extra: Map<String, Any?> = emptyMap()) =
            DiagnosticsLog.info(Hold.THUMBNAIL.event, mapOf("action" to action.name.lowercase(), "photo" to ReviewRules.ref(p.id),
                "result" to result, "source" to source) + extra)
        when (action) {
            LastPhotoAction.FLAG -> {
                val want = !p.favorite
                try {
                    val sender = lib.setFlagged(p, want)
                    if (sender == null) { log("done", mapOf("flagged" to want)); said(app.getString(if (want) R.string.hold_flagged else R.string.hold_unflagged)) }
                    else ask(sender) { ok ->
                        log(if (ok) "done" else "declined", mapOf("flagged" to want, "how" to "system request"))
                        if (ok) said(app.getString(if (want) R.string.hold_flagged else R.string.hold_unflagged))
                    }
                } catch (e: Exception) {
                    said(app.getString(R.string.review_flag_failed,
                        DiagnosticsLog.error("hold.thumbnail_failed", mapOf("code" to "HOLD_FLAG_FAILED", "photo" to ReviewRules.ref(p.id)), e)))
                }
            }
            LastPhotoAction.REJECT -> {
                val want = !info.rejected
                lib.setRejected(p, want)
                log("done", mapOf("rejected" to want))
                said(app.getString(if (want) R.string.hold_rejected else R.string.hold_unrejected))
            }
            LastPhotoAction.DELETE -> {
                if (!info.isJustScope) {
                    log("refused", mapOf("why" to "not a justScope photo"))
                    said(app.getString(R.string.hold_delete_not_ours))
                    return
                }
                val sender = try {
                    MediaStore.createTrashRequest(app.contentResolver, listOf(Uri.parse(p.uri)), true).intentSender
                } catch (e: Exception) {
                    said(app.getString(R.string.review_delete_failed,
                        DiagnosticsLog.error("hold.thumbnail_failed", mapOf("code" to "HOLD_TRASH_FAILED", "photo" to ReviewRules.ref(p.id)), e)))
                    return
                }
                ask(sender) { ok ->
                    log(if (ok) "trashed" else "declined")
                    if (ok) {
                        // Forget its reject mark, kept original and thumbnail, as Review does after a delete.
                        try { lib.deleted(listOf(p)) } catch (e: Exception) {
                            DiagnosticsLog.warn("hold.thumbnail_forget_failed", mapOf("code" to "HOLD_FORGET_FAILED", "message" to e.message))
                        }
                        trashed(Uri.parse(p.uri))
                        said(app.getString(R.string.hold_trashed))
                    }
                }
            }
        }
    }
}
