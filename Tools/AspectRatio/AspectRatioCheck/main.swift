//
// File: Tools/AspectRatio/AspectRatioCheck/main.swift
// Description: Checks the photo aspect ratio rules (DigiScope/AspectRatio.swift, Design/Aspect-Ratio.md) on a Mac:
//              the centred crop of each ratio in the 3:4 portrait live picture (what the mask dims); the photo crop in
//              pixels for upright, upside-down and sideways photos (centred crops the same rows either way; exact on a
//              photo that is not 4:3); Eyepiece square around an off-centre circle, made smaller when larger than the
//              picture, moved inside at an edge, the frame centre without a circle, mapped into sideways photos; squares
//              square in pixels; Eyepiece square offered only in Scope and used as 1:1 in No scope; unknown values read
//              as 4:3; 4:3 not stored; the remote's rectangle checked; the log lines carry their codes; and a source scan
//              that the app crops at save time only (no session preset or format change for the ratio), keeps RAW whole
//              and feeds the timelapse the uncropped picture. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/AspectRatioCheck Tools/AspectRatio/AspectRatioCheck/main.swift DigiScope/AspectRatio.swift
//              Run: /tmp/AspectRatioCheck DigiScope   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): Auto (Scope's default, offered first in Scope only), stored per mode;
//              live-frame photos now keep the hold (their crop is not forced upright). Auto's rules: PhoneHoldCheck.
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: Double, _ b: Double, _ t: Double = 0.0005) -> Bool { abs(a - b) <= t }
func text(_ c: AspectCrop) -> String { String(format: "%.4f,%.4f %.4fx%.4f %@%@", c.x, c.y, c.width, c.height, c.source, c.clamped ? " clamped" : "") }
func text(_ r: (x: Int, y: Int, width: Int, height: Int)) -> String { AspectCrop.rectText(r) }

let portrait = 0.75   // the live picture: 3 wide per 4 high

// MARK: Centred crops in the live picture (the mask)
let c43 = AspectCrop.centred(.fourThree, frameAspect: portrait)
check("4:3 is the whole picture", c43.isWhole && near(c43.x, 0) && near(c43.y, 0), text(c43))
let c32 = AspectCrop.centred(.threeTwo, frameAspect: portrait)
check("3:2 keeps the full height, 8/9 of the width, centred", near(c32.height, 1) && near(c32.width, 8.0 / 9) && near(c32.x, 1.0 / 18), text(c32))
let c169 = AspectCrop.centred(.sixteenNine, frameAspect: portrait)
check("16:9 keeps the full height, 3/4 of the width, centred", near(c169.height, 1) && near(c169.width, 0.75) && near(c169.x, 0.125), text(c169))
let c11 = AspectCrop.centred(.square, frameAspect: portrait)
check("1:1 keeps the full width, 3/4 of the height, centred", near(c11.width, 1) && near(c11.height, 0.75) && near(c11.y, 0.125), text(c11))
check("no centred crop is whole except 4:3", !c32.isWhole && !c169.isWhole && !c11.isWhole)

// MARK: Photo pixels
func rect(_ ratio: AspectRatio, _ w: Int, _ h: Int, angle: Double = 90) -> (x: Int, y: Int, width: Int, height: Int) {
    var c = AspectCrop.centred(ratio, frameAspect: portrait)
    c.captureAngle = angle
    return c.photoRect(width: w, height: h)
}
let p169 = rect(.sixteenNine, 3024, 4032)
check("16:9 on an upright 3024x4032 photo: 2268x4032 at 378,0", text(p169) == "378,0,2268,4032", text(p169))
let l169a = rect(.sixteenNine, 4032, 3024, angle: 0), l169b = rect(.sixteenNine, 4032, 3024, angle: 180)
check("16:9 held sideways: 4032x2268 at 0,378 (both ways round)", text(l169a) == "0,378,4032,2268" && text(l169b) == text(l169a), "\(text(l169a)) / \(text(l169b))")
check("16:9 crops the same sensor rows upright and sideways", p169.width == l169a.height && p169.height == l169a.width)
let p32 = rect(.threeTwo, 3024, 4032)
check("3:2 upright: 2688x4032 at 168,0", text(p32) == "168,0,2688,4032", text(p32))
let p11 = rect(.square, 3024, 4032), l11 = rect(.square, 4032, 3024, angle: 0)
check("1:1 upright: 3024x3024 at 0,504", text(p11) == "0,504,3024,3024", text(p11))
check("1:1 sideways: 3024x3024 at 504,0", text(l11) == "504,0,3024,3024", text(l11))
let p43 = rect(.fourThree, 3024, 4032)
check("4:3 leaves the photo whole", text(p43) == "0,0,3024,4032", text(p43))
let wide = rect(.threeTwo, 1920, 1080, angle: 0)
check("a photo that is not 4:3 still gets the ratio asked (3:2 of 1920x1080: 1620x1080)", text(wide) == "150,0,1620,1080", text(wide))
let tiny = rect(.sixteenNine, 0, 0)
check("an empty photo gives no crop and no crash", tiny.width == 0 && tiny.height == 0, text(tiny))

// MARK: Eyepiece square
// A circle right of centre and a little low, radius 0.3 of the height: square 0.6 high, 0.8 of the width.
let e = AspectCrop.eyepiece(centreX: 0.55, centreY: 0.52, radius: 0.3, frameAspect: portrait)
check("eyepiece square around the circle, sized to its diameter", e.source == "ring" && !e.clamped && near(e.height, 0.6) && near(e.width, 0.8)
      && near(e.x + e.width / 2, 0.55) && near(e.y + e.height / 2, 0.52), text(e))
let eBig = AspectCrop.eyepiece(centreX: 0.5, centreY: 0.5, radius: 0.6, frameAspect: portrait)
check("a circle larger than the picture: the largest square, marked clamped", eBig.clamped && near(eBig.width, 1) && near(eBig.height, 0.75), text(eBig))
let eEdge = AspectCrop.eyepiece(centreX: 0.9, centreY: 0.1, radius: 0.25, frameAspect: portrait)
check("a circle near the corner: the square moved inside, marked clamped", eEdge.clamped && near(eEdge.x + eEdge.width, 1) && near(eEdge.y, 0)
      && near(eEdge.height, 0.5), text(eEdge))
let eNone = AspectCrop.eyepiece(centreX: nil, centreY: nil, radius: nil, frameAspect: portrait)
check("no circle: the largest square at the centre, source centre", eNone.source == "centre" && eNone.ratio == .eyepieceSquare
      && near(eNone.width, 1) && near(eNone.height, 0.75) && near(eNone.y, 0.125), text(eNone))
let eNaN = AspectCrop.eyepiece(centreX: .nan, centreY: 0.5, radius: 0.3, frameAspect: portrait)
check("an unreadable circle counts as none", eNaN.source == "centre", text(eNaN))
let ePlan = AspectCrop.plan(.eyepieceSquare, frameAspect: portrait, ringCentreX: 0.55, ringCentreY: 0.52, ringRadius: 0.3)
check("plan(Eyepiece square) uses the circle", ePlan == e, text(ePlan))
let rPlan = AspectCrop.plan(.sixteenNine, frameAspect: portrait, ringCentreX: 0.55, ringCentreY: 0.52, ringRadius: 0.3)
check("plan(16:9) ignores the circle", rPlan == c169, text(rPlan))

var ep = e
let up = ep.photoRect(width: 3024, height: 4032)
check("eyepiece square in an upright photo: square pixels at the circle (2419 px side, centre 1663,2097)",
      up.width == up.height && abs(up.width - 2419) <= 1 && abs(up.x + up.width / 2 - 1663) <= 2 && abs(up.y + up.height / 2 - 2097) <= 2, text(up))
ep.captureAngle = 270
let down = ep.photoRect(width: 3024, height: 4032)
check("held upside down: the square turned round (centre 1361,1935)", down.width == up.width
      && abs(down.x + down.width / 2 - 1361) <= 2 && abs(down.y + down.height / 2 - 1935) <= 2, text(down))
ep.captureAngle = 0
let side0 = ep.photoRect(width: 4032, height: 3024)
// Angle 0: photo x = live y, photo y = 1 - live x  ->  centre 0.52 * 4032, 0.45 * 3024
check("held sideways (angle 0): the circle's place turned with the photo (centre 2097,1361)", side0.width == side0.height
      && abs(side0.x + side0.width / 2 - 2097) <= 2 && abs(side0.y + side0.height / 2 - 1361) <= 2, text(side0))
ep.captureAngle = 180
let side180 = ep.photoRect(width: 4032, height: 3024)
check("held sideways (angle 180): the other way round (centre 1935,1663)", side180.width == side180.height
      && abs(side180.x + side180.width / 2 - 1935) <= 2 && abs(side180.y + side180.height / 2 - 1663) <= 2, text(side180))
var edgePhoto = eEdge
let ed = edgePhoto.photoRect(width: 3024, height: 4032)
check("the moved square stays inside the photo", ed.x >= 0 && ed.y >= 0 && ed.x + ed.width <= 3024 && ed.y + ed.height <= 4032, text(ed))
edgePhoto.captureAngle = 0
let ed0 = edgePhoto.photoRect(width: 4032, height: 3024)
check("and inside a sideways photo", ed0.x >= 0 && ed0.y >= 0 && ed0.x + ed0.width <= 4032 && ed0.y + ed0.height <= 3024, text(ed0))
// Build 13 (Design/Phone-Hold.md): photos made from the live picture are saved at the phone's hold, so their crop keeps
// the capture angle like any photo (the old forLiveFrames forced 90).

// MARK: Choices, storing, the remote
check("Scope offers all six, Auto first", AspectRatio.offered(scopeMode: "scope") == [.auto, .fourThree, .threeTwo, .sixteenNine, .square, .eyepieceSquare]
      && Set(AspectRatio.offered(scopeMode: "scope")) == Set(AspectRatio.allCases))
check("an older camera (no mode) is Scope", AspectRatio.offered(scopeMode: nil).contains(.eyepieceSquare))
check("No scope offers no Eyepiece square", !AspectRatio.offered(scopeMode: "noScope").contains(.eyepieceSquare)
      && AspectRatio.offered(scopeMode: "noScope").count == 4)
check("Eyepiece square in No scope is used as 1:1", AspectRatio.usable(.eyepieceSquare, scopeMode: "noScope") == .square)
check("Eyepiece square in Scope stays", AspectRatio.usable(.eyepieceSquare, scopeMode: "scope") == .eyepieceSquare)
check("16:9 usable in both", AspectRatio.usable(.sixteenNine, scopeMode: "noScope") == .sixteenNine)
check("unknown or missing value reads as 4:3", AspectRatio.from("21:9") == .fourThree && AspectRatio.from(nil) == .fourThree)
check("raw values shared with Android", AspectRatio.allCases.map(\.rawValue) == ["4:3", "3:2", "16:9", "1:1", "eyepiece", "auto"])
check("the mode's default is not stored (older saves compare equal); others are",
      AspectRatio.fourThree.storedValue(scopeMode: "noScope") == nil && AspectRatio.auto.storedValue(scopeMode: "scope") == nil
      && AspectRatio.square.storedValue(scopeMode: "noScope") == "1:1" && AspectRatio.fourThree.storedValue(scopeMode: "scope") == "4:3")
check("record names", AspectRatio.eyepieceSquare.recordName == "Eyepiece square" && AspectRatio.threeTwo.recordName == "3:2"
      && AspectRatio.auto.recordName == "Auto")
check("the rectangle sent is rounded to 4 decimals", c32.sent == [0.0556, 0, 0.8889, 1], "\(c32.sent)")
check("a sent rectangle reads back", AspectCrop.received(c32.sent) != nil)
check("bad rectangles are refused", AspectCrop.received(nil) == nil && AspectCrop.received([0, 0, 1]) == nil
      && AspectCrop.received([0.5, 0, 0.8, 1]) == nil && AspectCrop.received([0, 0, 0, 1]) == nil && AspectCrop.received([.nan, 0, 1, 1]) == nil)
check("crop survives JSON (sent inside camera state)", (try? JSONDecoder().decode(AspectCrop.self, from: JSONEncoder().encode(e))) == e)

// MARK: Log lines
let changeLine = AspectRatioLog.changed(from: .fourThree, to: .sixteenNine, source: "remote")
check("change line", changeLine == "aspect ratio: 4:3 -> 16:9 (asked by remote) [ASPECT_RATIO]", changeLine)
let subLine = AspectRatioLog.substituted(.eyepieceSquare, used: .square, scopeMode: "noScope", source: "configuration")
check("substitution line names the mode", subLine.contains("not offered in No scope, 1:1 used") && subLine.hasSuffix("[ASPECT_RATIO]"), subLine)
let cropLine = AspectRatioLog.cropped(c169, photoWidth: 3024, photoHeight: 4032, rect: p169)
check("crop line", cropLine == "aspect ratio: photo cropped 16:9, 3024x4032 -> 2268x4032 at 378,0 (centred, hold 90°) [ASPECT_CROP]", cropLine)
let ringLine = AspectRatioLog.cropped(eEdge, photoWidth: 3024, photoHeight: 4032, rect: ed, ring: "centre 0.90,0.10 r 0.25")
check("eyepiece crop line says the circle was used and clamped", ringLine.contains("around the eyepiece circle centre 0.90,0.10 r 0.25, clamped to the frame"), ringLine)
let noneLine = AspectRatioLog.cropped(eNone, photoWidth: 3024, photoHeight: 4032, rect: (0, 504, 3024, 3024))
check("eyepiece crop line says when no circle was seen", noneLine.contains("no eyepiece circle seen, frame centre"), noneLine)
check("failure line keeps the photo", AspectRatioLog.failed(c11, reason: "no image").contains("saved whole: no image [ASPECT_CROP]"))

// MARK: Source scan (the app's files, folder given as the first argument)
if CommandLine.arguments.count > 1 {
    let dir = CommandLine.arguments[1]
    func read(_ name: String) -> String { (try? String(contentsOfFile: "\(dir)/\(name)", encoding: .utf8)) ?? "" }
    let capture = read("AspectRatioCapture.swift")
    check("the app's crop file exists", !capture.isEmpty)
    check("the crop never changes the session or its format",
          !capture.contains("sessionPreset") && !capture.contains("activeFormat") && !capture.contains("beginConfiguration"))
    check("RAW is never cropped (only the processed photo)", capture.contains("processed") && !capture.contains(".raw ="))
    let recording = read("SetupRecording.swift")
    check("stamping crops before it writes the setup record", recording.contains("cropForAspect") && recording.contains("aspectRatio"))
    let model = read("CameraModel.swift")
    check("Single, Burst, pre-capture and high-speed burst saves get the crop taken at the press",
          model.components(separatedBy: "crop: crop").count - 1 >= 4, "\(model.components(separatedBy: "crop: crop").count - 1) call sites")
    check("the timelapse gets the uncropped picture", model.contains("collectTimelapseFrame(native)"))
    check("Stack's result is cropped", model.contains("stampSetup([photo], records: records, crop: stackCrop)"))
    check("Lucky and long stack crop their result", read("LuckyCapture.swift").contains("crop: crop") && read("LongStackCapture.swift").contains("crop: crop"))
    let record = read("SetupRecord.swift")
    check("the setup record has the ratio and the crop rectangle", record.contains("\"aspectRatio\"") && record.contains("\"cropRect\"") && record.contains("\"cropSource\""))
}

print(failures == 0 ? "AspectRatioCheck: all passed" : "AspectRatioCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
