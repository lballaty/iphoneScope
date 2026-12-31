// File: android/app/src/main/java/com/searchingfool/justscope/Bracketing.kt
// Description: Exposure bracketing (release plan J13, research R2; Design/Bracketing.md), the port of the iPhone's
//              DigiScope/Bracketing.swift with the same settings, order, rounding and log lines: a drive option of
//              Single (Shoot → More…): off, 3 or 5 photos per press, steps of 1/3, 2/3, 1 or 2 EV, around the exposure
//              the camera has now. Order as dedicated cameras take them: 0, −1, +1, −2, +2 steps.
//              Android takes a bracket as one burst of still requests at manual exposures computed from the auto
//              exposure the camera has just settled on (manualPlan: shutter × 2^offset at the same ISO, ISO making up
//              what the shutter cannot) when the camera has manual sensor control; without it, one photo per step with
//              the AE compensation set and the exposure allowed to settle (autoPlan, in compensation steps).
//              Every photo is saved as its own photo with bracketId, bracketIndex, bracketCount and bracketEV in its
//              setup record. Pure Kotlin, JVM-tested (BracketingTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/** Photos per press (0 = off, 3, 5) and the step in thirds of an EV (1, 2, 3, 6). */
data class BracketSettings(val shots: Int = 0, val stepThirds: Int = 3) {
    val isOn get() = shots >= 3
    val stepEV get() = stepThirds / 3.0

    fun clamped(): BracketSettings = BracketSettings(
        if (shots in SHOT_CHOICES) shots else if (shots >= 5) 5 else if (shots >= 3) 3 else 0,
        if (stepThirds in STEP_CHOICES) stepThirds else STEP_CHOICES.minBy { abs(it - stepThirds) })

    /** Offsets from the metered exposure in the order taken (EV): 0, −s, +s (, −2s, +2s). */
    val offsets: List<Double> get() {
        if (!isOn) return listOf(0.0)
        val s = stepEV
        return if (shots == 5) listOf(0.0, -s, s, -2 * s, 2 * s) else listOf(0.0, -s, s)
    }

    val summary: String get() = if (!isOn) "off"
        else "$shots photos, ${stepText(stepThirds)} steps (" + offsets.joinToString(", ") { Bracketing.evText(it) } + ")"

    companion object {
        val OFF = BracketSettings()
        val SHOT_CHOICES = listOf(0, 3, 5)
        val STEP_CHOICES = listOf(1, 2, 3, 6)
        const val SHOTS_KEY = "bracketShots"
        const val STEP_KEY = "bracketStepThirds"

        fun stepText(thirds: Int): String = when (thirds) {
            1 -> "⅓ EV"
            2 -> "⅔ EV"
            else -> if (thirds % 3 == 0) "${thirds / 3} EV" else String.format(Locale.US, "%.1f EV", thirds / 3.0)
        }
    }
}

object Bracketing {
    /** One photo of a bracket as asked of the camera. */
    data class Shot(
        val index: Int,
        val offsetEV: Double,
        /** Auto exposure: the bias for this photo (EV, absolute, within the camera's range). */
        val targetBias: Double? = null,
        /** Manual exposure: shutter time (s) and ISO. */
        val duration: Double? = null,
        val iso: Double? = null,
        val limited: Boolean = false,
    )

    fun autoPlan(s: BracketSettings, currentBias: Double, minBias: Double, maxBias: Double): List<Shot> =
        s.offsets.mapIndexed { i, off ->
            val want = currentBias + off
            val got = max(minBias, min(maxBias, want))
            Shot(i + 1, off, targetBias = got, limited = abs(got - want) > 0.01)
        }

    fun manualPlan(s: BracketSettings, duration: Double, iso: Double, minDuration: Double, maxDuration: Double,
                   minISO: Double, maxISO: Double): List<Shot> =
        s.offsets.mapIndexed { i, off ->
            val wantDuration = duration * 2.0.pow(off)
            val d = max(minDuration, min(maxDuration, wantDuration))
            val rest = wantDuration / d
            val q = max(minISO, min(maxISO, iso * rest))
            val reached = ln(d * q / (duration * iso)) / ln(2.0)
            Shot(i + 1, off, duration = d, iso = q, limited = abs(reached - off) > 0.02)
        }

    /** A short id shared by the photos of one bracket ("B" and 8 hex digits, as the iPhone's). */
    fun newId(): String = "B" + UUID.randomUUID().toString().replace("-", "").uppercase(Locale.US).take(8)

    /** "+1", "-0.7", "0": as in the caption, the record and the log (Swift's rounding: halves away from zero). */
    fun evText(ev: Double): String {
        val r = Math.round(abs(ev) * 10) / 10.0 * (if (ev < 0) -1 else 1)
        if (r == 0.0) return "0"
        val whole = r == kotlin.math.round(r)
        val s = if (whole) abs(r).toInt().toString() else String.format(Locale.US, "%.1f", abs(r))
        return if (r > 0) "+$s" else "-$s"
    }

    fun shotLine(id: String, shot: Shot, count: Int): String {
        var t = "bracket $id: photo ${shot.index} of $count at ${evText(shot.offsetEV)} EV"
        shot.targetBias?.let { t += String.format(Locale.US, ", camera bias %+.2f", it) }
        if (shot.duration != null && shot.iso != null) t += String.format(Locale.US, ", 1/%.0f s ISO %.0f", 1 / max(shot.duration, 1e-9), shot.iso)
        if (shot.limited) t += " (limited by the camera's range)"
        return "$t [BRACKET]"
    }

    /** The setup record's fields for one photo of a bracket (the iPhone's names and number form). */
    fun recordFields(id: String, shot: Shot, count: Int): Map<String, Any> = mapOf(
        "bracketId" to id, "bracketIndex" to shot.index, "bracketCount" to count, "bracketEV" to recordEV(shot.offsetEV))

    /** bracketEV as the iPhone writes it (SetupRecord.number of the offset to 2 decimals): "-0.67", "1", "0". */
    fun recordEV(ev: Double): String {
        val r = Math.round(ev * 100) / 100.0
        if (r == 0.0) return "0"
        var s = String.format(Locale.US, "%.2f", r)
        while (s.contains('.') && s.endsWith('0')) s = s.dropLast(1)
        return s.removeSuffix(".")
    }

    /** "Bracket 2 of 3, -1 EV": the caption part. */
    fun caption(shot: Shot, count: Int): String = "Bracket ${shot.index} of $count, ${evText(shot.offsetEV)} EV"
}
