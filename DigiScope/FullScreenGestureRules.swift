//
// File: DigiScope/FullScreenGestureRules.swift
// Description: The rules behind the full-screen drags on the live picture (operator 2026-12-30: "we already have
//              pinching for zoom in and out, and tap in no scope for focus, I'd add drag up and down for exposure and
//              sideways for shutter speed"). Pure Foundation, tested on a Mac (Tools/FullScreenGestures/
//              FullScreenGestureCheck) and the same on Android (FullScreenGestures.kt); FullScreenGestures.swift reads
//              the finger and sends the results as the commands the Exposure tab's controls send.
//              - Axis: the first 12 pt of movement decide; the drag keeps that axis until the finger lifts.
//              - Up/down: exposure compensation (up = brighter), 60 pt per EV in 1/3 EV steps, within ±3 EV (the EV
//                slider's range; the camera clamps again to its own range). In manual exposure the camera ignores the
//                compensation, so the same drag moves ISO by the same stops instead, and at ISO's limit the shutter
//                carries on (up to the camera's own longest), so the picture keeps changing until both are at their ends.
//              - Sideways: shutter speed in standard 1/3 stops (1/8000 … 30 s, only those the camera can do, beyond its
//                longest as a Long exposure; in Video no slower than 1/30), 12 pt a 1/3 stop, right = faster. The live
//                view stays at 1/15 s or faster (SlowShutterRules, Design/Slow-Shutter.md), so the drag is no longer
//                capped at 1/15 s; the readout's note says when the photo's shutter differs from the live view's
//                (liveNote). Shutter limit (auto exposure) drags still stop at 1/15 s. Shutter priority: ISO follows to keep the
//                brightness the camera had when the drag began (duration × ISO kept), within the camera's ISO range.
//                Where the camera in use cannot take a custom exposure (customExposureSupported false: some virtual
//                cameras, as No scope's Back Dual Wide may be), the drag sets the shutter limit (the longest auto
//                shutter) instead and says so ("Shutter limit 1/500"); with neither, it says the shutter cannot be set.
//              - Where a drag may start: not within 20 pt of the screen's edges (iOS edge swipes), not on the
//                full-screen buttons' band at the bottom (96 pt), and with the loupe on not on the picture (there the
//                drag moves the loupe as before); the margins beside the picture still work.
//              - Commands at most 15 a second; a value held back goes out as soon as the interval allows, and the last
//                value always goes out when the finger lifts (GestureThrottle).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fsdragfix): manual up/down continues with the shutter at ISO's limit (manualBrightness); drags stop
//               at 1/15 s (dragStops, dragSlowest); 12 pt a shutter step (was 18)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J3): the 1/15 s cap lifted for custom exposure (the live view stays
//               smooth), stops to 30 s, liveNote for the readout; the shutter limit path keeps 1/15 s (autoSlowest)
//

import CoreGraphics
import Foundation

enum FullScreenGestureRules {
    /// Movement that decides the drag's axis.
    static let axisLockDistance: CGFloat = 12
    /// Drags starting this close to a screen edge are left to iOS (Control Centre, Home, back swipes).
    static let edgeMargin: CGFloat = 20
    /// The full-screen buttons' band at the bottom of the picture area (their bottomInset elsewhere).
    static let controlsBand: CGFloat = 96
    /// Points of vertical drag per EV, and the compensation's step and range (the EV slider's ±3).
    static let pointsPerEV = 60.0
    static let biasStep = 1.0 / 3
    static let biasLimit = 3.0
    /// Points of sideways drag per 1/3 stop of shutter speed: 12 pt (36 pt a stop) puts 1/8000 … 1/15 s (27 steps,
    /// 324 pt) in one width of a 390 pt phone (was 18: 486 pt, beyond a 320 pt Display Zoom screen; fsdragfix 2026-12-30).
    static let pointsPerShutterStep = 12.0
    /// The slowest auto-exposure shutter limit a drag sets (unless the limit was already slower): auto exposure runs the
    /// live picture at its own shutter, and longer frames make it a slide show (1/2 s gave 1 fps on the iPhone 13,
    /// 2026-12-30 16:49). Custom exposure has no cap any more: its live view stays at 1/15 s or faster (J3).
    static let autoSlowest = 1.0 / 15
    /// The live view's slowest shutter (SlowShutterRules.liveSlowest; repeated here so this file builds alone).
    static let liveSlowest = 1.0 / 15
    /// Commands a second while dragging, at most.
    static let maxSendsPerSecond = 15.0
    /// The readout stays this long after the finger lifts, then fades.
    static let readoutSeconds = 1.2
    /// Video can't expose longer than a frame (30 a second).
    static let videoSlowest = 1.0 / 30

    enum Axis: String { case vertical, horizontal }

    /// The drag's axis once it has moved far enough; nil before. Sideways only when clearly more sideways than up/down.
    static func axis(dx: CGFloat, dy: CGFloat) -> Axis? {
        guard hypot(dx, dy) >= axisLockDistance else { return nil }
        return abs(dx) > abs(dy) ? .horizontal : .vertical
    }

    /// Why a one-finger drag may not start at this point (nil: it may). `point` is in the picture area's own space
    /// (`area` its size); `screenPoint` and `screen` are the same point and the screen's size, for the edges.
    static func startRefusal(point: CGPoint, area: CGSize, screenPoint: CGPoint, screen: CGSize,
                             pictureRect: CGRect, loupeOn: Bool) -> String? {
        if screenPoint.x < edgeMargin || screenPoint.y < edgeMargin
            || screenPoint.x > screen.width - edgeMargin || screenPoint.y > screen.height - edgeMargin {
            return "within \(Int(edgeMargin)) pt of the screen edge (left to iOS)"
        }
        if point.y > area.height - controlsBand { return "on the full-screen buttons" }
        if loupeOn && pictureRect.contains(point) { return "on the loupe picture (the drag moves the loupe)" }
        return nil
    }

    // MARK: Exposure compensation

    /// The compensation after a vertical drag of `dy` points (down positive, as on screen): up = brighter, snapped to
    /// `step`, within ±biasLimit and the camera's `range` when known.
    static func bias(start: Double, dy: Double, step: Double = biasStep, range: ClosedRange<Double>? = nil) -> Double {
        let raw = start - dy / pointsPerEV
        let snapped = step > 0 ? (raw / step).rounded() * step : raw
        var lo = -biasLimit, hi = biasLimit
        if let range { lo = max(lo, range.lowerBound); hi = min(hi, range.upperBound) }
        return min(hi, max(lo, snapped))
    }

    /// Manual exposure: the vertical drag moves ISO by the same stops (EV +1 = twice the ISO), within the camera's range.
    static func iso(start: Double, evDelta: Double, minISO: Double, maxISO: Double) -> Double {
        min(maxISO, max(minISO, start * pow(2, evDelta)))
    }

    /// Manual exposure, up/down: brightness by `evDelta` stops from where the drag began. ISO moves first; at its limit
    /// the shutter carries on (longer for brighter, up to `maxDuration`, which callers give as the camera's own longest
    /// so this drag never starts a Long exposure; shorter for darker), so the picture keeps changing until both are at
    /// their ends (operator 2026-12-30: at ISO 34 the drag did nothing).
    struct ManualExposure: Equatable {
        var duration: Double
        var iso: Double
        /// "brightest" / "darkest" when the drag reached the end of what it can set; nil otherwise.
        var limit: String?
    }

    /// Stops moved by a vertical drag in manual exposure: 1/3 steps, up to ±16 (not the compensation's ±3: ISO and
    /// shutter together span far more; the first device run of the fix stopped at −3 with 5 stops still to go).
    static func manualEV(dy: Double) -> Double {
        min(16, max(-16, ((-dy / pointsPerEV) / biasStep).rounded() * biasStep))
    }

    static func manualBrightness(startISO: Double, startDuration: Double, evDelta: Double, minISO: Double, maxISO: Double,
                                 minDuration: Double, maxDuration: Double) -> ManualExposure {
        let slowest = max(maxDuration, startDuration)
        let target = startISO * startDuration * pow(2, evDelta)
        let iso = min(maxISO, max(minISO, target / startDuration))
        let duration = min(slowest, max(minDuration, target / iso))
        let got = iso * duration
        var limit: String?
        if got < target * 0.97 { limit = "brightest" } else if got > target * 1.03 { limit = "darkest" }
        return ManualExposure(duration: duration, iso: iso, limit: limit)
    }

    /// How a vertical drag acts: compensation in auto exposure, ISO in manual (where compensation does nothing).
    enum VerticalPath: String { case bias, iso }
    static func verticalPath(manualExposure: Bool) -> VerticalPath { manualExposure ? .iso : .bias }

    // MARK: Shutter speed

    /// Standard 1/3-stop shutter speeds, fastest first (seconds), to 1 s.
    static let stops: [Double] = [8000, 6400, 5000, 4000, 3200, 2500, 2000, 1600, 1250, 1000, 800, 640, 500, 400, 320,
                                  250, 200, 160, 125, 100, 80, 60, 50, 40, 30, 25, 20, 15, 13, 10, 8, 6, 5, 4]
        .map { 1 / $0 } + [0.3, 0.4, 0.5, 0.6, 0.8, 1]
    /// With the stops beyond 1 s (SlowShutterRules.longStops), to 30 s: the drag's list when Long exposure is offered.
    static let allStops: [Double] = stops + [1.3, 1.6, 2, 2.5, 3.2, 4, 5, 6, 8, 10, 13, 15, 20, 25, 30]

    /// The stops the camera can do now: within its range, and in Video no slower than a frame.
    static func allowedStops(minDuration: Double, maxDuration: Double, video: Bool) -> [Double] {
        let slowest = video ? min(maxDuration, videoSlowest) : maxDuration
        let list = allStops.filter { $0 >= minDuration * 0.999 && $0 <= slowest * 1.001 }
        return list.isEmpty ? [min(max(minDuration, videoSlowest), slowest)] : list
    }

    /// The stops a sideways drag offers: the camera's (to `maxDuration`, which for custom exposure is the longest offered,
    /// Long exposure included). With `cap` (the shutter limit path: autoSlowest) no slower than it unless `current`
    /// already was (then down to the stop nearest it, so the drag can come back to where it began).
    static func dragStops(minDuration: Double, maxDuration: Double, video: Bool, current: Double, cap: Double? = nil) -> [Double] {
        let all = allowedStops(minDuration: minDuration, maxDuration: maxDuration, video: video)
        guard let cap else { return all }
        let slowest = current > cap * 1.001 ? all[nearestIndex(current, in: all)] : cap
        let list = all.filter { $0 <= slowest * 1.001 }
        return list.isEmpty ? [all[0]] : list
    }

    /// True when `duration` is the shutter limit drag's own cap (the camera could go slower, the drag doesn't).
    static func atDragCap(_ duration: Double, maxDuration: Double) -> Bool {
        abs(log2(duration / autoSlowest)) < 0.05 && maxDuration > autoSlowest * 1.01
    }

    /// What the readout adds about the photo's shutter against the live view's (J3): nothing at 1/15 s or faster; the
    /// live view's shutter when the photo is slower; a Long exposure's frames beyond the camera's own longest.
    enum LiveNote: Equatable {
        case none
        case split
        case longExposure(frames: Int, frame: Double)
    }

    static func liveNote(duration: Double, deviceMax: Double, video: Bool) -> LiveNote {
        guard !video, duration > liveSlowest * 1.001 else { return .none }
        guard deviceMax > 0, duration > deviceMax * 1.001 else { return .split }
        return .longExposure(frames: max(1, Int((duration / deviceMax - 0.001).rounded(.up))), frame: deviceMax)
    }

    /// The stop nearest a duration (in stops, not seconds).
    static func nearestIndex(_ duration: Double, in list: [Double]) -> Int {
        guard duration > 0, !list.isEmpty else { return 0 }
        return list.indices.min { abs(log2(list[$0] / duration)) < abs(log2(list[$1] / duration)) } ?? 0
    }

    /// The stop after a sideways drag of `dx` points from `startIndex`: right = faster (shorter), clamped to the list.
    static func shutterIndex(startIndex: Int, dx: Double, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let steps = Int((dx / pointsPerShutterStep).rounded())
        return min(count - 1, max(0, startIndex - steps))
    }

    /// Shutter priority: the ISO that keeps the brightness (duration × ISO) the camera had when the drag began.
    static func isoFollowing(duration: Double, exposureProduct: Double, minISO: Double, maxISO: Double) -> Double {
        guard duration > 0, exposureProduct > 0 else { return minISO }
        return min(maxISO, max(minISO, exposureProduct / duration))
    }

    /// How a sideways drag acts on the camera in use.
    enum ShutterPath: String {
        /// A custom exposure: this shutter speed, ISO following.
        case manual
        /// The camera can't take a custom exposure: the longest auto shutter instead.
        case shutterLimit
        /// Neither: the drag only says so.
        case unavailable
    }

    /// Never a custom exposure on a camera that can't take one (AVFoundation raises an exception that can't be caught;
    /// the 2026-12-30 hotfix was the same class of crash for white balance gains). Nil = a camera phone on an older
    /// build, which does not say: it guards custom exposure itself, so the manual path is safe there.
    static func shutterPath(customExposureSupported: Bool?, shutterLimitAvailable: Bool) -> ShutterPath {
        if customExposureSupported != false { return .manual }
        return shutterLimitAvailable ? .shutterLimit : .unavailable
    }

    // MARK: Texts (numbers only; the words around them are translated by the screen)

    /// "1/500" or "0.5" (seconds, without the unit).
    static func shutterText(_ seconds: Double) -> String {
        guard seconds > 0 else { return "–" }
        if seconds < 0.3 { return "1/\(Int((1 / seconds).rounded()))" }
        let text = String(format: "%.1f", seconds)
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }

    /// "+0.7", "0.0", "−1.3" (a true minus sign).
    static func evText(_ bias: Double) -> String {
        let v = (bias * 10).rounded() / 10
        if v == 0 { return "0.0" }
        return v > 0 ? String(format: "+%.1f", v) : "−" + String(format: "%.1f", -v)
    }

    // MARK: Log lines (always on)

    static func beganLine(axis: Axis, x: CGFloat, y: CGFloat, phone: String, acting: String) -> String {
        String(format: "touch: full-screen %@ drag began at %.0f,%.0f pt: %@ (%@)",
               axis == .vertical ? "up/down" : "sideways", x, y, acting, phone)
    }

    static func endedLine(axis: Axis, from: String, to: String?, phone: String) -> String {
        let what = axis == .vertical ? "up/down" : "sideways"
        guard let to else { return "touch: full-screen \(what) drag ended: no change, \(from) (\(phone))" }
        return "touch: full-screen \(what) drag ended: \(from) → \(to) (\(phone))"
    }
}

/// At most one value per interval while it changes; a value held back is due as soon as the interval allows, and the
/// last one always goes out at the end (sliders send the same way: latest value, never a lost final position).
struct GestureThrottle<Value: Equatable> {
    let minInterval: TimeInterval
    private(set) var lastSent: Value?
    private(set) var pending: Value?
    private var lastSendTime: TimeInterval = -.infinity

    init(perSecond: Double) { minInterval = 1 / perSecond }

    /// A new value at `now`: returns it when it should be sent now, else holds it back (nil).
    mutating func offer(_ value: Value, now: TimeInterval) -> Value? {
        if value == lastSent { pending = nil; return nil }
        if now - lastSendTime >= minInterval { return send(value, now) }
        pending = value
        return nil
    }

    /// When the held-back value may go out (nil: nothing held back).
    var dueAt: TimeInterval? { pending == nil ? nil : lastSendTime + minInterval }

    /// The held-back value if its time has come.
    mutating func due(now: TimeInterval) -> Value? {
        guard let pending, now - lastSendTime >= minInterval - 1e-6 else { return nil }
        return send(pending, now)
    }

    /// The finger lifted: the held-back value, whatever the time.
    mutating func finish(now: TimeInterval) -> Value? {
        guard let pending else { return nil }
        return send(pending, now)
    }

    private mutating func send(_ value: Value, _ now: TimeInterval) -> Value {
        lastSent = value
        lastSendTime = now
        pending = nil
        return value
    }
}
