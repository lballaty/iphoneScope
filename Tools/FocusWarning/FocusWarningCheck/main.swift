//
// File: Tools/FocusWarning/FocusWarningCheck/main.swift
// Description: Mac check of the out-of-focus warning (DigiScope/FocusWarning.swift, Design/Focus-Warning.md; operator
//              2027-01-01). The blur measure (Crété-Roffet et al. 2007) on synthetic pictures: "dead leaves" scenes
//              (overlapping discs with power-law sizes, the standard model of natural-image statistics) and a brick
//              wall, each sharp and blurred by a Gaussian of 0.7 to 6 px, with sensor noise, at two brightnesses:
//              sharp ones read under FocusWarningWatch.hideAt, blurred ones (σ ≥ 2 px, the blur of a 0.5 m scene with
//              the focus at infinity) at or over showAt; the measure falls steadily with blur; a flat picture has too
//              little detail; brightness alone does not change it; its time on a 160 × 160 window. The watch: shown
//              only with the focus fixed, after 2 s of blurred readings, cleared after 2 s sharp (hysteresis), the
//              relative check against the best of the last minute, not on movement blur, not while mounting, a tap
//              hides it until it clears, a stale reading is ignored. Exit 1 on any failure.
//              Build (run-mac-checks.sh): xcrun swiftc -O Tools/FocusWarning/FocusWarningCheck/*.swift DigiScope/FocusWarning.swift
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940)
// Created: 2027-01-01
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: Synthetic pictures

/// A small deterministic random generator (the same pictures every run).
struct Rand {
    var s: UInt64
    mutating func next() -> Double {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return Double(s >> 11) / Double(1 << 53)
    }
}

let n = FocusBlur.side
/// Dead leaves: discs of random grey, radius drawn from a power law (r^-3 between 2 and 60 px), painted front to back.
func deadLeaves(seed: UInt64, size: Int = n + 40) -> [Double] {
    var r = Rand(s: seed)
    var img = [Double](repeating: -1, count: size * size)
    var left = size * size
    var tries = 0
    while left > 0 && tries < 20000 {
        tries += 1
        let u = r.next()
        let rad = 1 / (1 / 2.0 - u * (1 / 2.0 - 1 / 60.0))   // inverse CDF of r^-2 density for area-weighted r^-3
        let cx = r.next() * Double(size), cy = r.next() * Double(size), grey = 30 + 190 * r.next()
        let x0 = max(0, Int(cx - rad)), x1 = min(size - 1, Int(cx + rad)), y0 = max(0, Int(cy - rad)), y1 = min(size - 1, Int(cy + rad))
        if x0 > x1 || y0 > y1 { continue }
        for y in y0...y1 { for x in x0...x1 where img[y * size + x] < 0 {
            if hypot(Double(x) - cx, Double(y) - cy) <= rad { img[y * size + x] = grey; left -= 1 }
        } }
    }
    return img.map { $0 < 0 ? 128 : $0 }
}
/// Bricks: 24 × 10 px bricks with 2 px mortar, slightly varied grey.
func bricks(size: Int = n + 40) -> [Double] {
    var r = Rand(s: 7)
    var shade: [Int: Double] = [:]
    var img = [Double](repeating: 0, count: size * size)
    for y in 0..<size { for x in 0..<size {
        let row = y / 12, off = row % 2 == 0 ? 0 : 12
        let bx = (x + off) / 24
        if y % 12 < 2 || (x + off) % 24 < 2 { img[y * size + x] = 70; continue }
        let key = row * 1000 + bx
        if shade[key] == nil { shade[key] = 140 + 50 * r.next() }
        img[y * size + x] = shade[key]!
    } }
    return img
}
func gaussian(_ img: [Double], size: Int, sigma: Double) -> [Double] {
    guard sigma > 0 else { return img }
    let rad = Int(ceil(sigma * 3))
    let k = (-rad...rad).map { exp(-Double($0 * $0) / (2 * sigma * sigma)) }
    let sum = k.reduce(0, +)
    var a = img, b = img
    for y in 0..<size { for x in 0..<size {
        var s = 0.0
        for (i, d) in (-rad...rad).enumerated() { s += k[i] * img[y * size + min(size - 1, max(0, x + d))] }
        a[y * size + x] = s / sum
    } }
    for y in 0..<size { for x in 0..<size {
        var s = 0.0
        for (i, d) in (-rad...rad).enumerated() { s += k[i] * a[min(size - 1, max(0, y + d)) * size + x] }
        b[y * size + x] = s / sum
    } }
    return b
}
/// The centre n × n, scaled by `gain`, with Gaussian-ish sensor noise of `noise` levels, as 8-bit.
func frame(_ img: [Double], size: Int, gain: Double = 1, noise: Double = 2, seed: UInt64 = 1) -> [UInt8] {
    var r = Rand(s: seed)
    let o = (size - n) / 2
    var out = [UInt8](repeating: 0, count: n * n)
    for y in 0..<n { for x in 0..<n {
        let g = (r.next() + r.next() + r.next() - 1.5) * 2 * noise
        out[y * n + x] = UInt8(max(0, min(255, (img[(y + o) * size + x + o] * gain + g).rounded())))
    } }
    return out
}

let size = n + 40
let scenes: [(String, [Double])] = [("dead leaves A", deadLeaves(seed: 11)), ("dead leaves B", deadLeaves(seed: 23)),
                                    ("dead leaves C", deadLeaves(seed: 37)), ("bricks", bricks())]
// Edge width (samples, the 25th percentile) for each scene, blur σ, noise and brightness: sharp under hideAt everywhere;
// σ ≥ 3 px at full brightness and σ 6 px everywhere at or over showAt on the natural-looking scenes. The brick wall's bricks
// are only 10 px tall, which caps its edges' widths: it is caught by the relative check instead (checked below).
let sigmas = [0.0, 0.7, 1.0, 2.0, 3.0, 6.0]
var widthsByScene: [String: [Double]] = [:]
for (name, scene) in scenes {
    var values: [Double] = []
    for sigma in sigmas {
        let blurred = gaussian(scene, size: size, sigma: sigma)
        for (gain, noise) in [(1.0, 1.0), (1.0, 3.0), (0.35, 1.0), (0.35, 3.0)] {
            let m = FocusBlur.measure(frame(blurred, size: size, gain: gain, noise: noise), width: n, height: n)
            let wd = m.width ?? -1
            if gain == 1 && noise == 1 { values.append(wd) }
            print(String(format: "info: %@ σ %.1f px gain %.2f noise %.0f: edge width %.0f px, %d edges, contrast %.0f", name, sigma, gain, noise, wd, m.edges, m.contrast))
            if sigma == 0 {
                check("\(name) sharp (gain \(gain), noise \(noise)): under hideAt", m.width != nil && wd < FocusWarningWatch.hideAt, String(format: "%.0f", wd))
            }
            // Thresholds from the iPhone 12 (autofocus 5 samples, focus at infinity on a desk 20): a σ ≥ 3 px blur at
            // full brightness, and σ 6 px when dim, must show it. Dim AND noisy (gain 0.35, noise 3) is a known limit: the
            // noise's own edges read sharp (Design/Focus-Warning.md, Known limits).
            if name != "bricks" && !(gain < 1 && noise > 1) && (sigma >= 6 || (sigma >= 3 && gain == 1)) {
                check("\(name) blurred σ \(sigma) px (gain \(gain), noise \(noise)): at or over showAt", wd >= FocusWarningWatch.showAt, String(format: "%.0f", wd))
            }
        }
    }
    widthsByScene[name] = values
    check("\(name): the width rises steadily with blur", zip(values, values.dropFirst()).allSatisfy { $0.0 <= $0.1 },
          values.map { String(format: "%.0f", $0) }.joined(separator: " "))
}
let brick = widthsByScene["bricks"] ?? []
check("bricks: σ 3 px is blurred by the relative check against its sharp reading",
      brick.count == sigmas.count && FocusWarningWatch.blurred(brick[4], best: brick[0], showing: false),
      brick.map { String(format: "%.0f", $0) }.joined(separator: " "))
check("bricks: σ 0.7 px is not (within 1.6× of sharp)", brick.count == sigmas.count && !FocusWarningWatch.blurred(brick[1], best: brick[0], showing: false))
// Brightness alone does not change it (a width in pixels).
let leaves = deadLeaves(seed: 11)
let bright = FocusBlur.measure(frame(leaves, size: size, gain: 1, noise: 0), width: n, height: n).width ?? -1
let dim = FocusBlur.measure(frame(leaves, size: size, gain: 0.5, noise: 0), width: n, height: n).width ?? -1
check("brightness alone changes the width by at most 1 px", abs(bright - dim) <= 1, String(format: "%.0f vs %.0f", bright, dim))
// A flat picture (a wall, the sky) has too little to judge.
let flat = [UInt8](repeating: 120, count: n * n)
check("flat picture: too little to judge (nil)", FocusBlur.measure(flat, width: n, height: n).width == nil)
check("flat picture with noise only: too little to judge",
      FocusBlur.measure(frame([Double](repeating: 120, count: size * size), size: size, noise: 2), width: n, height: n).width == nil)
check("zoom step: 1 under 2×, 2 at 2×, 4 at 4.5×", FocusBlur.step(zoom: 1.9) == 1 && FocusBlur.step(zoom: 2) == 2 && FocusBlur.step(zoom: 4.5) == 4)
// Cost on the 160 × 160 window.
let sample = frame(leaves, size: size)
let t0 = CFAbsoluteTimeGetCurrent()
var sink = 0.0
for _ in 0..<200 { sink += FocusBlur.measure(sample, width: n, height: n).width ?? 0 }
let ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000 / 200
print(String(format: "info: measure on %d × %d: %.3f ms on this Mac (sink %.1f)", n, n, ms, sink))
check("measure under 2 ms on a Mac", ms < 2, String(format: "%.3f ms", ms))

// MARK: The watch

// Widths (live-frame px): blurred 12, between hideAt and showAt 8, sharp 5.
func reading(_ width: Double?, at: Double, zoom: Double = 1) -> FocusBlur.Reading {
    FocusBlur.Reading(width: width, edges: 200, contrast: 30, at: at, zoom: zoom, ms: 0.1)
}
func run(_ w: inout FocusWarningWatch, blur: Double?, from: Double, to: Double, fixed: Bool = true, scope: Bool = true,
         mounting: Bool = false, motion: Double? = nil, zoom: Double = 1) -> [FocusWarningWatch.Event] {
    var out: [FocusWarningWatch.Event] = []
    var t = from
    while t <= to + 1e-9 {
        let width = blur.map { $0 < 1.01 ? $0 * 16 : $0 }   // 0.9 → 14.4, 0.7 → 11.2, 0.5 → 8, 0.3 → 4.8, 0.2 → 3.2
        out += w.step(now: t, .init(reading: reading(width, at: t, zoom: zoom), focusFixed: fixed, scope: scope, mounting: mounting, motionBlurPx: motion))
        t += 0.5
    }
    return out
}
func shownCount(_ e: [FocusWarningWatch.Event]) -> Int { e.filter { if case .shown = $0 { true } else { false } }.count }
func clearedCount(_ e: [FocusWarningWatch.Event]) -> Int { e.filter { if case .cleared = $0 { true } else { false } }.count }

var w1 = FocusWarningWatch()
let early = run(&w1, blur: 0.7, from: 0, to: 1.5)
check("blurred under 2 s: not shown yet", shownCount(early) == 0 && w1.shown == nil)
let later = run(&w1, blur: 0.7, from: 2, to: 3)
check("blurred 2 s with the focus fixed: shown once", shownCount(later) == 1 && w1.visible != nil)
check("the shown event names the values", { if case .shown(_, let d)? = later.first { d.contains("edge width 11 samples") && d.contains("Scope") } else { false } }())
let middle = run(&w1, blur: 0.5, from: 3.5, to: 10)
check("between hideAt and showAt while shown: stays (hysteresis)", clearedCount(middle) == 0 && w1.shown != nil)
let sharp = run(&w1, blur: 0.3, from: 10.5, to: 12.5)
check("sharp 2 s: cleared", clearedCount(sharp) == 1 && w1.shown == nil)

var w2 = FocusWarningWatch()
check("focus not fixed (autofocus): never shown", shownCount(run(&w2, blur: 0.9, from: 0, to: 20, fixed: false)) == 0)
var w3 = FocusWarningWatch()
check("movement blur 2 px: not judged", shownCount(run(&w3, blur: 0.9, from: 0, to: 20, motion: 2)) == 0)
var w3b = FocusWarningWatch()
check("movement blur 0.3 px: judged (shown)", shownCount(run(&w3b, blur: 0.9, from: 0, to: 5, motion: 0.3)) == 1)
var w4 = FocusWarningWatch()
check("while mounting: never shown", shownCount(run(&w4, blur: 0.9, from: 0, to: 20, mounting: true)) == 0)
var w5 = FocusWarningWatch()
check("too little detail: never shown", shownCount(run(&w5, blur: nil, from: 0, to: 20)) == 0)
var w6 = FocusWarningWatch()
_ = run(&w6, blur: 0.9, from: 0, to: 3)
check("a tap hides it", w6.dismiss() && w6.visible == nil && w6.shown != nil)
check("… a second tap does nothing", !w6.dismiss())
_ = run(&w6, blur: 0.9, from: 3.5, to: 10)
check("… and it stays hidden while still blurred", w6.visible == nil)
_ = run(&w6, blur: 0.2, from: 10.5, to: 13)
_ = run(&w6, blur: 0.9, from: 13.5, to: 16)
check("… until it clears: the next episode shows again", w6.visible != nil)
var w7 = FocusWarningWatch()
_ = run(&w7, blur: 0.9, from: 0, to: 3)
let unfixed = w7.step(now: 3.5, .init(reading: reading(14, at: 3.5), focusFixed: false, scope: true))
check("autofocus back on: cleared at once", clearedCount(unfixed) == 1 && w7.shown == nil)
// Relative: sharp at 4 for a while, then 8.8 (under showAt 11, over 1.6 × 4 and hideAt 8): blurred.
var w8 = FocusWarningWatch()
_ = run(&w8, blur: 0.25, from: 0, to: 10)
check("relative: 0.2 more blurred than the best of the last minute shows it", shownCount(run(&w8, blur: 0.55, from: 10.5, to: 13)) == 1)
var w9 = FocusWarningWatch()
_ = run(&w9, blur: 0.25, from: 0, to: 10, zoom: 1)
check("relative: not against a best at another zoom", shownCount(run(&w9, blur: 0.55, from: 10.5, to: 13, zoom: 3)) == 0)
var w10 = FocusWarningWatch()
let stale = w10.step(now: 10, .init(reading: reading(14, at: 5), focusFixed: true, scope: true))
check("a stale reading (5 s old) is ignored", stale.isEmpty && w10.blurredSince == nil)
var w11 = FocusWarningWatch()
_ = run(&w11, blur: 0.9, from: 0, to: 3, scope: false)
check("manual focus: shown, marked not Scope", w11.shown?.scope == false)
check("judgedBlurred follows the latest reading", w11.judgedBlurred)

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
