// File: android/app/src/main/java/com/searchingfool/justscope/MountingScreen.kt
// Description: Mounting mode on screen (Design/Mounting-Mode.md; the iPhone's MountingScreen.swift). The banner
//              "Mounting – shutter off", a shield over the whole screen that ignores every touch (taps, swipes, pinches,
//              holds; counted and logged at most once every 5 s), and Done, which must be HELD 1.5 s while a ring fills
//              (a short press says to hold and is logged). The Mounting button that turns it on sits at the start of the
//              shutter row. TalkBack activates Done directly.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import android.os.SystemClock
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Room the Done control takes below the picture (the shutter row's place). */
const val MOUNTING_DONE_ROW_DP = 104

/** "Mounting – shutter off" with a lock, at the top of the screen in the top bar's place. */
@Composable
fun MountingBanner() {
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).background(th.on).padding(horizontal = 12.dp, vertical = 14.dp)
        .testTag("mounting-banner"), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
        Icon(Icons.Default.Lock, null, tint = th.onOn, modifier = Modifier.size(22.dp))
        Spacer(Modifier.size(10.dp))
        Text(stringResource(R.string.mounting_banner), color = th.onOn, fontSize = 19.sp, fontWeight = FontWeight.Bold,
            maxLines = 2, textAlign = TextAlign.Center)
    }
}

/**
 * Over the whole camera screen while mounting: every touch lands here and does nothing (no focus, exposure, zoom or
 * capture), counted for the log; Done at the bottom is the only control.
 */
@Composable
fun MountingShield(onDone: (String) -> Unit) {
    val touches = remember { MountingTouches() }
    val scope = rememberCoroutineScope()
    val pending = remember { arrayOfNulls<Job>(1) }
    fun ignored(kind: String) {
        val wait = touches.ignored(kind, SystemClock.elapsedRealtime())
        if (pending[0]?.isActive == true) return
        pending[0] = scope.launch {
            delay(wait)
            touches.flush(null, SystemClock.elapsedRealtime())?.let { line ->
                DiagnosticsLog.info("mounting.touches_ignored", mapOf("code" to "MOUNTING_TOUCH_IGNORED", "line" to line))
            }
        }
    }
    LaunchedEffect(Unit) { DiagnosticsLog.info("mounting.screen", mapOf("code" to "MOUNTING_SCREEN", "line" to MountingLog.screen())) }
    DisposableEffect(Unit) {
        onDispose {
            touches.flush("screen closed", SystemClock.elapsedRealtime())?.let { line ->
                DiagnosticsLog.info("mounting.touches_ignored", mapOf("code" to "MOUNTING_TOUCH_IGNORED", "line" to line))
            }
        }
    }
    androidx.activity.compose.BackHandler { ignored("back") }
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize().testTag("mounting-shield").pointerInput(Unit) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                down.consume()
                var fingers = 1
                var moved = false
                while (true) {
                    val ev = awaitPointerEvent()
                    ev.changes.forEach { it.consume() }
                    fingers = maxOf(fingers, ev.changes.count { it.pressed })
                    if ((ev.changes.firstOrNull { it.id == down.id }?.position?.minus(down.position)?.getDistance() ?: 0f) > MountingTouches.SWIPE_PX) moved = true
                    if (ev.changes.none { it.pressed }) break
                }
                ignored(if (fingers >= 2) "pinch" else if (moved) "swipe" else "tap")
            }
        })
        Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            MountingDoneHold(onDone) { held ->
                DiagnosticsLog.info("mounting.done_short", mapOf("code" to "MOUNTING_DONE_SHORT", "heldS" to held,
                    "line" to MountingLog.doneShort(held)))
            }
        }
    }
}

/** The one way out on this phone: hold Done 1.5 s while a ring fills; released early, nothing happens. */
@Composable
private fun MountingDoneHold(onDone: (String) -> Unit, onShort: (Double) -> Unit) {
    val progress = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val label = stringResource(R.string.done)
    val action = stringResource(R.string.mounting_done_action)
    val ringBack = th.dim; val ringOn = th.on
    Column(Modifier.height(MOUNTING_DONE_ROW_DP.dp - 16.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center) {
        Row(Modifier.widthIn(max = 420.dp).fillMaxWidth().heightIn(min = 64.dp)
            .background(th.panel, RoundedCornerShape(32.dp)).border(1.dp, th.text.copy(alpha = 0.5f), RoundedCornerShape(32.dp))
            .semantics {
                contentDescription = label
                onClick(action) { onDone("Done activated by TalkBack"); true }
            }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    down.consume()
                    val t0 = SystemClock.elapsedRealtime()
                    val fill = scope.launch { progress.snapTo(0f); progress.animateTo(1f, tween(MountingTouches.DONE_HOLD_MS.toInt(), easing = LinearEasing)) }
                    var released = false
                    withTimeoutOrNull(MountingTouches.DONE_HOLD_MS) { waitForUpOrCancellation(); released = true }
                    fill.cancel()
                    if (released) {
                        onShort((SystemClock.elapsedRealtime() - t0) / 1000.0)
                    } else {
                        onDone(String.format(java.util.Locale.US, "Done held %.1f s", MountingTouches.DONE_HOLD_MS / 1000.0))
                        waitForUpOrCancellation()   // the rest of this press does nothing
                    }
                    scope.launch { progress.animateTo(0f, tween(200)) }
                }
            }.testTag("mounting-done"),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
            Canvas(Modifier.size(34.dp)) {
                val w = 5.dp.toPx()
                drawCircle(ringBack, radius = size.minDimension / 2 - w / 2, style = Stroke(w))
                drawArc(ringOn, -90f, 360f * progress.value, false, topLeft = Offset(w / 2, w / 2),
                    size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w), style = Stroke(w, cap = StrokeCap.Round))
            }
            Spacer(Modifier.size(14.dp))
            Text(label, color = th.text, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        }
        Text(stringResource(R.string.mounting_hold_hint), color = th.text, fontSize = 13.sp, textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 6.dp))
    }
}

/** Turns mounting mode on: a 44 dp tile at the start of the shutter row. */
@Composable
fun MountingButton(onClick: () -> Unit) {
    val name = stringResource(R.string.mounting_button)
    val hint = stringResource(R.string.mounting_button_hint)
    Box(Modifier.size(44.dp).background(th.text.copy(alpha = 0.12f), RoundedCornerShape(8.dp))
        .semantics { contentDescription = "$name. $hint" }
        .clickable(onClick = onClick).testTag("mounting-on"), contentAlignment = Alignment.Center) {
        Icon(Icons.Default.Lock, null, tint = th.text, modifier = Modifier.size(24.dp))
    }
}
