//
// File: DigiScope/PinchGestures.swift
// Description: Pinch on the live picture, on the camera phone and the remote (operator 2026-12-18): two fingers zoom,
//              three fingers focus (PinchMapping.swift says by how much). iOS's own pinch takes two fingers only, so a
//              small recogniser reads the fingers itself. It sits on the window and takes only touches that start on
//              the picture (PinchControls marks where that is), and only once two or more fingers are down: single
//              taps, the loupe's drag and every button work as before. Adding a third finger to a zoom switches to
//              focus from where the lens is; lifting a finger while focusing ends the pinch (never a stray zoom). Sends the same commands the sliders send (zoom, lens position), at most
//              30 a second. Does not focus while the scope focus assistant holds the lens.
//              Logged: one line per pinch, "touch: two-finger pinch zoom 1.00 → 2.40 (camera phone)" or
//              "touch: three-finger pinch focus lens 0.500 → 0.560 (remote)", and why a pinch was ignored.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-18)
// Created: 2026-12-18
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): pinch zoom down to the camera phone's minZoom (0.5× in No scope, E23)
//

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Marks the picture's area for pinches. Draws nothing and takes no touches itself.
struct PinchControls: UIViewRepresentable {
    /// "camera phone" or "remote", for the log.
    let phone: String
    /// The camera's current zoom, lens and scope-focus state (nil: no camera state yet).
    let current: () -> RemoteState?
    let send: (RemoteCommand) -> Void

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ uiView: AnchorView, context: Context) { context.coordinator.parent = self }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class AnchorView: UIView {
        weak var coordinator: Coordinator?
        private var installed: SpreadRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let old = installed {
                old.view?.removeGestureRecognizer(old)
                installed = nil
            }
            guard let window, let coordinator else { return }
            let recognizer = SpreadRecognizer(target: coordinator, action: #selector(Coordinator.changed(_:)))
            recognizer.anchor = self
            recognizer.delegate = coordinator
            // Once a pinch is recognised, the picture's other touches (a loupe drag begun by the first finger) end.
            recognizer.cancelsTouchesInView = true
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            window.addGestureRecognizer(recognizer)
            installed = recognizer
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: PinchControls
        private var segment = -1
        private var kind: PinchMapping.Kind?
        private var startZoom = 1.0, maxZoom = 1.0, minZoom = 1.0, startLens = 0.5
        private var lastZoom: Double?, lastLens: Double?
        private var lastSend = Date.distantPast
        private var ignoredReason: String?

        init(parent: PinchControls) { self.parent = parent }

        /// Only touches that start on the picture itself: never one on a menu, a sheet or anything else shown over it.
        /// Before 2026-12-19 any touch inside the picture's area counted, a menu item over the picture included: a
        /// second contact on the picture (a thumb resting there) and a tap on the menu could start a "pinch", and a
        /// started pinch cancels the other touches, so the menu item never acted (operator: menu items unreliable).
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let anchor = (gestureRecognizer as? SpreadRecognizer)?.anchor,
                  anchor.bounds.contains(touch.location(in: anchor)) else { return false }
            guard let root = anchor.window?.rootViewController, root.presentedViewController == nil,
                  let view = touch.view, view.isDescendant(of: root.view) else { return false }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc func changed(_ r: SpreadRecognizer) {
            switch r.state {
            case .began, .changed:
                if r.segment != segment {
                    finish()
                    begin(r)
                }
                apply(r.scale, final: false)
            case .ended, .cancelled, .failed:
                if r.segment == segment { apply(r.scale, final: true) }
                finish()
            default:
                break
            }
        }

        private func begin(_ r: SpreadRecognizer) {
            segment = r.segment
            kind = r.kind
            // A started pinch cancels the picture's other touches: always on record, with or without a change.
            CaptureDiagnostics.mark("touch: \(r.kind == .focus ? "three" : "two")-finger pinch began on the picture (\(parent.phone)); other touches there cancelled")
            lastZoom = nil
            lastLens = nil
            ignoredReason = nil
            guard let state = parent.current() else {
                ignoredReason = "no camera state yet"
                return
            }
            startZoom = state.zoom
            maxZoom = state.maxZoom
            minZoom = state.minZoom ?? 1
            startLens = Double(state.lensPosition)
            if kind == .focus, state.scopeFocus != nil {
                ignoredReason = "the scope focus assistant holds the lens"
            }
        }

        private func apply(_ scale: Double, final: Bool) {
            guard let kind, ignoredReason == nil else { return }
            // At most 30 a second while moving; the last value always goes out.
            guard final || Date().timeIntervalSince(lastSend) >= 1.0 / 30 else { return }
            switch kind {
            case .zoom:
                let value = PinchMapping.zoom(start: startZoom, scale: scale, maxZoom: maxZoom, minZoom: minZoom)
                guard abs(value - (lastZoom ?? startZoom)) >= 0.005 else { return }
                lastZoom = value
                lastSend = Date()
                parent.send(.setZoom(value))
            case .focus:
                let value = PinchMapping.lens(start: startLens, scale: scale)
                // The lens stops at 255 positions: a smaller change moves nothing.
                guard abs(value - (lastLens ?? startLens)) >= 1.0 / 510 else { return }
                lastLens = value
                lastSend = Date()
                parent.send(.setLensPosition(Float(value)))
            }
        }

        private func finish() {
            defer { kind = nil; segment = -1 }
            guard let kind else { return }
            if let ignoredReason {
                CaptureDiagnostics.mark("touch: \(kind == .zoom ? "two" : "three")-finger pinch ignored: \(ignoredReason) (\(parent.phone))")
                return
            }
            switch kind {
            case .zoom:
                guard let lastZoom else { return }
                CaptureDiagnostics.mark(String(format: "touch: two-finger pinch zoom %.2f → %.2f (%@)", startZoom, lastZoom, parent.phone))
            case .focus:
                guard let lastLens else { return }
                CaptureDiagnostics.mark(String(format: "touch: three-finger pinch focus lens %.3f → %.3f (%@)", startLens, lastLens, parent.phone))
            }
        }
    }
}

/// Reads two or more fingers on the picture: how many, and how far their spread changed since they were put down
/// (a new count starts a new segment with a new baseline). Begins only once the spread really changes.
final class SpreadRecognizer: UIGestureRecognizer {
    weak var anchor: UIView?
    private var down: Set<UITouch> = []
    private var baseline: CGFloat = 0
    private(set) var kind: PinchMapping.Kind?
    private(set) var scale = 1.0
    /// Changes whenever the finger count changes the kind (the coordinator then takes fresh start values).
    private(set) var segment = 0

    private func points() -> [CGPoint] { down.map { $0.location(in: anchor) } }

    private func restart() {
        let newKind = PinchMapping.kind(fingers: down.count)
        guard newKind != kind || baseline == 0 else { return }
        kind = newKind
        baseline = PinchMapping.spread(points())
        scale = 1
        segment += 1
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        down.formUnion(touches)
        if down.count >= 2 { PinchTapGuard.noteMultiTouch(); restart() }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard down.count >= 2, baseline > 1 else { return }
        scale = Double(PinchMapping.spread(points()) / baseline)
        if state == .possible {
            if PinchMapping.started(scale: scale) { state = .began }
        } else if state == .began || state == .changed {
            state = .changed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }

    private func lift(_ touches: Set<UITouch>) {
        if down.count >= 2 { PinchTapGuard.noteMultiTouch() }
        down.subtract(touches)
        // Fingers come off one at a time: once focusing, losing a finger ends the pinch rather than turning the last
        // two into a zoom (iPhone 13, 2026-12-18 14:15:05: each three-finger focus was followed by a stray zoom).
        if kind == .focus, down.count < 3 {
            state = (state == .began || state == .changed) ? .ended : .failed
            return
        }
        if down.count < 2 {
            state = (state == .began || state == .changed) ? .ended : .failed
        } else {
            restart()
        }
    }

    override func reset() {
        super.reset()
        down = []
        baseline = 0
        kind = nil
        scale = 1
    }
}
