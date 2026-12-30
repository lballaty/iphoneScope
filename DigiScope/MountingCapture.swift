//
// File: DigiScope/MountingCapture.swift
// Description: Mounting mode on the camera phone (Design/Mounting-Mode.md; rules in MountingMode.swift). On: any capture
//              running or pending is stopped, the user's zoom, focus and exposure are saved, and the camera is set to
//              zoom 1×, focus locked at the infinity end of the lens, automatic exposure at EV 0. While on, every capture
//              path asks mountingBlocks first and stops with a "capture BLOCKED" line naming the path and its source;
//              commands that would change the camera are refused (logged); no settings are saved. Off (only by the Done
//              hold on this phone or the remote's Done): the saved settings are put back and checked 3 s later
//              ("restore SELF-CHECK PASS|FAIL"). Mounting mode survives the app being backgrounded or closed: it is
//              saved, and a launch with it on sets the camera again.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
// Created: 2026-12-26
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 regression fixes): both screen switches timed ([MOUNTING_SWITCH_TIME]); who first asked is kept
//               across launches instead of being wrapped again at each one
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/noscopequality): the settings before mounting saved under the current mode's key (ScopeModeSettings)
//

import Foundation

extension CameraModel {
    // MARK: Guards (every capture path)

    /// True (and logged, with a short on-screen message) when mounting mode is on and the capture must not start.
    /// `source` defaults to where the command being handled came from.
    func mountingBlocks(_ path: MountingPath, source: CaptureSource? = nil) -> Bool {
        guard mountingFlag.withLock({ $0 }) else { return false }
        let from = source ?? CaptureSource.of(commandSource: commandSource)
        CaptureDiagnostics.mark(MountingLog.blocked(path, source: from), level: .warning)
        let note = { [weak self] in
            guard let self else { return }
            self.mountingBlockedCount += 1
            if Date().timeIntervalSince(self.mountingMessageAt) >= 2 {
                self.mountingMessageAt = Date()
                self.show("Mounting – shutter off")
            }
        }
        if Thread.isMainThread { note() } else { DispatchQueue.main.async(execute: note) }
        return true
    }

    /// The last guard before the camera is asked for a photo (any queue). Reaching it while mounting means a path above
    /// missed its check, so it is logged as an error.
    func mountingRefusesPhoto() throws {
        guard mountingFlag.withLock({ $0 }) else { return }
        CaptureDiagnostics.mark(MountingLog.blocked(.photo, source: .unknown, detail: "a capture path above did not check mounting mode"),
                                level: .error)
        throw MountingBlockedError()
    }

    /// Where a capture came from, from what fired it (runCapture).
    static func captureSource(of trigger: SetupTrigger) -> CaptureSource? {
        switch trigger.kind {
        case .motionTrigger: return .motionTrigger
        case .repeatRun: return .repeatRun
        case .volumeButton: return .sideButton
        case .remote: return .remote
        default: return nil
        }
    }

    /// Commands refused while mounting (handle): captures as blocked captures, camera changes as refused commands.
    func refusedWhileMounting(_ command: RemoteCommand) -> Bool {
        guard mounting.isOn else { return false }
        let kind = MountingRules.kind(ofLogText: command.logText)
        if MountingRules.allows(kind: kind) { return false }
        if MountingRules.isCapture(kind: kind) {
            _ = mountingBlocks(.command(kind))
            return true
        }
        CaptureDiagnostics.mark(MountingLog.refused(command.logText, by: commandSource), level: .warning)
        return true
    }

    // MARK: Side buttons

    /// A capture event from the side buttons (volume buttons, Camera Control, a Bluetooth shutter sending volume up),
    /// logged with its phase and what came of it. Returns the preflight question to ask before a video, stack or Repeat
    /// start (the screen asks it), else nil. While mounting the press is blocked (logged with source=side button).
    func sideButtonEvent(phase: String, ended: Bool, timerSeconds: Int) -> (question: LocalizedStringResource, command: RemoteCommand)? {
        guard ended else {
            CaptureDiagnostics.mark(MountingLog.sideButtonEvent(phase: phase, outcome: "nothing yet (a press acts when it ends)"))
            return nil
        }
        let command = snapshot.shutterCommand(delay: timerSeconds)
        if mounting.isOn {
            CaptureDiagnostics.mark(MountingLog.sideButtonEvent(phase: phase, outcome: "mounting mode: ignored"))
            handle(command, from: CaptureSource.sideButtonCommandSource)
            return nil
        }
        if let question = snapshot.shownPreflightQuestion(for: command) {
            CaptureDiagnostics.mark(MountingLog.sideButtonEvent(phase: phase, outcome: "preflight asked: \(question.english)"))
            return (question, command)
        }
        CaptureDiagnostics.mark(MountingLog.sideButtonEvent(phase: phase, outcome: "\(command.logText) sent"))
        handle(command, from: CaptureSource.sideButtonCommandSource)
        return nil
    }

    // MARK: On and off

    func setMounting(_ on: Bool, source: String) {
        if on { enterMounting(source: source) } else { leaveMounting(source: source) }
    }

    private var cameraRunning: Bool {
        if case .running = status { return true }
        return false
    }

    private func enterMounting(source: String) {
        if mounting.isOn {
            CaptureDiagnostics.mark(MountingLog.alreadyOn(by: source, first: mounting.askedBy ?? "?"))
            return
        }
        if scopeFocus != nil {
            CaptureDiagnostics.mark("mounting: not turned on [MOUNTING_REFUSED] – the scope focus assistant is running (asked by \(source))",
                                    level: .warning)
            show("Finish the scope focus assistant before mounting")
            return
        }
        // The camera's settings now (a change not yet saved included), once the saved ones have been put back at start.
        let ready = cameraRunning && savedSettings != nil
        let saved = ready ? Self.mountingSettings(of: currentSettings()) : nil
        _ = mounting.turnOn(by: source, saved: saved)
        mountingFlag.withLock { $0 = true }
        cameraControls.setMounting(true)
        UserDefaults.standard.set(true, forKey: MountingDefaults.onKey)
        // Who first asked is kept across launches (a launch restoring it does not wrap it again).
        UserDefaults.standard.set(MountingLog.firstAsker(saved: UserDefaults.standard.string(forKey: MountingDefaults.byKey), source: source),
                                  forKey: MountingDefaults.byKey)
        CaptureDiagnostics.mark(MountingLog.on(by: source))
        timeScreenSwitch("to the mounting screen")
        stopCapturesForMounting()
        guard let saved else {
            CaptureDiagnostics.mark("mounting: the camera is not running yet; zoom 1× and focus ∞ are set when it starts")
            return
        }
        // Written as the user's settings now, so a launch after the app is closed while mounting gets them back.
        let full = currentSettings()
        if full != savedSettings {
            full.save(scopeMode)
            savedSettings = full
            CaptureDiagnostics.mark("settings saved: \(full.summary) (before mounting mode)")
        }
        CaptureDiagnostics.mark(MountingLog.saved(saved))
        applyMountedCamera()
    }

    private func leaveMounting(source: String) {
        guard case .left(let restore, let after) = mounting.turnOff() else {
            CaptureDiagnostics.mark(MountingLog.notOn(by: source))
            return
        }
        mountingFlag.withLock { $0 = false }
        cameraControls.setMounting(false)
        UserDefaults.standard.removeObject(forKey: MountingDefaults.onKey)
        UserDefaults.standard.removeObject(forKey: MountingDefaults.byKey)
        CaptureDiagnostics.mark(MountingLog.off(by: source, after: after))
        timeScreenSwitch("back to the camera screen")
        guard let restore else {
            CaptureDiagnostics.mark(MountingLog.nothingToRestore())
            return
        }
        restoreAfterMounting(restore)
    }

    /// How long the screen switch after on or off froze the app: a call asked for 0.1 s later runs only once SwiftUI has
    /// drawn the new screen (MountingLog.screenSwitch; a FAIL line is an error, check-mounting-logs.py fails on it).
    private func timeScreenSwitch(_ what: String) {
        let asked = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let check = MountingLog.screenSwitch(what, lateSeconds: Date().timeIntervalSince(asked) - 0.1)
            CaptureDiagnostics.mark(check.line, level: check.ok ? .info : .error)
        }
    }

    /// At start, once the saved settings are back (restoreSettings): mounting mode on when the app closed, or turned on
    /// before the camera ran, sets the camera now; the settings it puts back are the saved ones.
    func mountingAfterRestore() {
        if !mounting.isOn, UserDefaults.standard.bool(forKey: MountingDefaults.onKey) {
            let first = UserDefaults.standard.string(forKey: MountingDefaults.byKey) ?? "?"
            setMounting(true, source: "launch (on when the app closed; first asked by \(first))")
            return
        }
        guard mounting.isOn, mounting.saved == nil else { return }
        // The saved settings, not the live ones: an exposure lock comes back only 1.5 s after start.
        let saved = Self.mountingSettings(of: savedSettings ?? currentSettings())
        mounting.save(saved)
        CaptureDiagnostics.mark(MountingLog.saved(saved))
        applyMountedCamera()
    }

    // MARK: Camera

    static func mountingSettings(of s: SavedCameraSettings) -> MountingSettings {
        MountingSettings(zoom: s.zoom, lockedLens: s.lockedLensPosition, manualDuration: s.manualDuration,
                         manualISO: s.manualISO, exposureLocked: s.exposureLocked == true, bias: s.exposureBias)
    }

    /// Ends what is running or waiting, so nothing is taken while mounting. A picture already being taken finishes and
    /// is saved (it cannot be called back).
    private func stopCapturesForMounting() {
        if burstQueued != nil {
            burstQueued = nil
            CaptureDiagnostics.mark("mounting: the queued burst was dropped")
        }
        if isRecording {
            stopRecording()
            CaptureDiagnostics.mark("mounting: recording stopped (the video is saved)")
        }
        if isRepeating {
            stopRepeat(reason: "Mounting – shutter off")
        }
        if isLongStacking {
            MainActor.assumeIsolated { stopLongStack(reason: "mounting mode") }
        }
        if lucky.isActive {
            lucky.finish(reason: "mounting mode")
            CaptureDiagnostics.mark("mounting: Lucky run ended (the frames so far are combined and saved)")
        }
        if countdown != nil || isWaitingForSteady {
            CaptureDiagnostics.mark("mounting: a timer or Steady shot was waiting; it is blocked when it comes due")
        }
        if isCapturing {
            CaptureDiagnostics.mark("mounting: a picture was being taken; it finishes and is saved")
        }
    }

    /// Zoom 1×, focus locked at the infinity end of the lens, automatic exposure at EV 0; read back 1.5 s later.
    private func applyMountedCamera() {
        endAEAFLock("mounting mode")
        setAutoExposure()
        setExposureBias(0)
        setZoom(1)
        setLensPosition(1)
        CaptureDiagnostics.mark(MountingLog.set(.mounted))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.mounting.isOn else { return }
            self.deviceReadback { text, _ in
                CaptureDiagnostics.mark("mounting: camera reads back [MOUNTING_READBACK]: \(text)")
            }
        }
    }

    /// The settings saved at "on", put back the way a launch puts saved settings back; checked 3 s later.
    private func restoreAfterMounting(_ s: MountingSettings) {
        setZoom(CGFloat(s.zoom))
        if let lens = s.lockedLens { setLensPosition(lens) } else { autoFocusOnly() }
        if let d = s.manualDuration, let i = s.manualISO {
            setManualExposure(duration: d, iso: i)
        } else {
            setAutoExposure()
            if s.exposureLocked {
                // Locked again once automatic exposure has settled, as at launch (it holds the light of now).
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    guard let self, !self.mounting.isOn, !self.isExposureLocked, !self.isManualExposure else { return }
                    self.toggleExposureLock()
                    CaptureDiagnostics.mark("mounting: exposure locked again after settling")
                }
            }
        }
        setExposureBias(s.bias)
        CaptureDiagnostics.mark(MountingLog.restoring(s))
        holdSettingsSave()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, !self.mounting.isOn else { return }
            let check = MountingLog.restoreCheck(saved: s, now: Self.mountingSettings(of: self.currentSettings()))
            CaptureDiagnostics.mark(check.line, level: check.ok ? .info : .error)
        }
    }
}

/// takePhoto refused because mounting mode is on.
struct MountingBlockedError: LocalizedError {
    var errorDescription: String? { String(localized: "Mounting – shutter off") }
}
