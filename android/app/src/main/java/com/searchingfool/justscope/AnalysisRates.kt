// File: android/app/src/main/java/com/searchingfool/justscope/AnalysisRates.kt
// Description: How often the live-picture analyses run, and the heat rule that slows them (research
//              RESEARCH-live-analysis-ring-focus-metering-motion.md, items 2 and 4). Picture movement (shake and drift)
//              is measured 10 times a second, as on the iPhone (it ran on every frame, up to 30 a second). When the
//              phone is hot (PowerManager thermal status SEVERE or worse) or forecast to get there within 10 s
//              (getThermalHeadroom above 0.85), movement and peaking are measured half as often, mirroring the
//              iPhone's halving of peaking and steadiness when warm; the histogram, blown areas and Haze's dark level
//              keep their rate. Headroom is read at most every 10 s (the platform's advice when it returns NaN).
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

    fun forHeat(warm: Boolean): Rates = if (warm) WARM else COOL

    /** True when an analysis last run at [lastMs] is due again at [nowMs] every [everyMs]. */
    fun due(nowMs: Long, lastMs: Long, everyMs: Long): Boolean = nowMs - lastMs >= everyMs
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
