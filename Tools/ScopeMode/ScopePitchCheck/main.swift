//
// File: Tools/ScopeMode/ScopePitchCheck/main.swift
// Description: No scope's front/back tilt on the Mac (DigiScope/ScopePitch.swift, operator 2026-12-30): the camera axis's
//              elevation from gravity held upright, sideways, flat and tilted (the same answer upright and sideways),
//              the 0.5° steps and hysteresis, "level" within 1°, the log text; then a scan of the app's source that FAILS
//              when the motion reading stops giving the pitch, the camera stops publishing it or sending it to the
//              remote, or a screen shows the level line without the tilt reading beside it.
//              Build: xcrun swiftc -o /tmp/ScopePitchCheck Tools/ScopeMode/ScopePitchCheck/main.swift DigiScope/ScopePitch.swift \
//                     DigiScope/ScopeMode.swift DigiScope/QuickSettings.swift DigiScope/ReadyMadeConfigurations.swift \
//                     DigiScope/MountingMode.swift DigiScope/ScopeFocusRule.swift
//              Run:   /tmp/ScopePitchCheck DigiScope      (run by Tools/run-mac-checks.sh). Exit 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopeui)
// Created: 2026-12-30
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: Double?, _ b: Double, _ tol: Double = 0.01) -> Bool { a.map { abs($0 - b) <= tol } ?? false }

let r = Double.pi / 180
// CoreMotion gravity in g, phone frame: x right, y up the screen, z out of the screen.
check("upright, camera level: 0", near(ScopePitch.degrees(gx: 0, gy: -1, gz: 0), 0))
check("sideways (landscape), camera level: 0", near(ScopePitch.degrees(gx: -1, gy: 0, gz: 0), 0) && near(ScopePitch.degrees(gx: 1, gy: 0, gz: 0), 0))
check("flat, screen up: camera points down, -90", near(ScopePitch.degrees(gx: 0, gy: 0, gz: -1), -90))
check("flat, screen down: camera points up, +90", near(ScopePitch.degrees(gx: 0, gy: 0, gz: 1), 90))
// Upright, top tilted towards the person by 10°: the screen faces a little up, the camera a little down.
check("upright, top back 10°: 10 down", near(ScopePitch.degrees(gx: 0, gy: -cos(10 * r), gz: -sin(10 * r)), -10))
check("upright, top forward 10°: 10 up", near(ScopePitch.degrees(gx: 0, gy: -cos(10 * r), gz: sin(10 * r)), 10))
check("sideways, camera 10° up: the same 10 up", near(ScopePitch.degrees(gx: -cos(10 * r), gy: 0, gz: sin(10 * r)), 10))
check("upright and rolled 30°, camera 4° up: still 4 up (roll does not leak in)",
      near(ScopePitch.degrees(gx: -sin(30 * r) * cos(4 * r), gy: -cos(30 * r) * cos(4 * r), gz: sin(4 * r)), 4))
check("units do not matter (m/s², not g)", near(ScopePitch.degrees(gx: 0, gy: -9.81 * cos(4 * r), gz: 9.81 * sin(4 * r)), 4))
check("no reading: nil", ScopePitch.degrees(gx: 0, gy: 0, gz: 0) == nil && ScopePitch.degrees(gx: .nan, gy: 0, gz: 0) == nil)

check("steps of 0.5", ScopePitch.shown(4.26) == 4.5 && ScopePitch.shown(-4.2) == -4 && ScopePitch.shown(0.2) == 0)
check("clamped to ±90", ScopePitch.shown(95) == 90)
check("first reading is shown", ScopePitch.updated(nil, pitchDeg: 3.3) == 3.5)
// A new step only past half a step plus the band: 0.25 + 0.2 = 0.45 (as the level line).
check("hysteresis: 0 stays at 0.4", ScopePitch.updated(0, pitchDeg: 0.4) == 0)
check("hysteresis: 0 moves at 0.5", ScopePitch.updated(0, pitchDeg: 0.5) == 0.5 && ScopePitch.updated(0, pitchDeg: 0.8) == 1)
check("hysteresis: down too", ScopePitch.updated(2, pitchDeg: 1.6) == 2 && ScopePitch.updated(2, pitchDeg: 1.5) == 1.5)
check("level within 1°", ScopePitch.isLevel(0.5) && ScopePitch.isLevel(-0.5) && !ScopePitch.isLevel(1) && !ScopePitch.isLevel(-1.5))
check("log text", ScopePitch.logText(0.5) == "level" && ScopePitch.logText(4.5) == "4.5 up" && ScopePitch.logText(-2) == "2.0 down",
      "\(ScopePitch.logText(0.5)) \(ScopePitch.logText(4.5)) \(ScopePitch.logText(-2))")
check("setting key", ScopePitch.key == "levelPitch")

// MARK: Source scan
let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
func source(_ file: String) -> String { (try? String(contentsOfFile: "\(dir)/\(file)", encoding: .utf8)) ?? "" }
let motion = source("MotionMonitor.swift"), model = source("CameraModel.swift"), link = source("RemoteLink.swift")
let camera = source("CameraScreen.swift"), remote = source("RemoteScreen.swift"), indicator = source("ScopeModeSwitch.swift")
check("scan: files read", !motion.isEmpty && !model.isEmpty && !camera.isEmpty && !remote.isEmpty && !indicator.isEmpty)
check("scan: the motion reading gives the pitch from the same gravity", motion.contains("ScopePitch.degrees(gx: g.x, gy: g.y, gz: g.z)"))
check("scan: the camera publishes it in steps", model.contains("ScopePitch.updated("))
check("scan: the remote gets it in the state", model.contains("levelPitch: remoteLevelPitch") && link.contains("var levelPitch: Double?"))
for (name, text) in [("camera phone", camera), ("remote", remote)] {
    let lines = text.components(separatedBy: "\n").filter { $0.contains("LevelIndicator(roll:") }
    check("scan: \(name) shows the level line with the tilt reading", !lines.isEmpty && lines.allSatisfy { $0.contains("pitch:") },
          lines.joined(separator: " | "))
    check("scan: \(name) has the tilt reading's own switch", text.contains("ScopePitch.key") && text.contains("LevelIndicatorSetting.pitchRow("))
}

print(failures == 0 ? "ScopePitchCheck: all passed" : "ScopePitchCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
