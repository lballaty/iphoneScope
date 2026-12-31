//
// File: Tools/PhoneHold/PhoneHoldCheck/main.swift
// Description: Checks the phone-hold rules on a Mac (DigiScope/PhoneHold.swift, Design/Phone-Hold.md): Scope's hold from
//              the scope level calibration rounded to a quarter turn (never the live reading), portrait without one;
//              No scope's live hold with its margin past 45°, kept while the phone faces up or down (the 0.85 flat
//              cutoff Android uses, audit D6), the camera's reading only without a motion sensor; -diagFakeHold in both
//              modes; the EXIF orientation, video turn, icon turn and the remote's picture turn per hold, with taps on a
//              turned picture mapped back exactly; the dark-frame master turned to another hold matching a frame taken
//              at that hold pixel for pixel (audit D3) and matches() needing the hold; Stack's size check; Auto aspect
//              (Scope's default) with its margin, and the per-mode default and stored value. Exit 1 on any failure.
//              Build and run: see Tools/run-mac-checks.sh (PhoneHold/PhoneHoldCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3)
// Created: 2026-12-31
//

import CoreImage
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: Angles
check("quarter turns round to the nearest", PhoneHold.quarter(44) == 0 && PhoneHold.quarter(46) == 90 && PhoneHold.quarter(-10) == 0
      && PhoneHold.quarter(350) == 0 && PhoneHold.quarter(-88) == 270 && PhoneHold.quarter(181) == 180,
      "\(PhoneHold.quarter(44)) \(PhoneHold.quarter(46)) \(PhoneHold.quarter(-10)) \(PhoneHold.quarter(350)) \(PhoneHold.quarter(-88))")
check("roll to capture angle: upright 90, top left 0, top right 180, upside down 270",
      PhoneHold.captureAngle(rollDeg: 0) == 90 && PhoneHold.captureAngle(rollDeg: -90) == 0
      && PhoneHold.captureAngle(rollDeg: 90) == 180 && PhoneHold.captureAngle(rollDeg: 180) == 270)

// MARK: Gravity: the level line's roll and the flat cutoff (audit D6)
func roll(_ gx: Double, _ gy: Double, _ gz: Double) -> Double? { PhoneHold.levelRoll(gx: gx, gy: gy, gz: gz) }
check("upright gives roll 0", roll(0, -1, 0).map { abs($0) < 1e-9 } == true)
check("top to the left gives roll -90 (capture angle 0)", roll(-1, 0, 0).map { abs($0 + 90) < 1e-9 } == true)
func pitched(_ deg: Double) -> (Double, Double, Double) { let r = deg * .pi / 180; return (0, -cos(r), sin(r)) }
let p55 = pitched(55), p60 = pitched(60)
check("tilted 55° up still has a level line (|gz|/|g| 0.82 < 0.85)", roll(p55.0, p55.1, p55.2) != nil)
check("tilted 60° up has none (the line would spin; Android's 0.85)", roll(p60.0, p60.1, p60.2) == nil)
check("lying flat, face up or down, has none", roll(0, 0, -1) == nil && roll(0, 0, 1) == nil && roll(0.01, -0.02, 0.99) == nil)
check("no reading is flat", PhoneHold.isFlat(gx: 0, gy: 0, gz: 0))

// MARK: No scope's live hold with its margin
check("first reading takes the nearest quarter", PhoneHold.updated(nil, rollDeg: -80) == 0 && PhoneHold.updated(nil, rollDeg: 10) == 90)
check("50° turned (5° past half-way) keeps upright", PhoneHold.updated(90, rollDeg: -50) == 90)
check("59° turned keeps upright (margin 15°)", PhoneHold.updated(90, rollDeg: -59) == 90)
check("61° turned goes sideways", PhoneHold.updated(90, rollDeg: -61) == 0)
check("back from sideways only past the margin too", PhoneHold.updated(0, rollDeg: -35) == 0 && PhoneHold.updated(0, rollDeg: -25) == 90)
check("flat (no roll) keeps the last hold", PhoneHold.updated(0, rollDeg: nil) == 0 && PhoneHold.updated(nil, rollDeg: nil) == nil)
check("upside down from upright needs past 225°", PhoneHold.updated(90, rollDeg: 170) == 270 && PhoneHold.updated(180, rollDeg: 130) == 180)

// MARK: The decision per mode
func decide(scope: Bool, fake: Int? = nil, cal: Double? = nil, calibrated: Bool = false, live: Int? = nil, flat: Bool = false,
            coord: Double? = nil) -> PhoneHold.Decision {
    PhoneHold.decide(isScope: scope, fake: fake, calibrationHoldDeg: cal, calibrated: calibrated || cal != nil, live: live,
                     flatNow: flat, coordinator: coord)
}
check("Scope: calibration 84° saves upright", decide(scope: true, cal: 84) == .init(angle: 90, source: .calibration))
check("Scope: clamped sideways (calibration 3°) saves landscape 0", decide(scope: true, cal: 3).angle == 0)
check("Scope: calibration 176° saves 180, -91° saves 270", decide(scope: true, cal: 176).angle == 180 && decide(scope: true, cal: -91).angle == 270)
check("Scope never uses the live reading", decide(scope: true, live: 0, coord: 180) == .init(angle: 90, source: .noCalibration)
      && decide(scope: true, cal: 92, live: 0).angle == 90)
check("Scope: a calibration from before build 13 (no hold) is portrait", decide(scope: true, calibrated: true) == .init(angle: 90, source: .calibrationWithoutHold))
check("No scope: the live hold", decide(scope: false, live: 180) == .init(angle: 180, source: .live))
check("No scope: facing up or down keeps the hold", decide(scope: false, live: 0, flat: true) == .init(angle: 0, source: .keptFlat))
check("No scope without a motion sensor: the camera's reading", decide(scope: false, coord: 181) == .init(angle: 180, source: .noSensor)
      && decide(scope: false) == .init(angle: 90, source: .noSensor))
check("No scope ignores any calibration", decide(scope: false, cal: 0, live: 90).angle == 90)
check("-diagFakeHold wins in both modes", decide(scope: true, fake: 0, cal: 90) == .init(angle: 0, source: .fake)
      && decide(scope: false, fake: 270, live: 90) == .init(angle: 270, source: .fake))
check("-diagFakeHold accepts 0/90/180/270 only", PhoneHold.parseFake("0") == 0 && PhoneHold.parseFake(" 270") == 270
      && PhoneHold.parseFake("45") == nil && PhoneHold.parseFake("x") == nil && PhoneHold.parseFake(nil) == nil)

// MARK: What the hold turns
check("EXIF orientation per hold (90 right 6, 0 up 1, 180 down 3, 270 left 8)",
      [90, 0, 180, 270].map(PhoneHold.exifOrientation) == [6, 1, 3, 8])
check("video track turn is the capture angle (portrait π/2 as before)", abs(PhoneHold.trackRotation(90) - .pi / 2) < 1e-12
      && PhoneHold.trackRotation(0) == 0 && abs(PhoneHold.trackRotation(180) - .pi) < 1e-12)
check("icon turn: upright 0, top left +90, top right -90, upside down 180",
      [90, 0, 180, 270].map(PhoneHold.iconTurn) == [0, 90, -90, 180], "\([90, 0, 180, 270].map(PhoneHold.iconTurn))")
check("remote picture turn: Scope/old 0, upright 0, top left -90, top right 90, upside down 180",
      PhoneHold.pictureTurn(hold: nil) == 0 && [90, 0, 180, 270].map { PhoneHold.pictureTurn(hold: $0) } == [0, -90, 90, 180])
// The remote's turn makes the scene upright: the portrait picture P is the sensor turned 90° clockwise; a photo at hold a
// is the sensor turned a° clockwise (upright for the person), so P turned (a − 90)° gives the photo. Check on a point: the
// sensor's top-left corner, followed through both routes in unit coordinates.
func turnCW(_ p: (Double, Double), _ deg: Int) -> (Double, Double) {
    var q = p
    for _ in 0..<(((deg % 360) + 360) % 360 / 90) { q = (1 - q.1, q.0) }   // one quarter clockwise in a unit square
    return q
}
var routesAgree = true
for a in [0, 90, 180, 270] {
    for s in [(0.1, 0.2), (0.8, 0.3)] {
        let photo = turnCW(s, a), viaPortrait = turnCW(turnCW(s, 90), PhoneHold.pictureTurn(hold: a))
        if abs(photo.0 - viaPortrait.0) > 1e-9 || abs(photo.1 - viaPortrait.1) > 1e-9 { routesAgree = false }
    }
}
check("the remote's turned picture is the photo's way up for every hold", routesAgree)
var tapsExact = true
for t in [0, 90, -90, 180] {
    for (x, y) in [(0.0, 0.0), (0.25, 0.7), (1.0, 0.5)] {
        let s = PhoneHold.shownPoint(x: x, y: y, turn: t)
        let back = PhoneHold.portraitPoint(shownX: s.u, shownY: s.v, turn: t)
        if abs(back.x - x) > 1e-12 || abs(back.y - y) > 1e-12 { tapsExact = false }
        // shownPoint must be the same quarter turn as turnCW (clockwise in a y-down unit square).
        let cw = turnCW((x, y), t)
        if abs(cw.0 - s.u) > 1e-12 || abs(cw.1 - s.v) > 1e-12 { tapsExact = false }
    }
}
check("a tap on the turned picture maps back to the camera's picture exactly", tapsExact)
check("turned picture is 4:3 for a quarter turn, 3:4 otherwise", abs(PhoneHold.shownAspect(turn: -90) - 4.0 / 3) < 1e-12
      && PhoneHold.shownAspect(turn: 180) == 0.75 && PhoneHold.shownAspect(turn: 0) == 0.75)
check("log line carries its code and source", PhoneHold.pressLogText(.init(angle: 0, source: .calibration), isScope: true, label: "single")
      == "phone hold: 0° (sideways, top to the left) from the scope level calibration, Scope, for single [PHONE_HOLD]")

// MARK: Dark master turned to the stack's hold (audit D3)
let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
let sw = 8, sh = 6   // the sensor's landscape picture
var sensorPixels = [UInt8](repeating: 0, count: sw * sh * 4)
for (x, y, v) in [(1, 1, 255), (6, 4, 200), (3, 5, 120)] {   // hot pixels on the sensor
    let i = (y * sw + x) * 4
    sensorPixels[i] = UInt8(v); sensorPixels[i + 1] = UInt8(v); sensorPixels[i + 2] = UInt8(v)
}
for i in stride(from: 3, to: sensorPixels.count, by: 4) { sensorPixels[i] = 255 }
let sensor = CIImage(bitmapData: Data(sensorPixels), bytesPerRow: sw * 4, size: CGSize(width: sw, height: sh), format: .RGBA8, colorSpace: nil)
func atHold(_ a: Int) -> CIImage {
    let o = sensor.oriented(CGImagePropertyOrientation(rawValue: PhoneHold.exifOrientation(a))!)
    return o.transformed(by: CGAffineTransform(translationX: -o.extent.minX, y: -o.extent.minY))
}
func pixels(_ image: CIImage) -> [UInt8] {
    let w = Int(image.extent.width), h = Int(image.extent.height)
    var out = [UInt8](repeating: 0, count: w * h * 4)
    context.render(image, toBitmap: &out, rowBytes: w * 4, bounds: image.extent, format: .RGBA8, colorSpace: nil)
    return out
}
func info(_ image: CIImage, hold: Int?) -> DarkFrameInfo {
    DarkFrameInfo(exposureSeconds: 0.5, iso: 800, width: Int(image.extent.width), height: Int(image.extent.height), frames: 8,
                  mean: 0.01, hotPixels: 3, taken: Date(timeIntervalSince1970: 0), hold: hold)
}
var turnsExact = true, detail = ""
for m in [0, 90, 180, 270] {
    for f in [0, 90, 180, 270] {
        let master = atHold(m)
        let t = DarkFrames.turned(master, info: info(master, hold: m), to: f)
        let frame = atHold(f)
        let sizeOK = t.master.extent == frame.extent && t.info.width == Int(frame.extent.width) && t.info.height == Int(frame.extent.height)
        if !sizeOK || pixels(t.master) != pixels(frame) || t.info.hold != f {
            turnsExact = false; detail += " \(m)->\(f) (extent \(t.master.extent) vs \(frame.extent))"
        }
    }
}
check("a master taken at any hold, turned, equals the sensor's hot pixels at every other hold", turnsExact, detail)
let portraitMaster = atHold(90)
check("matches() needs the same hold", DarkFrames.matches(info(portraitMaster, hold: 90), exposureSeconds: 0.5, iso: 800, width: 6, height: 8, hold: 90)
      && !DarkFrames.matches(info(portraitMaster, hold: 270), exposureSeconds: 0.5, iso: 800, width: 6, height: 8, hold: 90)
      && DarkFrames.matches(info(portraitMaster, hold: 270), exposureSeconds: 0.5, iso: 800, width: 6, height: 8))
check("a master from before build 13 is portrait or the sensor's landscape by its shape",
      DarkFrames.hold(of: info(atHold(90), hold: nil)) == 90 && DarkFrames.hold(of: info(atHold(0), hold: nil)) == 0)
check("turn degrees", DarkFrames.turnDegrees(from: 90, to: 0) == 270 && DarkFrames.turnDegrees(from: 0, to: 90) == 90
      && DarkFrames.turnDegrees(from: 270, to: 90) == 180)

// MARK: Stack's size check
check("Stack keeps the frames of the first frame's size", PhotoStacker.sameSizeIndices([(3024, 4032), (3024, 4032), (4032, 3024), (3024, 4032)]) == [0, 1, 3]
      && PhotoStacker.sameSizeIndices([]) == [])

// MARK: Auto aspect (Scope's default) and the per-mode default
func auto(_ prev: Bool?, _ fit: Double?, _ zoom: Double) -> Bool { AspectAuto.choose(previousSquare: prev, fitZoom: fit, deviceZoom: zoom).square }
check("Auto: no circle seen is the whole picture", !auto(nil, nil, 1))
check("Auto: the circle visible is the Eyepiece square", auto(nil, 4, 1) && auto(true, 4, 3.9))
check("Auto: zoomed in to the fit zoom is the whole picture", !auto(true, 4, 4) && !auto(nil, 4, 6))
check("Auto: coming back, whole until below 90 % of the fit zoom", !auto(false, 4, 3.8) && !auto(false, 4, 3.61) && auto(false, 4, 3.59))
check("Auto: a first look inside the margin takes the square", auto(nil, 4, 3.8))
check("Auto's log reason names the zoom", AspectAuto.choose(previousSquare: true, fitZoom: 4, deviceZoom: 5).reason.contains("fill the frame"))
check("Scope's default is Auto, No scope's 4:3", AspectRatio.modeDefault(scopeMode: "scope") == .auto
      && AspectRatio.modeDefault(scopeMode: nil) == .auto && AspectRatio.modeDefault(scopeMode: "noScope") == .fourThree)
check("a saved Scope setting without a ratio is Auto; an explicit one is kept",
      AspectRatio.from(nil, scopeMode: "scope") == .auto && AspectRatio.from("4:3", scopeMode: "scope") == .fourThree
      && AspectRatio.from("eyepiece", scopeMode: "scope") == .eyepieceSquare && AspectRatio.from(nil, scopeMode: "noScope") == .fourThree)
check("stored per mode: Auto not in Scope, 4:3 not in No scope, 4:3 chosen in Scope is stored",
      AspectRatio.auto.storedValue(scopeMode: "scope") == nil && AspectRatio.fourThree.storedValue(scopeMode: "noScope") == nil
      && AspectRatio.fourThree.storedValue(scopeMode: "scope") == "4:3")
check("Auto offered first in Scope only; in No scope it is 4:3", AspectRatio.offered(scopeMode: "scope").first == .auto
      && !AspectRatio.offered(scopeMode: "noScope").contains(.auto) && AspectRatio.usable(.auto, scopeMode: "noScope") == .fourThree)

print(failures == 0 ? "PhoneHoldCheck: all passed" : "PhoneHoldCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
