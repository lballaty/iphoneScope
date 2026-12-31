// File: android/app/src/main/java/com/searchingfool/justscope/ScopeMode.kt
// Description: Scope / No scope modes (plan E23, design E23-Scope-NoScope-Modes.md; lead's answers 2026-12-29):
//              - CameraMode: the two modes, stored as "scope" / "noScope" (settings key "scopeMode", the names shared with
//                iOS in Design/Scope-Modes.md), Scope for everyone who had the app before (nothing changes until No
//                scope is chosen);
//              - ScopeModeLog: the log lines both platforms write (same words and codes);
//              - ScopeModeRules: what each mode shows and allows (Fit to eyepiece, the scope focus assistant, the
//                eyepiece ring, scope aim, the level, the drift arrow's default, the shake dot's tolerance, the zoom
//                range, the lens lock during runs, when a switch is refused) and the self-check;
//              - LensChoice: the No scope lens buttons (0.5x, 1x, 3x/5x) from the phone's physical lenses behind its
//                logical multi-camera; none (buttons hidden) when the phone shows apps only one back lens;
//              - LevelMath: the No scope level (horizon) from the accelerometer.
//              Research and battery: the lens is chosen by CONTROL_ZOOM_RATIO on the logical multi-camera the app
//              already opens (Android multi-camera API: the camera switches its physical lens itself as the ratio
//              crosses each lens's range, one lens streaming at a time), so No scope costs what Scope costs; no second
//              camera stream, no new per-frame work. The level reads the accelerometer at the UI rate (~16 Hz, the
//              cheapest motion sensor) only while No scope is on and the camera runs.
//              Pure Kotlin (no Android types), unit-tested in ScopeModeTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, scopemodeandroid)
// Created: 2026-12-29
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): LevelMath front/back tilt (operator 2026-12-30: "is there any way to put also a front and
//               back level helper so tilt front and back not just side to side?"): pitchDegrees, isPitchLevel,
//               updatedPitch, from the same gravity reading (no extra sensor)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): LevelMath.scopePitchDegrees / pitchAxis / pitchSourceLine (the scope's elevation in
//               Scope after a calibration) and ScopeLevelCalibration (the ⋯ menu's quick level calibration)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): LaunchFlags.fakeSuggestion / fakeSuggestionAnswer (the device
//               test's diagFakeSuggestion / diagSuggestionAnswer extras, debug builds only); (android-rawgaps):
//               LaunchFlags.fakeFullResolution
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): LaunchFlags.fakeHold (debug extra diagFakeHold)

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** The camera's two modes. [key] is what is stored (settings, configurations, framings, the remote); [logName] is logged. */
enum class CameraMode(val key: String, val logName: String) {
    SCOPE("scope", "Scope"),
    NO_SCOPE("noScope", "No scope");

    val other: CameraMode get() = if (this == SCOPE) NO_SCOPE else SCOPE

    companion object {
        /** The shared settings key (Design/Scope-Modes.md section 1, the same on iOS); absent = Scope. */
        const val SETTINGS_KEY = "scopeMode"

        /** A stored key; anything missing or unknown is Scope (what every phone had before E23). */
        fun of(key: Any?): CameraMode = entries.firstOrNull { it.key == key } ?: SCOPE
    }
}

/** Which physical lens a button (or a zoom) is on. [key]: the shared name (remote, logs, "lensChoice"); [recordName]: the photo's setup record. */
enum class LensKind(val key: String, val recordName: String) {
    ULTRA_WIDE("ultraWide", "ultra wide"), WIDE("wide", "wide"), TELE("telephoto", "telephoto");

    companion object { fun of(key: Any?): LensKind? = entries.firstOrNull { it.key == key } }
}

/** One No scope lens button: the lens and the zoom ratio that selects it on the logical camera. */
data class LensButton(val kind: LensKind, val ratio: Float) {
    val label: String get() = LensChoice.label(ratio)
}

object LensChoice {
    /** A lens this much shorter than the main one is an ultra wide; this much longer a telephoto. */
    const val ULTRA_WIDE_BELOW = 0.8f
    const val TELE_ABOVE = 1.5f
    /** At most two telephoto buttons (e.g. 3x and 10x), the iPhone's limit of lens buttons. */
    const val MAX_TELE = 2

    /** "0.5×", "1×", "2.5×", "5×". */
    fun label(ratio: Float): String {
        val r = (ratio * 10).roundToInt() / 10f
        return (if (r % 1f == 0f) r.toInt().toString() else String.format(java.util.Locale.US, "%.1f", r)) + "×"
    }

    /**
     * The No scope lens buttons from the 35 mm-equivalent focal lengths [eqs] of the physical lenses behind the
     * logical back camera ([mainIndex]: the main lens; see CameraMath.mainLensIndex) and the logical camera's zoom ratio
     * range [ratioMin]..[ratioMax]. The ultra wide is offered only when the ratio range reaches below 1 (the camera
     * really switches to it), at the range's lower end; each telephoto at its focal-length ratio rounded up to the next
     * half (4.7 → 5×, 2.9 → 3×: at or past the ratio where the camera switches to it, as the phone's own camera labels
     * it), when within range. Empty when the phone shows apps a single lens (the buttons are hidden then): the
     * graceful fallback.
     */
    fun buttons(eqs: List<Float>, mainIndex: Int, ratioMin: Float, ratioMax: Float): List<LensButton> {
        if (eqs.size < 2 || mainIndex !in eqs.indices) return emptyList()
        val main = eqs[mainIndex]
        if (main <= 0f) return emptyList()
        val others = eqs.filterIndexed { i, e -> i != mainIndex && e > 0f }
        val out = mutableListOf(LensButton(LensKind.WIDE, 1f))
        if (ratioMin < 0.95f && others.any { it < main * ULTRA_WIDE_BELOW }) {
            out += LensButton(LensKind.ULTRA_WIDE, ratioMin)
        }
        others.filter { it >= main * TELE_ABOVE }.map { kotlin.math.ceil(it / main * 2f - 0.05f) / 2f }.distinct().sorted()
            .filter { it <= ratioMax + 0.001f }.take(MAX_TELE).forEach { out += LensButton(LensKind.TELE, it) }
        return if (out.size < 2) emptyList() else out.sortedBy { it.ratio }
    }

    /** The lens a zoom ratio uses: the button with the highest ratio at or below it (wide when there are no buttons). */
    fun lensAt(zoom: Float, buttons: List<LensButton>): LensKind =
        buttons.filter { it.ratio <= zoom + 0.01f }.maxByOrNull { it.ratio }?.kind
            ?: buttons.minByOrNull { it.ratio }?.kind ?: LensKind.WIDE

    /** The button lit at this zoom (its ratio within 1 %), or null. */
    fun litButton(zoom: Float, buttons: List<LensButton>): LensButton? =
        buttons.firstOrNull { abs(it.ratio - zoom) <= it.ratio * 0.01f + 0.001f }

    /** The ratio of a lens kind on this phone (a scene's lens), or [fallback] when the phone has no such lens. */
    fun ratioFor(kind: LensKind, buttons: List<LensButton>, fallback: Float = 1f): Float =
        buttons.filter { it.kind == kind }.minByOrNull { it.ratio }?.ratio ?: fallback
}

/** RAW (DNG) with a Single photo: only at 1×, the main lens (both modes). */
object RawRule {
    fun allowed(zoom: Float) = abs(zoom - 1f) <= 0.01f
}

/** The mode and lens at a shot's press, carried with its photos into their setup record and caption. */
data class ShotScope(val mode: CameraMode, val lens: LensKind)

/** How the app was launched by the device test tools (MainActivity reads the intent extras; debug builds only). */
object LaunchFlags {
    @Volatile var testLaunch = false
    @Volatile var presetsAfterMounting = false
    /** Smart suggestions (E29): feed the engine this kind's fixed measurements (Suggestion key), as iOS -diagFakeSuggestion. */
    @Volatile var fakeSuggestion: String? = null
    /** … and answer the chip by itself 1 s after it shows (accept / dismiss / neverAgain), as iOS -diagSuggestionAnswer. */
    @Volatile var fakeSuggestionAnswer: String? = null
    /** Build 13: shows the Full resolution choice on a camera without a maximum-resolution mode (layout checks only;
     *  the capture then stays Standard, logged as "the camera refused the maximum-resolution stream"). */
    @Volatile var fakeFullResolution = false
    /** Build 13 leftovers: the camera screen's banner stays this many seconds instead of 2.5 (layout matrix only). */
    @Volatile var messageSeconds: Int? = null
    /**
     * Build 13 phone hold: photos taken as if the phone were held this way (0, 90, 180, 270; PhoneHold), in both modes,
     * so the device test can take "sideways" photos without a person turning the phone. As iOS -diagFakeHold.
     */
    @Volatile var fakeHold: Int? = null
}

/** The zoom a mode allows. */
data class ZoomBounds(val min: Float, val max: Float) {
    fun clamp(z: Float): Float = z.coerceIn(min, max)
}

object ScopeModeRules {
    /** The shake dot's limits are this much looser in No scope (a hand or a tripod at 1x, not a 40x scope; x3 as iOS). */
    const val NO_SCOPE_SHAKE_SCALE = 3f

    /**
     * The zoom range: Scope stays on the main lens (1x up to the main-lens limit, as before E23); No scope uses the
     * logical camera's whole ratio range ([ratioMin]..[ratioMax]) so the camera switches lens itself. Cameras without a
     * zoom ratio (crop or in-app zoom) keep the Scope range in both modes.
     */
    fun zoomBounds(mode: CameraMode, zoomKind: ZoomKind, mainLimit: Float, ratioMin: Float, ratioMax: Float): ZoomBounds {
        val scope = ZoomBounds(1f, maxOf(1f, mainLimit))
        if (mode == CameraMode.SCOPE || zoomKind != ZoomKind.RATIO) return scope
        return ZoomBounds(minOf(1f, ratioMin.coerceAtLeast(0.1f)), maxOf(1f, ratioMax, mainLimit))
    }

    fun showsFitToEyepiece(mode: CameraMode) = mode == CameraMode.SCOPE
    fun showsScopeFocus(mode: CameraMode) = mode == CameraMode.SCOPE
    /** Eyepiece-circle metering, histogram and blown areas inside the circle: Scope only (No scope: whole frame). */
    fun readsEyepieceRing(mode: CameraMode) = mode == CameraMode.SCOPE
    fun showsAimCalibration(mode: CameraMode) = mode == CameraMode.SCOPE
    /** The level (horizon) indicator and its front/back tilt: Q4 put it in No scope; both modes since operator 2026-12-30 ("I dont
     *  see the tilt and horizon helper in the scope mode"). On a scope it reads the eyepiece, the scope's own on a straight one. */
    @Suppress("UNUSED_PARAMETER")
    fun showsLevel(mode: CameraMode) = true
    /** The drift arrow is on by default in Scope and off in No scope (Q3); each mode keeps its own switch. */
    fun driftArrowDefault(mode: CameraMode) = mode == CameraMode.SCOPE
    fun shakeScale(mode: CameraMode) = if (mode == CameraMode.NO_SCOPE) NO_SCOPE_SHAKE_SCALE else 1f

    /**
     * Q9: finishing mounting opens the mode's preset list on every normal launch; on a test launch (the device tools pass
     * diagTestLaunch, debug builds only) only when the test asks for it (diagPresetsAfterMounting, the layout matrix),
     * because the other device suites turn mounting off and go straight on to the shutter. As iOS's -diagPresetsAfterMounting.
     */
    fun presetsAfterMounting(testLaunch: Boolean, askedByTest: Boolean) = !testLaunch || askedByTest

    /** Lens changes are blocked during a run in No scope, so a Burst, Stack, Lucky run, video or Repeat never jumps lens. */
    fun lensLocked(mode: CameraMode, running: Boolean) = mode == CameraMode.NO_SCOPE && running

    /**
     * Why a mode switch is refused now (the shared reason word for the log line), or null (Design/Scope-Modes.md section
     * 5, iOS ScopeModeRules.refusal, same order and words): mounting, a video, Repeat, a long stack or Lucky run, a
     * photo being taken, photos still being processed and saved, a timer counting down, the motion trigger armed. A
     * running scope focus assistant does not refuse it: the switch stops it.
     */
    fun switchRefusal(mounting: Boolean, capturing: Boolean, recording: Boolean, repeating: Boolean, astro: Boolean,
                      countdown: Boolean, savesPending: Boolean = false, armed: Boolean = false): String? = when {
        mounting -> "mounting"
        recording -> "recording"
        repeating -> "repeating"
        astro -> "long stack"
        capturing -> "capturing"
        savesPending -> "saving"
        countdown -> "timer"
        armed -> "armed"
        else -> null
    }

    /**
     * The self-check after each switch and at launch (design section 8): in No scope Fit to eyepiece and the scope focus
     * helper are hidden and no ring is used; in Scope the lens is the main one (zoom within the main-lens range).
     * Returns the failures (empty = PASS).
     */
    fun selfCheck(mode: CameraMode, fitShown: Boolean, scopeFocusShown: Boolean, scopeFocusRunning: Boolean, ringUsed: Boolean,
                  zoom: Float, mainLimit: Float): List<String> = buildList {
        if (mode == CameraMode.NO_SCOPE) {
            if (fitShown) add("Fit to eyepiece shown in No scope")
            if (scopeFocusShown) add("scope focus assistant offered in No scope")
            if (scopeFocusRunning) add("scope focus assistant running in No scope")
            if (ringUsed) add("eyepiece ring metering in use in No scope")
        } else {
            if (zoom < 0.999f) add("zoom %.2f is below 1x (not the main lens) in Scope".format(java.util.Locale.US, zoom))
            if (zoom > maxOf(1f, mainLimit) + 0.001f) add("zoom %.2f is past the main lens's limit %.2f in Scope".format(java.util.Locale.US, zoom, mainLimit))
        }
    }

}

/**
 * The always-on log lines, in the words and codes both platforms write (Design/Scope-Modes.md section 6). Names the
 * person typed never appear: a configuration is "‹text N›" (its place in the list).
 */
object ScopeModeLog {
    private fun f2(v: Float) = String.format(java.util.Locale.US, "%.2f", v)
    private fun s2(ms: Long) = String.format(java.util.Locale.US, "%.2fs", ms / 1000.0)
    private fun zooms(b: List<LensButton>) = b.joinToString(", ", "[", "]") { LensChoice.label(it.ratio).removeSuffix("×") }

    fun launch(mode: CameraMode, saved: String?) = "scope mode: at launch [SCOPE_MODE_LAUNCH] mode=${mode.key} (saved: ${saved ?: "none"})"
    fun switched(from: CameraMode, to: CameraMode, by: String, lens: LensKind, zoom: Float) =
        "scope mode: switched [SCOPE_MODE_SWITCH] ${from.key} -> ${to.key} by=$by lens=${lens.key} zoom=${f2(zoom)}"
    fun refused(to: CameraMode, by: String, reason: String) = "scope mode: refused [SCOPE_MODE_REFUSED] to=${to.key} by=$by reason=$reason"
    /** Android: the logical camera (one in both modes; No scope widens its zoom range), its lenses and buttons. */
    fun camera(mode: CameraMode, device: String, lenses: List<LensKind>, buttons: List<LensButton>, raw: Boolean, tookMs: Long) =
        "scope mode: camera [SCOPE_MODE_CAMERA] mode=${mode.key} device=$device lenses=${lenses.joinToString(", ", "[", "]") { it.key }} " +
            "buttons=${zooms(buttons)} wideFactor=1.00 raw=${if (raw) "yes" else "no"} took=${s2(tookMs)}"
    fun lens(from: LensKind, to: LensKind, zoom: Float, tookMs: Long, mode: CameraMode) =
        "scope mode: lens [SCOPE_MODE_LENS] ${from.key} -> ${to.key} zoom=${f2(zoom)} took=${s2(tookMs)} mode=${mode.key}"
    fun lensLock(locked: Boolean, why: String, lens: LensKind, mode: CameraMode) =
        "scope mode: lens switching [SCOPE_MODE_LENS_LOCK] ${if (locked) "locked" else "automatic"} ($why) lens=${lens.key} mode=${mode.key}"
    fun migration(configsMarked: Int, configsKept: Int, framingsMarked: Int, framingsKept: Int) =
        "scope mode: migration [SCOPE_MODE_MIGRATION] v1 – configurations: $configsMarked marked scope, $configsKept kept; " +
            "framings: $framingsMarked marked scope, $framingsKept kept"
    fun preset(index: Int, mode: CameraMode, from: CameraMode) =
        "scope mode: preset [SCOPE_MODE_PRESET] “‹text $index›” is ${mode.key}: switching from ${from.key}"
    fun presetsAfterMounting(mode: CameraMode, phone: String, rows: Int) =
        "scope mode: presets after mounting [SCOPE_MODE_PRESETS_AFTER_MOUNTING] mode=${mode.key} phone=$phone rows=$rows"
    fun selfCheck(pass: Boolean, mode: CameraMode, fitShown: Boolean, focusHelperShown: Boolean, ringOn: Boolean, camera: String,
                  failures: List<String> = emptyList()) =
        "scope mode: SELF-CHECK ${if (pass) "PASS" else "FAIL"} [SCOPE_MODE_SELF_CHECK] mode=${mode.key} fit=${if (fitShown) "shown" else "hidden"} " +
            "focusHelper=${if (focusHelperShown) "shown" else "hidden"} ring=${if (ringOn) "on" else "off"} camera=$camera" +
            if (failures.isEmpty()) "" else " failures=${failures.joinToString("; ")}"
}

/**
 * The No scope level (horizon), from gravity; the iPhone's ScopeLevel (review 2026-12-29). The app's screen is
 * portrait-only, so the phone's whole roll is published (0 upright, +90 turned a quarter clockwise, i.e. held sideways)
 * and the line is drawn turned by minus it: it then lies along the real horizon held upright or sideways. The number
 * shown is the tilt from the nearest level orientation.
 */
object LevelMath {
    /** Within this many degrees (of the nearest quarter turn) the line shows as level. */
    const val LEVEL_WITHIN_DEG = 1.0
    /** The published roll moves in steps this size, so the line redraws only on a visible change. */
    const val STEP_DEG = 0.5
    /** Hysteresis: a new step only once the reading is this far past the step's half (a tremor at the edge does not flicker). */
    const val BAND_DEG = 0.2

    /**
     * The phone's roll in degrees, positive turned clockwise as the person sees the screen, from the accelerometer's
     * x/y/z (m/s², device axes; Android's x points right, so a clockwise turn gives negative x). Null when the phone lies
     * nearly flat (pointing up or down: no horizon).
     */
    fun rollDegrees(ax: Float, ay: Float, az: Float): Double? {
        val g = sqrt((ax * ax + ay * ay + az * az).toDouble())
        if (g < 1e-3) return null
        if (abs(az) / g > 0.85) return null
        return normalised(-Math.toDegrees(atan2(ax.toDouble(), ay.toDouble())))
    }

    /** −180..180. */
    fun normalised(rollDeg: Double): Double {
        if (!rollDeg.isFinite()) return 0.0
        var r = rollDeg % 360.0
        if (r > 180) r -= 360 else if (r <= -180) r += 360
        return r
    }

    /** The tilt from level whichever way the phone is held (upright or sideways): −45..45 degrees. */
    fun tilt(rollDeg: Double): Double = if (!rollDeg.isFinite()) 0.0 else rollDeg - Math.round(rollDeg / 90.0) * 90.0

    fun isLevel(rollDeg: Double) = abs(tilt(rollDeg)) < LEVEL_WITHIN_DEG

    /** The roll in [STEP_DEG] steps. */
    fun shown(rollDeg: Double): Double = (normalised(rollDeg) / STEP_DEG).roundToInt() * STEP_DEG

    /** The next published roll from the one shown and a new reading: unchanged until the reading leaves the step's half plus [BAND_DEG]. */
    fun updated(shownRoll: Double?, rollDeg: Double): Double {
        val r = normalised(rollDeg)
        if (shownRoll == null) return shown(r)
        return if (abs(normalised(r - shownRoll)) >= STEP_DEG / 2 + BAND_DEG) shown(r) else shownRoll
    }

    /** How far the line is drawn turned (degrees, clockwise positive as Compose's rotationZ): minus the roll. */
    fun lineRotation(rollDeg: Double): Double = -rollDeg

    // ---- Front/back tilt (operator 2026-12-30): where the camera points, up or down, from the same gravity reading. ----

    /** Within this many degrees of horizontal the camera shows as pointing level. */
    const val PITCH_LEVEL_WITHIN_DEG = 1.0

    /**
     * The back camera's elevation in degrees, positive pointing up, from the accelerometer's x/y/z (m/s², device axes).
     * Android's accelerometer reads the reaction to gravity (lying flat, screen up: z = +9.81), and the back camera looks
     * along the device's −z axis, so elevation = asin(−z / |a|). The same held upright or sideways (it does not use x or
     * y). Null when there is no reading.
     */
    fun pitchDegrees(ax: Float, ay: Float, az: Float): Double? {
        val g = sqrt((ax * ax + ay * ay + az * az).toDouble())
        if (g < 1e-3) return null
        return Math.toDegrees(asin((-az / g).coerceIn(-1.0, 1.0)))
    }

    fun isPitchLevel(pitchDeg: Double) = abs(pitchDeg) < PITCH_LEVEL_WITHIN_DEG

    /** The next published pitch from the one shown and a new reading: [STEP_DEG] steps with the same [BAND_DEG] as [updated]
     *  (no wrap-around: −90..90). */
    fun updatedPitch(shownPitch: Double?, pitchDeg: Double): Double {
        val p = if (pitchDeg.isFinite()) pitchDeg.coerceIn(-90.0, 90.0) else 0.0
        val stepped = (p / STEP_DEG).roundToInt() * STEP_DEG
        if (shownPitch == null) return stepped
        return if (abs(p - shownPitch) >= STEP_DEG / 2 + BAND_DEG) stepped else shownPitch
    }

    // ---- The scope's own elevation after "Calibrate scope level" (feat/scopelevelcal, the iPhone's ScopePitch) ----

    /**
     * The scope's elevation in degrees from the same accelerometer reading and the scope's axis in the phone's frame
     * (AimCalibration x, y, z): elevation = asin((axis · a) / (|axis| |a|)), the accelerometer reading "up". The camera's
     * own axis (0, 0, −1) gives [pitchDegrees]. No extra sensor. Null without a usable reading or axis.
     */
    fun scopePitchDegrees(ax: Float, ay: Float, az: Float, axis: DoubleArray): Double? {
        if (axis.size != 3) return null
        val g = sqrt((ax * ax + ay * ay + az * az).toDouble())
        val n = sqrt(axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2])
        if (g < 1e-3 || n < 1e-9 || !g.isFinite() || !n.isFinite()) return null
        return Math.toDegrees(asin(((axis[0] * ax + axis[1] * ay + axis[2] * az) / (g * n)).coerceIn(-1.0, 1.0)))
    }

    /** The scope's axis the tilt reading uses: the calibration's in Scope, none in No scope (the calibration is ignored). */
    fun pitchAxis(mode: CameraMode, calibration: AimCalibration?): DoubleArray? =
        calibration?.takeIf { mode == CameraMode.SCOPE }?.let { doubleArrayOf(it.x, it.y, it.z) }

    /** The log line for which elevation the reading shows (written once per change). */
    fun pitchSourceLine(calibrated: Boolean, offsetDeg: Double?, mode: CameraMode): String = when {
        calibrated -> String.format(java.util.Locale.US, "front/back tilt: the scope's elevation (calibrated, eyepiece at %.1f° to the scope)", offsetDeg ?: 0.0)
        mode == CameraMode.SCOPE -> "front/back tilt: the phone camera's elevation (scope level not calibrated)"
        else -> "front/back tilt: the phone camera's elevation (No scope, any calibration ignored)"
    }
}

/**
 * The ⋯ menu's "Calibrate scope level" (operator 2026-12-30: "calibration should be quickly available from main menu"; the
 * iPhone's ScopeLevelCalibration): the scope pointed level and held still for [HOLD_SECONDS] while a countdown runs, then
 * the level method from the last second of accelerometer readings (ScopeAim.calibrateLevelFromGravity, 3° spread rule).
 * Scope only.
 */
object ScopeLevelCalibration {
    const val HOLD_SECONDS = 3
    const val MENU_TAG = "menu-calibrate-level"

    fun offered(mode: CameraMode) = mode == CameraMode.SCOPE

    /** 3, 2, 1. */
    val countdown: List<Int> get() = (HOLD_SECONDS downTo 1).toList()

    fun startedLine(source: String) = "scope level calibration: started from $source, hold still $HOLD_SECONDS s"
    fun cancelledLine(source: String) = "scope level calibration: cancelled ($source)"
    fun succeededLine(source: String, offsetDeg: Double, spreadDeg: Double?) = String.format(java.util.Locale.US,
        "scope level calibration: succeeded (%s): eyepiece at %.1f° to the scope, spread %s", source, offsetDeg,
        spreadDeg?.let { String.format(java.util.Locale.US, "%.1f°", it) } ?: "unknown")
    fun failedLine(source: String, reason: String, spreadDeg: Double?) = String.format(java.util.Locale.US,
        "scope level calibration: failed (%s): %s, spread %s (limit %.0f°)", source, reason,
        spreadDeg?.let { String.format(java.util.Locale.US, "%.1f°", it) } ?: "unknown", ScopeAim.MAX_SPREAD_DEG)
}
