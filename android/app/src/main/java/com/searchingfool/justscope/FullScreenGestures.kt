// File: android/app/src/main/java/com/searchingfool/justscope/FullScreenGestures.kt
// Description: Full-screen drags on the live picture, as on the iPhone (FullScreenGestureRules.swift,
//              FullScreenGestures.swift; operator 2026-12-30: "drag up and down for exposure and sideways for shutter
//              speed"). In full screen only, never in mounting mode or with the screen off:
//              - One finger: the first 12 dp decide the axis, kept for the drag.
//              - Up/down: exposure compensation (up = brighter), 60 dp per EV in the camera's own EV steps, within ±3 EV
//                and the camera's range. In manual exposure the compensation does nothing, so the drag moves ISO by
//                the same stops instead.
//              - Sideways: shutter speed in standard 1/3 stops (1/8000 … 30 s from the camera's fastest; above 1/15 s
//                the live view stays at 1/15 s, beyond the camera's longest a Long exposure; in Video no slower than
//                1/30), 12 dp a 1/3 stop, right = faster, ISO following to keep the brightness the camera had
//                when the drag began (shutter priority). Only on a camera with manual exposure (MANUAL_SENSOR): the
//                "Slowest" shutter choice needs it too, so there is no fallback, and the readout says the shutter
//                can't be set.
//              - A tap with two fingers: exposure back to automatic (the Exposure tab's hold reset).
//              - Not from within 20 dp of a screen edge (system back and home gestures). With the loupe on, a drag on
//                the picture moves the loupe as before; the picture fills its frame here, so no exposure drag then.
//              - Pinch zoom and three-finger focus stay (a second finger ends a drag); a tap and the hold stay (they
//                act before 12 dp of movement; a started drag consumes the finger so they and the loupe drag don't).
//              - Settings change at most 15 a second; the last value always goes in when the finger lifts.
//              - A big readout while dragging ("EV +0.7", "1/500 s · ISO 400"), gone 1.2 s after; a one-time tip the
//                first time full screen opens (not while the "!" tips are off).
//              Logged: "touch.fs_drag_began" (axis, what it sets, where), "touch.fs_drag_ended" (from, to),
//              "touch.fs_two_finger_tap", "tip.fs_drag_shown" / "tip.fs_drag_closed".
//              The rules and trackers are pure (JVM-tested in FullScreenGesturesTest); the pointer handling feeds them.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fsdragfix), parity with the iPhone fix after the operator's "super slow to react and unreliable":
//               the finger's lift no longer sends the drag's START value (the tracker zeroed its movement before the
//               end's apply, so every drag snapped back when the finger lifted); manual up/down goes on with the shutter
//               at ISO's limit; drags stop at 1/15 s (DRAG_SLOWEST_S) with a note under the readout; 12 dp a shutter
//               step (was 18); "touch.fs_drag_ended" carries the finger's travel at the lift, the moves and the longest
//               gap between pointer events.
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a), slow shutter J3 (Design/Slow-Shutter.md): the sideways drag's 1/15 s cap
//               is lifted (DRAG_SLOWEST_S gone): it goes to the longest offered, 30 s (SlowShutterRules.photoStops, a Long
//               exposure beyond the camera's longest); the note under the readout says "photo 1 s · live view 1/15 s" above
//               1/15 s and "Long exposure 8 × 1 s" beyond the camera's longest; Video still stops at 1/30 s; manual up/down
//               stops at the camera's own longest (never a Long exposure by itself); with ISO Auto (J14) up/down sets the
//               exposure compensation, which the Auto ISO loop honours.

package com.searchingfool.justscope

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.roundToInt

object FullScreenGestureRules {
    const val AXIS_LOCK_DP = 12f
    const val EDGE_MARGIN_DP = 20f
    const val DP_PER_EV = 60.0
    const val BIAS_LIMIT_EV = 3.0
    /** 12 dp a 1/3 stop: 1/8000 … 1/15 s (27 steps, 324 dp) in about one phone width (the iPhone's value). */
    const val DP_PER_SHUTTER_STEP = 12.0
    const val MAX_SENDS_PER_SECOND = 15.0
    const val READOUT_MS = 1200L
    const val VIDEO_SLOWEST_S = 1.0 / 30
    /** A two-finger tap: both fingers down and up within this, moving less than the axis lock. */
    const val TWO_FINGER_TAP_MS = 350L

    enum class Axis { VERTICAL, HORIZONTAL }

    /** The drag's axis once it moved far enough (dp); null before. Sideways only when clearly more sideways. */
    fun axis(dxDp: Float, dyDp: Float): Axis? {
        if (hypot(dxDp, dyDp) < AXIS_LOCK_DP) return null
        return if (abs(dxDp) > abs(dyDp)) Axis.HORIZONTAL else Axis.VERTICAL
    }

    /** Why a drag may not start at this point of the screen (dp, root coordinates), or null when it may. */
    fun startRefusal(xDp: Float, yDp: Float, screenWDp: Float, screenHDp: Float, loupeOn: Boolean): String? {
        if (xDp < EDGE_MARGIN_DP || yDp < EDGE_MARGIN_DP || xDp > screenWDp - EDGE_MARGIN_DP || yDp > screenHDp - EDGE_MARGIN_DP)
            return "within ${EDGE_MARGIN_DP.toInt()} dp of the screen edge (left to the system)"
        if (loupeOn) return "the loupe is on (the drag moves the loupe)"
        return null
    }

    /** EV index (in the camera's [evStep] steps) after a vertical drag of [dyDp] (down positive): up = brighter. */
    fun evIndex(startIndex: Int, dyDp: Double, evStep: Float, evMin: Int, evMax: Int): Int {
        if (evStep <= 0f || evMax <= evMin) return startIndex
        val ev = startIndex * evStep - dyDp / DP_PER_EV
        val lo = maxOf(evMin, ceil(-BIAS_LIMIT_EV / evStep - 1e-6).toInt())
        val hi = minOf(evMax, floor(BIAS_LIMIT_EV / evStep + 1e-6).toInt())
        return (ev / evStep).roundToInt().coerceIn(lo, hi)
    }

    /** EV moved by a vertical drag, in 1/3 EV steps within ±3 (the manual-ISO drag). */
    fun evDelta(dyDp: Double): Double = ((-dyDp / DP_PER_EV) * 3).roundToInt().coerceIn(-9, 9) / 3.0

    /** Manual exposure: the vertical drag moves ISO by the same stops (EV +1 = twice the ISO). */
    fun iso(start: Double, evDelta: Double, minIso: Int, maxIso: Int): Int =
        (start * 2.0.pow(evDelta)).coerceIn(minIso.toDouble(), maxIso.toDouble()).roundToInt()

    /** EV moved by a vertical drag in manual exposure, 1/3 EV steps (ISO first, then the shutter: up to ±16 stops). */
    fun manualEvDelta(dyDp: Double): Double = ((-dyDp / DP_PER_EV) * 3).roundToInt().coerceIn(-48, 48) / 3.0

    /** Manual up/down result: shutter (s), ISO, and "brightest"/"darkest" at the end of what the drag can set. */
    data class ManualExposure(val seconds: Double, val iso: Int, val limit: String?)

    /**
     * ISO moves first; at its limit the shutter carries on, up to the camera's own longest [maxSeconds] (slow shutter J3:
     * the live view stays at 1/15 s), never into a Long exposure by itself unless the exposure already was one.
     */
    fun manualBrightness(startIso: Double, startSeconds: Double, evDelta: Double, minIso: Int, maxIso: Int,
                         minSeconds: Double, maxSeconds: Double): ManualExposure {
        val slowest = maxOf(maxSeconds, startSeconds)
        val target = startIso * startSeconds * 2.0.pow(evDelta)
        val iso = (target / startSeconds).coerceIn(minIso.toDouble(), maxIso.toDouble())
        val seconds = (target / iso).coerceIn(minSeconds, slowest)
        val got = iso * seconds
        val limit = when { got < target * 0.97 -> "brightest"; got > target * 1.03 -> "darkest"; else -> null }
        return ManualExposure(seconds, iso.roundToInt(), limit)
    }

    /**
     * The stops a sideways drag offers (slow shutter J3): up to the longest offered, 30 s, a Long exposure beyond the
     * camera's longest [maxNs]; in Video no slower than 1/30 s (a frame).
     */
    fun dragStops(minNs: Long, maxNs: Long, video: Boolean): List<Double> {
        if (video) return allowedStops(minNs, maxNs, true)
        return SlowShutterRules.photoStops(STOPS, minNs / 1e9, maxNs / 1e9, longExposure = true).ifEmpty { allowedStops(minNs, maxNs, false) }
    }

    /** The longest shutter a drag may set (ns): Video the camera's own (and 1/30 via the stops), photos the longest offered. */
    fun longestNs(maxNs: Long, video: Boolean): Long = if (video) maxNs else maxOf(maxNs, ns(SlowShutterRules.LONGEST_OFFERED))

    enum class VerticalPath { BIAS, ISO }
    /** Manual exposure moves ISO; manual with ISO Auto (J14) and auto exposure move the compensation. */
    fun verticalPath(manualExposure: Boolean, isoAuto: Boolean = false) =
        if (manualExposure && !isoAuto) VerticalPath.ISO else VerticalPath.BIAS

    /** Standard 1/3-stop shutter speeds, fastest first (seconds). */
    val STOPS: List<Double> = listOf(8000, 6400, 5000, 4000, 3200, 2500, 2000, 1600, 1250, 1000, 800, 640, 500, 400, 320,
        250, 200, 160, 125, 100, 80, 60, 50, 40, 30, 25, 20, 15, 13, 10, 8, 6, 5, 4).map { 1.0 / it } +
        listOf(0.3, 0.4, 0.5, 0.6, 0.8, 1.0)

    /** The stops the camera can do (its nanosecond range): within it, and in Video no slower than a frame. */
    fun allowedStops(minNs: Long, maxNs: Long, video: Boolean): List<Double> {
        val min = minNs / 1e9
        val slowest = if (video) minOf(maxNs / 1e9, VIDEO_SLOWEST_S) else maxNs / 1e9
        val list = STOPS.filter { it >= min * 0.999 && it <= slowest * 1.001 }
        return list.ifEmpty { listOf(maxOf(min, minOf(VIDEO_SLOWEST_S, slowest))) }
    }

    /** The stop nearest a duration (in stops, not seconds). */
    fun nearestIndex(seconds: Double, list: List<Double>): Int {
        if (seconds <= 0 || list.isEmpty()) return 0
        return list.indices.minByOrNull { abs(ln(list[it] / seconds)) } ?: 0
    }

    /** Right = faster (shorter): the stop after a sideways drag of [dxDp], clamped to the list. */
    fun shutterIndex(startIndex: Int, dxDp: Double, count: Int): Int {
        if (count <= 0) return 0
        return (startIndex - (dxDp / DP_PER_SHUTTER_STEP).roundToInt()).coerceIn(0, count - 1)
    }

    /** Shutter priority: the ISO keeping duration × ISO as it was when the drag began. */
    fun isoFollowing(seconds: Double, exposureProduct: Double, minIso: Int, maxIso: Int): Int {
        if (seconds <= 0 || exposureProduct <= 0) return minIso
        return (exposureProduct / seconds).coerceIn(minIso.toDouble(), maxIso.toDouble()).roundToInt()
    }

    enum class ShutterPath { MANUAL, SHUTTER_LIMIT, UNAVAILABLE }

    /** Never a manual exposure on a camera without one (the iPhone's rule; on Android the shutter limit needs it too). */
    fun shutterPath(customExposureSupported: Boolean?, shutterLimitAvailable: Boolean): ShutterPath = when {
        customExposureSupported != false -> ShutterPath.MANUAL
        shutterLimitAvailable -> ShutterPath.SHUTTER_LIMIT
        else -> ShutterPath.UNAVAILABLE
    }

    /** "+0.7", "0.0", "−1.3" (a true minus sign). */
    fun evText(ev: Double): String {
        val v = Math.round(ev * 10) / 10.0
        if (v == 0.0) return "0.0"
        return if (v > 0) String.format(java.util.Locale.US, "+%.1f", v) else "−" + String.format(java.util.Locale.US, "%.1f", -v)
    }

    fun ns(seconds: Double): Long = (seconds * 1e9).toLong()
}

/** At most one value per interval while it changes; a held-back value is due once the interval allows; the last always goes. */
class GestureThrottle<T>(perSecond: Double) {
    private val intervalMs = (1000.0 / perSecond).toLong()
    var lastSent: T? = null; private set
    var pending: T? = null; private set
    private var lastSendMs = Long.MIN_VALUE / 2

    /** A new value at [nowMs]: returns it when it should be applied now, else holds it back (null). */
    fun offer(value: T, nowMs: Long): T? {
        if (value == lastSent) { pending = null; return null }
        if (nowMs - lastSendMs >= intervalMs) return send(value, nowMs)
        pending = value
        return null
    }

    /** When the held-back value may go (null: nothing held back). */
    val dueAtMs: Long? get() = if (pending == null) null else lastSendMs + intervalMs

    fun due(nowMs: Long): T? {
        val p = pending ?: return null
        return if (nowMs - lastSendMs >= intervalMs) send(p, nowMs) else null
    }

    /** The finger lifted: the held-back value, whatever the time. */
    fun finish(nowMs: Long): T? = pending?.let { send(it, nowMs) }

    private fun send(value: T, nowMs: Long): T { lastSent = value; lastSendMs = nowMs; pending = null; return value }
}

/**
 * One finger's drag (root-coordinate pixels in, dp thresholds): BEGAN once the axis is decided, CHANGED after, ENDED when
 * the finger lifts; a second finger fails it (a pinch) or ends it. Also spots a two-finger tap.
 */
class FullScreenDragTracker(private val density: Float) {
    enum class Event { NONE, BEGAN, CHANGED, ENDED, TWO_FINGER_TAP }

    var axis: FullScreenGestureRules.Axis? = null; private set
    var startX = 0f; private set
    var startY = 0f; private set
    /** Movement since the finger came down, in dp (screen directions: right and down positive). */
    var dxDp = 0f; private set
    var dyDp = 0f; private set
    /** Pointer events with the drag's finger moving, and the longest gap between two (ms), for the end's log line. */
    var moves = 0; private set
    var maxGapMs = 0L; private set
    private var lastMoveMs = 0L
    val active get() = axis != null && !done
    private var id: Long? = null
    private var done = false
    private var refused = false
    private var maxFingers = 0
    private var firstDownMs = 0L
    private var multiMoved = false
    private var multiStart: Map<Long, Pair<Float, Float>> = emptyMap()

    /**
     * The fingers down after a pointer event (id → root position, px) at [nowMs]; [refusal] says whether the first finger
     * may start a drag there (null: it may).
     */
    fun update(down: Map<Long, Pair<Float, Float>>, nowMs: Long, refusal: (Float, Float) -> String?): Event {
        if (down.isEmpty()) {
            val wasActive = active
            val tap = maxFingers == 2 && !multiMoved && !refused && nowMs - firstDownMs <= FullScreenGestureRules.TWO_FINGER_TAP_MS
            reset()
            return when { wasActive -> Event.ENDED; tap -> Event.TWO_FINGER_TAP; else -> Event.NONE }
        }
        if (maxFingers == 0) {
            val first = down.entries.first()
            id = first.key; startX = first.value.first; startY = first.value.second; firstDownMs = nowMs
            dxDp = 0f; dyDp = 0f; moves = 0; maxGapMs = 0L; lastMoveMs = nowMs
            refused = refusal(startX, startY) != null
        }
        maxFingers = maxOf(maxFingers, down.size)
        if (down.size >= 2) {
            if (multiStart.isEmpty()) multiStart = down
            multiStart.forEach { (k, s) ->
                down[k]?.let { p -> if (hypot(p.first - s.first, p.second - s.second) / density >= FullScreenGestureRules.AXIS_LOCK_DP) multiMoved = true }
            }
            val wasActive = active
            done = true
            return if (wasActive) Event.ENDED else Event.NONE
        }
        if (done || refused || maxFingers > 1) return Event.NONE
        val p = down[id] ?: return Event.NONE
        dxDp = (p.first - startX) / density
        dyDp = (p.second - startY) / density
        moves += 1
        maxGapMs = maxOf(maxGapMs, nowMs - lastMoveMs)
        lastMoveMs = nowMs
        if (axis == null) {
            axis = FullScreenGestureRules.axis(dxDp, dyDp) ?: return Event.NONE
            return Event.BEGAN
        }
        return Event.CHANGED
    }

    /**
     * The drag's finger lifted at these root positions (px, released pointers of the same event): its lift position is
     * the final travel (the iPhone's device run saw 2 pt more between the last move and the lift on fast drags).
     */
    fun lift(released: Map<Long, Pair<Float, Float>>) {
        if (!active) return
        val p = released[id] ?: return
        dxDp = (p.first - startX) / density
        dyDp = (p.second - startY) / density
    }

    /**
     * The movement (dxDp, dyDp) is kept until the next finger comes down: the ENDED event's apply reads it. Zeroed here,
     * as it was, every lift sent the drag's start value back (fsdragfix 2026-12-30).
     */
    private fun reset() {
        axis = null; id = null; done = false; refused = false; maxFingers = 0; multiMoved = false; multiStart = emptyMap()
    }
}

/** The readout's text and when it goes (main thread). */
class FullScreenDragReadout {
    var text by mutableStateOf<String?>(null)
    /** A smaller line under the value: why the drag goes no further (the 1/15 s cap, the brightest/darkest end). */
    var note by mutableStateOf<String?>(null)
    var hideAtMs by mutableLongStateOf(0L)
}

/** The readout's translated texts (resolved in composition, used from the pointer handler). */
class FullScreenDragTexts(val ev: (String) -> String, val shutterIso: (String, Int) -> String, val noShutter: String, val auto: String,
                          val brightest: String = "", val darkest: String = "",
                          /** "photo 1 s · live view 1/15 s" (photo shutter, live shutter). */
                          val split: (String, String) -> String = { p, l -> "photo $p · live view $l" },
                          /** "Long exposure 8 × 1 s" (frames, each frame's shutter). */
                          val longExposure: (Int, String) -> String = { n, f -> "Long exposure $n × $f" })

@Composable
fun rememberFullScreenDragTexts(): FullScreenDragTexts {
    val context = LocalContext.current
    val no = stringResource(R.string.fs_drag_no_shutter)
    val auto = stringResource(R.string.hold_reset_exposure)
    val brightest = stringResource(R.string.fs_drag_brightest)
    val darkest = stringResource(R.string.fs_drag_darkest)
    return remember(context, no, auto, brightest, darkest) {
        FullScreenDragTexts(
            ev = { v -> context.getString(R.string.fs_drag_ev, v) },
            shutterIso = { sh, iso -> context.getString(R.string.fs_drag_shutter_iso, sh, iso) },
            noShutter = no, auto = auto, brightest = brightest, darkest = darkest,
            split = { p, l -> context.getString(R.string.slow_shutter_split_note, p, l) },
            longExposure = { n, f -> context.getString(R.string.slow_shutter_long_note, n, f) })
    }
}

/** The note under the readout for a shutter of [seconds] (slow shutter J3), with its English for the log; null: none. */
private fun slowShutterNote(seconds: Double, deviceMaxNs: Long, t: FullScreenDragTexts): Pair<String, String>? =
    when (val n = SlowShutterRules.dragNote(seconds, deviceMaxNs / 1e9)) {
        is SlowShutterRules.DragNote.None -> null
        is SlowShutterRules.DragNote.Split -> {
            val p = CameraMath.shutterText(FullScreenGestureRules.ns(n.photo)); val l = CameraMath.shutterText(FullScreenGestureRules.ns(n.live))
            t.split(p, l) to "photo $p · live view $l"
        }
        is SlowShutterRules.DragNote.LongExposure -> {
            val f = CameraMath.shutterText(FullScreenGestureRules.ns(n.frameDuration))
            t.longExposure(n.frames, f) to "Long exposure ${n.frames} × $f"
        }
    }

/** One drag's plan and start values, as on the iPhone's coordinator. */
private sealed class DragPlan {
    data class Bias(val startIndex: Int) : DragPlan()
    data class Iso(val start: Double, val seconds: Double) : DragPlan()
    data class Shutter(val stops: List<Double>, val startIndex: Int, val product: Double) : DragPlan()
    data class None(val why: String) : DragPlan()
}

private fun CameraController.applyDrag(out: CameraSettings) = updateSettings { cur ->
    cur.copy(exposureMode = out.exposureMode, evIndex = out.evIndex, iso = out.iso, exposureNs = out.exposureNs)
}

/**
 * Full-screen drags on the picture (the iPhone's FullScreenExposureGestures). Put after the pinch handler, before the
 * hold, tap and loupe drag: a started drag consumes the finger so none of those act.
 */
fun Modifier.fullScreenDrags(c: CameraController, enabled: () -> Boolean, ui: () -> CameraUiState,
                             readout: FullScreenDragReadout, texts: () -> FullScreenDragTexts): Modifier {
    var layout: LayoutCoordinates? = null
    return this.onGloballyPositioned { layout = it }.pointerInput(Unit) {
        val tracker = FullScreenDragTracker(density)
        var throttle = GestureThrottle<CameraSettings>(FullScreenGestureRules.MAX_SENDS_PER_SECOND)
        var plan: DragPlan = DragPlan.None("not started")
        var fromText = ""
        var lastText: String? = null
        var lastNote: String? = null
        var sends = 0
        fun send(out: CameraSettings) { sends += 1; c.applyDrag(out) }
        // The tracker forgets its axis once the finger is up; the end's log line needs it.
        var dragAxis = FullScreenGestureRules.Axis.VERTICAL

        fun apply(final: Boolean, nowMs: Long) {
            val u = ui()
            val caps = u.caps ?: return
            val s = u.settings
            val t = texts()
            var note: String? = null
            lastNote = null
            val next: CameraSettings = when (val p = plan) {
                is DragPlan.None -> return
                is DragPlan.Bias -> {
                    val i = FullScreenGestureRules.evIndex(p.startIndex, tracker.dyDp.toDouble(), caps.evStep, caps.evMin, caps.evMax)
                    val ev = FullScreenGestureRules.evText(i * caps.evStep.toDouble())
                    lastText = "EV $ev"
                    readout.text = t.ev(ev)
                    s.copy(evIndex = i)
                }
                is DragPlan.Iso -> {
                    val m = FullScreenGestureRules.manualBrightness(p.start, p.seconds,
                        FullScreenGestureRules.manualEvDelta(tracker.dyDp.toDouble()), caps.isoMin, caps.isoMax,
                        caps.exposureMinNs / 1e9, caps.exposureMaxNs / 1e9)
                    val ns = FullScreenGestureRules.ns(m.seconds).coerceIn(caps.exposureMinNs, maxOf(caps.exposureMaxNs, FullScreenGestureRules.ns(p.seconds)))
                    lastText = "${CameraMath.shutterText(ns)} ISO ${m.iso}"
                    readout.text = t.shutterIso(CameraMath.shutterText(ns), m.iso)
                    when (m.limit) {
                        "brightest" -> { note = t.brightest; lastNote = "brightest (the camera's longest shutter and highest ISO)" }
                        "darkest" -> { note = t.darkest; lastNote = "darkest" }
                        else -> slowShutterNote(ns / 1e9, caps.exposureMaxNs, t)?.let { (shown, english) -> note = shown; lastNote = english }
                    }
                    s.copy(exposureNs = ns, iso = m.iso)
                }
                is DragPlan.Shutter -> {
                    val i = FullScreenGestureRules.shutterIndex(p.startIndex, tracker.dxDp.toDouble(), p.stops.size)
                    val d = p.stops[i]
                    val iso = FullScreenGestureRules.isoFollowing(d, p.product, caps.isoMin, caps.isoMax)
                    val ns = FullScreenGestureRules.ns(d).coerceIn(caps.exposureMinNs,
                        FullScreenGestureRules.longestNs(caps.exposureMaxNs, s.shootMode == ShootMode.VIDEO))
                    lastText = "${CameraMath.shutterText(ns)} ISO $iso"
                    readout.text = t.shutterIso(CameraMath.shutterText(ns), iso)
                    slowShutterNote(ns / 1e9, caps.exposureMaxNs, t)?.let { (shown, english) -> note = shown; lastNote = english }
                    s.copy(exposureMode = ExposureMode.MANUAL, exposureNs = ns, iso = iso)
                }
            }
            readout.note = note
            readout.hideAtMs = Long.MAX_VALUE
            throttle.offer(next, nowMs)?.let { send(it) }
            if (final) throttle.finish(nowMs)?.let { send(it) }
        }

        fun begin(nowMs: Long) {
            val u = ui()
            val caps = u.caps
            val s = u.settings
            val axis = tracker.axis ?: FullScreenGestureRules.Axis.VERTICAL
            dragAxis = axis
            lastText = null
            lastNote = null
            sends = 0
            throttle = GestureThrottle(FullScreenGestureRules.MAX_SENDS_PER_SECOND)
            val manual = s.exposureMode == ExposureMode.MANUAL
            val liveNs = if (manual) s.exposureNs else (u.readout.exposureNs ?: s.exposureNs)
            val liveIso = if (manual) s.iso else (u.readout.iso ?: s.iso)
            plan = when {
                caps == null -> DragPlan.None("no camera yet")
                u.mounting -> DragPlan.None("mounting mode")
                axis == FullScreenGestureRules.Axis.VERTICAL -> when (FullScreenGestureRules.verticalPath(manual, s.isoAuto)) {
                    FullScreenGestureRules.VerticalPath.BIAS ->
                        if (caps.evMax > caps.evMin) DragPlan.Bias(s.evIndex) else DragPlan.None("this camera has no exposure compensation")
                    FullScreenGestureRules.VerticalPath.ISO -> DragPlan.Iso(s.iso.toDouble(), s.exposureNs / 1e9)
                }
                else -> when (FullScreenGestureRules.shutterPath(caps.manualExposure, shutterLimitAvailable = false)) {
                    FullScreenGestureRules.ShutterPath.MANUAL -> {
                        val stops = FullScreenGestureRules.dragStops(caps.exposureMinNs, caps.exposureMaxNs,
                            s.shootMode == ShootMode.VIDEO)
                        DragPlan.Shutter(stops, FullScreenGestureRules.nearestIndex(liveNs / 1e9, stops), liveNs / 1e9 * liveIso)
                    }
                    else -> DragPlan.None("this camera has no manual exposure")
                }
            }
            fromText = when (val p = plan) {
                is DragPlan.Bias -> "EV " + FullScreenGestureRules.evText(s.evIndex * (caps?.evStep ?: 0f).toDouble())
                is DragPlan.Iso -> "ISO ${s.iso} at ${CameraMath.shutterText(s.exposureNs)} (manual exposure)"
                is DragPlan.Shutter -> "${CameraMath.shutterText(liveNs)} ISO $liveIso" + if (manual) "" else " (auto)"
                is DragPlan.None -> p.why
            }
            DiagnosticsLog.info("touch.fs_drag_began", mapOf(
                "axis" to if (axis == FullScreenGestureRules.Axis.VERTICAL) "up/down" else "sideways",
                "sets" to when (val p = plan) {
                    is DragPlan.Bias -> "exposure compensation"
                    is DragPlan.Iso -> "ISO (manual exposure)"
                    is DragPlan.Shutter -> "shutter speed, ISO following"
                    is DragPlan.None -> "nothing: ${p.why}"
                },
                "x" to (tracker.startX / density).roundToInt(), "y" to (tracker.startY / density).roundToInt(), "phone" to "camera phone"))
            if (plan is DragPlan.None && axis == FullScreenGestureRules.Axis.HORIZONTAL && caps != null && !u.mounting) {
                readout.text = texts().noShutter
                readout.hideAtMs = Long.MAX_VALUE
            }
            apply(final = false, nowMs = nowMs)
        }

        awaitPointerEventScope {
            while (true) {
                // A held-back value goes in once its interval has passed, even while the finger rests.
                val wait = throttle.dueAtMs?.let { it - android.os.SystemClock.uptimeMillis() }
                val e = if (wait != null) withTimeoutOrNull(maxOf(1L, wait)) { awaitPointerEvent(PointerEventPass.Initial) }
                        else awaitPointerEvent(PointerEventPass.Initial)
                val now = android.os.SystemClock.uptimeMillis()
                if (e == null) {
                    throttle.due(now)?.let { send(it) }
                    continue
                }
                val coords = layout
                val down = if (coords != null && coords.isAttached && enabled()) e.changes.filter { it.pressed }.associate { ch ->
                    val r = coords.localToRoot(ch.position)
                    ch.id.value to (r.x to r.y)
                } else emptyMap()
                if (coords != null && coords.isAttached) {
                    tracker.lift(e.changes.filter { !it.pressed && it.previousPressed }.associate { ch ->
                        val r = coords.localToRoot(ch.position)
                        ch.id.value to (r.x to r.y)
                    })
                }
                val root = coords?.takeIf { it.isAttached }?.findRootCoordinates()
                val event = tracker.update(down, now) { x, y ->
                    if (root == null) "no layout yet"
                    else FullScreenGestureRules.startRefusal(x / density, y / density, root.size.width / density,
                        root.size.height / density, ui().settings.loupe)
                }
                when (event) {
                    FullScreenDragTracker.Event.BEGAN -> begin(now)
                    FullScreenDragTracker.Event.CHANGED -> apply(final = false, nowMs = now)
                    FullScreenDragTracker.Event.ENDED -> {
                        apply(final = true, nowMs = now)
                        val p = plan
                        DiagnosticsLog.info("touch.fs_drag_ended", mapOf(
                            "axis" to if (dragAxis == FullScreenGestureRules.Axis.HORIZONTAL) "sideways" else "up/down",
                            "from" to fromText, "to" to (if (p is DragPlan.None) null else lastText ?: "no change"),
                            "limit" to lastNote, "sent" to sends,
                            // The value at the lift comes from the finger's travel at the lift (kept through the end).
                            "travel_at_lift_dp" to "${tracker.dxDp.roundToInt()},${tracker.dyDp.roundToInt()}",
                            "moves" to tracker.moves, "max_gap_ms" to tracker.maxGapMs,
                            "nothing_set" to (p as? DragPlan.None)?.why, "phone" to "camera phone"))
                        plan = DragPlan.None("ended")
                        readout.hideAtMs = now + FullScreenGestureRules.READOUT_MS
                    }
                    FullScreenDragTracker.Event.TWO_FINGER_TAP -> {
                        val u = ui()
                        if (u.caps != null && !u.mounting) {
                            val s = u.settings
                            DiagnosticsLog.info("touch.fs_two_finger_tap", mapOf(
                                "was" to (if (s.exposureMode == ExposureMode.MANUAL) "manual ${CameraMath.shutterText(s.exposureNs)} ISO ${s.iso}" else "auto"),
                                "evIndex" to s.evIndex, "result" to "exposure back to automatic", "phone" to "camera phone"))
                            c.resetTab(ResetTab.EXPOSURE, "full-screen two-finger tap")
                            readout.text = texts().auto
                            readout.hideAtMs = now + FullScreenGestureRules.READOUT_MS
                        }
                    }
                    FullScreenDragTracker.Event.NONE -> {}
                }
                if (tracker.active || event == FullScreenDragTracker.Event.ENDED) e.changes.forEach { it.consume() }
            }
        }
    }
}

/** The readout (big, upper middle of the picture) and the one-time tip. Draw inside the picture's box. */
@Composable
fun FullScreenDragOverlay(readout: FullScreenDragReadout, enabled: Boolean, tipsOn: Boolean, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    var tip by remember { mutableStateOf(false) }
    LaunchedEffect(enabled, tipsOn) {
        if (!enabled || !tipsOn || FullScreenDragTip.shown(context)) return@LaunchedEffect
        delay(800)
        FullScreenDragTip.markShown(context)
        tip = true
        DiagnosticsLog.info("tip.fs_drag_shown", mapOf("phone" to "camera phone"))
        delay(FullScreenDragTip.SHOW_MS)
        if (tip) { tip = false; DiagnosticsLog.info("tip.fs_drag_closed", mapOf("how" to "gone after ${FullScreenDragTip.SHOW_MS / 1000} s")) }
    }
    LaunchedEffect(readout.hideAtMs) {
        val at = readout.hideAtMs
        if (at == Long.MAX_VALUE || at == 0L) return@LaunchedEffect
        val wait = at - android.os.SystemClock.uptimeMillis()
        if (wait > 0) delay(wait)
        readout.text = null
        readout.note = null
    }
    if (!enabled) return
    Column(modifier.padding(top = 56.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        if (tip) {
            Text("💡 " + stringResource(R.string.fs_drag_tip), color = th.onAction, fontSize = 12.sp, maxLines = 3,
                modifier = Modifier.padding(horizontal = 8.dp).background(th.action, RoundedCornerShape(8.dp))
                    .clickable { tip = false; DiagnosticsLog.info("tip.fs_drag_closed", mapOf("how" to "dismissed")) }
                    .padding(horizontal = 10.dp, vertical = 5.dp).testTag("fs-drag-tip"))
        }
        readout.text?.let {
            Text(it, color = th.text, fontSize = 28.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                modifier = Modifier.padding(top = 8.dp).background(th.chip, RoundedCornerShape(14.dp))
                    .padding(horizontal = 16.dp, vertical = 8.dp).testTag("fs-drag-readout"))
            readout.note?.let { n ->
                Text(n, color = th.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 2,
                    modifier = Modifier.padding(top = 4.dp, start = 16.dp, end = 16.dp).background(th.chip, RoundedCornerShape(8.dp))
                        .padding(horizontal = 10.dp, vertical = 4.dp).testTag("fs-drag-readout-note"))
            }
        }
    }
}

/** The one-time tip's memory (shared preferences, like the hold hints). */
object FullScreenDragTip {
    private const val PREFS = "fullScreenDrag"
    private const val KEY = "tipShown"
    const val SHOW_MS = 10_000L
    fun shown(c: Context) = c.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY, false)
    fun markShown(c: Context) = c.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY, true).apply()
}
