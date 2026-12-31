// File: android/app/src/main/java/com/searchingfool/justscope/FocusBracket.kt
// Description: Focus bracketing (build 13 E14; Design/Focus-Bracketing.md), the pure part, ported from the iPhone's
//              DigiScope/FocusBracket.swift: Single's Bracketing menu offers 3, 5 or 9 photos taken from near to far
//              around the focus now, each saved on its own with a shared id ("F" + 8 hex) and its lens position in the
//              setup record. Positions are in lens travel t in 0..1, 0 = nearest and 1 = farthest; Android maps them to
//              LENS_FOCUS_DISTANCE (diopters, 0 = infinity, minFocus = nearest): d = minFocus * (1 - t), t = 1 - d / minFocus.
//              Step: Scope 3/255 of the travel, No scope 10/255 (the iPhone's lens stops). Window centred on the current
//              t, slid back inside 0..1 when it would leave it, spread evenly over 0..1 when N steps do not fit at all.
//              A lens counts as at the asked position within 2 % of minFocus (0.02 of travel). Log lines as the iPhone's
//              ([FOCUS_BRACKET]). The capture itself is in CameraController.takeFocusBracket. Pure Kotlin, JVM-tested
//              (FocusBracketTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToLong

object FocusBracket {
    /** The iPhone's lens stops (the step is given in them on both phones). */
    const val LENS_POSITIONS = 255.0
    /** Android: the lens is where it was asked within this share of the travel (2 % of minFocus in diopters). */
    const val TOLERANCE = 0.02
    /** Wait at most this long for the lens to stop at a position (LENS_STATE STATIONARY) before the photo. */
    const val SETTLE_MS = 600L

    fun stepPositions(scope: Boolean): Double = if (scope) 3.0 else 10.0
    fun step(scope: Boolean): Double = stepPositions(scope) / LENS_POSITIONS

    /**
     * Lens positions near to far (ascending t), centred on [current] with [step] between them; a window that would leave
     * 0..1 slides back inside with the same step; when the N steps do not fit, spread evenly over 0..1. 3 decimals
     * (the iPhone's plan with grid = nil, which is Android's continuous diopter scale).
     */
    fun plan(shots: Int, current: Double, step: Double): List<Double> {
        val n = max(1, shots)
        val c = min(max(current, 0.0), 1.0)
        if (n == 1) return listOf(round3(c))
        val span = step * (n - 1)
        if (span >= 1) return (0 until n).map { round3(it.toDouble() / (n - 1)) }
        val low = min(max(c - span / 2, 0.0), 1 - span)
        return (0 until n).map { round3(low + it * step) }
    }

    fun round3(v: Double): Double = (v * 1000).roundToLong() / 1000.0

    /** Lens travel t (0 nearest .. 1 farthest) as LENS_FOCUS_DISTANCE diopters. */
    fun diopters(t: Double, minFocus: Float): Float = (minFocus * (1 - t.coerceIn(0.0, 1.0))).toFloat()

    /** LENS_FOCUS_DISTANCE diopters as lens travel t; 1 (infinity) on a fixed-focus camera. */
    fun travel(d: Float, minFocus: Float): Double =
        if (minFocus <= 0f) 1.0 else (1 - d.toDouble() / minFocus).coerceIn(0.0, 1.0)

    /** A short id shared by the photos of one focus bracket ("F" and 8 hex digits; exposure brackets use "B"). */
    fun newId(): String = "F" + UUID.randomUUID().toString().replace("-", "").uppercase(Locale.US).take(8)

    /** One photo as taken: asked and reached lens travel (reached null when the camera never said). */
    data class Taken(val index: Int, val asked: Double, val reached: Double?, val settleMs: Long = 0) {
        val reachedOK get() = reached?.let { abs(it - asked) <= TOLERANCE + 1e-9 } ?: false
    }

    /** Null when every photo's lens is where it was asked and they go near to far; else why not. */
    fun check(taken: List<Taken>): String? {
        if (taken.isEmpty()) return "no photo taken"
        taken.firstOrNull { !it.reachedOK }?.let { t ->
            return String.format(Locale.US, "photo %d: asked lens %.3f, reached %s", t.index, t.asked, t.reached?.let { String.format(Locale.US, "%.3f", it) } ?: "unknown")
        }
        val reached = taken.mapNotNull { it.reached }
        for (i in 1 until reached.size) if (reached[i] + 1e-9 < reached[i - 1] - TOLERANCE) {
            return String.format(Locale.US, "photo %d's lens %.3f is nearer than photo %d's %.3f", i + 1, reached[i], i, reached[i - 1])
        }
        return null
    }

    fun planLine(id: String, current: Double, step: Double, positions: List<Double>, camera: String, scope: Boolean): String =
        String.format(Locale.US, "focus bracket %s start: %d photos, lens now %.3f, step %.4f (%.0f of 255, %s), positions %s, camera %s [FOCUS_BRACKET]",
            id, positions.size, current, step, step * LENS_POSITIONS, if (scope) "Scope" else "No scope",
            positions.joinToString(" ") { String.format(Locale.US, "%.3f", it) }, camera)

    fun shotLine(id: String, t: Taken, count: Int): String =
        String.format(Locale.US, "focus bracket %s: photo %d of %d, lens asked %.3f, reached %s (%s) after %d ms [FOCUS_BRACKET]",
            id, t.index, count, t.asked, t.reached?.let { String.format(Locale.US, "%.3f", it) } ?: "unknown",
            if (t.reachedOK) "ok" else "NOT reached", t.settleMs)

    /** The verdict after the last photo: "lens positions as asked" or "NOT as asked (why)". */
    fun verdictLine(id: String, taken: List<Taken>): String {
        val why = check(taken)
        return "focus bracket $id: " + (if (why == null) "lens positions as asked" else "lens positions NOT as asked ($why)") + " [FOCUS_BRACKET]"
    }

    /** The setup record's fields of one photo (the iPhone's names): asked t and reached t to 3 decimals, step in travel. */
    fun recordFields(id: String, t: Taken, count: Int, step: Double): Map<String, Any> = buildMap {
        put("mode", "FocusBracket"); put("bracketId", id); put("bracketIndex", t.index); put("bracketCount", count)
        put("focusBracketLens", String.format(Locale.US, "%.3f", t.asked))
        t.reached?.let { put("lensPosition", String.format(Locale.US, "%.3f", it)) }
        put("focusBracketStep", String.format(Locale.US, "%.4f", step))
    }

    /** "justScope · Focus bracket 2 of 5, lens 0.612": the caption's start (the setup caption follows). */
    fun caption(index: Int, count: Int, asked: Double): String =
        String.format(Locale.US, "justScope · Focus bracket %d of %d, lens %.3f", index, count, asked)

    /** Why a camera cannot focus-bracket (null = it can): fixed focus, or no manual lens control (no MANUAL_SENSOR / AF off). */
    fun unsupportedReason(minFocus: Float, manualFocus: Boolean): String? = when {
        minFocus <= 0f -> "fixed-focus camera (LENS_INFO_MINIMUM_FOCUS_DISTANCE 0)"
        !manualFocus -> "no manual lens control (MANUAL_SENSOR or AF off unavailable)"
        else -> null
    }
}
