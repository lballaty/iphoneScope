//
// File: Tools/Metering/MeteringCheck/main.swift
// Description: Checks build 13's exposure tools on a Mac (Design/Metering.md, Design/Bracketing.md,
//              Design/Zebras-And-Blinkies.md): the metering areas (whole, centre-weighted, spot, inside the eyepiece
//              circle) and their correction on synthetic pictures, the point-of-interest turn, Protect highlights' loop
//              (steps, settle time, hysteresis, back-off after an undone step, floor), MeteringWatch's parts per mode; the
//              bracket plans (order, steps, auto and manual, the camera's limits, requests split at the camera's maximum,
//              texts); the zebra levels (thresholds, stripes and solid, blown share unchanged by the level) on a real
//              Core Image analysis; Review's blinking mask on a drawn picture; the setup record's bracket caption and
//              fields; and a source scan that the app uses AVCapturePhotoBracketSettings within the camera's maximum,
//              runs the blown measure for Protect highlights, refuses the new commands while mounting, and no longer
//              makes the grey copy on every frame in No scope. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/MeteringCheck Tools/Metering/MeteringCheck/main.swift DigiScope/Metering.swift
//                     DigiScope/Bracketing.swift DigiScope/EyepieceRing.swift DigiScope/ExposureAnalysis.swift
//                     DigiScope/LiveLuma.swift DigiScope/Review/BlownBlink.swift DigiScope/SetupRecord.swift (and its
//                     sources, see Tools/run-mac-checks.sh)
//              Run: /tmp/MeteringCheck DigiScope   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30
//

import CoreGraphics
import CoreImage
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: Double, _ b: Double, _ t: Double = 0.01) -> Bool { abs(a - b) <= t }

// MARK: Synthetic grey pictures (120 × 160, upright)

let W = 120, H = 160
func picture(_ value: (Double, Double) -> UInt8) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: W * H)
    for y in 0..<H { for x in 0..<W { p[y * W + x] = value((Double(x) + 0.5) / Double(W), (Double(y) + 0.5) / Double(H)) } }
    return p
}
/// Distance from the picture's centre in units of its height.
func dist(_ x: Double, _ y: Double, cx: Double = 0.5, cy: Double = 0.5) -> Double {
    hypot((x - cx) * Double(W) / Double(H), y - cy)
}

// MARK: Metering areas

check("centre-weighted: two thirds of the weight in the middle 60 %", near(Metering.gaussianShare(within: 0.6), 0.675, 0.001),
      "\(Metering.gaussianShare(within: 0.6))")
let flat = picture { _, _ in 100 }
for mode in MeteringMode.allCases {
    let r = Metering.measure(mode, luma: flat, width: W, height: H, circle: nil)!
    check("flat picture: \(mode.rawValue) reads the frame (no correction)", near(r.areaMean, 100) && near(Metering.correction(r), 0, 1e-9),
          "\(r)")
}
// A bright subject in the middle of a dark scene (a lit bird against shade): centre and spot see it, the frame does not.
let brightMiddle = picture { x, y in dist(x, y) < 0.15 ? 220 : 40 }
let wholeBM = Metering.measure(.whole, luma: brightMiddle, width: W, height: H, circle: nil)!
let centreBM = Metering.measure(.centre, luma: brightMiddle, width: W, height: H, circle: nil)!
let spotBM = Metering.measure(.spot, luma: brightMiddle, width: W, height: H, circle: nil)!
check("bright middle: whole = frame mean", near(wholeBM.areaMean, wholeBM.frameMean, 0.001), "\(wholeBM)")
check("bright middle: centre-weighted brighter than the frame, so it darkens", centreBM.areaMean > wholeBM.frameMean + 30
      && Metering.correction(centreBM) < -0.5, "\(centreBM) correction \(Metering.correction(centreBM))")
check("bright middle: spot reads the subject (220)", near(spotBM.areaMean, 220, 0.5), "\(spotBM)")
check("spot covers about 2.7 % of the picture", near(Double(spotBM.counted) / Double(W * H), Double.pi * 0.08 * 0.08 * Double(H) / Double(W), 0.003),
      "\(spotBM.counted) px")
// A dark subject in a bright surround: centre brightens, capped at +2 EV.
let darkMiddle = picture { x, y in dist(x, y) < 0.3 ? 4 : 250 }
let centreDM = Metering.measure(.centre, luma: darkMiddle, width: W, height: H, circle: nil)!
check("dark middle: centre-weighted brightens, at most +2 EV", Metering.correction(centreDM) == Metering.maxCorrection,
      "\(Metering.correction(centreDM))")
check("correction floor is -3 EV", Metering.correction(Metering.Reading(frameMean: 2, areaMean: 250, counted: 1)) == -3)
check("correction is 0 for a black area or frame", Metering.correction(Metering.Reading(frameMean: 0.5, areaMean: 100, counted: 1)) == 0
      && Metering.correction(Metering.Reading(frameMean: 100, areaMean: 0.5, counted: 1)) == 0)
// Spot off-centre (a tap at the top left).
let patch = picture { x, y in dist(x, y, cx: 0.25, cy: 0.25) < 0.1 ? 200 : 60 }
let spotTL = Metering.measure(.spot, luma: patch, width: W, height: H, circle: nil, spot: (0.25, 0.25))!
let spotC = Metering.measure(.spot, luma: patch, width: W, height: H, circle: nil, spot: (0.5, 0.5))!
check("spot at the tap point reads the patch there", near(spotTL.areaMean, 200, 0.5) && near(spotC.areaMean, 60, 0.5),
      "\(spotTL.areaMean) / \(spotC.areaMean)")
// Scope: the eyepiece circle, black outside. Whole and centre measure inside it only (the ring metering).
let circle = Metering.Circle(centreX: 0.5, centreY: 0.5, radius: 0.35)
let scope = picture { x, y in dist(x, y) < 0.35 ? 120 : 3 }
let wholeS = Metering.measure(.whole, luma: scope, width: W, height: H, circle: circle)!
let centreS = Metering.measure(.centre, luma: scope, width: W, height: H, circle: circle)!
let highS = Metering.measure(.highlights, luma: scope, width: W, height: H, circle: circle)!
check("Scope: whole picture is the image inside the circle (120), not the black edge", near(wholeS.areaMean, 120, 0.5)
      && wholeS.frameMean < 80, "\(wholeS)")
check("Scope: whole picture's correction equals the ring metering's", near(Metering.correction(wholeS),
      EyepieceRing.meteringCorrection(insideMean: wholeS.areaMean, frameMean: wholeS.frameMean), 0.001))
check("Scope: centre-weighted inside the circle only", near(centreS.areaMean, 120, 0.5), "\(centreS)")
check("Scope: protect highlights' base is the whole picture's", near(highS.areaMean, wholeS.areaMean, 0.001))
// The point-of-interest turn (the inverse of LiveLuma's upright turn).
let tl = Metering.devicePoint(uprightX: 0, uprightY: 0)
let back = Metering.uprightPoint(deviceX: 0.3, deviceY: 0.8)
let again = Metering.devicePoint(uprightX: back.x, uprightY: back.y)
check("upright top left is the sensor's bottom left (0,1)", tl.x == 0 && tl.y == 1, "\(tl)")
check("upright and device points are inverse", near(again.x, 0.3, 1e-9) && near(again.y, 0.8, 1e-9))
check("centre stays centre", Metering.devicePoint(uprightX: 0.5, uprightY: 0.5) == (0.5, 0.5))
check("unknown stored metering reads as Whole picture; Whole is not stored",
      MeteringMode.from("matrix") == .whole && MeteringMode.from(nil) == .whole && MeteringMode.whole.storedValue == nil
      && MeteringMode.from("spot") == .spot)

// MARK: Protect highlights' loop

var g = HighlightGuard()
var steps: [(Double, HighlightGuard.Step)] = []
for i in 0..<30 {
    let t = Double(i) * 0.5
    let s = g.next(blown: 0.02, now: t)
    if s != .none { steps.append((t, s)) }
}
check("over 0.5 % blown: one step down a second, from the first reading", steps.prefix(3).map(\.0) == [0, 1, 2]
      && steps.allSatisfy { $0.1 == .down }, "\(steps)")
check("steps stop at -3 EV (9 steps)", near(g.bias, -3, 1e-9) && steps.count == 9, "bias \(g.bias), \(steps.count) steps")
var h = HighlightGuard()
_ = h.next(blown: 0.02, now: 0)          // -1/3
_ = h.next(blown: 0.02, now: 1)          // -2/3
check("between 0.1 % and 0.5 %: held", h.next(blown: 0.003, now: 2) == .none && h.next(blown: 0.003, now: 10) == .none
      && near(h.bias, -2.0 / 3, 1e-9))
var t0 = 20.0
var upAt: Double?
for i in 0..<20 {
    let t = t0 + Double(i) * 0.5
    if h.next(blown: 0.0, now: t) == .up { upAt = t; break }
}
check("under 0.1 % for 3 s: one step up", upAt == t0 + 3, "\(String(describing: upAt))")
// The step up overexposes again within 2 s: next time it waits twice as long.
let undo = h.next(blown: 0.02, now: upAt! + 1)
check("a step up undone within 2 s doubles the wait (6 s)", undo == .down && near(h.raiseAfter, 6, 1e-9), "\(undo) \(h.raiseAfter)")
t0 = upAt! + 2
upAt = nil
for i in 0..<40 {
    let t = t0 + Double(i) * 0.5
    if h.next(blown: 0.0, now: t) == .up { upAt = t; break }
}
check("then it waits 6 s under 0.1 % before stepping up", upAt == t0 + 6, "\(String(describing: upAt)) from \(t0)")
var full = HighlightGuard()
for i in 0..<12 { _ = full.next(blown: 0.9, now: Double(i)); _ = full.next(blown: 0.9, now: Double(i) + 0.9) }
check("the wait never exceeds 24 s", full.raiseAfter <= HighlightGuard.maxRaiseAfter)

// MARK: MeteringWatch: the parts per mode

var w = MeteringWatch()
var out = w.update(ringBias: -1.2, area: nil, blown: nil, autoExposure: true, now: 0)
check("Whole picture: the ring correction", out.biasChanged && near(w.bias, -1.2, 1e-9) && out.lines.first?.contains("[METERING]") == true,
      "\(w.bias) \(out.lines)")
out = w.update(ringBias: -1.3, area: nil, blown: nil, autoExposure: true, now: 0.5)
check("changes under 0.15 EV are not sent", !out.biasChanged && near(w.bias, -1.2, 1e-9))
w.setMode(.spot)
out = w.update(ringBias: -1.3, area: Metering.Reading(frameMean: 80, areaMean: 200, counted: 100), blown: nil, autoExposure: true, now: 1)
check("Spot: no app correction (the camera meters the point), the spot logged", out.biasChanged && w.bias == 0
      && out.lines.contains { $0.contains("spot 200 of 255") }, "\(out.lines)")
w.setMode(.centre)
_ = w.update(ringBias: -1.3, area: Metering.Reading(frameMean: 100, areaMean: 200, counted: 100), blown: nil, autoExposure: true, now: 2)
check("Centre-weighted: the area correction (-1 EV), not the ring's", near(w.bias, -1, 1e-9), "\(w.bias)")
_ = w.update(ringBias: -1.3, area: nil, blown: nil, autoExposure: false, now: 3)
check("manual or locked exposure: no correction", w.bias == 0)
w.setMode(.highlights)
_ = w.update(ringBias: -0.5, area: nil, blown: 0.03, autoExposure: true, now: 4)
check("Protect highlights: ring correction plus its first step", near(w.bias, -0.5 - 1.0 / 3, 0.001), "\(w.bias)")
check("Protect highlights never below -3 EV", MeteringWatch.wanted(mode: .highlights, ringBias: -2, areaCorrection: 0, guardBias: -3) == -3)
w.setMode(.whole)
check("another mode resets the loop", w.guardian.bias == 0)

// MARK: Bracketing

check("3 photos, 1 EV: 0, -1, +1", BracketSettings(shots: 3, stepThirds: 3).offsets == [0, -1, 1])
let fiveThird = BracketSettings(shots: 5, stepThirds: 1).offsets
check("5 photos, 1/3 EV: 0, -1/3, +1/3, -2/3, +2/3", fiveThird.count == 5 && near(fiveThird[3], -2.0 / 3, 1e-9) && near(fiveThird[4], 2.0 / 3, 1e-9))
check("5 photos, 2 EV: 0, -2, +2, -4, +4", BracketSettings(shots: 5, stepThirds: 6).offsets == [0, -2, 2, -4, 4])
check("off: one photo", BracketSettings.off.offsets == [0] && !BracketSettings.off.isOn)
check("unknown values read as the nearest offered", BracketSettings(shots: 7, stepThirds: 4).clamped == BracketSettings(shots: 5, stepThirds: 3)
      && BracketSettings(shots: 4, stepThirds: 9).clamped == BracketSettings(shots: 3, stepThirds: 6)
      && BracketSettings(shots: 1, stepThirds: 2).clamped.shots == 0)
let auto = Bracketing.autoPlan(BracketSettings(shots: 5, stepThirds: 6), currentBias: 0.5, minBias: -8, maxBias: 4)
check("auto: biases around the current one", auto.map { $0.targetBias! } == [0.5, -1.5, 2.5, -3.5, 4], "\(auto.map(\.targetBias))")
check("auto: a bias past the camera's range is limited and said so", auto[4].limited && !auto[3].limited)
check("auto: order and indexes as taken", auto.map(\.index) == [1, 2, 3, 4, 5] && auto.map(\.offsetEV) == [0, -2, 2, -4, 4])
let manual = Bracketing.manualPlan(BracketSettings(shots: 3, stepThirds: 3), duration: 1.0 / 500, iso: 100,
                                   minDuration: 1.0 / 8000, maxDuration: 1.0 / 400, minISO: 32, maxISO: 3200)
check("manual: shutter halved for -1", near(manual[1].duration!, 1.0 / 1000, 1e-9) && manual[1].iso == 100, "\(manual[1])")
check("manual: shutter at its limit, ISO makes up the rest (+1 EV)", near(manual[2].duration!, 1.0 / 400, 1e-9)
      && near(manual[2].iso!, 160, 0.01) && !manual[2].limited, "\(manual[2])")
let stuck = Bracketing.manualPlan(BracketSettings(shots: 3, stepThirds: 6), duration: 1.0 / 400, iso: 3200,
                                  minDuration: 1.0 / 8000, maxDuration: 1.0 / 400, minISO: 32, maxISO: 3200)
check("manual: both at their limits is limited", stuck[2].limited && !stuck[1].limited, "\(stuck)")
let five = Bracketing.autoPlan(BracketSettings(shots: 5, stepThirds: 3), currentBias: 0, minBias: -8, maxBias: 8)
check("5 photos at a camera maximum of 3: requests of 3 and 2", Bracketing.requests(five, maxPerRequest: 3)?.map(\.count) == [3, 2])
check("a camera maximum of 5: one request", Bracketing.requests(five, maxPerRequest: 5)?.map(\.count) == [5])
check("a camera that takes no bracket: none (one photo instead)", Bracketing.requests(five, maxPerRequest: 0) == nil)
// The device run in a dark room (iPhone 12, 2026-12-30): metered 1/15 s ISO 5000, +1 EV got 1/15 s ISO 6400 at the
// camera's end of auto exposure; that photo is limited (direction only), not a failure.
let darkRange = Bracketing.Range(minSeconds: 1.0 / 8000, maxSeconds: 1.0 / 15, minISO: 32, maxISO: 6400)
check("a photo at the camera's longest auto shutter and highest ISO is at its limit",
      darkRange.atLimit(seconds: 1.0 / 15, iso: 6400, towards: 1) && !darkRange.atLimit(seconds: 1.0 / 15, iso: 2500, towards: 1)
      && !darkRange.atLimit(seconds: 1.0 / 15, iso: 6400, towards: -1))
let darkRun = [Bracketing.Delivered(offsetEV: 0, seconds: 1.0 / 15, iso: 5000, exifBias: -0.48, limited: false),
               Bracketing.Delivered(offsetEV: -1, seconds: 1.0 / 15, iso: 2500, exifBias: -1.48, limited: false),
               Bracketing.Delivered(offsetEV: 1, seconds: 1.0 / 15, iso: 6400, exifBias: -0.25,
                                    limited: darkRange.atLimit(seconds: 1.0 / 15, iso: 6400, towards: 1))]
check("dark-room bracket: as asked once the limited photo is judged on direction", Bracketing.checkDelivered(darkRun) == nil,
      Bracketing.checkDelivered(darkRun) ?? "")
var unlimited = darkRun
unlimited[2].limited = false
check("the same without the limit is not as asked (+0.36 of +1)", Bracketing.checkDelivered(unlimited) != nil)
check("EV texts", Bracketing.evText(0) == "0" && Bracketing.evText(1) == "+1" && Bracketing.evText(-1) == "-1"
      && Bracketing.evText(-2.0 / 3) == "-0.7" && Bracketing.evText(1.0 / 3) == "+0.3" && Bracketing.evText(-4) == "-4",
      [0, 1, -1, -2.0 / 3, 1.0 / 3, -4].map(Bracketing.evText).joined(separator: " "))
check("step texts", BracketSettings.stepText(1) == "⅓ EV" && BracketSettings.stepText(2) == "⅔ EV" && BracketSettings.stepText(3) == "1 EV"
      && BracketSettings.stepText(6) == "2 EV")
check("summary", BracketSettings(shots: 3, stepThirds: 3).summary == "3 photos, 1 EV steps (0, -1, +1)" && BracketSettings.off.summary == "off",
      BracketSettings(shots: 3, stepThirds: 3).summary)
check("bracket ids are B + 8 hex digits and differ", Bracketing.newId().count == 9 && Bracketing.newId().hasPrefix("B")
      && Bracketing.newId() != Bracketing.newId())
check("photo line carries its code", Bracketing.shotLine(id: "B12345678", auto[1], of: 5).hasSuffix("[BRACKET]")
      && Bracketing.shotLine(id: "B12345678", auto[1], of: 5).contains("photo 2 of 5 at -2 EV"))

// MARK: Zebra levels

check("zebra thresholds 90/95/98/100 %", [90, 95, 98, 100].map(ZebraLevel.threshold) == [230, 242, 250, 255])
check("98 % is the blown marking up to build 12, and the default", ZebraLevel.threshold(ZebraLevel.standard) == 250
      && ZebraLevel.from(42) == 98 && ZebraLevel.from(90) == 90)
check("solid from blown up, stripes between the level and blown", ZebraLevel.mark(252, level: 90, x: 0, y: 0) == 2
      && ZebraLevel.mark(240, level: 90, x: 0, y: 0) == 1 && ZebraLevel.mark(240, level: 90, x: 3, y: 0) == 0
      && ZebraLevel.mark(229, level: 90, x: 0, y: 0) == 0 && ZebraLevel.mark(252, level: 100, x: 0, y: 0) == 0
      && ZebraLevel.mark(255, level: 100, x: 0, y: 0) == 2)
// A horizontal ramp 0…255 through Core Image's analysis.
let rampW = 256, rampH = 64
var ramp = [UInt8](repeating: 255, count: rampW * rampH * 4)
for y in 0..<rampH { for x in 0..<rampW { let i = (y * rampW + x) * 4; ramp[i] = UInt8(x); ramp[i + 1] = UInt8(x); ramp[i + 2] = UInt8(x) } }
let rampImage = CIImage(bitmapData: Data(ramp), bytesPerRow: rampW * 4, size: CGSize(width: rampW, height: rampH), format: .RGBA8,
                        colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
let ctx = CIContext()
let a90 = ExposureAnalysis.analyze(rampImage, context: ctx, width: 256, level: 90)!
let a98 = ExposureAnalysis.analyze(rampImage, context: ctx, width: 256, level: 98)!
let a100 = ExposureAnalysis.analyze(rampImage, context: ctx, width: 256, level: 100)!
check("blown share is the same at every level", a90.clippedFraction == a98.clippedFraction && a98.clippedFraction == a100.clippedFraction
      && near(Double(a98.clippedFraction), 6.0 / 256, 0.01), "\(a90.clippedFraction) \(a98.clippedFraction) \(a100.clippedFraction)")
check("a lower level marks more", a90.zebraFraction > a98.zebraFraction && a98.zebraFraction > a100.zebraFraction
      && near(Double(a90.zebraFraction), 26.0 / 256, 0.01), "\(a90.zebraFraction) \(a98.zebraFraction) \(a100.zebraFraction)")
check("masks drawn when something is marked", a90.clipMask != nil && a98.clipMask != nil)

// MARK: Review's blinking mask

func drawn(_ left: UInt8, _ right: UInt8, width: Int = 1000, height: Int = 750) -> CGImage {
    var px = [UInt8](repeating: 255, count: width * height * 4)
    for y in 0..<height { for x in 0..<width { let v = x < width / 2 ? left : right; let i = (y * width + x) * 4; px[i] = v; px[i + 1] = v; px[i + 2] = v } }
    let provider = CGDataProvider(data: Data(px) as CFData)!
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}
let halfWhite = BlownBlink.mask(drawn(255, 120), level: 98)
check("blinking: half a white photo marked (50 %), mask at most 480 px wide", near(halfWhite.share, 0.5, 0.01)
      && halfWhite.mask?.width == 480 && halfWhite.mask?.height == 360, "\(halfWhite.share) \(String(describing: halfWhite.mask?.width))")
let nearWhite = drawn(236, 100)
check("blinking: 236 marked at 90 %, not at 98 %", near(BlownBlink.mask(nearWhite, level: 90).share, 0.5, 0.01)
      && BlownBlink.mask(nearWhite, level: 98).share == 0 && BlownBlink.mask(nearWhite, level: 98).mask == nil)
check("blinking: on half a second, off half a second", BlownBlink.shown(at: 0.1) && !BlownBlink.shown(at: 0.6) && BlownBlink.shown(at: 1.2))

// MARK: Setup record

var rec = SetupRecord()
rec.mode = .bracket
rec.bracketId = "B0123ABCD"; rec.bracketIndex = 2; rec.bracketCount = 3; rec.bracketEV = -1
rec.metering = "Protect highlights"; rec.meteringCorrectionEV = -1.33
rec.exposureSeconds = 1.0 / 250; rec.iso = 100
check("caption: Bracket 2 of 3, -1 EV", rec.caption.contains("Bracket 2 of 3, -1 EV"), rec.caption)
rec.bracketEV = -2.0 / 3
check("caption: fractional EV", rec.caption.contains("Bracket 2 of 3, -0.7 EV"), rec.caption)
rec.bracketEV = 0
check("caption: the metered photo is 0 EV", rec.caption.contains("Bracket 2 of 3, 0 EV"), rec.caption)
let fields = Dictionary(rec.fields, uniquingKeysWith: { a, _ in a })
check("record fields", fields["mode"] == "Bracket" && fields["bracketId"] == "B0123ABCD" && fields["bracketIndex"] == "2"
      && fields["bracketCount"] == "3" && fields["bracketEV"] == "0" && fields["metering"] == "Protect highlights"
      && fields["meteringCorrectionEV"] == "-1.33", "\(fields)")

// MARK: Source scan

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
func source(_ name: String) -> String { (try? String(contentsOfFile: "\(root)/\(name)", encoding: .utf8)) ?? "" }
let camera = source("CameraModel.swift")
check("bracket taken with AVCapturePhotoBracketSettings and auto/manual bracket settings",
      camera.contains("AVCapturePhotoBracketSettings(") && camera.contains("AVCaptureAutoExposureBracketedStillImageSettings.autoExposureSettings")
      && camera.contains("AVCaptureManualExposureBracketedStillImageSettings.manualExposureSettings"))
check("bracket requests respect maxBracketedCapturePhotoCount", camera.contains("maxBracketedCapturePhotoCount")
      && camera.contains("Bracketing.requests(shots, maxPerRequest: maxCount)"))
check("bracket photos ask for speed priority (iOS rule for brackets)", camera.contains("settings.photoQualityPrioritization = .speed"))
check("Single with the bracket on takes the bracket", camera.contains("case .single where bracket.isOn:"))
check("Protect highlights runs the blown measure even with the warnings off", camera.contains("(analysisEnabled || frameMetering.needsBlownShare)"))
check("No scope: the grey copy is not made on every frame (ring time noted in both modes)", camera.contains("if wantRing { lastRingCheck = now }"))
check("the app's metering correction goes into the exposure bias", camera.contains("let total = bias + meterBias"))
let mounting = source("MountingMode.swift")
check("setMetering and setBracket refused while mounting", mounting.contains("\"setMetering\", \"setBracket\""))
let panel = source("ControlPanel.swift")
check("Expo tab has the metering menu, Shoot More… the bracket rows", panel.contains("meteringMenu(MeteringMode.from(raw))")
      && panel.contains("bracketRows(b)"))
check("Review's photo view blinks blown areas", source("Review/ReviewPhotoView.swift").contains("BlownBlink.mask("))
check("metering and the bracket are saved per mode", source("SavedCameraSettings.swift").contains("var metering: String?")
      && camera.contains("s.metering = metering.storedValue"))

print(failures == 0 ? "MeteringCheck: all passed" : "MeteringCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
