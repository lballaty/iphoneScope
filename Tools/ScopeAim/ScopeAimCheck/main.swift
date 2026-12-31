//
// File: Tools/ScopeAim/ScopeAimCheck/main.swift
// Description: Checks the scope-aim calibration maths (ScopeAim and AimCalibration in DigiScope/CaptureGeo.swift) on a
//              Mac: the port of Android's ScopeAimTest (main 21db009). A phone on a 45° angled eyepiece looks 45° down
//              while the scope is level; after calibrating on a landmark (or level, tilt only), turning and tilting the
//              whole assembly gives the scope's own bearing and elevation, not the phone camera's. Also: the eyepiece
//              turned sideways, a moving scope refused, the stored calibration read back, Core Motion's attitude
//              matrix turned into the phone→world matrix (agrees with CaptureGeo.cameraAxis), typed degrees, and the
//              photo's fields and log line naming whose axis was recorded. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/ScopeAimCheck Tools/ScopeAim/ScopeAimCheck/main.swift DigiScope/CaptureGeo.swift …
//              (the sources listed for it in Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, scope aim)
// Created: 2026-12-25
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: Double, _ b: Double, _ tol: Double = 1e-6) -> Bool { abs(a - b) <= tol }

/// Row-major 3×3 product.
func mul(_ a: [Double], _ b: [Double]) -> [Double] {
    (0..<9).map { k in let i = k / 3, j = k % 3; return (0..<3).reduce(0.0) { $0 + a[i * 3 + $1] * b[$1 * 3 + j] } }
}
/// Rotation by `deg` about a world axis (0 east, 1 north, 2 up), right-handed.
func rot(_ axis: Int, _ deg: Double) -> [Double] {
    let c = cos(deg * .pi / 180), s = sin(deg * .pi / 180)
    switch axis {
    case 0: return [1, 0, 0, 0, c, -s, 0, s, c]
    case 1: return [c, 0, s, 0, 1, 0, -s, 0, c]
    default: return [c, -s, 0, s, c, 0, 0, 0, 1]
    }
}
/// Phone upright in portrait, camera looking north and level (x east, y up, z south).
let upright: [Double] = [1, 0, 0, 0, 0, -1, 0, 1, 0]
/// On a 45° angled eyepiece with the scope level and pointing north: the phone camera looks 45° down.
let angled = mul(rot(0, -45), upright)
func cameraAngles(_ r: [Double]) -> (elevationDeg: Double, bearingDeg: Double) { ScopeAim.angles(ScopeAim.toWorld(r, ScopeAim.camera)) }
func cal(_ v: [Double], _ method: String = "landmark") -> AimCalibration {
    AimCalibration(x: v[0], y: v[1], z: v[2], time: Date(timeIntervalSince1970: 0), method: method, bearingDeg: 0, elevationDeg: 0,
                   offsetDeg: ScopeAim.angleBetween(v, ScopeAim.camera))
}

// The phone's hold on the mount, recorded with a calibration (Design/Phone-Hold.md): upright 90, also on an angled
// eyepiece; turned a quarter about its own screen axis (top to the left) 0, the other way 180.
let holdUpright = ScopeAim.holdDeg([upright]), holdAngled = ScopeAim.holdDeg([angled])
let holdLeft = ScopeAim.holdDeg([mul(upright, rot(2, 90))]), holdRight = ScopeAim.holdDeg([mul(angled, rot(2, -90))])
check("calibration hold: upright 90, angled eyepiece 90, top left 0, top right 180",
      holdUpright.map { near($0, 90, 1e-6) } == true && holdAngled.map { near($0, 90, 1e-6) } == true
      && holdLeft.map { PhoneHold.quarter($0) == 0 } == true && holdRight.map { PhoneHold.quarter($0) == 180 } == true,
      "\(String(describing: holdUpright)) \(String(describing: holdAngled)) \(String(describing: holdLeft)) \(String(describing: holdRight))")
check("calibration hold: none without samples; old calibrations decode without it",
      ScopeAim.holdDeg([]) == nil
      && AimCalibration.from(json: #"{"x":0,"y":0,"z":-1,"time":0,"method":"level","elevationDeg":0,"offsetDeg":0,"trueNorth":true}"#)?.holdDeg == nil)

// Set-up is what it says.
let a0 = cameraAngles(angled)
check("angled eyepiece: camera 45° down, north", near(a0.elevationDeg, -45, 1e-9) && near(a0.bearingDeg, 0, 1e-9), "\(a0)")

// Landmark calibration gives the scope's direction.
if let v = ScopeAim.calibrate([angled], bearingDeg: 0, elevationDeg: 0) {
    let c = cal(v)
    check("camera to scope 45°", near(c.offsetDeg, 45))
    let turned = mul(rot(2, -60), angled)
    let s = ScopeAim.scopeAngles(turned, c)
    check("assembly turned 60° right: scope at 60°, level", near(s.elevationDeg, 0) && near(s.bearingDeg, 60), "\(s)")
    check("… while the camera still looks 45° down", near(cameraAngles(turned).elevationDeg, -45))
    let s2 = ScopeAim.scopeAngles(mul(rot(0, 10), angled), c)
    check("tilted up 10°: scope 10° up, north", near(s2.elevationDeg, 10) && near(s2.bearingDeg, 0), "\(s2)")
} else { check("landmark calibration", false, "nil") }

// The angled eyepiece rolled 40° sideways: the camera no longer looks north; the landmark still finds the axis.
let sideways = mul(rot(1, 40), angled)
let camB = cameraAngles(sideways).bearingDeg
check("eyepiece turned sideways: camera bearing off north", abs(camB) > 5 && abs(camB - 360) > 5, "\(camB)")
if let v = ScopeAim.calibrate([sideways], bearingDeg: 0, elevationDeg: 0) {
    let s = ScopeAim.scopeAngles(mul(rot(2, -100), sideways), cal(v))
    check("… after the landmark: turned 100°, scope at 100°, level", near(s.elevationDeg, 0) && near(s.bearingDeg, 100), "\(s)")
} else { check("sideways calibration", false, "nil") }

// Level calibration fixes the tilt.
if let v = ScopeAim.calibrate([angled], bearingDeg: nil, elevationDeg: 0) {
    let s = ScopeAim.scopeAngles(mul(rot(2, -30), mul(rot(0, 15), angled)), cal(v, "level"))
    check("level calibration: tilted 15° up and turned 30°: scope 15° up at 30°", near(s.elevationDeg, 15) && near(s.bearingDeg, 30), "\(s)")
} else { check("level calibration", false, "nil") }

// A landmark above the horizon: a mountain top 8° up at bearing 200°.
let pose = mul(rot(2, -200), mul(rot(0, 8), angled))
if let v = ScopeAim.calibrate([pose], bearingDeg: 200, elevationDeg: 8) {
    let s = ScopeAim.scopeAngles(pose, cal(v))
    check("landmark 8° up at 200°: read back exactly", near(s.elevationDeg, 8) && near(s.bearingDeg, 200), "\(s)")
} else { check("landmark above the horizon", false, "nil") }

// A scope that moved is refused; a 1° wobble is accepted (3° limit).
check("no samples: refused", ScopeAim.calibrate([], bearingDeg: 0, elevationDeg: 0) == nil)
check("moved 10°: refused", ScopeAim.calibrate([angled, mul(rot(2, -10), angled)], bearingDeg: 0, elevationDeg: 0) == nil)
check("wobble of 1°: accepted", ScopeAim.calibrate([angled, mul(rot(2, -1), angled)], bearingDeg: 0, elevationDeg: 0) != nil)

// The stored calibration reads back; a broken one is none.
let stored = AimCalibration(x: 0.1, y: 0.7, z: -0.7, time: Date(timeIntervalSince1970: 1_766_570_400), method: "landmark",
                            bearingDeg: 232.5, elevationDeg: 1.5, offsetDeg: 44.9, trueNorth: false)
check("stored calibration reads back", AimCalibration.from(json: stored.json) == stored)
check("broken calibration: none", AimCalibration.from(json: stored.json?.replacingOccurrences(of: "\"x\"", with: "\"q\"")) == nil
      && AimCalibration.from(json: nil) == nil)
var level = stored; level.method = "level"; level.bearingDeg = nil
check("level calibration reads back", AimCalibration.from(json: level.json) == level)

// Core Motion's attitude matrix (rows: the phone's axes in x north, y west, z up) as a phone→world matrix: the camera
// axis agrees with CaptureGeo.cameraAxis for poses built from the same rotation.
for (name, r) in [("upright north", upright), ("angled", angled), ("turned 60°", mul(rot(2, -60), angled)),
                  ("tilted and rolled", mul(rot(1, 25), mul(rot(0, 12), angled)))] {
    // From phone→world R (ENU) back to Core Motion's M: M[j][0] = R[1][j] (north), M[j][1] = −R[0][j] (west), M[j][2] = R[2][j].
    let m = (0..<3).map { j in [r[3 + j], -r[j], r[6 + j]] }
    let back = ScopeAim.phoneToWorld(m11: m[0][0], m12: m[0][1], m13: m[0][2], m21: m[1][0], m22: m[1][1], m23: m[1][2],
                                     m31: m[2][0], m32: m[2][1], m33: m[2][2])
    check("attitude matrix → phone→world (\(name))", zip(back, r).allSatisfy { near($0, $1, 1e-12) })
    let axis = CaptureGeo.cameraAxis(m31: m[2][0], m32: m[2][1], m33: m[2][2])
    let mine = cameraAngles(back)
    check("camera axis agrees with cameraAxis (\(name))", near(axis.elevationDeg, mine.elevationDeg, 1e-9)
          && (near(axis.headingDeg, mine.bearingDeg, 1e-6) || abs(mine.elevationDeg) > 89.9), "\(axis) vs \(mine)")
}

// Typed degrees: comma or point, minus sign, degree sign; empty or text is none.
check("typed degrees", ScopeAim.parseDegrees(" 232,5 ") == 232.5 && ScopeAim.parseDegrees("−3") == -3 && ScopeAim.parseDegrees("8°") == 8
      && ScopeAim.parseDegrees("") == nil && ScopeAim.parseDegrees("north") == nil)

// What a photo records: whose axis, in the fields and the log line (Android's wording).
var geo = CaptureGeo()
geo.aim = CaptureGeo.Aim(elevationDeg: -42.5, time: Date())
check("uncalibrated: phone camera in the fields and the log", geo.fields.contains { $0 == ("aimSource", "phone camera") }
      && geo.logText.contains("aim (phone camera, not calibrated) 42.5° down"), geo.logText)
geo.aim?.scopeCalibration = stored
geo.aim?.elevationDeg = 1.5
let f = Dictionary(geo.fields, uniquingKeysWith: { a, _ in a })
check("calibrated: scope and the calibration in the fields", f["aimSource"] == "scope" && f["aimCalibrationMethod"] == "landmark"
      && f["aimCalibrationBearingDeg"] == "232.5" && f["aimCalibrationNorth"] == "magnetic" && f["aimCameraToScopeDeg"] == "44.9", "\(f)")
check("calibrated: the log says scope aim", geo.logText.contains("scope aim (calibrated, landmark) 1.5° up"), geo.logText)

print(failures == 0 ? "ScopeAimCheck: all passed" : "ScopeAimCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
