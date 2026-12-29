//
// File: DigiScope/CameraPreview.swift
// Description: Live camera preview with tap handling (reports screen point and camera point),
//              and the adjusted live view drawn over it when the view is set to Enhanced.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): preview taps logged with position
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): press and hold (0.5 s, one finger) for AE/AF lock; the tap waits for the hold to fail
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb
//               worker, build 10 regression fixes): one preview layer per session for the app's life (SharedPreview),
//               moved between screens instead of a new layer each time; connecting a layer is timed and logged
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): SharedPreview.setRendering (screen dark: preview not drawn)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): SharedPreview.inputChanged puts back the rotation and drawing after a camera swap (E23)
//

import AVFoundation
import SwiftUI

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    /// (point in view, point in camera coordinates 0...1)
    /// The tap in the preview's own coordinates, the camera point, and where the finger was on the screen (window).
    var onTap: (CGPoint, CGPoint, CGPoint?) -> Void
    /// Press and hold (Design/Press-And-Hold.md): AE/AF lock there. Same points as onTap.
    var onHold: ((CGPoint, CGPoint, CGPoint?) -> Void)? = nil

    func makeUIView(context: Context) -> PreviewHost {
        let view = PreviewHost(preview: SharedPreview.view(for: session))
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        // Hold: one finger, 0.5 s, moving at most 10 pt. The tap waits for it to fail, which happens the moment a short
        // touch lifts, so a tap is not slowed; two-finger pinches are a separate view (PinchGestures.swift).
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleHold(_:)))
        hold.minimumPressDuration = HoldTiming.minimumDuration
        hold.numberOfTouchesRequired = 1
        tap.require(toFail: hold)
        view.addGestureRecognizer(hold)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ uiView: PreviewHost, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject {
        var parent: CameraPreview
        init(parent: CameraPreview) { self.parent = parent }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let host = gesture.view as? PreviewHost else { return }
            let view = host.preview
            // The camera point comes from the preview's own (un-flipped) coordinates: the view carries the flip
            // transform, so location(in: view) is the point in the camera's picture. The point drawn on screen (the
            // focus box) is where the finger is: the host's coordinates, which match the preview's shown frame
            // (review E13 2026-12-27: the box was drawn on the opposite side with Flip picture on).
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: gesture.location(in: view))
            let point = gesture.location(in: host)
            // Touch log: where the finger was and what it does (the preview is the whole frame).
            // The screen position too: with the loupe's 4x scale the local point says nothing about where the finger was
            // (field report 2026-12-15: taps on the top bar arrived here as "outside the photo").
            let screen = gesture.location(in: nil)
            CaptureDiagnostics.mark(String(format: "touch: camera preview tap at %.0f,%.0f pt of %.0fx%.0f, screen %.0f,%.0f (camera point %.2f,%.2f)",
                                           point.x, point.y, view.bounds.width, view.bounds.height, screen.x, screen.y,
                                           devicePoint.x, devicePoint.y))
            if let why = PinchTapGuard.ignoreReason() {
                CaptureDiagnostics.mark("tap ignored on the camera preview: \(why)")
                return
            }
            parent.onTap(point, devicePoint, screen)
        }

        @objc func handleHold(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, let host = gesture.view as? PreviewHost, let onHold = parent.onHold else { return }
            let view = host.preview
            // As handleTap: camera point from the un-flipped preview, drawn point where the finger is.
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: gesture.location(in: view))
            let point = gesture.location(in: host)
            let screen = gesture.location(in: nil)
            CaptureDiagnostics.mark(String(format: "touch: camera preview hold at %.0f,%.0f pt of %.0fx%.0f, screen %.0f,%.0f (camera point %.2f,%.2f)",
                                           point.x, point.y, view.bounds.width, view.bounds.height, screen.x, screen.y,
                                           devicePoint.x, devicePoint.y))
            onHold(point, devicePoint, screen)
        }
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        override init(frame: CGRect) {
            super.init(frame: frame)
            applyFlip()
            NotificationCenter.default.addObserver(forName: FlipMode.changed, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.applyFlip() }
            }
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func layoutSubviews() {
            super.layoutSubviews()
            // The app is portrait-only, so the preview is always rotated for portrait.
            if let connection = previewLayer.connection, connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        }

        /// The flipped picture (FlipMode.swift): a transform on this view, so no pixel is touched. A tap's location in
        /// this view comes back through the transform, so the layer's camera-point conversion stays right.
        func applyFlip() {
            let mode = FlipMode.current
            let s = mode.previewScale
            transform = CGAffineTransform(scaleX: s.x, y: s.y)
            CaptureDiagnostics.mark("flip: preview view \(mode.logName) (view transform \(Int(s.x)),\(Int(s.y)), no pixel cost)")
        }
    }

    /// What a screen holds: the shared preview view (SharedPreview), taken over when the screen appears, filling it.
    /// The gestures are the host's, so each screen keeps its own taps and holds.
    final class PreviewHost: UIView {
        let preview: PreviewView

        init(preview: PreviewView) {
            self.preview = preview
            super.init(frame: .zero)
            backgroundColor = .black
            adopt()
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        /// Moves the shared view here (from the screen that had it). A view has one superview, so the screen going
        /// away simply loses it; the layer stays connected to the session (no reconnect, no freeze).
        func adopt() {
            guard preview.superview !== self else { return }
            let from = preview.superview == nil ? "nothing (first screen)" : "the previous screen"
            preview.removeFromSuperview()
            // Bounds and centre, not frame: the view may carry the flip transform (FlipMode), and a view's frame is
            // undefined under a transform. Laid out in layoutSubviews, so no autoresizing.
            place()
            addSubview(preview)
            CaptureDiagnostics.mark("camera preview: the live picture's layer taken over from \(from), no reconnect [PREVIEW_LAYER_REUSED]")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { adopt() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if preview.superview === self { place() }
        }

        private func place() {
            preview.bounds = CGRect(origin: .zero, size: bounds.size)
            preview.center = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }
}

/// One preview layer per capture session for the app's life. Build 10 regression (iPhone 12, 2026-12-26): every switch
/// between the camera screen and the mounting screen froze the camera phone for 8.4–9.2 s (no log line, no touch, no
/// link reply; the remote's Mounting button seemed to do nothing for 9 s). Each screen made its own
/// AVCaptureVideoPreviewLayer, and connecting a new layer to the running session blocks the main thread. Now the layer is
/// made once and moved between screens (CameraPreview.PreviewHost). Connecting it is timed: over 1 s is logged as an
/// error [PREVIEW_LAYER_SLOW], so a freeze of this kind shows in the log next time.
@MainActor
enum SharedPreview {
    private static var views: [ObjectIdentifier: CameraPreview.PreviewView] = [:]

    static func view(for session: AVCaptureSession) -> CameraPreview.PreviewView {
        if let view = views[ObjectIdentifier(session)] { return view }
        let view = CameraPreview.PreviewView()
        let started = Date()
        view.previewLayer.session = session
        let ms = Date().timeIntervalSince(started) * 1000
        // Show the whole frame, so what you see is what you shoot.
        view.previewLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
        views[ObjectIdentifier(session)] = view
        CaptureDiagnostics.mark(PreviewLayerLog.connected(ms: ms, sessionRunning: session.isRunning),
                                level: ms > PreviewLayerLog.slowMs ? .error : .info)
        return view
    }

    /// The screen is dark (Screen off, or the power saver with a remote): the preview layer stops drawing, not just
    /// hidden under a black cover (battery research 2026-12-27, recommendation 1: the hidden picture kept the display
    /// pipeline compositing). Photos, the remote's live picture and every check keep working: they read the video data
    /// output, a separate connection. Main thread; logged when it changes.
    static func setRendering(_ on: Bool, session: AVCaptureSession, reason: String) {
        let key = ObjectIdentifier(session)
        wantedRendering[key] = on
        let view = view(for: session)
        guard let connection = view.previewLayer.connection else {
            // At launch with Screen off saved, the camera's input is still being added: the connection appears later
            // enabled, and nothing else re-applies (review 2026-12-27). Tried again every 0.5 s for 15 s with the latest
            // wish, logged once.
            CaptureDiagnostics.mark("camera preview drawing \(on ? "on" : "off") waiting: no connection yet (\(reason))")
            retryRendering(session: session, attempt: 0)
            return
        }
        guard connection.isEnabled != on else { return }
        connection.isEnabled = on
        CaptureDiagnostics.mark("camera preview drawing \(on ? "on" : "OFF (screen dark, picture not drawn)") (\(reason)) [PREVIEW_RENDERING]")
    }

    /// The camera input was swapped (E23 Scope / No scope, main): the preview layer gets a new connection, which starts
    /// unrotated and drawing. Puts back the portrait rotation (otherwise set only on layout) and the last drawing wish
    /// (a dark screen stays undrawn). Logged with what was applied.
    static func inputChanged(session: AVCaptureSession, reason: String) {
        let view = view(for: session)
        guard let connection = view.previewLayer.connection else {
            CaptureDiagnostics.mark("camera preview after a camera swap: no connection yet (\(reason)); drawing wish retried")
            if wantedRendering[ObjectIdentifier(session)] != nil { retryRendering(session: session, attempt: 0) }
            return
        }
        var applied: [String] = []
        if connection.isVideoRotationAngleSupported(90), connection.videoRotationAngle != 90 {
            connection.videoRotationAngle = 90
            applied.append("rotation 90°")
        }
        if let on = wantedRendering[ObjectIdentifier(session)], connection.isEnabled != on {
            connection.isEnabled = on
            applied.append("drawing \(on ? "on" : "OFF (screen dark)")")
        }
        CaptureDiagnostics.mark("camera preview after a camera swap (\(reason)): \(applied.isEmpty ? "nothing to put back" : applied.joined(separator: ", ")) [PREVIEW_RENDERING]")
    }

    /// The last drawing wish per session (main), for the retry.
    private static var wantedRendering: [ObjectIdentifier: Bool] = [:]

    private static func retryRendering(session: AVCaptureSession, attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak session] in MainActor.assumeIsolated {
            guard let session, let on = wantedRendering[ObjectIdentifier(session)] else { return }
            guard let connection = view(for: session).previewLayer.connection else {
                if attempt < 30 { retryRendering(session: session, attempt: attempt + 1) } else {
                    CaptureDiagnostics.mark("camera preview drawing \(on ? "on" : "off") never applied: no connection after 15 s", level: .warning)
                }
                return
            }
            guard connection.isEnabled != on else { return }
            connection.isEnabled = on
            CaptureDiagnostics.mark("camera preview drawing \(on ? "on" : "OFF (screen dark, picture not drawn)") (applied once the camera connected, after \(String(format: "%.1f", Double(attempt + 1) * 0.5)) s) [PREVIEW_RENDERING]")
        } }
    }
}

/// The preview layer's log line.
enum PreviewLayerLog {
    /// Connecting the layer for longer than this is a freeze the user notices.
    static let slowMs = 1000.0

    static func connected(ms: Double, sessionRunning: Bool) -> String {
        let text = String(format: "camera preview: layer connected to the session in %.0f ms (session %@)", ms,
                          sessionRunning ? "running" : "not running yet")
        return ms > slowMs ? text + " – SLOW, the screen was frozen meanwhile [PREVIEW_LAYER_SLOW]" : text + " [PREVIEW_LAYER_CONNECTED]"
    }
}

/// Adjusted live view: shows frames from CameraModel.localFrameSink, fitted exactly like the
/// camera preview underneath (whole frame, aspect fit), so it lines up with taps and overlays.
/// Draws nothing until the first frame arrives (the original shows through); touches pass
/// through to the preview. CameraScreen turns the frame processing on and off.
struct AdjustedPreview: UIViewRepresentable {
    let camera: CameraModel

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.layer.contentsGravity = .resizeAspect
        camera.localFrameSink = { [weak view] image in
            DispatchQueue.main.async { view?.layer.contents = image }
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
