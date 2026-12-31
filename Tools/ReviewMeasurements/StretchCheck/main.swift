//
// File: Tools/ReviewMeasurements/StretchCheck/main.swift
// Description: Mac check of Stretch for faint star stacks (E8, Design/Stretch.md): the maths in
//              DigiScope/Review/StretchMath.swift (MTF identities, black/white, Auto on a synthetic sky, background
//              flattening on a gradient with a star, the curve table, the parameter text) and the Core Image pipeline in
//              DigiScope/Review/StretchPipeline.swift against that reference, for a linear 16-bit-like source and an
//              8-bit sRGB one; and the saved copy: HEIC, upright, the setup record kept with its `stretch` field, the
//              original file byte for byte unchanged. Same numbers as android StretchMathTest.
//              Build and run (from the repo root; run by Tools/run-mac-checks.sh):
//                swiftc -O -o /tmp/stretch-check Tools/ReviewMeasurements/StretchCheck/main.swift \
//                  DigiScope/Review/StretchMath.swift DigiScope/Review/StretchPipeline.swift \
//                  DigiScope/Review/PhotoEditPipeline.swift DigiScope/Review/ReviewRenderer.swift DigiScope/SetupRecord.swift \
//                  DigiScope/PhotoNamePattern.swift DigiScope/CaptureGeo.swift DigiScope/ImageMotionMeter.swift \
//                  DigiScope/PhotoTools.swift DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift \
//                  DigiScope/EdgeProtection.swift DigiScope/DiagnosticsText.swift
//                /tmp/stretch-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, E8)
// Created: 2026-12-30
//

import CoreImage
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

setvbuf(stdout, nil, _IONBF, 0)
var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}
typealias M = StretchMath

var seed: UInt64 = 7
func rnd() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
func gauss() -> Double { sqrt(-2 * log(max(rnd(), 1e-12))) * cos(2 * .pi * rnd()) }

// MARK: Maths

print("MTF and curve")
gate([0.05, 0.2, 0.5, 0.8].allSatisfy { abs(M.mtf($0, $0) - 0.5) < 1e-12 }, "MTF(m, m) = 0.5")
gate(stride(from: 0.0, through: 1.0, by: 0.05).allSatisfy { abs(M.mtf(0.5, $0) - $0) < 1e-12 }, "MTF(0.5, x) = x")
gate(M.mtf(0.1, 0) == 0 && M.mtf(0.1, 1) == 1 && M.mtf(0.1, -0.2) == 0 && M.mtf(0.1, 1.3) == 1, "MTF ends at 0 and 1 (and clamps outside)")
var monotonic = true
for m in [0.01, 0.1, 0.5, 0.9] {
    var prev = -1.0
    for i in 0...1000 { let v = M.mtf(m, Double(i) / 1000); if v < prev { monotonic = false }; prev = v }
}
gate(monotonic, "MTF rises with x for m 0.01 / 0.1 / 0.5 / 0.9")
gate(M.mtf(0.1, 0.1) > 0.1 && M.mtf(0.9, 0.5) < 0.5, "a small m brightens, a large m darkens")
let bw = StretchParams(black: 0.1, mid: 0.5, white: 0.6, flatten: 0)
gate(M.apply(0.05, bw) == 0 && abs(M.apply(0.35, bw) - 0.5) < 1e-12 && M.apply(0.7, bw) == 1,
     "black 0.1 white 0.6: 0.05 -> 0, 0.35 -> 0.5, 0.7 -> 1")
let c = StretchParams(black: 0.7, mid: 0, white: 0.2, flatten: 3).clamped
gate(c.black == 0.5 && c.mid == 0.001 && abs(c.white - 0.51) < 1e-12 && c.flatten == 1, "clamping: black ≤ 0.5, mid ≥ 0.001, white ≥ black + 0.01, flatten ≤ 1")
let lut = M.lut(StretchParams(black: 0.02, mid: 0.08, white: 1, flatten: 0))
var lutErr = 0.0
for i in 0..<lut.count { lutErr = max(lutErr, abs(Double(lut[i]) - M.apply(Double(i) / Double(lut.count - 1), StretchParams(black: 0.02, mid: 0.08, white: 1)))) }
gate(lut.count == 4096 && lutErr < 1e-3, String(format: "4096-entry table matches the formula (max error %.2e)", lutErr))
let t = StretchParams(black: 0.0312, mid: 0.087, white: 1, flatten: 0.5).text
gate(t == "b 0.031 m 0.087 w 1 flat 0.5" && StretchParams.neutral.text == "b 0 m 0.5 w 1 flat 0", "parameter text: \(t) / \(StretchParams.neutral.text)")

print("Auto on a synthetic sky")
let skyW = 800, skyH = 600
var sky = [Float](repeating: 0, count: skyW * skyH * 3)
for i in 0..<(skyW * skyH) {
    let v = Float(0.05 + 0.005 * gauss())
    sky[i * 3] = v; sky[i * 3 + 1] = v; sky[i * 3 + 2] = v
}
for _ in 0..<60 {  // stars
    let x = Int(rnd() * Double(skyW - 6)) + 3, y = Int(rnd() * Double(skyH - 6)) + 3
    for j in -1...1 { for i in -1...1 { for ch in 0..<3 { sky[((y + j) * skyW + x + i) * 3 + ch] = 0.9 } } }
}
let a = M.auto(histogram: M.histogram(luminance: M.luminance(rgb: sky)))
print(String(format: "  info  median %.4f MADn %.4f -> black %.4f mid %.4f white %.1f", a.median, a.madN, a.params.black, a.params.mid, a.params.white))
gate(abs(a.median - 0.05) < 0.001 && abs(a.madN - 0.005) < 0.0007, String(format: "median %.4f (0.05) and MADn %.4f (0.005) measured", a.median, a.madN))
let stretched = M.stretch(rgb: sky, width: skyW, height: skyH, params: a.params, map: nil)
let outMed = M.median(of: M.histogram(luminance: M.luminance(rgb: stretched)))
gate(abs(outMed - 0.25) <= 0.01, String(format: "after Auto the sky's median is %.4f (want 0.25 ± 0.01)", outMed))
let flat = M.auto(histogram: M.histogram(luminance: [Float](repeating: 0.3, count: 1000)))
gate(flat.params.black == 0 && flat.madN == 0 && flat.params.mid > 0 && flat.params.mid < 1, "a flat picture: black 0, midtones from the median alone")

print("Background flattening")
let gW = 1024, gH = 768
var grad = [Float](repeating: 0, count: gW * gH * 3)
for y in 0..<gH { for x in 0..<gW {
    let v = Float(0.1 + 0.1 * Double(x) / Double(gW - 1))
    for ch in 0..<3 { grad[(y * gW + x) * 3 + ch] = v }
} }
let starX = 300, starY = 400
for j in -2...2 { for i in -2...2 { for ch in 0..<3 { grad[((starY + j) * gW + starX + i) * 3 + ch] += 0.6 } } }
let map = M.backgroundMap(rgb: grad, width: gW, height: gH)
gate(map.width == 64 && map.height == 48, "background map grid \(map.width)x\(map.height) (want 64x48)")
let flattened = M.stretch(rgb: grad, width: gW, height: gH, params: StretchParams(black: 0, mid: 0.5, white: 1, flatten: 1), map: map)
func bandMean(_ px: [Float], x0: Int, x1: Int) -> Double {
    var s = 0.0, n = 0.0
    for y in stride(from: 50, to: gH - 50, by: 7) { for x in x0..<x1 { s += Double(px[(y * gW + x) * 3 + 1]); n += 1 } }
    return s / n
}
// Inner bands: the outermost half cell is clamped (the map has no samples beyond its cell centres).
let before = bandMean(grad, x0: 2 * gW / 10, x1: 3 * gW / 10) - bandMean(grad, x0: 7 * gW / 10, x1: 8 * gW / 10)
let after = bandMean(flattened, x0: 2 * gW / 10, x1: 3 * gW / 10) - bandMean(flattened, x0: 7 * gW / 10, x1: 8 * gW / 10)
let removed = 1 - abs(after) / abs(before)
gate(removed >= 0.9, String(format: "flattening removes %.1f%% of a linear gradient (want ≥ 90%%)", removed * 100))
let edgeBefore = bandMean(grad, x0: 0, x1: gW / 10) - bandMean(grad, x0: 9 * gW / 10, x1: gW)
let edgeAfter = bandMean(flattened, x0: 0, x1: gW / 10) - bandMean(flattened, x0: 9 * gW / 10, x1: gW)
print(String(format: "  info  outer tenths: gradient %.4f -> %.4f (%.0f%% removed)", edgeBefore, edgeAfter, (1 - abs(edgeAfter) / abs(edgeBefore)) * 100))
let peakBefore = Double(grad[(starY * gW + starX) * 3 + 1]) - Double(grad[(starY * gW + starX + 10) * 3 + 1])
let peakAfter = Double(flattened[(starY * gW + starX) * 3 + 1]) - Double(flattened[(starY * gW + starX + 10) * 3 + 1])
gate(abs(peakAfter - peakBefore) / peakBefore <= 0.05, String(format: "the star stands %.4f above its sky after (%.4f before): kept within 5%%", peakAfter, peakBefore))
let levelBefore = bandMean(grad, x0: 0, x1: gW), levelAfter = bandMean(flattened, x0: 0, x1: gW)
gate(abs(levelAfter - levelBefore) < 0.01, String(format: "the sky's average level stays (%.4f -> %.4f)", levelBefore, levelAfter))

// MARK: Core Image against the reference

print("Core Image pipeline")
let context = CIContext(options: [.cacheIntermediates: false])
let pass = StretchPipeline.passThrough

/// Reads a picture back in the domain (pass-through space) as interleaved RGB rows top first.
func readBack(_ image: CIImage) -> [Float] {
    let e = image.extent
    let w = Int(e.width), h = Int(e.height)
    var rgba = [Float](repeating: 0, count: w * h * 4)
    context.render(image, toBitmap: &rgba, rowBytes: w * 16, bounds: e, format: .RGBAf, colorSpace: pass)
    var rgb = [Float](repeating: 0, count: w * h * 3)
    for i in 0..<(w * h) { for ch in 0..<3 { rgb[i * 3 + ch] = rgba[i * 4 + ch] } }
    return rgb
}

func ciImage(rgb: [Float], width: Int, height: Int, space: CGColorSpace) -> CIImage {
    var rgba = [Float](repeating: 1, count: width * height * 4)
    for i in 0..<(width * height) { for ch in 0..<3 { rgba[i * 4 + ch] = rgb[i * 3 + ch] } }
    let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
    return CIImage(bitmapData: data, bytesPerRow: width * 16, size: CGSize(width: width, height: height), format: .RGBAf, colorSpace: space)
}

// Linear source (the 16-bit TIFF case): the picture's values are the domain.
let small = (w: 256, h: 192)
var sub = [Float](repeating: 0, count: small.w * small.h * 3)
for y in 0..<small.h { for x in 0..<small.w {
    let v = Float(0.03 + 0.05 * Double(x) / Double(small.w) + 0.002 * gauss())
    for ch in 0..<3 { sub[(y * small.w + x) * 3 + ch] = v * (ch == 2 ? 1.1 : 1) }
} }
for j in -2...2 { for i in -2...2 { for ch in 0..<3 { sub[((90 + j) * small.w + 120 + i) * 3 + ch] = 0.8 } } }
let subMap = M.backgroundMap(rgb: sub, width: small.w, height: small.h)
let params = StretchParams(black: 0.02, mid: 0.1, white: 0.95, flatten: 0.7)
let reference = M.stretch(rgb: sub, width: small.w, height: small.h, params: params, map: subMap)
let linearImage = ciImage(rgb: sub, width: small.w, height: small.h, space: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!)
let viaCI = readBack(StretchPipeline.apply(params, to: linearImage, linear: true, map: subMap))
var maxErr: Float = 0, sumErr: Float = 0
for i in 0..<reference.count { let e = abs(reference[i] - viaCI[i]); maxErr = max(maxErr, e); sumErr += e }
let meanErr = sumErr / Float(reference.count)
gate(meanErr < 0.004 && maxErr < 0.03, String(format: "linear source with flattening: Core Image matches the formula (mean error %.4f, max %.4f)", meanErr, maxErr))
let noFlat = StretchParams(black: 0.02, mid: 0.1, white: 0.95, flatten: 0)
let ref2 = M.stretch(rgb: sub, width: small.w, height: small.h, params: noFlat, map: nil)
let ci2 = readBack(StretchPipeline.apply(noFlat, to: linearImage, linear: true, map: nil))
var maxErr2: Float = 0
for i in 0..<ref2.count { maxErr2 = max(maxErr2, abs(ref2[i] - ci2[i])) }
gate(maxErr2 < 0.005, String(format: "linear source, curve only: Core Image matches within %.4f (want < 0.005)", maxErr2))

// 8-bit sRGB source (HEIC/JPEG): the stretch works on the encoded samples.
var bytes = [UInt8](repeating: 255, count: small.w * small.h * 4)
var encoded = [Float](repeating: 0, count: small.w * small.h * 3)
for i in 0..<(small.w * small.h) { for ch in 0..<3 {
    let b = UInt8(min(255, max(0, Int((Double(sub[i * 3 + ch]) * 2 * 255).rounded()))))
    bytes[i * 4 + ch] = b; encoded[i * 3 + ch] = Float(b) / 255
} }
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
let srgbImage = CIImage(bitmapData: Data(bytes), bytesPerRow: small.w * 4, size: CGSize(width: small.w, height: small.h), format: .RGBA8, colorSpace: srgb)
let ref3 = M.stretch(rgb: encoded, width: small.w, height: small.h, params: noFlat, map: nil)
let out3 = StretchPipeline.apply(noFlat, to: srgbImage, linear: false, map: nil)
var out8 = [UInt8](repeating: 0, count: small.w * small.h * 4)
context.render(out3, toBitmap: &out8, rowBytes: small.w * 4, bounds: out3.extent, format: .RGBA8, colorSpace: srgb)
var maxErr3 = 0.0
for i in 0..<(small.w * small.h) { for ch in 0..<3 { maxErr3 = max(maxErr3, abs(Double(out8[i * 4 + ch]) / 255 - Double(ref3[i * 3 + ch]))) } }
gate(maxErr3 <= 2.0 / 255, String(format: "8-bit sRGB source: the curve acts on the encoded samples (max error %.4f, want ≤ 2/255)", maxErr3))

let copy = StretchPipeline.analysisCopy(linearImage, linear: true, context: context)
gate(copy?.width == 256 && copy?.height == 192, "analysis copy of a small picture is not enlarged (\(copy?.width ?? 0)x\(copy?.height ?? 0))")
let bigImage = ciImage(rgb: [Float](repeating: 0.1, count: 3), width: 1, height: 1, space: pass)
    .clampedToExtent().cropped(to: CGRect(x: 0, y: 0, width: 4032, height: 3024))
let bigCopy = StretchPipeline.analysisCopy(bigImage, linear: true, context: context)
gate(bigCopy?.width == 1024 && bigCopy?.height == 768, "analysis copy of 4032x3024 is 1024x768 (\(bigCopy?.width ?? 0)x\(bigCopy?.height ?? 0))")

// MARK: The saved copy

print("Saved copy")
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("stretch-check-\(UUID().uuidString.prefix(8))")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: dir) }
// An original with a setup record (mode LongStack), written as the app writes HEIC with XMP.
let origMeta = CGImageMetadataCreateMutable()
var err: Unmanaged<CFError>?
_ = CGImageMetadataRegisterNamespaceForPrefix(origMeta, SetupRecord.namespace as CFString, SetupRecord.prefix as CFString, &err)
CGImageMetadataSetValueWithPath(origMeta, nil, "\(SetupRecord.prefix):mode" as CFString, "LongStack" as CFString)
let origURL = dir.appendingPathComponent("original.heic")
guard let origCG = context.createCGImage(srgbImage, from: srgbImage.extent, format: .RGBA8, colorSpace: srgb),
      let origDest = CGImageDestinationCreateWithURL(origURL as CFURL, UTType.heic.identifier as CFString, 1, nil) else {
    print("FAIL: original"); exit(1)
}
CGImageDestinationAddImageAndMetadata(origDest, origCG, origMeta, nil)
_ = CGImageDestinationFinalize(origDest)
let origData = try! Data(contentsOf: origURL)
let hashBefore = SHA256.hash(data: origData)
let readMode = SetupRecord.readFields(from: origData).fields["mode"]
gate(readMode == "LongStack", "the test original carries setup record mode \(readMode ?? "none")")
do {
    let source = CIImage(data: origData, options: [.applyOrientationProperty: true])!
    let out = StretchPipeline.apply(params, to: source, linear: false, map: subMap)
    let saved = try StretchPipeline.encode(out, params: params, metadataSource: origData, colorSpace: source.colorSpace, deep: false, context: context)
    let fields = SetupRecord.readFields(from: saved.data).fields
    gate(fields["mode"] == "LongStack" && fields["stretch"] == params.text,
         "the copy keeps the setup record (mode \(fields["mode"] ?? "none")) and adds stretch \"\(fields["stretch"] ?? "none")\"")
    let props = CGImageSourceCreateWithData(saved.data as CFData, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
    let type = CGImageSourceCreateWithData(saved.data as CFData, nil).flatMap { CGImageSourceGetType($0) as String? }
    gate(type == UTType.heic.identifier && (props?[kCGImagePropertyOrientation] as? Int ?? 1) == 1
         && props?[kCGImagePropertyPixelWidth] as? Int == small.w && props?[kCGImagePropertyPixelHeight] as? Int == small.h,
         "the copy is a HEIC, upright, \(props?[kCGImagePropertyPixelWidth] as? Int ?? 0)x\(props?[kCGImagePropertyPixelHeight] as? Int ?? 0), depth \(saved.depth)")
    let deep = try StretchPipeline.encode(out, params: params, metadataSource: origData, colorSpace: source.colorSpace, deep: true, context: context)
    print("  info  from a 16-bit source the HEIC copy is written at \(deep.depth) bits (\(deep.data.count) bytes)")
    gate(deep.depth >= 8, "a deep copy is written and its depth read back (\(deep.depth) bits)")
} catch {
    gate(false, "the copy is written: \(error.localizedDescription)")
}
let hashAfter = SHA256.hash(data: try! Data(contentsOf: origURL))
gate(hashBefore == hashAfter, "the original file is byte for byte unchanged")

print(failures.isEmpty ? "StretchCheck: all passed" : "StretchCheck: \(failures.count) FAILED")
exit(failures.isEmpty ? 0 : 1)
