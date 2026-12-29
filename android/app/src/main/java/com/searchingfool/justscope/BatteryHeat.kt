// File: android/app/src/main/java/com/searchingfool/justscope/BatteryHeat.kt
// Description: The battery package's heat rule on build 11 (feat/b11battery). On build 12 the package reads its "warm"
//              state from AnalysisRates.HeatState (feat/androidanalysis), which build 11 does not have; this is the same
//              two-level rule with a minimum hold, carried over on its own so the battery levers (browser stream at most
//              6/s and the 30 s cool-down between Lucky or long-stack runs) follow the heat without bringing build 12's
//              analysis-rate changes. Warm at PowerManager THERMAL_STATUS_SEVERE or a 10 s headroom forecast above 0.85;
//              cool again only at MODERATE or lower with the forecast at 0.75 or below; a state is held at least 20 s.
//              Read every 10 s on the analysis thread (the platform's advice for getThermalHeadroom). JVM-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, b11battery)
// Created: 2026-12-29

package com.searchingfool.justscope

object BatteryHeat {
    /** How often the heat is read (status and headroom). */
    const val CHECK_MS = 10_000L
    /** getThermalHeadroom above this (1.0 = SEVERE) counts as warm before the status says so. */
    const val HEADROOM_WARM = 0.85f
    /** Back to cool only at or below this forecast. */
    const val HEADROOM_COOL = 0.75f
    /** PowerManager.THERMAL_STATUS_SEVERE and _MODERATE, as numbers so this file is testable without Android. */
    const val THERMAL_SEVERE = 3
    const val THERMAL_MODERATE = 2
    /** A heat state is held at least this long before it may change back (two heat checks). */
    const val MIN_HOLD_MS = 20_000L

    fun isWarm(thermalStatus: Int, headroom: Float?): Boolean =
        thermalStatus >= THERMAL_SEVERE || (headroom != null && !headroom.isNaN() && headroom > HEADROOM_WARM)

    fun isCool(thermalStatus: Int, headroom: Float?): Boolean =
        thermalStatus <= THERMAL_MODERATE && (headroom == null || headroom.isNaN() || headroom <= HEADROOM_COOL)

    /** Two-level heat rule with a minimum hold (no flapping near the boundary). Analysis thread only. */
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
}
