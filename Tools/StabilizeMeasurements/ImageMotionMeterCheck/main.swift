//
// File: Tools/StabilizeMeasurements/ImageMotionMeterCheck/main.swift
// Description: Mac checks for the picture movement meter (DigiScope/ImageMotionMeter.swift: shake dot and
//              Steady), on synthetic pictures only:
//              1. accuracy: known whole-picture shifts (whole and sub-pixel, up to 15 px) are read back
//                 within 0.1 analysis px with all 16 tiles agreeing;
//              2. same answers as before the build 4 CPU work: every tile's shift and peak height from the
//                 app's TileCorrelator match ReferenceCorrelator.swift (the old code, kept here) within
//                 0.01 px and 0.001;
//              3. no false movement: independent noise frames and a flat picture give no usable reading;
//              4. cost per check (grey square from a 1504 x 1128 4:2:0 frame + comparison, the iPhone 12's
//                 live-frame size), against the old correlator: at most 80% (Mac 2026-12-12: ~71%);
//              5. drift (PictureDrift, for the drift arrow): a picture moving steadily on the sensor is read
//                 as an upright-picture velocity with the right direction (quarter turn) and size, the
//                 time to the edge follows from it, and a bump starts the drift again.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/metercheck Tools/StabilizeMeasurements/ImageMotionMeterCheck/*.swift \
//                  DigiScope/ImageMotionMeter.swift
//                /tmp/metercheck
//              Exits 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-12
//

import Accelerate
import CoreImage
import CoreVideo
import Foundation

var failures = 0
func check(_ name: String, _ ok: Bool, _ detail: String) {
    print("\(ok ? "PASS" : "FAIL") \(name): \(detail)")
    if !ok { failures += 1 }
}
func f2(_ v: Float) -> String { String(format: "%.3f", v) }

/// Deterministic noise in -amplitude...amplitude.
var seed: UInt64 = 777
func noise(_ amplitude: Float) -> Float {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return (Float(seed >> 40) / Float(1 << 24) - 0.5) * 2 * amplitude
}

/// A large textured scene (scope-like: soft background, thin lines, fine grain), values 0...1.
let sceneSide = 640
let scene: [Float] = {
    var s = [Float](repeating: 0, count: sceneSide * sceneSide)
    for y in 0..<sceneSide { for x in 0..<sceneSide {
        let lines: Float = (x % 23 == 0 || y % 31 == 0 || (x + 2 * y) % 47 == 0) ? 0.2 : 0
        let blobs = 0.15 * sin(Float(x) / 17) * cos(Float(y) / 13)
        s[y * sceneSide + x] = 0.45 + blobs + lines + noise(0.03)
    } }
    return s
}()

/// The 256 x 256 analysis square at (ox, oy) in the scene (bilinear, so sub-pixel offsets work).
func view(_ ox: Float, _ oy: Float) -> [Float] {
    let n = ImageMotionMeter.side
    var out = [Float](repeating: 0, count: n * n)
    for y in 0..<n { for x in 0..<n {
        let sx = Float(x) + ox, sy = Float(y) + oy
        let x0 = Int(sx.rounded(.down)), y0 = Int(sy.rounded(.down))
        let fx = sx - Float(x0), fy = sy - Float(y0)
        func p(_ a: Int, _ b: Int) -> Float { scene[b * sceneSide + a] }
        out[y * n + x] = (p(x0, y0) * (1 - fx) + p(x0 + 1, y0) * fx) * (1 - fy)
            + (p(x0, y0 + 1) * (1 - fx) + p(x0 + 1, y0 + 1) * fx) * fy
    } }
    return out
}

let base: (Float, Float) = (150, 150)
let shifts: [(Float, Float)] = [(0, 0), (0.5, 0), (1.3, -2.7), (-0.25, 0.75), (7.25, 3.5), (15, -12)]

// 1. Accuracy
do {
    let meter = ImageMotionMeter()
    for (dx, dy) in shifts {
        meter.reset()
        _ = meter.feed(view(base.0, base.1), framePixelsPerUnit: 1)
        // The picture moves by (dx, dy): the same place is now (dx, dy) further right/down.
        guard let r = meter.feed(view(base.0 - dx, base.1 - dy), framePixelsPerUnit: 1) else {
            check("accuracy (\(dx), \(dy))", false, "no reading"); continue
        }
        let error = ((r.dx - dx) * (r.dx - dx) + (r.dy - dy) * (r.dy - dy)).squareRoot()
        check("accuracy (\(dx), \(dy))", error < 0.1 && r.tilesUsed == 16,
              "read (\(f2(r.dx)), \(f2(r.dy))), error \(f2(error)) px, \(r.tilesUsed) tiles, shimmer \(f2(r.shimmer))")
    }
}

// 2. Same answers as the old correlator, tile by tile
do {
    let n = ImageMotionMeter.tileSide, t = ImageMotionMeter.tilesPerSide
    let new = TileCorrelator(side: n), old = ReferenceCorrelator(side: n)
    let origins = (0..<(t * t)).map { (($0 % t) * n, ($0 / t) * n) }
    var worstShift: Float = 0, worstPeak: Float = 0, compared = 0, missing = 0
    for (dx, dy) in shifts {
        let a = view(base.0, base.1), b = view(base.0 - dx, base.1 - dy)
        let newA = a.withUnsafeBufferPointer { new.spectra($0, width: ImageMotionMeter.side, origins: origins) }
        let newB = b.withUnsafeBufferPointer { new.spectra($0, width: ImageMotionMeter.side, origins: origins) }
        let newShifts = new.shifts(of: newB, from: newA)
        for (i, o) in origins.enumerated() {
            let oa = a.withUnsafeBufferPointer { old.spectrum($0, width: ImageMotionMeter.side, x0: o.0, y0: o.1) }
            let ob = b.withUnsafeBufferPointer { old.spectrum($0, width: ImageMotionMeter.side, x0: o.0, y0: o.1) }
            let single = a.withUnsafeBufferPointer { new.spectrum($0, width: ImageMotionMeter.side, x0: o.0, y0: o.1) }
            let singleB = b.withUnsafeBufferPointer { new.spectrum($0, width: ImageMotionMeter.side, x0: o.0, y0: o.1) }
            guard let r = old.shift(of: ob, from: oa), let s = newShifts[i], let u = new.shift(of: singleB, from: single) else {
                missing += 1; continue
            }
            for v in [s, u] {
                worstShift = max(worstShift, abs(v.dx - r.dx), abs(v.dy - r.dy))
                worstPeak = max(worstPeak, abs(v.confidence - r.confidence))
            }
            compared += 1
        }
    }
    check("same tile shifts as the old correlator", compared == shifts.count * 16 && missing == 0 && worstShift < 0.01 && worstPeak < 0.001,
          "\(compared) tiles (paired and single), largest difference \(String(format: "%.5f", worstShift)) px, peak \(String(format: "%.6f", worstPeak)), \(missing) missing")
}

// 3. No false movement
do {
    let meter = ImageMotionMeter()
    let n = ImageMotionMeter.side
    var fooled = 0
    for _ in 0..<10 {
        let frame = (0..<(n * n)).map { _ in 0.5 + noise(0.05) }
        if let r = meter.feed(frame, framePixelsPerUnit: 1), r.tilesUsed >= PictureSteadiness.minimumTiles { fooled += 1 }
    }
    check("independent noise frames give no usable reading", fooled == 0, "\(fooled) of 9 comparisons usable")
    meter.reset()
    let flat = [Float](repeating: 0.5, count: n * n)
    _ = meter.feed(flat, framePixelsPerUnit: 1)
    let r = meter.feed(flat, framePixelsPerUnit: 1)
    check("flat picture gives no reading", r == nil || r!.tilesUsed < PictureSteadiness.minimumTiles, r.map { "\($0.tilesUsed) tiles" } ?? "none")
}

// 4. Cost per check, from a live-sized 4:2:0 frame
func frame(_ ox: Float, _ oy: Float) -> CVPixelBuffer {
    let w = 1504, h = 1128
    var pb: CVPixelBuffer?
    CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &pb)
    let buffer = pb!
    CVPixelBufferLockBaseAddress(buffer, [])
    let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
    let y = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!.assumingMemoryBound(to: UInt8.self)
    let centre = view(ox, oy), n = ImageMotionMeter.side
    for row in 0..<h { for col in 0..<w {
        // The analysis square (centre, native resolution) from the scene; the rest mid-grey.
        let cx = col - (w - n) / 2, cy = row - (h - n) / 2
        let v: Float = (cx >= 0 && cx < n && cy >= 0 && cy < n) ? centre[cy * n + cx] : 0.5
        y[row * rowBytes + col] = UInt8(max(0, min(255, v * 255)))
    } }
    CVPixelBufferUnlockBaseAddress(buffer, [])
    return buffer
}
do {
    let frames = (0..<8).map { frame(base.0 + Float($0) * 0.7, base.1 - Float($0) * 0.4) }
    let runs = 200
    // New: the app's whole check (grey square from the frame + comparison).
    let meter = ImageMotionMeter()
    var t0 = CFAbsoluteTimeGetCurrent()
    for i in 0..<runs {
        let g = ImageMotionMeter.grey(from: frames[i % frames.count], fraction: PictureSteadiness.fraction)!
        _ = meter.feed(g.pixels, framePixelsPerUnit: g.framePixelsPerUnit)
    }
    let newMs = (CFAbsoluteTimeGetCurrent() - t0) / Double(runs) * 1000
    // Old: the same grey square, compared with the reference correlator (as feed() did).
    let n = ImageMotionMeter.tileSide, t = ImageMotionMeter.tilesPerSide
    let old = ReferenceCorrelator(side: n)
    var previous: [ReferenceCorrelator.Spectrum]?
    t0 = CFAbsoluteTimeGetCurrent()
    for i in 0..<runs {
        let g = ImageMotionMeter.grey(from: frames[i % frames.count], fraction: PictureSteadiness.fraction)!
        let spectra = g.pixels.withUnsafeBufferPointer { p in
            (0..<(t * t)).map { old.spectrum(p, width: ImageMotionMeter.side, x0: ($0 % t) * n, y0: ($0 / t) * n) }
        }
        if let previous { for k in spectra.indices { _ = old.shift(of: spectra[k], from: previous[k]) } }
        previous = spectra
    }
    let oldMs = (CFAbsoluteTimeGetCurrent() - t0) / Double(runs) * 1000
    check("cost per check at most 80% of the old", newMs <= oldMs * 0.8,
          String(format: "%.3f ms now, %.3f ms before (%.0f%%), on this Mac", newMs, oldMs, newMs / oldMs * 100))
    // The meter's reading on these frames: the picture moves 0.7, -0.4 px per frame.
    meter.reset()
    let g0 = ImageMotionMeter.grey(from: frames[0], fraction: PictureSteadiness.fraction)!
    _ = meter.feed(g0.pixels, framePixelsPerUnit: g0.framePixelsPerUnit)
    let g1 = ImageMotionMeter.grey(from: frames[1], fraction: PictureSteadiness.fraction)!
    if let r = meter.feed(g1.pixels, framePixelsPerUnit: g1.framePixelsPerUnit) {
        // 8-bit frames: a little less exact than the float views.
        let error = ((r.dx + 0.7) * (r.dx + 0.7) + (r.dy - 0.4) * (r.dy - 0.4)).squareRoot()
        check("reading from 4:2:0 frames", error < 0.15, "read (\(f2(r.dx)), \(f2(r.dy))), want (-0.700, 0.400)")
    } else { check("reading from 4:2:0 frames", false, "no reading") }
}

// 5. Drift through PictureSteadiness (10 checks a second, warm-up 1 s)
do {
    // On the sensor the content moves -0.7 px in x and +0.4 px in y per check (native resolution, so
    // 1 analysis px = 1 frame px; photoScale 2). Upright: x = -sensor y, y = sensor x:
    // x = -0.4 * 2 / 0.1 = -8 photo px/s, y = -0.7 * 2 / 0.1 = -14 photo px/s.
    let steadiness = PictureSteadiness(), drift = PictureDrift()
    let context = CIContext()
    var last: PictureSteadiness.Sample?
    for i in 0..<40 {
        let f = frame(base.0 + 0.7 * Float(i % 60), base.1 - 0.4 * Float(i % 60))
        if let s = steadiness.analyse(f, fallback: { CIImage(cvPixelBuffer: f) }, time: Double(i) * 0.1,
                                      photoScale: 2, context: context) {
            drift.add(s); last = s
        }
    }
    if let r = drift.reading() {
        let error = ((r.x + 8) * (r.x + 8) + (r.y + 14) * (r.y + 14)).squareRoot()
        check("drift velocity, upright", error < 0.6 && r.seconds >= PictureDrift.minimumSeconds,
              "(\(f2(r.x)), \(f2(r.y))) photo px/s over \(String(format: "%.1f", r.seconds)) s, \(r.checks) checks; want (-8, -14)")
        // 3024 x 4032 upright photo: 2016 px down at 14 px/s = 144 s; 1512 px left at 8 px/s = 189 s.
        let edge = r.secondsToEdge(width: 3024, height: 4032) ?? 0
        check("drift: seconds to the edge", abs(edge - 144) < 8, String(format: "%.0f s (want ~144)", edge))
    } else { check("drift velocity, upright", false, "no reading (last sample \(last.map { "\($0.tiles) tiles" } ?? "none"))") }
    if var s = last {
        s.jumped = true; s.time += 0.1
        drift.add(s)
        check("a bump starts the drift again", drift.reading() == nil, "reading after a jump: \(drift.reading().map { "\($0)" } ?? "none")")
    }
}

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
