// File: android/app/src/main/java/com/searchingfool/justscope/PinchGestures.kt
// Description: Pinch on the live picture, as on the iPhone (PinchMapping.swift, PinchGestures.swift; operator
//              2026-12-18: "zoom should work with pinch and unpinch of two fingers and focus should work with a pinch
//              and unpinch of three fingers"):
//              - PinchMapping: two fingers zoom (spread twice as wide = twice the zoom, 1× to the camera's maximum);
//                three or more focus (0.25 of the lens range per doubling of the spread; spreading = farther, towards
//                infinity); a pinch starts only once the spread changed by over 6 %.
//              - PinchTracker: reads the fingers (from every pointer event) the way the iPhone's SpreadRecognizer
//                does: a new finger count starts a new segment with a new baseline; lifting a finger while focusing
//                ends the pinch (never a stray zoom).
//              - PinchSession: start values, at most 30 changes a second (the last always goes out), focus ignored
//                while the scope focus assistant holds the lens or the camera has no manual focus, and one log line
//                per pinch ("touch.pinch": kind, from, to, phone; "touch.pinch_ignored" with why).
//              Android's lens scale: the "lens" here runs 0 (nearest) to 1 (infinity), the iPhone's lens position;
//              the camera's focus distance in diopters is (1 − lens)² × the nearest distance, the Focus slider's
//              square-root scale. All pure (JVM-tested in PinchMappingTest); CameraScreen feeds the pointers and
//              sends the same settings the sliders set. The browser remote has the same rules in index.html.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-screens)
// Created: 2026-12-25

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.sqrt

object PinchMapping {
    /** Lens travel (of its 0…1 range) per doubling (or halving) of the fingers' spread (iPhone 470a70e: 0.08 was too little). */
    const val LENS_PER_DOUBLING = 0.25
    /** The fingers must spread or close by this share before a pinch counts (a resting hand does nothing). */
    const val START_THRESHOLD = 0.06

    enum class Kind { ZOOM, FOCUS }

    /** Two fingers zoom; three (or more) focus. */
    fun kind(fingers: Int): Kind? = when {
        fingers == 2 -> Kind.ZOOM
        fingers >= 3 -> Kind.FOCUS
        else -> null
    }

    /** How far the fingers are spread: their mean distance from their centre. */
    fun spread(points: List<Pair<Float, Float>>): Double {
        if (points.size < 2) return 0.0
        val cx = points.sumOf { it.first.toDouble() } / points.size
        val cy = points.sumOf { it.second.toDouble() } / points.size
        return points.sumOf { hypot(it.first - cx, it.second - cy) } / points.size
    }

    /** The pinch has started once the spread changed by more than the threshold either way. */
    fun started(scale: Double) = abs(scale - 1) > START_THRESHOLD

    fun zoom(start: Double, scale: Double, maxZoom: Double, minZoom: Double = 1.0): Double {
        if (scale <= 0 || !scale.isFinite()) return start
        return (start * scale).coerceIn(minOf(minZoom, 1.0), maxOf(maxZoom, 1.0))
    }

    fun lens(start: Double, scale: Double): Double {
        if (scale <= 0 || !scale.isFinite()) return start
        return (start + ln(scale) / ln(2.0) * LENS_PER_DOUBLING).coerceIn(0.0, 1.0)
    }

    /** Lens (0 nearest … 1 infinity) from a focus distance in diopters (0 = infinity). */
    fun lensFromDiopters(diopters: Float, nearestDiopters: Float): Double =
        if (nearestDiopters <= 0f) 1.0 else 1 - sqrt((diopters / nearestDiopters).toDouble().coerceIn(0.0, 1.0))

    fun dioptersFromLens(lens: Double, nearestDiopters: Float): Float {
        val p = 1 - lens.coerceIn(0.0, 1.0)
        return (p * p * nearestDiopters).toFloat()
    }
}

/**
 * Reads two or more fingers: how many, and how far their spread changed since they were put down. Fed the fingers
 * down after each pointer event (id → position); [update] says what the pinch does now.
 */
class PinchTracker {
    /** What one pointer event did to the pinch. */
    enum class Event { NONE, BEGAN, CHANGED, ENDED }

    private var down: Map<Long, Pair<Float, Float>> = emptyMap()
    private var baseline = 0.0
    /** After a pinch ended: nothing more until every finger is up (a lifted finger never starts a zoom). */
    private var spent = false
    var kind: PinchMapping.Kind? = null; private set
    var scale = 1.0; private set
    /** True while a pinch is under way: the picture's other touches (tap, loupe drag) are then cancelled. */
    var active = false; private set
    /** Changes whenever the finger count changes the kind (the session then takes fresh start values). */
    var segment = 0; private set

    /** The fingers down after a pointer event (id → position on the screen). */
    fun update(now: Map<Long, Pair<Float, Float>>): Event {
        val added = now.keys - down.keys
        val lifted = down.keys - now.keys
        down = now
        if (now.isEmpty()) {
            val was = active
            reset()
            return if (was) Event.ENDED else Event.NONE
        }
        if (spent) return Event.NONE
        if (lifted.isNotEmpty()) {
            // Fingers come off one at a time: once focusing, losing a finger ends the pinch rather than turning the
            // last two into a zoom (iPhone 13, 2026-12-18 14:15:05).
            if ((kind == PinchMapping.Kind.FOCUS && now.size < 3) || now.size < 2) {
                val was = active
                active = false; kind = null; baseline = 0.0; scale = 1.0
                spent = was
                return if (was) Event.ENDED else Event.NONE
            }
            return restart()
        }
        if (added.isNotEmpty()) return if (now.size >= 2) restart() else Event.NONE
        if (now.size < 2 || baseline <= 1) return Event.NONE
        scale = PinchMapping.spread(now.values.toList()) / baseline
        if (active) return Event.CHANGED
        if (PinchMapping.started(scale)) { active = true; return Event.BEGAN }
        return Event.NONE
    }

    /** A new finger count: a new kind starts from a new baseline (a zoom under way ends first). */
    private fun restart(): Event {
        val newKind = PinchMapping.kind(down.size)
        if (newKind == kind && baseline != 0.0) return Event.NONE
        val was = active
        kind = newKind
        baseline = PinchMapping.spread(down.values.toList())
        scale = 1.0
        segment++
        active = false
        return if (was) Event.ENDED else Event.NONE
    }

    fun reset() {
        down = emptyMap(); baseline = 0.0; kind = null; scale = 1.0; active = false; spent = false
    }
}

/**
 * One pinch's start values, throttle and log line (the iPhone's Coordinator). [begin] when a pinch becomes active,
 * [apply] on each change (returns the value to set, or null), [finish] once it ends (returns the log details).
 */
class PinchSession(private val phone: String) {
    sealed class Out {
        data class Zoom(val value: Double) : Out()
        data class Lens(val value: Double) : Out()
    }

    var kind: PinchMapping.Kind? = null; private set
    var segment = -1; private set
    var ignored: String? = null; private set
    private var startZoom = 1.0
    private var maxZoom = 1.0
    /** No scope's ultra wide (below 1x); 1 otherwise. */
    private var minZoom = 1.0
    private var startLens = 0.5
    private var lastZoom: Double? = null
    private var lastLens: Double? = null
    private var lastSendMs = Long.MIN_VALUE / 2

    /**
     * A pinch of [kind] began. [ignoredWhy] (no camera, scope focus assistant, no manual focus) makes it do nothing,
     * and is logged when it ends.
     */
    fun begin(kind: PinchMapping.Kind, segment: Int, zoom: Double, maxZoom: Double, lens: Double, ignoredWhy: String?, minZoom: Double = 1.0) {
        this.kind = kind; this.segment = segment
        startZoom = zoom; this.maxZoom = maxZoom; this.minZoom = minZoom; startLens = lens
        lastZoom = null; lastLens = null; ignored = ignoredWhy
    }

    fun apply(scale: Double, nowMs: Long, final: Boolean): Out? {
        val k = kind ?: return null
        if (ignored != null) return null
        // At most 30 a second while moving; the last value always goes out.
        if (!final && nowMs - lastSendMs < 1000 / 30) return null
        return when (k) {
            PinchMapping.Kind.ZOOM -> {
                val v = PinchMapping.zoom(startZoom, scale, maxZoom, minZoom)
                if (abs(v - (lastZoom ?: startZoom)) < 0.005) null else { lastZoom = v; lastSendMs = nowMs; Out.Zoom(v) }
            }
            PinchMapping.Kind.FOCUS -> {
                val v = PinchMapping.lens(startLens, scale)
                // Steps finer than about one of the iPhone's 255 lens positions move nothing visible.
                if (abs(v - (lastLens ?: startLens)) < 1.0 / 510) null else { lastLens = v; lastSendMs = nowMs; Out.Lens(v) }
            }
        }
    }

    /** The pinch ended: the event and details to log (null when nothing happened). */
    fun finish(): Pair<String, Map<String, Any?>>? {
        val k = kind ?: return null
        kind = null; segment = -1
        val name = if (k == PinchMapping.Kind.ZOOM) "two-finger zoom" else "three-finger focus"
        ignored?.let { return "touch.pinch_ignored" to mapOf("kind" to name, "why" to it, "phone" to phone) }
        return when (k) {
            PinchMapping.Kind.ZOOM -> lastZoom?.let { "touch.pinch" to mapOf("kind" to name, "from" to "%.2f".format(java.util.Locale.US, startZoom),
                "to" to "%.2f".format(java.util.Locale.US, it), "phone" to phone) }
            PinchMapping.Kind.FOCUS -> lastLens?.let { "touch.pinch" to mapOf("kind" to name, "lensFrom" to "%.3f".format(java.util.Locale.US, startLens),
                "lensTo" to "%.3f".format(java.util.Locale.US, it), "phone" to phone) }
        }
    }
}

/**
 * A tap on the picture that comes from fingers lifting at the end of a pinch is not a tap (the iPhone's PinchTapGuard,
 * PinchMapping.swift, 2026-12-26: on the iPhone 13 such a tap 0.12 s after a pinch autofocused at the photo's edge and
 * locked the lens there). Every pointer event with two or more fingers down is noted; a tap within [WINDOW_MS] of it
 * is ignored and logged. Main thread only (the picture's pointer handlers).
 * Added 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2).
 */
class PinchTapGuard {
    private var lastMultiTouchMs = Long.MIN_VALUE / 2

    fun noteMultiTouch(nowMs: Long) { lastMultiTouchMs = nowMs }

    /** Why a tap at [nowMs] is ignored, or null when it is a real tap. */
    fun ignoreReason(nowMs: Long): String? {
        val since = nowMs - lastMultiTouchMs
        if (since < 0 || since >= WINDOW_MS) return null
        return String.format(java.util.Locale.US, "two or more fingers were on the screen %.2f s before (the end of a pinch)", since / 1000.0)
    }

    companion object {
        const val WINDOW_MS = 500L
    }
}
