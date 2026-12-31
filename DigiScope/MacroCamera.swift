//
// File: DigiScope/MacroCamera.swift
// Description: The camera side of Macro (J16, Design/Macro.md) and the autofocus range limit (J17,
//              Design/Focus-Range-Limit.md); the rules are in MacroRules.swift.
//                - refreshMacroCapability: No scope's camera's lenses as the phone reports them (closest focus in mm,
//                  autofocus or fixed focus) -> the plan, logged at camera start and after each camera swap;
//                - setMacro: No scope only. Ultra wide plan: the virtual camera switches to its ultra wide (zoom below the
//                  first switch-over, waited for), the lens is then held and cropped to the main lens's framing, continuous
//                  autofocus with the range near. Main-lens plan: the main lens held, focus locked at its closest
//                  position (setLensPosition, the one manual focus path), peaking on, and the message that this phone
//                  has no macro lens. Off: lens switching back to the usual rule, the focus from before Macro back;
//                - setFocusRange / applyFocusRange: AVCaptureDevice.autoFocusRangeRestriction where the camera supports
//                  it (Apple: a hint), read back and logged;
//                - macroTestAfterRestore: device-test launch arguments (-diagScopeMode, -diagFocusRange, -diagMacro).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)
// Created: 2026-12-30
//

import AVFoundation
import Foundation

extension CameraModel {
    // MARK: Capability

    /// The lenses of a camera as MacroRules reads them: each physical lens's kind, closest focus (mm; -1 when the
    /// camera does not say) and whether it autofocuses.
    nonisolated static func macroLenses(of d: AVCaptureDevice) -> [MacroRules.Lens] {
        let physical = d.isVirtualDevice ? d.constituentDevices : [d]
        return physical.map {
            MacroRules.Lens(kind: lensKind($0.deviceType), minFocusMM: Double($0.minimumFocusDistance),
                            autofocus: $0.isFocusModeSupported(.autoFocus))
        }
    }

    /// Main: works out how Macro is done on this phone from No scope's camera (the one in use in No scope, else looked
    /// up), logs it and publishes it.
    func refreshMacroCapability(reason: String) {
        let mode = scopeMode
        sessionQueue.async {
            let camera = mode == .noScope ? self.device : Self.scopeCamera(for: .noScope)
            guard let camera else { return }
            let cap = MacroRules.capability(lenses: Self.macroLenses(of: camera))
            CaptureDiagnostics.mark(MacroLog.capability(cap, device: camera.localizedName) + " (\(reason))")
            DispatchQueue.main.async { if self.macroCapability != cap { self.macroCapability = cap } }
        }
    }

    // MARK: Macro on / off

    /// Main: Macro on or off, from a button, the remote, a saved setting or a configuration.
    func setMacro(_ on: Bool, source: String) {
        guard on != macroOn else {
            CaptureDiagnostics.mark("[MACRO] already \(on ? "on" : "off"), asked by \(source)")
            return
        }
        guard on else {
            macroOn = false
            stopMacroOnCamera(reason: "turned off by \(source)")
            return
        }
        guard MacroRules.allowed(scopeMode) else {
            CaptureDiagnostics.mark(MacroLog.refused(reason: "Scope keeps its one lens", by: source), level: .warning)
            show("Macro is for No scope – switch to No scope")
            return
        }
        guard !(isCapturing || isRecording || isRepeating || isLongStacking) else {
            CaptureDiagnostics.mark(MacroLog.refused(reason: "taking pictures", by: source), level: .warning)
            show("Macro not changed while taking pictures – try again after it")
            return
        }
        guard device != nil else {
            CaptureDiagnostics.mark(MacroLog.refused(reason: "camera not running", by: source), level: .warning)
            return
        }
        macroOn = true
        macroFocusBefore = .some(isFocusLocked ? lensPosition : nil)
        startMacroOnCamera(source: source)
    }

    /// Session queue: calls `done` with the lens streaming once it is `kind`, or after `deadline` with whatever streams.
    private func waitForLens(_ kind: ScopeLens.Kind, on d: AVCaptureDevice, deadline: CFTimeInterval,
                             done: @escaping (ScopeLens.Kind) -> Void) {
        let now: ScopeLens.Kind = d.isVirtualDevice ? d.activePrimaryConstituent.map { Self.lensKind($0.deviceType) } ?? .wide : .wide
        if now == kind || CACurrentMediaTime() >= deadline {
            done(now)
            return
        }
        sessionQueue.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, self.device === d else { return }
            self.waitForLens(kind, on: d, deadline: deadline, done: done)
        }
    }

    /// Session queue, device not locked: sets the lens switching (where the camera has any) and the camera's zoom.
    private func setSwitching(_ d: AVCaptureDevice, locked: Bool?, deviceZoom: CGFloat?) {
        do {
            try d.lockForConfiguration()
            if let locked, d.isVirtualDevice, d.activePrimaryConstituentDeviceSwitchingBehavior != .unsupported {
                d.setPrimaryConstituentDeviceSwitchingBehavior(locked ? .locked : .auto, restrictedSwitchingBehaviorConditions: [])
                lensLockApplied = locked
            }
            if let z = deviceZoom {
                d.videoZoomFactor = max(d.minAvailableVideoZoomFactor, min(z, d.maxAvailableVideoZoomFactor))
            }
            d.unlockForConfiguration()
        } catch {
            CaptureDiagnostics.mark("[MACRO] the camera could not be set: \(error.localizedDescription)", level: .error)
        }
    }

    private func startMacroOnCamera(source: String) {
        let plan = macroCapability.plan
        let userZoomBefore = Double(zoom)
        // The ultra wide plan focuses continuously (a close subject moves in and out of the shallow depth).
        if plan == .ultraWide { autoFocusOnly() }
        sessionQueue.async {
            guard let d = self.device else { return }
            // Read again from the camera in use: the published plan may be from before a camera swap.
            let cap = MacroRules.capability(lenses: Self.macroLenses(of: d))
            let info = self.sessionLensInfo
            self.macroLensHeld = true
            let switchable = d.isVirtualDevice && d.activePrimaryConstituentDeviceSwitchingBehavior != .unsupported
            if cap.plan == .ultraWide, switchable, info.lenses.first == .ultraWide {
                // Let the camera switch to its ultra wide (its full picture), wait for it, then hold it and crop.
                self.setSwitching(d, locked: false, deviceZoom: 1)
                self.waitForLens(.ultraWide, on: d, deadline: CACurrentMediaTime() + 1.5) { lens in
                    let crop = MacroRules.ultraWideZoom(userZoom: 1, wideFactor: info.wideFactor,
                                                        maxDeviceZoom: Double(d.maxAvailableVideoZoomFactor))
                    self.setSwitching(d, locked: true, deviceZoom: CGFloat(crop))
                    let range = self.applyFocusRangeNow(d, effective: .near)
                    CaptureDiagnostics.mark(MacroLog.onUltraWide(minMM: cap.ultraWideMinMM, deviceZoom: Double(d.videoZoomFactor),
                                                                 userZoom: 1, lens: lens.rawValue, range: range)
                                            + String(format: " (user zoom before %.2f, asked by %@)", userZoomBefore, source),
                                            level: lens == .ultraWide ? .info : .error)
                    DispatchQueue.main.async {
                        if self.macroCapability != cap { self.macroCapability = cap }
                        // The user zoom says 1x (the main lens's framing) on both phones.
                        self.zoom = 1
                        self.cameraControls.showZoom(1)
                        self.macroSelfCheck(plan: .ultraWide)
                    }
                }
                return
            }
            // No macro lens (or a camera that cannot switch): the main lens, held, at its closest focus.
            let mainZoom: CGFloat? = info.lenses.first == .ultraWide && userZoomBefore < 1 ? CGFloat(info.wideFactor) : nil
            self.setSwitching(d, locked: false, deviceZoom: mainZoom)
            self.waitForLens(.wide, on: d, deadline: CACurrentMediaTime() + 1.5) { lens in
                self.setSwitching(d, locked: true, deviceZoom: nil)
                let why = cap.plan == .ultraWide ? "this camera cannot hold its ultra wide" : cap.whyNotUltraWide
                // A virtual camera (the iPhone 12/13's Back Dual Wide) cannot lock a lens position (device run
                // 2026-12-30 23:35: "focus set to lens 0.0 refused"): there autofocus limited to Near is the closest
                // focus helper instead (MacroRules.mainClosestFocus).
                let lockable = d.isLockingFocusWithCustomLensPositionSupported
                DispatchQueue.main.async {
                    let fallback = MacroRules.Capability(plan: .mainClosest, ultraWideMinMM: cap.ultraWideMinMM,
                                                         mainMinMM: cap.mainMinMM, whyNotUltraWide: why)
                    if self.macroCapability != fallback { self.macroCapability = fallback }
                    if userZoomBefore < 1 { self.zoom = 1; self.cameraControls.showZoom(1) }
                    let how = MacroRules.mainClosestFocus(lensLockSupported: lockable)
                    if how == .lockedClosest { self.setLensPosition(MacroRules.closestLensPosition) } else { self.autoFocusOnly() }
                    let peakingWasOn = UserDefaults.standard.bool(forKey: FocusPeaking.defaultsKey)
                    if !peakingWasOn {
                        UserDefaults.standard.set(true, forKey: FocusPeaking.defaultsKey)
                        self.macroTurnedPeakingOn = true
                    }
                    CaptureDiagnostics.mark(MacroLog.onMainClosest(minMM: cap.mainMinMM, why: why, focus: how,
                                                                   peakingTurnedOn: !peakingWasOn)
                                            + " (lens now \(lens.rawValue), asked by \(source))",
                                            level: lens == .wide ? .info : .error)
                    self.show("Macro: closest focus of the main lens (this phone has no macro lens)")
                    self.applyFocusRange(reason: "Macro on")
                    self.macroSelfCheck(plan: .mainClosest, focus: how)
                }
            }
        }
    }

    /// Main: Macro off: the usual lens switching, the camera's zoom for the user zoom again (the camera picks its lens),
    /// the focus from before Macro, peaking as it was, the chosen range.
    private func stopMacroOnCamera(reason: String) {
        let plan = macroCapability.plan
        let before = macroFocusBefore ?? nil
        macroFocusBefore = nil
        let running = isCapturing || isRecording || isRepeating || isLongStacking
        sessionQueue.async {
            self.macroLensHeld = false
            DispatchQueue.main.async {
                self.applyLensLock(running: running)
                self.setZoom(self.zoom)
                if let lens = before { self.setLensPosition(lens) } else { self.autoFocusOnly() }
                if self.macroTurnedPeakingOn {
                    UserDefaults.standard.set(false, forKey: FocusPeaking.defaultsKey)
                    self.macroTurnedPeakingOn = false
                }
                CaptureDiagnostics.mark(MacroLog.off(plan: plan, reason: reason,
                                                     focusBack: before.map { String(format: "lens %.3f", $0) } ?? "autofocus"))
                self.applyFocusRange(reason: "Macro off")
            }
        }
    }

    /// Main, on a switch to Scope: Macro ends without touching the camera (it is being swapped; Scope's own focus rule
    /// and one lens follow). No scope's saved settings keep Macro on, so it comes back there.
    func endMacroForModeSwitch(to mode: ScopeMode) {
        let plan = macroCapability.plan
        macroOn = false
        macroFocusBefore = nil
        if macroTurnedPeakingOn {
            UserDefaults.standard.set(false, forKey: FocusPeaking.defaultsKey)
            macroTurnedPeakingOn = false
        }
        sessionQueue.async { self.macroLensHeld = false }
        CaptureDiagnostics.mark(MacroLog.off(plan: plan, reason: "switched to \(mode.rawValue)", focusBack: "the mode's own focus"))
    }

    /// Main: a second and a half after Macro turns on, what the camera actually does: the lens streaming, its zoom and
    /// lens position, read from the device (FAIL at error level when it is not the plan's).
    private func macroSelfCheck(plan: MacroRules.Plan, focus: MacroRules.MainFocus? = nil) {
        sessionQueue.asyncAfter(deadline: .now() + 1.5) {
            guard let d = self.device else { return }
            let lens: ScopeLens.Kind = d.isVirtualDevice ? d.activePrimaryConstituent.map { Self.lensKind($0.deviceType) } ?? .wide : .wide
            let position = d.lensPosition
            let restriction = d.isAutoFocusRangeRestrictionSupported ? Self.rangeName(d.autoFocusRangeRestriction) : "unsupported"
            let ok = MacroRules.selfCheckOK(plan: plan, lens: lens, lensPosition: position, focus: focus,
                                            continuousAF: d.focusMode == .continuousAutoFocus, restriction: restriction)
            DispatchQueue.main.async {
                guard self.macroOn else { return }
                CaptureDiagnostics.mark(MacroLog.selfCheck(plan: plan, lens: lens.rawValue, deviceZoom: Double(d.videoZoomFactor),
                                                           lensPosition: position, ok: ok)
                                        + ", focus \(Self.focusModeName(d.focusMode)), range \(restriction)",
                                        level: ok ? .info : .error)
            }
        }
    }

    // MARK: Autofocus range (J17)

    /// Main: the person's range for No scope. Scope takes none (its focus is at infinity): a range other than Full is
    /// refused there and logged.
    func setFocusRange(_ r: FocusRange, source: String) {
        if r != .full, !FocusRange.offered(scopeMode) {
            CaptureDiagnostics.mark(FocusRangeLog.refused(r, reason: "Scope holds focus at infinity", by: source), level: .warning)
            return
        }
        let changed = r != focusRange
        focusRange = r
        if changed { CaptureDiagnostics.mark(FocusRangeLog.chosen(r, mode: scopeMode, by: source)) }
        applyFocusRange(reason: changed ? "set by \(source)" : source)
    }

    /// Main: by raw value (the remote's command); an unknown value is refused and logged.
    func setFocusRange(raw: String, source: String) {
        guard let r = FocusRange(rawValue: raw) else {
            CaptureDiagnostics.mark("[FOCUS_RANGE] unknown range \"\(raw)\" refused, asked by \(source)", level: .warning)
            return
        }
        setFocusRange(r, source: source)
    }

    /// Main -> session queue: the range in effect (FocusRange.effective) on the camera, read back and logged.
    func applyFocusRange(reason: String) {
        let chosen = focusRange, mode = scopeMode, macro = macroOn
        let effective = FocusRange.effective(chosen: chosen, mode: mode, macroOn: macro)
        sessionQueue.async {
            guard let d = self.device else { return }
            let supported = d.isAutoFocusRangeRestrictionSupported
            let readBack = self.applyFocusRangeNow(d, effective: effective)
            CaptureDiagnostics.mark(FocusRangeLog.applied(chosen: chosen, effective: effective, mode: mode, macroOn: macro,
                                                          supported: supported, readBack: readBack, reason: reason))
            DispatchQueue.main.async { if self.focusRangeSupported != supported { self.focusRangeSupported = supported } }
        }
    }

    /// Session queue: sets the restriction where supported and returns what the camera says now (".none" etc.).
    @discardableResult
    private func applyFocusRangeNow(_ d: AVCaptureDevice, effective: FocusRange) -> String {
        guard d.isAutoFocusRangeRestrictionSupported else { return "unsupported" }
        let wanted: AVCaptureDevice.AutoFocusRangeRestriction
        switch effective {
        case .full: wanted = .none
        case .near: wanted = .near
        case .far: wanted = .far
        }
        if d.autoFocusRangeRestriction != wanted {
            do {
                try d.lockForConfiguration()
                d.autoFocusRangeRestriction = wanted
                d.unlockForConfiguration()
            } catch {
                CaptureDiagnostics.mark("[FOCUS_RANGE] the camera could not be set: \(error.localizedDescription)", level: .error)
            }
        }
        return Self.rangeName(d.autoFocusRangeRestriction)
    }

    nonisolated static func rangeName(_ r: AVCaptureDevice.AutoFocusRangeRestriction) -> String {
        switch r {
        case .none: return "none"
        case .near: return "near"
        case .far: return "far"
        @unknown default: return "other"
        }
    }

    // MARK: Device test

    /// Device test (Tools/DeviceTests/macro.sh), diagnostics launches only: -diagScopeMode scope|noScope switches mode
    /// first; then, once the mode's own settings are on the camera, -diagFocusRange full|near|far and -diagMacro YES|NO.
    func macroTestAfterRestore() {
        let d = UserDefaults.standard
        guard CaptureDiagnostics.isEnabled else { return }
        let wantMode = d.string(forKey: "diagScopeMode").flatMap(ScopeMode.init(rawValue:))
        let wantRange = d.string(forKey: "diagFocusRange").flatMap(FocusRange.init(rawValue:))
        let wantMacro = d.object(forKey: "diagMacro") != nil ? d.bool(forKey: "diagMacro") : nil
        guard wantMode != nil || wantRange != nil || wantMacro != nil else { return }
        // After the start's own restore (focus, zoom, the saved Macro) has reached the camera.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            CaptureDiagnostics.mark("[MACRO] test: mode \(wantMode?.rawValue ?? "as is") (now \(self.scopeMode.rawValue)), range \(wantRange?.rawValue ?? "as is"), macro \(wantMacro.map { $0 ? "on" : "off" } ?? "as is"); capability \(self.macroCapability.plan.rawValue), Macro now \(self.macroOn ? "on" : "off"), range now \(self.focusRange.rawValue)")
            var wait = 0.0
            if let m = wantMode, m != self.scopeMode {
                _ = self.setScopeMode(m, source: "test")
                wait = 4
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                if let r = wantRange { self.setFocusRange(r, source: "test") }
                if let on = wantMacro { self.setMacro(on, source: "test") }
            }
        }
    }
}
