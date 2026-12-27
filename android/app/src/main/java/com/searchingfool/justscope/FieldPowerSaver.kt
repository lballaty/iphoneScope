// File: android/app/src/main/java/com/searchingfool/justscope/FieldPowerSaver.kt
// Description: Field power saver (port of the iPhone's 3d966a3, CameraModel.fieldPowerSaver): for long sessions in the
//              field. While on, the phone shows the Original live picture without Bright view (the picture adjustments
//              and Bright view settings are kept and come back when it is switched off); with the browser remote
//              connected it also darkens the phone's screen and the remote's live picture is capped at 6 frames a
//              second, Original. "Auto power saver at" (Off, 10–50 %) switches it on by itself while the phone is
//              unplugged and at or below that charge. A manual switch lasts for this app session or until the
//              threshold is changed; once the phone is charged above the threshold, automatic switching is available
//              again. Only the threshold is saved. Photo and video capture keep every setting as chosen.
//              FieldPowerRules is pure (JVM-tested by FieldPowerSaverTest); FieldPowerSaver holds the state.
//              Logged: power_saver.change (on/off, why), power_saver.threshold, power_saver.remote_preview.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25
// Last Updated: 2026-12-27 (batterypackageandroid): Android's Battery saver switches it on too (power_saver.system_saver);
//               onScreenDarkChange tells the camera to drop or restore its preview.

package com.searchingfool.justscope

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

/** The iPhone's rules, unchanged. */
object FieldPowerRules {
    /** "Auto power saver at" choices: 0 = Off (the iPhone's list). */
    val THRESHOLDS = listOf(0, 10, 15, 20, 25, 30, 40, 50)
    /** The remote's live picture while saving power (the iPhone caps its remote stream at 6 frames a second). */
    const val REMOTE_MAX_FPS = 6

    /**
     * Whether the battery alone switches it on: a threshold is set, the phone is unplugged and at or below it; or
     * Android's own Battery saver is on ([systemSaver], battery package 2026-12-27, research recommendation 7).
     */
    fun automatic(threshold: Int, unpluggedPercent: Int?, systemSaver: Boolean = false): Boolean =
        systemSaver || (threshold > 0 && unpluggedPercent != null && unpluggedPercent <= threshold)

    /** The person's own switch: kept only while it differs from what the battery would choose (as the iPhone). */
    fun manualAfterSwitch(on: Boolean, automaticNow: Boolean): Boolean? = if (on || automaticNow) on else null

    /**
     * A new battery reading: an "off" chosen by hand while the battery asked for "on" is dropped once the battery no
     * longer asks for it (charged above the threshold or plugged in), so automatic switching works again.
     */
    fun manualAfterBattery(manual: Boolean?, automaticNow: Boolean): Boolean? =
        if (manual == false && !automaticNow) null else manual

    fun enabled(manual: Boolean?, automaticNow: Boolean): Boolean = manual ?: automaticNow

    /** The phone's screen goes dark: the person's Screen off, or the power saver while a remote watches. */
    fun screenDark(screenOff: Boolean, saverOn: Boolean, remoteWatching: Boolean): Boolean = screenOff || (saverOn && remoteWatching)

    /** Time between remote frames. */
    fun remoteIntervalMs(normalMs: Long, saverOn: Boolean): Long =
        if (saverOn) maxOf(normalMs, 1000L / REMOTE_MAX_FPS + 1) else normalMs
}

class FieldPowerSaver(context: Context) {
    data class State(
        val on: Boolean = false,
        /** "Auto power saver at", percent; 0 = Off. */
        val threshold: Int = 0,
        /** A paired browser is watching the live picture. */
        val remoteWatching: Boolean = false,
        /** Android's Battery saver is on (it switches the field power saver on; the ⋯ menu says so). */
        val systemSaver: Boolean = false,
    )

    private val prefs = context.getSharedPreferences("field_power", Context.MODE_PRIVATE)
    private val _state = MutableStateFlow(State(threshold = prefs.getInt(KEY_THRESHOLD, 0).takeIf { it in FieldPowerRules.THRESHOLDS } ?: 0))
    val state: StateFlow<State> = _state

    private var manual: Boolean? = null
    private var unpluggedPercent: Int? = null
    /** Called with the new on/off (RemoteFrames slows down). */
    @Volatile var onChange: ((Boolean) -> Unit)? = null
    /** Called with the new on/off for the camera (frame rate, motion sensor; PowerSaverPolicy.kt). */
    @Volatile var onCameraChange: ((Boolean) -> Unit)? = null

    /** Called when the phone's screen goes dark or lights up because of the saver or the remote (CameraController drops the preview). */
    @Volatile var onScreenDarkChange: (() -> Unit)? = null

    private val automaticNow get() = FieldPowerRules.automatic(_state.value.threshold, unpluggedPercent, _state.value.systemSaver)

    /** Android's Battery saver switched (PowerManager.isPowerSaveMode, read at start and on ACTION_POWER_SAVE_MODE_CHANGED). */
    @Synchronized fun onSystemPowerSave(on: Boolean) {
        if (on == _state.value.systemSaver) return
        _state.update { it.copy(systemSaver = on) }
        DiagnosticsLog.info("power_saver.system_saver", mapOf("on" to on))
        manual = FieldPowerRules.manualAfterBattery(manual, automaticNow)
        refresh(if (on) "Android Battery saver on" else "Android Battery saver off")
    }

    /** The person's switch (⋯ menu, the remote page, a tap on the darkened screen). */
    @Synchronized fun setOn(on: Boolean, source: String) {
        manual = FieldPowerRules.manualAfterSwitch(on, automaticNow)
        refresh("switched ${if (on) "on" else "off"} from $source")
    }

    @Synchronized fun setThreshold(percent: Int, source: String) {
        if (percent !in FieldPowerRules.THRESHOLDS || percent == _state.value.threshold) return
        prefs.edit().putInt(KEY_THRESHOLD, percent).apply()
        _state.update { it.copy(threshold = percent) }
        manual = null
        DiagnosticsLog.info("power_saver.threshold", mapOf("percent" to percent, "source" to source))
        refresh("threshold $percent %")
    }

    /** Battery reading: the percentage while unplugged, null while charging or unknown. */
    @Synchronized fun onUnpluggedBattery(percent: Int?) {
        if (percent == unpluggedPercent) return
        unpluggedPercent = percent
        manual = FieldPowerRules.manualAfterBattery(manual, automaticNow)
        refresh(if (percent == null) "charging" else "battery $percent % unplugged")
    }

    fun setRemoteWatching(watching: Boolean) {
        if (watching == _state.value.remoteWatching) return
        _state.update { it.copy(remoteWatching = watching) }
        DiagnosticsLog.info("power_saver.remote_preview", mapOf("watching" to watching, "saverOn" to _state.value.on))
        onScreenDarkChange?.invoke()
    }

    private fun refresh(why: String) {
        val enabled = FieldPowerRules.enabled(manual, automaticNow)
        if (enabled == _state.value.on) return
        _state.update { it.copy(on = enabled) }
        DiagnosticsLog.info("power_saver.change", mapOf("on" to enabled, "why" to why,
            "effect" to PowerSaverPolicy.summary(enabled),
            "manual" to manual, "threshold" to _state.value.threshold))
        onChange?.invoke(enabled)
        onCameraChange?.invoke(enabled)
        onScreenDarkChange?.invoke()
    }

    companion object { private const val KEY_THRESHOLD = "threshold" }
}
