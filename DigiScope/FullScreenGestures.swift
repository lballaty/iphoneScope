//
// File: DigiScope/FullScreenGestures.swift
// Description: Full-screen drags on the live picture, on the camera phone and on the remote (iPhone, iPad, Mac)
//              (operator 2026-12-30: "drag up and down for exposure and sideways for shutter speed"). Rules, steps and
//              limits in FullScreenGestureRules.swift. One finger: the first 12 pt decide the axis, kept for the drag;
//              up/down sets the exposure compensation (ISO in manual exposure), sideways the shutter speed with ISO
//              following (or the shutter limit where the camera can't take a custom exposure). A big readout shows the
//              value while dragging and fades 1.2 s after the finger lifts. A tap with two fingers sets exposure back
//              to auto (compensation 0, and the shutter limit as it was before a drag changed it).
//              Only in full screen and never in mounting mode. Sends the commands the Exposure tab sends
//              (setExposureBias, setManualExposure, setShutterLimit, autoExposure), at most 15 a second, the last
//              value always. Logged: each drag's start (axis, place, what it sets) and end (from → to), the two-finger
//              tap, and the one-time tip.
//              How it fits with the other touches on the picture:
//              - Pinch zoom and three-finger focus (PinchGestures.swift) stay: a second finger ends a drag, and a drag
//                never starts with two fingers down.
//              - Tap to focus/expose and the hold's AE/AF lock stay: a tap moves less than 12 pt, and the hold gives
//                up at 10 pt, before a drag starts; a started drag cancels the picture's other touches (as a pinch does).
//              - The loupe: a drag that starts on the loupe picture moves the loupe as before; one starting in the
//                margins beside it sets exposure or shutter.
//              - Double-tap is the loupe's (centre it), so going back to auto is the two-finger tap.
//              - iOS edge swipes: drags starting within 20 pt of a screen edge are left to iOS. The full-screen buttons'
//                band at the bottom takes no drags (a slipping thumb on the shutter must not change the exposure).
//              - Review's swipe is in its own screen (not full screen) and is untouched; Scope's focus at infinity is
//                untouched (no drag changes focus).
//              Like PinchControls the recogniser sits on the window and takes only touches that start on the picture
//              area, with no sheet or menu presented.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fsdragfix): operator 16:50 "super slow to react and unreliable ... shutter speed doesn't work at all".
//               Each drag's end line now carries the finger's track (moves, range, travel at the lift, the anchor's place,
//               the longest gap between touches and the main-thread lag) and the commands sent; manual up/down goes on
//               with the shutter at ISO's limit; drags stop at 1/15 s with a note under the readout saying why.
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J3/J14): the sideways drag goes past 1/15 s (to 30 s) where the camera
//               phone keeps its live view smooth; the note says "Photo 1 s · live view 1/15 s" or "Long exposure: 8 × 1 s";
//               with ISO Auto the sideways drag sends the shutter only and up/down sets the compensation
//

import QuartzCore
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// What the readout shows (main).
@MainActor
final class FullScreenGestureReadout: ObservableObject {
    @Published private(set) var text: String?
    /// A smaller line under the value: why the drag goes no further (the 1/15 s cap, the brightest/darkest end).
    @Published private(set) var note: String?
    private var hideTask: Task<Void, Never>?

    func show(_ value: String, note newNote: String? = nil) {
        hideTask?.cancel()
        if text != value { text = value }
        if note != newNote { note = newNote }
    }

    /// Fades after FullScreenGestureRules.readoutSeconds.
    func hideSoon() {
        hideTask?.cancel()
        hideTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(FullScreenGestureRules.readoutSeconds))
            guard !Task.isCancelled else { return }
            self?.text = nil
            self?.note = nil
        }
    }
}

/// Marks the picture area for the full-screen drags and the two-finger tap. Draws nothing and takes no touches itself.
struct FullScreenExposureGestures: UIViewRepresentable {
    /// "camera phone" or "remote", for the log.
    let phone: String
    let enabled: Bool
    let loupeOn: Bool
    /// The photo's rectangle inside the picture area (LoupeView.pictureRect).
    let pictureRect: CGRect
    let current: () -> RemoteState?
    let send: (RemoteCommand) -> Void
    let readout: FullScreenGestureReadout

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
        private var installed: [UIGestureRecognizer] = []

        override func didMoveToWindow() {
            super.didMoveToWindow()
            installed.forEach { $0.view?.removeGestureRecognizer($0) }
            installed = []
            guard let window, let coordinator else { return }
            let drag = OneFingerDragRecognizer(target: coordinator, action: #selector(Coordinator.dragged(_:)))
            drag.anchor = self
            drag.delegate = coordinator
            // Once a drag is recognised, the picture's other touches (its tap, its hold) end.
            drag.cancelsTouchesInView = true
            drag.delaysTouchesBegan = false
            drag.delaysTouchesEnded = false
            let reset = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.twoFingerTap(_:)))
            reset.numberOfTouchesRequired = 2
            reset.cancelsTouchesInView = false
            reset.delaysTouchesEnded = false
            reset.delegate = coordinator
            window.addGestureRecognizer(drag)
            window.addGestureRecognizer(reset)
            coordinator.anchor = self
            installed = [drag, reset]
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        typealias Rules = FullScreenGestureRules
        var parent: FullScreenExposureGestures
        weak var anchor: UIView?

        private enum Plan {
            case bias(start: Double)
            case iso(start: Double, duration: Double, minISO: Double, maxISO: Double, minDuration: Double, maxDuration: Double)
            /// `maxDuration`: the camera's own longest (beyond it a Long exposure); `isoAuto`: ISO is left to the camera.
            case shutter(stops: [Double], startIndex: Int, product: Double, minISO: Double, maxISO: Double, maxDuration: Double,
                         video: Bool, isoAuto: Bool)
            case shutterLimit(stops: [Double], startIndex: Int, maxDuration: Double)
            case none(String)
        }

        private var axis: Rules.Axis?
        private var plan: Plan = .none("not started")
        private var fromText = ""
        private var lastText: String?
        /// Why the value goes no further, for the drag's end line (nil: not at an end).
        private var lastNote: String?
        /// Commands sent in this drag (log).
        private var sends = 0
        private var beganAt: CFTimeInterval = 0
        private var firstSendMs: Double?

        /// The readout's note at the drag's 1/15 s cap (the shutter limit, and a camera phone on an older build).
        static var capNote: String {
            String(localized: "Slowest while dragging, so the live picture keeps moving",
                   comment: "Full-screen drag readout note: the drag stops at 1/15 s, longer exposures make the live picture a slide show")
        }

        /// The readout's note when the photo's shutter is slower than the live view's 1/15 s (J3).
        static func splitNote(_ seconds: Double) -> String {
            String(localized: "Photo \(Rules.shutterText(seconds)) s · live view 1/15 s",
                   comment: "Full-screen drag readout note: the photo is taken at this slow shutter, the live picture stays at 1/15 s")
        }

        private func send(_ command: RemoteCommand) {
            sends += 1
            if firstSendMs == nil { firstSendMs = (CACurrentMediaTime() - beganAt) * 1000 }
            parent.send(command)
        }

        private var throttle = GestureThrottle<RemoteCommand>(perSecond: Rules.maxSendsPerSecond)
        private var flushScheduled = false
        /// The shutter limit before the first drag that changed it (put back by the two-finger tap).
        private var limitBeforeDrags: Double??

        init(parent: FullScreenExposureGestures) { self.parent = parent }

        // MARK: Which touches

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard gestureRecognizer is OneFingerDragRecognizer else { return receives(touch) == nil }
            let why = receives(touch)
            // Operator 2026-12-30 "the gestures you added don't seem to work": every drag on the picture that is not
            // taken says why (at most one line per 10 s), so the log tells "not in full screen" from "broken".
            if let why, why != "outside the picture area", Date().timeIntervalSince(lastRefusalLog) >= 10 {
                lastRefusalLog = Date()
                log("full-screen drag not taken (\(parent.phone)): \(why) [FS_DRAG_REFUSED]")
            }
            return why == nil
        }

        private var lastRefusalLog = Date.distantPast

        /// Nil when a touch may start a drag, else why not (for the log).
        private func receives(_ touch: UITouch) -> String? {
            guard let anchor, let window = anchor.window else { return "not on screen" }
            let p = touch.location(in: anchor)
            guard anchor.bounds.contains(p) else { return "outside the picture area" }
            guard parent.enabled else { return "not in full screen (or mounting, or the screen dark)" }
            guard let root = window.rootViewController, root.presentedViewController == nil,
                  let view = touch.view, view.isDescendant(of: root.view) else { return "a sheet or menu is open" }
            return Rules.startRefusal(point: p, area: anchor.bounds.size, screenPoint: touch.location(in: window),
                                      screen: window.bounds.size, pictureRect: parent.pictureRect, loupeOn: parent.loupeOn)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        // MARK: The drag

        @objc func dragged(_ r: OneFingerDragRecognizer) {
            switch r.state {
            case .began:
                begin(r)
                apply(r.translation, final: false)
            case .changed:
                apply(r.translation, final: false)
            case .ended, .cancelled:
                apply(r.translation, final: true)
                finish(cancelled: r.state == .cancelled,
                       track: r.track.text + String(format: ", translation used %.0f,%.0f", r.translation.x, r.translation.y))
            default:
                break
            }
        }

        private func begin(_ r: OneFingerDragRecognizer) {
            axis = r.axis
            lastText = nil
            lastNote = nil
            sends = 0
            firstSendMs = nil
            beganAt = CACurrentMediaTime()
            throttle = GestureThrottle(perSecond: Rules.maxSendsPerSecond)
            let axis = r.axis ?? .vertical
            guard let s = parent.current() else {
                plan = .none("no camera state yet")
                log(Rules.beganLine(axis: axis, x: r.start.x, y: r.start.y, phone: parent.phone, acting: "ignored, no camera state yet"))
                return
            }
            if s.mounting == true {
                plan = .none("mounting mode")
            } else if axis == .vertical {
                // ISO Auto (J14): the camera picks ISO from the light, so up/down is the compensation it aims at.
                let isoAuto = s.slowShutter?.isoAuto == true
                switch Rules.verticalPath(manualExposure: s.isManualExposure && !isoAuto) {
                case .bias:
                    plan = .bias(start: Double(s.exposureBias))
                    fromText = "EV \(Rules.evText(Double(s.exposureBias)))\(isoAuto ? " (ISO Auto)" : "")"
                case .iso:
                    // Up to the camera's own longest: this drag never starts a Long exposure by itself.
                    plan = .iso(start: Double(s.iso), duration: s.exposureDuration, minISO: Double(s.minISO), maxISO: Double(s.maxISO),
                                minDuration: s.minDuration, maxDuration: s.slowShutter?.deviceMaxDuration ?? s.maxDuration)
                    fromText = "\(Rules.shutterText(s.exposureDuration)) s ISO \(Int(s.iso.rounded())) (manual exposure)"
                }
            } else {
                let video = s.captureMode == .video
                switch Rules.shutterPath(customExposureSupported: s.customExposureSupported, shutterLimitAvailable: s.fastShooting != nil) {
                case .manual:
                    // No 1/15 s cap where the camera phone keeps its live view smooth (slowShutter in its state, J3); a
                    // camera phone on an older build runs the live view at the shutter itself, so the cap stays there.
                    let stops = Rules.dragStops(minDuration: s.minDuration, maxDuration: s.maxDuration, video: video, current: s.exposureDuration,
                                                cap: s.slowShutter == nil ? Rules.autoSlowest : nil)
                    plan = .shutter(stops: stops, startIndex: Rules.nearestIndex(s.exposureDuration, in: stops),
                                    product: s.exposureDuration * Double(s.iso), minISO: Double(s.minISO), maxISO: Double(s.maxISO),
                                    maxDuration: s.slowShutter?.deviceMaxDuration ?? s.maxDuration, video: video,
                                    isoAuto: s.isManualExposure && s.slowShutter?.isoAuto == true)
                    fromText = "\(Rules.shutterText(s.exposureDuration)) s ISO \(Int(s.iso.rounded()))\(s.isManualExposure ? "" : " (auto)")"
                case .shutterLimit:
                    let limit = s.fastShooting?.shutterLimit
                    // Auto exposure runs the live view at its own shutter, so the limit keeps the 1/15 s cap: in dim light
                    // auto exposure goes right up to the limit (camera default: 1/15 s).
                    let stops = Rules.dragStops(minDuration: s.minDuration, maxDuration: s.maxDuration, video: video,
                                                current: limit ?? Rules.autoSlowest, cap: Rules.autoSlowest)
                    plan = .shutterLimit(stops: stops, startIndex: Rules.nearestIndex(limit ?? s.exposureDuration, in: stops),
                                         maxDuration: s.maxDuration)
                    fromText = "shutter limit \(limit.map(Rules.shutterText) ?? "Any") (this camera takes no custom exposure)"
                    if limitBeforeDrags == nil { limitBeforeDrags = .some(limit) }
                case .unavailable:
                    plan = .none("this camera takes neither a custom exposure nor a shutter limit")
                }
            }
            let acting: String
            switch plan {
            case .bias: acting = "exposure compensation"
            case .iso: acting = "ISO (manual exposure)"
            case .shutter: acting = "shutter speed, ISO following"
            case .shutterLimit: acting = "shutter limit (no custom exposure on this camera)"
            case .none(let why): acting = "ignored, \(why)"
            }
            log(Rules.beganLine(axis: axis, x: r.start.x, y: r.start.y, phone: parent.phone, acting: acting))
            if case .none = plan, axis == .horizontal, s.mounting != true {
                parent.readout.show(String(localized: "This camera can't set the shutter speed",
                                           comment: "Full-screen sideways drag: the camera can set neither a shutter speed nor a shutter limit"))
            }
        }

        private func apply(_ t: CGPoint, final: Bool) {
            let command: RemoteCommand
            let shown: String
            var note: String?
            lastNote = nil
            switch plan {
            case .none:
                return
            case .bias(let start):
                let value = Rules.bias(start: start, dy: Double(t.y))
                command = .setExposureBias(Float(value))
                lastText = "EV \(Rules.evText(value))"
                shown = String(localized: "EV \(Rules.evText(value))")
            case .iso(let start, let duration, let lo, let hi, let minDuration, let maxDuration):
                let ev = Rules.manualEV(dy: Double(t.y))
                let m = Rules.manualBrightness(startISO: start, startDuration: duration, evDelta: ev, minISO: lo, maxISO: hi,
                                               minDuration: minDuration, maxDuration: maxDuration)
                command = .setManualExposure(duration: m.duration, iso: Float(m.iso))
                lastText = "\(Rules.shutterText(m.duration)) s ISO \(Int(m.iso.rounded()))"
                shown = String(localized: "\(Rules.shutterText(m.duration)) s · ISO \(Int(m.iso.rounded()))",
                               comment: "Full-screen drag readout: shutter speed (for example 1/500) and ISO")
                if m.limit == "brightest" {
                    note = String(localized: "Brightest this drag can go",
                                  comment: "Full-screen drag readout note: manual exposure at the highest ISO and slowest shutter")
                    lastNote = "brightest (\(Rules.shutterText(maxDuration)) s, the camera's longest, and the highest ISO)"
                } else if m.duration > Rules.liveSlowest * 1.001 {
                    note = Self.splitNote(m.duration)
                    lastNote = "photo \(Rules.shutterText(m.duration)) s, live view 1/15 s"
                } else if m.limit == "darkest" {
                    note = String(localized: "Darkest this drag can go",
                                  comment: "Full-screen drag readout note: manual exposure at the lowest ISO and fastest shutter")
                    lastNote = "darkest"
                }
            case .shutter(let stops, let startIndex, let product, let lo, let hi, let maxDuration, let video, let isoAuto):
                let i = Rules.shutterIndex(startIndex: startIndex, dx: Double(t.x), count: stops.count)
                let d = stops[i]
                if isoAuto {
                    // ISO Auto: the shutter only; the camera's loop picks the ISO from the light.
                    command = .setManualExposure(duration: d, iso: nil)
                    lastText = "\(Rules.shutterText(d)) s ISO Auto"
                    shown = String(localized: "\(Rules.shutterText(d)) s · ISO Auto",
                                   comment: "Full-screen drag readout: shutter speed (for example 1/500) with ISO chosen automatically")
                } else {
                    let iso = Rules.isoFollowing(duration: d, exposureProduct: product, minISO: lo, maxISO: hi)
                    command = .setManualExposure(duration: d, iso: Float(iso))
                    lastText = "\(Rules.shutterText(d)) s ISO \(Int(iso.rounded()))"
                    shown = String(localized: "\(Rules.shutterText(d)) s · ISO \(Int(iso.rounded()))",
                                   comment: "Full-screen drag readout: shutter speed (for example 1/500) and ISO")
                }
                // The readout stays honest about what the photo and the live view get (J3).
                switch Rules.liveNote(duration: d, deviceMax: maxDuration, video: video) {
                case .none:
                    if i == stops.count - 1, !video, Rules.atDragCap(d, maxDuration: maxDuration) {
                        // A camera phone on an older build: the drag keeps its 1/15 s cap there.
                        note = Self.capNote
                        lastNote = "capped at the drag's slowest 1/15 s (camera phone on an older build)"
                    }
                case .split:
                    note = Self.splitNote(d)
                    lastNote = "photo \(Rules.shutterText(d)) s, live view 1/15 s"
                case .longExposure(let frames, let frame):
                    note = String(localized: "Long exposure: \(frames) × \(Rules.shutterText(frame)) s",
                                  comment: "Full-screen drag readout note: a shutter longer than the camera's longest is made of this many frames of its longest, for example 8 × 1 s")
                    lastNote = "Long exposure \(frames) × \(Rules.shutterText(frame)) s"
                }
            case .shutterLimit(let stops, let startIndex, let maxDuration):
                let i = Rules.shutterIndex(startIndex: startIndex, dx: Double(t.x), count: stops.count)
                let d = stops[i]
                command = .setShutterLimit(d)
                lastText = "shutter limit \(Rules.shutterText(d))"
                shown = String(localized: "Shutter limit \(Rules.shutterText(d))",
                               comment: "Full-screen sideways drag readout where the camera takes no custom exposure: the longest auto shutter, for example 1/500")
                if i == stops.count - 1, Rules.atDragCap(d, maxDuration: maxDuration) {
                    note = Self.capNote
                    lastNote = "capped at the drag's slowest 1/15 s"
                } else {
                    note = String(localized: "This camera keeps auto exposure: brightness stays",
                                  comment: "Full-screen sideways drag readout note where the camera takes no custom exposure: the drag sets only the longest auto shutter")
                }
            }
            parent.readout.show(shown, note: note)
            let now = CACurrentMediaTime()
            if let out = throttle.offer(command, now: now) { send(out) }
            if final, let out = throttle.finish(now: now) { send(out) }
            scheduleFlush()
        }

        /// A value held back by the throttle goes out once its interval has passed, even if the finger stops moving.
        private func scheduleFlush() {
            guard !flushScheduled, let due = throttle.dueAt else { return }
            flushScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, due - CACurrentMediaTime())) { [weak self] in
                guard let self else { return }
                self.flushScheduled = false
                if let out = self.throttle.due(now: CACurrentMediaTime()) { self.send(out) }
                self.scheduleFlush()
            }
        }

        private func finish(cancelled: Bool, track: String) {
            defer { axis = nil; plan = .none("ended"); parent.readout.hideSoon() }
            guard let axis else { return }
            if case .none(let why) = plan {
                log("touch: full-screen \(axis == .vertical ? "up/down" : "sideways") drag ended: nothing set, \(why) (\(parent.phone))")
                return
            }
            // The value at the lift comes from the finger's position at the lift ("translation used" = "at lift"); a
            // value that differs from the largest travel means the finger came back (the trace's "moved" is the largest).
            log(Rules.endedLine(axis: axis, from: fromText, to: lastText, phone: parent.phone)
                + (lastNote.map { " (\($0))" } ?? "") + (cancelled ? " [cancelled by the system]" : "")
                + String(format: "; %d command%@ sent, first %.0f ms after the drag began; ", sends, sends == 1 ? "" : "s", firstSendMs ?? -1)
                + track)
        }

        // MARK: Two-finger tap: back to auto

        @objc func twoFingerTap(_ r: UITapGestureRecognizer) {
            guard r.state == .ended, parent.enabled else { return }
            guard let s = parent.current(), s.mounting != true else {
                log("touch: full-screen two-finger tap ignored: \(parent.current() == nil ? "no camera state yet" : "mounting mode") (\(parent.phone))")
                return
            }
            parent.send(.autoExposure)
            parent.send(.setExposureBias(0))
            var limitText = "shutter limit unchanged"
            if let before = limitBeforeDrags {
                parent.send(.setShutterLimit(before))
                limitText = "shutter limit back to \(before.map(Rules.shutterText) ?? "Any")"
                limitBeforeDrags = nil
            }
            log("touch: full-screen two-finger tap: exposure back to auto, EV \(Rules.evText(Double(s.exposureBias))) → 0.0, \(limitText) (was \(s.isManualExposure ? "manual \(Rules.shutterText(s.exposureDuration)) s ISO \(Int(s.iso.rounded()))" : "auto")) (\(parent.phone))")
            parent.readout.show(String(localized: "Exposure set to automatic"))
            parent.readout.hideSoon()
        }

        private func log(_ line: String) { CaptureDiagnostics.mark(line) }
    }
}

/// One finger on the picture: begins once it has moved the axis-lock distance (the axis is decided then and kept);
/// fails as soon as a second finger is down (a pinch), ends if one comes down during the drag.
final class OneFingerDragRecognizer: UIGestureRecognizer {
    weak var anchor: UIView?
    private var touch: UITouch?
    private(set) var start: CGPoint = .zero
    private(set) var axis: FullScreenGestureRules.Axis?
    /// Movement since the finger came down, in the anchor's points (down and right positive).
    private(set) var translation: CGPoint = .zero

    /// Diagnostics of the drag (always on, one line at the end): how the finger's track and the anchor behaved.
    struct Track {
        var moves = 0
        var startWindow: CGPoint = .zero
        var lastWindow: CGPoint = .zero
        var anchorStart: CGRect = .null
        var anchorEnd: CGRect = .null
        var minT = CGPoint(x: CGFloat.infinity, y: .infinity)
        var maxT = CGPoint(x: -CGFloat.infinity, y: -.infinity)
        var maxGapMs = 0.0
        var maxLagMs = 0.0
        var lastTime: TimeInterval = 0
        var endTranslation: CGPoint?
        var anchorLost = false

        var text: String {
            String(format: "track: %d moves, dx %.0f…%.0f dy %.0f…%.0f pt, window Δ %.0f,%.0f pt, at lift %@, anchor %@%@, max gap %.0f ms, max lag %.0f ms",
                   moves, minT.x.isFinite ? minT.x : 0, maxT.x.isFinite ? maxT.x : 0, minT.y.isFinite ? minT.y : 0,
                   maxT.y.isFinite ? maxT.y : 0, lastWindow.x - startWindow.x, lastWindow.y - startWindow.y,
                   endTranslation.map { String(format: "%.0f,%.0f", $0.x, $0.y) } ?? "–",
                   anchorStart == anchorEnd ? "steady" : "moved \(anchorStart.integral) → \(anchorEnd.integral)",
                   anchorLost ? " (anchor gone)" : "", maxGapMs, maxLagMs)
        }
    }
    private(set) var track = Track()

    private func note(_ t: UITouch, _ event: UIEvent) {
        track.lastWindow = t.location(in: nil)
        if track.lastTime > 0 { track.maxGapMs = max(track.maxGapMs, (t.timestamp - track.lastTime) * 1000) }
        track.lastTime = t.timestamp
        track.maxLagMs = max(track.maxLagMs, (CACurrentMediaTime() - event.timestamp) * 1000)
        if anchor == nil { track.anchorLost = true }
        if let anchor, anchor.window != nil { track.anchorEnd = anchor.convert(anchor.bounds, to: nil) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if touch == nil, touches.count == 1, let t = touches.first {
            touch = t
            start = t.location(in: anchor)
            track = Track()
            track.startWindow = t.location(in: nil)
            if let anchor { track.anchorStart = anchor.convert(anchor.bounds, to: nil) }
            note(t, event)
            return
        }
        // A second finger: a pinch, not a drag.
        state = (state == .began || state == .changed) ? .ended : .failed
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        note(touch, event)
        let p = touch.location(in: anchor)
        translation = CGPoint(x: p.x - start.x, y: p.y - start.y)
        track.moves += 1
        track.minT = CGPoint(x: min(track.minT.x, translation.x), y: min(track.minT.y, translation.y))
        track.maxT = CGPoint(x: max(track.maxT.x, translation.x), y: max(track.maxT.y, translation.y))
        if state == .possible {
            guard let a = FullScreenGestureRules.axis(dx: translation.x, dy: translation.y) else { return }
            axis = a
            state = .began
        } else if state == .began || state == .changed {
            state = .changed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        note(touch, event)
        let p = touch.location(in: anchor)
        track.endTranslation = CGPoint(x: p.x - start.x, y: p.y - start.y)
        // The lift's own position counts (fast drags moved another 2 pt between the last move and the lift: device run
        // 2026-12-30 20:48, "translation used -61,-416" vs "at lift -59,-418").
        if state == .began || state == .changed { translation = track.endTranslation ?? translation }
        state = (state == .began || state == .changed) ? .ended : .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        note(touch, event)
        state = (state == .began || state == .changed) ? .cancelled : .failed
    }

    override func reset() {
        super.reset()
        touch = nil
        axis = nil
        translation = .zero
    }
}

/// The readout: big, over the upper part of the picture, while dragging and briefly after.
struct FullScreenGestureReadoutView: View {
    @ObservedObject var readout: FullScreenGestureReadout

    var body: some View {
        if let text = readout.text {
            // Already translated by the gesture (numbers and units).
            VStack(spacing: 2) {
                Text(verbatim: text)
                    .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier("fullScreen.gestureReadout")
                if let note = readout.note {
                    Text(verbatim: note)
                        .font(.footnote.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("fullScreen.gestureReadoutNote")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .foregroundStyle(.themeText)
            .background(.themeChip, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityElement(children: .contain)
            .photoOverlay("full-screen drag readout", userOpened: true)
            .transition(.opacity)
            .allowsHitTesting(false)
        }
    }
}

/// The one-time tip, the first time full screen opens (remembered; not shown while the "!" tips are turned off).
enum FullScreenGestureTip {
    static let shownKey = "fullScreenGestureTipShown"
    static let showSeconds = 10.0

    @MainActor static var shouldOffer: Bool {
        let defaults = UserDefaults.standard
        // Test mode shows the one-time hints again (the device suite's -diagResetHoldHints YES).
        if defaults.bool(forKey: "diagResetHoldHints"), !resetDoneThisLaunch {
            resetDoneThisLaunch = true
            defaults.set(false, forKey: shownKey)
        }
        let tipsOn = defaults.object(forKey: Tips.enabledKey) as? Bool ?? true
        return tipsOn && !defaults.bool(forKey: shownKey)
    }

    @MainActor private static var resetDoneThisLaunch = false
}

struct FullScreenGesturesModifier: ViewModifier {
    let phone: String
    let enabled: Bool
    let loupeOn: Bool
    let current: () -> RemoteState?
    let send: (RemoteCommand) -> Void

    @StateObject private var readout = FullScreenGestureReadout()
    @State private var size: CGSize = .zero
    @State private var tipVisible = false
    @State private var tipTask: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
            .background(FullScreenExposureGestures(phone: phone, enabled: enabled, loupeOn: loupeOn,
                                                   pictureRect: LoupeView.pictureRect(in: size),
                                                   current: current, send: send, readout: readout))
            .overlay(alignment: .top) {
                VStack(spacing: 8) {
                    if enabled && tipVisible { tip }
                    if enabled { FullScreenGestureReadoutView(readout: readout) }
                }
                // Below the status row, the message line and the AE/AF lock label (top 30) at the picture's top edge.
                .padding(.top, 56)
                .animation(.easeOut(duration: 0.25), value: readout.text)
            }
            .onAppear { offerTip() }
            .onChange(of: enabled) { _, _ in offerTip() }
    }

    private var tip: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.draw").accessibilityHidden(true)
            Text("Tip: drag up or down for brightness, sideways for shutter speed. Tap with two fingers to go back to auto.",
                 comment: "One-time tip the first time full screen opens (camera phone and remote)")
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { hideTip("dismissed") } label: {
                Image(systemName: "xmark").font(.footnote.weight(.semibold)).frame(width: 30, height: 30)
            }
            .accessibilityLabel(Text("Dismiss"))
            .accessibilityIdentifier("fullScreen.gestureTip.dismiss")
        }
        .padding(.leading, 12).padding(.vertical, 4).padding(.trailing, 4)
        .foregroundStyle(.themeText)
        .background(.themeChip, in: RoundedRectangle(cornerRadius: 10))
        // Clear of the "!" tips at the photo's top right (44 pt and its 4 pt inset): its × lay over the tip badge in full
        // screen (build 13 layout matrix, IOS-CAM-STATE-FULLSCREEN: tip.badge × fullScreen.gestureTip.dismiss).
        .padding(.leading, 8)
        .padding(.trailing, 56)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fullScreen.gestureTip")
        .photoOverlay("full-screen drag tip", userOpened: true)
        .transition(.opacity)
    }

    private func offerTip() {
        guard enabled, !tipVisible, FullScreenGestureTip.shouldOffer else { return }
        UserDefaults.standard.set(true, forKey: FullScreenGestureTip.shownKey)
        tipVisible = true
        CaptureDiagnostics.mark("full-screen drag tip shown (\(phone))")
        tipTask?.cancel()
        tipTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(FullScreenGestureTip.showSeconds))
            guard !Task.isCancelled else { return }
            hideTip("gone after \(Int(FullScreenGestureTip.showSeconds)) s")
        }
    }

    private func hideTip(_ how: String) {
        guard tipVisible else { return }
        tipVisible = false
        tipTask?.cancel()
        CaptureDiagnostics.mark("full-screen drag tip \(how) (\(phone))")
    }
}

extension View {
    /// Full-screen drags for exposure and shutter speed, their readout and the one-time tip (FullScreenGestures.swift).
    /// Apply to the picture area, outside the loupe's scale.
    func fullScreenExposureGestures(phone: String, enabled: Bool, loupeOn: Bool,
                                    current: @escaping () -> RemoteState?,
                                    send: @escaping (RemoteCommand) -> Void) -> some View {
        modifier(FullScreenGesturesModifier(phone: phone, enabled: enabled, loupeOn: loupeOn, current: current, send: send))
    }
}
