//
// File: Tools/LiveAnalysis/LiveLumaCheck/main.swift
// Description: Checks the shared grey copy of the live frame (DigiScope/LiveLuma.swift; research 2026-12-27, live
//              analysis items 3 and 8) on a Mac against the Core Image path it replaces, with drawn camera frames (4:2:0
//              YCbCr, full and video range, 1920 × 1440 as the camera delivers them lying down):
//                - the copy is upright like CIImage.oriented(.right) (a turned or mirrored copy differs a lot) and its
//                  grey levels are within a few steps of Core Image's;
//                - the eyepiece ring found on the halved copy is the one found on Core Image's 120 px copy (partial
//                  ring at the frame's side too);
//                - the Armed trigger's grid matches Core Image's;
//                - the exposure warnings: the clipped share and the histogram match, and a colour blown in one channel
//                  only (a red lamp, its brightness well under white) still counts;
//                - video range gives the same as full range;
//                - the focus reader's one-channel read back (FocusMeter.linearLuma) gives the same numbers as the
//                  four-channel one (LuckyImaging.grey), so the focus number is unchanged;
//                - the time per frame of the old and new paths (printed as info lines).
//              Exit 1 on any failure.
//              Build: xcrun swiftc -O -o /tmp/LiveLumaCheck Tools/LiveAnalysis/LiveLumaCheck/main.swift DigiScope/LiveLuma.swift \
//                     DigiScope/EyepieceRing.swift DigiScope/ExposureAnalysis.swift DigiScope/SceneMotionDetector.swift \
//                     DigiScope/FocusMeter.swift DigiScope/LuckyImaging.swift DigiScope/PhotoStacker.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis)
// Created: 2026-12-27
//

import CoreImage
import CoreVideo
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

let context = CIContext()
let sensorW = 1920, sensorH = 1440

/// A drawn scene in the upright (portrait) picture, 0...255 per channel, at upright (u, v) in 0...1: an eyepiece circle
/// (centre `cx`, `cy` in fractions, radius `r` of the height) holding a gradient and an off-centre bright patch, a dark
/// mark at the top left inside the circle (so a turned or mirrored copy shows), and an optional red lamp (R blown only).
struct Scene {
    var cx = 0.5, cy = 0.5, r = 0.42
    var lamp = false
    func rgb(_ u: Double, _ v: Double) -> (Double, Double, Double) {
        let aspect = Double(sensorH) / Double(sensorW)   // upright width ÷ height
        let dx = (u - cx) * aspect, dy = v - cy
        let d = (dx * dx + dy * dy).squareRoot()
        guard d <= r else { return (4, 4, 4) }
        var g = 60 + 120 * u + 40 * v
        if abs(u - 0.62) < 0.08 && abs(v - 0.40) < 0.06 { g = 252 }                       // blown white patch
        if abs(u - (cx - r * 0.45)) < 0.05 && abs(v - (cy - r * 0.55)) < 0.03 { g = 20 }  // orientation mark
        if lamp, abs(u - 0.40) < 0.05, abs(v - 0.65) < 0.04 { return (255, 40, 30) }   // red lamp: only R blown
        return (g, g * 0.97, g * 0.92)
    }
}

/// The camera's frame for a scene: lying down (sensor layout) as CIImage.oriented(.right) turns upright.
/// Upright (x, y) of a W × H upright picture is the sensor's column y and row (W − 1 − x).
func frame(_ scene: Scene, fullRange: Bool) -> CVPixelBuffer {
    var pb: CVPixelBuffer?
    let format = fullRange ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
    let attrs: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary]
    CVPixelBufferCreate(nil, sensorW, sensorH, format, attrs as CFDictionary, &pb)
    let b = pb!
    CVBufferSetAttachment(b, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
    CVBufferSetAttachment(b, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
    CVBufferSetAttachment(b, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
    CVPixelBufferLockBaseAddress(b, [])
    let y = CVPixelBufferGetBaseAddressOfPlane(b, 0)!.assumingMemoryBound(to: UInt8.self)
    let c = CVPixelBufferGetBaseAddressOfPlane(b, 1)!.assumingMemoryBound(to: UInt8.self)
    let yRow = CVPixelBufferGetBytesPerRowOfPlane(b, 0), cRow = CVPixelBufferGetBytesPerRowOfPlane(b, 1)
    // Sensor (col, row) ↔ upright: u = 1 − (row + 0.5) / H, v = (col + 0.5) / W.
    func toYCbCr(_ col: Int, _ row: Int) -> (Double, Double, Double) {
        let (r, g, bl) = scene.rgb(1 - (Double(row) + 0.5) / Double(sensorH), (Double(col) + 0.5) / Double(sensorW))
        let yy = 0.2126 * r + 0.7152 * g + 0.0722 * bl
        return (yy, (bl - yy) / 1.8556, (r - yy) / 1.5748)
    }
    for row in 0..<sensorH { for col in 0..<sensorW {
        let (yy, _, _) = toYCbCr(col, row)
        let v = fullRange ? yy : 16 + yy * 219 / 255
        y[row * yRow + col] = UInt8(max(0, min(255, v.rounded())))
    } }
    for row in 0..<(sensorH / 2) { for col in 0..<(sensorW / 2) {
        let (_, cb, cr) = toYCbCr(2 * col, 2 * row)
        let k = fullRange ? 1.0 : 224.0 / 255
        c[row * cRow + 2 * col] = UInt8(max(0, min(255, (128 + cb * k).rounded())))
        c[row * cRow + 2 * col + 1] = UInt8(max(0, min(255, (128 + cr * k).rounded())))
    } }
    CVPixelBufferUnlockBaseAddress(b, [])
    return b
}

/// Core Image's grey copy as the camera phone made it up to build 11 (CameraModel.eyepieceLuma).
func ciLuma(_ image: CIImage, width: Int) -> LumaImage {
    let extent = image.extent
    let scale = CGFloat(width) / extent.width
    let height = max(1, Int((extent.height * scale).rounded()))
    let small = image.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    var pixels = [UInt8](repeating: 0, count: width * 4 * height)
    context.render(small, toBitmap: &pixels, rowBytes: width * 4, bounds: CGRect(x: 0, y: 0, width: width, height: height),
                   format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    var luma = [UInt8](repeating: 0, count: width * height)
    for i in 0..<(width * height) {
        luma[i] = UInt8((Int(pixels[i * 4]) * 54 + Int(pixels[i * 4 + 1]) * 183 + Int(pixels[i * 4 + 2]) * 19) >> 8)
    }
    return LumaImage(pixels: luma, width: width, height: height)
}

func meanAbs(_ a: LumaImage, _ b: LumaImage) -> Double? {
    guard a.width == b.width, abs(a.height - b.height) <= 1 else { return nil }
    let h = min(a.height, b.height)
    var s = 0.0
    for i in 0..<(a.width * h) { s += abs(Double(a.pixels[i]) - Double(b.pixels[i])) }
    return s / Double(a.width * h)
}

func ringOf(_ l: LumaImage) -> EyepieceRing.Ring? {
    if case .ring(let r) = EyepieceRing.find(luma: l.pixels, width: l.width, height: l.height) { return r }
    return nil
}

for (name, scene) in [("centred circle", Scene()), ("circle cut at the side", Scene(cx: 0.32, cy: 0.5, r: 0.45)),
                      ("with a red lamp", Scene(lamp: true))] {
    for full in [true, false] {
        let label = "\(name), \(full ? "full" : "video") range"
        let pb = frame(scene, fullRange: full)
        let ci = CIImage(cvPixelBuffer: pb).oriented(.right)
        guard let shared = LiveLuma.upright(pb) else { check("\(label): a copy from the Y plane", false); continue }
        let ciCopy = ciLuma(ci, width: LiveLuma.sharedWidth)
        let diff = meanAbs(shared, ciCopy) ?? 999
        check(String(format: "%@: upright copy %d × %d matches Core Image's (mean difference %.1f levels, under 6)", label,
                     shared.width, shared.height, diff), diff < 6, "\(ciCopy.width) × \(ciCopy.height)")
        // A turned copy would put the mark elsewhere: compare with the copy turned the other way round.
        let flipped = LumaImage(pixels: shared.pixels.reversed(), width: shared.width, height: shared.height)
        let flippedDiff = meanAbs(flipped, ciCopy) ?? 0
        check(String(format: "%@: a copy turned upside down would differ (%.1f levels)", label, flippedDiff), flippedDiff > 3 * max(diff, 1))

        let ringNew = ringOf(LiveLuma.halved(shared)), ringOld = ringOf(ciLuma(ci, width: 120))
        if let a = ringNew, let b = ringOld {
            check(String(format: "%@: same eyepiece ring (centre %.3f,%.3f r %.3f vs %.3f,%.3f r %.3f)", label,
                         a.centreX, a.centreY, a.radius, b.centreX, b.centreY, b.radius),
                  abs(a.centreX - b.centreX) < 0.015 && abs(a.centreY - b.centreY) < 0.015 && abs(a.radius - b.radius) < 0.015)
        } else {
            check("\(label): ring found on both copies", ringNew != nil && ringOld != nil, "new \(ringNew != nil), old \(ringOld != nil)")
        }

        let gridNew = SceneMotionDetector.grid(from: shared), gridOld = SceneMotionDetector.grid(from: ci, context: context)
        let gridDiff = zip(gridNew, gridOld).map { abs($0 - $1) }.reduce(0, +) / Float(gridOld.count)
        check(String(format: "%@: trigger grid matches (mean difference %.3f, under 0.025)", label, gridDiff),
              gridNew.count == gridOld.count && gridDiff < 0.025)

        let ring = ringOld.map { ExposureAnalysis.Circle(centreX: $0.centreX, centreY: $0.centreY, radius: $0.radius) }
        if let eNew = ExposureAnalysis.analyze(pixelBuffer: pb, luma: shared, circle: ring),
           let eOld = ExposureAnalysis.analyze(ci, context: context, circle: ring) {
            // Compared as distributions (largest gap between the two cumulative shares): a tall bin moving by one bin
            // (flat drawn areas, and a saturated colour, whose grey differs between grey-then-encode and encode-then-
            // grey) is a small change in what the histogram shows.
            func cumulative(_ h: [Float]) -> [Float] {
                let s = max(h.reduce(0, +), 1e-9)
                var run: Float = 0
                return h.map { run += $0 / s; return run }
            }
            let histDiff = zip(cumulative(eNew.histogram), cumulative(eOld.histogram)).map { abs($0 - $1) }.max() ?? 1
            check(String(format: "%@: blown share %.4f vs Core Image %.4f (within 0.006)", label, eNew.clippedFraction, eOld.clippedFraction),
                  abs(eNew.clippedFraction - eOld.clippedFraction) < 0.006)
            check(String(format: "%@: histogram matches (largest gap between the cumulative shares %.3f, under 0.06)", label, histDiff), histDiff < 0.06)
            if scene.lamp {
                let lampOnly = ExposureAnalysis.analyze(pixelBuffer: frame(Scene(lamp: true), fullRange: full), luma: shared, circle: ring)!
                let noLamp = ExposureAnalysis.analyze(pixelBuffer: frame(Scene(), fullRange: full), luma: LiveLuma.upright(frame(Scene(), fullRange: full))!, circle: ring)!
                check(String(format: "%@: the red lamp (R blown only) counts as blown (%.4f with, %.4f without)", label,
                             lampOnly.clippedFraction, noLamp.clippedFraction), lampOnly.clippedFraction > noLamp.clippedFraction + 0.002)
            }
        } else { check("\(label): exposure on both paths", false) }
    }
}

// The focus reader: the same numbers from a one-channel read back.
let pbFocus = frame(Scene(), fullRange: true)
let ciFocus = CIImage(cvPixelBuffer: pbFocus).oriented(.right)
let area = CGRect(x: 300, y: 700, width: 282, height: 376)
let four = LuckyImaging.grey(ciFocus, rect: area, scale: 1, width: 282, height: 376, context: context)
let one = FocusMeter.linearLuma(ciFocus, rect: area, scale: 1, width: 282, height: 376, context: context)
let focusDiff = zip(four, one).map { abs($0 - $1) }.max() ?? 1
check(String(format: "focus reader: one-channel read back equals the four-channel one (largest difference %.6f)", focusDiff), focusDiff < 1e-3)
let s4 = FocusMeter.measureGrey(four, width: 282, height: 376)?.score ?? -1, s1 = FocusMeter.measureGrey(one, width: 282, height: 376)?.score ?? -2
check(String(format: "focus reader: the focus number is unchanged (%.4f vs %.4f)", s1, s4), abs(s1 - s4) <= 0.001 * max(1, abs(s4)))

// Time per frame (this Mac; the phone differs, the ratio is the point).
func time(_ n: Int, _ body: () -> Void) -> Double {
    body()
    let t0 = CFAbsoluteTimeGetCurrent()
    for _ in 0..<n { body() }
    return (CFAbsoluteTimeGetCurrent() - t0) * 1000 / Double(n)
}
let pb = frame(Scene(lamp: true), fullRange: true)
let ci = CIImage(cvPixelBuffer: pb).oriented(.right)
let oldMs = time(20) {
    _ = ciLuma(ci, width: 120)
    _ = SceneMotionDetector.grid(from: ci, context: context)
    _ = ExposureAnalysis.analyze(ci, context: context)
}
let newMs = time(20) {
    guard let shared = LiveLuma.upright(pb) else { return }
    _ = LiveLuma.halved(shared)
    _ = SceneMotionDetector.grid(from: shared)
    _ = ExposureAnalysis.analyze(pixelBuffer: pb, luma: shared)
}
let copyMs = time(50) { _ = LiveLuma.upright(pb) }
print(String(format: "info: ring + trigger grid + exposure on one 1920 × 1440 frame: Core Image (3 renders) %.2f ms, shared copy %.2f ms (the copy alone %.2f ms)", oldMs, newMs, copyMs))
let ringOldMs = time(50) { _ = ciLuma(ci, width: 120) }
let ringNewMs = time(50) { if let s = LiveLuma.upright(pb) { _ = LiveLuma.halved(s) } }
print(String(format: "info: ring's grey copy alone: Core Image %.2f ms, Y plane %.2f ms", ringOldMs, ringNewMs))
let f4 = time(50) { _ = LuckyImaging.grey(ci, rect: area, scale: 1, width: 282, height: 376, context: context) }
let f1 = time(50) { _ = FocusMeter.linearLuma(ci, rect: area, scale: 1, width: 282, height: 376, context: context) }
print(String(format: "info: focus area 282 × 376 read back: four channels %.2f ms, one channel %.2f ms", f4, f1))
check("the shared copy is cheaper than the three Core Image renders on this Mac", newMs < oldMs, String(format: "%.2f vs %.2f ms", newMs, oldMs))

// Tone curves (review 2026-12-27): BT.709 and sRGB use their tables, anything else gets no copy (Core Image keeps it).
do {
    let p709 = frame(Scene(), fullRange: true)
    check("tone curve: a BT.709 frame gets a copy", LiveLuma.Transfer.of(p709) == .itu709 && LiveLuma.upright(p709) != nil)
    check("tone curve: a BT.709 frame has no fallback reason", LiveLuma.unsupportedReason(p709) == nil)
    let pS = frame(Scene(), fullRange: true)
    CVBufferSetAttachment(pS, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB, .shouldPropagate)
    let sCopy = LiveLuma.upright(pS), c709 = LiveLuma.upright(p709)
    check("tone curve: an sRGB frame gets a copy", LiveLuma.Transfer.of(pS) == .srgb && sCopy != nil)
    // Same Y samples: the sRGB table only stretches, the 709 table re-encodes, so mid-tones differ (darker for sRGB).
    if let s = sCopy, let c = c709 {
        let meanS = s.pixels.reduce(0) { $0 + Int($1) } / s.pixels.count, mean7 = c.pixels.reduce(0) { $0 + Int($1) } / c.pixels.count
        check("tone curve: sRGB and BT.709 frames use different tables", meanS != mean7, "means \(meanS) and \(mean7)")
    }
    let pH = frame(Scene(), fullRange: true)
    CVBufferSetAttachment(pH, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_2100_HLG, .shouldPropagate)
    check("tone curve: an HLG frame gets no copy (Core Image path)", LiveLuma.upright(pH) == nil)
    check("tone curve: an HLG frame names its reason", LiveLuma.unsupportedReason(pH)?.contains("not BT.709 or sRGB") == true,
          LiveLuma.unsupportedReason(pH) ?? "nil")
    let pN = frame(Scene(), fullRange: true)
    CVBufferRemoveAttachment(pN, kCVImageBufferTransferFunctionKey)
    check("tone curve: a frame with no curve attached gets no copy", LiveLuma.upright(pN) == nil)
    check("tone curve: the missing curve is named", LiveLuma.unsupportedReason(pN)?.contains("none") == true, LiveLuma.unsupportedReason(pN) ?? "nil")
    // Cached tables equal freshly built ones.
    var same = true
    for full in [false, true] { for s in [false, true] {
        same = same && LiveLuma.cachedTable(fullRange: full, srgbTransfer: s) == LiveLuma.toneTable(fullRange: full, srgbTransfer: s)
    } }
    check("tone tables: the cached tables equal freshly built ones", same)
    let build = time(200) { _ = LiveLuma.toneTable(fullRange: true, srgbTransfer: false) }
    let cached = time(200) { _ = LiveLuma.cachedTable(fullRange: true, srgbTransfer: false) }
    print(String(format: "info: tone table per copy: built %.4f ms, cached %.4f ms", build, cached))
}

print(failures == 0 ? "LiveLumaCheck: all passed" : "LiveLumaCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
