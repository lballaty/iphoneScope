// File: android/app/src/main/java/com/searchingfool/justscope/BatteryLog.kt
// Description: The phone's battery in the always-on log (operator 2026-12-30: on the 29 Dec outing only the remote
//              recorded the camera phone's battery, about 58 % an hour in the cold). One "device.battery" event at
//              start and whenever the level crosses a 5 % step, charging starts or stops, battery saver turns on or off
//              or the thermal status changes: percent, charging, powerSave, thermal (PowerManager status 0-6) and a
//              line "device: battery 75%, on battery; battery saver off, thermal none". LogAnomaly's battery-fast reads
//              it. The decision (shouldLog) is pure and JVM-tested (LogAnomalyTest); start() registers the system
//              broadcasts on the application context for the life of the process.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30

package com.searchingfool.justscope

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.PowerManager

object BatteryLog {
    data class State(val percent: Int, val charging: Boolean, val powerSave: Boolean, val thermal: Int)

    /** Log when there was nothing before, the 5 % step changed, or charging, battery saver or thermal changed. */
    fun shouldLog(last: State?, now: State): Boolean = last == null || last.percent / 5 != now.percent / 5 ||
        last.charging != now.charging || last.powerSave != now.powerSave || last.thermal != now.thermal

    fun thermalName(status: Int): String = when (status) {
        0 -> "none"; 1 -> "light"; 2 -> "moderate"; 3 -> "severe"; 4 -> "critical"; 5 -> "emergency"; 6 -> "shutdown"; else -> "unknown"
    }

    fun line(s: State): String = "device: battery ${s.percent}%, ${if (s.charging) "charging" else "on battery"}; " +
        "battery saver ${if (s.powerSave) "on" else "off"}, thermal ${thermalName(s.thermal)}"

    @Volatile private var last: State? = null
    @Volatile private var started = false

    fun start(context: Context) {
        if (started) return
        started = true
        val app = context.applicationContext
        val power = app.getSystemService(Context.POWER_SERVICE) as PowerManager
        var battery: Intent? = null
        fun check() {
            val b = battery ?: return
            val level = b.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
            val scale = b.getIntExtra(BatteryManager.EXTRA_SCALE, 100)
            if (level < 0 || scale <= 0) return
            val status = b.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
            val charging = status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL
            val now = State(level * 100 / scale, charging, power.isPowerSaveMode, runCatching { power.currentThermalStatus }.getOrDefault(-1))
            synchronized(this) {
                if (!shouldLog(last, now)) return
                last = now
            }
            DiagnosticsLog.info("device.battery", mapOf("percent" to now.percent, "charging" to now.charging,
                "powerSave" to now.powerSave, "thermal" to now.thermal, "line" to line(now)))
        }
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, intent: Intent) {
                if (intent.action == Intent.ACTION_BATTERY_CHANGED) battery = intent
                check()
            }
        }
        battery = app.registerReceiver(receiver, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        app.registerReceiver(receiver, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED))
        runCatching { power.addThermalStatusListener(app.mainExecutor) { check() } }
        check()
    }
}
