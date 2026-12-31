// File: android/app/src/main/java/com/searchingfool/justscope/ScopeModeSettings.kt
// Description: Each mode keeps its own last camera settings, and No scope's photos are taken at the camera's full
//              quality (operator 2026-12-30, iPhone 13, build 12: "the image when I use no scope is not good - in fact it
//              is much worse than when I use the standard iphone camera", "I see now it was automatically set to action").
//              Evidence (iOS device log): one shared "last settings" carried Scope's Action settings (Burst 15 keep 3,
//              fast shutter, 1/1000 s limit, pre-capture, manual white balance, zoom 2x, shadows 1 / highlights 4) into
//              No scope. Android kept one CameraSettings for both modes the same way.
//              Android port of the iPhone's DigiScope/ScopeModeSettings.swift (same names, rules and log lines):
//                - ScopeModeSettings: the storage keys per mode, which settings are camera settings (per mode) and which
//                  are the phone's screen options (shared), where a mode's settings come from on entry (its own last
//                  ones, else the plain "Photo" default for No scope, else Scope's current values as before), the Photo
//                  default itself, what differs from it, the selected configuration per mode;
//                - PhotoQuality: what a shot asks the camera for (Camera2: TEMPLATE_STILL_CAPTURE with
//                  NOISE_REDUCTION_MODE / EDGE_MODE HIGH_QUALITY, no zero-shutter-lag frame, JPEG 100 in a No scope Single
//                  without fast shutter; the CameraX CAPTURE_MODE_MAXIMIZE_QUALITY equivalent) and the per-shot log line;
//                - ScopeModeSettingsLog: the always-on log lines (SCOPE_MODE_SETTINGS).
//              Pure Kotlin (org.json only, real in the JVM tests), unit-tested in ScopeModeSettingsTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/noscopequality)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): photos' aspect ratio kept per mode (kept settings without it read as 4:3), in the
//               Photo-default differences and the summary line
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): metering and bracketing per mode (kept settings from before: Whole picture, off);
//               the zebra level is a screen option shared by both modes
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14 Android): Merge bracket and the focus bracket per mode (kept
//               settings from before: off)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb): Macro and the autofocus range kept per mode (kept settings without
//               them read as off / Full), in the Photo-default differences and the summary line (J16/J17)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): PhotoQuality: Scope Single HIGH_QUALITY explicitly (zero shutter lag kept), Burst FAST
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): kept settings without an aspect ratio read as the mode's default (Scope Auto,
//               No scope 4:3); the Photo default is 4:3; the differences and summary compare with the mode's default

package com.searchingfool.justscope

import org.json.JSONObject
import java.util.Locale

// ---- settings per mode ------------------------------------------------------------------------------------------

object ScopeModeSettings {
    /** The preferences file holding each mode's kept camera settings and selected configuration. */
    const val PREFS = "scope-mode-settings"

    /**
     * A mode's kept camera settings (a JSON object of the camera keys). The live settings ("camera-settings") stay
     * the current mode's; this is what a mode had when it was last left (and No scope's when it was last entered).
     * Absent for Scope on existing phones: then the live settings are Scope's (everything a user had before counts as
     * Scope's, nothing lost). iOS: "cameraSettings" (Scope) / "cameraSettings.noScope".
     */
    fun cameraKey(mode: CameraMode): String = "cameraSettings.${mode.key}"

    /** The configuration selected in each mode (its stored name), so the other mode's "Action" never shows here. */
    fun selectedKey(mode: CameraMode): String = "scopeMode.selected.${mode.key}"

    /**
     * The phone's screen options, shared by both modes (never kept per mode, never reset by the Photo default): grid,
     * tab, theme and night, loupe, timer, peaking, exposure warnings, full screen, Colour view, Bright view, Screen
     * off, video stabilizing, the live picture's Enhanced/Original. The mode itself is not a camera setting either.
     */
    val SHARED_KEYS: Set<String> = setOf(CameraMode.SETTINGS_KEY, "grid", "tab", "nightMode", "themeId", "loupe", "loupeX",
        "loupeY", "timerSeconds", "peaking", "exposureWarnings", "fullScreen", "colourView", "brightView", "screenOff",
        "videoStabilization", "enhancedView", ZebraLevel.KEY)

    /** The camera settings of [s] (everything but the shared screen options and the mode). */
    fun cameraSubset(s: CameraSettings): Map<String, Any> = s.toMap().filterKeys { it !in SHARED_KEYS }

    /** [current] with the camera settings [kept] put back (screen options stay as they are) and the mode set to [mode]. */
    fun restore(current: CameraSettings, kept: Map<String, *>, mode: CameraMode): CameraSettings =
        CameraSettings.fromMap(current.toMap() + keptAspect(kept, mode) + kept.filterKeys { it !in SHARED_KEYS }).copy(cameraMode = mode)

    /**
     * Photos' aspect ratio is a camera setting of each mode (feat/aspectratio): settings kept before it existed have no
     * value, which is the mode's default (Scope Auto, No scope 4:3; never the other mode's ratio carried in).
     */
    private fun keptAspect(kept: Map<String, *>, mode: CameraMode): Map<String, Any> = buildMap {
        if (!kept.containsKey(AspectRatio.KEY)) put(AspectRatio.KEY, AspectRatio.defaultFor(mode.key).raw)
        // Metering and bracketing (build 13) likewise: kept settings from before have Whole picture and no bracket.
        if (!kept.containsKey(MeteringMode.KEY)) put(MeteringMode.KEY, MeteringMode.WHOLE.raw)
        if (!kept.containsKey(BracketSettings.SHOTS_KEY)) put(BracketSettings.SHOTS_KEY, 0)
        // Merge bracket and the focus bracket (E3/E14): kept settings from before have them off.
        if (!kept.containsKey(BracketSettings.MERGE_KEY)) put(BracketSettings.MERGE_KEY, false)
        if (!kept.containsKey(BracketSettings.FOCUS_KEY)) put(BracketSettings.FOCUS_KEY, 0)
        // Macro and the autofocus range (J16/J17) likewise: settings kept before them are Macro off, Full.
        if (!kept.containsKey(CameraSettings.MACRO_KEY)) put(CameraSettings.MACRO_KEY, false)
        if (!kept.containsKey(FocusRange.KEY)) put(FocusRange.KEY, FocusRange.FULL.raw)
    }

    /**
     * The plain Photo default for No scope, as the phone's own camera takes a photo (identical on both platforms): 1x
     * (main lens, no digital crop), continuous autofocus, auto exposure with EV 0, not locked, no slowest-shutter cap,
     * auto white balance, tap = focus + exposure, Single, the default burst, fast shutter off, no high-speed burst, no
     * pre-capture, no RAW, motion trigger off and not armed, Haze / Detail / Contrast / Shadows / Highlights / edge
     * protection all 0 (the photo saved as the camera made it), Lucky and Stack at their defaults. [current]'s screen
     * options stay.
     */
    fun photoDefault(current: CameraSettings): CameraSettings =
        restore(current, cameraSubset(CameraSettings(cameraMode = CameraMode.NO_SCOPE, aspectRatio = AspectRatio.FOUR_THREE)), CameraMode.NO_SCOPE)

    /** Where a mode's settings come from when the camera starts in it or switches to it. */
    enum class Source(val label: String) {
        /** The mode's own last settings. */
        SAVED("its last settings"),
        /** No scope without kept settings: the plain Photo default. */
        PHOTO_DEFAULT("Photo default"),
        /** Scope without kept settings: the app's defaults (a new phone) or, Android, its current values as before. */
        APP_DEFAULT("defaults"),
        /** A configuration loaded with the switch sets everything itself (it wins). */
        CONFIGURATION("the configuration being loaded"),
    }

    fun source(mode: CameraMode, hasSaved: Boolean, loadingConfiguration: Boolean = false): Source = when {
        loadingConfiguration -> Source.CONFIGURATION
        hasSaved -> Source.SAVED
        mode == CameraMode.NO_SCOPE -> Source.PHOTO_DEFAULT
        else -> Source.APP_DEFAULT
    }

    /**
     * The settings on entering [mode] by a switch (not a configuration): its kept camera settings over [current], else
     * the Photo default for No scope, else (Scope without kept settings: a phone that has never left Scope with this
     * build) [current]'s values, as before.
     */
    fun onEntry(mode: CameraMode, current: CameraSettings, kept: Map<String, *>?): Pair<CameraSettings, Source> {
        val src = source(mode, kept != null)
        return when (src) {
            Source.SAVED -> restore(current, kept!!, mode)
            Source.PHOTO_DEFAULT -> photoDefault(current)
            else -> current.copy(cameraMode = mode)
        } to src
    }

    /**
     * At launch: the live settings are the current mode's, except a phone left in No scope before this build (nothing
     * kept for No scope yet: the live values may be Scope's carried in), which starts No scope from the Photo default
     * once. [hasStoredSettings]: the live settings file has values (false on a new phone).
     */
    fun atLaunch(live: CameraSettings, keptForMode: Boolean, hasStoredSettings: Boolean): Pair<CameraSettings, Source> = when {
        live.cameraMode == CameraMode.NO_SCOPE && !keptForMode -> photoDefault(live) to Source.PHOTO_DEFAULT
        live.cameraMode == CameraMode.NO_SCOPE || hasStoredSettings -> live to Source.SAVED
        else -> live to Source.APP_DEFAULT
    }

    /** "Single", "Off": the iPhone's raw values, for the log. */
    private fun word(e: Enum<*>): String = e.name.lowercase(Locale.US).replaceFirstChar { it.titlecase(Locale.US) }

    /** What differs from the Photo default, for the log (the iPhone's words). [evStep]: the camera's EV per step. */
    fun differencesFromPhoto(s: CameraSettings, evStep: Float = 1f / 6): List<String> = buildList {
        val d = photoDefault(s)
        if (kotlin.math.abs(s.zoom - d.zoom) > 0.001f) add(String.format(Locale.US, "zoom %.2f", s.zoom))
        if (s.focusMode != d.focusMode) add("focus locked")
        if (s.exposureMode != d.exposureMode) add("manual exposure")
        if (s.aeLocked != d.aeLocked) add("exposure locked")
        if (s.evIndex != d.evIndex) add(String.format(Locale.US, "bias %.1f", s.evIndex * evStep))
        if (s.slowestNs != d.slowestNs) add("shutter limit")
        if (s.wbLocked || s.wbManual) add("white balance not auto")
        if (s.tapMode != d.tapMode) add("tap")
        if (s.shootMode != d.shootMode) add("mode ${word(s.shootMode)}")
        if (s.fastShutter != d.fastShutter) add("fast shutter")
        if (s.preCaptureS != d.preCaptureS) add("pre-capture")
        if (s.highSpeedBurst != d.highSpeedBurst) add("high-speed burst")
        if (s.raw != d.raw) add("RAW")
        if (s.trigger != d.trigger) add("trigger ${word(s.trigger)}")
        if (s.armed != d.armed) add("armed")
        if (!s.adjustments.isNeutral || s.edgeProtection != 0) add("picture adjusted")
        // As the mode uses it (Auto carried into No scope is 4:3 there, Eyepiece square 1:1).
        AspectRatio.usable(s.aspectRatio, s.cameraMode.key).let { if (it != d.aspectRatio) add("aspect ratio ${it.recordName}") }
        if (s.macro != d.macro) add("macro on")
        if (s.focusRange != d.focusRange) add("focus range ${s.focusRange.raw}")
    }

    /** One line of the camera settings for the log (no names the person typed). */
    fun summary(s: CameraSettings): String = buildList {
        add(String.format(Locale.US, "zoom %.2f", s.zoom))
        add(if (s.focusMode == FocusMode.MANUAL) String.format(Locale.US, "focus manual %.2f D", s.focusDiopters) else "focus auto")
        add(if (s.exposureMode == ExposureMode.MANUAL) "exposure manual ISO ${s.iso} 1/${Math.round(1e9 / s.exposureNs.coerceAtLeast(1))}"
            else "exposure auto EV ${s.evIndex}" + if (s.aeLocked) " locked" else "")
        if (s.slowestNs > 0) add("slowest 1/${Math.round(1e9 / s.slowestNs)}")
        add(when { s.wbManual -> "white balance manual ${s.wbKelvin} K"; s.wbLocked -> "white balance locked"; else -> "white balance auto" })
        add("tap ${s.tapMode.name.lowercase(Locale.US)}")
        add(word(s.shootMode) + if (s.shootMode == ShootMode.BURST) " ${s.burst.shots} keep ${s.burst.keep}" else "")
        if (s.fastShutter) add("fast shutter")
        if (s.highSpeedBurst) add("high-speed burst")
        if (s.preCaptureS > 0f) add("pre-capture ${s.preCaptureS} s")
        if (s.raw) add("RAW")
        if (s.trigger != TriggerSensitivity.OFF) add("trigger ${word(s.trigger)}" + if (s.armed) " armed" else "")
        add(if (s.adjustments.isNeutral && s.edgeProtection == 0) "picture neutral" else "picture ${s.adjustments}")
        if (s.aspectRatio != AspectRatio.defaultFor(s.cameraMode.key)) add("aspect ratio ${s.aspectRatio.recordName}")
        // As iOS's SavedCameraSettings summary.
        if (s.macro) add("macro on")
        if (s.focusRange != FocusRange.FULL) add("focus range ${s.focusRange.raw}")
    }.joinToString(", ")

    /**
     * The configuration to show as selected after entering [mode]: the one remembered for that mode if it still exists
     * and belongs to it, else none (never the other mode's).
     */
    fun selectedOnEntry(remembered: String?, existing: List<Pair<String, CameraMode>>, mode: CameraMode): String? {
        val name = remembered ?: return null
        return existing.firstOrNull { it.first == name }?.takeIf { it.second == mode }?.first
    }

    /** A kept camera subset as stored (JSON). */
    fun encode(kept: Map<String, Any>): String = JSONObject(kept).toString()

    /** A stored camera subset, or null when missing or unreadable (then the mode is entered as if nothing was kept). */
    fun decode(text: String?): Map<String, Any>? {
        if (text.isNullOrBlank()) return null
        return runCatching { JSONObject(text).let { o -> o.keys().asSequence().associateWith { o.get(it) } } }.getOrNull()
    }
}

// ---- photo quality per shot -------------------------------------------------------------------------------------

object PhotoQuality {
    /** What a shot asks the camera for (the iPhone's photoQualityPrioritization words). Android never needs "none (RAW too)". */
    enum class Prioritization(val word: String) {
        /** The camera's full still processing: TEMPLATE_STILL_CAPTURE, high-quality noise reduction and sharpening. */
        QUALITY("quality"),
        /** Less processing so the next photo can follow sooner (fast shutter), or frames from the live stream. */
        SPEED("speed"),
    }

    /** How the still request is built (Camera2). */
    data class Plan(
        val prioritization: Prioritization,
        /** Set NOISE_REDUCTION_MODE / EDGE_MODE: "HIGH_QUALITY", "FAST", or null (the template's own, as before). */
        val processing: String?,
        /** A zero-shutter-lag frame (one the camera already took) may be used, when ZslDecision also allows it. */
        val zslAllowed: Boolean,
        val jpegQuality: Int,
        /** Why, in words for the log. */
        val why: String,
    )

    /** JPEG quality of a No scope quality photo (CameraX MAXIMIZE_QUALITY's default) and of every other photo (as before). */
    const val JPEG_QUALITY_MAX = 100
    const val JPEG_QUALITY = 95

    /**
     * The plan for a still request. No scope Single without fast shutter: the highest quality Camera2 offers (the
     * CameraX CAPTURE_MODE_MAXIMIZE_QUALITY equivalent): high-quality noise reduction and edge enhancement (Android:
     * "HIGH_QUALITY ... prioritized over frame rate"), no zero-shutter-lag frame (it comes from the camera's ring of
     * already-taken frames), JPEG 100. Fast shutter (Single): FAST processing (as before).
     * Build 13 (still-quality check, Design/RAW-And-High-Resolution.md §6.4): a Scope Single without fast shutter also asks
     * for HIGH_QUALITY noise reduction and sharpening explicitly (the template's defaults are a recommendation to camera
     * makers, not a rule; the iPhone asks .quality for every Single without fast shutter in both modes) but keeps zero
     * shutter lag (through a scope the frame from the press is the one before the press shakes the mount) and JPEG 95.
     * A Burst frame is SPEED with FAST processing in both modes, as the iPhone's Burst frames (.speed): the frames follow
     * each other sooner and the sharpest is chosen from the sensor's detail. Stack frames keep the template's processing
     * (averaging removes the grain; strong per-frame noise reduction would smear the detail before it is averaged).
     */
    fun plan(mode: CameraMode, shoot: ShootMode, fastShutter: Boolean): Plan = when {
        shoot == ShootMode.SINGLE && fastShutter -> Plan(Prioritization.SPEED, "FAST", true, JPEG_QUALITY, "fast shutter")
        mode == CameraMode.NO_SCOPE && shoot == ShootMode.SINGLE ->
            Plan(Prioritization.QUALITY, "HIGH_QUALITY", false, JPEG_QUALITY_MAX, "full processing")
        shoot == ShootMode.SINGLE -> Plan(Prioritization.QUALITY, "HIGH_QUALITY", true, JPEG_QUALITY, "full processing, zero shutter lag kept")
        shoot == ShootMode.BURST -> Plan(Prioritization.SPEED, "FAST", true, JPEG_QUALITY, "burst frame")
        else -> Plan(Prioritization.QUALITY, null, true, JPEG_QUALITY, "still-capture template")
    }

    /** "speed" for frames from the live stream (high-speed burst): no still processing at all. */
    fun liveFrames(): Plan = Plan(Prioritization.SPEED, null, false, JPEG_QUALITY, "live frames")

    /**
     * The always-on line per camera shot (PHOTO_QUALITY), so a soft or noisy photo can be traced to what was asked.
     * [nr] / [edge]: the modes set ("HIGH_QUALITY", "FAST") or "template"; [zsl]: "yes", or "no (why)".
     */
    fun line(id: Long, mode: CameraMode, kind: String, plan: Plan, template: String, nr: String, edge: String, zsl: String,
             width: Int, height: Int, lens: String, zoom: Float, zoomKind: String, exposure: String, raw: Boolean,
             pictureNeutral: Boolean, softwareZoom: Boolean): String =
        String.format(Locale.US, "photo quality [PHOTO_QUALITY] capture=%d mode=%s kind=%s prioritization=%s (%s) template=%s " +
            "nr=%s edge=%s zsl=%s jpeg=%d size=%dx%d lens=%s zoom=%.2f zoomKind=%s exposure=%s raw=%s picture=%s",
            id, mode.key, kind, plan.prioritization.word, plan.why, template, nr, edge, zsl, plan.jpegQuality, width, height,
            lens, zoom, zoomKind, exposure, if (raw) "yes" else "no",
            when { !pictureNeutral -> "adjusted by the app"; softwareZoom -> "cropped by the app (zoom)"; else -> "as the camera made it" })
}

// ---- log lines --------------------------------------------------------------------------------------------------

object ScopeModeSettingsLog {
    /** The settings a mode starts with (at launch or on a switch), with what differs from the Photo default in No scope. */
    fun entered(mode: CameraMode, source: ScopeModeSettings.Source, event: String, summary: String, notPhoto: List<String>? = null): String {
        var line = "scope mode: settings [SCOPE_MODE_SETTINGS] mode=${mode.key} from=${source.label} at=$event: $summary"
        if (mode == CameraMode.NO_SCOPE && notPhoto != null) {
            line += if (notPhoto.isEmpty()) " (= Photo default)" else " (differs from Photo default: ${notPhoto.joinToString(", ")})"
        }
        return line
    }

    /** The settings of the mode being left, kept under its own key. */
    fun kept(mode: CameraMode, summary: String): String = "scope mode: settings kept [SCOPE_MODE_SETTINGS] mode=${mode.key}: $summary"

    /** The selected configuration after entering a mode ([name] / [was] already redacted by the caller). */
    fun selected(mode: CameraMode, name: String?, was: String?): String =
        "scope mode: selected configuration [SCOPE_MODE_SETTINGS] mode=${mode.key} now=${name ?: "none"} was=${was ?: "none"}"
}
