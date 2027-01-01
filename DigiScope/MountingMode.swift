//
// File: DigiScope/MountingMode.swift
// Description: Mounting mode's rules (Design/Mounting-Mode.md; operator 2026-12-26 14:35: "the iphone 13 keeps taking
//              pictures as i try to mount it on the scope … a mounting mode where it just focuses on infinity and 1x zoom
//              and just shows what it sees on the screen"). Pure (Foundation only), so Tools/MountingMode/MountingModeCheck
//              checks them on the Mac:
//                - MountingMachine: on/off with who asked and the camera settings saved at "on"; a second "on" or an
//                  "off" while off changes nothing (and says so in the log);
//                - MountingSettings: the settings mounting mode changes (zoom, focus, exposure) and the restore check
//                  that compares what came back with what was saved;
//                - MountingRules: which remote commands the camera phone still carries out while mounting (none that
//                  takes a picture or changes the camera); every RemoteCommand case must be listed (the check scans
//                  RemoteLink.swift), and an unknown one is refused;
//                - CaptureSource: what started a shutter command, named in its log line (on-screen shutter, side
//                  button, remote, Siri/Shortcuts, motion trigger, Repeat, …): the iPhone 13's log could not tell a
//                  clamp pressing the side buttons from a tap (2026-12-26);
//                - MountingLog: the always-on log lines, each with a code ("MOUNTING_ON", "MOUNTING_CAPTURE_BLOCKED", …).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
// Created: 2026-12-26
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 regression fixes): MountingLog.screenSwitch (freeze self-check) and firstAsker
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): MountingRules.remoteViewCommands (the touch test accepts them from the remote)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): setScopeMode refused while mounting (E23)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): setAspectRatio refused while mounting (a capture setting)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): setMetering and setBracket refused while mounting (capture settings)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and sharpest from before the press (J11, PreRoll.swift)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J14): setISOAuto and setISOCeiling refused while mounting
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb, J16/J17): setMacro and setFocusRange refused while mounting
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): stopAndKeep allowed while mounting (it only ends a run)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): the suggestion command refused while mounting
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): dismissFocusWarning allowed while mounting (hides a warning only)
//

import Foundation

// MARK: - Settings mounting mode changes

/// Zoom, focus and exposure as mounting mode saves them on "on" and puts them back on "off".
struct MountingSettings: Equatable {
    var zoom: Double
    /// Locked lens position (0...1), nil while the focus is automatic.
    var lockedLens: Float?
    /// Manual exposure (shutter seconds and ISO), nil while automatic.
    var manualDuration: Double?
    var manualISO: Float?
    /// Automatic exposure, locked.
    var exposureLocked: Bool
    /// The person's EV.
    var bias: Float

    /// What mounting mode sets: zoom 1×, focus at the infinity end of the lens, automatic exposure at EV 0.
    static let mounted = MountingSettings(zoom: 1, lockedLens: 1, manualDuration: nil, manualISO: nil,
                                          exposureLocked: false, bias: 0)

    /// The lens stops at positions 1/255 apart (CameraModel.setLensPosition).
    static let lensTolerance: Float = 1.5 / 255

    var summary: String {
        var parts = [String(format: "zoom %.2f×", zoom)]
        parts.append(lockedLens.map { String(format: "focus locked at lens %.3f", $0) } ?? "focus auto")
        if let d = manualDuration, let i = manualISO {
            parts.append(String(format: "exposure manual %@ ISO %.0f", Self.shutterText(d), i))
        } else {
            parts.append(exposureLocked ? "exposure auto, locked" : "exposure auto")
        }
        parts.append(String(format: "EV %+.1f", bias))
        return parts.joined(separator: ", ")
    }

    static func shutterText(_ d: Double) -> String {
        d >= 1 ? String(format: "%.1f s", d) : String(format: "1/%.0f s", 1 / max(d, 1e-6))
    }

    /// The differences between what was saved and what the camera has now; empty when everything came back.
    static func differences(saved: MountingSettings, now: MountingSettings) -> [String] {
        var out: [String] = []
        if abs(saved.zoom - now.zoom) > 0.01 { out.append(String(format: "zoom %.2f× (saved %.2f×)", now.zoom, saved.zoom)) }
        switch (saved.lockedLens, now.lockedLens) {
        case (nil, nil): break
        case (let s?, let n?):
            if abs(s - n) > lensTolerance { out.append(String(format: "lens %.3f (saved %.3f)", n, s)) }
        case (nil, let n?): out.append(String(format: "focus locked at lens %.3f (saved: auto)", n))
        case (let s?, nil): out.append(String(format: "focus auto (saved: locked at lens %.3f)", s))
        }
        switch (saved.manualDuration, now.manualDuration) {
        case (nil, nil):
            if saved.exposureLocked != now.exposureLocked {
                out.append("exposure \(now.exposureLocked ? "locked" : "not locked") (saved \(saved.exposureLocked ? "locked" : "not locked"))")
            }
        case (let s?, let n?):
            if abs(s - n) / max(s, 1e-6) > 0.02 { out.append("shutter \(shutterText(n)) (saved \(shutterText(s)))") }
            if let si = saved.manualISO, let ni = now.manualISO, abs(si - ni) > 1 {
                out.append(String(format: "ISO %.0f (saved %.0f)", ni, si))
            }
        case (nil, _?): out.append("exposure manual (saved: auto)")
        case (_?, nil): out.append("exposure auto (saved: manual)")
        }
        if abs(saved.bias - now.bias) > 0.05 { out.append(String(format: "EV %+.1f (saved %+.1f)", now.bias, saved.bias)) }
        return out
    }
}

// MARK: - State machine

/// On or off, who asked, and what to put back.
struct MountingMachine: Equatable {
    private(set) var isOn = false
    private(set) var askedBy: String?
    private(set) var since: Date?
    private(set) var saved: MountingSettings?

    enum Transition: Equatable {
        /// Turned on now: set the camera to MountingSettings.mounted.
        case entered
        /// Already on: nothing changes.
        case alreadyOn(by: String)
        /// Turned off now: put these settings back (nil: nothing was saved, e.g. on before the camera ran).
        case left(restore: MountingSettings?, after: TimeInterval)
        /// Was not on: nothing changes.
        case notOn
    }

    mutating func turnOn(by source: String, saved settings: MountingSettings?, at now: Date = Date()) -> Transition {
        if isOn { return .alreadyOn(by: askedBy ?? "?") }
        isOn = true
        askedBy = source
        since = now
        saved = settings
        return .entered
    }

    /// The settings saved at "on" arrived later (the camera was not running yet).
    mutating func save(_ settings: MountingSettings) {
        guard isOn, saved == nil else { return }
        saved = settings
    }

    mutating func turnOff(at now: Date = Date()) -> Transition {
        guard isOn else { return .notOn }
        let restore = saved, after = since.map { now.timeIntervalSince($0) } ?? 0
        self = MountingMachine()
        return .left(restore: restore, after: after)
    }
}

// MARK: - What may run while mounting

enum MountingRules {
    /// Commands the camera phone still carries out while mounting: none takes a picture or changes the camera's zoom,
    /// focus, exposure or capture settings. Views (loupe, Enhanced, Bright view), night mode and themes, the screen, the
    /// last photo's actions on photos already taken, and test bookkeeping.
    static let allowedCommands: Set<String> = [
        "setMounting", "frameAck", "dismissWarning", "setPreviewLoupe", "setPreviewLoupeArea", "moveLoupe",
        "resetFocusBest", "logFocusReading", "setPreviewEnhanced", "setViewBoost", "setNightMode", "setScreenDark",
        "setFieldPowerSaver", "setFieldPowerThreshold", "setFieldPowerMode", "controlsTestStep", "lastPhoto", "setTheme", "setStreamRate",
        // J18: Stop and keep only ends a run (none can start while mounting) and saves what it built up.
        "stopAndKeep",
        // The out-of-focus warning's tap (Design/Focus-Warning.md): hides a warning, changes nothing on the camera (no
        // warning shows while mounting; a late tap is logged as "none shown").
        "dismissFocusWarning",
    ]
    /// The allowed commands that only shape the remote's own live picture stream (its loupe crop, the next frame,
    /// the live pictures' look): a remote left open may send them at any time, so the mounting touch test
    /// (check-mounting-logs.py reads this list) accepts them from the remote. Build 10 regression run 3: the iPad
    /// reconnected 1 s after mounting turned on and sent setPreviewLoupeArea(on: false), which failed the test.
    static let remoteViewCommands: Set<String> = [
        "frameAck", "setPreviewLoupe", "setPreviewLoupeArea", "moveLoupe", "setPreviewEnhanced", "setViewBoost",
        // The remote's live-picture rate (battery package 2026-12-27): sent by itself every 10 s and on each change.
        "setStreamRate",
    ]
    /// Commands that take pictures: refused and logged as blocked captures.
    static let captureCommands: Set<String> = ["shutter", "record", "repeatRun", "darkFrames"]
    /// Commands that change the camera or its capture settings: refused (logged) so the camera stays at 1×, focus ∞.
    static let refusedCommands: Set<String> = captureCommands.union([
        "setRepeat", "setLensPosition", "focusAtInfinity", "setScopeFocus", "setTapAction", "setBurst", "setFastShutter",
        "setShutterLimit", "setPreCapture", "setHighSpeedBurst", "setPreRoll", "setPreCaptureBest", "focusAndLockCentre", "unlock", "autoFocusOnly",
        "fitZoomToEyepiece", "toggleExposureLock", "setExposureBias", "setManualExposure", "autoExposure",
        "autoWhiteBalance", "lockWhiteBalance", "setWhiteBalance", "setZoom", "focusAt", "setRaw", "setCaptureMode",
        "setLuckyTarget", "setStackFrames", "setStabilizeVideo", "setMotionTrigger", "setArmed", "setPicture", "setups",
        "lockAEAFAt",
        // Scope / No scope (E23): mounting is the same in both modes and never switches mode (standing decision
        // 2026-12-27); a switch changes the camera, so it waits until Done.
        "setScopeMode",
        // Photos' aspect ratio (Design/Aspect-Ratio.md): a capture setting, set after Done like the others.
        "setAspectRatio",
        // Metering and exposure bracketing (Design/Metering.md, Design/Bracketing.md): capture settings too.
        "setMetering", "setBracket",
        // Video settings and the Photo / Video switch (Design/Video-Settings.md): capture settings, after Done.
        "setVideoSettings", "setPhotoVideo",
        // RAW kind and photo resolution (J15, Design/RAW-And-High-Resolution.md): capture settings, set after Done.
        "setRawKind", "setPhotoResolution",
        // ISO Auto and its ceiling (J14, Design/Shutter-Priority.md): exposure settings, set after Done like manual exposure.
        "setISOAuto", "setISOCeiling",
        // Macro and the autofocus range (J16/J17, Design/Macro.md): lens and focus settings, set after Done.
        "setMacro", "setFocusRange",
        // Smart suggestions (E29, Design/Smart-Suggestions.md): no chip shows while mounting; a late answer would change
        // the mode or exposure, so it is refused like the setting it carries.
        "suggestion",
    ])

    /// The case name of a command as the log writes it ("shutter(delay: 0)" -> "shutter").
    static func kind(ofLogText text: String) -> String {
        String(text.prefix { $0 != "(" && $0 != " " })
    }

    /// Whether the camera phone carries the command out while mounting. Unknown commands are refused (a new command
    /// must be put in one of the lists; MountingModeCheck fails until it is).
    static func allows(kind: String) -> Bool { allowedCommands.contains(kind) }

    static func isCapture(kind: String) -> Bool { captureCommands.contains(kind) }
}

// MARK: - Capture paths

/// Every way a picture can be started, as named in the blocked line ("path=…").
enum MountingPath: Equatable {
    case shutter, timer, steady, sideButton, video, repeatRun, motionTrigger, darkFrames, longStack, lucky, photo
    /// The capture itself (CameraModel.runCapture): mode and what fired it (a timer or Steady press from before mounting,
    /// a queued burst, a Repeat shot).
    case capture(_ mode: String, _ trigger: String)
    /// A command refused before it reached the capture code (MountingRules.captureCommands).
    case command(_ kind: String)

    var name: String {
        switch self {
        case .shutter: return "shutter"
        case .timer: return "timer shutter"
        case .steady: return "Steady shutter"
        case .sideButton: return "side button"
        case .video: return "video recording"
        case .repeatRun: return "Repeat run"
        case .motionTrigger: return "motion trigger"
        case .darkFrames: return "dark frames"
        case .longStack: return "long stack"
        case .lucky: return "Lucky"
        case .photo: return "camera photo"
        case .capture(let mode, let trigger): return "capture \(mode) (\(trigger))"
        case .command(let kind): return "command \(kind)"
        }
    }
}

// MARK: - Who pressed the shutter

/// What started a capture, for the log line of every shutter command and every blocked capture.
enum CaptureSource: String, CaseIterable {
    case onScreenShutter = "on-screen shutter"
    case sideButton = "side button (volume or Camera Control)"
    case remote = "remote"
    case intent = "Siri/Shortcuts"
    case connector = "Mac connector"
    case motionTrigger = "motion trigger"
    case repeatRun = "Repeat"
    case queuedBurst = "queued burst"
    case test = "test"
    /// Inside the capture code (takePhoto): a path above it should have stopped first; logged as an error.
    case unknown = "unknown (inside the capture code)"

    /// The command source the camera phone's own side buttons pass to CameraModel.handle(from:).
    static let sideButtonCommandSource = "camera phone side button"
    /// This phone's own on-screen controls (the default source of CameraModel.handle).
    static let screenCommandSource = "camera phone"

    /// The source of a command, from the `from:` CameraModel.handle was given.
    static func of(commandSource s: String) -> CaptureSource {
        if s == sideButtonCommandSource { return .sideButton }
        if s == screenCommandSource { return .onScreenShutter }
        if s.contains("Siri/Shortcuts") { return .intent }
        if s.contains("Mac connector") { return .connector }
        if s.contains("test") { return .test }
        return .remote
    }

    /// The command came from this phone itself (its screen or its side buttons), not from a remote or an assistant.
    static func isThisPhone(_ commandSource: String) -> Bool {
        commandSource == screenCommandSource || commandSource == sideButtonCommandSource
    }
}

// MARK: - Log lines (always on)

enum MountingLog {
    static func on(by source: String) -> String { "mounting: ON [MOUNTING_ON] (asked by \(source)); shutter off, every capture blocked" }
    static func alreadyOn(by source: String, first: String) -> String {
        "mounting: already on [MOUNTING_ALREADY_ON] (asked by \(source); on since asked by \(first))"
    }
    static func saved(_ s: MountingSettings) -> String { "mounting: settings saved [MOUNTING_SAVED]: \(s.summary)" }
    static func set(_ s: MountingSettings) -> String { "mounting: camera set [MOUNTING_SET]: \(s.summary)" }
    static func off(by source: String, after seconds: TimeInterval) -> String {
        String(format: "mounting: OFF [MOUNTING_OFF] (asked by %@) after %.0f s; shutter on again", source, seconds)
    }
    static func notOn(by source: String) -> String { "mounting: off asked but not on [MOUNTING_NOT_ON] (asked by \(source))" }
    static func restoring(_ s: MountingSettings) -> String { "mounting: settings restored [MOUNTING_RESTORED]: \(s.summary)" }
    static func nothingToRestore() -> String { "mounting: nothing to restore [MOUNTING_RESTORED] (no settings were saved: the camera was not running)" }
    static func restoreCheck(saved: MountingSettings, now: MountingSettings) -> (line: String, ok: Bool) {
        let diffs = MountingSettings.differences(saved: saved, now: now)
        if diffs.isEmpty { return ("mounting: restore SELF-CHECK PASS [MOUNTING_RESTORE_CHECK]: \(now.summary)", true) }
        return ("mounting: restore SELF-CHECK FAIL [MOUNTING_RESTORE_CHECK]: \(diffs.joined(separator: "; "))", false)
    }
    static func blocked(_ path: MountingPath, source: CaptureSource, detail: String = "") -> String {
        "mounting: capture BLOCKED [MOUNTING_CAPTURE_BLOCKED] path=\(path.name) source=\(source.rawValue)\(detail.isEmpty ? "" : " (\(detail))")"
    }
    static func refused(_ commandText: String, by source: String) -> String {
        "mounting: command refused [MOUNTING_COMMAND_REFUSED] \(commandText) (asked by \(source)); the camera stays at 1×, focus ∞"
    }
    /// The log line of a command that takes a picture: names where it came from (CameraModel.logCommand). "(asked by …)"
    /// stays as every command line has it (check-assistant-logs.py and connector.sh look for it).
    static func shutterCommand(_ commandText: String, commandSource: String) -> String {
        "command \(commandText) (asked by \(commandSource)) source=\(CaptureSource.of(commandSource: commandSource).rawValue)"
    }
    /// A side-button capture event (volume buttons, Camera Control, a Bluetooth shutter that sends volume up).
    static func sideButtonEvent(phase: String, outcome: String) -> String {
        "side button: capture event \(phase) [SIDE_BUTTON_EVENT] – \(outcome)"
    }
    /// The screen switch after on or off: how late the main thread answered a call asked for 0.1 s later. Over
    /// `slowSwitchSeconds` the screen was frozen (build 10 regression 2026-12-26: 8.4–9.2 s at every switch, a new
    /// preview layer per screen; the remote's Mounting button seemed to do nothing).
    static let slowSwitchSeconds = 1.0
    static func screenSwitch(_ what: String, lateSeconds: Double) -> (line: String, ok: Bool) {
        let ok = lateSeconds <= slowSwitchSeconds
        let line = String(format: "mounting: screen switch (%@) SELF-CHECK %@ [MOUNTING_SWITCH_TIME]: the app answered %.2f s late%@",
                          what, ok ? "PASS" : "FAIL", max(0, lateSeconds), ok ? "" : " – the screen was frozen")
        return (line, ok)
    }
    /// What a launch with mounting mode on records as who first asked: the first asker kept, not wrapped again at every
    /// launch (build 10 regression: "first asked by launch (on when the app closed; first asked by launch (…" grew at
    /// every relaunch).
    static func firstAsker(saved: String?, source: String) -> String {
        guard let saved, !saved.isEmpty else { return source }
        return saved
    }
}

/// Saved between launches: mounting mode stays on until it is turned off deliberately, even if the app is closed.
enum MountingDefaults {
    static let onKey = "mountingMode.on"
    static let byKey = "mountingMode.by"
    /// "Side buttons take a photo" (camera phone; default on, as before 2026-12-26).
    static let sideButtonsKey = "sideButtonsShutter"
}
