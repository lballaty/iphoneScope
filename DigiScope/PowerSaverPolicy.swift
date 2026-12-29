//
// File: DigiScope/PowerSaverPolicy.swift
// Description: What Field power saver turns down on the camera phone, beyond the Original preview and the slower
//              remote stream it already had (operator 2026-12-26: "i want to optimize it when using this app ...
//              ideally with the click of a button"; iPhone 13 outdoors the same day: 80 → 20 % in 90 min, hot twice,
//              a CPU exception while the old power saver was on, screen at full brightness throughout):
//              - the camera runs at 15 frames a second while nothing is being taken (every check that reads frames
//                then runs half as often); any shot or video gets the full rate back;
//              - the motion sensors are read 15 times a second instead of 30;
//              - the screen is dimmed to 60 % of the person's brightness (never below 25 %) and put back afterwards.
//              Pure Foundation/CoreGraphics, tested on a Mac (Tools/PowerSaver/PowerSaverPolicyCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, feat/powersaver)
// Created: 2026-12-26
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): 10 fps while the scene is still; Low Power Mode turns the saver on
//

import CoreGraphics
import Foundation

enum PowerSaverPolicy {
    /// The camera's frame rate while the power saver is on and nothing is being taken.
    static let idleCameraFPS = 15.0
    /// Motion sensor reads per second: normally, and with the power saver.
    static let motionRate = 30.0
    static let saverMotionRate = 15.0
    /// The screen with the power saver: this share of the person's own brightness, never below `dimFloor`.
    static let dimShare: CGFloat = 0.6
    static let dimFloor: CGFloat = 0.25

    /// The camera's rate with the power saver when the picture and the phone have been still and untouched for 10 s
    /// (battery package 2026-12-27, StaticScene in BatteryPolicy.swift).
    static let stillCameraFPS = 10.0

    /// The frame-rate cap for the camera (nil: the camera's own full rate). A shot (single, burst, stack, Lucky,
    /// Repeat) or a recording always gets the full rate: Lucky Moon counts on 30 frames a second.
    static func cameraFPSCap(saver: Bool, capturing: Bool, recording: Bool, still: Bool = false) -> Double? {
        guard saver, !capturing, !recording else { return nil }
        return still ? stillCameraFPS : idleCameraFPS
    }

    /// Low Power Mode turns the power saver on by itself, like the battery threshold (battery package 2026-12-27).
    static func automatic(lowPowerMode: Bool, battery: Int?, threshold: Int) -> Bool {
        if lowPowerMode { return true }
        guard threshold > 0, let battery else { return false }
        return battery <= threshold
    }

    static func motionRate(saver: Bool) -> Double { saver ? saverMotionRate : motionRate }

    /// The dimmed brightness for a person's brightness; never brighter than it was.
    static func dimmedBrightness(user: CGFloat) -> CGFloat {
        let u = min(max(user, 0), 1)
        return min(u, max(dimFloor, u * dimShare))
    }

    /// The line logged when the power saver changes (what it does, in plain words).
    static func summary(_ on: Bool) -> String {
        on ? "on (Original preview, remote up to 6 fps, camera \(Int(idleCameraFPS)) fps while idle, motion \(Int(saverMotionRate)) Hz, screen dimmed to \(Int(dimShare * 100)) %)"
           : "off"
    }
}
