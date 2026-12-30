//
// File: DigiScope/ScopePitch.swift
// Description: No scope's front/back tilt beside the level line (operator 2026-12-30: "is there any way to put also a
//              front and back level helper so tilt front and back not just side to side?"). The angle of the back
//              camera's axis above (+) or below (−) the horizon, from the same gravity reading as the level line's roll
//              (MotionMonitor), so it costs no extra sensor work. The camera's axis is the phone's −z axis whether the
//              phone is held upright or sideways, so the same formula is right both ways; zero means the camera points
//              level, which is also the useful zero for a phone on a scope. Published in 0.5° steps with the level
//              line's hysteresis (ScopeLevel), "level" within 1°. Foundation only: Tools/ScopeMode/ScopePitchCheck
//              checks it on a Mac. Android: LevelMath.pitchDegrees (ScopeMode.kt), the same numbers.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopeui)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopelevelcal): after a scope level calibration the reading in Scope is the SCOPE's elevation
//              (scopeDegrees: gravity against the calibrated axis, no extra sensor work; reading() picks which), and
//              ScopeLevelCalibration (the ⋯ menu's quick level calibration: hold-still time, menu rule, log text)
//

import Foundation

enum ScopePitch {
    /// Within this of level the reading shows as level (green), as the level line.
    static let levelWithin = 1.0
    /// UserDefaults key of the front/back tilt's own switch (⋯ menu, under the level line's; on by default).
    static let key = "levelPitch"

    /// The back camera's elevation in degrees (−90 pointing straight down … 90 straight up) from CoreMotion's gravity
    /// (units of g, in the phone's frame: x right, y up the screen, z out of the screen). The camera looks along −z and
    /// up is −g, so its elevation is asin((0, 0, −1) · −g/|g|) = asin(gz / |g|). Nil without a usable reading.
    static func degrees(gx: Double, gy: Double, gz: Double) -> Double? {
        let g = (gx * gx + gy * gy + gz * gz).squareRoot()
        guard g.isFinite, g > 1e-3 else { return nil }
        return asin(max(-1, min(1, gz / g))) * 180 / .pi
    }

    /// The elevation in ScopeLevel.step steps.
    static func shown(_ pitchDeg: Double) -> Double {
        guard pitchDeg.isFinite else { return 0 }
        return (max(-90, min(90, pitchDeg)) / ScopeLevel.step).rounded() * ScopeLevel.step
    }

    /// The next published elevation from the one shown and a new reading: unchanged until the reading leaves the step's
    /// half-width plus ScopeLevel.band (a hand's tremor at a step's edge does not redraw it back and forth).
    static func updated(_ shownPitch: Double?, pitchDeg: Double) -> Double {
        guard let s = shownPitch else { return shown(pitchDeg) }
        return abs(pitchDeg - s) >= ScopeLevel.step / 2 + ScopeLevel.band ? shown(pitchDeg) : s
    }

    static func isLevel(_ pitchDeg: Double) -> Bool { abs(pitchDeg) < levelWithin }

    /// "level", "4.5 up", "4.5 down" for the log (English; the screen builds its own translated text).
    static func logText(_ pitchDeg: Double) -> String {
        isLevel(pitchDeg) ? "level" : String(format: "%.1f %@", abs(pitchDeg), pitchDeg > 0 ? "up" : "down")
    }

    // MARK: The scope's own elevation (quick level calibration, operator 2026-12-30)

    /// The scope's elevation in degrees from the same gravity reading and the scope's axis in the phone's frame (the
    /// calibration's x, y, z: ScopeAim, CaptureGeo.swift). Up is −g, so elevation = asin((a · −g) / (|a| |g|)); the
    /// camera's own axis (0, 0, −1) gives degrees(gx:gy:gz:). Gravity alone gives the elevation, so this needs no
    /// attitude and no extra sensor work. Nil without a usable reading or axis.
    static func scopeDegrees(gx: Double, gy: Double, gz: Double, axis: [Double]) -> Double? {
        guard axis.count == 3 else { return nil }
        let g = (gx * gx + gy * gy + gz * gz).squareRoot()
        let a = (axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2]).squareRoot()
        guard g.isFinite, a.isFinite, g > 1e-3, a > 1e-9 else { return nil }
        let up = -(axis[0] * gx + axis[1] * gy + axis[2] * gz) / (a * g)
        return asin(max(-1, min(1, up))) * 180 / .pi
    }

    /// Which elevation the tilt reading shows: the scope's in Scope when it is calibrated (`scopeDeg` not nil), else
    /// the phone camera's. No scope ignores any calibration.
    static func reading(isScope: Bool, cameraDeg: Double?, scopeDeg: Double?) -> (deg: Double?, calibrated: Bool) {
        if isScope, let s = scopeDeg { return (s, true) }
        return (cameraDeg, false)
    }

    /// The log line for which elevation the reading shows (written once per change).
    static func sourceLogText(calibrated: Bool, offsetDeg: Double?, isScope: Bool) -> String {
        if calibrated {
            return String(format: "front/back tilt: the scope's elevation (calibrated, eyepiece at %.1f° to the scope)", offsetDeg ?? 0)
        }
        return isScope ? "front/back tilt: the phone camera's elevation (scope level not calibrated)"
                       : "front/back tilt: the phone camera's elevation (No scope, any calibration ignored)"
    }
}

/// The ⋯ menu's "Calibrate scope level" (operator 2026-12-30: "calibration should be quickly available from main menu"):
/// the scope pointed level, held still for `holdSeconds` while a countdown runs, then the existing level method
/// (ScopeAim.calibrate with no bearing and elevation 0, the last second of readings within its 3° spread). Scope only.
/// The remote counts down on its own screen, then sends the existing calibrateAim command (bearing nil, elevation 0).
enum ScopeLevelCalibration {
    /// The hold-still countdown (seconds).
    static let holdSeconds = 3
    /// The ⋯ menu row's identifier (both phones).
    static let menuID = "menu.calibrateScopeLevel"
    /// The samples must lie within this of their mean (ScopeAim.maxSpreadDeg; repeated here for the log text).
    static let spreadLimitDeg = 3.0

    /// The row is offered only in Scope (there is no scope to calibrate in No scope).
    static func offered(isScope: Bool) -> Bool { isScope }

    /// The countdown's numbers, first to last (3, 2, 1).
    static var countdown: [Int] { Array((1...holdSeconds).reversed()) }

    static func startedLogText(source: String) -> String {
        "scope level calibration: started from \(source), hold still \(holdSeconds) s"
    }

    static func cancelledLogText(source: String) -> String { "scope level calibration: cancelled (\(source))" }

    static func succeededLogText(source: String, offsetDeg: Double, spreadDeg: Double?) -> String {
        String(format: "scope level calibration: succeeded (%@): eyepiece at %.1f° to the scope, spread %@", source, offsetDeg,
               spreadDeg.map { String(format: "%.1f°", $0) } ?? "unknown")
    }

    static func failedLogText(source: String, reason: String, spreadDeg: Double?) -> String {
        String(format: "scope level calibration: failed (%@): %@, spread %@ (limit %.0f°)", source, reason,
               spreadDeg.map { String(format: "%.1f°", $0) } ?? "unknown", spreadLimitDeg)
    }
}
