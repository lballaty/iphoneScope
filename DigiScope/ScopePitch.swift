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
}
