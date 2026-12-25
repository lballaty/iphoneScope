//
// File: Tools/StabilizeMeasurements/FocusPeakingCheck/main.swift
// Description: Mac checks for DigiScope/FocusPeaking.swift (focus peaking, build 4), on synthetic pictures only:
//              1. orientation: a mark in the sensor's top-left corner lands in the portrait picture's top-right
//                 corner, whole picture and loupe crop (the app shows the landscape sensor a quarter turn clockwise);
//              2. response: a sharp picture gets marks, the same picture blurred gets far fewer, plain noise and flat
//                 grey get (almost) none;
//              3. timing at the iPhone 12's live-frame size (1504 × 1128 luma): whole picture and loupe;
//              4. the self-check (PeakingTally.problem): nothing peaked while on, or over 12 % of a core.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/peakingcheck Tools/StabilizeMeasurements/FocusPeakingCheck/main.swift \
//                  DigiScope/FocusPeaking.swift
//                /tmp/peakingcheck
//              Exits 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix): size check names wholeLongSide
//

import CoreGraphics
import Foundation

var failures = 0
func check(_ name: String, _ ok: Bool, _ detail: String) {
    print("\(ok ? "PASS" : "FAIL") \(name): \(detail)")
    if !ok { failures += 1 }
}

/// Deterministic noise.
var seed: UInt64 = 12345
func noise(_ amplitude: Double) -> Double {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return (Double(seed >> 33) / Double(1 << 31) - 0.5) * 2 * amplitude
}

/// A landscape "sensor" plane: W × H, value from f(x, y).
func plane(_ w: Int, _ h: Int, _ f: (Int, Int) -> Double) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: w * h)
    for y in 0..<h { for x in 0..<w { p[y * w + x] = UInt8(max(0, min(255, f(x, y).rounded()))) } }
    return p
}

func box(_ p: [UInt8], _ w: Int, _ h: Int, radius r: Int) -> [UInt8] {
    var out = p
    for y in 0..<h { for x in 0..<w {
        var s = 0, c = 0
        for j in -r...r { for i in -r...r {
            let xx = x + i, yy = y + j
            if xx >= 0, xx < w, yy >= 0, yy < h { s += Int(p[yy * w + xx]); c += 1 }
        } }
        out[y * w + x] = UInt8(s / c)
    } }
    return out
}

func grey(_ p: [UInt8], _ w: Int, _ h: Int, crop: CGRect?, buffers: FocusPeaking.Buffers? = nil) -> FocusPeaking.Grey? {
    p.withUnsafeBytes {
        FocusPeaking.grey(y: $0.baseAddress!, width: w, height: h, rowBytes: w, crop: crop, buffers: buffers)
    }
}

/// Centre of the bright pixels, as a fraction of the picture.
func brightCentre(_ g: FocusPeaking.Grey) -> (Double, Double) {
    var sx = 0.0, sy = 0.0, n = 0.0
    for y in 0..<g.height { for x in 0..<g.width where g.pixels[y * g.width + x] > 128 {
        sx += Double(x); sy += Double(y); n += 1
    } }
    return (sx / max(n, 1) / Double(g.width), sy / max(n, 1) / Double(g.height))
}

// 1. Orientation
do {
    let w = 160, h = 120
    let p = plane(w, h) { x, y in x < 16 && y < 12 ? 255 : 0 }
    if let g = grey(p, w, h, crop: nil) {
        let (cx, cy) = brightCentre(g)
        check("orientation, whole picture", g.width == h / 2 && g.height == w / 2 && cx > 0.85 && cy < 0.15,
              "portrait \(g.width)x\(g.height), sensor top-left block at \(String(format: "%.2f, %.2f", cx, cy)) (want top-right)")
    } else { check("orientation, whole picture", false, "no grey picture") }
    // Loupe on the portrait picture's top-right quarter (x 0.75-1, y 0-0.25) = the sensor's top-left.
    if let g = grey(p, w, h, crop: CGRect(x: 0.75, y: 0, width: 0.25, height: 0.25)) {
        let (cx, cy) = brightCentre(g)
        check("orientation, loupe crop", g.width == h / 4 && g.height == w / 4 && cx > 0.5 && cy < 0.5,
              "crop \(g.width)x\(g.height), block at \(String(format: "%.2f, %.2f", cx, cy)) (want the top-right part)")
    } else { check("orientation, loupe crop", false, "no grey picture") }
}

// 2. Response (iPhone 12 live-frame size)
let W = 1504, H = 1128
// Scope-like scene: low-contrast detail (twigs/feathers): thin lines and a soft background, plus sensor noise.
let sharp = plane(W, H) { x, y in
    let lines = (x % 37 == 0 || y % 53 == 0 || (x + y) % 71 == 0) ? 50.0 : 0
    return 90 + 30 * sin(Double(x) / 90) + lines + noise(3)
}
let blurred = box(sharp, W, H, radius: 3)
let noisy = plane(W, H) { _, _ in 100 + noise(6) }
let flat = plane(W, H) { _, _ in 100 }
var marked: [String: Double] = [:]
for (name, p) in [("sharp", sharp), ("blurred", blurred), ("noise", noisy), ("flat", flat)] {
    guard let g = grey(p, W, H, crop: nil), let r = FocusPeaking.marks(g, rim: false) else {
        check("response \(name)", false, "no result"); continue
    }
    let share = Double(r.marked) / Double(r.pixels) * 100
    marked[name] = share
    print(String(format: "  %@: %.2f%% marked (threshold %d, median %d, p99.9 %d)", name, share, r.threshold, r.median, r.p999))
}
if let s = marked["sharp"], let b = marked["blurred"], let n = marked["noise"], let f = marked["flat"] {
    check("sharp picture is marked", s > 1, String(format: "%.2f%%", s))
    check("blurred picture gets far fewer marks", b < s / 4, String(format: "%.2f%% vs %.2f%% sharp", b, s))
    check("noise alone gets almost none", n < 0.2, String(format: "%.2f%%", n))
    check("flat grey gets none", f == 0, String(format: "%.2f%%", f))
}
// Night rim: the rim adds see-through dark pixels around the marks, never more red ones.
if let g = grey(sharp, W, H, crop: nil), let a = FocusPeaking.marks(g, rim: false), let b = FocusPeaking.marks(g, rim: true) {
    check("night rim keeps the same marks", a.marked == b.marked, "\(a.marked) vs \(b.marked)")
}

// 3. Timing
func time(_ label: String, crop: CGRect?, limit: Double) {
    let runs = 30
    let t0 = CFAbsoluteTimeGetCurrent()
    for _ in 0..<runs { _ = grey(sharp, W, H, crop: crop).flatMap { FocusPeaking.marks($0, rim: false) } }
    let ms = (CFAbsoluteTimeGetCurrent() - t0) / Double(runs) * 1000
    check("time, \(label)", ms < limit, String(format: "%.2f ms per frame on this Mac (limit %.0f ms)", ms, limit))
}
time("whole picture", crop: nil, limit: 8)
time("loupe", crop: CGRect(x: 0.375, y: 0.375, width: 0.25, height: 0.25), limit: 4)

// 4. Self-check (worker-logging 2026-12-12): peaking on with nothing peaked, or over its cost budget.
check("self-check: nothing peaked in 10 s", PeakingTally.problem(who: "camera phone", count: 0, failed: 150, total: 0)?
      .contains("no frame could be peaked") == true, "")
check("self-check: camera phone 11.8 ms × 15 a second (device test 2026-12-12) is over budget",
      PeakingTally.problem(who: "camera phone", count: 150, failed: 0, total: 150 * 0.0118)?
      .contains("uses 18 % of a processor core") == true,
      PeakingTally.problem(who: "camera phone", count: 150, failed: 0, total: 150 * 0.0118) ?? "nil")
check("self-check: remote 10.3 ms × 7.5 a second is within budget",
      PeakingTally.problem(who: "remote", count: 75, failed: 0, total: 75 * 0.0103) == nil, "")
// The whole picture is peaked at most 1024 px on its long side (a guard for formats with large live frames).
if let g = grey([UInt8](repeating: 128, count: 4032 * 3024), 4032, 3024, crop: nil) {
    check("whole 4032 × 3024 frame peaked at most \(FocusPeaking.wholeLongSide) px long", max(g.width, g.height) <= FocusPeaking.wholeLongSide,
          "\(g.width) × \(g.height)")
}
check("self-check: normal run is fine", PeakingTally.problem(who: "camera phone", count: 150, failed: 0, total: 0.3) == nil, "")
var tally = PeakingTally(since: Date(timeIntervalSinceNow: -11))
tally.failed = 150
_ = tally.lineIfDue("camera phone")
check("self-check: lineIfDue keeps the finding for the caller", tally.problem != nil, "")

// 5. Buffer reuse (2026-12-12): the same marks with reused buffers, frame after frame, and after a size change.
let buffers = FocusPeaking.Buffers()
if let g1 = grey(sharp, W, H, crop: nil), let fresh = FocusPeaking.marks(g1, rim: false) {
    var same = true
    for _ in 0..<3 {
        guard let g = grey(sharp, W, H, crop: nil, buffers: buffers),
              let r = FocusPeaking.marks(g, rim: false, buffers: buffers),
              r.marked == fresh.marked else { same = false; break }
    }
    check("reused buffers give the same marks, frame after frame", same, "\(fresh.marked) marked")
    let crop = CGRect(x: 0.375, y: 0.375, width: 0.25, height: 0.25)
    let loupeFresh = grey(sharp, W, H, crop: crop).flatMap { FocusPeaking.marks($0, rim: false) }?.marked
    let loupeReused = grey(sharp, W, H, crop: crop, buffers: buffers)
        .flatMap { FocusPeaking.marks($0, rim: false, buffers: buffers) }?.marked
    check("reused buffers after a size change (loupe) give the same marks", loupeFresh != nil && loupeFresh == loupeReused,
          "\(String(describing: loupeFresh)) vs \(String(describing: loupeReused))")
    let t0 = CFAbsoluteTimeGetCurrent()
    for _ in 0..<30 {
        _ = grey(sharp, W, H, crop: nil, buffers: buffers).flatMap { FocusPeaking.marks($0, rim: false, buffers: buffers) }
    }
    print(String(format: "INFO time with reused buffers, whole picture: %.2f ms per frame on this Mac",
                 (CFAbsoluteTimeGetCurrent() - t0) / 30 * 1000))
} else {
    check("buffer reuse comparison", false, "no reference overlay")
}

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
