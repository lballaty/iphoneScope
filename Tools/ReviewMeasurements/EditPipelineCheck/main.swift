//
// File: Tools/ReviewMeasurements/EditPipelineCheck/main.swift
// Description: Mac proof of the review module's edit pipeline (DigiScope/Review/PhotoEditPipeline.swift) with
//              pass/fail gates. Synthetic images go in, known adjustments are applied, and the pixels that come
//              out are compared with the values the adjustment must give:
//              no edits = identical pixels; +1 EV doubles linear light; warmer white balance raises red over blue
//              and cooler lowers it; a known scope vignette is flattened and the centre is unchanged; red and blue
//              spread by a known lateral fringe land back on green; a crop returns exactly the chosen region,
//              top-left origin; straighten levels a tilted line and fills the frame; sharpening overshoots an
//              edge and leaves flat areas alone; noise reduction lowers noise in a flat area; haze lowers the
//              veil's black level; the edits survive a JSON round trip (PhotoKit adjustment data); all edits
//              together give finite pixels at the cropped size; the saved file (ReviewRenderer) keeps the setup
//              record and caption, and is upright at the cropped size, also from a sideways camera HEIC.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/editpipeline-check Tools/ReviewMeasurements/EditPipelineCheck/main.swift \
//                  DigiScope/Review/PhotoEditPipeline.swift DigiScope/Review/ReviewRenderer.swift \
//                  DigiScope/SetupRecord.swift DigiScope/PhotoNamePattern.swift DigiScope/CaptureGeo.swift DigiScope/ImageMotionMeter.swift DigiScope/PhotoTools.swift \
//                  DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift DigiScope/EdgeProtection.swift DigiScope/DiagnosticsText.swift
//                /tmp/editpipeline-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
//

import CoreImage
import Darwin
import Foundation

setvbuf(stdout, nil, _IONBF, 0)

let linear = CGColorSpace(name: CGColorSpace.linearSRGB)!
let context = CIContext(options: [.workingColorSpace: linear, .outputColorSpace: linear, .cacheIntermediates: false])
var failures = 0

func gate(_ ok: Bool, _ text: String) {
    print("\(ok ? "PASS" : "FAIL") \(text)")
    if !ok { failures += 1 }
}

/// A float RGBA picture, row 0 at the top.
struct Picture {
    let width: Int, height: Int
    var px: [Float]
    init(_ w: Int, _ h: Int, _ f: (Int, Int) -> (Float, Float, Float)) {
        width = w; height = h; px = [Float](repeating: 1, count: w * h * 4)
        for y in 0..<h { for x in 0..<w {
            let (r, g, b) = f(x, y); let i = (y * w + x) * 4
            px[i] = r; px[i + 1] = g; px[i + 2] = b
        } }
    }
    init(_ image: CIImage) {
        let e = image.extent.integral
        width = Int(e.width); height = Int(e.height)
        px = [Float](repeating: 0, count: width * height * 4)
        px.withUnsafeMutableBytes { buf in
            context.render(image, toBitmap: buf.baseAddress!, rowBytes: width * 16, bounds: e, format: .RGBAf, colorSpace: linear)
        }
    }
    var image: CIImage {
        let data = px.withUnsafeBytes { Data($0) }
        return CIImage(bitmapData: data, bytesPerRow: width * 16, size: CGSize(width: width, height: height), format: .RGBAf, colorSpace: linear)
    }
    func at(_ x: Int, _ y: Int, _ c: Int) -> Float { px[(y * width + x) * 4 + c] }
    func mean(_ c: Int, x: Range<Int>, y: Range<Int>) -> Double {
        var s = 0.0; for yy in y { for xx in x { s += Double(at(xx, yy, c)) } }; return s / Double(x.count * y.count)
    }
    func std(_ c: Int, x: Range<Int>, y: Range<Int>) -> Double {
        let m = mean(c, x: x, y: y); var s = 0.0
        for yy in y { for xx in x { let d = Double(at(xx, yy, c)) - m; s += d * d } }
        return sqrt(s / Double(x.count * y.count))
    }
    /// Brightness-weighted centroid of channel c inside a box.
    func centroid(_ c: Int, x: Range<Int>, y: Range<Int>) -> (Double, Double) {
        var sx = 0.0, sy = 0.0, s = 0.0
        for yy in y { for xx in x { let v = Double(at(xx, yy, c)); sx += v * Double(xx); sy += v * Double(yy); s += v } }
        return (sx / s, sy / s)
    }
}

func apply(_ edits: PhotoEdits, _ p: Picture) -> Picture { Picture(PhotoEditPipeline.apply(edits, to: p.image, context: context)) }

var rng = SystemRandomNumberGenerator()
func gaussian(_ sigma: Double) -> Float {
    let u1 = Double.random(in: 1e-9..<1, using: &rng), u2 = Double.random(in: 0..<1, using: &rng)
    return Float(sigma * sqrt(-2 * log(u1)) * cos(2 * .pi * u2))
}

let W = 400, H = 300

print("== No edits")
let texture = Picture(W, H) { x, y in (Float(x) / Float(W), Float(y) / Float(H), 0.5 + 0.4 * Float(sin(Double(x + y) / 7))) }
do {
    let out = apply(.none, texture)
    let diff = zip(out.px, texture.px).map { abs($0 - $1) }.max() ?? 1
    gate(out.width == W && out.height == H && diff < 1e-4, "no edits: same size \(out.width)x\(out.height), max pixel difference \(diff)")
}

print("\n== Exposure")
let grey = Picture(W, H) { _, _ in (0.2, 0.2, 0.2) }
do {
    var e = PhotoEdits(); e.exposureEV = 1
    let up = apply(e, grey).mean(1, x: 100..<300, y: 100..<200)
    e.exposureEV = -1
    let down = apply(e, grey).mean(1, x: 100..<300, y: 100..<200)
    gate(abs(up - 0.4) < 0.004, String(format: "+1 EV: 0.2 -> %.4f (expected 0.4000)", up))
    gate(abs(down - 0.1) < 0.002, String(format: "-1 EV: 0.2 -> %.4f (expected 0.1000)", down))
}

print("\n== White balance")
do {
    func ratio(_ shift: Double, tint: Double = 0) -> (Double, Double) {
        var e = PhotoEdits(); e.temperatureShift = shift; e.tint = tint
        let p = apply(e, grey)
        let r = p.mean(0, x: 100..<300, y: 100..<200), g = p.mean(1, x: 100..<300, y: 100..<200), b = p.mean(2, x: 100..<300, y: 100..<200)
        return (r / b, g / ((r + b) / 2))
    }
    let warm = ratio(1000).0, cool = ratio(-1000).0, magenta = ratio(0, tint: 40).1
    gate(warm > 1.05, String(format: "+1000 K (warmer): red/blue %.3f (expected > 1.05)", warm))
    gate(cool < 0.95, String(format: "-1000 K (cooler): red/blue %.3f (expected < 0.95)", cool))
    gate(magenta < 0.97, String(format: "tint +40 (magenta): green/(red+blue)/2 %.3f (expected < 0.97)", magenta))
}

print("\n== Scope vignette correction")
do {
    let a = 0.6, R = hypot(Double(W), Double(H)) / 2
    // A flat 0.5 field darkened by the inverse of the correction (pixel centres measured like Core Image's).
    let vignetted = Picture(W, H) { x, y in
        let r = hypot(Double(x) + 0.5 - Double(W) / 2, Double(y) + 0.5 - Double(H) / 2) / R
        let v = Float(0.5 / (1 + a * r * r)); return (v, v, v)
    }
    var e = PhotoEdits(); e.vignetteCorrection = a
    let out = apply(e, vignetted)
    let centre = out.mean(1, x: 195..<205, y: 145..<155), corner = out.mean(1, x: 0..<4, y: 0..<4)
    let edgeBefore = vignetted.mean(1, x: 0..<4, y: 0..<4)
    gate(abs(centre - 0.5) < 0.005, String(format: "centre unchanged: %.4f (expected 0.5)", centre))
    gate(abs(corner - 0.5) < 0.01, String(format: "corner restored: %.4f -> %.4f (expected 0.5)", edgeBefore, corner))
}

print("\n== Colour fringe")
do {
    let f = 0.006 // red spread outward, blue inward, by 6 per mille
    let cx = Double(W) / 2, cy = Double(H) / 2
    let dots = [(30.0, 30.0), (370.0, 40.0), (50.0, 270.0), (360.0, 260.0), (200.0, 40.0)]
    func dot(_ x: Int, _ y: Int, _ s: Double) -> Float {
        var v = 0.0
        for (dx, dy) in dots {
            let px = cx + (dx - cx) * s, py = cy + (dy - cy) * s
            let d2 = pow(Double(x) + 0.5 - px, 2) + pow(Double(y) + 0.5 - py, 2)
            v += exp(-d2 / (2 * 1.5 * 1.5))
        }
        return Float(min(v, 1))
    }
    let fringed = Picture(W, H) { x, y in (dot(x, y, 1 + f), dot(x, y, 1), dot(x, y, 1 - f)) }
    var e = PhotoEdits(); e.colourFringe = f * 1000
    let fixed = apply(e, fringed)
    var worstBefore = 0.0, worstAfter = 0.0
    for (dx, dy) in dots {
        let box = (x: Int(dx) - 8..<Int(dx) + 9, y: Int(dy) - 8..<Int(dy) + 9)
        let g = fringed.centroid(1, x: box.x, y: box.y)
        for c in [0, 2] {
            let b = fringed.centroid(c, x: box.x, y: box.y), a = fixed.centroid(c, x: box.x, y: box.y)
            worstBefore = max(worstBefore, hypot(b.0 - g.0, b.1 - g.1))
            worstAfter = max(worstAfter, hypot(a.0 - g.0, a.1 - g.1))
        }
    }
    gate(worstBefore > 0.8, String(format: "fringe present before: worst red/blue offset from green %.2f px", worstBefore))
    gate(worstAfter < 0.15, String(format: "fringe removed: worst offset %.3f px (expected < 0.15)", worstAfter))
}

print("\n== Crop (top-left fractions)")
do {
    var e = PhotoEdits(); e.crop = .init(x: 0.25, y: 0.1, width: 0.5, height: 0.6)
    let out = apply(e, texture)
    let r = out.at(0, 0, 0), g = out.at(0, 0, 1)
    gate(out.width == 200 && out.height == 180, "size \(out.width)x\(out.height) (expected 200x180)")
    gate(abs(r - 100 / 400) < 0.003 && abs(g - 30 / 300) < 0.004,
         String(format: "top-left pixel is source (100, 30): red %.4f (0.2500), green %.4f (0.1000)", r, g))
}

print("\n== Straighten")
do {
    let tilt = 4.0 * Double.pi / 180
    let line = Picture(W, H) { x, y in
        let yl = Double(H) / 2 - tan(tilt) * (Double(x) + 0.5 - Double(W) / 2) // row index grows downward
        let v = Float(exp(-pow(Double(y) + 0.5 - yl, 2) / 2)); return (v, v, v)
    }
    func slope(_ p: Picture) -> Double {
        let left = p.centroid(1, x: 120..<130, y: 60..<240).1, right = p.centroid(1, x: 270..<280, y: 60..<240).1
        return (right - left) / 150
    }
    // The line rises to the right on screen (anticlockwise); straightening clockwise is a negative angle.
    var e = PhotoEdits(); e.straightenDegrees = -4
    let out = apply(e, line)
    let before = slope(line), after = slope(out)
    let cornersOpaque = [out.at(0, 0, 3), out.at(W - 1, 0, 3), out.at(0, H - 1, 3), out.at(W - 1, H - 1, 3)].allSatisfy { $0 > 0.999 }
    gate(abs(before) > 0.06 && abs(after) < 0.004, String(format: "line slope %.4f -> %.4f (expected about 0)", before, after))
    gate(out.width == W && out.height == H && cornersOpaque, "frame filled: \(out.width)x\(out.height), corners opaque \(cornersOpaque)")
}

print("\n== Sharpening")
do {
    let step = Picture(W, H) { x, _ in x < W / 2 ? (0.2, 0.2, 0.2) : (0.6, 0.6, 0.6) }
    var e = PhotoEdits(); e.sharpening = 1
    let out = apply(e, step)
    let peak = (W / 2..<W / 2 + 4).map { Double(out.at($0, 150, 1)) }.max()!
    let flat = out.mean(1, x: 20..<60, y: 100..<200)
    gate(peak > 0.63, String(format: "edge overshoot: bright side peak %.4f (expected > 0.63)", peak))
    gate(abs(flat - 0.2) < 0.002, String(format: "flat area unchanged: %.4f (expected 0.2)", flat))
}

print("\n== Noise reduction")
do {
    let noisy = Picture(W, H) { _, _ in let n = gaussian(0.03); return (0.5 + n, 0.5 + n, 0.5 + n) }
    var e = PhotoEdits(); e.noiseReduction = 0.1
    let out = apply(e, noisy)
    let before = noisy.std(1, x: 50..<350, y: 50..<250), after = out.std(1, x: 50..<350, y: 50..<250)
    let level = out.mean(1, x: 50..<350, y: 50..<250)
    gate(after < 0.5 * before, String(format: "noise %.4f -> %.4f (expected below %.4f)", before, after, 0.5 * before))
    gate(abs(level - 0.5) < 0.01, String(format: "level kept: %.4f (expected 0.5)", level))
    // A strong edge in the same noise keeps its full step (noise reduction is not a blur).
    let edge = Picture(W, H) { x, _ in let n = gaussian(0.03); let v: Float = x < W / 2 ? 0.2 : 0.7; return (v + n, v + n, v + n) }
    let kept = apply(e, edge)
    let stepBefore = edge.mean(1, x: W / 2..<W / 2 + 2, y: 50..<250) - edge.mean(1, x: W / 2 - 2..<W / 2, y: 50..<250)
    let stepAfter = kept.mean(1, x: W / 2..<W / 2 + 2, y: 50..<250) - kept.mean(1, x: W / 2 - 2..<W / 2, y: 50..<250)
    // Measured 2026-12-14: about 0.92 of the step survives at level 0.1 (random noise, so the gate leaves room).
    gate(stepAfter > 0.85 * stepBefore, String(format: "edge kept: step %.4f -> %.4f (expected above %.4f)", stepBefore, stepAfter, 0.85 * stepBefore))
}

print("\n== Haze")
do {
    let hazy = Picture(W, H) { x, y in
        let base = Float(x) / Float(W) * 0.6
        return (0.18 + base, 0.2 + base, 0.25 + base + Float(y % 7) / 400)
    }
    var e = PhotoEdits(); e.haze = .high
    let out = apply(e, hazy)
    let darkBefore = hazy.mean(2, x: 0..<10, y: 0..<300), darkAfter = out.mean(2, x: 0..<10, y: 0..<300)
    gate(darkAfter < darkBefore - 0.03, String(format: "veil lowered: darkest blue %.4f -> %.4f", darkBefore, darkAfter))
}

print("\n== Adjustment data")
do {
    var e = PhotoEdits()
    e.exposureEV = 0.7; e.temperatureShift = -300; e.tint = 5; e.vignetteCorrection = 0.3; e.colourFringe = -2
    e.sharpening = 0.5; e.noiseReduction = 0.02; e.haze = .low; e.straightenDegrees = 1.5
    e.crop = .init(x: 0.1, y: 0.1, width: 0.8, height: 0.7)
    let data = try! e.encoded()
    let back = try! PhotoEdits.decoded(from: data)
    gate(back == e, "JSON round trip keeps every field (\(data.count) bytes)")
    gate(PhotoEdits.none.summary == "no edits" && e.summary.contains("exposure 0.7 EV") && e.summary.contains("haze Low"),
         "log summary: \(e.summary)")

    print("\n== All edits together")
    let out = apply(e, texture)
    let finite = out.px.allSatisfy { $0.isFinite }
    gate(out.width == 320 && out.height == 210 && finite, "size \(out.width)x\(out.height) (expected 320x210), all pixels finite \(finite)")
}

print("\n== Saved file keeps the setup record (ReviewRenderer)")
do {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("editpipeline-check-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    var r = SetupRecord()
    r.appVersion = "1.0"; r.appBuild = "6"; r.mode = .stack; r.framesTaken = 12; r.framesUsed = 9
    r.framingName = "Railing east"; r.framingFields = ["Scope: test scope", "Eyepiece: 25x"]
    r.exposureMode = "manual"; r.exposureSeconds = 1.0 / 332; r.iso = 32; r.zoom = 1
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    for orientation in [1, 6] {
        // A camera-like HEIC: stored sideways with an orientation tag when 6, as the iPhone writes it.
        let plain = context.heifRepresentation(of: texture.image, format: .RGBA8, colorSpace: srgb,
                                               options: [:])!
        let src = CGImageSourceCreateWithData(plain as CFData, nil)!
        let tagged = NSMutableData()
        let d = CGImageDestinationCreateWithData(tagged, "public.heic" as CFString, 1, nil)!
        CGImageDestinationAddImageFromSource(d, src, 0, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        _ = CGImageDestinationFinalize(d)
        let stamp = r.stamped(tagged as Data)
        guard let stamped = stamp.data else { gate(false, "stamp the test photo: \(stamp.problem ?? "?")"); continue }
        let original = dir.appendingPathComponent("original-\(orientation).heic"), edited = dir.appendingPathComponent("edited-\(orientation).heic")
        try! stamped.write(to: original)
        var e = PhotoEdits(); e.exposureEV = 0.5; e.crop = .init(x: 0, y: 0, width: 0.5, height: 1)
        let bytes = (try? ReviewRenderer.render(e, from: original, to: edited, type: .heic)) ?? -1
        let before = SetupRecord.readFields(from: stamped), after = SetupRecord.readFields(from: (try? Data(contentsOf: edited)) ?? Data())
        let props = CGImageSourceCreateWithURL(edited as CFURL, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] } ?? [:]
        let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0, h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        let o = props[kCGImagePropertyOrientation] as? Int ?? 1
        // Upright size: 400x300 (orientation 1) or 300x400 (orientation 6); the crop keeps the left half.
        let (uw, uh) = orientation == 6 ? (H, W) : (W, H)
        gate(bytes > 0 && !before.fields.isEmpty && after.fields == before.fields && after.caption == before.caption
             && after.framingFields == before.framingFields,
             "orientation \(orientation): setup record kept (\(after.fields.count) of \(before.fields.count) fields, caption \(after.caption == before.caption ? "same" : "DIFFERENT"), \(bytes) bytes)")
        gate(w == uw / 2 && h == uh && o == 1, "orientation \(orientation): saved upright \(w)x\(h), orientation \(o) (expected \(uw / 2)x\(uh), 1)")
    }
}

print(failures == 0 ? "\nALL GATES PASSED" : "\n\(failures) GATE(S) FAILED")
exit(failures == 0 ? 0 : 1)
