// File: android/app/src/main/java/com/searchingfool/justscope/AnalysisRates.kt
// Description: How often the live-picture analyses run, and the heat rule that slows them (research
//              RESEARCH-live-analysis-ring-focus-metering-motion.md, items 2 and 4). Picture movement (shake and drift)
//              is measured 10 times a second, as on the iPhone (it ran on every frame, up to 30 a second). When the
//              phone is hot (PowerManager thermal status SEVERE or worse) or forecast to get there within 10 s
//              (getThermalHeadroom above 0.85), movement and peaking are measured half as often, mirroring the
//              iPhone's halving of peaking and steadiness when warm; the histogram, blown areas and Haze's dark level
//              keep their rate. Headroom is read at most every 10 s (the platform's advice when it returns NaN).
//              Back to cool only at MODERATE or lower with the forecast at 0.75 or below, and a state is held 20 s at
//              least (review 2026-12-27: no flapping). Each camera session has its own buffer and token (no sharing
//              between an old and a new analysis thread across a pause and reopen).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, androidanalysis)
// Created: 2026-12-27

package com.searchingfool.justscope

object AnalysisRates {
    /** Picture movement (motion grid + shift): 10 a second, the iPhone's rate. */
    const val MOTION_MS = 100L
    /** Histogram, blown areas, overview: ~6 a second (unchanged). */
    const val STATS_MS = 160L
    /** Peaking: ~6 a second while cool. */
    const val PEAKING_MS = 160L
    /** getThermalHeadroom above this (1.0 = SEVERE) counts as warm before the status says so. */
    const val HEADROOM_WARM = 0.85f
    /** How often the heat is read (status and headroom). */
    const val HEAT_CHECK_MS = 10_000L
    /** PowerManager.THERMAL_STATUS_SEVERE (kept as a number so this file is testable without Android). */
    const val THERMAL_SEVERE = 3

    data class Rates(val motionMs: Long, val statsMs: Long, val peakingMs: Long, val warm: Boolean) {
        /** For the log line. */
        val summary get() = "movement every $motionMs ms, peaking every $peakingMs ms, histogram every $statsMs ms" +
            if (warm) " (phone warm: halved)" else ""
    }

    val COOL = Rates(MOTION_MS, STATS_MS, PEAKING_MS, warm = false)
    val WARM = Rates(MOTION_MS * 2, STATS_MS, PEAKING_MS * 2, warm = true)

    /** Warm when the status is SEVERE or worse, or the 10 s forecast is above [HEADROOM_WARM]; NaN headroom is ignored. */
    fun isWarm(thermalStatus: Int, headroom: Float?): Boolean =
        thermalStatus >= THERMAL_SEVERE || (headroom != null && !headroom.isNaN() && headroom > HEADROOM_WARM)

    /** Back to cool only below this forecast (and the status below SEVERE): the gap stops the rates flapping. */
    const val HEADROOM_COOL = 0.75f
    /** PowerManager.THERMAL_STATUS_MODERATE: the status must fall below SEVERE to this or lower to count as cool. */
    const val THERMAL_MODERATE = 2
    /** A heat state is held at least this long before it may change back (two heat checks). */
    const val MIN_HOLD_MS = 20_000L

    /** Cool again: status MODERATE or lower and the forecast at or below [HEADROOM_COOL] (NaN counts as cool). */
    fun isCool(thermalStatus: Int, headroom: Float?): Boolean =
        thermalStatus <= THERMAL_MODERATE && (headroom == null || headroom.isNaN() || headroom <= HEADROOM_COOL)

    /**
     * Two-level heat rule with a minimum hold (review 2026-12-27: one threshold flapped near the boundary): goes warm
     * at SEVERE or forecast > [HEADROOM_WARM], back to cool only at MODERATE-or-lower and forecast <= [HEADROOM_COOL],
     * and never changes within [MIN_HOLD_MS] of the last change. Analysis thread only.
     */
    class HeatState {
        var warm = false
            private set
        private var changedMs = Long.MIN_VALUE / 2

        /** Feeds one heat reading; returns true when the state changed. */
        fun update(nowMs: Long, thermalStatus: Int, headroom: Float?): Boolean {
            if (nowMs - changedMs < MIN_HOLD_MS) return false
            val next = if (warm) !isCool(thermalStatus, headroom) else isWarm(thermalStatus, headroom)
            if (next == warm) return false
            warm = next; changedMs = nowMs
            return true
        }
    }

    fun forHeat(warm: Boolean): Rates = if (warm) WARM else COOL

    /** True when an analysis last run at [lastMs] is due again at [nowMs] every [everyMs]. */
    fun due(nowMs: Long, lastMs: Long, everyMs: Long): Boolean = nowMs - lastMs >= everyMs
}

/**
 * One camera session's analysis (review 2026-12-27): each session gets its own brightness buffer and a token. A pause and
 * reopen starts a new analysis thread while the old one may still be finishing a frame (quitSafely does not wait), so
 * the old reader checks [isCurrent] before touching the controller's shared analysis state and never shares a buffer.
 */
class AnalysisSessions {
    @Volatile var current = 0
        private set

    class Session(val token: Int) { val luma = LumaBuffer() }

    /** A new session; any older one stops being current. */
    @Synchronized fun begin(): Session { current += 1; return Session(current) }
    /** The camera closed: no session is current. */
    @Synchronized fun end() { current += 1 }
    fun isCurrent(s: Session): Boolean = s.token == current
}

/** A reused buffer for the frame's brightness plane: grows when the frame size changes, never per frame. */
class LumaBuffer {
    var bytes: ByteArray = ByteArray(0)
        private set
    /** Times the buffer had to be (re)allocated; logged on change, tested. */
    var allocations = 0
        private set

    /** Copies [n] bytes from [fill] into the reused array, reallocating only when [n] differs from the last size. */
    fun fill(n: Int, fill: (ByteArray) -> Unit): ByteArray {
        if (bytes.size != n) { bytes = ByteArray(n); allocations++ }
        fill(bytes)
        return bytes
    }
}
