// File: android/app/src/main/java/com/searchingfool/justscope/FocusHelper.kt
// Description: Scope focus helper for justScope Android (port of the iPhone app's FocusHelper.swift and the pure
//              parts of FocusHelperUI.swift, branch release/build6). It helps while the user turns the SCOPE's own
//              focus knob by hand: the phone's lens is held, and the loupe area's sharpness (FocusMeter) arrives
//              5 times a second. This turns those readings into what the user needs:
//              - a steady number: a median of the last 3 readings removes shimmer spikes (one frame the air made
//                sharp or soft), then an average (weight 0.5) smooths what is left;
//              - a "best" that must hold: a new best counts only once the smoothed value has stayed within 5 % of
//                it for 3 readings (about 0.6 s), so a lucky spike never sets a best the knob cannot get back to;
//              - a hint from the trend ("Sharper – keep turning", "Past best – turn back", "Getting worse – turn the
//                other way", "At best – stop here");
//              - a 0..1 level for the bar, the sound's pitch and the haptic (sharpness over the best so far).
//              A change of light of more than 15 % starts the comparison again, so a cloud is not read as focus.
//              Also here (pure logic only): the bar's geometry and the sound/haptic cue decisions, with the exact
//              pulse waveform the iPhone plays. Playing it (AudioTrack, Vibrator) is the integrator's job.
//              Pure Kotlin (no android.*), unit-tested on the JVM (FocusHelperTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** What the helper tells the user (texts exactly as on the iPhone). */
enum class FocusHint(val text: String) {
    STARTING("Turn the focus slowly"),
    SHARPER("Sharper – keep turning"),
    WORSE("Getting worse – turn the other way"),
    PAST_BEST("Past best – turn back"),
    AT_BEST("At best – stop here"),
}

/** What both phones show (and the phone in hand plays) while the helper is on. */
data class FocusHelperReading(
    /** Smoothed sharpness now. */
    val score: Double,
    /** The best that held (0 until one has). */
    val best: Double,
    /** Sharpness against the best so far, 0..1 (1 = at the best). Before a best has held: against the highest seen. */
    val level: Double,
    val hint: FocusHint,
    /** A star's size in pixels when the area's brightest thing is a star (smaller is sharper). */
    val starSize: Double? = null,
) {
    /** "Focus 42 · best 45 · star 3.1 px" (one decimal under 10). */
    val numbers: String
        get() {
            fun n(v: Double) = if (v < 10) String.format(Locale.US, "%.1f", v) else String.format(Locale.US, "%.0f", v)
            val parts = mutableListOf("Focus ${n(score)}")
            if (best > 0) parts.add("best ${n(best)}")
            starSize?.let { parts.add(String.format(Locale.US, "star %.1f px", it)) }
            return parts.joinToString(" · ")
        }
}

/**
 * The helper's state machine. Feed it one reading per FocusMeter measurement with [add]. Not thread-safe: use from
 * one thread.
 */
class FocusHelperTracker {
    companion object {
        /** Readings in the shimmer median. */
        const val MEDIAN_WINDOW = 3
        /** Weight of the newest median in the smoothed value (the number shown). */
        const val SMOOTHING = 0.5
        /** A change of light (cloud, haze) of more than this, relative, starts the best and the trend again. */
        const val LIGHT_CHANGE = 0.15
        /** A best counts once the smoothed value has stayed within HOLD_TOLERANCE of it for HOLD_READINGS readings. */
        const val HOLD_READINGS = 3
        const val HOLD_TOLERANCE = 0.05
        /** "At best": between these fractions of a best that held. */
        const val AT_BEST_LOW = 0.94
        const val AT_BEST_HIGH = 1.06
        /** Once the user returns to a measured peak, normal shimmer is allowed before the stop hint is replaced. */
        const val RETURN_LOW = 0.90
        const val RETURN_HIGH = 1.12
        /** Trend: a straight line through the logs of the last TREND_READINGS medians; counts only when its
         *  t value (slope over its standard error) is above TREND_T and the slope at least MIN_SLOPE a reading. */
        const val TREND_READINGS = 8
        const val TREND_T = 2.5
        const val MIN_SLOPE = 0.006
        /** The best that held has climbed this far above the first one: a falling trend then means past the best. */
        const val CLIMB_FRACTION = 1.15
        /** An initial decline can be clear even when shimmer masks the trend's slope. */
        const val WRONG_WAY_FRACTION = 0.85
    }

    private val raw = ArrayDeque<Double>()
    private val medians = ArrayDeque<Double>()
    var smoothed: Double? = null; private set
    var best = 0.0; private set
    private var highest = 0.0
    private var firstBest: Double? = null
    private var candidateValue = 0.0
    private var candidateHeld = 0          // 0 = no candidate
    private var risingReadings = 0
    private var steadyReadings = 0
    private var approachedBest = false
    private var passedBest = false
    var hint = FocusHint.STARTING; private set
    var readings = 0; private set
    /** The light the current best and trend belong to. */
    private var light: Double? = null
    /** Set when the last reading restarted the helper because the light changed (for the log): (from, to). */
    var restartedForLight: Pair<Double, Double>? = null; private set

    private fun clearAll() {
        raw.clear(); medians.clear(); smoothed = null; best = 0.0; highest = 0.0; firstBest = null
        candidateValue = 0.0; candidateHeld = 0; risingReadings = 0; steadyReadings = 0
        approachedBest = false; passedBest = false; hint = FocusHint.STARTING; light = null
    }

    /**
     * Adds one reading: [score] is FocusMeter's sharpness, [starSize] its star size if any, [brightness] the area's
     * mean brightness (any positive scale; only ratios are used). Returns what to show.
     */
    fun add(score: Double, starSize: Double? = null, brightness: Double? = null): FocusHelperReading {
        restartedForLight = null
        if (brightness != null && brightness > 0) {
            val l = light
            if (l != null && abs(brightness / l - 1) > LIGHT_CHANGE) {
                clearAll()                  // keeps the reading count, as on the iPhone
                restartedForLight = l to brightness
            }
            light = light?.let { it + 0.2 * (brightness - it) } ?: brightness
        }
        readings += 1
        raw.addLast(score)
        if (raw.size > MEDIAN_WINDOW) raw.removeFirst()
        val median = raw.sorted()[raw.size / 2]
        medians.addLast(median)
        if (medians.size > TREND_READINGS) medians.removeFirst()
        val s = smoothed?.let { it + SMOOTHING * (median - it) } ?: median
        smoothed = s
        highest = max(highest, s)

        // A best must hold: the smoothed value stays near a new high for HOLD_READINGS readings.
        if (s > best * (1 + HOLD_TOLERANCE) || best == 0.0) {
            if (candidateHeld > 0 && s >= candidateValue * (1 - HOLD_TOLERANCE)) {
                candidateValue = max(candidateValue, s); candidateHeld += 1
            } else {
                candidateValue = s; candidateHeld = 1
            }
            if (candidateHeld >= HOLD_READINGS) {
                best = candidateValue
                if (firstBest == null) firstBest = best
                candidateHeld = 0
            }
        } else {
            candidateHeld = 0
        }

        hint = nextHint(s)
        val reference = if (best > 0) best else highest
        val level = if (reference > 0) min(1.0, max(0.0, s / reference)) else 0.0
        return FocusHelperReading(s, best, level, hint, starSize)
    }

    /** Slope a reading of log(median) and its t value (slope over its standard error); null until enough readings. */
    private fun trend(): Pair<Double, Double>? {
        val n = medians.size
        if (n < TREND_READINGS || medians.any { it <= 0 }) return null
        val y = medians.map { ln(it) }
        val mx = (n - 1) / 2.0
        val my = y.sum() / n
        var sxx = 0.0; var sxy = 0.0
        for (i in 0 until n) { sxx += (i - mx) * (i - mx); sxy += (i - mx) * (y[i] - my) }
        val slope = sxy / sxx
        var rss = 0.0
        for (i in 0 until n) { val r = y[i] - (my + slope * (i - mx)); rss += r * r }
        val se = sqrt(rss / (n - 2) / sxx)
        val t = when {
            se > 0 -> slope / se
            slope == 0.0 -> 0.0
            slope > 0 -> Double.POSITIVE_INFINITY
            else -> Double.NEGATIVE_INFINITY
        }
        return slope to t
    }

    /** A direction hint survives inconclusive readings. Once the sweep passed a measured peak, a return to that
     *  peak takes precedence over small direction changes caused by shimmer. */
    private fun nextHint(s: Double): FocusHint {
        val t = trend()
        val rising = t?.let { it.first > MIN_SLOPE && it.second > TREND_T } ?: false
        val falling = t?.let { it.first < -MIN_SLOPE && it.second < -TREND_T } ?: false
        risingReadings = if (rising) risingReadings + 1 else 0
        steadyReadings = if (t != null && !rising && !falling) steadyReadings + 1 else 0
        if (risingReadings >= 3 && best >= (firstBest ?: best) * CLIMB_FRACTION) approachedBest = true
        if (passedBest && best > 0 && s >= best * RETURN_LOW && s <= best * RETURN_HIGH &&
            (hint == FocusHint.AT_BEST || rising)) {
            return FocusHint.AT_BEST
        }
        if (rising) return FocusHint.SHARPER
        val belowInitialBest = !approachedBest && best > 0 && medians.size == TREND_READINGS &&
            medians.takeLast(2).all { it < best * WRONG_WAY_FRACTION }
        if (falling || belowInitialBest) {
            if (approachedBest) passedBest = true
            return if (passedBest) FocusHint.PAST_BEST else FocusHint.WORSE
        }
        if (best > 0 && s >= best * AT_BEST_LOW && s <= best * AT_BEST_HIGH && steadyReadings >= TREND_READINGS) {
            return FocusHint.AT_BEST
        }
        return hint
    }

    /** Start again (the user asked, or the loupe area or zoom changed). */
    fun reset() {
        clearAll()
        readings = 0
        restartedForLight = null
    }
}

/** The bar below the photo: yellow fill and the best's mark, as fractions 0..1 of the bar's width. */
data class FocusBar(val fill: Double, val bestMark: Double?)

/** What the phone in hand plays for one reading. [toneHz] null = no tone. */
data class FocusCue(val toneHz: Double?, val click: Boolean, val haptic: Boolean)

/**
 * Pure parts of the iPhone's ScopeFocusStrip / ScopeFocusFeedbackPlayer: bar geometry, when to click and tap,
 * and the pulse waveform. One instance per helper session (it remembers the last hint).
 */
class FocusFeedback {
    companion object {
        /** Room above the held best so a new high is visible before it has held. */
        const val BAR_HEADROOM = 1.15
        const val TONE_BASE_HZ = 240.0
        const val TONE_SPAN_HZ = 720.0
        const val SAMPLE_RATE = 24_000
        const val PULSE_SECONDS = 0.16
        const val CLICK_HZ = 1_800.0
        const val CLICK_SECONDS = 0.032

        fun bar(r: FocusHelperReading): FocusBar {
            val reference = maxOf(r.score, r.best * BAR_HEADROOM, 0.001)
            return FocusBar(r.score / reference, if (r.best > 0) r.best / reference else null)
        }

        /** Pitch for a reading: 240 Hz at level 0 up to 960 Hz at the best. */
        fun toneHz(level: Double) = TONE_BASE_HZ + TONE_SPAN_HZ * level

        /** One 0.16 s pulse (mono float samples, 24 kHz by default), with a 1.8 kHz click at its start when [click]. */
        fun pulseSamples(frequency: Double, click: Boolean, sampleRate: Int = SAMPLE_RATE): FloatArray {
            val count = (sampleRate * PULSE_SECONDS).toInt()
            return FloatArray(count) { i ->
                val t = i.toDouble() / sampleRate
                val envelope = max(0.0, minOf(1.0, t / 0.012, (PULSE_SECONDS - t) / 0.02))
                val tick = if (click && t < CLICK_SECONDS) 0.18 * sin(2 * PI * CLICK_HZ * t) * (1 - t / CLICK_SECONDS) else 0.0
                (envelope * 0.12 * sin(2 * PI * frequency * t) + tick).toFloat()
            }
        }
    }

    private var lastHint: FocusHint? = null

    /**
     * Cue for a new reading. No reading, or both sound and haptic off: nothing (and the click memory is cleared, as
     * the iPhone's stop()). The click and the haptic tap come once, when the hint first becomes "At best".
     */
    fun update(reading: FocusHelperReading?, sound: Boolean, haptic: Boolean): FocusCue {
        if (reading == null || (!sound && !haptic)) {
            lastHint = null
            return FocusCue(null, click = false, haptic = false)
        }
        val atBest = reading.hint == FocusHint.AT_BEST && lastHint != FocusHint.AT_BEST
        lastHint = reading.hint
        return FocusCue(if (sound) toneHz(reading.level) else null, click = sound && atBest, haptic = haptic && atBest)
    }

    /** The helper was closed. */
    fun stop() { lastHint = null }
}
