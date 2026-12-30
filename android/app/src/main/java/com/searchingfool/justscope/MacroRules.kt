// File: android/app/src/main/java/com/searchingfool/justscope/MacroRules.kt
// Description: Macro where possible (release plan J16, operator HIGH 2026-12-30) and the autofocus range limit (J17,
//              research R6), the Android port of DigiScope/MacroRules.swift (same names, numbers and log lines):
//                - MacroRules.capability: from the back lenses as the phone reports them (lens kind, closest focus in mm,
//                  autofocus or not), never from a model list; an ultra wide that autofocuses at CLOSE_FOCUS_MAX_MM or
//                  closer, and closer than the main lens, is a macro lens;
//                - MacroRules.androidPlan (Android only): the same decision from CameraCharacteristics values (focal
//                  length, LENS_INFO_MINIMUM_FOCUS_DISTANCE in diopters, the hyperfocal distance, autofocus, the focus
//                  distance calibration) plus how an app can reach the lens (its own camera id, or the logical camera's
//                  zoom), and maker "macro" modules (fixed focus, hyperfocal 10 D or closer);
//                - MacroRules.allowed: No scope only (one lens is a core rule of Scope; the lens is never switched there);
//                - MacroRules.ultraWideZoom: the digital crop that frames the ultra wide like the main lens;
//                - FocusRange: Full / Near / Far, the range in effect per mode and with Macro;
//                - FocusRangeClamp (Android only): Camera2 has no range restriction, so the app clamps a settled autofocus
//                  distance outside the range back to the range's edge (3 m / 1 m), holds it 2 s, and after 3 clamps in
//                  20 s holds manual focus at the edge; UNCALIBRATED focus distances: not offered;
//                - MacroLog / FocusRangeLog: the always-on log lines, each with a code ("[MACRO]", "[FOCUS_RANGE]").
//              Pure Kotlin (no Android types), unit-tested in MacroRulesTest. Design/Macro.md, Design/Focus-Range-Limit.md.
//              Battery: the capability is read once per camera open (characteristics only); the clamp reads two fields
//              of the capture results the app already receives (5 a second), no per-frame work.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale

/** How Macro is done on this phone ([raw]: the shared word in the remote's state and the log). */
enum class MacroPlan(val raw: String) {
    /** The close-focus lens (an ultra wide, or a maker macro module on Android), framed like the main lens. */
    ULTRA_WIDE("ultraWide"),
    /** No macro lens: the main lens at its closest focus, with peaking. */
    MAIN_CLOSEST("mainClosest"),
}

object MacroRules {
    /** An ultra wide counts as a macro lens when it autofocuses and its closest focus is this close or closer (mm). */
    const val CLOSE_FOCUS_MAX_MM = 50.0

    /** One back lens as the camera reports it. [minFocusMM] <= 0: not reported. */
    data class Lens(val kind: LensKind, val minFocusMM: Double, val autofocus: Boolean)

    data class Capability(
        val plan: MacroPlan,
        /** The ultra wide's closest focus (mm) when it has one that was reported. */
        val ultraWideMinMM: Double?,
        /** The main lens's closest focus (mm) when reported. */
        val mainMinMM: Double?,
        /** Why the ultra wide is not used (log only); null when it is. */
        val whyNotUltraWide: String?,
    )

    /** The plan from the lenses the camera reports (run time, no model list). Same as iOS. */
    fun capability(lenses: List<Lens>): Capability {
        val main = lenses.firstOrNull { it.kind == LensKind.WIDE }
        val mainMM = main?.minFocusMM?.takeIf { it > 0 }
        val uw = lenses.firstOrNull { it.kind == LensKind.ULTRA_WIDE }
            ?: return Capability(MacroPlan.MAIN_CLOSEST, null, mainMM, "no ultra wide")
        val uwMM = uw.minFocusMM.takeIf { it > 0 }
        if (!uw.autofocus) return Capability(MacroPlan.MAIN_CLOSEST, uwMM, mainMM, "ultra wide is fixed focus")
        val mm = uwMM ?: return Capability(MacroPlan.MAIN_CLOSEST, null, mainMM, "ultra wide closest focus not reported")
        if (mm > CLOSE_FOCUS_MAX_MM) {
            return Capability(MacroPlan.MAIN_CLOSEST, mm, mainMM, String.format(Locale.US, "ultra wide focuses only to %.0f mm", mm))
        }
        // Closer than the main lens too (a main lens that already focuses closer gives nothing new).
        if (mainMM != null && mm >= mainMM) {
            return Capability(MacroPlan.MAIN_CLOSEST, mm, mainMM,
                String.format(Locale.US, "ultra wide (%.0f mm) no closer than the main lens (%.0f mm)", mm, mainMM))
        }
        return Capability(MacroPlan.ULTRA_WIDE, mm, mainMM, null)
    }

    /** Macro is a No scope setting only: Scope keeps its one lens and its focus rule. */
    fun allowed(mode: CameraMode): Boolean = mode == CameraMode.NO_SCOPE

    /**
     * The camera's zoom that frames the ultra wide like the main lens at [userZoom] (1x = the main lens's framing).
     * [wideFactor]: how much wider the ultra wide sees than the main lens (2 for a 13 mm ultra wide beside a 26 mm main).
     * Never below the ultra wide's full picture (1) nor above the camera's maximum.
     */
    fun ultraWideZoom(userZoom: Double, wideFactor: Double, maxDeviceZoom: Double): Double {
        val wanted = maxOf(userZoom, 1.0) * maxOf(wideFactor, 1.0)
        return maxOf(1.0, minOf(wanted, maxOf(maxDeviceZoom, 1.0)))
    }

    /** iOS's closest lens position (lensPosition 0); on Android the closest is LENS_INFO_MINIMUM_FOCUS_DISTANCE. */
    const val CLOSEST_LENS_POSITION = 0f

    /** The plan's word in the state and the log. */
    fun planWord(plan: MacroPlan): String = plan.raw

    // ---- Android: from CameraCharacteristics ------------------------------------------------------------------------

    /** A close-focus lens's LENS_INFO_MINIMUM_FOCUS_DISTANCE, at least (diopters; 1000 / CLOSE_FOCUS_MAX_MM). */
    const val MACRO_MIN_DIOPTERS = 1000.0 / CLOSE_FOCUS_MAX_MM
    /** A fixed-focus maker macro module is focused this close or closer (LENS_INFO_HYPERFOCAL_DISTANCE, diopters: 10 cm). */
    const val MODULE_HYPERFOCAL_MIN_DIOPTERS = 10.0
    /** LENS_INFO_FOCUS_DISTANCE_CALIBRATION_UNCALIBRATED: focus distances are not diopters. */
    const val CALIBRATION_UNCALIBRATED = 0

    /** How an app reaches a lens. */
    enum class Access(val word: String) {
        /** A back camera id of its own (in the camera id list): the app opens it. */
        STANDALONE("own camera id"),
        /** A physical lens of the logical camera that the logical camera's zoom ratio selects (its ultra wide range). */
        LOGICAL_ZOOM("logical camera zoom"),
        /** Not reachable by apps (a hidden physical lens). */
        NONE("not reachable by apps"),
    }

    /**
     * One back camera (logical, standalone or physical) as CameraCharacteristics describe it. [focalEqMm]: 35 mm-equivalent
     * focal length (<= 0 unknown); [minFocusDiopters]: LENS_INFO_MINIMUM_FOCUS_DISTANCE (0 = fixed focus);
     * [hyperfocalDiopters]: LENS_INFO_HYPERFOCAL_DISTANCE (0 = not reported); [autofocus]: CONTROL_AF_AVAILABLE_MODES has
     * AUTO and the lens can move; [calibration]: LENS_INFO_FOCUS_DISTANCE_CALIBRATION.
     */
    data class AndroidCamera(val id: String, val focalEqMm: Double, val minFocusDiopters: Double, val hyperfocalDiopters: Double,
                             val autofocus: Boolean, val calibration: Int, val access: Access) {
        val calibrated: Boolean get() = calibration != CALIBRATION_UNCALIBRATED
        /** Closest focus in mm when the camera reports calibrated diopters; 0 = not reported (Lens's convention). */
        val minFocusMM: Double get() = if (calibrated && minFocusDiopters > 0) 1000.0 / minFocusDiopters else 0.0
    }

    /**
     * Android's plan: the iOS-shaped [capability] (for the log and the remote), the camera to use ([cameraId], [access]),
     * whether it is a fixed-focus macro module ([fixedFocus]), and [wideFactor] (main focal / its focal, for the crop).
     */
    data class AndroidPlan(val capability: Capability, val cameraId: String?, val access: Access, val fixedFocus: Boolean,
                           val wideFactor: Double, val moduleHyperfocalMM: Double? = null) {
        val plan: MacroPlan get() = capability.plan
    }

    /**
     * The plan from the main camera [main] and every other back camera [others] (standalone ids and the logical camera's
     * physical lenses). In order: (1) an ultra wide (focal length shorter than the main's by LensChoice.ULTRA_WIDE_BELOW)
     * that autofocuses at MACRO_MIN_DIOPTERS or closer, closer than the main lens, with calibrated distances and reachable;
     * (2) a fixed-focus module focused at 10 cm or closer with its own camera id; otherwise the main lens at its closest
     * focus. An UNCALIBRATED ultra wide is not used: its distances are not diopters, so "20 D" means nothing.
     */
    fun androidPlan(main: AndroidCamera?, others: List<AndroidCamera>): AndroidPlan {
        val mainEq = main?.focalEqMm ?: 0.0
        val uw = others.filter { mainEq > 0 && it.focalEqMm > 0 && it.focalEqMm < mainEq * LensChoice.ULTRA_WIDE_BELOW }
            .maxWithOrNull(compareBy<AndroidCamera>({ it.access != Access.NONE }, { it.calibrated }, { it.minFocusDiopters }))
        val lenses = listOfNotNull(main?.let { Lens(LensKind.WIDE, it.minFocusMM, it.autofocus) },
            uw?.let { Lens(LensKind.ULTRA_WIDE, it.minFocusMM, it.autofocus) })
        var base = capability(lenses)
        // Android's extra reasons (the iOS ones come first: fixed focus, too far, no closer than the main lens).
        if (uw != null && uw.autofocus && !uw.calibrated) base = base.copy(plan = MacroPlan.MAIN_CLOSEST, whyNotUltraWide = "ultra wide focus distances uncalibrated")
        if (base.plan == MacroPlan.ULTRA_WIDE && uw != null && uw.access == Access.NONE) {
            base = base.copy(plan = MacroPlan.MAIN_CLOSEST, whyNotUltraWide = "ultra wide not reachable by apps")
        }
        if (base.plan == MacroPlan.ULTRA_WIDE && uw != null) {
            return AndroidPlan(base, uw.id, uw.access, false, factor(mainEq, uw.focalEqMm))
        }
        val module = others.filter { it.access == Access.STANDALONE && it.minFocusDiopters <= 0.0 && it.hyperfocalDiopters >= MODULE_HYPERFOCAL_MIN_DIOPTERS }
            .maxByOrNull { it.hyperfocalDiopters }
        if (module != null) {
            return AndroidPlan(base.copy(plan = MacroPlan.ULTRA_WIDE), module.id, Access.STANDALONE, true,
                factor(mainEq, module.focalEqMm), 1000.0 / module.hyperfocalDiopters)
        }
        return AndroidPlan(base.copy(plan = MacroPlan.MAIN_CLOSEST), null, Access.NONE, false, 1.0)
    }

    private fun factor(mainEq: Double, eq: Double): Double = if (mainEq > 0 && eq > 0) mainEq / eq else 1.0

    /**
     * Whether a zoom change is allowed while Macro holds its lens ([lensAtNewZoom]: the logical camera's lens at the new
     * zoom): on Macro's own camera the zoom is a crop (allowed, as Apple's Camera); on the logical camera's ultra wide any
     * zoom would switch lens (refused); on the main lens only zooms that stay on the main lens.
     */
    fun zoomAllowed(plan: AndroidPlan, lensAtNewZoom: LensKind): Boolean = when {
        plan.plan == MacroPlan.MAIN_CLOSEST -> lensAtNewZoom == LensKind.WIDE
        plan.access == Access.STANDALONE -> true
        else -> false
    }
}

// ---- Focus range limit (R6) -----------------------------------------------------------------------------------------

enum class FocusRange(val raw: String) {
    FULL("full"), NEAR("near"), FAR("far");

    /** iOS: AVCaptureDevice.AutoFocusRangeRestriction's name (".none", ".near", ".far"); kept for one shared vocabulary. */
    val iosRestriction: String get() = when (this) { FULL -> "none"; NEAR -> "near"; FAR -> "far" }

    /** English, for the setup record and the log. */
    val recordName: String get() = when (this) { FULL -> "Full"; NEAR -> "Near"; FAR -> "Far" }

    companion object {
        /** The settings key (the same as iOS's SavedCameraSettings.focusRange). */
        const val KEY = "focusRange"

        /** A stored or sent value; null or unknown reads as full (no limit, today's behaviour). */
        fun from(raw: Any?): FocusRange = entries.firstOrNull { it.raw == raw } ?: FULL

        /** The setting is offered in No scope only (Scope holds focus at infinity, ScopeFocusRule). */
        fun offered(mode: CameraMode): Boolean = mode == CameraMode.NO_SCOPE

        /** The range in effect: Scope none; No scope with Macro on, near; otherwise the person's choice. */
        fun effective(chosen: FocusRange, mode: CameraMode, macroOn: Boolean): FocusRange {
            if (mode != CameraMode.NO_SCOPE) return FULL
            return if (macroOn) NEAR else chosen
        }

        /** Far: autofocus that settles nearer than 3 m (above this many diopters) is clamped back to 3 m. */
        const val FAR_NEAREST_DIOPTERS = 1.0 / 3.0
        /** Near: autofocus that settles further than 1 m (below this many diopters) is clamped back to 1 m. */
        const val NEAR_FURTHEST_DIOPTERS = 1.0
    }
}

/** Android's app-side range limit (Design/Focus-Range-Limit.md, "Android: the app enforces it"). */
object FocusRangeClamp {
    /** A clamp holds the edge this long, then continuous autofocus resumes (searching from the edge). */
    const val HOLD_MS = 2000L
    /** This many clamps within FALLBACK_WINDOW_MS: stop cycling and hold manual focus at the edge. */
    const val FALLBACK_CLAMPS = 3
    const val FALLBACK_WINDOW_MS = 20_000L
    /** A distance this far past the edge (as a fraction of the edge) counts as outside (read-back noise). */
    const val TOLERANCE = 0.1
    /** CONTROL_AF_STATE_PASSIVE_FOCUSED and CONTROL_AF_STATE_FOCUSED_LOCKED. */
    const val AF_PASSIVE_FOCUSED = 2
    const val AF_FOCUSED_LOCKED = 4

    sealed class Decision {
        object Leave : Decision() { override fun toString() = "Leave" }
        /** Send AF off with LENS_FOCUS_DISTANCE [diopters] for HOLD_MS. */
        data class Clamp(val diopters: Double) : Decision()
        /** Autofocus keeps returning outside the range: hold manual focus at [diopters] until the range or focus changes. */
        data class HoldManual(val diopters: Double) : Decision()
    }

    /** Autofocus has settled (CONTROL_AF_STATE). */
    fun settled(afState: Int?): Boolean = afState == AF_PASSIVE_FOCUSED || afState == AF_FOCUSED_LOCKED

    /** The range is offered on this camera: it can hold a distance and reports calibrated diopters. */
    fun supported(calibration: Int?, manualFocus: Boolean): Boolean =
        manualFocus && calibration != null && calibration != MacroRules.CALIBRATION_UNCALIBRATED

    /** The range's edge in diopters (Near: 1 m, or the lens's closest when it cannot focus that near); null for Full. */
    fun edge(range: FocusRange, minFocusDiopters: Double): Double? = when (range) {
        FocusRange.FULL -> null
        FocusRange.FAR -> FocusRange.FAR_NEAREST_DIOPTERS
        FocusRange.NEAR -> if (minFocusDiopters > 0) minOf(FocusRange.NEAR_FURTHEST_DIOPTERS, minFocusDiopters) else FocusRange.NEAR_FURTHEST_DIOPTERS
    }

    /** [diopters] is outside [range] (with TOLERANCE). */
    fun outside(range: FocusRange, diopters: Double, minFocusDiopters: Double): Boolean {
        val e = edge(range, minFocusDiopters) ?: return false
        return when (range) {
            FocusRange.FAR -> diopters > e * (1 + TOLERANCE)
            FocusRange.NEAR -> diopters < e * (1 - TOLERANCE)
            FocusRange.FULL -> false
        }
    }

    /**
     * What to do with one capture result: [range] in effect, autofocus [settled], the lens's reported [focusDiopters],
     * [calibrated] distances, the lens's closest [minFocusDiopters], the times of earlier clamps [recentClampTimes] (ms),
     * [now] (ms). Leave unless settled outside the range; the FALLBACK_CLAMPS-th clamp within FALLBACK_WINDOW_MS holds
     * manual focus instead.
     */
    fun decide(range: FocusRange, settled: Boolean, focusDiopters: Double?, calibrated: Boolean, minFocusDiopters: Double,
               recentClampTimes: List<Long>, now: Long): Decision {
        if (range == FocusRange.FULL || !calibrated || !settled || focusDiopters == null) return Decision.Leave
        if (!outside(range, focusDiopters, minFocusDiopters)) return Decision.Leave
        val e = edge(range, minFocusDiopters) ?: return Decision.Leave
        val recent = recentClampTimes.count { now - it in 0 until FALLBACK_WINDOW_MS }
        return if (recent + 1 >= FALLBACK_CLAMPS) Decision.HoldManual(e) else Decision.Clamp(e)
    }

    /** "3.0 m" / "∞" for the log (diopters to metres). */
    fun metres(diopters: Double): String = if (diopters <= 0) "infinity" else String.format(Locale.US, "%.1f m", 1.0 / diopters)
}

// ---- Log lines --------------------------------------------------------------------------------------------------------

object MacroLog {
    fun capability(c: MacroRules.Capability, device: String): String =
        "[MACRO] capability on $device: ${c.plan.raw} (ultra wide closest ${mm(c.ultraWideMinMM)}, main closest ${mm(c.mainMinMM)}" +
            (c.whyNotUltraWide?.let { "; $it" } ?: "") + ")"

    fun onUltraWide(minMM: Double?, deviceZoom: Double, userZoom: Double, lens: String, range: String): String =
        String.format(Locale.US, "[MACRO] on: ultra wide at close focus (closest %s), crop %.2fx (user zoom %.2f), lens now %s, lens locked, autofocus continuous, range %s",
            mm(minMM), deviceZoom, userZoom, lens, range)

    fun onMainClosest(minMM: Double?, why: String?, lensPosition: Float, peakingTurnedOn: Boolean): String =
        String.format(Locale.US, "[MACRO] on: closest focus of the main lens (closest %s; this phone has no macro lens%s), lens %.3f locked, peaking %s",
            mm(minMM), why?.let { ": $it" } ?: "", lensPosition, if (peakingTurnedOn) "turned on" else "already on")

    /** Android only: a maker macro module (fixed focus), framed like the main lens. */
    fun onMacroModule(cameraId: String, focusedMM: Double?, deviceZoom: Double, userZoom: Double): String =
        String.format(Locale.US, "[MACRO] on: macro module camera %s (fixed focus at %s), crop %.2fx (user zoom %.2f), lens locked",
            cameraId, mm(focusedMM), deviceZoom, userZoom)

    fun off(plan: MacroPlan, reason: String, focusBack: String): String =
        "[MACRO] off ($reason): was ${plan.raw}, focus back to $focusBack, lens switching back to the usual rule"

    fun refused(reason: String, source: String): String = "[MACRO] refused ($reason), asked by $source"

    fun selfCheck(plan: MacroPlan, lens: String, deviceZoom: Double, lensPosition: Float, ok: Boolean): String =
        String.format(Locale.US, "[MACRO] self-check %s: plan %s, lens %s, camera zoom %.2f, lens position %.3f",
            if (ok) "PASS" else "FAIL", plan.raw, lens, deviceZoom, lensPosition)

    fun mm(v: Double?): String = v?.let { String.format(Locale.US, "%.0f mm", it) } ?: "not reported"
}

object FocusRangeLog {
    /** iOS's line (the camera's restriction read back); Android writes [appliedAndroid]. */
    fun applied(chosen: FocusRange, effective: FocusRange, mode: CameraMode, macroOn: Boolean, supported: Boolean,
                readBack: String, reason: String): String =
        "[FOCUS_RANGE] $reason: chosen ${chosen.raw}, applied ${effective.raw} in ${mode.key}" +
            (if (macroOn) " (Macro on)" else "") +
            (if (supported) ", camera restriction now $readBack (a hint to autofocus)" else ", not supported by this camera (autofocus searches the full range)")

    /** Android: the app's clamp instead of a camera restriction. */
    fun appliedAndroid(chosen: FocusRange, effective: FocusRange, mode: CameraMode, macroOn: Boolean, supported: Boolean,
                       reason: String, minFocusDiopters: Double): String {
        val edge = FocusRangeClamp.edge(effective, minFocusDiopters)
        val what = when {
            !supported -> ", not supported by this camera (focus distances uncalibrated or no manual focus; autofocus searches the full range)"
            edge == null -> ", no limit (autofocus searches the full range)"
            effective == FocusRange.FAR -> ", app clamp: autofocus settling nearer than ${FocusRangeClamp.metres(edge)} is brought back to it"
            else -> ", app clamp: autofocus settling further than ${FocusRangeClamp.metres(edge)} is brought back to it"
        }
        return "[FOCUS_RANGE] $reason: chosen ${chosen.raw}, applied ${effective.raw} in ${mode.key}" + (if (macroOn) " (Macro on)" else "") + what
    }

    fun chosen(r: FocusRange, mode: CameraMode, source: String): String = "[FOCUS_RANGE] set to ${r.raw} in ${mode.key}, asked by $source"

    fun refused(r: FocusRange, reason: String, source: String): String = "[FOCUS_RANGE] ${r.raw} refused ($reason), asked by $source"

    /** Android: one clamp (autofocus settled outside the range). */
    fun clamped(r: FocusRange, fromDiopters: Double, toDiopters: Double, clampsInWindow: Int): String =
        String.format(Locale.US, "[FOCUS_RANGE] %s: autofocus settled at %s (%.2f D), clamped to %s for %.0f s (clamp %d of %d in %.0f s)",
            r.raw, FocusRangeClamp.metres(fromDiopters), fromDiopters, FocusRangeClamp.metres(toDiopters), FocusRangeClamp.HOLD_MS / 1000.0,
            clampsInWindow, FocusRangeClamp.FALLBACK_CLAMPS, FocusRangeClamp.FALLBACK_WINDOW_MS / 1000.0)

    /** Android: the fallback (manual focus at the edge). */
    fun holding(r: FocusRange, diopters: Double): String =
        String.format(Locale.US, "[FOCUS_RANGE] %s: autofocus kept returning outside the range (%d clamps in %.0f s), holding manual focus at %s",
            r.raw, FocusRangeClamp.FALLBACK_CLAMPS, FocusRangeClamp.FALLBACK_WINDOW_MS / 1000.0, FocusRangeClamp.metres(diopters))

    /** Android: the clamp or the manual hold ended. */
    fun released(r: FocusRange, why: String): String = "[FOCUS_RANGE] ${r.raw}: back to continuous autofocus ($why)"

    /** Android, once per camera: the range is not offered (UNCALIBRATED distances, or no manual focus). */
    fun unsupported(camera: String, calibration: Int?, manualFocus: Boolean): String =
        "[FOCUS_RANGE] not offered on camera $camera: focus distance calibration ${calibrationWord(calibration)}, manual focus ${if (manualFocus) "yes" else "no"}"

    fun calibrationWord(c: Int?): String = when (c) {
        0 -> "uncalibrated"; 1 -> "approximate"; 2 -> "calibrated"; null -> "not reported"; else -> "unknown ($c)"
    }
}
