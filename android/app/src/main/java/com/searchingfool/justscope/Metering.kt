// File: android/app/src/main/java/com/searchingfool/justscope/Metering.kt
// Description: The metering choice (release plan J12, research R1; Design/Metering.md), the port of the iPhone's
//              DigiScope/Metering.swift with the same modes, constants, rules and log lines: Whole picture,
//              Centre-weighted, Spot and Protect highlights, built on the eyepiece-ring metering (EyepieceRing.kt
//              RingWatch). The camera's own auto exposure meters the whole frame; every app-side mode measures the
//              chosen area's mean brightness in the twice-a-second grey copy the ring check already makes and adds
//              log2(frame mean / area mean) to the AE compensation.
//                - Whole picture: the image only (Scope: inside the eyepiece circle, the ring correction as before; No
//                  scope: the camera's own metering, no correction). The default.
//                - Centre-weighted: Gaussian weight around the picture's centre (the circle's in Scope), sigma 0.4 of
//                  the picture's radius (about two thirds of the weight in the middle 60 %).
//                - Spot: the camera meters the tap/focus point itself (CONTROL_AE_REGIONS, weight 1000) where the camera
//                  has an AE region; the app measures the spot (0.08 of the frame height) for the log. On a camera
//                  without AE regions (CONTROL_MAX_REGIONS_AE = 0) the app's own spot correction is used instead
//                  (Android only, PARITY.md).
//                - Protect highlights: the Whole picture correction, then 1/3 EV steps down while the blown share is
//                  over 0.5 %, back up after 3 s under 0.1 % (twice as long after an undone step up, up to 24 s), at
//                  most −3 EV.
//              Cost: one pass over the 120 px grey copy twice a second for Centre-weighted and Spot; Protect highlights
//              reuses FrameAnalyzer.stats' blown share. Nothing per frame. Pure Kotlin, JVM-tested (MeteringTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min

/** The metering choice; [raw] is stored and sent (the iPhone's MeteringMode raw values). */
enum class MeteringMode(val raw: String, val recordName: String) {
    WHOLE("whole", "Whole picture"),
    CENTRE("centre", "Centre-weighted"),
    SPOT("spot", "Spot"),
    HIGHLIGHTS("highlights", "Protect highlights");

    /** The camera meters the spot itself (AE region); the app adds no correction. */
    val usesCameraPoint get() = this == SPOT
    val needsBlownShare get() = this == HIGHLIGHTS
    val needsAreaMeasure get() = this == CENTRE || this == SPOT

    companion object {
        const val KEY = "metering"
        /** Unknown or missing (a newer build's value, older saves) reads as Whole picture, the default. */
        fun from(raw: Any?): MeteringMode = entries.firstOrNull { it.raw == raw } ?: WHOLE
    }
}

object Metering {
    /** The picture's area: centre as fractions of the frame, radius as a fraction of its height (null = whole frame). */
    data class Circle(val centreX: Double, val centreY: Double, val radius: Double)

    const val CENTRE_SIGMA = 0.4
    const val SPOT_RADIUS = 0.08
    const val MIN_CORRECTION = -3.0
    const val MAX_CORRECTION = 2.0

    data class Reading(val frameMean: Double, val areaMean: Double, val counted: Int)

    /** Share of a Gaussian's weight inside [r] (share of the radius): 1 − exp(−r² / 2σ²). */
    fun gaussianShare(r: Double, sigma: Double = CENTRE_SIGMA): Double = 1 - exp(-(r * r) / (2 * sigma * sigma))

    /**
     * The chosen area's brightness in a grey copy ([luma]: w × h, rows top first). [circle]: the eyepiece circle in this
     * frame, null = whole frame; [spotX], [spotY]: the spot's centre as fractions of the same frame.
     */
    fun measure(mode: MeteringMode, luma: ByteArray, w: Int, h: Int, circle: Circle?, spotX: Double = 0.5, spotY: Double = 0.5): Reading? {
        if (w <= 0 || h <= 0 || luma.size < w * h) return null
        val cx = (circle?.centreX ?: 0.5) * w; val cy = (circle?.centreY ?: 0.5) * h
        val radius = circle?.let { it.radius * h } ?: (min(w, h) / 2.0)
        val inside2 = circle?.let { val r = it.radius * h * 0.95; r * r }
        val sigma2 = (CENTRE_SIGMA * radius).let { it * it }
        val sx = spotX * w; val sy = spotY * h; val sr2 = (SPOT_RADIUS * h).let { it * it }
        var all = 0.0; var sum = 0.0; var weights = 0.0; var counted = 0
        for (y in 0 until h) {
            val dy = y + 0.5 - cy; val sdy = y + 0.5 - sy
            for (x in 0 until w) {
                val v = (luma[y * w + x].toInt() and 0xFF).toDouble()
                all += v
                val dx = x + 0.5 - cx
                val d2 = dx * dx + dy * dy
                val weight = when (mode) {
                    MeteringMode.WHOLE, MeteringMode.HIGHLIGHTS -> if (inside2 == null || d2 <= inside2) 1.0 else 0.0
                    MeteringMode.CENTRE -> if (inside2 != null && d2 > inside2) 0.0 else exp(-d2 / (2 * sigma2))
                    MeteringMode.SPOT -> { val sdx = x + 0.5 - sx; if (sdx * sdx + sdy * sdy <= sr2) 1.0 else 0.0 }
                }
                if (weight > 0) { sum += v * weight; weights += weight; counted++ }
            }
        }
        val frameMean = all / (w * h)
        return Reading(frameMean, if (weights > 0) sum / weights else frameMean, counted)
    }

    /** log2(frame mean / area mean), within MIN_CORRECTION..MAX_CORRECTION (EV; negative = darker). */
    fun correction(r: Reading): Double {
        if (r.areaMean <= 1 || r.frameMean <= 1) return 0.0
        return max(MIN_CORRECTION, min(MAX_CORRECTION, ln(r.frameMean / r.areaMean) / ln(2.0)))
    }
}

/** Protect highlights' loop, the iPhone's HighlightGuard (same constants and steps). */
class HighlightGuard {
    var bias = 0.0; private set
    var raiseAfter = BASE_RAISE_AFTER; private set
    private var lastStep = Double.NEGATIVE_INFINITY
    private var lastRaise = Double.NEGATIVE_INFINITY
    private var calmSince: Double? = null

    enum class Step { NONE, DOWN, UP }

    /** One reading: [blown] share (0..1) at [now] (seconds). */
    fun next(blown: Double, now: Double): Step {
        if (blown < LOW) { if (calmSince == null) calmSince = now } else calmSince = null
        if (now - lastStep < SETTLE) return Step.NONE
        if (blown > HIGH && bias > FLOOR + 1e-9) {
            if (now - lastRaise <= UNDO_WINDOW) raiseAfter = min(MAX_RAISE_AFTER, raiseAfter * 2)
            bias = max(FLOOR, bias - STEP)
            lastStep = now
            calmSince = null
            return Step.DOWN
        }
        val since = calmSince
        if (bias < -1e-9 && since != null && now - since >= raiseAfter) {
            bias = min(0.0, bias + STEP)
            if (abs(bias) < 1e-9) bias = 0.0
            lastStep = now; lastRaise = now; calmSince = now
            return Step.UP
        }
        return Step.NONE
    }

    fun reset() {
        bias = 0.0; raiseAfter = BASE_RAISE_AFTER; lastStep = Double.NEGATIVE_INFINITY
        lastRaise = Double.NEGATIVE_INFINITY; calmSince = null
    }

    companion object {
        const val HIGH = 0.005
        const val LOW = 0.001
        const val STEP = 1.0 / 3.0
        const val FLOOR = -3.0
        const val SETTLE = 1.0
        const val BASE_RAISE_AFTER = 3.0
        const val MAX_RAISE_AFTER = 24.0
        const val UNDO_WINDOW = 2.0
    }
}

/**
 * What the app adds to the person's EV for the chosen mode (the iPhone's MeteringWatch): the ring correction (Whole
 * picture, Protect highlights), the area correction (Centre-weighted; Spot only without AE regions), nothing (Spot with
 * an AE region), plus Protect highlights' guard. Auto exposure, not locked, only; changed only by ≥ 0.15 EV (or back to 0).
 * Used on the analysis thread.
 */
class MeteringWatch {
    var mode = MeteringMode.WHOLE; private set
    var bias = 0.0; private set
    val guardian = HighlightGuard()
    var areaCorrection = 0.0; private set
    /** Spot metered by the app (the camera has no AE region): the spot's correction is used, as Centre's. */
    var appSpot = false
    private var lastSpotLog = Double.NEGATIVE_INFINITY

    data class Outcome(val biasChanged: Boolean, val lines: List<String>)

    fun setMode(m: MeteringMode) {
        if (m == mode) return
        mode = m
        guardian.reset()
        areaCorrection = 0.0
    }

    fun update(ringBias: Double, area: Metering.Reading?, blown: Double?, autoExposure: Boolean, now: Double): Outcome {
        val lines = mutableListOf<String>()
        if (!autoExposure) {
            guardian.reset()
        } else when (mode) {
            MeteringMode.CENTRE -> if (area != null) areaCorrection = EyepieceRing.tenth(Metering.correction(area))
            MeteringMode.HIGHLIGHTS -> if (blown != null) {
                val step = guardian.next(blown, now)
                if (step != HighlightGuard.Step.NONE) lines += String.format(Locale.US,
                    "metering: protect highlights %s to %+.2f EV (blown %.2f%% of the picture; down over %.1f%%, up after %.0f s under %.1f%%) [METERING]",
                    if (step == HighlightGuard.Step.DOWN) "down" else "up", guardian.bias, blown * 100, HighlightGuard.HIGH * 100,
                    guardian.raiseAfter, HighlightGuard.LOW * 100)
            }
            MeteringMode.SPOT -> if (area != null) {
                if (appSpot) areaCorrection = EyepieceRing.tenth(Metering.correction(area))
                if (now - lastSpotLog >= 10) {
                    lastSpotLog = now
                    lines += if (appSpot) String.format(Locale.US,
                        "metering: spot %.0f of 255, whole frame %.0f (no AE region on this camera; app correction %+.1f EV) [METERING]",
                        area.areaMean, area.frameMean, areaCorrection)
                    else String.format(Locale.US,
                        "metering: spot %.0f of 255, whole frame %.0f (camera meters the point; app adds nothing) [METERING]",
                        area.areaMean, area.frameMean)
                }
            }
            MeteringMode.WHOLE -> {}
        }
        val wanted = if (autoExposure) wanted(mode, ringBias, areaCorrection, guardian.bias, appSpot) else 0.0
        var changed = false
        if (abs(wanted - bias) >= 0.15 || (wanted == 0.0 && bias != 0.0)) {
            val was = bias
            bias = wanted
            changed = true
            lines += String.format(Locale.US, "metering: %s correction %+.2f EV (was %+.2f; ring %+.1f, area %+.1f, highlights %+.2f) [METERING]",
                mode.recordName, wanted, was, ringBias, areaCorrection, guardian.bias)
        }
        return Outcome(changed, lines)
    }

    companion object {
        fun wanted(mode: MeteringMode, ringBias: Double, areaCorrection: Double, guardBias: Double, appSpot: Boolean = false): Double = when (mode) {
            MeteringMode.WHOLE -> ringBias
            MeteringMode.CENTRE -> areaCorrection
            MeteringMode.SPOT -> if (appSpot) areaCorrection else 0.0
            MeteringMode.HIGHLIGHTS -> max(Metering.MIN_CORRECTION, ringBias + guardBias)
        }
    }
}

/** The always-on log line of a metering change (METERING), the iPhone's words. */
object MeteringLog {
    fun changed(old: MeteringMode, new: MeteringMode, scopeMode: String, source: String, note: String): String =
        "metering: ${old.recordName} → ${new.recordName} in $scopeMode (asked by $source)${if (note.isEmpty()) "" else "; $note"} [METERING]"
}
