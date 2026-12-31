// File: android/app/src/main/java/com/searchingfool/justscope/HoldUi.kt
// Description: Press and hold on screen (Design/Press-And-Hold.md; rules in PressHold.kt):
//              - Modifier.pressAndHold: 0.5 s without moving and with one finger runs the hold with a light haptic
//                tick; an earlier release stays the element's normal tap. It watches the touches before the
//                element's own handlers and lets them be, until the hold fires; then the rest of that press is
//                taken (no tap, drag, swipe or slider change after it). A pinch cancels it. TalkBack: the hold is a
//                named custom action. On the shutter only for the preset list (its press then takes no photo).
//              - HoldHintStore and HoldHintChip: the one-time "Tip: hold … to …" line, once per hold, kept between
//                launches, dismissed by a tap or after 7 s; logged hold.hint_shown.
//              - LastPhotoHoldMenu: the last-photo thumbnail's menu (Delete to the trash after a confirmation, Flag,
//                Reject, Share), and PhoneRequestHost, which shows on the phone the system requests the browser
//                remote asked for (LastPhotoActions.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter hold's hint
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 J1): the Review grid hold's hint text
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 leftovers): HoldHintStore.reset (debug extra diagResetHoldHints, layout matrix only); HintPlace,
//               the camera screen's hint above the drift arrow badge (it covered the badge on the first screen after
//               the app's data was cleared, layout matrix AND-TAB-SHOOT 320 dp EN)

package com.searchingfool.justscope

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.HapticFeedbackConstants
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/**
 * Runs [onHold] (with where the finger went down; Offset.Unspecified from TalkBack) after a 0.5 s press (HoldTiming),
 * with a light haptic tick; [onRelease] when that press ends.
 * [label] names the hold for TalkBack (a custom action, which runs [accessibilityAction], else [onHold]).
 */
fun Modifier.pressAndHold(label: String, enabled: Boolean = true, onRelease: (() -> Unit)? = null,
                          accessibilityAction: (() -> Unit)? = null, onHold: (Offset) -> Unit): Modifier = composed {
    val view = LocalView.current
    val hold by rememberUpdatedState(onHold)
    val release by rememberUpdatedState(onRelease)
    val a11y by rememberUpdatedState(accessibilityAction)
    if (!enabled) return@composed this
    this.semantics {
        customActions = listOf(CustomAccessibilityAction(label) { val a = a11y; if (a != null) a() else hold(Offset.Unspecified); true })
    }
        .pointerInput(Unit) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                val slop = viewConfiguration.touchSlop
                var moved = 0f
                var fingers = 1
                var outcome = HoldTiming.Outcome.PENDING
                withTimeoutOrNull(HoldTiming.HOLD_MS) {
                    while (outcome == HoldTiming.Outcome.PENDING) {
                        val e = awaitPointerEvent(PointerEventPass.Initial)
                        fingers = maxOf(fingers, e.changes.count { it.pressed })
                        e.changes.firstOrNull { it.id == down.id }?.let { moved = maxOf(moved, (it.position - down.position).getDistance()) }
                        val now = e.changes.maxOf { it.uptimeMillis }
                        outcome = HoldTiming.outcome(now - down.uptimeMillis, e.changes.none { it.pressed }, moved, slop, fingers)
                        // Taken by a handler outside this one (a pinch): not a hold.
                        if (outcome == HoldTiming.Outcome.PENDING && e.changes.any { it.isConsumed }) outcome = HoldTiming.Outcome.CANCELLED
                    }
                }
                if (outcome == HoldTiming.Outcome.PENDING) outcome = HoldTiming.outcome(HoldTiming.HOLD_MS, false, moved, slop, fingers)
                if (outcome != HoldTiming.Outcome.HOLD) return@awaitEachGesture
                view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                hold(down.position)
                // The rest of this press belongs to the hold.
                do {
                    val e = awaitPointerEvent(PointerEventPass.Initial)
                    e.changes.forEach { it.consume() }
                } while (e.changes.any { it.pressed })
                release?.invoke()
            }
        }
}

/** Which one-time hints were shown (SharedPreferences "hold", kept between launches). */
object HoldHintStore {
    private const val PREFS = "hold"
    private const val KEY = "hintsShown"
    @Volatile private var hints: HoldHints? = null

    private fun prefs(c: Context) = c.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun hints(c: Context): HoldHints = hints ?: HoldHints(HoldHints.decode(prefs(c).getString(KEY, null))).also { hints = it }

    /** Records [h] as shown (and logs it); false when it had been shown before. */
    @Synchronized fun markShown(c: Context, h: Hold, where: String): Boolean {
        val all = hints(c)
        if (!all.markShown(h)) return false
        prefs(c).edit().putString(KEY, HoldHints.encode(all.seen)).apply()
        DiagnosticsLog.info("hold.hint_shown", mapOf("hold" to h.logName, "where" to where, "shown_total" to all.seen.size))
        return true
    }

    /** Forgets every shown hint (debug extra diagResetHoldHints: the layout matrix shows a hint on purpose). */
    @Synchronized fun reset(c: Context, why: String) {
        prefs(c).edit().remove(KEY).apply()
        hints = null
        DiagnosticsLog.info("hold.hints_reset", mapOf("why" to why))
    }
}

/**
 * Where the camera screen's one-time hint sits above the picture's bottom (build 13 leftovers): 40 dp, or above the drift
 * arrow badge when that shows there (the hint covered the badge, layout matrix AND-TAB-SHOOT 320 dp EN). Checked by
 * HintPlaceTest.
 */
object HintPlace {
    const val BOTTOM_DP = 40f
    /** The drift badge's height (12 sp text, an icon of 16 dp, 4 dp padding above and below) with room to spare. */
    const val DRIFT_BADGE_DP = 28f
    const val GAP_DP = 6f

    /** The hint's bottom padding when the drift badge is [driftShown] with its own bottom padding [driftLiftDp]. */
    fun bottom(driftShown: Boolean, driftLiftDp: Float): Float =
        if (!driftShown) BOTTOM_DP else maxOf(BOTTOM_DP, driftLiftDp + DRIFT_BADGE_DP + GAP_DP)
}

/** The hint's text for each hold. */
fun holdHintText(h: Hold): Int = when (h) {
    Hold.PICTURE -> R.string.hold_hint_picture
    Hold.THUMBNAIL -> R.string.hold_hint_thumbnail
    Hold.TAB -> R.string.hold_hint_tab
    Hold.SLIDER -> R.string.hold_hint_slider
    Hold.ZOOM_1X -> R.string.hold_hint_zoom1
    Hold.SETTINGS -> R.string.hold_hint_settings
    Hold.QUICK_ITEM -> R.string.hold_hint_quick
    Hold.MORE -> R.string.hold_hint_more
    Hold.REVIEW_PHOTO -> R.string.hold_hint_review
    Hold.REVIEW_SELECT -> R.string.hold_hint_review_select
    Hold.PRESETS -> R.string.hold_hint_presets
}

/**
 * The one-time hint line: the first hold among [available] (possible on screen now) not hinted before shows for 7 s
 * or until tapped, then the next one when it becomes possible. [where] goes to the log.
 */
@Composable
fun HoldHintChip(available: Set<Hold>, where: String, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    var current by remember { mutableStateOf<Hold?>(null) }
    var round by remember { mutableStateOf(0) }
    LaunchedEffect(available, round) {
        if (current != null) return@LaunchedEffect
        delay(1500)   // not in the same instant the screen opens or changes
        val next = HoldHintStore.hints(context).next(available) ?: return@LaunchedEffect
        if (HoldHintStore.markShown(context, next, where)) current = next
    }
    LaunchedEffect(current) {
        if (current == null) return@LaunchedEffect
        delay(7000)
        current = null; round++
    }
    current?.let { h ->
        Text("💡 " + stringResource(holdHintText(h)), color = th.onAction, fontSize = 12.sp, maxLines = 2, overflow = TextOverflow.Ellipsis,
            modifier = modifier.padding(horizontal = 8.dp).background(th.action, RoundedCornerShape(8.dp))
                .clickable {
                    DiagnosticsLog.info("hold.hint_dismissed", mapOf("hold" to h.logName))
                    current = null; round++
                }.padding(horizontal = 10.dp, vertical = 5.dp).testTag("hold-hint"))
    }
}

/** Shows on the phone the system requests the browser remote asked for (move to trash, flag): only the phone can. */
@Composable
fun PhoneRequestHost() {
    val launch = rememberSenderLauncher()
    LaunchedEffect(Unit) {
        PhoneRequests.requests.collect { r ->
            DiagnosticsLog.info("hold.phone_request", mapOf("what" to r.what))
            launch(r.sender, r.onResult)
        }
    }
}

/**
 * The last-photo thumbnail's hold menu: the photo's name, Delete (to the trash, after a confirmation naming it),
 * Flag / Unflag, Reject / Keep, Share. Only for [uri], the newest justScope photo.
 */
@Composable
fun LastPhotoHoldMenu(c: CameraController, uri: Uri, expanded: Boolean, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val launch = rememberSenderLauncher()
    var info by remember(uri) { mutableStateOf<LastPhotoInfo?>(null) }
    var loaded by remember(uri) { mutableStateOf(false) }
    var confirm by remember { mutableStateOf(false) }
    var work by remember { mutableStateOf<Pair<LastPhotoAction, LastPhotoInfo>?>(null) }
    LaunchedEffect(expanded, uri) {
        if (!expanded) return@LaunchedEffect
        info = withContext(Dispatchers.IO) { c.lastPhotoActions.load(uri) }
        loaded = true
    }
    LaunchedEffect(work) {
        val (action, i) = work ?: return@LaunchedEffect
        withContext(Dispatchers.IO) {
            // System requests are launched on the main thread.
            val main = android.os.Handler(android.os.Looper.getMainLooper())
            c.lastPhotoActions.run(action, i, "screen", ask = { sender, cb -> main.post { launch(sender, cb) } }, said = { c.say(it) },
                trashed = { c.forgetLastPhoto(it) })
        }
        work = null
    }
    @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
    DropdownMenu(expanded = expanded, onDismissRequest = onDismiss, modifier = Modifier.semantics { testTagsAsResourceId = true }) {
        val i = info
        Text(i?.name ?: if (loaded) stringResource(R.string.hold_photo_gone) else "…", color = th.dim, fontSize = 12.sp, maxLines = 1,
            overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp).testTag("last-menu-name"))
        HorizontalDivider()
        if (i != null) {
            if (i.isJustScope) DropdownMenuItem(text = { Text(stringResource(R.string.review_delete)) }, modifier = Modifier.testTag("last-menu-delete"),
                onClick = { onDismiss(); confirm = true })
            DropdownMenuItem(text = { Text(stringResource(if (i.photo.favorite) R.string.review_unflag else R.string.review_flag)) },
                modifier = Modifier.testTag("last-menu-flag"), onClick = { onDismiss(); work = LastPhotoAction.FLAG to i })
            DropdownMenuItem(text = { Text(stringResource(if (i.rejected) R.string.review_keep else R.string.review_reject)) },
                modifier = Modifier.testTag("last-menu-reject"), onClick = { onDismiss(); work = LastPhotoAction.REJECT to i })
            DropdownMenuItem(text = { Text(stringResource(R.string.share)) }, modifier = Modifier.testTag("last-menu-share"), onClick = {
                onDismiss()
                try {
                    context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("image/jpeg")
                        .putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    DiagnosticsLog.info(Hold.THUMBNAIL.event, mapOf("action" to "share", "photo" to ReviewRules.ref(i.photo.id),
                        "result" to "share sheet", "source" to "screen"))
                } catch (e: Exception) {
                    c.say(context.getString(R.string.hold_share_failed,
                        DiagnosticsLog.error("hold.thumbnail_failed", mapOf("code" to "HOLD_SHARE_FAILED"), e)))
                }
            })
        }
    }
    val i = info
    if (confirm && i != null) {
        @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
        AlertDialog(onDismissRequest = { confirm = false },
            modifier = Modifier.semantics { testTagsAsResourceId = true }.testTag("last-trash-dialog"),
            text = { Text(stringResource(R.string.hold_trash_confirm, i.name)) },
            confirmButton = { TextButton(onClick = { confirm = false; work = LastPhotoAction.DELETE to i }, modifier = Modifier.testTag("last-trash-yes")) {
                Text(stringResource(R.string.hold_trash)) } },
            dismissButton = { TextButton(onClick = {
                confirm = false
                DiagnosticsLog.info(Hold.THUMBNAIL.event, mapOf("action" to "delete", "photo" to ReviewRules.ref(i.photo.id),
                    "result" to "cancelled in the app", "source" to "screen"))
            }, modifier = Modifier.testTag("last-trash-no")) { Text(stringResource(R.string.cancel)) } })
    }
}
