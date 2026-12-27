// File: android/app/src/main/java/com/searchingfool/justscope/RemoteBattery.kt
// Description: The scope phone's battery on the browser remote (E5, Development plan "Later": battery levels on the
//              remote). The page shows one round percentage indicator labelled "Scope phone" (the computer's own
//              battery is not reliably available to a web page, so it is not shown). The state's existing "battery"
//              field carries it, read fresh from the system's battery broadcast each time the page asks (−1: unknown),
//              and the page shows a dash instead of the last percentage once its state is older than
//              STALE_AFTER_MS (the page asks every half second). Logged: each change of the reading, and a page that
//              comes back after a gap long enough for it to have shown the reading as unavailable.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebatteryandroid, E5)
// Created: 2026-12-27

package com.searchingfool.justscope

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager

object RemoteBattery {
    /** The page shows the reading as unavailable once its last state is this old (index.html BATT_STALE_MS). */
    const val STALE_AFTER_MS = 10_000L

    /** Percent from the battery broadcast's level and scale, −1 when unknown (as DeviceWarnings.onBattery). */
    fun percent(level: Int, scale: Int): Int =
        if (level < 0 || scale <= 0) -1 else (level * 100 / scale).coerceIn(0, 100)

    /** The current reading from the sticky battery broadcast, or [fallback] when the system gives none. */
    fun read(context: Context, fallback: Int): Int {
        val i = runCatching { context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED)) }.getOrNull()
            ?: return fallback
        val p = percent(i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1), i.getIntExtra(BatteryManager.EXTRA_SCALE, 100))
        return if (p >= 0) p else fallback
    }

    /** Seconds since the page's previous state request when the gap was long enough for the page to show the reading
     *  as unavailable; null otherwise (and for the first request). */
    fun gapSeconds(previousMs: Long?, nowMs: Long): Long? {
        if (previousMs == null) return null
        val gap = nowMs - previousMs
        return if (gap > STALE_AFTER_MS) gap / 1000 else null
    }

    /** Log fields for a reading: the value, or "unknown" with the reason the page shows a dash. */
    fun logFields(percent: Int, previous: Int?): Map<String, Any?> = mapOf(
        "percent" to (if (percent >= 0) percent else "unknown (page shows unavailable)"),
        "previous" to (previous?.let { if (it >= 0) it else "unknown" } ?: "none (first state)"),
    )
}
