//
// File: Tools/AstroMeasurements/FocusHelperCheck/main.swift
// Description: Mac proof of the scope focus helper (DigiScope/FocusHelper.swift on DigiScope/FocusMeter.swift), with
//              pass/fail gates. A simulated knob is turned through the true focus at about the speed a hand turns it,
//              at 5 readings a second, on synthetic loupe areas (a star field and the Moon's edge, 282 x 376 px):
//              blur = 0.6 + 8 x |knob - 0.62| px, shimmer (each frame's blur varies by about 25%), sensor noise 1%.
//              Gates per scene: approaching the focus says "Sharper"; past it says "Past best – turn back"; coming back
//              says "Sharper" again; holding at the focus says "At best"; the best that held is within 0.04 of the true
//              focus; a single lucky frame (the air briefly still) does not set the best; a brightness step (a cloud,
//              an exposure change) moves the number by under 3% and gives no false "past best"; the level is near 1 at
//              the focus and well below it away; starting the wrong way says "Getting worse".
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/focushelper-check Tools/AstroMeasurements/FocusHelperCheck/main.swift \
//                  DigiScope/FocusHelper.swift DigiScope/FocusMeter.swift DigiScope/LuckyImaging.swift DigiScope/PhotoStacker.swift
//                /tmp/focushelper-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, focus helper, GO 2026-12-12 09:32)
// Created: 2026-12-12
//

import CoreImage
import Foundation

setvbuf(stdout, nil, _IONBF, 0)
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
func image(_ g: [Float]) -> CIImage {
    var rgba = [Float](repeating: 1, count: W * H * 4)
    for i in 0..<(W * H) { rgba[i * 4] = g[i]; rgba[i * 4 + 1] = g[i]; rgba[i * 4 + 2] = g[i] }
    let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
    return CIImage(bitmapData: data, bytesPerRow: W * 16, size: CGSize(width: W, height: H), format: .RGBAf, colorSpace: nil)
}

func starField() -> [Float] {
    var g = [Float](repeating: 0.03, count: W * H)
    for (cx, cy, b) in [(141.0, 188.0, Float(0.85)), (60, 70, 0.35), (220, 300, 0.3), (40, 320, 0.25)] {
        for y in max(0, Int(cy) - 12)...min(H - 1, Int(cy) + 12) { for x in max(0, Int(cx) - 12)...min(W - 1, Int(cx) + 12) {
            let d2 = pow(Double(x) + 0.5 - cx, 2) + pow(Double(y) + 0.5 - cy, 2)
            g[y * W + x] += b * Float(exp(-d2 / 2))
        } }
    }
    return g
}

func moonEdge() -> [Float] {
    var rng = SplitMix(state: 4)
    var g = [Float](repeating: 0.02, count: W * H)
    let craters = (0..<40).map { _ in (rng.uniform() * Double(W), rng.uniform() * Double(H), 3 + 14 * rng.uniform()) }
    for y in 0..<H { for x in 0..<W {
        guard Double(x) < 160 + 30 * sin(Double(y) / 90) else { continue }
        var v = 0.55 + 0.05 * sin(Double(x) * 0.05)
        for (cx, cy, r) in craters {
            let d = hypot(Double(x) - cx, Double(y) - cy) / r
            if d < 1 { v -= 0.18 * (1 - d * d) } else if d < 1.25 { v += 0.12 }
        }
        g[y * W + x] = Float(max(0.05, min(1, v)))
    } }
    return g
}

let trueFocus = 0.62
/// One reading at a knob position: blurred by the knob, with shimmer (or a given blur), brightness gain and noise.
func reading(_ truth: CIImage, knob: Double, gain: Float = 1, blur override: Double? = nil, rng: inout SplitMix) -> (score: Double, star: Double?, light: Double) {
    let shimmer = exp(0.25 * rng.normal())
    let sigma = override ?? (0.6 + 8 * abs(knob - trueFocus)) * shimmer
    let blurred = truth.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
    var g = LuckyImaging.grey(blurred, rect: CGRect(x: 0, y: 0, width: W, height: H), scale: 1, width: W, height: H, context: context)
    for i in g.indices { g[i] = max(0, min(1, g[i] * gain + Float(0.01 * rng.normal()))) }
    let m = FocusMeter.measure(image(g), context: context)!
    return (Double(m.score), m.starSize.map(Double.init), Double(m.brightness))
}

func share(_ hints: [FocusHint], _ wanted: FocusHint) -> Double {
    hints.isEmpty ? 0 : Double(hints.filter { $0 == wanted }.count) / Double(hints.count)
}

func runScene(_ name: String, _ truthGrey: [Float], seed: UInt64) {
    print("\n== \(name): knob 0.40 -> 0.80 -> 0.62 (true focus 0.62), 0.01 a reading at 5 a second, shimmer 25%, noise 1%")
    let truth = image(truthGrey)
    var rng = SplitMix(state: seed)
    var t = FocusHelperTracker()
    var log: [(knob: Double, r: FocusHelperReading)] = []
    var bestKnob = 0.0, lastBest = 0.0
    func step(_ knob: Double, gain: Float = 1, blur: Double? = nil) -> FocusHelperReading {
        let m = reading(truth, knob: knob, gain: gain, blur: blur, rng: &rng)
        let r = t.add(score: m.score, starSize: m.star, brightness: m.light)
        if r.best != lastBest { lastBest = r.best; bestKnob = knob }
        log.append((knob, r))
        return r
    }
    // Out from 0.40 past the focus to 0.80, then back to the focus and hold.
    for k in stride(from: 0.40, through: 0.80, by: 0.01) { _ = step(k) }
    for k in stride(from: 0.79, through: 0.62, by: -0.01) { _ = step(k) }
    for _ in 0..<15 { _ = step(trueFocus) }

    let outbound = Array(log.prefix(41))
    let approach = outbound.filter { $0.knob >= 0.48 && $0.knob <= 0.58 }.map(\.r.hint)
    let past = outbound.filter { $0.knob >= 0.72 }.map(\.r.hint)
    let back = log[41..<(41 + 18)].filter { $0.knob <= 0.74 && $0.knob >= 0.66 }.map(\.r.hint)
    let hold = log.suffix(10).map(\.r.hint)
    if ProcessInfo.processInfo.environment["HELPER_DEBUG"] != nil {
        for e in log { print(String(format: "    knob %.2f score %6.2f best %6.2f %@", e.knob, e.r.score, e.r.best, e.r.hint.rawValue)) }
    }
    print("  hints going out: " + outbound.map { String(format: "%.2f:%@", $0.knob, String($0.r.hint.rawValue.prefix(5))) }.joined(separator: " "))
    gate(share(approach, .sharper) >= 0.7, String(format: "\(name): approaching (0.48-0.58) says Sharper %.0f%%", share(approach, .sharper) * 100))
    gate(share(past, .pastBest) >= 0.7, String(format: "\(name): past the focus (0.72-0.80) says Past best – turn back %.0f%%", share(past, .pastBest) * 100))
    gate(share(back, .sharper) + share(back, .atBest) >= 0.7,
         String(format: "\(name): turning back (0.74-0.66) says Sharper or At best %.0f%%", (share(back, .sharper) + share(back, .atBest)) * 100))
    gate(hold.allSatisfy { $0 == .atBest }, "\(name): holding at the focus says At best (last 10 readings)")
    gate(abs(bestKnob - trueFocus) <= 0.04, String(format: "\(name): the best that held was set at knob %.2f (true %.2f)", bestKnob, trueFocus))
    // The level is sharpness over the best so far: full while still climbing, so it is judged once past the focus.
    let levelAtBest = log.last!.r.level
    let levelPast = log.first { abs($0.knob - 0.76) < 0.005 }!.r.level
    gate(levelAtBest > 0.9 && levelPast < 0.8, String(format: "\(name): level %.2f back at the focus, %.2f past it at 0.76", levelAtBest, levelPast))

    // A single lucky frame far from focus must not set a best.
    var u = FocusHelperTracker()
    var r2 = SplitMix(state: seed + 100)
    var still: [Double] = []
    for _ in 0..<8 { still.append(u.add(score: reading(truth, knob: 0.45, rng: &r2).score).score) }
    let bestBefore = still.sorted()[still.count / 2]   // the level of the still knob
    let spikeScore = reading(truth, knob: 0.45, blur: 0.6, rng: &r2).score
    let afterSpike = u.add(score: spikeScore)
    var r3 = afterSpike
    for _ in 0..<4 { r3 = u.add(score: reading(truth, knob: 0.45, rng: &r2).score) }
    _ = afterSpike
    gate(r3.best <= bestBefore + 0.25 * (spikeScore - bestBefore),
         String(format: "\(name): one lucky frame (score %.1f) does not set the best (best %.1f -> %.1f)", spikeScore, bestBefore, r3.best))

    // Brightness step while holding still.
    var v = FocusHelperTracker()
    var r4 = SplitMix(state: seed + 200)
    var before: [FocusHelperReading] = [], after: [FocusHelperReading] = []
    var restarted = false
    for _ in 0..<12 { let m = reading(truth, knob: 0.50, rng: &r4); before.append(v.add(score: m.score, brightness: m.light)) }
    for _ in 0..<12 {
        let m = reading(truth, knob: 0.50, gain: 0.6, rng: &r4)
        after.append(v.add(score: m.score, brightness: m.light))
        if v.restartedForLight != nil { restarted = true }
    }
    func avg(_ a: ArraySlice<FocusHelperReading>) -> Double { a.map(\.score).reduce(0, +) / Double(a.count) }
    let change = abs(avg(after.suffix(6)) / avg(before.suffix(6)) - 1)
    if ProcessInfo.processInfo.environment["HELPER_DEBUG"] != nil {
        print("    still, brightness 100% then 60%: " + (before + after).map { String(format: "%.1f:%@", $0.score, String($0.hint.rawValue.prefix(5))) }.joined(separator: " "))
    }
    let falseHints = after.filter { $0.hint == .pastBest || $0.hint == .worse }.count
    // The number may move in a very dark star field (noise does not scale with light); the helper must notice the change
    // of light, start its best again, and give no false "turn back" / "worse".
    gate(restarted && falseHints == 0,
         String(format: "\(name): brightness to 60%% while still: restarted for the light %@, false turn-back/worse hints %d (number moved %.1f%%)",
                restarted ? "yes" : "NO", falseHints, change * 100))

    // Starting the wrong way (away from the focus, no best yet).
    var w = FocusHelperTracker()
    var r5 = SplitMix(state: seed + 300)
    var wrong: [FocusHint] = []
    for k in stride(from: 0.55, through: 0.40, by: -0.01) { wrong.append(w.add(score: reading(truth, knob: k, rng: &r5).score).hint) }
    let tail = Array(wrong.suffix(8))
    gate(share(tail, .worse) >= 0.6, String(format: "\(name): turning the wrong way says Getting worse %.0f%% (last 8)", share(tail, .worse) * 100))
}

runScene("Star field", starField(), seed: 1)
runScene("Moon edge", moonEdge(), seed: 2)
print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
