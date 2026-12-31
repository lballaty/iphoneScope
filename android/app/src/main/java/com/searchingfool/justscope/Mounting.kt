// File: android/app/src/main/java/com/searchingfool/justscope/Mounting.kt
// Description: Mounting mode's rules (Design/Mounting-Mode.md; port of the iPhone's DigiScope/MountingMode.swift, branch
//              feat/macremote). Operator 2026-12-26: the phone kept taking pictures while being put on the scope, so a
//              mode that sets zoom 1x and focus at infinity, ignores touches and turns the shutter off. Pure Kotlin (no
//              Android classes), so MountingTest checks it on the JVM:
//                - MountingSettings: what mounting mode changes (zoom, focus, exposure, EV), saved at "on" and put back at
//                  "off", with the restore check that compares what came back with what was saved;
//                - MountingMachine: on/off with who asked and the settings saved at "on"; a second "on" or an "off" while
//                  off changes nothing (and says so in the log);
//                - MountingRules: which browser-remote commands the phone still carries out while mounting (none that
//                  takes a picture or changes the camera). The `when` over RemoteCommand is exhaustive, so a new command
//                  does not compile until it is placed (the iPhone scans its source for the same reason);
//                - CaptureSource / MountingPath: what started a capture and which path it took, named in the log;
//                - MountingLog: the always-on log lines, each with the iPhone's code (MOUNTING_ON, …);
//                - MountingTouches: the ignored touches, counted and logged at most once every 5 s.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): the remote's aspectRatio command is refused while mounting, as the Shoot options are
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): the remote's metering and bracket commands are refused while mounting too
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): videoSettings and photoVideo are refused while mounting (J10, as on the iPhone)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb): setMacro and setFocusRange refused while mounting (J16/J17, as iOS)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c): StopAndKeep allowed while mounting (it only ends a run, J18)

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.abs

/** Zoom, focus and exposure as mounting mode saves them on "on" and puts them back on "off" (Android's settings terms). */
data class MountingSettings(
    val zoom: Float,
    val focusManual: Boolean,
    /** Manual focus distance in diopters (0 = infinity); kept as it was while the focus is automatic. */
    val focusDiopters: Float,
    val exposureManual: Boolean,
    val iso: Int,
    val exposureNs: Long,
    /** Lock AE (the Exposure tab's lock, kept between launches). */
    val aeLocked: Boolean,
    /** The person's EV, in the camera's compensation steps. */
    val evIndex: Int,
) {
    val summary: String get() {
        val parts = mutableListOf(String.format(Locale.US, "zoom %.2f×", zoom))
        parts += if (focusManual) String.format(Locale.US, "focus manual at %.2f D", focusDiopters) else "focus auto"
        parts += when {
            exposureManual -> "exposure manual ${CameraMath.shutterText(exposureNs)} ISO $iso"
            aeLocked -> "exposure auto, locked"
            else -> "exposure auto"
        }
        parts += String.format(Locale.US, "EV step %+d", evIndex)
        return parts.joinToString(", ")
    }

    /** These values written into [s] (everything else in [s] stays). */
    fun applyTo(s: CameraSettings): CameraSettings = s.copy(
        zoom = zoom,
        focusMode = if (focusManual) FocusMode.MANUAL else FocusMode.AUTO,
        focusDiopters = focusDiopters,
        exposureMode = if (exposureManual) ExposureMode.MANUAL else ExposureMode.AUTO,
        iso = iso, exposureNs = exposureNs, aeLocked = aeLocked, evIndex = evIndex,
    )

    /** What mounting mode sets from these: zoom 1x, manual focus at infinity, automatic exposure at EV 0, not locked. */
    fun mounted(): MountingSettings = copy(zoom = 1f, focusManual = true, focusDiopters = 0f, exposureManual = false,
        aeLocked = false, evIndex = 0)

    companion object {
        /** The focus distance comes back within this (diopters; the slider's own steps are finer than a hundredth). */
        const val DIOPTER_TOLERANCE = 0.02f

        fun of(s: CameraSettings) = MountingSettings(s.zoom, s.focusMode == FocusMode.MANUAL, s.focusDiopters,
            s.exposureMode == ExposureMode.MANUAL, s.iso, s.exposureNs, s.aeLocked, s.evIndex)

        /** The differences between what was saved and what the camera has now; empty when everything came back. */
        fun differences(saved: MountingSettings, now: MountingSettings): List<String> {
            val out = mutableListOf<String>()
            if (abs(saved.zoom - now.zoom) > 0.01f) out += String.format(Locale.US, "zoom %.2f× (saved %.2f×)", now.zoom, saved.zoom)
            when {
                saved.focusManual && now.focusManual -> if (abs(saved.focusDiopters - now.focusDiopters) > DIOPTER_TOLERANCE)
                    out += String.format(Locale.US, "focus %.2f D (saved %.2f D)", now.focusDiopters, saved.focusDiopters)
                !saved.focusManual && now.focusManual -> out += String.format(Locale.US, "focus manual at %.2f D (saved: auto)", now.focusDiopters)
                saved.focusManual && !now.focusManual -> out += String.format(Locale.US, "focus auto (saved: manual at %.2f D)", saved.focusDiopters)
            }
            when {
                !saved.exposureManual && !now.exposureManual -> if (saved.aeLocked != now.aeLocked)
                    out += "exposure ${if (now.aeLocked) "locked" else "not locked"} (saved ${if (saved.aeLocked) "locked" else "not locked"})"
                saved.exposureManual && now.exposureManual -> {
                    if (abs(saved.exposureNs - now.exposureNs).toDouble() / maxOf(saved.exposureNs, 1L) > 0.02)
                        out += "shutter ${CameraMath.shutterText(now.exposureNs)} (saved ${CameraMath.shutterText(saved.exposureNs)})"
                    if (abs(saved.iso - now.iso) > 1) out += "ISO ${now.iso} (saved ${saved.iso})"
                }
                !saved.exposureManual -> out += "exposure manual (saved: auto)"
                else -> out += "exposure auto (saved: manual)"
            }
            if (saved.evIndex != now.evIndex) out += String.format(Locale.US, "EV step %+d (saved %+d)", now.evIndex, saved.evIndex)
            return out
        }
    }
}

/** On or off, who asked, and what to put back. */
class MountingMachine {
    var isOn = false; private set
    var askedBy: String? = null; private set
    var sinceMs: Long? = null; private set
    var saved: MountingSettings? = null; private set

    sealed class Transition {
        /** Turned on now: set the camera to the mounted settings. */
        object Entered : Transition()
        /** Already on: nothing changes. */
        data class AlreadyOn(val by: String) : Transition()
        /** Turned off now: put these back (null: nothing was saved). */
        data class Left(val restore: MountingSettings?, val afterSeconds: Double) : Transition()
        /** Was not on: nothing changes. */
        object NotOn : Transition()
    }

    fun turnOn(source: String, settings: MountingSettings?, nowMs: Long): Transition {
        if (isOn) return Transition.AlreadyOn(askedBy ?: "?")
        isOn = true; askedBy = source; sinceMs = nowMs; saved = settings
        return Transition.Entered
    }

    fun turnOff(nowMs: Long): Transition {
        if (!isOn) return Transition.NotOn
        val restore = saved
        val after = sinceMs?.let { (nowMs - it) / 1000.0 } ?: 0.0
        isOn = false; askedBy = null; sinceMs = null; saved = null
        return Transition.Left(restore, after)
    }
}

/** Every way a picture can be started, as named in the blocked line ("path=…"). */
sealed class MountingPath(val name: String) {
    object Shutter : MountingPath("shutter")
    object Timer : MountingPath("timer shutter")
    object Steady : MountingPath("Steady shutter")
    object SideButton : MountingPath("side button")
    object ClickerKey : MountingPath("Bluetooth clicker key")
    object Video : MountingPath("video recording")
    object RepeatRun : MountingPath("Repeat run")
    object MotionTrigger : MountingPath("motion trigger")
    object DarkFrames : MountingPath("dark frames")
    object Photo : MountingPath("camera photo")
    /** The capture itself: mode and what fired it (a timer from before mounting, a Repeat shot). */
    class Capture(mode: String, trigger: String) : MountingPath("capture $mode ($trigger)")
    /** A browser-remote command refused before it reached the capture code. */
    class Command(kind: String) : MountingPath("command $kind")

    companion object {
        /** The path a shutter press takes, from where it came. */
        fun ofShutterSource(source: String): MountingPath = when {
            source == "volume" -> SideButton
            source.startsWith("key:") -> ClickerKey
            else -> Shutter
        }
    }
}

/** What started a capture, for the log line of every blocked capture. */
enum class CaptureSource(val text: String) {
    ON_SCREEN_SHUTTER("on-screen shutter"),
    SIDE_BUTTON("side button (volume)"),
    CLICKER("Bluetooth clicker key"),
    REMOTE("remote"),
    MOTION_TRIGGER("motion trigger"),
    REPEAT("Repeat"),
    TEST("test"),
    OTHER("other"),
    /** Inside the capture code (takePhoto): a path above it should have stopped first; logged as an error. */
    UNKNOWN("unknown (inside the capture code)");

    companion object {
        /** The source of a press, from the source text the controller's shutter() was given. */
        fun of(source: String): CaptureSource = when {
            source == "button" -> ON_SCREEN_SHUTTER
            source == "volume" -> SIDE_BUTTON
            source.startsWith("key:") -> CLICKER
            source.startsWith("remote") -> REMOTE
            source.contains("trigger") -> MOTION_TRIGGER
            source.contains("repeat") -> REPEAT
            source.contains("test") -> TEST
            else -> OTHER
        }
    }
}

/** What the phone does with a browser-remote command while mounting. */
enum class MountingDecision { ALLOW, CAPTURE, REFUSE }

object MountingRules {
    /**
     * Allowed: views (the remote's loupe, Enhanced, Bright view, peaking, warnings), night mode and themes, the screen,
     * the power saver, the last photo's actions on photos already taken, ending mounting. Captures are blocked; anything
     * that changes the camera's zoom, focus, exposure, white balance, mode or capture settings is refused.
     */
    fun decide(cmd: RemoteCommand): MountingDecision = when (cmd) {
        is RemoteCommand.SetMounting, RemoteCommand.CancelTimer, RemoteCommand.StopAndKeep, is RemoteCommand.Loupe, is RemoteCommand.SetTheme,
        is RemoteCommand.LastPhoto -> MountingDecision.ALLOW
        is RemoteCommand.Shutter -> MountingDecision.CAPTURE
        is RemoteCommand.RepeatRun -> if (cmd.start) MountingDecision.CAPTURE else MountingDecision.ALLOW
        // The tap choice changes how the camera focuses: refused (iPhone setTapAction); the rest are views and the screen.
        is RemoteCommand.Options -> if (cmd.tapMode == null) MountingDecision.ALLOW else MountingDecision.REFUSE
        // Enhanced on/off is a view (iPhone setPreviewEnhanced); the adjustments themselves are refused (setPicture).
        is RemoteCommand.Picture -> if (cmd == RemoteCommand.Picture(enhanced = cmd.enhanced)) MountingDecision.ALLOW else MountingDecision.REFUSE
        // Hold on ⋯ (night mode) and on Settings (the page opens its list) change nothing; hold on 1x fits the zoom.
        is RemoteCommand.HoldShortcut -> if (cmd.hold == Hold.ZOOM_1X) MountingDecision.REFUSE else MountingDecision.ALLOW
        is RemoteCommand.Mode, is RemoteCommand.Timer, is RemoteCommand.Zoom, is RemoteCommand.FocusStep,
        RemoteCommand.FocusInfinity, is RemoteCommand.FocusPosition, RemoteCommand.AfCentre, RemoteCommand.FitZoomToEyepiece,
        RemoteCommand.AllAuto, RemoteCommand.Unlock, is RemoteCommand.Tap, is RemoteCommand.ResetTabCmd,
        is RemoteCommand.ResetControlCmd, is RemoteCommand.Pin, is RemoteCommand.Ev, is RemoteCommand.AeLock,
        is RemoteCommand.WbLock, is RemoteCommand.RepeatSettings, is RemoteCommand.Trigger, is RemoteCommand.Armed,
        is RemoteCommand.Exposure, is RemoteCommand.Iso, is RemoteCommand.ExposureTime, is RemoteCommand.Slowest,
        is RemoteCommand.WbMode, is RemoteCommand.WbTemp, is RemoteCommand.WbTint, is RemoteCommand.WbPresetChoice, is RemoteCommand.UseFraming,
        is RemoteCommand.LoadConfig, is RemoteCommand.ShootOptions, is RemoteCommand.SetAspectRatio,
        is RemoteCommand.SetMetering, is RemoteCommand.SetBracket -> MountingDecision.REFUSE
        // Mounting never switches mode (E23 standing decision): Scope / No scope waits until Done.
        is RemoteCommand.SetCameraMode -> MountingDecision.REFUSE
        // Video settings and the Photo / Video switch change capture settings: refused, as on the iPhone (J10).
        is RemoteCommand.SetVideoSettings, is RemoteCommand.PhotoVideo -> MountingDecision.REFUSE
        // Macro and the autofocus range (J16/J17): lens and focus settings, set after Done (as iOS).
        is RemoteCommand.SetMacro, is RemoteCommand.SetFocusRange -> MountingDecision.REFUSE
    }
}

/** The always-on log lines (the iPhone's wording and codes). */
object MountingLog {
    fun on(by: String) = "mounting: ON [MOUNTING_ON] (asked by $by); shutter off, every capture blocked"
    fun alreadyOn(by: String, first: String) = "mounting: already on [MOUNTING_ALREADY_ON] (asked by $by; on since asked by $first)"
    fun saved(s: MountingSettings) = "mounting: settings saved [MOUNTING_SAVED]: ${s.summary}"
    fun set(s: MountingSettings) = "mounting: camera set [MOUNTING_SET]: ${s.summary}"
    fun off(by: String, afterSeconds: Double) =
        String.format(Locale.US, "mounting: OFF [MOUNTING_OFF] (asked by %s) after %.0f s; shutter on again", by, afterSeconds)
    fun notOn(by: String) = "mounting: off asked but not on [MOUNTING_NOT_ON] (asked by $by)"
    fun restoring(s: MountingSettings) = "mounting: settings restored [MOUNTING_RESTORED]: ${s.summary}"
    fun nothingToRestore() = "mounting: nothing to restore [MOUNTING_RESTORED] (no settings were saved)"
    fun restoreCheck(saved: MountingSettings, now: MountingSettings): Pair<String, Boolean> {
        val diffs = MountingSettings.differences(saved, now)
        return if (diffs.isEmpty()) "mounting: restore SELF-CHECK PASS [MOUNTING_RESTORE_CHECK]: ${now.summary}" to true
        else "mounting: restore SELF-CHECK FAIL [MOUNTING_RESTORE_CHECK]: ${diffs.joinToString("; ")}" to false
    }
    fun blocked(path: MountingPath, source: CaptureSource, detail: String = "") =
        "mounting: capture BLOCKED [MOUNTING_CAPTURE_BLOCKED] path=${path.name} source=${source.text}${if (detail.isEmpty()) "" else " ($detail)"}"
    fun refused(command: String, by: String) =
        "mounting: command refused [MOUNTING_COMMAND_REFUSED] $command (asked by $by); the camera stays at 1×, focus ∞"
    fun refusedOn(by: String) = "mounting: not turned on [MOUNTING_REFUSED] – the scope focus assistant is running (asked by $by)"
    fun sideButton(outcome: String) = "side button: capture event [SIDE_BUTTON_EVENT] – $outcome"
    fun screen() = "mounting: screen shown [MOUNTING_SCREEN] (picture, banner, Done hold ${MountingTouches.DONE_HOLD_MS / 1000.0} s; every other touch ignored)"
    fun doneShort(heldSeconds: Double) = String.format(Locale.US,
        "mounting: Done released after %.1f s [MOUNTING_DONE_SHORT] – not left (hold %.1f s)", heldSeconds, MountingTouches.DONE_HOLD_MS / 1000.0)
}

/** Counts the touches the mounting screen ignores; a line at most once every [LINE_EVERY_MS]. Used on the main thread. */
class MountingTouches {
    private val counts = sortedMapOf<String, Int>()
    private var lastLineMs = Long.MIN_VALUE / 2

    /** Counts one ignored touch; returns how long to wait before [flush] (ms). */
    fun ignored(kind: String, nowMs: Long): Long {
        counts[kind] = (counts[kind] ?: 0) + 1
        return maxOf(0L, LINE_EVERY_MS - (nowMs - lastLineMs))
    }

    /** The log line for what was counted (null when nothing), and starts counting again. */
    fun flush(reason: String?, nowMs: Long): String? {
        if (counts.isEmpty()) return null
        val text = counts.entries.joinToString(", ") { (k, n) -> "$n $k${if (n == 1) "" else "s"}" }
        counts.clear()
        lastLineMs = nowMs
        return "mounting: touches ignored [MOUNTING_TOUCH_IGNORED]: $text${reason?.let { " ($it)" } ?: ""}"
    }

    companion object {
        const val LINE_EVERY_MS = 5_000L
        /** Done must be held this long to leave (a clamp's brief press does not end it). */
        const val DONE_HOLD_MS = 1_500L
        /** A finger that moved more than this (px) was a swipe, not a tap. */
        const val SWIPE_PX = 10f
    }
}
