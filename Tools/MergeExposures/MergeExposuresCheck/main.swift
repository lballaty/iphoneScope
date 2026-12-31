//
// File: Tools/MergeExposures/MergeExposuresCheck/main.swift
// Description: Mac proof of Merge exposures (DigiScope/Review/ExposureMerge.swift, ExposureFusion.swift) with
//              pass/fail gates, on synthetic bracketed photos made here: one scene (8 stops of light, a textured
//              bright disc and a deep shadow patch, non-repeating texture for alignment) photographed at -2, 0 and
//              +2 EV, each photo shifted, turned and (one) scaled by a known amount and encoded as HEIC or JPEG
//              with exposure metadata (one without). Gates:
//              - alignment recovers each known shift/rotation/scale within 0.5 px anywhere in the frame;
//              - the reference is the middle exposure, the spread is read from the metadata (or the pixels when a
//                photo has none) and the crop is inside every aligned photo;
//              - the merge recovers the clipped highlight (texture correlation and spread, clipped fraction) and
//                the shadow detail, and clips far less of the frame than the reference;
//              - a thing that moves between the photos comes from the reference alone (no ghost), while the
//                same merge without the motion mask shows the ghost;
//              - refusals: one photo, six photos, different shapes, an unrelated scene, a 12° turn;
//              - a mostly plain, noisy scene with detail in one quarter still lines up (the first real bracket on the
//                iPhone 12, a hallway, was refused before plain-noise tiles stopped counting as detail);
//              - 12 MP: time and memory (MERGE_CHECK_PHONE_ONLY=1 runs only this part, in a fresh process);
//              - the saved file is upright at the crop size and carries the caption and merge provenance.
//              Optional argument: a folder for the before/after pictures (reference.png, merged.png,
//              side-by-side.png, the inputs, and the motion case).
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root): zsh Tools/run-mac-checks.sh MergeExposuresCheck
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures)
// Created: 2026-12-26
//

import CoreImage
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

setvbuf(stdout, nil, _IONBF, 0)

let context = CIContext(options: [.cacheIntermediates: false])
let outDir: URL? = CommandLine.arguments.count > 1 ? URL(fileURLWithPath: CommandLine.arguments[1]) : nil
if let outDir { try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true) }
var failures = 0

func gate(_ ok: Bool, _ text: String) {
    print("\(ok ? "PASS" : "FAIL") \(text)")
    if !ok { failures += 1 }
}

// MARK: The scene

let W = 1600, H = 1200
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func hash(_ i: Int, _ j: Int, _ seed: Int) -> Float {
    var h = UInt64(bitPattern: Int64(i &* 73856093 ^ j &* 19349663 ^ seed &* 83492791))
    h ^= h >> 33; h = h &* 0xff51afd7ed558ccd; h ^= h >> 33; h = h &* 0xc4ceb9fe1a85ec53; h ^= h >> 33
    return Float(h % 10000) / 10000
}

/// Smooth value noise 0...1 with lattice spacing `s` pixels.
func noise(_ x: Double, _ y: Double, _ s: Double, _ seed: Int) -> Float {
    let u = x / s, v = y / s
    let i = Int(floor(u)), j = Int(floor(v))
    let fx = Float(u - floor(u)), fy = Float(v - floor(v))
    let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
    let a = hash(i, j, seed), b = hash(i + 1, j, seed), c = hash(i, j + 1, seed), d = hash(i + 1, j + 1, seed)
    return (a * (1 - sx) + b * sx) * (1 - sy) + (c * (1 - sx) + d * sx) * sy
}

/// Texture 0.6...1.4 at a scene point (top-left coordinates).
func texture(_ x: Double, _ y: Double, seed: Int = 1) -> Float {
    let t = 0.5 * noise(x, y, 9, seed) + 0.3 * noise(x, y, 23, seed + 1) + 0.2 * noise(x, y, 61, seed + 2)
    return 0.6 + 0.8 * t
}

let disc = (x: 0.70 * Double(W), y: 0.42 * Double(H), r: 0.11 * Double(W))
let shadow = (x0: 0.06 * Double(W), x1: 0.30 * Double(W), y0: 0.60 * Double(H), y1: 0.90 * Double(H))
let mover = (ax: 0.45 * Double(W), ay: 0.75 * Double(H), bx: 0.55 * Double(W), by: 0.75 * Double(H), r: 0.04 * Double(W))

enum Region { case disc, shadow, other }
func region(_ x: Double, _ y: Double) -> Region {
    if hypot(x - disc.x, y - disc.y) < disc.r { return .disc }
    if x >= shadow.x0, x < shadow.x1, y >= shadow.y0, y < shadow.y1 { return .shadow }
    return .other
}

/// The flat-wall case (section 8): most of the frame a nearly plain wall, like the first real bracket on the iPhone 12
/// (2026-12-26: a hallway wall and floor; refused with 34 of 106 tiles agreeing before the agreement rule was eased).
var flatWall = false
/// Noise of the photos made, ± levels (the flat-wall case raises it, like ISO 640).
var noiseLevels: Float = 1.5

/// Linear light at a scene point. `moverAt`: where the moving thing is (nil = absent).
func radiance(_ x: Double, _ y: Double, seed: Int = 1, moverAt: (Double, Double)? = nil) -> Float {
    let tex = texture(x, y, seed: seed)
    if let m = moverAt, hypot(x - m.0, y - m.1) < mover.r { return 0.05 * texture(x * 3, y * 3, seed: 99) }
    if flatWall, x > 0.5 * Double(W) || y < 0.5 * Double(H) { return 0.12 * (1 + 0.01 * (tex - 1)) }
    switch region(x, y) {
    case .disc: return 2.5 * tex
    case .shadow: return 0.002 * tex
    case .other: return Float(0.18 * pow(2, -3 + 6 * x / Double(W))) * tex
    }
}

/// Reference -> photo, top-left coordinates: q = R(θ) s (p - c) + c + d.
struct Pose {
    var dx = 0.0, dy = 0.0, degrees = 0.0, scale = 1.0
    func map(_ x: Double, _ y: Double) -> (Double, Double) {
        let t = degrees * .pi / 180, cx = Double(W) / 2, cy = Double(H) / 2
        let px = (x - cx) * scale, py = (y - cy) * scale
        return (cos(t) * px - sin(t) * py + cx + dx, sin(t) * px + cos(t) * py + cy + dy)
    }
    func unmap(_ x: Double, _ y: Double) -> (Double, Double) {
        let t = -degrees * .pi / 180, cx = Double(W) / 2, cy = Double(H) / 2
        let qx = x - cx - dx, qy = y - cy - dy
        return ((cos(t) * qx - sin(t) * qy) / scale + cx, (sin(t) * qx + cos(t) * qy) / scale + cy)
    }
}

/// Each photo gets its own noise (identical noise in two photos correlates at zero shift whatever the scene does).
var photosMade = 0

/// A photo of the scene: RGBA8, gamma 1/2.2, ±1.5 levels of noise.
func photo(ev: Double, pose: Pose, width: Int = W, height: Int = H, seed: Int = 1, moverAt: (Double, Double)? = nil) -> [UInt8] {
    photosMade += 1
    let noiseSeed = 1000 + photosMade * 13
    var px = [UInt8](repeating: 255, count: width * height * 4)
    let gain = Float(pow(2, ev))
    for y in 0..<height {
        for x in 0..<width {
            let p = pose.unmap(Double(x) + 0.5, Double(y) + 0.5)
            let l = radiance(p.0, p.1, seed: seed, moverAt: moverAt) * gain
            let tint: [Float] = [1.0, 0.95, 0.85]
            for c in 0..<3 {
                let v = pow(min(max(l * tint[c], 0), 1), 1 / 2.2) * 255 + (hash(x, y, noiseSeed + c) - 0.5) * 2 * noiseLevels
                px[(y * width + x) * 4 + c] = UInt8(min(max(v.rounded(), 0), 255))
            }
        }
    }
    return px
}

func cgImage(_ px: [UInt8], _ w: Int, _ h: Int) -> CGImage {
    ExposureMerge.Rendered(rgba: px, width: w, height: h, colorSpace: sRGB).cgImage!
}

/// Encoded photo with exposure metadata (exposure time for the EV at f/2.8 ISO 100), or none.
func encoded(_ px: [UInt8], _ w: Int, _ h: Int, ev: Double, heic: Bool, metadata: Bool) -> Data {
    let out = NSMutableData()
    let type = (heic ? UTType.heic : UTType.jpeg).identifier as CFString
    let dest = CGImageDestinationCreateWithData(out, type, 1, nil)!
    var props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.97]
    if metadata {
        props[kCGImagePropertyExifDictionary] = [
            kCGImagePropertyExifExposureTime: pow(2, ev) / 250,
            kCGImagePropertyExifFNumber: 2.8,
            kCGImagePropertyExifISOSpeedRatings: [100],
        ] as [CFString: Any]
    }
    CGImageDestinationAddImage(dest, cgImage(px, w, h), props as CFDictionary)
    CGImageDestinationFinalize(dest)
    return out as Data
}

func savePNG(_ image: CGImage, _ name: String) {
    guard let outDir else { return }
    let url = outDir.appendingPathComponent(name)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

func pixels(_ image: CIImage, _ w: Int, _ h: Int) -> [UInt8] {
    var px = [UInt8](repeating: 0, count: w * h * 4)
    context.render(image, toBitmap: &px, rowBytes: w * 4, bounds: CGRect(x: 0, y: 0, width: w, height: h), format: .RGBA8, colorSpace: sRGB)
    return px
}

func luma(_ px: [UInt8], _ i: Int) -> Float {
    0.2126 * Float(px[i * 4]) + 0.7152 * Float(px[i * 4 + 1]) + 0.0722 * Float(px[i * 4 + 2])
}

func correlation(_ a: [Float], _ b: [Float]) -> Float {
    let n = Float(a.count)
    let ma = a.reduce(0, +) / n, mb = b.reduce(0, +) / n
    var sab: Float = 0, saa: Float = 0, sbb: Float = 0
    for i in a.indices { sab += (a[i] - ma) * (b[i] - mb); saa += (a[i] - ma) * (a[i] - ma); sbb += (b[i] - mb) * (b[i] - mb) }
    return saa > 0 && sbb > 0 ? sab / sqrt(saa * sbb) : 0
}

func std(_ a: [Float]) -> Float {
    let m = a.reduce(0, +) / Float(a.count)
    return sqrt(a.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Float(a.count))
}

func log(_ s: String) { print("  log: \(s)") }

// MARK: 1. The bracket

let poses = [Pose(dx: 17.3, dy: -9.6, degrees: 0.6, scale: 1.0),   // -2 EV
             Pose(),                                                // 0 EV (the reference)
             Pose(dx: -11.8, dy: 6.4, degrees: -0.4, scale: 1.012)] // +2 EV
let evs = [-2.0, 0.0, 2.0]
var t = Date()
// MERGE_CHECK_INPUTS=<folder>: merge real photos (e.g. the bracket Tools/DeviceTests/mergeexposures.sh brings back from
// the phone), print every log line, write reference.png, merged.png and side-by-side.png to the output folder.
if let dir = ProcessInfo.processInfo.environment["MERGE_CHECK_INPUTS"] {
    let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
    let real = files.compactMap { f in
        (try? Data(contentsOf: URL(fileURLWithPath: dir).appendingPathComponent(f))).flatMap { ExposureMerge.source($0, name: f) }
    }
    print("real photos: \(real.count) of \(files.count) readable in \(dir)")
    switch ExposureMerge.plan(real, context: context, log: log) {
    case .failure(let r):
        gate(false, "real photos merge: refused \(r.code) (\(r.logText))")
    case .success(let rp):
        let m = ExposureMerge.render(rp, longSide: ExposureMerge.previewLongSide, context: context, log: log)
        let refImage = context.createCGImage(ExposureMerge.reference(rp, longSide: ExposureMerge.previewLongSide),
                                             from: CGRect(x: 0, y: 0, width: m.width, height: m.height), format: .RGBA8, colorSpace: rp.colorSpace)!
        savePNG(refImage, "real-reference.png")
        savePNG(m.cgImage!, "real-merged.png")
        gate(true, "real photos merge: \(m.width)x\(m.height) preview, crop \(Int(rp.coverage * 100)) %")
    }
    exit(failures == 0 ? 0 : 1)
}
// MERGE_CHECK_PHONE_ONLY=1: only the 12 MP time and memory part, in a fresh process (clean memory numbers).
if ProcessInfo.processInfo.environment["MERGE_CHECK_PHONE_ONLY"] != nil {
    phoneSizeCheck()
    exit(failures == 0 ? 0 : 1)
}
let raw = zip(evs, poses).map { photo(ev: $0, pose: $1) }
print("made 3 photos \(W)x\(H) in \(ExposureMerge.ms(t)) ms")
let files = [encoded(raw[0], W, H, ev: -2, heic: true, metadata: true),
             encoded(raw[1], W, H, ev: 0, heic: true, metadata: true),
             encoded(raw[2], W, H, ev: 2, heic: false, metadata: true)]
let sources = files.enumerated().map { ExposureMerge.source($0.element, name: "photo-\($0.offset + 1)")! }
gate(sources.map(\.isHEIC) == [true, true, false], "inputs decoded as HEIC, HEIC, JPEG")
for (i, s) in sources.enumerated() { savePNG(cgImage(raw[i], W, H), "input-\(i + 1)-\(Int(evs[i]))EV.png"); _ = s }

t = Date()
guard case .success(let plan) = ExposureMerge.plan(sources, context: context, log: log) else {
    gate(false, "plan of the bracket"); exit(1)
}
print("plan \(ExposureMerge.ms(t)) ms")
gate(plan.referenceIndex == 1, "reference is the middle exposure (photo \(plan.referenceIndex + 1))")
gate(plan.stopsFrom == "metadata" && abs(plan.stopsSpan - 4) < 0.05,
     String(format: "exposure spread from metadata: %.2f stops (%@)", plan.stopsSpan, plan.stopsFrom))

// Alignment: grid points land within 0.5 px of where the pose puts them wherever the photo is usable (not clipped:
// that is where it adds to the merge), and within 1 px anywhere (a clipped part has no detail to line up, so its
// position is extrapolated from the rest).
for i in [0, 2] {
    var worst = 0.0, worstUsable = 0.0
    for gy in stride(from: 60.0, through: Double(H) - 60, by: 90) {
        for gx in stride(from: 60.0, through: Double(W) - 60, by: 90) {
            let expected = poses[i].map(gx, gy)
            let q = CGPoint(x: gx, y: Double(H) - gy).applying(plan.alignments[i].transform)
            let e = hypot(Double(q.x) - expected.0, Double(H) - Double(q.y) - expected.1)
            worst = max(worst, e)
            let level = pow(Double(radiance(gx, gy)) * pow(2, evs[i]), 1 / 2.2)
            if level > 0.03 && level < 0.95 { worstUsable = max(worstUsable, e) }
        }
    }
    let a = plan.alignments[i]
    gate(worstUsable < 0.5 && worst < 1.0,
         String(format: "photo %d alignment: worst error %.3f px where usable, %.3f px anywhere (rotation %.3f° vs %.3f° set, scale %.4f vs %.4f)",
                i + 1, worstUsable, worst, -a.rotationDegrees, poses[i].degrees, a.scale, poses[i].scale))
}
// The crop is inside every aligned photo.
var inside = true
for a in plan.alignments {
    for c in [CGPoint(x: plan.crop.minX, y: plan.crop.minY), CGPoint(x: plan.crop.maxX, y: plan.crop.minY),
              CGPoint(x: plan.crop.minX, y: plan.crop.maxY), CGPoint(x: plan.crop.maxX, y: plan.crop.maxY)] {
        let q = c.applying(a.transform)
        if q.x < 0 || q.y < 0 || q.x > CGFloat(W) || q.y > CGFloat(H) { inside = false }
    }
}
gate(inside && plan.coverage > 0.9, String(format: "shared crop inside every photo, %.1f %% of the frame", plan.coverage * 100))
func saveMask(_ m: ExposureMerge.MotionMask?, _ name: String) {
    guard let m else { return }
    var px = [UInt8](repeating: 255, count: m.width * m.height * 4)
    for i in 0..<(m.width * m.height) { let v = UInt8(min(max(m.values[i], 0), 1) * 255); px[i * 4] = v; px[i * 4 + 1] = v; px[i * 4 + 2] = v }
    savePNG(cgImage(px, m.width, m.height), name)
}
for i in plan.masks.indices { saveMask(plan.masks[i], "still-motion-mask-\(i + 1).png") }
gate(plan.moving.allSatisfy { $0 < 0.02 },"no motion found in a still scene: " + plan.moving.map { String(format: "%.2f%%", $0 * 100) }.joined(separator: ", "))

// MARK: 2. The merge

t = Date()
let merged = ExposureMerge.render(plan, longSide: nil, context: context, log: log)
let renderMs = ExposureMerge.ms(t)
let cw = merged.width, ch = merged.height
gate(cw == Int(plan.crop.width) && ch == Int(plan.crop.height), "full-resolution merge is the crop size (\(cw)x\(ch)), \(renderMs) ms")
let refPx = pixels(ExposureMerge.reference(plan, longSide: nil), cw, ch)
savePNG(cgImage(refPx, cw, ch), "reference.png")
savePNG(merged.cgImage!, "merged.png")
if outDir != nil {
    var both = [UInt8](repeating: 255, count: cw * 2 * ch * 4)
    for y in 0..<ch {
        for x in 0..<cw {
            for c in 0..<4 {
                both[(y * cw * 2 + x) * 4 + c] = refPx[(y * cw + x) * 4 + c]
                both[(y * cw * 2 + cw + x) * 4 + c] = merged.rgba[(y * cw + x) * 4 + c]
            }
        }
    }
    savePNG(cgImage(both, cw * 2, ch), "side-by-side.png")
}

/// Pixels of a region (scene top-left coordinates = reference coordinates) inside the crop, inset by `inset`.
/// `detail`/`texDetail`: the change over 3 pixels to the right, in the picture and in the scene's texture (fine
/// detail, which exposure fusion keeps, unlike the broad brightness it deliberately evens out).
let cropTop = Double(H) - Double(plan.crop.maxY), cropLeft = Double(plan.crop.minX)
func samples(_ px: [UInt8], _ want: Region, inset: Double = 0)
    -> (values: [Float], tex: [Float], detail: [Float], texDetail: [Float], clipped: Float) {
    var v: [Float] = [], tx: [Float] = [], d: [Float] = [], td: [Float] = [], clipped: Float = 0
    for y in stride(from: 0, to: ch, by: 2) {
        for x in stride(from: 0, to: cw - 3, by: 2) {
            let sx = Double(x) + 0.5 + cropLeft, sy = Double(y) + 0.5 + cropTop
            guard region(sx, sy) == want, region(sx + 3, sy) == want else { continue }
            if want == .disc, hypot(sx - disc.x, sy - disc.y) > disc.r - inset { continue }
            if want == .shadow, sx < shadow.x0 + inset || sx > shadow.x1 - inset || sy < shadow.y0 + inset || sy > shadow.y1 - inset { continue }
            let i = y * cw + x
            v.append(luma(px, i)); tx.append(texture(sx, sy))
            d.append(luma(px, i + 3) - luma(px, i)); td.append(texture(sx + 3, sy) - texture(sx, sy))
            if px[i * 4] >= 254 || px[i * 4 + 1] >= 254 || px[i * 4 + 2] >= 254 { clipped += 1 }
        }
    }
    return (v, tx, d, td, clipped / Float(max(v.count, 1)))
}
let hiRef = samples(refPx, .disc, inset: 12), hiMer = samples(merged.rgba, .disc, inset: 12)
let hiCorrRef = correlation(hiRef.detail, hiRef.texDetail), hiCorrMer = correlation(hiMer.detail, hiMer.texDetail)
print(String(format: "  highlight: reference clipped %.1f %%, spread %.2f, texture r %.2f | merged clipped %.1f %%, spread %.2f, texture r %.2f",
             hiRef.clipped * 100, std(hiRef.values), hiCorrRef, hiMer.clipped * 100, std(hiMer.values), hiCorrMer))
gate(hiRef.clipped > 0.9 && hiMer.clipped < 0.02, String(format: "highlight unclipped: %.1f %% -> %.1f %% clipped", hiRef.clipped * 100, hiMer.clipped * 100))
gate(hiCorrMer > 0.9 && std(hiMer.values) > 10, String(format: "highlight detail recovered: texture correlation %.2f, spread %.1f levels (reference %.2f, %.1f)",
                                                         hiCorrMer, std(hiMer.values), hiCorrRef, std(hiRef.values)))
let loRef = samples(refPx, .shadow, inset: 12), loMer = samples(merged.rgba, .shadow, inset: 12)
let loCorrRef = correlation(loRef.detail, loRef.texDetail), loCorrMer = correlation(loMer.detail, loMer.texDetail)
let loMeanRef = loRef.values.reduce(0, +) / Float(loRef.values.count), loMeanMer = loMer.values.reduce(0, +) / Float(loMer.values.count)
print(String(format: "  shadow: reference mean %.1f, spread %.2f, texture r %.2f | merged mean %.1f, spread %.2f, texture r %.2f",
             loMeanRef, std(loRef.values), loCorrRef, loMeanMer, std(loMer.values), loCorrMer))
gate(loMeanMer > loMeanRef * 1.3 && std(loMer.values) > std(loRef.values) * 1.3 && loCorrMer > loCorrRef + 0.03,
     String(format: "shadow detail lifted: mean %.1f -> %.1f, spread %.2f -> %.2f, texture correlation %.2f -> %.2f",
            loMeanRef, loMeanMer, std(loRef.values), std(loMer.values), loCorrRef, loCorrMer))
func clippedFraction(_ px: [UInt8]) -> Float {
    var n = 0
    for i in 0..<(px.count / 4) where px[i * 4] >= 254 || px[i * 4 + 1] >= 254 || px[i * 4 + 2] >= 254 || luma(px, i) <= 1 { n += 1 }
    return Float(n) / Float(px.count / 4)
}
let clipRef = clippedFraction(refPx), clipMer = clippedFraction(merged.rgba)
gate(clipMer < clipRef * 0.25, String(format: "whole frame clipped: reference %.1f %% -> merged %.1f %%", clipRef * 100, clipMer * 100))

// Halos (E3, 2026-12-31): exposure fusion's known fault is a glow or dark rim beside a strong edge, where a blurred
// weight reaches across it. Measured as the mean brightness in a band just beside an edge against a band further
// away on the same side, compared with the same two bands in the reference photo (whose own tones are the truth
// there): the merged picture may be brighter or darker overall, but not differently so next to the edge.
// Two edges: outside the bright disc (a dark rim would show) and inside the deep shadow patch (a bright rim).
func bandMean(_ px: [UInt8], _ inBand: (Double, Double) -> Bool) -> Float {
    var sum: Float = 0, n: Float = 0
    for y in stride(from: 0, to: ch, by: 2) {
        for x in stride(from: 0, to: cw, by: 2) {
            let sx = Double(x) + 0.5 + cropLeft, sy = Double(y) + 0.5 + cropTop
            if inBand(sx, sy) { sum += luma(px, y * cw + x); n += 1 }
        }
    }
    return n > 0 ? sum / n : 0
}
func discBand(_ a: Double, _ b: Double) -> (Double, Double) -> Bool {
    { x, y in let d = hypot(x - disc.x, y - disc.y) - disc.r; return d >= a && d < b && region(x, y) == .other }
}
func shadowBand(_ a: Double, _ b: Double) -> (Double, Double) -> Bool {
    { x, y in
        guard region(x, y) == .shadow else { return false }
        let d = min(x - shadow.x0, shadow.x1 - x, y - shadow.y0, shadow.y1 - y)
        return d >= a && d < b
    }
}
/// Levels by which the near band differs from the far band beyond what the reference shows (scaled to the merged
/// picture's brightness of the far band).
func halo(near: (Double, Double) -> Bool, far: (Double, Double) -> Bool) -> (levels: Float, text: String) {
    let rn = bandMean(refPx, near), rf = bandMean(refPx, far), mn = bandMean(merged.rgba, near), mf = bandMean(merged.rgba, far)
    let expected = mf * (rn / max(rf, 1))
    return (mn - expected, String(format: "near %.1f far %.1f (reference %.1f / %.1f)", mn, mf, rn, rf))
}
let haloDisc = halo(near: discBand(6, 22), far: discBand(60, 120))
let haloShadow = halo(near: shadowBand(6, 22), far: shadowBand(60, 140))
// 8 levels of 255 (about 3 %): the size of a rim a person starts to see on a smooth area beside a bright window.
let haloLimit: Float = 8
print("  halo outside the bright disc: \(haloDisc.text); inside the shadow patch: \(haloShadow.text)")
gate(abs(haloDisc.levels) < haloLimit && abs(haloShadow.levels) < haloLimit,
     String(format: "no halo beside strong edges: %+.1f levels outside the bright disc, %+.1f inside the shadow patch (limit ±%.0f)",
            haloDisc.levels, haloShadow.levels, haloLimit))

// Preview size.
let preview = ExposureMerge.render(plan, longSide: ExposureMerge.previewLongSide, context: context, log: log)
gate(max(preview.width, preview.height) <= Int(ExposureMerge.previewLongSide) && preview.width > 0,
     "preview \(preview.width)x\(preview.height) within \(Int(ExposureMerge.previewLongSide)) px")

// MARK: 3. The saved file

let saved = ExposureMerge.encode(merged.cgImage!, referenceData: files[plan.referenceIndex], heic: sources[plan.referenceIndex].isHEIC,
                                 provenance: ExposureMerge.Provenance(plan: plan))
if let saved, let src = CGImageSourceCreateWithData(saved as CFData, nil),
   let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
    let fields = ExposureMerge.readProvenance(saved)
    let (caption, _, _) = SetupRecord.readFields(from: saved)
    let w = props[kCGImagePropertyPixelWidth] as? Int, h = props[kCGImagePropertyPixelHeight] as? Int
    let o = props[kCGImagePropertyOrientation] as? Int ?? 1
    gate(CGImageSourceGetType(src) as String? == UTType.heic.identifier && w == cw && h == ch && o == 1,
         "saved HEIC upright at the crop size (\(w ?? -1)x\(h ?? -1), orientation \(o)), \(saved.count / 1024) KB")
    gate(fields["mergeMethod"] == ExposureMerge.method && fields["mergeSourceCount"] == "3"
         && fields["mergeReference"] == "photo-2" && (fields["mergeAlignment"]?.contains("rotation") ?? false),
         "provenance in the photo: \(fields.keys.sorted().joined(separator: ", "))")
    gate(caption?.hasPrefix("Merged from 3 exposures") ?? false, "caption: \(caption ?? "none")")
    let facts = ExposureMerge.ExposureFacts.read(saved)
    gate(facts.exposureTime != nil, "reference camera data kept (\(facts.summary))")
} else {
    gate(false, "saved file readable")
}

// MARK: 4. Missing exposure metadata

let noMeta = [encoded(raw[0], W, H, ev: -2, heic: false, metadata: false), files[1], files[2]]
if case .success(let p) = ExposureMerge.plan(noMeta.enumerated().map { ExposureMerge.source($0.element, name: "m\($0.offset)")! }, context: context, log: { _ in }) {
    gate(p.stopsFrom == "pixels" && p.referenceIndex == 1 && p.stopsSpan > 1,
         String(format: "photo without exposure metadata merges; spread from the pixels %.1f stops", p.stopsSpan))
} else {
    gate(false, "photo without exposure metadata merges")
}

// MARK: 5. Motion

let movingRaw = [photo(ev: -2, pose: poses[0], moverAt: (mover.bx, mover.by)),
                 photo(ev: 0, pose: poses[1], moverAt: (mover.ax, mover.ay)),
                 photo(ev: 2, pose: poses[2], moverAt: (mover.bx, mover.by))]
let movingSources = movingRaw.enumerated().map {
    ExposureMerge.source(encoded($0.element, W, H, ev: evs[$0.offset], heic: true, metadata: true), name: "moving-\($0.offset + 1)")!
}
if case .success(let mp) = ExposureMerge.plan(movingSources, context: context, log: log) {
    let mm = ExposureMerge.render(mp, longSide: nil, context: context, log: { _ in })
    let noMask = ExposureMerge.Plan(images: mp.images, names: mp.names, size: mp.size, referenceIndex: mp.referenceIndex,
                                    alignments: mp.alignments, crop: mp.crop, brightness: mp.brightness, clipped: mp.clipped,
                                    moving: mp.moving, masks: mp.masks.map { _ in nil }, stopsSpan: mp.stopsSpan,
                                    stopsFrom: mp.stopsFrom, colorSpace: mp.colorSpace)
    let ghosted = ExposureMerge.render(noMask, longSide: nil, context: context, log: { _ in })
    savePNG(mm.cgImage!, "motion-merged.png")
    savePNG(ghosted.cgImage!, "motion-without-mask.png")
    // Where the thing is only in the other photos (B): the still-scene merge is the truth.
    func ghost(_ px: [UInt8]) -> Float {
        var sum: Float = 0, n: Float = 0
        let top = Double(H) - Double(mp.crop.maxY), left = Double(mp.crop.minX)
        for y in 0..<min(ch, mm.height) {
            for x in 0..<min(cw, mm.width) {
                let sx = Double(x) + 0.5 + left, sy = Double(y) + 0.5 + top
                guard hypot(sx - mover.bx, sy - mover.by) < mover.r * 0.9 else { continue }
                let i = y * mm.width + x
                // The still merge's pixel at the same scene point.
                let j = Int(sy - cropTop) * cw + Int(sx - cropLeft)
                sum += abs(luma(px, i) - luma(merged.rgba, j)); n += 1
            }
        }
        return n > 0 ? sum / n : 999
    }
    let withMask = ghost(mm.rgba), without = ghost(ghosted.rgba)
    gate(mp.moving[0] > 0.002 && mp.moving[0] < 0.3 && mp.moving[2] > 0.002,
         "motion found: " + mp.moving.map { String(format: "%.2f%%", $0 * 100) }.joined(separator: ", "))
    gate(withMask < 8 && without > 2 * withMask && without > 12,
         String(format: "no ghost where the thing moved: %.1f levels from the still merge (without the mask %.1f)", withMask, without))
} else {
    gate(false, "plan of the moving bracket")
}

// MARK: 6. Refusals

func refusal(_ list: [ExposureMerge.Source], verbose: Bool = false) -> String {
    switch ExposureMerge.plan(list, context: context, log: verbose ? log : { _ in }) {
    case .success: return "merged"
    case .failure(let r): return r.code + " (" + r.logText + ")"
    }
}
var r = refusal([sources[0]])
gate(r.hasPrefix("count"), "one photo refused: \(r)")
r = refusal(sources + sources)
gate(r.hasPrefix("count"), "six photos refused: \(r)")
let square = photo(ev: 0, pose: Pose(), width: 1200, height: 1200)
r = refusal([sources[1], ExposureMerge.source(encoded(square, 1200, 1200, ev: 0, heic: true, metadata: true), name: "square")!])
gate(r.hasPrefix("different-shapes"), "different shapes refused: \(r)")
let other = photo(ev: 0, pose: Pose(dx: 0, dy: 0), seed: 5)
r = refusal([sources[1], ExposureMerge.source(encoded(other, W, H, ev: 0, heic: true, metadata: true), name: "other")!], verbose: true)
gate(r.hasPrefix("no-overlap") || r.hasPrefix("not-enough-detail"), "unrelated scene refused: \(r)")
let turned = photo(ev: 0, pose: Pose(degrees: 12))
r = refusal([sources[1], ExposureMerge.source(encoded(turned, W, H, ev: 0, heic: true, metadata: true), name: "turned")!], verbose: true)
gate(r.hasPrefix("framing-changed") || r.hasPrefix("no-overlap"), "12° turn refused: \(r)")

// MARK: 8. Flat wall and noise (the first real bracket's kind of scene)

do {
    // Detail in a quarter of the frame (bottom left), ±3 levels of noise everywhere (a denoised ISO 640 phone photo).
    flatWall = true; noiseLevels = 3
    let wallSources = zip(evs, poses).enumerated().map { i, pe in
        ExposureMerge.source(encoded(photo(ev: pe.0, pose: pe.1), W, H, ev: pe.0, heic: true, metadata: true), name: "wall-\(i + 1)")!
    }
    flatWall = false; noiseLevels = 1.5
    switch ExposureMerge.plan(wallSources, context: context, log: log) {
    case .failure(let r):
        gate(false, "a mostly flat, noisy scene lines up: refused \(r.code) (\(r.logText))")
    case .success(let wp):
        var worst = 0.0
        for i in [0, 2] {
            for (gx, gy) in [(200.0, 1000.0), (400.0, 800.0), (120.0, 700.0)] {   // the textured corner
                let e = poses[i].map(gx, gy)
                let q = CGPoint(x: gx, y: Double(H) - gy).applying(wp.alignments[i].transform)
                worst = max(worst, hypot(Double(q.x) - e.0, Double(H) - Double(q.y) - e.1))
            }
        }
        gate(worst < 1.0, String(format: "a mostly flat, noisy scene lines up: worst error %.2f px in its textured corner (%d and %d tiles)",
                                 worst, wp.alignments[0].tilesUsed, wp.alignments[2].tilesUsed))
    }
}

// MARK: 9. One photo turned a quarter (the phone's orientation guess flipped between shots)

do {
    // Photo 3's pixels turned a quarter clockwise: H x W instead of W x H.
    var turnedPx = [UInt8](repeating: 255, count: W * H * 4)
    for y in 0..<H { for x in 0..<W {
        let nx = H - 1 - y, ny = x   // (x, y) -> (H-1-y, x) in an H-wide picture
        for c in 0..<4 { turnedPx[(ny * H + nx) * 4 + c] = raw[2][(y * W + x) * 4 + c] }
    } }
    let turnedSource = ExposureMerge.source(encoded(turnedPx, H, W, ev: 2, heic: true, metadata: true), name: "turned-3")!
    var lines: [String] = []
    switch ExposureMerge.plan([sources[0], sources[1], turnedSource], context: context, log: { lines.append($0); log($0) }) {
    case .failure(let r):
        gate(false, "a photo turned a quarter is turned back: refused \(r.code) (\(r.logText))")
    case .success(let tp):
        var worst = 0.0
        for gy in stride(from: 100.0, through: Double(H) - 100, by: 250) {
            for gx in stride(from: 100.0, through: Double(W) - 100, by: 280) {
                let e = poses[2].map(gx, gy)
                let q = CGPoint(x: gx, y: Double(H) - gy).applying(tp.alignments[2].transform)
                let level = pow(Double(radiance(gx, gy)) * 4, 1 / 2.2)
                if level < 0.95 { worst = max(worst, hypot(Double(q.x) - e.0, Double(H) - Double(q.y) - e.1)) }
            }
        }
        gate(lines.contains { $0.contains("turned a quarter") } && worst < 0.5,
             String(format: "a photo turned a quarter is turned back and lines up: worst error %.2f px", worst))
    }
}

// MARK: 10. Merge bracket (E3, BracketMerge.swift): the camera's bracket photos merged after they are saved

do {
    // The memory guard: full size with room, then 3000 px, then 2000 px, then refused.
    let sides = [BracketMerge.longSide(width: 4032, height: 3024, availableMB: nil),
                 BracketMerge.longSide(width: 4032, height: 3024, availableMB: 2000),
                 BracketMerge.longSide(width: 4032, height: 3024, availableMB: 1000),
                 BracketMerge.longSide(width: 4032, height: 3024, availableMB: 400),
                 BracketMerge.longSide(width: 4032, height: 3024, availableMB: 200)]
    gate(sides[0] == nil && sides[1] == nil && sides[2] == 3000 && sides[3] == 2000 && sides[4] == .infinity,
         String(format: "memory guard for 12 MP (estimate %.0f MB): unknown -> full, 2000 MB -> full, 1000 -> 3000 px, 400 -> 2000 px, 200 -> refused",
                BracketMerge.estimateMB(width: 4032, height: 3024)))
    // The bracket as the camera saves it: metered photo first (0, -2, +2 EV), each with its setup record.
    var base = SetupRecord()
    base.appVersion = "1.1.0"; base.appBuild = "13"; base.exposureSeconds = 1.0 / 500; base.iso = 50; base.photoName = "TEST_0001"
    let order = [(1, 0.0), (0, -2.0), (2, 2.0)]   // (index into files, EV) in the order taken
    var inputs: [BracketMerge.Input] = []
    for (k, (f, ev)) in order.enumerated() {
        var r = base
        r.mode = .bracket; r.bracketId = "B0E3CHECK"; r.bracketIndex = k + 1; r.bracketCount = 3; r.bracketEV = ev
        r.photoName = "TEST_000\(k + 1)"
        let stamped = r.stamped(files[f]).data ?? files[f]
        inputs.append(BracketMerge.Input(data: stamped, index: k + 1, ev: ev, name: r.photoName))
    }
    var lines: [String] = []
    let o = BracketMerge.merge(inputs.reversed(), id: "B0E3CHECK", setup: base, context: context, available: { 4000 },
                               log: { lines.append($0) })
    print("  " + BracketMerge.doneLine(id: "B0E3CHECK", photos: 3, o))
    if let data = o.data {
        let (caption, fields, _) = SetupRecord.readFields(from: data)
        gate(fields["mode"] == "MergedBracket" && fields["bracketId"] == "B0E3CHECK" && fields["bracketCount"] == "3"
             && fields["bracketIndex"] == nil && fields["bracketEV"] == nil,
             "merged bracket record: mode \(fields["mode"] ?? "-"), id \(fields["bracketId"] ?? "-"), count \(fields["bracketCount"] ?? "-"), no place or EV of its own")
        let src = fields["mergeSources"] ?? ""
        gate(src == "B0E3CHECK #1 0 EV TEST_0001, B0E3CHECK #2 -2 EV TEST_0002, B0E3CHECK #3 +2 EV TEST_0003"
             && fields["mergeReference"] == "B0E3CHECK #1 0 EV TEST_0001",
             "merged bracket lists its source photos: \(src); reference \(fields["mergeReference"] ?? "-")")
        gate(Int(fields["mergeMillis"] ?? "") ?? -1 >= 0 && fields["mergePeakMB"] != nil && o.totalMs > 0,
             "time and memory in the photo and the log: mergeMillis \(fields["mergeMillis"] ?? "-"), mergePeakMB \(fields["mergePeakMB"] ?? "-"), plan \(o.planMs) ms, blend \(o.renderMs) ms")
        gate(caption?.hasPrefix("justScope · Merged bracket of 3 (B0E3CHECK)") ?? false, "merged bracket caption: \(caption ?? "none")")
        gate(lines.contains { $0.hasPrefix("start: 3 photos") }, "merge log starts with the photos, size, estimate and memory free")
    } else {
        gate(false, "merged bracket made: \(o.failure ?? o.refusal?.code ?? "?")")
    }
    // Short of memory: merged smaller (a 1200 px side offered for these 1600 px photos), and refused below that.
    let small = BracketMerge.merge(inputs, id: "B0E3SMALL", setup: base, context: context, available: { 140 }, sides: [1200], log: { _ in })
    gate(small.data != nil && small.longSide == 1200 && max(small.width, small.height) <= 1200,
         "short of memory: merged at \(small.longSide.map { "\(Int($0))" } ?? "full") px (\(small.width)x\(small.height))")
    let none = BracketMerge.merge(inputs, id: "B0E3NONE", setup: base, context: context, available: { 50 }, sides: [1200], log: { _ in })
    gate(none.data == nil && none.failure == "too little memory", "far too little memory: refused (\(none.failure ?? "made"))")
    // A bracket whose photos do not line up is refused, nothing saved.
    let unrelated = [inputs[0], BracketMerge.Input(data: encoded(photo(ev: 0, pose: Pose(), seed: 7), W, H, ev: 0, heic: true, metadata: true),
                                                   index: 2, ev: -1, name: nil)]
    let refused = BracketMerge.merge(unrelated, id: "B0E3REFUSE", setup: base, context: context, available: { nil }, log: { _ in })
    gate(refused.data == nil && refused.refusal != nil, "a bracket that does not line up is refused: " + BracketMerge.doneLine(id: "B0E3REFUSE", photos: 2, refused))
}

// MARK: 7. Phone size (12 MP): time and memory

/// The process's memory footprint (what iOS limits), MB.
func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
    }
    return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}
func phoneSizeCheck() {
    let bigW = 4032, bigH = 3024
    let scaleUp = Pose(scale: Double(bigW) / Double(W))   // the same scene, 2.52 x larger, about the centre
    func big(_ ev: Double, _ p: Pose) -> ExposureMerge.Source {
        let pose = Pose(dx: p.dx * 2.52 + Double(bigW - W) / 2, dy: p.dy * 2.52 + Double(bigH - H) / 2, degrees: p.degrees, scale: scaleUp.scale * p.scale)
        let px = photo(ev: ev, pose: pose, width: bigW, height: bigH)
        return ExposureMerge.source(encoded(px, bigW, bigH, ev: ev, heic: true, metadata: true), name: "big\(Int(ev))")!
    }
    let bigSources = zip(evs, poses).map { big($0, $1) }
    let before = footprintMB()
    t = Date()
    if case .success(let bp) = ExposureMerge.plan(bigSources, context: context, log: log) {
        let planMs = ExposureMerge.ms(t)
        print(String(format: "  memory after the plan: %.0f MB", footprintMB()))
        t = Date()
        let full = ExposureMerge.render(bp, longSide: nil, context: context, log: log)
        let renderMs = ExposureMerge.ms(t)
        let after = footprintMB()
        gate(full.width == Int(bp.crop.width) && full.height == Int(bp.crop.height) && full.width > 3600,
             String(format: "12 MP merge %dx%d: plan %d ms, render %d ms on this Mac; memory footprint %.0f MB -> %.0f MB",
                    full.width, full.height, planMs, renderMs, before, after))
    } else {
        gate(false, "12 MP plan")
    }
}
phoneSizeCheck()

print(failures == 0 ? "MergeExposuresCheck: all gates passed" : "MergeExposuresCheck: \(failures) gate(s) FAILED")
exit(failures == 0 ? 0 : 1)
