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
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b11battery): the setting Off / Automatic (default) / Always on, saved (as the iPhone's build 11). Automatic:
//               only while unplugged, then Android's Battery saver or at most 50 %. Someone who picked "Auto power saver
//               at" before keeps it (a level = Automatic at that level, Off = Off); nobody else picked anything, so they
//               get Automatic. Every switch logged (power_saver.change) with why and the battery %; an automatic switch
//               is announced (onNotice -> a message on the camera screen). Logged: power_saver.mode.

package com.searchingfool.justscope

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

/** The Field power saver setting (the iPhone's FieldPowerMode): saved under [key], also the remote page's value. */
enum class FieldPowerMode(val key: String) {
    OFF("off"), AUTOMATIC("automatic"), ALWAYS_ON("on");

    companion object { fun fromKey(k: String?): FieldPowerMode? = entries.firstOrNull { it.key == k } }
}

/** The iPhone's rules. */
object FieldPowerRules {
    /** "Auto power saver at" choices: 0 = Off (the iPhone's list). */
    val THRESHOLDS = listOf(0, 10, 15, 20, 25, 30, 40, 50)
    /** The remote's live picture while saving power (the iPhone caps its remote stream at 6 frames a second). */
    const val REMOTE_MAX_FPS = 6

    /** Automatic's level for anyone who never picked one (operator 2026-12-29: "we need the powersave in asap"). */
    const val AUTOMATIC_THRESHOLD = 50

    /**
     * The Automatic rule: only while unplugged ([unpluggedPercent] is null while charging or unknown), and then when
     * Android's own Battery saver is on ([systemSaver], research recommendation 7) or the charge is at or below [threshold].
     */
    fun automatic(threshold: Int, unpluggedPercent: Int?, systemSaver: Boolean = false): Boolean =
        unpluggedPercent != null && (systemSaver || (threshold > 0 && unpluggedPercent <= threshold))

    /** What the setting turns on when nobody has switched it by hand this session. */
    fun modeTurnsOn(mode: FieldPowerMode, threshold: Int, unpluggedPercent: Int?, systemSaver: Boolean): Boolean = when (mode) {
        FieldPowerMode.OFF -> false
        FieldPowerMode.ALWAYS_ON -> true
        FieldPowerMode.AUTOMATIC -> automatic(threshold, unpluggedPercent, systemSaver)
    }

    /**
     * The setting and level at start. A saved setting wins. Before it existed there was only "Auto power saver at",
     * saved once picked ([storedThreshold] null: never picked): a level keeps working as Automatic at that level, Off
     * stays Off, and nobody else picked anything, so they get Automatic at 50 %.
     */
    fun launchSetting(storedMode: String?, storedThreshold: Int?): Pair<FieldPowerMode, Int> {
        val level = storedThreshold?.takeIf { it in 1..100 }
        FieldPowerMode.fromKey(storedMode)?.let { return it to (level ?: AUTOMATIC_THRESHOLD) }
        if (storedThreshold == null) return FieldPowerMode.AUTOMATIC to AUTOMATIC_THRESHOLD
        return if (storedThreshold > 0) FieldPowerMode.AUTOMATIC to (level ?: AUTOMATIC_THRESHOLD) else FieldPowerMode.OFF to AUTOMATIC_THRESHOLD
    }

    /** Why it is on or off now, for the log (plain words, with the battery %). */
    fun reason(mode: FieldPowerMode, manual: Boolean?, threshold: Int, unpluggedPercent: Int?, systemSaver: Boolean): String {
        val charge = unpluggedPercent?.let { "battery $it % unplugged" } ?: "charging or battery unknown"
        if (manual != null) return "switched ${if (manual) "on" else "off"} by hand for this session ($charge)"
        return when (mode) {
            FieldPowerMode.OFF -> "setting Off ($charge)"
            FieldPowerMode.ALWAYS_ON -> "setting Always on ($charge)"
            FieldPowerMode.AUTOMATIC -> when {
                unpluggedPercent == null -> "Automatic: $charge"
                systemSaver -> "Automatic: Android Battery saver on ($charge)"
                else -> "Automatic: $charge, ${if (unpluggedPercent <= threshold) "at or below" else "above"} $threshold %"
            }
        }
    }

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
        /** Automatic's level, percent (Automatic: this or less while unplugged). */
        val threshold: Int = FieldPowerRules.AUTOMATIC_THRESHOLD,
        /** The setting: Off / Automatic (the default) / Always on. */
        val mode: FieldPowerMode = FieldPowerMode.AUTOMATIC,
        /** A paired browser is watching the live picture. */
        val remoteWatching: Boolean = false,
        /** Android's Battery saver is on (it switches the field power saver on; the ⋯ menu says so). */
        val systemSaver: Boolean = false,
    )

    private val prefs = context.getSharedPreferences("field_power", Context.MODE_PRIVATE)
    private val _state = MutableStateFlow(FieldPowerRules.launchSetting(prefs.getString(KEY_MODE, null),
        if (prefs.contains(KEY_THRESHOLD)) prefs.getInt(KEY_THRESHOLD, 0) else null).let { (mode, level) ->
        DiagnosticsLog.info("power_saver.mode", mapOf("mode" to mode.key, "threshold" to level, "source" to "start"))
        State(threshold = level, mode = mode)
    })
    val state: StateFlow<State> = _state

    private var manual: Boolean? = null
    private var unpluggedPercent: Int? = null
    /** Called with the new on/off (RemoteFrames slows down). */
    @Volatile var onChange: ((Boolean) -> Unit)? = null
    /** Called with the new on/off for the camera (frame rate, motion sensor; PowerSaverPolicy.kt). */
    @Volatile var onCameraChange: ((Boolean) -> Unit)? = null

    /** Called when the phone's screen goes dark or lights up because of the saver or the remote (CameraController drops the preview). */
    @Volatile var onScreenDarkChange: (() -> Unit)? = null

    /** An automatic switch, for the camera screen's message: (on, Android Battery saver on, battery % or null while charging). */
    @Volatile var onNotice: ((Boolean, Boolean, Int?) -> Unit)? = null

    private val automaticNow get() = FieldPowerRules.modeTurnsOn(_state.value.mode, _state.value.threshold, unpluggedPercent, _state.value.systemSaver)

    /** The setting, saved (⋯ → Screen and power → Power saver setting, the remote page). Automatic is at 50 %. */
    @Synchronized fun setMode(mode: FieldPowerMode, source: String) {
        val edit = prefs.edit().putString(KEY_MODE, mode.key)
        if (mode == FieldPowerMode.AUTOMATIC) edit.putInt(KEY_THRESHOLD, FieldPowerRules.AUTOMATIC_THRESHOLD)
        edit.apply()
        _state.update { it.copy(mode = mode, threshold = if (mode == FieldPowerMode.AUTOMATIC) FieldPowerRules.AUTOMATIC_THRESHOLD else it.threshold) }
        manual = null
        DiagnosticsLog.info("power_saver.mode", mapOf("mode" to mode.key, "threshold" to _state.value.threshold, "source" to source))
        refresh("setting ${mode.key} from $source")
    }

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

    /** "Auto power saver at" from an older remote page: Off is the setting Off, a level is Automatic at that level. */
    @Synchronized fun setThreshold(percent: Int, source: String) {
        if (percent !in FieldPowerRules.THRESHOLDS) return
        val mode = if (percent == 0) FieldPowerMode.OFF else FieldPowerMode.AUTOMATIC
        if (mode == _state.value.mode && (percent == 0 || percent == _state.value.threshold)) return
        val edit = prefs.edit().putString(KEY_MODE, mode.key)
        if (percent > 0) edit.putInt(KEY_THRESHOLD, percent)
        edit.apply()
        _state.update { it.copy(mode = mode, threshold = if (percent > 0) percent else it.threshold) }
        manual = null
        DiagnosticsLog.info("power_saver.threshold", mapOf("percent" to percent, "mode" to mode.key, "source" to source))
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
        val st = _state.value
        DiagnosticsLog.info("power_saver.change", mapOf("on" to enabled, "after" to why,
            "why" to FieldPowerRules.reason(st.mode, manual, st.threshold, unpluggedPercent, st.systemSaver),
            "batteryPercent" to unpluggedPercent, "charging" to (unpluggedPercent == null),
            "effect" to PowerSaverPolicy.summary(enabled),
            "manual" to manual, "mode" to st.mode.key, "threshold" to st.threshold))
        if (manual == null && st.mode == FieldPowerMode.AUTOMATIC) onNotice?.invoke(enabled, st.systemSaver, unpluggedPercent)
        onChange?.invoke(enabled)
        onCameraChange?.invoke(enabled)
        onScreenDarkChange?.invoke()
    }

    companion object {
        private const val KEY_THRESHOLD = "threshold"
        private const val KEY_MODE = "mode"
    }
}
