//
// File: DigiScope/CameraControlButton.swift
// Description: The Camera Control button on iPhone 16 and later (plan E15, operator 2026-12-27): a light press opens the
//              justScope controls, Zoom and Focus, and sliding along the button changes them without touching the screen
//              (no shake on the scope). Zoom goes through CameraModel.setZoom and focus through setLensPosition, in the
//              lens's own 1/255 steps (CameraControlMapping). While mounting mode is on, both are switched off and any
//              change that still arrives is refused and logged. The full press takes a photo through the existing
//              capture event (onCameraCaptureEvent), which already obeys mounting mode. Only installed where the session
//              supports controls (iPhone 16 and later); elsewhere one log line says so. Logged: installed or not
//              supported, each change applied or refused, the controls shown and hidden.
//              Review fixes (2026-12-27): the zoom slider stops at the app's own zoom limit (15× or the camera's maximum,
//              whichever is lower), so it never snaps back; the focus slider follows the lens when it moves by itself
//              (autofocus, mounting mode's focus ∞), at most 5 times a second; the bridge's state lives on the main
//              queue only.
//              Not verified on a device: no iPhone 16 is available to the fleet (2026-12-27).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, cameracontrol)
// Created: 2026-12-27
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): install in user zoom (wideFactor), and again after a Scope / No scope camera swap (E23)
//

import AVFoundation
import os

/// Owns the Camera Control sliders and is the session's controls delegate.
/// Threading: `install` runs on the session queue, inside its configuration. Every stored property below except
/// `counts` (its own lock) is read and written on the main queue only: `install` hands its results over with one
/// main-queue hop, and the sliders' actions, the controls delegate and every caller of setMounting/showZoom/showLens/
/// lensMovedByItself run on main.
final class CameraControlBridge: NSObject, AVCaptureSessionControlsDelegate {
    // Main queue only.
    private var zoomSlider: AVCaptureSlider?
    private var focusSlider: AVCaptureSlider?
    private weak var model: CameraModel?
    private var zoomRange: ClosedRange<Float> = 1...10
    /// When the button itself last changed the lens: the lens's own movement towards that value is not echoed back.
    private var lastButtonFocus: TimeInterval = -.infinity
    /// When the focus slider last followed the lens, and the newest position still waiting (throttle).
    private var lastLensFollow: TimeInterval = -.infinity
    private var pendingLens: Float?
    private var lensFollowScheduled = false
    /// Changes applied and refused since the controls were installed (the log's running count).
    private let counts = OSAllocatedUnfairLock(initialState: (applied: 0, refused: 0, followed: 0))

    /// The focus slider follows a lens moving by itself at most this often (5 a second: smooth enough to watch,
    /// no per-frame cost while autofocus runs).
    static let lensFollowInterval: TimeInterval = 0.2
    /// After the button moves the lens, the lens's own travel is not shown for this long (it would drag the slider back).
    static let buttonFocusQuiet: TimeInterval = 0.6

    /// Inside the session's begin/commitConfiguration, after the camera input is added (session queue).
    /// `wideFactor` (E23 Scope / No scope): the camera's zoom at 1x user zoom (2 on a virtual camera that starts at the
    /// ultra wide, else 1), so the slider works in user zoom like every other zoom control. Called again after a swap.
    func install(on session: AVCaptureSession, device: AVCaptureDevice, model: CameraModel, wideFactor: Double = 1) {
        guard session.supportsControls else {
            CaptureDiagnostics.mark("camera control: not on this phone (no Camera Control button)")
            return
        }
        for control in session.controls { session.removeControl(control) }
        // The app's own zoom limit (CameraModel.maxZoom comes from the same rule), not the camera's maximum: the
        // whole slider travel is usable and nothing past the limit snaps back.
        let factor = max(wideFactor, 1)
        let deviceMax = Double(device.maxAvailableVideoZoomFactor) / factor
        let range = CameraControlMapping.zoomRange(deviceMax: deviceMax)
        let zoom = AVCaptureSlider(String(localized: "Zoom", comment: "Camera Control button: the zoom slider"),
                                   symbolName: "plus.magnifyingglass", in: range)
        zoom.setActionQueue(.main) { [weak self] value in self?.zoomChanged(value, deviceMax: deviceMax) }
        let focus = AVCaptureSlider(String(localized: "Focus", comment: "Camera Control button: the focus slider"),
                                    symbolName: "scope", in: 0...1, step: CameraControlMapping.focusStep)
        focus.setActionQueue(.main) { [weak self] value in self?.focusChanged(value) }
        let startZoom = Double(device.videoZoomFactor) / factor, startLens = device.lensPosition
        var added: [String] = []
        for (name, slider) in [("zoom", zoom), ("focus", focus)] where session.canAddControl(slider) {
            session.addControl(slider)
            added.append(name)
        }
        session.setControlsDelegate(self, queue: .main)
        DispatchQueue.main.async { [weak self, weak model] in
            guard let self, let model else { return }
            self.model = model
            self.zoomRange = range
            self.zoomSlider = zoom
            self.focusSlider = focus
            // A launch with mounting mode still on turns it on before the camera starts: the sliders start greyed
            // out then. Read here, on main, so a change made meanwhile is not missed. Values and isEnabled are set on
            // the action queue (main), as AVCaptureSlider requires.
            let mounting = model.mountingFlag.withLock { $0 }
            zoom.isEnabled = !mounting
            focus.isEnabled = !mounting
            self.showZoom(startZoom)
            self.showLens(startLens)
        }
        CaptureDiagnostics.mark("camera control: installed \(added.joined(separator: ", ")) (zoom 1–\(String(format: "%.1f", Double(range.upperBound)))×, camera's own maximum \(String(format: "%.1f", deviceMax))× in user zoom, wide factor \(String(format: "%.2f", factor)), focus in steps of 1/255)")
    }

    /// Main: mounting mode on or off (MountingCapture). The sliders are greyed out while mounting.
    func setMounting(_ on: Bool) {
        onMain { [weak self] in
            guard let self, self.zoomSlider != nil else { return }
            self.zoomSlider?.isEnabled = !on
            self.focusSlider?.isEnabled = !on
            CaptureDiagnostics.mark("camera control: \(on ? "off while mounting" : "on again after mounting")")
        }
    }

    /// The zoom changed elsewhere (screen, remote), so the button shows the same value. A slider's value may only be
    /// set on its action queue (main) and inside its range.
    func showZoom(_ zoom: Double) {
        onMain { [weak self] in
            guard let self, let s = self.zoomSlider else { return }
            let v = CameraControlMapping.clamped(Float(zoom), to: self.zoomRange)
            if abs(s.value - v) > 0.005 { s.value = v }
        }
    }

    /// The lens was set elsewhere (screen, remote).
    func showLens(_ position: Float) {
        onMain { [weak self] in
            guard let s = self?.focusSlider else { return }
            let v = CameraControlMapping.lens(from: position)
            if abs(s.value - v) > CameraControlMapping.focusStep / 2 { s.value = v }
        }
    }

    /// Main: the camera reports a new lens position (CameraModel's lensPosition observer), e.g. autofocus or mounting
    /// mode's focus ∞. The slider follows at most every `lensFollowInterval`, always ending on the newest position;
    /// nothing at all happens on a phone without the button.
    func lensMovedByItself(_ position: Float) {
        guard focusSlider != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastButtonFocus < Self.buttonFocusQuiet { return }
        pendingLens = position
        guard !lensFollowScheduled else { return }
        let wait = Self.lensFollowInterval - (now - lastLensFollow)
        if wait <= 0 {
            followLens()
        } else {
            lensFollowScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                self?.lensFollowScheduled = false
                self?.followLens()
            }
        }
    }

    private func followLens() {
        guard let v = pendingLens else { return }
        pendingLens = nil
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastButtonFocus < Self.buttonFocusQuiet { return }
        lastLensFollow = now
        counts.withLock { $0.followed += 1 }
        showLens(v)
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    private func decide(_ control: String) -> Bool {
        guard let model else { return false }
        let decision = CameraControlMapping.decide(mounting: model.mountingFlag.withLock { $0 },
                                                   scopeFocusRunning: model.scopeFocus != nil, control: control)
        switch decision {
        case .apply:
            counts.withLock { $0.applied += 1 }
            return true
        case .refused(let why):
            let n = counts.withLock { c -> Int in c.refused += 1; return c.refused }
            CaptureDiagnostics.mark("camera control: \(why) (\(n) refused so far)", level: .warning)
            return false
        }
    }

    private func zoomChanged(_ value: Float, deviceMax: Double) {
        guard decide("zoom"), let model else { return }
        let zoom = CameraControlMapping.zoom(from: value, deviceMax: deviceMax)
        model.setZoom(CGFloat(zoom))
        CaptureDiagnostics.mark(String(format: "camera control: zoom %.2f×", zoom))
    }

    private func focusChanged(_ value: Float) {
        guard decide("focus"), let model else { return }
        let lens = CameraControlMapping.lens(from: value)
        lastButtonFocus = ProcessInfo.processInfo.systemUptime
        pendingLens = nil
        model.setLensPosition(lens)
        CaptureDiagnostics.mark(String(format: "camera control: focus lens %.3f", lens))
    }

    // MARK: AVCaptureSessionControlsDelegate (main queue)

    func sessionControlsDidBecomeActive(_ session: AVCaptureSession) {
        CaptureDiagnostics.mark("camera control: controls shown (light press)")
    }

    func sessionControlsWillEnterFullscreenAppearance(_ session: AVCaptureSession) {
        CaptureDiagnostics.mark("camera control: full-screen controls")
    }

    func sessionControlsWillExitFullscreenAppearance(_ session: AVCaptureSession) {}

    func sessionControlsDidBecomeInactive(_ session: AVCaptureSession) {
        let c = counts.withLock { $0 }
        CaptureDiagnostics.mark("camera control: controls hidden (\(c.applied) changes applied, \(c.refused) refused, focus slider followed the lens \(c.followed) times)")
    }
}
