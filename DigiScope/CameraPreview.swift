//
// File: DigiScope/CameraPreview.swift
// Description: Live camera preview with tap handling (reports screen point and camera point),
//              and the adjusted live view drawn over it when the view is set to Enhanced.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): preview taps logged with position
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): press and hold (0.5 s, one finger) for AE/AF lock; the tap waits for the hold to fail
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

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        // Show the whole frame, so what you see is what you shoot.
        view.previewLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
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

    func updateUIView(_ uiView: PreviewView, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject {
        var parent: CameraPreview
        init(parent: CameraPreview) { self.parent = parent }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? PreviewView else { return }
            let point = gesture.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: point)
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
            guard gesture.state == .began, let view = gesture.view as? PreviewView, let onHold = parent.onHold else { return }
            let point = gesture.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: point)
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

        override func layoutSubviews() {
            super.layoutSubviews()
            // The app is portrait-only, so the preview is always rotated for portrait.
            if let connection = previewLayer.connection, connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        }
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
