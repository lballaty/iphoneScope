// File: android/app/src/main/java/com/searchingfool/justscope/PictureNotes.kt
// Description: The live-picture checks behind the camera screen's notes (counterpart of the iPhone app's
//              PictureChecks.swift and CameraPictureChecks.swift), with the iPhone's thresholds:
//              - DarkPictureWatch: mean brightness below 0.06 (0..1) for 2 s is "very dark"; above 0.10 for 1 s
//                clears it. darkCause names the settings that explain it (EV, manual exposure, exposure locked);
//                a dark scene at auto exposure and EV 0 is logged, not shown.
//              - FrameRateWatch: live frames counted per second; below 5 fps for 2 s is "slow".
//              - LongShutter: a shutter of 1/4 s or longer makes the live picture update slowly.
//              - MeterWatch: manual exposure far below what the picture needs: more than 3 stops for 2 s warns,
//                back above −2 stops clears. Android's camera reports no meter reading in manual exposure (the
//                iPhone uses exposureTargetOffset), so the offset is ESTIMATED from the live picture's brightness
//                against mid-grey (18 % linear), and the note says it is an estimate.
//              - meanLuma: the average of a 16 x 12 grid of the live frame's Y plane (full range).
//              Pure Kotlin, unit-tested; CameraController feeds it from the analysis thread and logs every change.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-integration)
// Created: 2026-12-25

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.roundToInt

object PictureChecks {
    /** Average of a [columns] x [rows] grid of 8-bit samples of the Y plane (0..1); null for an empty picture. */
    fun meanLuma(y: ByteArray, width: Int, height: Int, rowStride: Int, columns: Int = 16, rows: Int = 12): Double? {
        if (width <= 0 || height <= 0) return null
        var total = 0L
        for (r in 0 until rows) {
            val yy = (r * 2 + 1) * height / (rows * 2)
            for (c in 0 until columns) {
                val x = (c * 2 + 1) * width / (columns * 2)
                val i = yy * rowStride + x
                if (i >= y.size) return null
                total += y[i].toInt() and 255
            }
        }
        return (total.toDouble() / (columns * rows) / 255).coerceIn(0.0, 1.0)
    }

    /** The settings that explain a very dark picture, in English for the log ("EV −3.0, exposure locked"). */
    fun darkCause(evStops: Float, exposureLocked: Boolean, manual: Boolean, shutterNs: Long, iso: Int): List<String> = buildList {
        if (evStops <= -0.5f) add(String.format(java.util.Locale.US, "EV −%.1f", abs(evStops)))
        if (manual) add("manual ${CameraMath.shutterText(shutterNs)} ISO $iso")
        else if (exposureLocked) add("exposure locked")
    }

    /**
     * Estimated stops between the picture and a normal exposure (negative = darker), from its mean brightness
     * [mean] (sRGB-encoded, 0..1) against mid-grey (18 % linear). Clipped pictures read at most ±8 stops.
     */
    fun estimatedOffsetStops(mean: Double): Double {
        val lin = LinearLight.toLinear(mean.coerceIn(0.0, 1.0)).coerceAtLeast(0.18 / 256)
        return (ln(lin / 0.18) / ln(2.0)).coerceIn(-8.0, 8.0)
    }
}

/** Very dark live picture, with hysteresis (iPhone DarkPictureWatch). Times in seconds. */
class DarkPictureWatch {
    companion object {
        const val DARK_BELOW = 0.06
        const val CLEAR_ABOVE = 0.10
        const val DARK_FOR = 2.0
        const val CLEAR_FOR = 1.0
    }
    var isDark = false; private set
    private var since: Double? = null

    /** Feeds one measurement; returns the new state when it changes. */
    fun update(mean: Double, t: Double): Boolean? {
        val leaning = if (isDark) mean > CLEAR_ABOVE else mean < DARK_BELOW
        if (!leaning) { since = null; return null }
        val start = since ?: t
        since = start
        if (t - start < (if (isDark) CLEAR_FOR else DARK_FOR)) return null
        isDark = !isDark
        since = null
        return isDark
    }
}

/** Live picture frame rate, counted per second (iPhone FrameRateWatch). Times in seconds. */
class FrameRateWatch {
    companion object {
        const val SLOW_BELOW = 5.0
        const val SLOW_FOR = 2
    }
    var isSlow = false; private set
    var lastRate = 0.0; private set
    private var windowStart: Double? = null
    private var frames = 0
    private var slowSeconds = 0

    /** Counts one frame; once a second returns (rate, new slow state when it changed, else null). */
    fun frame(t: Double): Pair<Double, Boolean?>? {
        val start = windowStart ?: run { windowStart = t; frames = 0; return null }
        frames++
        val elapsed = t - start
        if (elapsed < 1) return null
        val rate = frames / elapsed
        lastRate = rate
        windowStart = t
        frames = 0
        val slow = rate < SLOW_BELOW
        slowSeconds = if (slow) slowSeconds + elapsed.toInt() else 0
        var changed: Boolean? = null
        if (slow && !isSlow && slowSeconds >= SLOW_FOR) { isSlow = true; changed = true }
        else if (!slow && isSlow) { isSlow = false; changed = false }
        return Pair(rate, changed)
    }
}

object LongShutter {
    const val THRESHOLD_NS = 250_000_000L
    fun isLong(ns: Long) = ns >= THRESHOLD_NS - 100_000L
}

/**
 * Manual exposure far below what the picture needs (iPhone MeterWatch, on an estimated offset): more than 3 stops
 * below for 2 s warns; above −2 stops, or auto exposure, clears.
 */
class MeterWatch {
    companion object {
        const val FAR_BELOW = 3.0
        const val CLEAR_ABOVE = 2.0
        const val WARN_AFTER = 2.0
    }
    var farSince: Double? = null; private set
    var warnStops: Int? = null; private set

    data class Change(val started: Boolean = false, val warnStops: Int? = null, val cleared: Boolean = false)

    /** Twice a second: [manual] exposure, [offset] the estimated stops (negative = darker). */
    fun update(manual: Boolean, offset: Double, t: Double): Change {
        if (manual && offset.isFinite() && offset < -FAR_BELOW) {
            val started = farSince == null
            if (started) farSince = t
            val since = farSince!!
            val stops = if (t - since >= WARN_AFTER) (-offset).roundToInt() else null
            if (stops != null) warnStops = stops
            return Change(started = started, warnStops = stops)
        }
        if (!manual || !offset.isFinite() || offset > -CLEAR_ABOVE) {
            val cleared = farSince != null
            farSince = null; warnStops = null
            return Change(cleared = cleared)
        }
        return Change()
    }
}

/** What the camera screen shows as notes over the picture (null = nothing). */
data class PictureNoteState(
    /** Very dark and a setting explains it: the settings, in the order of PictureChecks.darkCause. */
    val darkCause: DarkCause? = null,
    /** The shutter is 1/4 s or longer (its time in ns). */
    val longShutterNs: Long? = null,
    /** The live picture is slow (frames a second), when not explained by a long shutter. */
    val slowFps: Int? = null,
    /** Manual exposure about this many stops darker than the picture needs (estimated). */
    val meterStops: Int? = null,
) {
    data class DarkCause(val evStops: Float?, val manualShutterNs: Long?, val manualIso: Int?, val locked: Boolean)
    val isEmpty get() = darkCause == null && longShutterNs == null && slowFps == null && meterStops == null
}
