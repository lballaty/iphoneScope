// File: android/app/src/main/java/com/searchingfool/justscope/CameraSettings.kt
// Description: The settings a user sets in justScope Android and that survive closing the app, as on the
//              iPhone: zoom, focus (auto or a manual distance), exposure (auto with EV, or manual ISO and
//              shutter), white-balance lock, timer, grid and the open tab. toMap()/fromMap() are pure so they
//              can be unit-tested; SettingsStore writes them to SharedPreferences. Values read back are clamped
//              to the current camera's limits by CameraController, not here.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               scopemodeandroid): cameraMode, key "scopeMode" (Scope / No scope, E23; missing = Scope), zoom may go below 1x (No scope's
//               ultra wide; CameraController clamps it to the mode's range)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/noscopequality): ScopeModeStore, each mode's kept camera settings and selected configuration
//               (ScopeModeSettings.kt; operator 2026-12-30: Scope's Action carried into No scope)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): aspectRatio, key "aspectRatio" (photos only, AspectRatio.kt; missing or unknown = 4:3)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): metering (per mode, configurations), bracketShots / bracketStepThirds (Single's
//               bracketing), zebraLevel (per phone)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): videoStabilization is no longer a Shoot More… change of its own (the video settings,
//               VideoControls.kt, read it once and own the stabilisation now)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and Sharpest from before the press (J11, PreRoll.kt)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a): ISO Auto in manual exposure (isoAuto, key "isoAuto") and its ceiling
//               (isoCeiling, key "isoCeiling", 0 = Max, default 1600; J14 Design/Shutter-Priority.md), saved per mode with
//               the other camera settings; the Slowest list now Any, 1/15 … 1/2000 s (SlowShutterRules.SLOWEST_CHOICES);
//               exposureNs may be up to 30 s in manual exposure (slow shutter J3, a Long exposure beyond the camera's longest)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14 Android): bracketMerge (key "bracketMerge", Merge bracket) and
//               focusBracketShots (key "focusBracketShots", 0 = off, 3 / 5 / 9), read into `bracket`
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb): macro (key "macro", missing = off) and focusRange (key "focusRange",
//               missing or unknown = full), No scope camera settings saved per mode and in configurations (J16/J17,
//               MacroRules.kt); the Focus tab's More… card reports a range other than Full
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): aspectRatio absent = the mode's default (Scope Auto, No scope 4:3), a stored
//               value kept; the default settings (Scope) have Auto

package com.searchingfool.justscope

import android.content.Context

enum class FocusMode { AUTO, MANUAL }
enum class ExposureMode { AUTO, MANUAL }
/** What a tap on the picture sets at that spot (as on the iPhone): focus and exposure, focus only, or exposure only. */
enum class TapMode { FOCUS_EXPOSURE, FOCUS, EXPOSURE }

data class CameraSettings(
    /** Scope or No scope (ScopeMode.kt, plan E23). Part of every configuration, so a preset records its mode. */
    val cameraMode: CameraMode = CameraMode.SCOPE,
    val zoom: Float = 1f,
    val focusMode: FocusMode = FocusMode.AUTO,
    /** Manual focus distance in diopters (0 = infinity). */
    val focusDiopters: Float = 0f,
    val exposureMode: ExposureMode = ExposureMode.AUTO,
    /** Exposure compensation in camera steps (see CONTROL_AE_COMPENSATION_STEP). */
    val evIndex: Int = 0,
    val iso: Int = 100,
    val exposureNs: Long = 10_000_000L,
    val wbLocked: Boolean = false,
    /** 0 = off, 2/5 s, or STEADY (wait until the scope is still); the iPhone's choices. */
    val timerSeconds: Int = 2,
    val grid: Boolean = true,
    /** Index into TABS; 0 = Focus, the iPhone's first tab. */
    val tab: Int = 0,
    val tapMode: TapMode = TapMode.FOCUS_EXPOSURE,
    val peaking: Boolean = false,
    val exposureWarnings: Boolean = false,
    val nightMode: Boolean = false,
    /** The theme in use when Night (nightMode) is off: a ready-made id or one of the user's own (Themes.kt). */
    val themeId: String = ThemeCatalog.STANDARD,
    val loupe: Boolean = false,
    /** Centre of the loupe's area in the upright picture, 0..1. */
    val loupeX: Float = 0.5f,
    val loupeY: Float = 0.5f,
    val fullScreen: Boolean = false,
    // Colour tab: white balance (Auto / Lock = wbLocked / Manual) and picture adjustments.
    val wbManual: Boolean = false,
    val wbKelvin: Int = 5500,
    val wbTint: Int = 0,
    val colourView: Int = 0,          // 0 = White balance, 1 = Picture
    val haze: Int = 0,
    val detail: Int = 0,
    val contrast: Int = 0,
    val shadows: Int = 0,
    val highlights: Int = 0,
    /** Live picture shows the adjustments (Enhanced) or not (Original). Photos are always adjusted. */
    val enhancedView: Boolean = true,
    // Shoot tab.
    val shootMode: ShootMode = ShootMode.SINGLE,
    val burstShots: Int = 10,
    val burstKeep: Int = 3,
    /** Also save a RAW (DNG) file: Single mode at 1x only, on cameras that offer RAW. */
    val raw: Boolean = false,
    val videoStabilization: Boolean = true,
    // Repeat (interval shooting).
    val repeatOn: Boolean = false,
    val repeatEvery: Int = 10,
    val repeatShots: Int = 30,
    val repeatMinutes: Int = 0,
    // iPhone defaults (RepeatRun.swift): stop at 20 % battery, make a timelapse.
    val repeatBattery: Int = 20,
    val repeatTimelapse: Boolean = true,
    val repeatFps: Int = 15,
    /** Repeat's "Star trails (lighten)": off by default, as on the iPhone. */
    val repeatTrails: Boolean = false,
    // Motion trigger: sensitivity (Off by default, as on the iPhone), and whether it is watching. Armed is kept, so
    // an armed phone starts watching as soon as the app opens (as on the iPhone).
    val trigger: TriggerSensitivity = TriggerSensitivity.OFF,
    val armed: Boolean = false,
    /** Auto exposure: slowest shutter allowed for photos (0 = any), ISO rises instead (as on the iPhone). */
    val slowestNs: Long = 0,
    /** Single photos with less processing, so the next can follow sooner (a little more grain). */
    val fastShutter: Boolean = false,
    /** Burst from the live frames (~30 a second, live resolution) instead of full-size photos. */
    val highSpeedBurst: Boolean = false,
    /** Seconds of live frames kept and saved with a Single or Burst shot (0 = off). */
    val preCaptureS: Float = 0f,
    /** "Sharpest from before the press" (J11): Burst and Single with Fast shutter save the sharpest live frame of the last second. */
    val preCaptureBest: Boolean = false,
    /** Video pre-roll in seconds (J11, PreRollRules.CHOICES; 0 = off, the default). */
    val preRollS: Int = 0,
    /** Exposure locked (Lock AE), kept between launches as on the iPhone. */
    val aeLocked: Boolean = false,
    /** Screen off (tap to show), kept between launches as on the iPhone. */
    val screenOff: Boolean = false,
    /** Lucky mode's target (Shoot → More…): Moon by default, as on the iPhone. */
    val luckyTarget: LuckyImaging.Target = LuckyImaging.Target.MOON,
    /** Stack's frame count (Shoot → More…): 12 is the normal Stack, 50–300 a long astro stack (LongStack.FRAME_CHOICES). */
    val stackFrames: Int = 12,
    /** Edge protection 0..10 (0 = off), in the picture More… card: keeps Detail and the tone curve from drawing halos. */
    val edgeProtection: Int = 0,
    /** Bright view: the live picture brightened by 0..4 stops (screen only, never photos); kept between launches. */
    val brightView: Int = 0,
    /**
     * Photos' aspect ratio (AspectRatio.kt): photos are cropped when saved; video and timelapse keep the whole picture.
     * Auto by default (the default mode is Scope; build 13 Android hold); No scope's default is 4:3 (photoDefault,
     * fromMap with a No scope mode and no stored value).
     */
    val aspectRatio: AspectRatio = AspectRatio.AUTO,
    /** Metering choice (Metering.kt): a camera setting of each mode and in configurations; Whole picture by default. */
    val metering: MeteringMode = MeteringMode.WHOLE,
    /** Exposure bracketing, a Single drive option (Bracketing.kt): photos per press (0 = off, 3, 5) and step in 1/3 EV. */
    val bracketShots: Int = 0,
    val bracketStepThirds: Int = 3,
    /** Merge bracket (E3): one merged photo after an exposure bracket (a preference kept while the bracket is off). */
    val bracketMerge: Boolean = false,
    /** Focus bracket (E14): 0 = off, 3, 5 or 9 photos; never together with the exposure bracket (BracketSettings.clamped). */
    val focusBracketShots: Int = 0,
    /** Zebra level of the exposure warnings (ZebraLevel.kt), per phone: 100 / 98 / 95 / 90 %. */
    val zebraLevel: Int = ZebraLevel.STANDARD,
    /** Manual exposure with ISO Auto (shutter priority, J14): the shutter is the user's, the app picks ISO within the ceiling. */
    val isoAuto: Boolean = false,
    /** ISO Auto's ceiling: 400, 800, 1600, 3200 or 0 = Max (the camera's highest); default 1600. */
    val isoCeiling: Int = SlowShutterRules.DEFAULT_CEILING_SETTING,
    /** Macro (J16, MacroRules.kt): No scope only; Scope never applies it (and keeps it off in its own settings). */
    val macro: Boolean = false,
    /** Autofocus range limit (J17): Full / Near / Far, No scope only; with Macro on, Near is in effect. */
    val focusRange: FocusRange = FocusRange.FULL,
) {
    val bracket get() = BracketSettings(bracketShots, bracketStepThirds, if (bracketMerge) true else null,
        focusBracketShots.takeIf { it > 0 }).clamped()
    val repeatPlan get() = RepeatPlan(repeatEvery, repeatShots, repeatMinutes, repeatBattery, repeatTimelapse, repeatFps, repeatTrails).normalised()
    val burst get() = BurstSettings(burstShots, burstKeep).clamped()
    val adjustments get() = Adjustments(haze, detail, contrast, shadows, highlights, edgeProtection)

    /**
     * What in a tab's More… card is not at its usual value (iPhone ControlPanel.hiddenChanges), in English for the
     * log; the card's button shows a yellow dot while this is not empty.
     */
    fun hiddenChanges(tab: String, darkKept: Boolean): List<String> = buildList {
        val d = CameraSettings()
        when (tab) {
            "Shoot" -> {
                if (raw) add("RAW on")
                // (Video stabilisation is in the video settings now, VideoSettings.kt; the old switch only feeds them.)
                if (fastShutter) add("fast shutter on")
                if (burstShots != d.burstShots || burstKeep != d.burstKeep) add("burst size or keep count changed")
                if (highSpeedBurst) add("high-speed burst on")
                if (preCaptureS > 0f) add("pre-capture on")
                if (preCaptureBest) add("sharpest from before the press on")
                if (preRollS > 0) add("video pre-roll $preRollS s")
                if (stackFrames != d.stackFrames) add("stack frames $stackFrames")
                if (darkKept) add("dark frames kept")
                if (luckyTarget != d.luckyTarget) add("Lucky target ${luckyTarget.name}")
                if (aspectRatio != AspectRatio.defaultFor(cameraMode.key)) add("aspect ratio ${aspectRatio.recordName}")
                if (bracket.isOn || bracket.isFocusOn) add("bracketing ${bracket.summary}")
            }
            "Focus" -> if (focusRange != FocusRange.FULL) add("focus range ${focusRange.raw}")
            // (Manual white balance is on the Colour panel itself on Android, not in its More… card.)
            "Colour" -> {
                if (detail != 0 || contrast != 0 || shadows != 0 || highlights != 0 || edgeProtection != 0) add("picture adjustments")
            }
        }
    }

    fun toMap(): Map<String, Any> = mapOf(
        CameraMode.SETTINGS_KEY to cameraMode.key,
        "zoom" to zoom,
        "focusMode" to focusMode.name,
        "focusDiopters" to focusDiopters,
        "exposureMode" to exposureMode.name,
        "evIndex" to evIndex,
        "iso" to iso,
        "exposureNs" to exposureNs,
        "wbLocked" to wbLocked,
        "timerSeconds" to timerSeconds,
        "grid" to grid,
        "tab" to tab,
        "tapMode" to tapMode.name,
        "peaking" to peaking,
        "exposureWarnings" to exposureWarnings,
        "nightMode" to nightMode,
        "themeId" to themeId,
        "loupe" to loupe,
        "loupeX" to loupeX,
        "loupeY" to loupeY,
        "fullScreen" to fullScreen,
        "wbManual" to wbManual,
        "wbKelvin" to wbKelvin,
        "wbTint" to wbTint,
        "colourView" to colourView,
        "haze" to haze,
        "detail" to detail,
        "contrast" to contrast,
        "shadows" to shadows,
        "highlights" to highlights,
        "enhancedView" to enhancedView,
        "shootMode" to shootMode.name,
        "burstShots" to burstShots,
        "burstKeep" to burstKeep,
        "raw" to raw,
        "videoStabilization" to videoStabilization,
        "repeatOn" to repeatOn,
        "repeatEvery" to repeatEvery,
        "repeatShots" to repeatShots,
        "repeatMinutes" to repeatMinutes,
        "repeatBattery" to repeatBattery,
        "repeatTimelapse" to repeatTimelapse,
        "repeatFps" to repeatFps,
        "repeatTrails" to repeatTrails,
        "trigger" to trigger.name,
        "armed" to armed,
        "slowestNs" to slowestNs,
        "fastShutter" to fastShutter,
        "highSpeedBurst" to highSpeedBurst,
        "preCaptureS" to preCaptureS,
        "preCaptureBest" to preCaptureBest,
        "preRollS" to preRollS,
        "aeLocked" to aeLocked,
        "screenOff" to screenOff,
        "luckyTarget" to luckyTarget.name,
        "stackFrames" to stackFrames,
        "edgeProtection" to edgeProtection,
        "brightView" to brightView,
        // Always in the live settings and a mode's kept ones (so the Photo default puts 4:3 back); a configuration
        // stores it only when not 4:3 (SetupsModel.configOf).
        AspectRatio.KEY to aspectRatio.raw,
        MeteringMode.KEY to metering.raw,
        BracketSettings.SHOTS_KEY to bracketShots,
        BracketSettings.STEP_KEY to bracketStepThirds,
        BracketSettings.MERGE_KEY to bracketMerge,
        BracketSettings.FOCUS_KEY to focusBracketShots,
        ZebraLevel.KEY to zebraLevel,
        "isoAuto" to isoAuto,
        "isoCeiling" to isoCeiling,
        // Always in the live settings and a mode's kept ones; a configuration stores them only when not off / full
        // (SetupsModel.configOf), so older saves compare equal.
        MACRO_KEY to macro,
        FocusRange.KEY to focusRange.raw,
    )

    companion object {
        const val STEADY = -1
        /** Macro's settings key (the same as iOS's SavedCameraSettings.macro). */
        const val MACRO_KEY = "macro"
        /** Lowest zoom kept (No scope's ultra wide is about 0.5x-0.7x); the mode's own range is applied by the camera. */
        const val ZOOM_FLOOR = 0.1f
        /** Slowest choices (J14, as the iPhone): Any, 1/15, 1/30, 1/60, 1/125, 1/250, 1/500, 1/1000, 1/2000 s (ns, 0 = Any). */
        val SLOWEST_CHOICES = SlowShutterRules.SLOWEST_CHOICES_NS
        val PRE_CAPTURE_CHOICES = listOf(0f, 0.5f, 1f, 1.5f, 2f)
        const val LOUPE_SCALE = 4f
        /** Bright view's most stops (iPhone BrightView.range 0...4). */
        const val BRIGHT_MAX = 4
        /** The Zoom tab's buttons (iPhone ControlPanel zoomPanel), shown up to the camera's limit. */
        val ZOOM_BUTTONS = listOf(1f, 1.5f, 2f, 3f, 4f)
        /** The iPhone's timer choices: Off, 2 s, 5 s, Steady. */
        val TIMER_CHOICES = listOf(0, 2, 5, STEADY)
        /** The iPhone's tab order (ControlPanel.swift), Focus first. */
        val TABS = listOf("Focus", "Exposure", "Colour", "Zoom", "Shoot")

        /** Rebuilds settings from stored values; anything missing or of the wrong type falls back to the default. */
        fun fromMap(m: Map<String, *>): CameraSettings {
            val d = CameraSettings()
            fun <T> get(key: String, def: T, conv: (Any) -> T?): T = m[key]?.let { runCatching { conv(it) }.getOrNull() } ?: def
            return CameraSettings(
                // Missing (saved before E23) or unknown: Scope, so nothing changes for existing users.
                cameraMode = CameraMode.of(m[CameraMode.SETTINGS_KEY]),
                zoom = get("zoom", d.zoom) { (it as Number).toFloat() }.coerceAtLeast(ZOOM_FLOOR),
                focusMode = get("focusMode", d.focusMode) { FocusMode.valueOf(it as String) },
                focusDiopters = get("focusDiopters", d.focusDiopters) { (it as Number).toFloat() }.coerceAtLeast(0f),
                exposureMode = get("exposureMode", d.exposureMode) { ExposureMode.valueOf(it as String) },
                evIndex = get("evIndex", d.evIndex) { (it as Number).toInt() },
                iso = get("iso", d.iso) { (it as Number).toInt() }.coerceAtLeast(1),
                exposureNs = get("exposureNs", d.exposureNs) { (it as Number).toLong() }.coerceAtLeast(1L),
                wbLocked = get("wbLocked", d.wbLocked) { it as Boolean },
                timerSeconds = get("timerSeconds", d.timerSeconds) { (it as Number).toInt() }
                    .let { if (it in TIMER_CHOICES) it else d.timerSeconds },
                grid = get("grid", d.grid) { it as Boolean },
                tab = get("tab", d.tab) { (it as Number).toInt() }.coerceIn(0, TABS.size - 1),
                tapMode = get("tapMode", d.tapMode) { TapMode.valueOf(it as String) },
                peaking = get("peaking", d.peaking) { it as Boolean },
                exposureWarnings = get("exposureWarnings", d.exposureWarnings) { it as Boolean },
                nightMode = get("nightMode", d.nightMode) { it as Boolean },
                themeId = get("themeId", d.themeId) { (it as String).takeIf { id -> id.isNotBlank() && id != ThemeCatalog.NIGHT } },
                loupe = get("loupe", d.loupe) { it as Boolean },
                loupeX = get("loupeX", d.loupeX) { (it as Number).toFloat() }.coerceIn(0f, 1f),
                loupeY = get("loupeY", d.loupeY) { (it as Number).toFloat() }.coerceIn(0f, 1f),
                fullScreen = get("fullScreen", d.fullScreen) { it as Boolean },
                wbManual = get("wbManual", d.wbManual) { it as Boolean },
                wbKelvin = get("wbKelvin", d.wbKelvin) { (it as Number).toInt() }.coerceIn(WhiteBalance.KELVIN_MIN, WhiteBalance.KELVIN_MAX),
                wbTint = get("wbTint", d.wbTint) { (it as Number).toInt() }.coerceIn(-WhiteBalance.TINT_RANGE, WhiteBalance.TINT_RANGE),
                colourView = get("colourView", d.colourView) { (it as Number).toInt() }.coerceIn(0, 1),
                haze = get("haze", d.haze) { (it as Number).toInt() }.coerceIn(0, 2),
                detail = get("detail", d.detail) { (it as Number).toInt() }.coerceIn(0, 10),
                contrast = get("contrast", d.contrast) { (it as Number).toInt() }.coerceIn(-5, 5),
                shadows = get("shadows", d.shadows) { (it as Number).toInt() }.coerceIn(0, 10),
                highlights = get("highlights", d.highlights) { (it as Number).toInt() }.coerceIn(0, 10),
                enhancedView = get("enhancedView", d.enhancedView) { it as Boolean },
                shootMode = get("shootMode", d.shootMode) { ShootMode.valueOf(it as String) },
                burstShots = get("burstShots", d.burstShots) { (it as Number).toInt() }.coerceIn(BurstSettings.SHOTS.first, BurstSettings.SHOTS.last),
                burstKeep = get("burstKeep", d.burstKeep) { (it as Number).toInt() }.coerceIn(0, BurstSettings.KEEP.last),
                raw = get("raw", d.raw) { it as Boolean },
                videoStabilization = get("videoStabilization", d.videoStabilization) { it as Boolean },
                repeatOn = get("repeatOn", d.repeatOn) { it as Boolean },
                repeatEvery = get("repeatEvery", d.repeatEvery) { (it as Number).toInt() }.coerceIn(1, 3600),
                repeatShots = get("repeatShots", d.repeatShots) { (it as Number).toInt() }.coerceIn(0, 9999),
                repeatMinutes = get("repeatMinutes", d.repeatMinutes) { (it as Number).toInt() }.coerceIn(0, 24 * 60),
                repeatBattery = get("repeatBattery", d.repeatBattery) { (it as Number).toInt() }
                    .let { if (it in RepeatPlan.BATTERY_CHOICES) it else d.repeatBattery },
                repeatTimelapse = get("repeatTimelapse", d.repeatTimelapse) { it as Boolean },
                repeatFps = get("repeatFps", d.repeatFps) { (it as Number).toInt() }.let { if (it in RepeatPlan.FPS_CHOICES) it else d.repeatFps },
                repeatTrails = get("repeatTrails", d.repeatTrails) { it as Boolean },
                trigger = get("trigger", d.trigger) { TriggerSensitivity.valueOf(it as String) },
                armed = get("armed", d.armed) { it as Boolean },
                slowestNs = get("slowestNs", d.slowestNs) { (it as Number).toLong() }.let { if (it in SLOWEST_CHOICES) it else d.slowestNs },
                fastShutter = get("fastShutter", d.fastShutter) { it as Boolean },
                highSpeedBurst = get("highSpeedBurst", d.highSpeedBurst) { it as Boolean },
                preCaptureS = get("preCaptureS", d.preCaptureS) { (it as Number).toFloat() }
                    .let { v -> PRE_CAPTURE_CHOICES.minBy { kotlin.math.abs(it - v) } },
                preCaptureBest = get("preCaptureBest", d.preCaptureBest) { it as Boolean },
                preRollS = get("preRollS", d.preRollS) { (it as Number).toInt() }.let { PreRollRules.rounded(it) },
                aeLocked = get("aeLocked", d.aeLocked) { it as Boolean },
                screenOff = get("screenOff", d.screenOff) { it as Boolean },
                luckyTarget = get("luckyTarget", d.luckyTarget) { LuckyImaging.Target.valueOf(it as String) },
                stackFrames = get("stackFrames", d.stackFrames) { (it as Number).toInt() }
                    .let { if (it in LongStack.FRAME_CHOICES) it else d.stackFrames },
                edgeProtection = get("edgeProtection", d.edgeProtection) { (it as Number).toInt() }.coerceIn(0, 10),
                brightView = get("brightView", d.brightView) { (it as Number).toInt() }.coerceIn(0, BRIGHT_MAX),
                // Absent: the mode's default (Scope Auto, No scope 4:3: build 13 Android hold); a stored value is kept.
                aspectRatio = AspectRatio.stored(m[AspectRatio.KEY], CameraMode.of(m[CameraMode.SETTINGS_KEY]).key),
                metering = MeteringMode.from(m[MeteringMode.KEY]),
                bracketShots = get(BracketSettings.SHOTS_KEY, d.bracketShots) { (it as Number).toInt() }
                    .let { BracketSettings(it, 3).clamped().shots },
                bracketStepThirds = get(BracketSettings.STEP_KEY, d.bracketStepThirds) { (it as Number).toInt() }
                    .let { BracketSettings(3, it).clamped().stepThirds },
                bracketMerge = get(BracketSettings.MERGE_KEY, d.bracketMerge) { it as Boolean },
                // A focus bracket turns the exposure bracket off: `bracket` (clamped) lets the focus bracket win.
                focusBracketShots = get(BracketSettings.FOCUS_KEY, d.focusBracketShots) { (it as Number).toInt() }
                    .let { BracketSettings(focusShots = it).clamped().focusShots ?: 0 },
                zebraLevel = ZebraLevel.from(m[ZebraLevel.KEY]),
                isoAuto = get("isoAuto", d.isoAuto) { it as Boolean },
                isoCeiling = get("isoCeiling", d.isoCeiling) { (it as Number).toInt() }
                    .let { if (it in SlowShutterRules.CEILING_SETTINGS) it else d.isoCeiling },
                macro = get(MACRO_KEY, d.macro) { it as Boolean },
                focusRange = FocusRange.from(m[FocusRange.KEY]),
            )
        }
    }
}

object SettingsStore {
    private const val PREFS = "camera-settings"

    fun load(context: Context): CameraSettings =
        CameraSettings.fromMap(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).all)

    fun save(context: Context, s: CameraSettings) {
        val e = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        s.toMap().forEach { (k, v) ->
            when (v) {
                is Float -> e.putFloat(k, v)
                is Int -> e.putInt(k, v)
                is Long -> e.putLong(k, v)
                is Boolean -> e.putBoolean(k, v)
                is String -> e.putString(k, v)
            }
        }
        e.apply()
    }
}

/**
 * Each mode's kept camera settings and selected configuration (ScopeModeSettings: keys, rules), in their own
 * preferences file. The live settings (SettingsStore) stay the current mode's.
 */
object ScopeModeStore {
    private fun prefs(context: Context) = context.getSharedPreferences(ScopeModeSettings.PREFS, Context.MODE_PRIVATE)

    /** [mode]'s kept camera settings, or null when it has none (never left / entered with this build) or they are unreadable. */
    fun kept(context: Context, mode: CameraMode): Map<String, Any>? =
        ScopeModeSettings.decode(prefs(context).getString(ScopeModeSettings.cameraKey(mode), null))

    fun keep(context: Context, mode: CameraMode, s: CameraSettings) {
        prefs(context).edit().putString(ScopeModeSettings.cameraKey(mode), ScopeModeSettings.encode(ScopeModeSettings.cameraSubset(s))).apply()
    }

    fun selected(context: Context, mode: CameraMode): String? = prefs(context).getString(ScopeModeSettings.selectedKey(mode), null)

    fun setSelected(context: Context, mode: CameraMode, name: String?) {
        prefs(context).edit().apply {
            if (name == null) remove(ScopeModeSettings.selectedKey(mode)) else putString(ScopeModeSettings.selectedKey(mode), name)
        }.apply()
    }
}
