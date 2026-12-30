//
// File: Tools/ScopeMode/ScopePitchCheck/main.swift
// Description: No scope's front/back tilt on the Mac (DigiScope/ScopePitch.swift, operator 2026-12-30): the camera axis's
//              elevation from gravity held upright, sideways, flat and tilted (the same answer upright and sideways),
//              the 0.5° steps and hysteresis, "level" within 1°, the log text; then a scan of the app's source that FAILS
//              when the motion reading stops giving the pitch, the camera stops publishing it or sending it to the
//              remote, or a screen shows the level line without the tilt reading beside it.
//              Build: xcrun swiftc -o /tmp/ScopePitchCheck Tools/ScopeMode/ScopePitchCheck/main.swift DigiScope/ScopePitch.swift \
//                     DigiScope/ScopeMode.swift DigiScope/QuickSettings.swift DigiScope/ReadyMadeConfigurations.swift \
//                     DigiScope/MountingMode.swift DigiScope/ScopeFocusRule.swift … DigiScope/CaptureGeo.swift and its
//                     sources (the list in Tools/run-mac-checks.sh)
//              Run:   /tmp/ScopePitchCheck DigiScope      (run by Tools/run-mac-checks.sh). Exit 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopeui)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): the scope's elevation after the quick level calibration (straight scope, 45°
//               eyepiece, phone rolled on the adapter, turned in azimuth; agrees with ScopeAim.scopeAngles), the spread
//               of a moving scope, which reading is shown (No scope ignores the calibration), the menu rule and log
//               lines; scans for the menu row in Scope only, the "cal." mark, the reused calibrateAim command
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

// MARK: The scope's elevation after a quick level calibration (feat/scopelevelcal)
// Attitudes as in ScopeAimCheck: phone→world matrices (east, north, up), row-major; the calibration is the existing
// level method (ScopeAim.calibrate, no bearing, elevation 0); the reading is from gravity only (ScopePitch.scopeDegrees).
func mul3(_ a: [Double], _ b: [Double]) -> [Double] {
    (0..<9).map { k in let i = k / 3, j = k % 3; return (0..<3).reduce(0.0) { $0 + a[i * 3 + $1] * b[$1 * 3 + j] } }
}
/// Rotation by `deg` about axis 0, 1 or 2 (right-handed).
func rot3(_ axis: Int, _ deg: Double) -> [Double] {
    let c = cos(deg * r), s = sin(deg * r)
    switch axis {
    case 0: return [1, 0, 0, 0, c, -s, 0, s, c]
    case 1: return [c, 0, s, 0, 1, 0, -s, 0, c]
    default: return [c, -s, 0, s, c, 0, 0, 0, 1]
    }
}
/// CoreMotion's gravity (g, phone frame) for a phone→world attitude: the world's down turned into the phone's frame.
func gravity(_ m: [Double]) -> [Double] { ScopeAim.toPhone(m, [0, 0, -1]) }
func scopePitch(_ m: [Double], _ axis: [Double]) -> Double? {
    let g = gravity(m)
    return ScopePitch.scopeDegrees(gx: g[0], gy: g[1], gz: g[2], axis: axis)
}
func cameraPitch(_ m: [Double]) -> Double? { let g = gravity(m); return ScopePitch.degrees(gx: g[0], gy: g[1], gz: g[2]) }
/// Phone upright in portrait, camera looking north and level.
let upright: [Double] = [1, 0, 0, 0, 0, -1, 0, 1, 0]
/// A whole-rig tilt of the scope up by `deg` (about the east axis, applied in the world).
func tiltedUp(_ m: [Double], _ deg: Double) -> [Double] { mul3(rot3(0, deg), m) }

check("scope axis = camera axis gives the camera's pitch", near(scopePitch(tiltedUp(upright, 7), [0, 0, -1]), 7)
      && near(scopePitch(tiltedUp(upright, 7), [0, 0, -1]), cameraPitch(tiltedUp(upright, 7)) ?? 99))
check("no usable axis or reading: nil", ScopePitch.scopeDegrees(gx: 0, gy: -1, gz: 0, axis: [0, 0, 0]) == nil
      && ScopePitch.scopeDegrees(gx: 0, gy: 0, gz: 0, axis: [0, 0, -1]) == nil && ScopePitch.scopeDegrees(gx: 0, gy: -1, gz: 0, axis: [1]) == nil)

// Straight scope: the phone looks along the scope, so the offset is 0 and the scope's elevation is the camera's.
if let v = ScopeAim.calibrate([upright, upright], bearingDeg: nil, elevationDeg: 0) {
    check("straight scope: eyepiece at 0° to the scope", near(ScopeAim.angleBetween(v, ScopeAim.camera), 0))
    check("straight scope tilted up 5°: 5 up, as the camera", near(scopePitch(tiltedUp(upright, 5), v), 5) && near(cameraPitch(tiltedUp(upright, 5)), 5))
} else { check("straight scope calibrates", false) }

// 45° angled eyepiece, scope level and north: the camera looks 45° down. After the level calibration the reading is the
// scope's: 0 now, 10 up when the whole rig tilts up 10° (the camera then says 35 down), also after turning in azimuth.
let angled = mul3(rot3(0, -45), upright)
check("angled eyepiece: the camera alone says 45 down", near(cameraPitch(angled), -45))
if let v = ScopeAim.calibrate([angled], bearingDeg: nil, elevationDeg: 0) {
    check("45° eyepiece: eyepiece at 45° to the scope", near(ScopeAim.angleBetween(v, ScopeAim.camera), 45))
    check("45° eyepiece, scope level: 0", near(scopePitch(angled, v), 0))
    check("45° eyepiece, scope 10° up: 10 up (camera 35 down)", near(scopePitch(tiltedUp(angled, 10), v), 10) && near(cameraPitch(tiltedUp(angled, 10)), -35))
    check("45° eyepiece, scope 20° down: 20 down", near(scopePitch(tiltedUp(angled, -20), v), -20))
    let turned = mul3(rot3(2, -60), tiltedUp(angled, 10))
    check("45° eyepiece, turned 60° and 10° up: still 10 up", near(scopePitch(turned, v), 10))
    // The same as the attitude-based scope angles (ScopeAim.scopeAngles) used for photos.
    let c = AimCalibration(x: v[0], y: v[1], z: v[2], time: Date(timeIntervalSince1970: 0), method: "level", bearingDeg: nil,
                           elevationDeg: 0, offsetDeg: 45)
    check("gravity-only reading agrees with ScopeAim.scopeAngles", near(scopePitch(turned, v), ScopeAim.scopeAngles(turned, c).elevationDeg))
} else { check("45° eyepiece calibrates", false) }

// The phone rolled on the adapter (turned 20° about its own camera axis) on the 45° eyepiece: the tilt still reads the
// scope's elevation; the side-to-side line is a separate reading and is not changed by the calibration.
let rolled = mul3(angled, rot3(2, 20))
if let v = ScopeAim.calibrate([rolled], bearingDeg: nil, elevationDeg: 0) {
    check("phone rolled 20° on the adapter: scope level reads 0", near(scopePitch(rolled, v), 0))
    check("phone rolled 20° on the adapter: scope 8° up reads 8 up", near(scopePitch(tiltedUp(rolled, 8), v), 8))
} else { check("rolled phone calibrates", false) }

// A moving scope is refused with its spread (the log says by how much).
let moving = ScopeAim.calibrateWithSpread([angled, tiltedUp(angled, 8)], bearingDeg: nil, elevationDeg: 0)
check("moved 8° during the second: refused, spread about 4°", moving.axis == nil && near(moving.spreadDeg, 4, 0.05), "\(moving)")
let still = ScopeAim.calibrateWithSpread([angled, tiltedUp(angled, 1)], bearingDeg: nil, elevationDeg: 0)
check("moved 1°: accepted, spread 0.5°", still.axis != nil && near(still.spreadDeg, 0.5, 0.05), "\(still)")
check("no samples: no axis, no spread", ScopeAim.calibrateWithSpread([], bearingDeg: nil, elevationDeg: 0).spreadDeg == nil)

// Which elevation is shown: the scope's only in Scope with a calibration.
check("Scope + calibration: the scope's, marked", ScopePitch.reading(isScope: true, cameraDeg: -45, scopeDeg: 2) == (2, true))
check("Scope without calibration: the camera's", ScopePitch.reading(isScope: true, cameraDeg: -45, scopeDeg: nil) == (-45, false))
check("No scope ignores a calibration", ScopePitch.reading(isScope: false, cameraDeg: 3, scopeDeg: 40) == (3, false))
check("source log lines", ScopePitch.sourceLogText(calibrated: true, offsetDeg: 44.5, isScope: true).contains("scope's elevation (calibrated, eyepiece at 44.5°")
      && ScopePitch.sourceLogText(calibrated: false, offsetDeg: nil, isScope: true).contains("not calibrated")
      && ScopePitch.sourceLogText(calibrated: false, offsetDeg: nil, isScope: false).contains("No scope"))
check("menu: Scope only", ScopeLevelCalibration.offered(isScope: true) && !ScopeLevelCalibration.offered(isScope: false))
check("countdown 3 – 2 – 1", ScopeLevelCalibration.countdown == [3, 2, 1] && ScopeLevelCalibration.holdSeconds == 3)
check("spread limit as ScopeAim's", ScopeLevelCalibration.spreadLimitDeg == ScopeAim.maxSpreadDeg)
check("calibration log lines", ScopeLevelCalibration.startedLogText(source: "the ⋯ menu (remote)").contains("started from the ⋯ menu (remote), hold still 3 s")
      && ScopeLevelCalibration.succeededLogText(source: "remote", offsetDeg: 44.54, spreadDeg: 0.8) == "scope level calibration: succeeded (remote): eyepiece at 44.5° to the scope, spread 0.8°"
      && ScopeLevelCalibration.failedLogText(source: "⋯ menu (camera phone)", reason: "moved", spreadDeg: 4.2).contains("failed (⋯ menu (camera phone)): moved, spread 4.2° (limit 3°)"),
      ScopeLevelCalibration.failedLogText(source: "⋯ menu (camera phone)", reason: "moved", spreadDeg: 4.2))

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
    // feat/scopelevelcal: the menu row, only in Scope, with its countdown; the reading marked when it is the scope's.
    check("scan: \(name) offers Calibrate scope level in Scope only",
          text.contains("ScopeLevelCalibration.offered(isScope:") && text.contains("ScopeLevelCalibrationRow.menuRow")
          && text.contains("ScopeLevelCalibrationOverlay(phone:"))
    check("scan: \(name) marks the reading when calibrated", text.contains("calibrated: \(name == "remote" ? "state" : "camera").levelPitchCalibrated"))
}
let setups = source("Setups.swift"), geoSource = source("CaptureGeoSource.swift")
check("scan: the motion reading gives the scope's pitch from the same gravity", motion.contains("ScopePitch.scopeDegrees(gx: g.x, gy: g.y, gz: g.z"))
check("scan: the camera picks the reading by mode and calibration", model.contains("ScopePitch.reading(isScope:") && model.contains("ScopePitch.sourceLogText("))
check("scan: the remote gets whether it is calibrated", model.contains("levelPitchCalibrated: remoteLevelPitchCalibrated") && link.contains("var levelPitchCalibrated: Bool?"))
check("scan: the remote reuses the calibrateAim command (level)", remote.contains(".calibrateAim(bearingDeg: nil, elevationDeg: 0)"))
check("scan: the camera phone's menu calibrates with the level method", camera.contains("camera.calibrateScopeLevel(from:")
      && setups.contains("handleAim(calibrate: (nil, 0), from: from)"))
check("scan: success and failure are logged with offset and spread", setups.contains("ScopeLevelCalibration.succeededLogText(")
      && setups.contains("ScopeLevelCalibration.failedLogText(") && geoSource.contains("lastCalibrationSpreadDeg = found.spreadDeg"))

print(failures == 0 ? "ScopePitchCheck: all passed" : "ScopePitchCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
