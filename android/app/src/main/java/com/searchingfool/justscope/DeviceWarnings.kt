// File: android/app/src/main/java/com/searchingfool/justscope/DeviceWarnings.kt
// Description: Phone warnings shown at the top left of the picture (counterpart of the iPhone app's
//              DeviceWarnings.swift), with the same thresholds:
//              - heat: amber when Android reports the phone hot (moderate), red when severe or worse; while hot
//                the live picture shows Original (the Enhanced view heats the phone most);
//              - battery: amber below 30 %, red below 10 %, not while charging;
//              - storage: amber below 2 GB free, red below 500 MB; checked every minute.
//              The level rules are pure functions (unit-tested); DeviceWarnings watches the phone and publishes
//              the current list. Every change of level is logged.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and Sharpest from before the press (J11, PreRoll.kt)

package com.searchingfool.justscope

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

enum class WarnLevel { NONE, AMBER, RED }
enum class WarnKind { HEAT, BATTERY, STORAGE }

data class PhoneWarning(val kind: WarnKind, val level: WarnLevel, val value: Long)

object WarningRules {
    fun battery(percent: Int, charging: Boolean): WarnLevel = when {
        charging || percent < 0 -> WarnLevel.NONE
        percent < 10 -> WarnLevel.RED
        percent < 30 -> WarnLevel.AMBER
        else -> WarnLevel.NONE
    }

    fun storage(freeBytes: Long): WarnLevel = when {
        freeBytes < 500L * 1000 * 1000 -> WarnLevel.RED
        freeBytes < 2L * 1000 * 1000 * 1000 -> WarnLevel.AMBER
        else -> WarnLevel.NONE
    }

    /** PowerManager thermal status: MODERATE (2) = hot, SEVERE (3) and above = too hot. */
    fun heat(status: Int): WarnLevel = when {
        status >= PowerManager.THERMAL_STATUS_SEVERE -> WarnLevel.RED
        status >= PowerManager.THERMAL_STATUS_MODERATE -> WarnLevel.AMBER
        else -> WarnLevel.NONE
    }
}

class DeviceWarnings(private val context: Context) {
    private val _warnings = MutableStateFlow<List<PhoneWarning>>(emptyList())
    val warnings: StateFlow<List<PhoneWarning>> = _warnings
    private val main = Handler(Looper.getMainLooper())
    private val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
    private var battery = PhoneWarning(WarnKind.BATTERY, WarnLevel.NONE, -1)
    private var heat = PhoneWarning(WarnKind.HEAT, WarnLevel.NONE, 0)
    private var storage = PhoneWarning(WarnKind.STORAGE, WarnLevel.NONE, -1)
    private var running = false

    private val batteryReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) = onBattery(i)
    }
    private val thermalListener = PowerManager.OnThermalStatusChangedListener { s -> onHeat(s) }
    /** Android's Battery saver switching (battery package: it switches the field power saver on). */
    private val powerSaveReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) { onSystemPowerSave?.invoke(power.isPowerSaveMode) }
    }

    /** Called with Android's Battery saver state at start and on every change (field power saver). */
    @Volatile var onSystemPowerSave: ((Boolean) -> Unit)? = null
    private val storageTick = object : Runnable {
        override fun run() { checkStorage(); if (running) main.postDelayed(this, 60_000) }
    }

    fun start() {
        if (running) return
        running = true
        context.registerReceiver(batteryReceiver, IntentFilter(Intent.ACTION_BATTERY_CHANGED))?.let { onBattery(it) }
        power.addThermalStatusListener(context.mainExecutor, thermalListener)
        onHeat(power.currentThermalStatus)
        context.registerReceiver(powerSaveReceiver, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED))
        onSystemPowerSave?.invoke(power.isPowerSaveMode)
        main.post(storageTick)
    }

    fun stop() {
        if (!running) return
        running = false
        runCatching { context.unregisterReceiver(batteryReceiver) }
        runCatching { context.unregisterReceiver(powerSaveReceiver) }
        power.removeThermalStatusListener(thermalListener)
        main.removeCallbacks(storageTick)
    }

    /** Also called before a long task (video, stack, Repeat) so the check is current. */
    fun checkStorage() {
        val free = runCatching { StatFs(context.filesDir.absolutePath).availableBytes }.getOrDefault(-1L)
        update(PhoneWarning(WarnKind.STORAGE, if (free < 0) WarnLevel.NONE else WarningRules.storage(free), free))
    }

    private fun onBattery(i: Intent) {
        val level = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = i.getIntExtra(BatteryManager.EXTRA_SCALE, 100)
        val pct = if (level < 0 || scale <= 0) -1 else level * 100 / scale
        val status = i.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
        val charging = status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL
        this.charging = charging
        update(PhoneWarning(WarnKind.BATTERY, WarningRules.battery(pct, charging), pct.toLong()))
        // The field power saver's "Auto power saver at" (as the iPhone's DeviceWarningMonitor.onUnpluggedBattery).
        onUnpluggedBattery?.invoke(if (pct >= 0 && !charging) pct else null)
    }

    /** Called with the battery percentage while unplugged, null while charging or unknown (field power saver). */
    @Volatile var onUnpluggedBattery: ((Int?) -> Unit)? = null

    private fun onHeat(status: Int) = update(PhoneWarning(WarnKind.HEAT, WarningRules.heat(status), status.toLong()))

    private fun update(w: PhoneWarning) {
        val old = when (w.kind) { WarnKind.BATTERY -> battery; WarnKind.HEAT -> heat; WarnKind.STORAGE -> storage }
        when (w.kind) { WarnKind.BATTERY -> battery = w; WarnKind.HEAT -> heat = w; WarnKind.STORAGE -> storage = w }
        if (old.level != w.level) DiagnosticsLog.info("warning.change", mapOf("kind" to w.kind.name, "level" to w.level.name, "value" to w.value))
        // Red first, then amber; heat before battery before storage.
        _warnings.value = listOf(heat, battery, storage).filter { it.level != WarnLevel.NONE }
            .sortedWith(compareByDescending<PhoneWarning> { it.level.ordinal }.thenBy { it.kind.ordinal })
    }

    val isHot get() = heat.level != WarnLevel.NONE

    /** Charging or full on the charger (video pre-roll's battery rule, J11). */
    @Volatile var charging = false
        private set

    /** Battery percentage (−1 if unknown), for Repeat's "stop at battery" and status line. */
    val batteryPercent: Int get() = battery.value.toInt()
}
