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
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/b11battery): the setting Off / Automatic (default) / Always on; Automatic = on battery and (Low Power
//               Mode or at most 50 %); the launch setting for people who chose "Auto power saver at" before; the reason line
//

import CoreGraphics
import Foundation

/// The Field power saver setting (build 11): Off, Automatic (the default) or Always on. Saved on the camera phone. The
/// raw values are saved and sent to the remote; the Int tags are the ⋯ menu choice's values.
enum FieldPowerMode: String, CaseIterable {
    case off, automatic, alwaysOn = "on"

    var tag: Int { switch self { case .off: 0; case .automatic: 1; case .alwaysOn: 2 } }
    init?(tag: Int) { guard let m = Self.allCases.first(where: { $0.tag == tag }) else { return nil }; self = m }
}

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

    /// The Automatic rule (operator 2026-12-29, "we need the powersave in asap"): on only while the camera phone runs on
    /// its battery (`battery` is nil while charging, full on the charger, or unknown), and then when Low Power Mode is
    /// on or the charge is at or below `threshold`.
    static func automatic(lowPowerMode: Bool, battery: Int?, threshold: Int) -> Bool {
        guard let battery else { return false }
        if lowPowerMode { return true }
        guard threshold > 0 else { return false }
        return battery <= threshold
    }

    /// The charge at or below which Automatic turns the saver on, for anyone who never chose a level.
    static let automaticThreshold = 50

    /// What the saver does when nobody has switched it by hand this session (FieldPowerMode).
    static func modeTurnsOn(_ mode: FieldPowerMode, lowPowerMode: Bool, battery: Int?, threshold: Int) -> Bool {
        switch mode {
        case .off: return false
        case .alwaysOn: return true
        case .automatic: return automatic(lowPowerMode: lowPowerMode, battery: battery, threshold: threshold)
        }
    }

    /// The setting and level at launch. A saved setting wins. Before build 11 there was no setting, only "Auto power saver
    /// at" (Off or 10–50 %, saved once the person picked one): a picked level keeps working as Automatic at that level, a
    /// picked Off stays Off, and someone who never picked anything gets Automatic at 50 %.
    static func launchSetting(storedMode: String?, storedThreshold: Int?) -> (mode: FieldPowerMode, threshold: Int) {
        let level = storedThreshold.flatMap { $0 > 0 && $0 <= 100 ? $0 : nil }
        if let storedMode, let mode = FieldPowerMode(rawValue: storedMode) {
            return (mode, level ?? automaticThreshold)
        }
        guard let storedThreshold else { return (.automatic, automaticThreshold) }
        return storedThreshold > 0 ? (.automatic, level ?? automaticThreshold) : (.off, automaticThreshold)
    }

    /// Why the saver is on or off now, for the log line and the message (plain words, with the battery %).
    static func reason(mode: FieldPowerMode, manual: Bool?, lowPowerMode: Bool, battery: Int?, threshold: Int) -> String {
        let charge = battery.map { "battery \($0) %, on battery" } ?? "charging or battery unknown"
        if let manual { return "switched \(manual ? "on" : "off") by hand for this session (\(charge))" }
        switch mode {
        case .off: return "setting Off (\(charge))"
        case .alwaysOn: return "setting Always on (\(charge))"
        case .automatic:
            guard battery != nil else { return "Automatic: \(charge)" }
            if lowPowerMode { return "Automatic: Low Power Mode on (\(charge))" }
            return "Automatic: \(charge), \(modeTurnsOn(mode, lowPowerMode: false, battery: battery, threshold: threshold) ? "at or below" : "above") \(threshold) %"
        }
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
