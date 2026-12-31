//
// File: DigiScope/PhoneHold.swift
// Description: Which way round the camera phone is held, and so which way round its photos and videos are saved
//              (Design/Phone-Hold.md; operator 2026-12-31: "in scope mode it makes sense that it all stays upright, in
//              camera mode it doesn't right?"). The rules, pure (Foundation only), so Tools/PhoneHold/PhoneHoldCheck
//              checks them on a Mac; Android's PhoneHold.kt uses the same numbers and log words:
//                - Scope: the hold is the mount's "Calibrate scope level" (the roll measured then, rounded to the nearest
//                  quarter turn: a phone clamped sideways saves landscape); no calibration, portrait. The live reading
//                  is never used in Scope (it flips when the scope points steeply up).
//                - No scope: like the Camera app, the live hold from gravity in quarter turns with a margin past the
//                  half-way (no flicker at 45°), kept while the phone faces nearly straight up or down (|gz| / |g| over
//                  0.85, Android's level-line cutoff, about 32° from flat).
//                - The hold as the camera's capture angle (90 upright, 0 top to the left, 180 top to the right, 270
//                  upside down), as EXIF orientation for frames from the live picture, as the video track's turn, as
//                  the icons' turn on the camera screen, and as the remote's picture turn (with its tap mapping).
//                - -diagFakeHold <0|90|180|270> for device tests (a photo "sideways" without a person turning it).
//              Every press logs the hold and where it came from ([PHONE_HOLD]).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3)
// Created: 2026-12-31
//

import Foundation

enum PhoneHold {
    /// Upright (portrait): the capture angle every hold falls back to.
    static let portrait = 90
    /// Lying flat when |gz| / |g| is above this (about 32° from flat): no horizon, so no level line and no new hold
    /// (Android LevelMath.rollDegrees uses the same 0.85).
    static let flatRatio = 0.85
    /// A new quarter turn only once the reading is this far past the half-way (45°) between two holds.
    static let hysteresisDeg = 15.0
    /// The launch argument device tests use.
    static let fakeKey = "diagFakeHold"

    enum Source: String {
        case calibration = "the scope level calibration"
        case calibrationWithoutHold = "a scope level calibration made before build 13 (no hold recorded): portrait"
        case noCalibration = "no scope level calibration: portrait"
        case live = "the phone's hold"
        case keptFlat = "kept from before the phone faced up or down"
        case fake = "-diagFakeHold (test)"
        case noSensor = "the camera's horizon-level reading (no motion sensor)"
    }

    struct Decision: Equatable {
        var angle: Int
        var source: Source
    }

    // MARK: Angles

    /// 0 ..< 360.
    static func normalised(_ deg: Double) -> Double {
        guard deg.isFinite else { return Double(portrait) }
        let r = deg.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }

    /// The nearest quarter turn (0, 90, 180, 270).
    static func quarter(_ deg: Double) -> Int {
        Int((normalised(deg) / 90).rounded()) % 4 * 90
    }

    /// Smallest angle between two directions (0 ... 180).
    static func distance(_ a: Double, _ b: Double) -> Double {
        let d = abs(normalised(a) - normalised(b))
        return min(d, 360 - d)
    }

    // MARK: Gravity (No scope, and the level line)

    /// The phone lies nearly flat (pointing up or down): no horizon. Core Motion's gravity in g, phone frame.
    static func isFlat(gx: Double, gy: Double, gz: Double) -> Bool {
        let g = (gx * gx + gy * gy + gz * gz).squareRoot()
        guard g.isFinite, g > 1e-3 else { return true }
        return abs(gz) / g > flatRatio
    }

    /// The level line's roll (degrees, 0 held upright and level, + turned clockwise as seen), nil when the phone lies
    /// nearly flat (the line would spin; audit D6) or there is no reading. MotionMonitor publishes this.
    static func levelRoll(gx: Double, gy: Double, gz: Double) -> Double? {
        guard !isFlat(gx: gx, gy: gy, gz: gz) else { return nil }
        return atan2(gx, -gy) * 180 / .pi
    }

    /// The capture angle a roll stands for: 90 + roll (upright 90; top to the left, roll −90, is 0).
    static func captureAngle(rollDeg: Double) -> Double { normalised(90 + rollDeg) }

    /// The next No scope hold from the one in use and a roll reading (nil: flat or no reading, so the hold is kept).
    /// A new quarter turn only past the half-way plus `hysteresisDeg`.
    static func updated(_ current: Int?, rollDeg: Double?) -> Int? {
        guard let roll = rollDeg, roll.isFinite else { return current }
        let angle = captureAngle(rollDeg: roll)
        guard let c = current else { return quarter(angle) }
        return distance(angle, Double(c)) > 45 + hysteresisDeg ? quarter(angle) : c
    }

    // MARK: Scope (the mount's calibration)

    /// The capture angle of "up" in the phone's frame (x right, y up the screen): atan2(up.y, up.x). Upright (0, 1) is
    /// 90; top to the left, up along +x, is 0. Recorded with a scope calibration (AimCalibration.holdDeg).
    static func upAngle(upX: Double, upY: Double) -> Double? {
        guard upX.isFinite, upY.isFinite, upX * upX + upY * upY > 1e-6 else { return nil }
        return normalised(atan2(upY, upX) * 180 / .pi)
    }

    // MARK: The decision

    /// The hold for a press. `calibrationHoldDeg`: the calibration's recorded up angle (nil: none, or made before
    /// build 13, then `calibrated` says which); `live`: No scope's tracked hold; `flatNow`: the phone faces up or down
    /// now; `coordinator`: the camera's own horizon-level angle, used only without a motion sensor.
    static func decide(isScope: Bool, fake: Int?, calibrationHoldDeg: Double?, calibrated: Bool, live: Int?, flatNow: Bool,
                       coordinator: Double?) -> Decision {
        if let fake { return Decision(angle: quarter(Double(fake)), source: .fake) }
        if isScope {
            if let up = calibrationHoldDeg { return Decision(angle: quarter(up), source: .calibration) }
            return Decision(angle: portrait, source: calibrated ? .calibrationWithoutHold : .noCalibration)
        }
        if let live { return Decision(angle: live, source: flatNow ? .keptFlat : .live) }
        if let coordinator { return Decision(angle: quarter(coordinator), source: .noSensor) }
        return Decision(angle: portrait, source: .noSensor)
    }

    // MARK: What the hold turns

    /// EXIF orientation (CGImagePropertyOrientation raw value) for a sensor-landscape frame saved at this hold:
    /// 0 up (1), 180 down (3), 270 left (8), 90 right (6). The live view's portrait is 6.
    static func exifOrientation(_ angle: Int) -> UInt32 {
        switch quarter(Double(angle)) {
        case 0: return 1
        case 180: return 3
        case 270: return 8
        default: return 6
        }
    }

    /// The video track's turn (radians): the capture angle (portrait π/2, as before).
    static func trackRotation(_ angle: Int) -> Double { Double(quarter(Double(angle))) * .pi / 180 }

    /// The icons' turn on the camera screen (degrees, clockwise as SwiftUI's rotationEffect): 90 − angle, so they read
    /// upright to the person (top to the left: +90). −180 is given as 180.
    static func iconTurn(_ angle: Int) -> Double {
        var t = Double(portrait - quarter(Double(angle)))
        if t <= -180 { t += 360 }
        return t
    }

    /// The remote's picture turn (degrees clockwise) for the camera phone's hold: angle − 90 (the portrait picture
    /// turned so the scene is upright on the remote; top to the left: −90). Nil hold (Scope, older camera): 0.
    static func pictureTurn(hold: Int?) -> Int {
        guard let hold else { return 0 }
        var t = quarter(Double(hold)) - portrait
        if t <= -180 { t += 360 }
        return t
    }

    /// The point in the portrait picture (0...1, origin top left) for a point in the picture as shown turned by
    /// `turn` (0, ±90, 180).
    static func portraitPoint(shownX u: Double, shownY v: Double, turn: Int) -> (x: Double, y: Double) {
        switch turn {
        case 90: return (v, 1 - u)
        case -90, 270: return (1 - v, u)
        case 180, -180: return (1 - u, 1 - v)
        default: return (u, v)
        }
    }

    /// The point as shown for a point of the portrait picture (the inverse of portraitPoint).
    static func shownPoint(x: Double, y: Double, turn: Int) -> (u: Double, v: Double) {
        switch turn {
        case 90: return (1 - y, x)
        case -90, 270: return (y, 1 - x)
        case 180, -180: return (1 - x, 1 - y)
        default: return (x, y)
        }
    }

    /// Width per height of the picture as shown: the 3:4 portrait, or 4:3 turned a quarter.
    static func shownAspect(turn: Int) -> Double { abs(turn) == 90 || turn == 270 ? 4.0 / 3 : 0.75 }

    // MARK: Test switch and log

    /// -diagFakeHold's value: 0, 90, 180 or 270; anything else is ignored (nil).
    static func parseFake(_ raw: String?) -> Int? {
        guard let raw, let v = Int(raw.trimmingCharacters(in: .whitespaces)), [0, 90, 180, 270].contains(v) else { return nil }
        return v
    }

    /// "upright", "sideways, top to the left", "upside down", "sideways, top to the right".
    static func name(_ angle: Int) -> String {
        switch quarter(Double(angle)) {
        case 0: return "sideways, top to the left"
        case 180: return "sideways, top to the right"
        case 270: return "upside down"
        default: return "upright"
        }
    }

    /// One press: "phone hold: 0° (sideways, top to the left) from the phone's hold, Scope [PHONE_HOLD] stack".
    static func pressLogText(_ d: Decision, isScope: Bool, label: String) -> String {
        "phone hold: \(d.angle)° (\(name(d.angle))) from \(d.source.rawValue), \(isScope ? "Scope" : "No scope"), for \(label) [PHONE_HOLD]"
    }

    /// A change of the No scope hold (logged once per change, never per reading).
    static func changeLogText(from old: Int?, to new: Int, rollDeg: Double) -> String {
        String(format: "phone hold changed: %@ -> %d° (%@), roll %.1f° [PHONE_HOLD]", old.map { "\($0)°" } ?? "none", new, name(new), rollDeg)
    }
}
