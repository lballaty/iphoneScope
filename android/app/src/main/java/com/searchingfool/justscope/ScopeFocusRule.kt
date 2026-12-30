// File: android/app/src/main/java/com/searchingfool/justscope/ScopeFocusRule.kt
// Description: Scope mode focus at infinity by default (operator 2026-12-30: "focus should be on infinite in scope mode by
//              default unless the user has changed it on purpose in a profile"). The rule (mode × profile × event ⇒
//              focus), the tap rule (in Scope at ∞ a tap sets exposure only), the save rule (a configuration saved in
//              Scope records "focusChosen" only when its focus is not at ∞), the ready-made Scope presets at ∞ with tap =
//              exposure, the one-time migration (setups "scopeFocus": 1) and the always-on log lines. The shared names and
//              lines are the iPhone's (Design/Scope-Modes.md). Pure Kotlin, JVM-tested (ScopeFocusRuleTest);
//              CameraController applies it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopefocusinfinity)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale

object ScopeFocusRule {
    /** When the rule is applied; the label is the reason in the log line. */
    enum class Event(val label: String) {
        START("camera start"), MODE_SWITCH("switched to Scope"), RESUME("resume"), RESTART("session restart"),
        LOAD("configuration loaded"),
    }

    /** The configuration whose focus may win: the selected one (when Scope), or the one being loaded. */
    data class Profile(val name: String, val focusChosen: Boolean, val manual: Boolean, val lens: Double)

    sealed class Decision {
        data class Leave(val why: String) : Decision()
        object Infinity : Decision()
        data class Manual(val lens: Double, val name: String) : Decision()
        data class Auto(val name: String) : Decision()
    }

    /** Configuration key (shared name): its focus was set on purpose (saved in Scope while not at ∞). */
    const val CHOSEN_KEY = "focusChosen"
    /** Setups file key (shared name): the migration's version, 1 once it ran. */
    const val MIGRATION_KEY = "scopeFocus"
    const val MIGRATION_VERSION = 1
    /** At or above this on the lens scale (0 nearest … 1 infinity) counts as infinity. */
    const val INFINITY_LENS = 0.99
    /** The nearest focus (diopters) used when the camera is not known yet (the migration runs before it opens). */
    const val DEFAULT_NEAREST_DIOPTERS = 10f
    /** The lens is read back this long after the rule moved it. */
    const val CHECK_AFTER_MS = 1_000L

    fun decide(mode: CameraMode, mounting: Boolean, focusHelper: Boolean, profile: Profile?): Decision = when {
        mode != CameraMode.SCOPE -> Decision.Leave("no scope")
        mounting -> Decision.Leave("mounting")
        focusHelper -> Decision.Leave("focus assistant")
        profile?.focusChosen == true && !profile.manual -> Decision.Auto(profile.name)
        profile?.focusChosen == true && profile.lens < INFINITY_LENS -> Decision.Manual(profile.lens, profile.name)
        else -> Decision.Infinity
    }

    /** Lens (0 nearest … 1 infinity) of a manual distance, on the app's square-root scale (PinchMapping). */
    fun lensOf(diopters: Float, nearestDiopters: Float): Double =
        PinchMapping.lensFromDiopters(diopters, if (nearestDiopters > 0f) nearestDiopters else DEFAULT_NEAREST_DIOPTERS)

    fun atInfinity(manual: Boolean, lens: Double): Boolean = manual && lens >= INFINITY_LENS

    fun atInfinity(s: CameraSettings, nearestDiopters: Float): Boolean =
        atInfinity(s.focusMode == FocusMode.MANUAL, lensOf(s.focusDiopters, nearestDiopters))

    /** In Scope at ∞ a tap sets exposure only (never refocuses), whatever the tap setting. */
    fun tapSetsFocus(mode: CameraMode, atInfinity: Boolean): Boolean = !(mode == CameraMode.SCOPE && atInfinity)

    /** A deliberate save in Scope records the focus only when it is not at ∞ (∞ is the default anyway). */
    fun focusChosenOnSave(mode: CameraMode, atInfinity: Boolean): Boolean = mode == CameraMode.SCOPE && !atInfinity

    fun modeOf(config: Map<String, Any>): CameraMode = CameraMode.of(config[CameraMode.SETTINGS_KEY])

    fun profileOf(name: String, config: Map<String, Any>, nearestDiopters: Float): Profile {
        val manual = config["focusMode"] == FocusMode.MANUAL.name
        val d = (config["focusDiopters"] as? Number)?.toFloat() ?: 0f
        return Profile(name, config[CHOSEN_KEY] == true, manual, if (manual) lensOf(d, nearestDiopters) else 0.0)
    }

    /** A ready-made Scope preset: focus manual at infinity, tap = exposure. Other modes unchanged. */
    fun readyMadeAtInfinity(config: Map<String, Any>): Map<String, Any> =
        if (modeOf(config) != CameraMode.SCOPE) config
        else config + mapOf("focusMode" to FocusMode.MANUAL.name, "focusDiopters" to 0f, "tapMode" to TapMode.EXPOSURE.name)

    /** lastBefore: null = last settings unchanged; < 0 = they were auto; otherwise the manual lens they had. */
    data class Migration(val readyMadeSet: Int, val ownSet: Int, val ownKept: Int, val noScope: Int, val lastBefore: Double?)

    /**
     * Migration v1: each Scope configuration: ready-made -> ∞ and tap = exposure; the user's own with manual focus not at
     * ∞ -> focusChosen, kept; the user's own otherwise -> ∞. No scope ones unchanged. Last settings in Scope not at ∞ -> ∞.
     */
    fun migrate(configs: Map<String, Map<String, Any>>, readyMade: Map<String, String>, last: CameraSettings,
                nearestDiopters: Float = DEFAULT_NEAREST_DIOPTERS): Triple<LinkedHashMap<String, Map<String, Any>>, CameraSettings, Migration> {
        var rm = 0; var own = 0; var kept = 0; var no = 0
        val out = LinkedHashMap<String, Map<String, Any>>()
        for ((name, c) in configs) {
            out[name] = when {
                modeOf(c) != CameraMode.SCOPE -> { no++; c }
                readyMade.containsKey(name) -> { rm++; readyMadeAtInfinity(c) }
                profileOf(name, c, nearestDiopters).let { it.manual && it.lens < INFINITY_LENS } -> { kept++; c + (CHOSEN_KEY to true) }
                else -> { own++; c + mapOf("focusMode" to FocusMode.MANUAL.name, "focusDiopters" to 0f) }
            }
        }
        val lastBefore = if (last.cameraMode == CameraMode.SCOPE && !atInfinity(last, nearestDiopters))
            (if (last.focusMode == FocusMode.MANUAL) lensOf(last.focusDiopters, nearestDiopters) else -1.0) else null
        val nextLast = if (lastBefore != null) last.copy(focusMode = FocusMode.MANUAL, focusDiopters = 0f) else last
        return Triple(out, nextLast, Migration(rm, own, kept, no, lastBefore))
    }

    // ---- log lines (always on; the iPhone writes the same words and codes) ----

    private fun f4(x: Double) = String.format(Locale.US, "%.4f", x)

    fun infinityLine(event: Event, lensWas: Double?) =
        "scope focus: infinity (${event.label}) [SCOPE_FOCUS_INFINITY] lens was ${lensWas?.let(::f4) ?: "auto"}"

    fun manualLine(lens: Double, profile: String?) = "scope focus: manual ${f4(lens)} (${by(profile)}) [SCOPE_FOCUS_MANUAL]"

    fun autoLine(profile: String?) = "scope focus: auto (${by(profile)}) [SCOPE_FOCUS_MANUAL]"

    private fun by(profile: String?) = if (profile == null) "by user" else "by profile “$profile”"

    /** The read-back 1 s after the rule set ∞; ok = the lens reached ≥ 0.99. */
    fun checkLine(event: Event, lens: Double?, ok: Boolean): String {
        val l = lens?.let(::f4) ?: "unknown"
        return if (ok) "scope focus: at infinity [SCOPE_FOCUS_CHECK] lens $l after 1 s (${event.label})"
        else "scope focus: WARN not at infinity [SCOPE_FOCUS_CHECK] lens $l after 1 s (${event.label})"
    }

    fun reached(lens: Double?): Boolean = lens != null && lens >= INFINITY_LENS

    const val TAP_LINE = "scope focus: tap sets exposure only [SCOPE_FOCUS_TAP] focus stays at infinity"

    fun migrationLine(m: Migration): String {
        val last = when {
            m.lastBefore == null -> "unchanged"
            m.lastBefore < 0 -> "auto -> infinity"
            else -> "${f4(m.lastBefore)} -> infinity"
        }
        return "scope focus: migration [SCOPE_FOCUS_MIGRATION] v$MIGRATION_VERSION – configurations: ${m.readyMadeSet} ready-made and " +
            "${m.ownSet} own set to infinity, ${m.ownKept} own kept (chosen), ${m.noScope} no scope unchanged; last settings: $last"
    }

    /** want: "infinity", "manual" or "auto"; PASS when the camera matches it. */
    fun selfCheck(mode: CameraMode, want: String, lens: Double?, locked: Boolean, tapExposureOnly: Boolean): Pair<Boolean, String> {
        val ok = when (want) {
            "infinity" -> locked && reached(lens) && tapExposureOnly
            "manual" -> locked
            else -> !locked
        }
        return ok to "scope focus: SELF-CHECK ${if (ok) "PASS" else "FAIL"} [SCOPE_FOCUS_SELF_CHECK] mode=${mode.key} want=$want " +
            "lens=${lens?.let(::f4) ?: "unknown"} locked=${if (locked) "yes" else "no"} tap=${if (tapExposureOnly) "exposure" else "setting"}"
    }

    /** The status chip: shown in Scope when the focus is not at ∞ (the top-bar badge reads ∞ otherwise). */
    fun showsChip(mode: CameraMode, mounting: Boolean, focusHelper: Boolean, atInfinity: Boolean): Boolean =
        mode == CameraMode.SCOPE && !mounting && !focusHelper && !atInfinity
}
