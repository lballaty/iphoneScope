//
// File: Tools/StabilizeMeasurements/LuckyStackPrototype/main.swift
// Description: Mac prototype of patch-by-patch (local) alignment before averaging ("lucky imaging"), measured
//              against today's Stack on real stack frames. Not part of the app: kept with its numbers in
//              Design/Stabilize-Tremor-and-Shimmer.md, to re-run when new material shows strong shimmer.
//              Compares on a full-resolution 1536 px centre crop: (C) best single frame, (A) today's Stack
//              (PhotoStacker, the app's own code), (B) local-aligned stack (64 px tiles every 32 px, phase
//              correlation against the frames' average shape, smooth shift field, two passes).
//              Metrics: detail in a fine (0.7-1.5 px) and a mid (1.5-3 px) band, with each frame's noise
//              measured from frame differences and removed; leftover tile misalignment; time.
//              Build and run (from the repo root; arguments: folder with stack-frame-<n>-camera.heic, first
//              and last frame number, output folder for grey PNG crops; keep the output out of git):
//                swiftc -O -o /tmp/lucky Tools/StabilizeMeasurements/LuckyStackPrototype/main.swift \
//                  DigiScope/ImageMotionMeter.swift DigiScope/PhotoStacker.swift DigiScope/PhotoTools.swift \
//                  DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift DigiScope/EdgeProtection.swift
//                /tmp/lucky <material folder> 7 18 /tmp/lucky-out
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
//

import CoreImage
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 5, let first = Int(arguments[2]), let last = Int(arguments[3]), last - first >= 2 else {
    print("usage: lucky <folder with stack-frame-<n>-camera.heic> <first n> <last n> <output folder>")
    exit(2)
}
let dir = URL(fileURLWithPath: arguments[1])
let outDir = URL(fileURLWithPath: arguments[4])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
let ctx = CIContext()
let cropSide = 1536
let tile = 64, step = 32
let corr = TileCorrelator(side: tile)

var datas: [Data] = [], images: [CIImage] = []
for n in first...last {
    let url = dir.appendingPathComponent("stack-frame-\(n)-camera.heic")
    guard let d = try? Data(contentsOf: url), let image = PhotoTools.uprightImage(d) else {
        print("cannot read \(url.lastPathComponent)")
        exit(1)
    }
    datas.append(d)
    images.append(image)
}
let keep = max(2, images.count * 3 / 4)
let E = images[0].extent
let crop = CGRect(x: (E.width - CGFloat(cropSide)) / 2, y: (E.height - CGFloat(cropSide)) / 2,
                  width: CGFloat(cropSide), height: CGFloat(cropSide)).integral

func greyCrop(_ img: CIImage) -> [Float] {
    ImageMotionMeter.greyPixels(img.cropped(to: crop).transformed(by: .init(translationX: -crop.minX, y: -crop.minY)),
                                width: cropSide, height: cropSide, context: ctx)
}

// MARK: - Metrics

func blur(_ g: [Float], _ sigma: Float) -> [Float] {
    let r = Int(ceil(sigma * 3))
    var k = (-r...r).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
    let s = k.reduce(0, +)
    k = k.map { $0 / s }
    let n = cropSide
    var t = [Float](repeating: 0, count: n * n), o = t
    for y in 0..<n { for x in 0..<n {
        var a: Float = 0
        for i in -r...r { a += k[i + r] * g[y * n + min(n - 1, max(0, x + i))] }
        t[y * n + x] = a
    } }
    for y in 0..<n { for x in 0..<n {
        var a: Float = 0
        for i in -r...r { a += k[i + r] * t[min(n - 1, max(0, y + i)) * n + x] }
        o[y * n + x] = a
    } }
    return o
}

/// RMS of the fine (0.7-1.5 px) and mid (1.5-3 px) difference-of-Gaussian bands, x1000.
func bandEnergy(_ g: [Float]) -> (fine: Float, mid: Float) {
    let b07 = blur(g, 0.7), b15 = blur(g, 1.5), b3 = blur(g, 3)
    var f: Double = 0, m: Double = 0, c = 0.0
    let n = cropSide, margin = 16
    for y in margin..<(n - margin) { for x in margin..<(n - margin) {
        let i = y * n + x
        let a = Double(b07[i] - b15[i]), b = Double(b15[i] - b3[i])
        f += a * a; m += b * b; c += 1
    } }
    return (Float((f / c).squareRoot() * 1000), Float((m / c).squareRoot() * 1000))
}

// MARK: - Local alignment

/// Shift field of `frame` against `reference` at tile centres: frame(x) = reference(x - d).
struct Field { var g: Int; var dx: [Float]; var dy: [Float] }

func field(_ frame: [Float], _ reference: [Float]) -> Field {
    let n = cropSide, g = (n - tile) / step + 1
    var dx = [Float](repeating: 0, count: g * g), dy = dx, ok = [Bool](repeating: false, count: g * g)
    frame.withUnsafeBufferPointer { f in reference.withUnsafeBufferPointer { r in
        for ty in 0..<g { for tx in 0..<g {
            let a = corr.spectrum(f, width: n, x0: tx * step, y0: ty * step)
            let b = corr.spectrum(r, width: n, x0: tx * step, y0: ty * step)
            if let s = corr.shift(of: a, from: b), s.confidence >= 0.08, abs(s.dx) < 6, abs(s.dy) < 6 {
                dx[ty * g + tx] = s.dx; dy[ty * g + tx] = s.dy; ok[ty * g + tx] = true
            }
        } }
    } }
    // Weak tiles filled and outliers removed: 3x3 median of the usable neighbours.
    var sx = dx, sy = dy
    for ty in 0..<g { for tx in 0..<g {
        var vx: [Float] = [], vy: [Float] = []
        for j in -1...1 { for i in -1...1 {
            let x = tx + i, y = ty + j
            if x >= 0, y >= 0, x < g, y < g, ok[y * g + x] { vx.append(dx[y * g + x]); vy.append(dy[y * g + x]) }
        } }
        sx[ty * g + tx] = TileCorrelator.median(vx)
        sy[ty * g + tx] = TileCorrelator.median(vy)
    } }
    return Field(g: g, dx: sx, dy: sy)
}

/// The frame resampled onto the reference: out(x) = frame(x + d(x)), d bilinear between tile centres.
func warp(_ frame: [Float], _ f: Field) -> [Float] {
    let n = cropSide
    var out = [Float](repeating: 0, count: n * n)
    for y in 0..<n {
        let gyf = max(0, min(Float(f.g - 1) - 0.001, (Float(y) - Float(tile / 2)) / Float(step)))
        let gy0 = Int(gyf), wy = gyf - Float(gy0)
        for x in 0..<n {
            let gxf = max(0, min(Float(f.g - 1) - 0.001, (Float(x) - Float(tile / 2)) / Float(step)))
            let gx0 = Int(gxf), wx = gxf - Float(gx0)
            func at(_ a: [Float]) -> Float {
                let i = gy0 * f.g + gx0
                return (a[i] * (1 - wx) + a[i + 1] * wx) * (1 - wy) + (a[i + f.g] * (1 - wx) + a[i + f.g + 1] * wx) * wy
            }
            let sx = max(0, min(Float(n - 2), Float(x) + at(f.dx))), sy = max(0, min(Float(n - 2), Float(y) + at(f.dy)))
            let x0 = Int(sx), y0 = Int(sy), fx = sx - Float(x0), fy = sy - Float(y0)
            out[y * n + x] = (frame[y0 * n + x0] * (1 - fx) + frame[y0 * n + x0 + 1] * fx) * (1 - fy)
                + (frame[(y0 + 1) * n + x0] * (1 - fx) + frame[(y0 + 1) * n + x0 + 1] * fx) * fy
        }
    }
    return out
}

func mean(_ a: [[Float]]) -> [Float] {
    var m = [Float](repeating: 0, count: a[0].count)
    for g in a { for i in m.indices { m[i] += g[i] } }
    return m.map { $0 / Float(a.count) }
}

func fieldSize(_ f: Field) -> Float { TileCorrelator.median(zip(f.dx, f.dy).map { ($0 * $0 + $1 * $1).squareRoot() }) }

func save(_ g: [Float], _ name: String) {
    let n = cropSide
    var px = g.map { UInt8(max(0, min(255, $0 * 255))) }
    let cg = px.withUnsafeMutableBytes {
        CGContext(data: $0.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!.makeImage()!
    }
    let dest = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(name) as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, cg, nil)
    CGImageDestinationFinalize(dest)
}

// MARK: - Run

// (A) Today's Stack, the app's own code.
var t0 = CFAbsoluteTimeGetCurrent()
let scores = datas.map { PhotoTools.sharpness($0, context: ctx) }
guard let stackA = PhotoStacker.stack(images, scores: scores, keep: keep) else { print("stack failed"); exit(1) }
let greyA = greyCrop(stackA.image)
print(String(format: "A today's Stack: %d of %d frames, reference frame %d, %.2f s",
             stackA.used, images.count, stackA.reference + first, CFAbsoluteTimeGetCurrent() - t0))

// Whole-frame alignment as today, then grey crops of the same frames.
let chosen = Array(scores.indices.sorted { scores[$0] > scores[$1] }.prefix(keep))
let ref = images[chosen[0]]
var aligned: [[Float]] = []
for i in chosen {
    let s = i == chosen[0] ? CGPoint.zero : (PhotoStacker.alignment(of: images[i], to: ref) ?? .zero)
    aligned.append(greyCrop(images[i].transformed(by: .init(translationX: s.x, y: s.y)).clampedToExtent().cropped(to: E)))
}
let single = greyCrop(ref)

// (B) Local alignment to the average shape, two passes.
t0 = CFAbsoluteTimeGetCurrent()
var reference = mean(aligned)
var warped = aligned
var offsets: [Float] = []
for pass in 1...2 {
    let fields = aligned.indices.map { field(aligned[$0], reference) }
    if pass == 1 { offsets = fields.map(fieldSize) }
    warped = aligned.indices.map { warp(aligned[$0], fields[$0]) }
    reference = mean(warped)
}
let timeB = CFAbsoluteTimeGetCurrent() - t0
let leftoverA = TileCorrelator.median(aligned.map { fieldSize(field($0, mean(aligned))) })
let leftoverB = TileCorrelator.median(warped.map { fieldSize(field($0, reference)) })

// Noise per frame: band energy of (frame i - frame j)/√2.
var nf: [Float] = [], nm: [Float] = []
for k in 0..<(aligned.count / 2) {
    let d = zip(aligned[k * 2], aligned[k * 2 + 1]).map { ($0 - $1) / Float(2).squareRoot() + 0.5 }
    let e = bandEnergy(d)
    nf.append(e.fine); nm.append(e.mid)
}
let noiseF = TileCorrelator.median(nf), noiseM = TileCorrelator.median(nm)
let averagedNoise = Float(aligned.count).squareRoot()
func detail(_ total: Float, _ noise: Float) -> Float { max(0, total * total - noise * noise).squareRoot() }

let eC = bandEnergy(single), eA = bandEnergy(greyA), eB = bandEnergy(reference)
print(String(format: "noise per frame: fine %.2f, mid %.2f", noiseF, noiseM))
print(String(format: "C single frame : total fine %.2f mid %.2f | detail fine %.2f mid %.2f",
             eC.fine, eC.mid, detail(eC.fine, noiseF), detail(eC.mid, noiseM)))
print(String(format: "A today's Stack: total fine %.2f mid %.2f | detail fine %.2f mid %.2f | leftover misalignment %.2f px",
             eA.fine, eA.mid, detail(eA.fine, noiseF / averagedNoise), detail(eA.mid, noiseM / averagedNoise), leftoverA))
print(String(format: "B local-aligned: total fine %.2f mid %.2f | detail fine %.2f mid %.2f | leftover misalignment %.2f px | %.2f s for %dx%d",
             eB.fine, eB.mid, detail(eB.fine, noiseF / averagedNoise), detail(eB.mid, noiseM / averagedNoise), leftoverB,
             timeB, cropSide, cropSide))
print("each frame's median tile offset from the average shape (px):",
      zip(chosen, offsets).map { String(format: "%d: %.2f", $0.0 + first, $0.1) }.joined(separator: ", "))
save(single, "C-single.png")
save(greyA, "A-stack.png")
save(reference, "B-local.png")
