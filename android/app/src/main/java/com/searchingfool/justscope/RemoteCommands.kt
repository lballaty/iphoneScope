// File: android/app/src/main/java/com/searchingfool/justscope/RemoteCommands.kt
// Description: The browser remote's commands, the counterpart of the iPhone's RemoteCommand (RemoteLink.swift).
//              A command arrives as one small JSON object ({"cmd":"zoom","value":2.5}); parse() turns it into a
//              RemoteCommand or refuses it with a code, so the bridge only ever sees checked values: known names,
//              finite numbers in range, choices from the app's own lists. Round 2 adds the phone's other controls:
//              manual exposure (exposureMode, iso, exposureTime, slowest), white balance (wbMode, wbTemp, wbTint),
//              picture adjustments (picture), Setups (framing, config: by exact name; names are user text and are
//              never logged), Shoot More… (shootOptions), screen and tap options (options), and free Repeat values
//              (every 1..3600 s, shots 0..9999, minutes 0..1440, fps). Limits that depend on the camera (ISO and
//              shutter range, RAW, manual white balance) are checked by RemoteBridge. RemoteGeometry maps a click on the
//              remote's picture (whole picture, or the 4x loupe area) back to the upright camera picture, which is
//              what the camera's tap focus takes. Press and hold from the page (2026-12-25, Design/Press-And-Hold.md):
//              tap with "lock", resetTab, resetControl, lastPhoto (DELETE/FLAG/REJECT with the remote's photo number),
//              pin (name never logged) and hold (zoom_1x, more, settings). Pure JVM code (org.json), unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter hold's preset list from the page (hold "presets" with result and row)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): {"cmd":"aspectRatio","value":"16:9"} (photos' aspect ratio, AspectRatio.kt raw values)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): {"cmd":"metering","value":"spot"}, {"cmd":"bracket","shots":3,"stepThirds":3}
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): {"cmd":"videoSettings","value":{...}} (the whole VideoSettings value, checked strictly)
//               and {"cmd":"photoVideo","value":"video"|"photo"} (J10, Design/Video-Settings.md)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14 Android): bracket takes the optional "merge" (bool) and
//               "focusShots" (0, 3, 5, 9); a remote that sends no "merge" keeps the phone's own Merge setting
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb): {"cmd":"setMacro","value":true} and {"cmd":"setFocusRange","value":"far"}
//               (J16/J17, the iPhone's RemoteCommand.setMacro / setFocusRange)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and Sharpest from before the press (J11, PreRoll.kt)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c): StopAndKeep (stopAndKeep, J18 Stop and keep from the remote)

package com.searchingfool.justscope

import org.json.JSONObject

/** The area of the upright camera picture (0..1, origin top-left) that a remote frame shows. */
data class FrameRegion(val x0: Float, val y0: Float, val x1: Float, val y1: Float) {
    val w get() = x1 - x0
    val h get() = y1 - y0
    fun header() = String.format(java.util.Locale.US, "%.5f,%.5f,%.5f,%.5f", x0, y0, x1, y1)

    companion object {
        val FULL = FrameRegion(0f, 0f, 1f, 1f)
    }
}

object RemoteGeometry {
    const val LOUPE_SCALE = 4f

    /**
     * The picture area a frame shows: the whole picture (divided by the app's own zoom on cameras that zoom in the
     * app), or the loupe's quarter-each-way area centred on ([lx], [ly]), kept inside the picture.
     */
    fun frameRegion(softwareZoom: Float, loupe: Boolean, lx: Float, ly: Float): FrameRegion {
        val scale = softwareZoom.coerceAtLeast(1f) * (if (loupe) LOUPE_SCALE else 1f)
        val half = 0.5f / scale
        val cx = (if (loupe) lx else 0.5f).coerceIn(half, 1f - half)
        val cy = (if (loupe) ly else 0.5f).coerceIn(half, 1f - half)
        return FrameRegion(cx - half, cy - half, cx + half, cy + half)
    }

    /** A click at ([u], [v]) on a frame showing [r] → the spot in the whole upright picture, both 0..1. */
    fun toPicture(u: Float, v: Float, r: FrameRegion): Pair<Float, Float> =
        Pair((r.x0 + u.coerceIn(0f, 1f) * r.w).coerceIn(0f, 1f), (r.y0 + v.coerceIn(0f, 1f) * r.h).coerceIn(0f, 1f))
}

/** A refused command: [code] is machine-readable and goes back to the page with the message. */
class CommandError(val code: String, message: String) : Exception(message)

sealed class RemoteCommand {
    /** Shutter press. [expectRunning], when sent, is what the page showed: a press meant to start does nothing if
     *  something is already running (and the other way round), so a repeated or late click cannot flip it back.
     *  [seenSeq]: the number of the live frame the page showed at the click (X-Frame-Seq), [shownForMs]: how long it
     *  had been shown; both only for the "frame seen on the remote" photo (RemoteSeenFrame.kt). */
    data class Shutter(val expectRunning: Boolean?, val seenSeq: Long? = null, val shownForMs: Long? = null) : RemoteCommand()
    /** Mounting mode on or off (Design/Mounting-Mode.md; the iPhone's setMounting, same JSON name). */
    data class SetMounting(val on: Boolean) : RemoteCommand()
    /** Scope / No scope (plan E23): {"cmd":"setScopeMode","value":"scope"|"noScope"} (the shared command name); the page's switch. */
    data class SetCameraMode(val mode: CameraMode) : RemoteCommand()
    object CancelTimer : RemoteCommand()
    /** J18: Stop and keep over a run's result building up (LiveComposite.kt). */
    object StopAndKeep : RemoteCommand()
    data class Mode(val mode: ShootMode) : RemoteCommand()
    data class Timer(val seconds: Int) : RemoteCommand()
    data class Zoom(val value: Float) : RemoteCommand()
    /** Fine focus step: −1 = nearer, +1 = further (the app's − and + buttons). */
    data class FocusStep(val direction: Int) : RemoteCommand()
    object FocusInfinity : RemoteCommand()
    /** Manual focus position on the app's square-root slider, 0 = infinity … 1 = closest. */
    data class FocusPosition(val position: Float) : RemoteCommand()
    object AfCentre : RemoteCommand()
    /** Zoom just far enough that the eyepiece's black ring is cropped away (EyepieceRing.kt; the iPhone's
     *  fitZoomToEyepiece, same command name). */
    object FitZoomToEyepiece : RemoteCommand()
    object AllAuto : RemoteCommand()
    object Unlock : RemoteCommand()
    /** Tap focus at ([u], [v]) on the frame the page was showing, which covered [region]. [lock]: a hold (right-click
     *  or touch hold on the page's picture) — focus and expose there and lock both, as a hold on the phone's picture. */
    data class Tap(val u: Float, val v: Float, val region: FrameRegion, val lock: Boolean = false) : RemoteCommand()
    // Press and hold from the page (Design/Press-And-Hold.md): the same as the holds on the phone.
    /** Hold on a tab: that tab back to automatic. */
    data class ResetTabCmd(val tab: ResetTab) : RemoteCommand()
    /** Hold on a slider or EV: back to its default. */
    data class ResetControlCmd(val control: ResetControl) : RemoteCommand()
    /** Hold on the page's last photo: Delete (to the trash, asked on the phone), Flag or Reject, for photo number [photo]
     *  (the remote's own numbering: only the last photo taken while the remote is on). */
    data class LastPhoto(val action: LastPhotoAction, val photo: Int) : RemoteCommand()
    /** Hold on a quick-choice configuration: pin or unpin it (exact name: user text, never logged). */
    data class Pin(val name: String) : RemoteCommand() { override fun toString() = "Pin(…)" }
    /** Hold on 1× (Fit to eyepiece), ⋯ (night mode on/off) or Settings (the page opens its full list; logged here).
     *  The shutter's hold (Hold.PRESETS): the page shows the preset list and tells the phone, for its log, that it
     *  opened ([result] null), that row [row] was chosen ("chosen"; the page then sends "config") or that it was
     *  closed without a choice ("closed"). */
    data class HoldShortcut(val hold: Hold, val result: String? = null, val row: Int? = null) : RemoteCommand()
    data class Ev(val index: Int) : RemoteCommand()
    data class AeLock(val locked: Boolean) : RemoteCommand()
    data class WbLock(val locked: Boolean) : RemoteCommand()
    data class RepeatRun(val start: Boolean) : RemoteCommand()
    /** Repeat settings; null fields stay as they are. */
    data class RepeatSettings(val every: Int?, val shots: Int?, val minutes: Int?, val battery: Int?,
                              val timelapse: Boolean?, val trails: Boolean?, val on: Boolean? = null,
                              val fps: Int? = null) : RemoteCommand()
    data class Trigger(val sensitivity: TriggerSensitivity) : RemoteCommand()
    data class Armed(val armed: Boolean) : RemoteCommand()
    /** The remote's own loupe (the phone's screen is not changed): on/off and its centre in the upright picture. */
    data class Loupe(val on: Boolean, val x: Float, val y: Float) : RemoteCommand()
    /** Exposure tab's Auto / Manual. */
    data class Exposure(val mode: ExposureMode) : RemoteCommand()
    /** Manual ISO (switches to manual exposure); the camera's own range is checked by the bridge. */
    data class Iso(val iso: Int) : RemoteCommand()
    /** Manual shutter time in nanoseconds (switches to manual exposure); the camera's range is checked by the bridge. */
    data class ExposureTime(val ns: Long) : RemoteCommand()
    /** Auto exposure's slowest shutter (0 = any), one of CameraSettings.SLOWEST_CHOICES. */
    data class Slowest(val ns: Long) : RemoteCommand()
    data class WbMode(val mode: WbChoice) : RemoteCommand()
    /** Manual white balance temperature, rounded to the phone's 50 K steps (switches to manual white balance). */
    data class WbTemp(val kelvin: Int) : RemoteCommand()
    data class WbTint(val tint: Int) : RemoteCommand()
    /** A white-balance preset by key ("auto", "daylight" …; WbPreset, plan J7): one command, so it lands atomically. */
    data class WbPresetChoice(val preset: WbPreset) : RemoteCommand()
    /** Picture adjustments (Colour tab, Picture and its More… card); null fields stay as they are. */
    data class Picture(val haze: Int? = null, val detail: Int? = null, val edge: Int? = null, val contrast: Int? = null,
                       val shadows: Int? = null, val highlights: Int? = null, val enhanced: Boolean? = null) : RemoteCommand()
    /** Use a framing by its exact name (user text: never logged). */
    data class UseFraming(val name: String) : RemoteCommand() { override fun toString() = "UseFraming(…)" }
    /** Use a theme (Design/Themes.md): a ready-made id or one of the phone's own ("custom-…"); Night is night mode. */
    data class SetTheme(val id: String) : RemoteCommand()
    /** Load a configuration by its exact name (user text: never logged). */
    data class LoadConfig(val name: String) : RemoteCommand() { override fun toString() = "LoadConfig(…)" }
    /** Shoot tab's More… card; null fields stay as they are. [burstKeep] 11 = keep all, as the phone's slider. */
    data class ShootOptions(val burstShots: Int? = null, val burstKeep: Int? = null, val stackFrames: Int? = null,
                            val luckyTarget: LuckyImaging.Target? = null, val raw: Boolean? = null,
                            val videoStabilization: Boolean? = null, val fastShutter: Boolean? = null,
                            val highSpeedBurst: Boolean? = null, val preCapture: Float? = null,
                            /** J11: video pre-roll seconds (PreRollRules.CHOICES) and "Sharpest from before the press". */
                            val preRoll: Int? = null, val preCaptureBest: Boolean? = null) : RemoteCommand()
    /** Screen and tap options; null fields stay as they are. */
    data class Options(val peaking: Boolean? = null, val exposureWarnings: Boolean? = null, val nightMode: Boolean? = null,
                       val tapMode: TapMode? = null, val screenOff: Boolean? = null, val brightView: Int? = null,
                       /** Field power saver on/off and "Auto power saver at" (FieldPowerRules.THRESHOLDS; older pages). */
                       val powerSaver: Boolean? = null, val powerThreshold: Int? = null,
                       /** The Field power saver setting (build 11): Off / Automatic / Always on. */
                       val powerMode: FieldPowerMode? = null) : RemoteCommand()

    /** Photos' aspect ratio (AspectRatio.kt): "4:3", "3:2", "16:9", "1:1", "eyepiece" (Scope; 1:1 in No scope). */
    data class SetAspectRatio(val ratio: AspectRatio) : RemoteCommand()
    /** The metering choice (Metering.kt): "whole", "centre", "spot", "highlights" (the iPhone's setMetering raw values). */
    data class SetMetering(val mode: MeteringMode) : RemoteCommand()
    /** Single's exposure bracketing (Bracketing.kt): shots 0 / 3 / 5, stepThirds 1 / 2 / 3 / 6 (the iPhone's setBracket). */
    /** [mergeSent]: the remote sent "merge" (older remotes do not: the phone's own Merge setting is kept then). */
    data class SetBracket(val bracket: BracketSettings, val mergeSent: Boolean = false) : RemoteCommand()

    /**
     * Video settings (J10, VideoSettings.kt): {"cmd":"videoSettings","value":{"resolution":"1080p","fps":30,"sound":false,
     * "stabilization":"Off","microphone":"usb-1"}}, the whole value as the state's videoSettings carries it (no
     * stabilization = the mode default). Unknown names and absurd rates are refused here, before the phone sees them.
     */
    data class SetVideoSettings(val settings: VideoSettings) : RemoteCommand() { override fun toString() = "SetVideoSettings(${settings.logText(null)})" }

    /** The Photo / Video switch: {"cmd":"photoVideo","value":"video"} or "photo". */
    data class PhotoVideo(val video: Boolean) : RemoteCommand()

    /** Macro on or off (J16, MacroRules.kt; No scope only): {"cmd":"setMacro","value":true}. */
    data class SetMacro(val on: Boolean) : RemoteCommand()
    /** The autofocus range limit (J17): {"cmd":"setFocusRange","value":"full"|"near"|"far"}. */
    data class SetFocusRange(val range: FocusRange) : RemoteCommand()

    /** Short form for the log (no free text from the browser is ever logged). */
    fun logName(): String = when (this) {
        is Shutter -> "shutter"; CancelTimer -> "cancelTimer"; StopAndKeep -> "stopAndKeep"; is Mode -> "mode"; is Timer -> "timer"; is Zoom -> "zoom"
        is FocusStep -> "focusStep"; FocusInfinity -> "focusInfinity"; is FocusPosition -> "focusPosition"
        AfCentre -> "afCentre"; FitZoomToEyepiece -> "fitZoomToEyepiece"; AllAuto -> "allAuto"; Unlock -> "unlock"; is Tap -> "tap"; is Ev -> "ev"
        is AeLock -> "aeLock"; is WbLock -> "wbLock"; is RepeatRun -> "repeat"; is RepeatSettings -> "repeatSettings"
        is Trigger -> "trigger"; is Armed -> "armed"; is Loupe -> "loupe"
        is Exposure -> "exposureMode"; is Iso -> "iso"; is ExposureTime -> "exposureTime"; is Slowest -> "slowest"
        is WbMode -> "wbMode"; is WbTemp -> "wbTemp"; is WbTint -> "wbTint"; is WbPresetChoice -> "wbPreset"; is Picture -> "picture"
        is UseFraming -> "framing"; is LoadConfig -> "config"; is ShootOptions -> "shootOptions"; is Options -> "options"
        is ResetTabCmd -> "resetTab"; is ResetControlCmd -> "resetControl"; is LastPhoto -> "lastPhoto"; is Pin -> "pin"
        is HoldShortcut -> "hold"; is SetTheme -> "theme"; is SetMounting -> "setMounting"; is SetCameraMode -> "setScopeMode"
        is SetAspectRatio -> "aspectRatio"; is SetMetering -> "metering"; is SetBracket -> "bracket"
        is SetVideoSettings -> "videoSettings"; is PhotoVideo -> "photoVideo"
        is SetMacro -> "setMacro"; is SetFocusRange -> "setFocusRange"
    }

    /** White balance as the Colour tab offers it. */
    enum class WbChoice { AUTO, LOCK, MANUAL }

    companion object {
        /** Repeat's free ranges (the phone's own limits, CameraSettings.fromMap). */
        val REPEAT_EVERY_RANGE = 1..3600
        val REPEAT_SHOTS_RANGE = 0..9999
        val REPEAT_MINUTES_RANGE = 0..24 * 60
        /** Burst keep on the phone's slider: 1..10, and 11 = keep all. */
        const val KEEP_ALL_POSITION = 11
        /** Sanity limits before the camera's own: ISO and shutter time (2 minutes). */
        const val ISO_LIMIT = 1_000_000
        const val EXPOSURE_LIMIT_NS = 120_000_000_000L
        /** The longest a page can say it showed one live frame (a frozen picture is ignored, not trusted). */
        const val SHOWN_LIMIT_MS = 3_600_000L
        /** A setup name longer than this cannot be one of the phone's. */
        const val NAME_MAX = 200
        /** A theme id: a ready-made one or "custom-<digits>" (Themes.kt); nothing else reaches the phone. */
        val THEME_ID = Regex("[A-Za-z][A-Za-z0-9-]{0,39}")
        /** The holds sent as {"cmd":"hold"} (the others have their own commands: tap with lock, resetTab, …). */
        val REMOTE_SHORTCUTS = setOf(Hold.ZOOM_1X, Hold.MORE, Hold.SETTINGS, Hold.PRESETS)
        /** What the page says happened to its preset list (Hold.PRESETS only). */
        val PRESET_RESULTS = setOf("chosen", "closed")

        fun parse(text: String): RemoteCommand {
            val o = try { JSONObject(text) } catch (e: Exception) { throw CommandError("BAD_JSON", "not a JSON object") }
            val cmd = o.optString("cmd", "")
            return when (cmd) {
                "shutter" -> Shutter(if (o.has("expectRunning")) bool(o, "expectRunning") else null,
                    // Extras for the seen-frame photo only: a bad value is dropped, it never refuses the shutter.
                    seenSeq = optWhole(o, "seenSeq", 1L..Long.MAX_VALUE), shownForMs = optWhole(o, "shownForMs", 0L..SHOWN_LIMIT_MS))
                "setMounting" -> SetMounting(bool(o, "value"))
                "cancelTimer" -> CancelTimer
                "stopAndKeep" -> StopAndKeep
                "mode" -> Mode(enumOf<ShootMode>(o, "value"))
                "timer" -> Timer(int(o, "value").also { if (it !in CameraSettings.TIMER_CHOICES) bad("value", "not a timer choice") })
                // From 0.1: No scope's ultra wide is below 1x (the camera clamps to the mode's range).
                "zoom" -> Zoom(num(o, "value", CameraSettings.ZOOM_FLOOR.toDouble(), 100.0).toFloat())
                "setScopeMode" -> SetCameraMode(when (o.opt("value")) {
                    CameraMode.SCOPE.key -> CameraMode.SCOPE
                    CameraMode.NO_SCOPE.key -> CameraMode.NO_SCOPE
                    else -> bad("value", "\"scope\" or \"noScope\" needed")
                })
                "aspectRatio" -> SetAspectRatio(AspectRatio.entries.firstOrNull { it.raw == o.opt("value") }
                    ?: bad("value", "not one of the aspect ratios"))
                "metering" -> SetMetering(MeteringMode.entries.firstOrNull { it.raw == o.opt("value") }
                    ?: bad("value", "not one of the metering choices"))
                "bracket" -> SetBracket(BracketSettings(int(o, "shots").also { if (it !in BracketSettings.SHOT_CHOICES) bad("shots", "0, 3 or 5") },
                    int(o, "stepThirds").also { if (it !in BracketSettings.STEP_CHOICES) bad("stepThirds", "1, 2, 3 or 6") },
                    if (o.has("merge") && !o.isNull("merge")) bool(o, "merge") else null,
                    if (o.has("focusShots") && !o.isNull("focusShots")) int(o, "focusShots").also {
                        if (it != 0 && it !in BracketSettings.FOCUS_CHOICES) bad("focusShots", "0, 3, 5 or 9") }.takeIf { it > 0 } else null),
                    mergeSent = o.has("merge") && !o.isNull("merge"))
                "setMacro" -> SetMacro(bool(o, "value"))
                "setFocusRange" -> SetFocusRange(FocusRange.entries.firstOrNull { it.raw == o.opt("value") }
                    ?: bad("value", "\"full\", \"near\" or \"far\" needed"))
                "focusStep" -> FocusStep(int(o, "value").also { if (it != -1 && it != 1) bad("value", "must be -1 or 1") })
                "focusInfinity" -> FocusInfinity
                "focusPosition" -> FocusPosition(num(o, "value", 0.0, 1.0).toFloat())
                "afCentre" -> AfCentre
                "fitZoomToEyepiece" -> FitZoomToEyepiece
                "allAuto" -> AllAuto
                "unlock" -> Unlock
                "tap" -> {
                    val r = o.optJSONArray("region")?.let { a ->
                        if (a.length() != 4) bad("region", "needs 4 numbers")
                        val v = (0 until 4).map { i -> a.optDouble(i, Double.NaN).also { d -> if (!d.isFinite() || d < 0 || d > 1) bad("region", "out of range") } }
                        FrameRegion(v[0].toFloat(), v[1].toFloat(), v[2].toFloat(), v[3].toFloat())
                    } ?: FrameRegion.FULL
                    if (r.x1 <= r.x0 || r.y1 <= r.y0) bad("region", "empty")
                    Tap(num(o, "x", 0.0, 1.0).toFloat(), num(o, "y", 0.0, 1.0).toFloat(), r, lock = optBool(o, "lock") ?: false)
                }
                "resetTab" -> ResetTabCmd(enumOf<ResetTab>(o, "value"))
                "resetControl" -> ResetControlCmd((o.opt("value") as? String)?.let { ResetControl.byTag(it) } ?: bad("value", "unknown slider"))
                "lastPhoto" -> LastPhoto(enumOf<LastPhotoAction>(o, "action"), range(o, "photo", 1..Int.MAX_VALUE))
                "pin" -> Pin(name(o))
                "hold" -> {
                    val hold = (o.opt("value") as? String)?.let { Hold.byLogName(it) }
                        ?.takeIf { it in REMOTE_SHORTCUTS } ?: bad("value", "not a hold the page can send")
                    val result = if (o.has("result") && hold == Hold.PRESETS)
                        (o.opt("result") as? String)?.takeIf { it in PRESET_RESULTS } ?: bad("result", "not chosen or closed") else null
                    val row = if (result == "chosen") range(o, "row", 0..QuickSettings.PRESET_MAX - 1) else null
                    HoldShortcut(hold, result, row)
                }
                "ev" -> Ev(int(o, "value").also { if (it !in -100..100) bad("value", "out of range") })
                "aeLock" -> AeLock(bool(o, "value"))
                "wbLock" -> WbLock(bool(o, "value"))
                "repeat" -> RepeatRun(bool(o, "start"))
                "repeatSettings" -> RepeatSettings(
                    every = optRange(o, "every", REPEAT_EVERY_RANGE),
                    shots = optRange(o, "shots", REPEAT_SHOTS_RANGE),
                    minutes = optRange(o, "minutes", REPEAT_MINUTES_RANGE),
                    battery = optChoice(o, "battery", RepeatPlan.BATTERY_CHOICES),
                    timelapse = optBool(o, "timelapse"),
                    trails = optBool(o, "trails"),
                    on = optBool(o, "on"),
                    fps = optChoice(o, "fps", RepeatPlan.FPS_CHOICES),
                )
                "trigger" -> Trigger(enumOf<TriggerSensitivity>(o, "value"))
                "armed" -> Armed(bool(o, "value"))
                "loupe" -> Loupe(bool(o, "on"), if (o.has("x")) num(o, "x", 0.0, 1.0).toFloat() else 0.5f,
                    if (o.has("y")) num(o, "y", 0.0, 1.0).toFloat() else 0.5f)
                "exposureMode" -> Exposure(enumOf<ExposureMode>(o, "value"))
                "iso" -> Iso(range(o, "value", 1..ISO_LIMIT))
                "exposureTime" -> ExposureTime(long(o, "value").also { if (it !in 1..EXPOSURE_LIMIT_NS) bad("value", "out of range") })
                "slowest" -> Slowest(long(o, "value").also { if (it !in CameraSettings.SLOWEST_CHOICES) bad("value", "not one of the choices") })
                "wbMode" -> WbMode(enumOf<WbChoice>(o, "value"))
                "wbTemp" -> WbTemp(range(o, "value", WhiteBalance.KELVIN_MIN..WhiteBalance.KELVIN_MAX).let { k ->
                    // The phone's 50 K steps, kept inside the range.
                    (Math.round(k / 50.0) * 50).toInt().coerceIn(WhiteBalance.KELVIN_MIN, WhiteBalance.KELVIN_MAX) })
                "wbTint" -> WbTint(range(o, "value", -WhiteBalance.TINT_RANGE..WhiteBalance.TINT_RANGE))
                "wbPreset" -> WbPresetChoice(WbPreset.byKey(o.optString("value")) ?: bad("value", "not a white-balance preset"))
                "picture" -> Picture(
                    haze = optRange(o, "haze", 0..2),
                    detail = optRange(o, "detail", 0..10),
                    edge = optRange(o, "edge", 0..10),
                    contrast = optRange(o, "contrast", -5..5),
                    shadows = optRange(o, "shadows", 0..10),
                    highlights = optRange(o, "highlights", 0..10),
                    enhanced = optBool(o, "enhanced"),
                ).also { if (it == Picture()) bad("picture", "nothing to change") }
                "framing" -> UseFraming(name(o))
                "config" -> LoadConfig(name(o))
                "theme" -> SetTheme((o.opt("id") as? String)?.takeIf { it.matches(THEME_ID) } ?: bad("id", "not a theme id"))
                "shootOptions" -> ShootOptions(
                    burstShots = optRange(o, "burstShots", BurstSettings.SHOTS),
                    burstKeep = optRange(o, "burstKeep", BurstSettings.KEEP.first..KEEP_ALL_POSITION),
                    stackFrames = optChoice(o, "stackFrames", LongStack.FRAME_CHOICES),
                    luckyTarget = if (o.has("luckyTarget")) enumOf<LuckyImaging.Target>(o, "luckyTarget") else null,
                    raw = optBool(o, "raw"),
                    videoStabilization = optBool(o, "videoStabilization"),
                    fastShutter = optBool(o, "fastShutter"),
                    highSpeedBurst = optBool(o, "highSpeedBurst"),
                    preCapture = if (!o.has("preCapture")) null else num(o, "preCapture", 0.0, 10.0).toFloat().let { v ->
                        CameraSettings.PRE_CAPTURE_CHOICES.firstOrNull { kotlin.math.abs(it - v) < 1e-4f } ?: bad("preCapture", "not one of the choices")
                    },
                    preRoll = optChoice(o, "preRoll", PreRollRules.offered),
                    preCaptureBest = optBool(o, "preCaptureBest"),
                ).also { if (it == ShootOptions()) bad("shootOptions", "nothing to change") }
                "options" -> Options(
                    peaking = optBool(o, "peaking"),
                    exposureWarnings = optBool(o, "exposureWarnings"),
                    nightMode = optBool(o, "nightMode"),
                    tapMode = if (o.has("tapMode")) enumOf<TapMode>(o, "tapMode") else null,
                    screenOff = optBool(o, "screenOff"),
                    brightView = optRange(o, "brightView", 0..CameraSettings.BRIGHT_MAX),
                    powerSaver = optBool(o, "powerSaver"),
                    powerThreshold = optChoice(o, "powerThreshold", FieldPowerRules.THRESHOLDS),
                    powerMode = if (!o.has("powerMode")) null
                        else FieldPowerMode.fromKey(o.opt("powerMode") as? String) ?: bad("powerMode", "not one of the choices"),
                ).also { if (it == Options()) bad("options", "nothing to change") }
                "videoSettings" -> SetVideoSettings(videoSettings(o.opt("value") as? JSONObject ?: bad("value", "object needed")))
                "photoVideo" -> PhotoVideo(when (o.opt("value")) {
                    "video" -> true; "photo" -> false; else -> bad("value", "photo or video needed") })
                "" -> throw CommandError("NO_COMMAND", "cmd missing")
                else -> throw CommandError("UNKNOWN_COMMAND", "unknown command")
            }
        }

        private fun bad(field: String, why: String): Nothing = throw CommandError("BAD_VALUE", "$field: $why")

        /** A remote's video settings, checked strictly (a stored value is read leniently by VideoSettings.fromJson). */
        private fun videoSettings(v: JSONObject): VideoSettings {
            if (v.has("resolution") && VideoResolution.of(v.opt("resolution") as? String) == null) bad("resolution", "unknown choice")
            if (v.has("fps")) range(v, "fps", 1..240)
            if (v.has("sound")) bool(v, "sound")
            if (v.has("stabilization") && !v.isNull("stabilization") && VideoStabilization.of(v.opt("stabilization") as? String) == null)
                bad("stabilization", "unknown choice")
            if (v.has("microphone") && !v.isNull("microphone")) {
                val m = v.opt("microphone") as? String ?: bad("microphone", "text needed")
                if (m.isEmpty() || m.length > 64) bad("microphone", "empty or too long")
            }
            return VideoSettings.fromJson(v)
        }

        private fun num(o: JSONObject, k: String, lo: Double, hi: Double): Double {
            val v = o.opt(k) as? Number ?: bad(k, "number needed")
            val d = v.toDouble()
            if (!d.isFinite() || d < lo || d > hi) bad(k, "out of range")
            return d
        }

        private fun int(o: JSONObject, k: String): Int {
            val v = o.opt(k) as? Number ?: bad(k, "number needed")
            val d = v.toDouble()
            if (!d.isFinite() || d != Math.rint(d) || d < Int.MIN_VALUE || d > Int.MAX_VALUE) bad(k, "whole number needed")
            return d.toInt()
        }

        private fun long(o: JSONObject, k: String): Long {
            val v = o.opt(k) as? Number ?: bad(k, "number needed")
            val d = v.toDouble()
            if (!d.isFinite() || d != Math.rint(d) || d < -9.0e15 || d > 9.0e15) bad(k, "whole number needed")
            return d.toLong()
        }

        private fun bool(o: JSONObject, k: String): Boolean = o.opt(k) as? Boolean ?: bad(k, "true or false needed")

        private fun optBool(o: JSONObject, k: String): Boolean? = if (o.has(k)) bool(o, k) else null

        /** A whole number in [r], or null when missing or not one (for optional extras that must not refuse a command). */
        private fun optWhole(o: JSONObject, k: String, r: LongRange): Long? =
            if (!o.has(k)) null else runCatching { long(o, k) }.getOrNull()?.takeIf { it in r }

        private fun range(o: JSONObject, k: String, r: IntRange): Int = int(o, k).also { if (it !in r) bad(k, "out of range") }

        private fun optRange(o: JSONObject, k: String, r: IntRange): Int? = if (!o.has(k)) null else range(o, k, r)

        private fun optChoice(o: JSONObject, k: String, choices: List<Int>): Int? =
            if (!o.has(k)) null else int(o, k).also { if (it !in choices) bad(k, "not one of the choices") }

        /** A setup name: non-empty text, not absurdly long. Matched exactly by the bridge; never logged. */
        private fun name(o: JSONObject): String {
            val s = o.opt("name") as? String ?: bad("name", "text needed")
            if (s.isEmpty() || s.length > NAME_MAX) bad("name", "empty or too long")
            return s
        }

        private inline fun <reified E : Enum<E>> enumOf(o: JSONObject, k: String): E {
            val s = o.opt(k) as? String ?: bad(k, "name needed")
            return enumValues<E>().firstOrNull { it.name == s } ?: bad(k, "unknown choice")
        }
    }
}
