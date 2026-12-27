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
//              Not verified on a device: no iPhone 16 is available to the fleet (2026-12-27).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, cameracontrol)
// Created: 2026-12-27
//

import AVFoundation
import os

/// Owns the Camera Control sliders and is the session's controls delegate.
final class CameraControlBridge: NSObject, AVCaptureSessionControlsDelegate {
    private var zoomSlider: AVCaptureSlider?
    private var focusSlider: AVCaptureSlider?
    private weak var model: CameraModel?
    /// Changes applied and refused since the controls were installed (the log's running count).
    private let counts = OSAllocatedUnfairLock(initialState: (applied: 0, refused: 0))

    /// Inside the session's begin/commitConfiguration, after the camera input is added.
    func install(on session: AVCaptureSession, device: AVCaptureDevice, model: CameraModel) {
        guard session.supportsControls else {
            CaptureDiagnostics.mark("camera control: not on this phone (no Camera Control button)")
            return
        }
        self.model = model
        for control in session.controls { session.removeControl(control) }
        let maxZoom = Double(device.maxAvailableVideoZoomFactor)
        let range = CameraControlMapping.zoomRange(maxZoom: maxZoom)
        zoomRange = range
        let zoom = AVCaptureSlider(String(localized: "Zoom", comment: "Camera Control button: the zoom slider"),
                                   symbolName: "plus.magnifyingglass", in: range)
        zoom.setActionQueue(.main) { [weak self] value in self?.zoomChanged(value, maxZoom: maxZoom) }
        let focus = AVCaptureSlider(String(localized: "Focus", comment: "Camera Control button: the focus slider"),
                                    symbolName: "scope", in: 0...1, step: CameraControlMapping.focusStep)
        focus.setActionQueue(.main) { [weak self] value in self?.focusChanged(value) }
        // Values are set on the action queue (main), as AVCaptureSlider requires.
        let startZoom = Double(device.videoZoomFactor), startLens = device.lensPosition
        var added: [String] = []
        for (name, slider) in [("zoom", zoom), ("focus", focus)] where session.canAddControl(slider) {
            session.addControl(slider)
            added.append(name)
        }
        zoomSlider = zoom
        focusSlider = focus
        // A launch with mounting mode still on turns it on before the camera starts: the sliders start greyed out then.
        let mounting = model.mountingFlag.withLock { $0 }
        zoom.isEnabled = !mounting
        focus.isEnabled = !mounting
        session.setControlsDelegate(self, queue: .main)
        showZoom(startZoom)
        showLens(startLens)
        CaptureDiagnostics.mark("camera control: installed \(added.joined(separator: ", ")) (zoom 1–\(String(format: "%.1f", maxZoom))×, focus in steps of 1/255)")
    }

    /// Main: mounting mode on or off (MountingCapture). The sliders are greyed out while mounting.
    func setMounting(_ on: Bool) {
        guard zoomSlider != nil else { return }
        zoomSlider?.isEnabled = !on
        focusSlider?.isEnabled = !on
        CaptureDiagnostics.mark("camera control: \(on ? "off while mounting" : "on again after mounting")")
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

    /// The lens moved elsewhere.
    func showLens(_ position: Float) {
        onMain { [weak self] in
            guard let s = self?.focusSlider else { return }
            let v = CameraControlMapping.lens(from: position)
            if abs(s.value - v) > CameraControlMapping.focusStep / 2 { s.value = v }
        }
    }

    private var zoomRange: ClosedRange<Float> = 1...10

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

    private func zoomChanged(_ value: Float, maxZoom: Double) {
        guard decide("zoom"), let model else { return }
        let zoom = CameraControlMapping.zoom(from: value, maxZoom: maxZoom)
        model.setZoom(CGFloat(zoom))
        CaptureDiagnostics.mark(String(format: "camera control: zoom %.2f×", zoom))
    }

    private func focusChanged(_ value: Float) {
        guard decide("focus"), let model else { return }
        let lens = CameraControlMapping.lens(from: value)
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
        CaptureDiagnostics.mark("camera control: controls hidden (\(c.applied) changes applied, \(c.refused) refused)")
    }
}
