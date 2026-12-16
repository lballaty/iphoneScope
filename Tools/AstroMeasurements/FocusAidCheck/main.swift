//
// File: Tools/AstroMeasurements/FocusAidCheck/main.swift
// Description: Mac proof of the focus aid (DigiScope/FocusMeter.swift), with pass/fail gates. Synthetic loupe areas
//              (282 x 376 px, the size of the loupe's area in an iPhone 12 live frame): a star field, the Moon's edge
//              and a daytime texture, each blurred by known amounts with sensor noise.
//              Gates: the number falls steadily as blur grows (every scene); the star size matches the known width at
//              half brightness; brightness changes do not move the number; the smoothed number is steady at fixed
//              focus; a simulated focus sweep peaks at the true focus; the tracker keeps the best and starts again
//              when asked, when the area moves and when the zoom changes; dark or flat areas give no star.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/focus-check Tools/AstroMeasurements/FocusAidCheck/main.swift \
//                  DigiScope/FocusMeter.swift DigiScope/LuckyImaging.swift DigiScope/PhotoStacker.swift
//                /tmp/focus-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
//

import CoreImage
import Foundation

let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

struct SplitMix {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func uniform() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func normal() -> Double {
        let u = max(1e-12, uniform()), v = uniform()
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}

let W = 282, H = 376

func image(_ grey: [Float]) -> CIImage {
    var rgba = [Float](repeating: 1, count: W * H * 4)
    for i in 0..<(W * H) { rgba[i * 4] = grey[i]; rgba[i * 4 + 1] = grey[i]; rgba[i * 4 + 2] = grey[i] }
    let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
    return CIImage(bitmapData: data, bytesPerRow: W * 16, size: CGSize(width: W, height: H), format: .RGBAf, colorSpace: nil)
}

/// Blurred by sigma (px), brightness scaled, noise added, as a camera frame would be.
func observed(_ truth: [Float], sigma: Double, gain: Float = 1, noise: Double, seed: UInt64) -> CIImage {
    var rng = SplitMix(state: seed)
    let blurred = sigma > 0.05 ? image(truth).clampedToExtent().applyingGaussianBlur(sigma: sigma)
        .cropped(to: CGRect(x: 0, y: 0, width: W, height: H)) : image(truth)
    var g = LuckyImaging.grey(blurred, rect: CGRect(x: 0, y: 0, width: W, height: H), scale: 1, width: W, height: H, context: context)
    for i in g.indices { g[i] = max(0, min(1, g[i] * gain + Float(noise * rng.normal()))) }
    return image(g)
}

/// One star (Gaussian, sigma0) in the middle and a few fainter ones, on a dark sky.
let starSigma0 = 1.0
func starField() -> [Float] {
    var g = [Float](repeating: 0.03, count: W * H)
    let stars: [(Double, Double, Float)] = [(141, 188, 0.85), (60, 70, 0.35), (220, 300, 0.3), (40, 320, 0.25)]
    for (cx, cy, b) in stars {
        for y in max(0, Int(cy) - 12)...min(H - 1, Int(cy) + 12) { for x in max(0, Int(cx) - 12)...min(W - 1, Int(cx) + 12) {
            let d2 = pow(Double(x) + 0.5 - cx, 2) + pow(Double(y) + 0.5 - cy, 2)
            g[y * W + x] += b * Float(exp(-d2 / (2 * starSigma0 * starSigma0)))
        } }
    }
    return g
}

/// The Moon's limb with craters: bright, textured disc edge crossing the area.
func moonEdge() -> [Float] {
    var rng = SplitMix(state: 4)
    var g = [Float](repeating: 0.02, count: W * H)
    let craters = (0..<40).map { _ in (rng.uniform() * Double(W), rng.uniform() * Double(H), 3 + 14 * rng.uniform()) }
    for y in 0..<H { for x in 0..<W {
        let inside = Double(x) < 160 + 30 * sin(Double(y) / 90)
        guard inside else { continue }
        var v = 0.55 + 0.05 * sin(Double(x) * 0.05)
        for (cx, cy, r) in craters {
            let d = hypot(Double(x) - cx, Double(y) - cy) / r
            if d < 1 { v -= 0.18 * (1 - d * d) } else if d < 1.25 { v += 0.12 }
        }
        g[y * W + x] = Float(max(0.05, min(1, v)))
    } }
    return g
}

/// Daytime: feathers/bark-like texture with mid-grey levels, as a lens delivers it (0.7 px of optical blur).
/// A texture whose pixels are independent of each other cannot be told from sensor noise in one frame, and the
/// measurement takes its noise share off (2026-12-12); no lens delivers such detail, so the gated scene is lens-limited
/// and the pixel-independent one is printed for information only.
func texture(lens: Bool = true) -> [Float] {
    var rng = SplitMix(state: 9)
    var g = [Float](repeating: 0, count: W * H)
    for i in g.indices { g[i] = Float(0.45 + 0.25 * rng.uniform()) }
    for y in 0..<H { for x in 0..<W { g[y * W + x] += 0.15 * Float(sin(Double(x) * 0.31 + Double(y) * 0.07)) } }
    guard lens else { return g }
    return LuckyImaging.grey(image(g).clampedToExtent().applyingGaussianBlur(sigma: 0.7).cropped(to: CGRect(x: 0, y: 0, width: W, height: H)),
                             rect: CGRect(x: 0, y: 0, width: W, height: H), scale: 1, width: W, height: H, context: context)
}

let blurs = [0.0, 0.6, 1.2, 2.0, 3.0, 4.5]

func sweep(_ name: String, _ truth: [Float], noise: Double) -> [Float] {
    let scores = blurs.enumerated().map { k, s in FocusMeter.measure(observed(truth, sigma: s, noise: noise, seed: UInt64(k + 1)), context: context)?.score ?? -1 }
    print("  \(name): " + zip(blurs, scores).map { String(format: "blur %.1f -> %.2f", $0, $1) }.joined(separator: ", "))
    gate(zip(scores, scores.dropFirst()).allSatisfy { $0 > $1 }, "\(name): the number falls at every step of blur")
    return scores
}

print("== Sharpness against known blur (noise 1%)")
_ = sweep("Stars", starField(), noise: 0.01)
_ = sweep("Moon edge", moonEdge(), noise: 0.01)
_ = sweep("Daytime texture", texture(), noise: 0.01)
let raw = blurs.enumerated().map { k, sg in FocusMeter.measure(observed(texture(lens: false), sigma: sg, noise: 0.01, seed: UInt64(k + 1)), context: context)?.score ?? -1 }
print("  (info) pixel-independent texture (no lens blur): " + zip(blurs, raw).map { String(format: "%.1f -> %.2f", $0, $1) }.joined(separator: ", "))

print("\n== Star size (width at half brightness; true = 2.355 x sqrt(1.0^2 + blur^2))")
for (k, s) in [0.0, 0.8, 1.5, 2.5].enumerated() {
    let m = FocusMeter.measure(observed(starField(), sigma: s, noise: 0.01, seed: UInt64(20 + k)), context: context)
    let want = 2.355 * (starSigma0 * starSigma0 + s * s).squareRoot()
    let got = Double(m?.starSize ?? -1)
    gate(abs(got / want - 1) <= 0.2, String(format: "blur %.1f: star %.2f px vs %.2f px (within 20%%)", s, got, want))
}
gate(FocusMeter.measure(observed(texture(), sigma: 1, noise: 0.01, seed: 30), context: context)?.starSize == nil, "daytime texture: no star reported")
gate(FocusMeter.measure(observed([Float](repeating: 0.03, count: W * H), sigma: 0, noise: 0.005, seed: 31), context: context)?.starSize == nil,
     "empty dark sky: no star reported")
gate(FocusMeter.measure(observed(moonEdge(), sigma: 1, noise: 0.01, seed: 32), context: context)?.starSize == nil, "Moon edge: no star reported")

print("\n== Brightness and steadiness")
for (name, truth) in [("Stars", starField()), ("Moon edge", moonEdge())] {
    let a = FocusMeter.measure(observed(truth, sigma: 1.2, gain: 1, noise: 0, seed: 40), context: context)?.score ?? 0
    let b = FocusMeter.measure(observed(truth, sigma: 1.2, gain: 0.6, noise: 0, seed: 40), context: context)?.score ?? 0
    gate(abs(b / a - 1) < 0.03, String(format: "%@: 60%% brightness keeps the number (%.2f vs %.2f)", name, b, a))
}
var tracker = FocusTracker()
var shown: [Double] = []
for k in 0..<30 {
    let m = FocusMeter.measure(observed(moonEdge(), sigma: 1.2, noise: 0.02, seed: UInt64(100 + k)), context: context)!
    shown.append(tracker.update(score: m.score, starSize: m.starSize, area: (0.5, 0.5), zoom: 2).reading.score)
}
let tail = Array(shown.suffix(20)), mean = tail.reduce(0, +) / Double(tail.count)
let spread = (tail.map { pow($0 - mean, 2) }.reduce(0, +) / Double(tail.count)).squareRoot() / mean
gate(spread < 0.03, String(format: "fixed focus, noise 2%%: shown number steady (spread %.1f%% of %.2f)", spread * 100, mean))

print("\n== Simulated focus sweep (blur = 6 x |position - 0.62|, star field, noise 1%)")
tracker = FocusTracker()
var bestPos = 0.0, bestShown = -1.0
for (k, pos) in stride(from: 0.40, through: 0.84, by: 0.02).enumerated() {
    let m = FocusMeter.measure(observed(starField(), sigma: 6 * abs(pos - 0.62), noise: 0.01, seed: UInt64(200 + k)), context: context)!
    let raw = Double(m.score)
    if raw > bestShown { bestShown = raw; bestPos = pos }
    _ = tracker.update(score: m.score, starSize: m.starSize, area: (0.5, 0.5), zoom: 2)
}
gate(abs(bestPos - 0.62) <= 0.021, String(format: "highest number at position %.2f (true focus 0.62)", bestPos))

print("\n== Tracker")
var t = FocusTracker()
_ = t.update(score: 10, starSize: nil, area: (0.5, 0.5), zoom: 2)
_ = t.update(score: 20, starSize: nil, area: (0.5, 0.5), zoom: 2)
let r = t.update(score: 5, starSize: nil, area: (0.5, 0.5), zoom: 2)
gate(r.reading.best >= r.reading.score && r.reading.best == t.best && r.reset == nil, String(format: "best kept above a worse reading (best %.1f, now %.1f)", r.reading.best, r.reading.score))
let moved = t.update(score: 3, starSize: nil, area: (0.6, 0.5), zoom: 2)
gate(moved.reset == "loupe area moved" && moved.reading.best == 3, "moving the loupe area starts the best again")
let zoomed = t.update(score: 4, starSize: nil, area: (0.6, 0.5), zoom: 3)
gate(zoomed.reset == "zoom changed" && zoomed.reading.best == 4, "changing zoom starts the best again")
t.reset()
let fresh = t.update(score: 2, starSize: 3.5, area: (0.6, 0.5), zoom: 3)
gate(fresh.reading.best == 2 && fresh.reading.starSize == 3.5 && fresh.reset == nil, "reset on demand starts the best again")
gate(FocusReading(score: 42.4, best: 45.2, starSize: 3.14).text == "Focus 42 · best 45 · star 3.1 px"
     && FocusReading(score: 4.24, best: 4.5, starSize: nil).text == "Focus 4.2 · best 4.5", "shown text")
gate(FocusReading(score: 43, best: 45, starSize: nil).atBest && !FocusReading(score: 40, best: 45, starSize: nil).atBest,
     "'at best' within 5%")

print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
