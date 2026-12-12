//
// File: Tools/AstroMeasurements/StarStackCheck/main.swift
// Description: Mac proof of long astro stacks and star trails (DigiScope/StarStack.swift, with DarkFrames and
//              PhotoStacker), with pass/fail gates. A synthetic sky (150 stars, a faint nebula below one frame's noise)
//              seen by a sensor with dark current, hot pixels and noise; the sky turns 0.03 degrees and drifts about a
//              pixel per frame, with jitter. 60 frames are made one at a time, as they would arrive, and go through the
//              app's path: dark subtraction, star detection, matching to the previous frame, chaining to the first,
//              running mean.
//              Gates: stars found where they are; alignment matches the known motion; the running mean equals the
//              ordinary mean of the same frames; noise falls as 1/sqrt(frames); the nebula, invisible in one frame,
//              stands out in the stack; dark subtraction puts the sky back at its true level; memory does not grow
//              with the number of frames; a frame whose stars have left is refused; a starless night scene is aligned
//              by picture instead; lighten combining keeps each pixel's brightest value (star trails).
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/starstack-check Tools/AstroMeasurements/StarStackCheck/main.swift \
//                  DigiScope/StarStack.swift DigiScope/DarkFrames.swift DigiScope/LuckyImaging.swift DigiScope/PhotoStacker.swift
//                /tmp/starstack-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
//

import CoreImage
import Darwin
import Foundation

setvbuf(stdout, nil, _IONBF, 0)

let linear = CGColorSpace(name: CGColorSpace.linearSRGB)!
let context = CIContext(options: [.workingColorSpace: linear, .outputColorSpace: linear])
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

func residentMB() -> Double {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
    }
    return kr == KERN_SUCCESS ? Double(info.resident_size) / 1_048_576 : -1
}

let W = 1200, H = 900
let skyLevel: Float = 0.05, darkLevel: Float = 0.03, noise = 0.02, starSigma = 1.3
let centre = CGPoint(x: Double(W) / 2, y: Double(H) / 2)
let extent = CGRect(x: 0, y: 0, width: W, height: H)

var rng = SplitMix(state: 2026)
// Sky (coordinates of frame 0), Core Image convention: y up.
let skyStars: [(x: Double, y: Double, amp: Double)] = (0..<150).map { _ in
    (rng.uniform() * Double(W), rng.uniform() * Double(H), 0.05 + 0.9 * pow(rng.uniform(), 3))
}
let nebula = (x: 820.0, y: 300.0, sigma: 30.0, amp: 0.01)
var hotPixels: [(Int, Int)] = []
for _ in 0..<40 { hotPixels.append((Int(rng.uniform() * Double(W)), Int(rng.uniform() * Double(H)))) }

/// Sky -> frame i: turn by i x 0.03 deg about the centre, drift (0.9, -0.6) px per frame, jitter.
var jitter: [CGPoint] = []
func skyToFrame(_ i: Int) -> CGAffineTransform {
    while jitter.count <= i { jitter.append(i == 0 ? .zero : CGPoint(x: 0.6 * rng.normal(), y: 0.6 * rng.normal())) }
    let angle = Double(i) * 0.03 * .pi / 180
    return CGAffineTransform(translationX: -centre.x, y: -centre.y)
        .concatenating(CGAffineTransform(rotationAngle: angle))
        .concatenating(CGAffineTransform(translationX: centre.x + 0.9 * Double(i) + jitter[i].x, y: centre.y - 0.6 * Double(i) + jitter[i].y))
}

func render(_ grey: [Float]) -> CIImage {
    var rgba = [Float](repeating: 1, count: W * H * 4)
    for i in 0..<(W * H) { rgba[i * 4] = grey[i]; rgba[i * 4 + 1] = grey[i]; rgba[i * 4 + 2] = grey[i] }
    let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
    return CIImage(bitmapData: data, bytesPerRow: W * 16, size: CGSize(width: W, height: H), format: .RGBAf, colorSpace: linear)
}

/// Frame i as the sensor gives it: sky moved by skyToFrame(i), plus dark current, hot pixels, noise.
/// withSky false: a dark frame (scope capped).
func frame(_ i: Int, withSky: Bool = true, stars: Bool = true, seed: UInt64) -> (image: CIImage, grey: [Float]) {
    var r = SplitMix(state: seed)
    var g = [Float](repeating: darkLevel + (withSky ? skyLevel : 0), count: W * H)
    if withSky {
        let t = skyToFrame(i)
        func blob(_ x: Double, _ y: Double, _ sigma: Double, _ amp: Double) {
            let p = CGPoint(x: x, y: y).applying(t)
            let reach = Int(sigma * 4) + 1
            let cx = Int(p.x), cy = Int(Double(H) - p.y)
            let rows = (max(0, cy - reach), min(H, cy + reach)), cols = (max(0, cx - reach), min(W, cx + reach))
            guard rows.0 < rows.1, cols.0 < cols.1 else { return }   // moved out of the view
            for row in rows.0..<rows.1 { for col in cols.0..<cols.1 {
                let dx = Double(col) + 0.5 - Double(p.x), dy = (Double(H) - Double(row) - 0.5) - Double(p.y)
                g[row * W + col] += Float(amp * exp(-(dx * dx + dy * dy) / (2 * sigma * sigma)))
            } }
        }
        if stars { for s in skyStars { blob(s.x, s.y, starSigma, s.amp) } }
        blob(nebula.x, nebula.y, nebula.sigma, nebula.amp)
    }
    for (x, y) in hotPixels { g[(H - 1 - y) * W + x] += 0.4 }
    for k in g.indices { g[k] = max(0, g[k] + Float(noise * r.normal())) }
    return (render(g), g)
}

func greyOf(_ img: CIImage, _ rect: CGRect) -> [Float] {
    LuckyImaging.grey(img, rect: rect, scale: 1, width: Int(rect.width), height: Int(rect.height), context: context)
}
func stats(_ v: [Float]) -> (mean: Double, sd: Double) {
    let m = Double(v.reduce(0, +)) / Double(v.count)
    return (m, (v.map { pow(Double($0) - m, 2) }.reduce(0, +) / Double(v.count)).squareRoot())
}

// MARK: - Dark frames

print("== Dark frames for the stack (8, scope capped)")
let darks = (0..<8).map { frame(0, withSky: false, seed: 900 + UInt64($0)).image }
let master = DarkFrames.master(darks)!
let dm = DarkFrames.measure(master, context: context)
gate(abs(dm.mean - Double(darkLevel)) < 0.002 && DarkFrames.problem(mean: dm.mean) == nil,
     String(format: "master accepted, average %.4f (dark current %.3f)", dm.mean, darkLevel))

// MARK: - Detection

print("\n== Stars in the first frame")
let f0 = frame(0, seed: 1)
let found = StarField.detect(DarkFrames.subtract(master, from: f0.image), context: context)
let brightest = skyStars.sorted { $0.amp > $1.amp }.prefix(30)
let located = brightest.filter { s in found.contains { hypot($0.x - s.x, $0.y - s.y) < 0.5 } }.count
gate(found.count >= StarField.minStarsForStarAlignment && located >= 24,
     "\(found.count) stars found; \(located) of the 30 brightest within 0.5 px of where they are")

// MARK: - The stack, frame by frame

print("\n== 60 frames: dark subtracted, matched to the previous, chained to the first, running mean")
let count = 60
var previous = found
var chain = CGAffineTransform.identity
var mean = RunningMean(extent: extent)!
var trails = RunningMax(extent: extent)!
var cpuMax = f0.grey
var aligned: [CIImage] = []
var errors: [Double] = []
var refused = 0
var rssAt10 = 0.0
let testPoints = [CGPoint(x: 100, y: 100), CGPoint(x: 1100, y: 100), CGPoint(x: 600, y: 450), CGPoint(x: 100, y: 800), CGPoint(x: 1100, y: 800)]
let started = Date()
for i in 0..<count { autoreleasepool {
    // One frame's work in its own pool, as the app does (a Swift task does not drain one per frame: without it
    // memory grew by a frame's size each frame on a Mac, 2026-12-12).
    let f = i == 0 ? f0 : frame(i, seed: UInt64(10 + i))
    let corrected = DarkFrames.subtract(master, from: f.image)
    let stars = i == 0 ? found : StarField.detect(corrected, context: context)
    if i > 0 {
        guard let m = StarField.match(stars, to: previous) else { refused += 1; return }
        chain = m.transform.concatenating(chain)
        // Known: frame i -> sky -> frame 0.
        let truth = skyToFrame(i).inverted().concatenating(skyToFrame(0))
        errors.append(testPoints.map { p in hypot(p.applying(chain).x - p.applying(truth).x, p.applying(chain).y - p.applying(truth).y) }.max() ?? 99)
    }
    previous = stars
    let onto = corrected.transformed(by: chain).clampedToExtent().cropped(to: extent)
    mean.add(onto)
    if i < 10 { aligned.append(onto) }
    trails.add(f.image)
    for k in cpuMax.indices where f.grey[k] > cpuMax[k] { cpuMax[k] = f.grey[k] }
    if i == 10 { rssAt10 = residentMB() }
} }
let seconds = Date().timeIntervalSince(started)
let rssEnd = residentMB()
let worst = errors.max() ?? 99, rmsErr = (errors.map { $0 * $0 }.reduce(0, +) / Double(max(1, errors.count))).squareRoot()
print(String(format: "  %d frames combined, %d refused, %.1f s on this Mac; final turn %.2f deg, drift (%.0f, %.0f) px",
             mean.count, refused, seconds, Double(count - 1) * 0.03, 0.9 * Double(count - 1), -0.6 * Double(count - 1)))
gate(refused == 0 && mean.count == count, "every frame matched")
gate(rmsErr < 0.35 && worst < 0.8, String(format: "alignment vs the known motion, worst corner of each frame: RMS %.3f px, worst %.3f px", rmsErr, worst))
gate(rssEnd - rssAt10 < 80, String(format: "memory: %.0f MB after 10 frames, %.0f MB after %d (grows by %.0f MB)", rssAt10, rssEnd, count, rssEnd - rssAt10))

// Running mean against an ordinary mean of the same 10 frames. The ordinary mean is summed in Core Image's half-float
// working format (about 0.0005 per step on bright star pixels), so it is the less exact of the two.
let check = RunningMean(extent: extent)!
for a in aligned { check.add(a) }
let probe = CGRect(x: 300, y: 200, width: 200, height: 200)
let diff = zip(greyOf(check.image, probe), greyOf(PhotoStacker.average(aligned, extent: extent)!, probe)).map { abs($0 - $1) }.max() ?? 1
gate(diff < 0.003, String(format: "running mean = ordinary mean of the same 10 frames (largest difference %.4f, within half-float steps)", diff))

// Noise and the sky level in an empty patch (chosen away from stars in frame 0's coordinates).
let truthMap = frame(0, withSky: true, seed: 1).grey   // only used to pick an empty patch
_ = truthMap
func emptyPatch() -> CGRect {
    for y in stride(from: 150, to: H - 200, by: 40) { for x in stride(from: 150, to: W - 200, by: 40) {
        let r = CGRect(x: x, y: y, width: 60, height: 60)
        let clear = skyStars.allSatisfy { s in !r.insetBy(dx: -8, dy: -8).contains(CGPoint(x: s.x, y: s.y)) }
            && hypot(Double(r.midX) - nebula.x, Double(r.midY) - nebula.y) > 4 * nebula.sigma
            && hotPixels.allSatisfy { !r.insetBy(dx: -150, dy: -150).contains(CGPoint(x: $0.0, y: $0.1)) }
        if clear { return r }
    } }
    return CGRect(x: 40, y: 40, width: 60, height: 60)
}
let patch = emptyPatch()
let single = stats(greyOf(DarkFrames.subtract(master, from: f0.image), patch))
let stacked = stats(greyOf(mean.image, patch))
let expected = noise / Double(count).squareRoot()
gate(stacked.sd <= expected * 1.3 && stacked.sd < single.sd / 4,
     String(format: "noise %.4f in one frame -> %.4f in the stack (1/sqrt(%d) gives %.4f)", single.sd, stacked.sd, count, expected))
gate(abs(stacked.mean - Double(skyLevel)) < 0.003,
     String(format: "dark subtracted: sky at %.4f (true sky %.3f; without dark frames it would be %.3f)", stacked.mean, skyLevel, skyLevel + darkLevel))

// The nebula: per-pixel signal over noise in one frame and in the stack.
let neb = CGRect(x: nebula.x - 15, y: nebula.y - 15, width: 30, height: 30)
let nebSingle = (stats(greyOf(DarkFrames.subtract(master, from: f0.image), neb)).mean - single.mean) / single.sd
let nebStack = (stats(greyOf(mean.image, neb)).mean - stacked.mean) / stacked.sd
gate(nebStack >= 3 && nebStack > 5 * nebSingle,
     String(format: "faint nebula: %.1f x the noise in one frame, %.1f x in the stack", nebSingle, nebStack))

// MARK: - Refusals and night scenes

print("\n== Refusals and night scenes")
let gone = StarField.detect(DarkFrames.subtract(master, from: frame(0, stars: false, seed: 77).image), context: context)
gate(StarField.match(gone, to: found) == nil, "a frame whose stars have left the view is refused (\(gone.count) stars found in it)")
// A night scene: lit shapes (windows, lamps, tree tops) of many sizes on a dark ground, no stars.
var tex = [Float](repeating: 0.08, count: W * H)
var tr = SplitMix(state: 5)
for _ in 0..<400 {
    let cx = Int(tr.uniform() * Double(W)), cy = Int(tr.uniform() * Double(H))
    let rw = 4 + Int(40 * tr.uniform()), rh = 4 + Int(40 * tr.uniform()), v = Float(0.1 + 0.5 * tr.uniform())
    for row in max(0, cy - rh)..<min(H, cy + rh) { for col in max(0, cx - rw)..<min(W, cx + rw) { tex[row * W + col] = v } }
}
let night = render(tex).clampedToExtent().applyingGaussianBlur(sigma: 1.5).cropped(to: extent)
let moved = night.transformed(by: CGAffineTransform(translationX: 7.4, y: -3.2)).clampedToExtent().cropped(to: extent)
let nightStars = StarField.detect(night, context: context).count
let shift = StarField.pictureShift(of: moved, onto: night, context: context)
gate(nightStars < StarField.minStarsForStarAlignment && shift.map { hypot($0.x + 7.4, $0.y - 3.2) < 0.5 } == true,
     String(format: "night scene without stars (%d found): aligned by picture instead, shift (%.2f, %.2f) for (-7.40, 3.20)",
            nightStars, shift?.x ?? .nan, shift?.y ?? .nan))
// Regression (device slot 2026-12-12 02:17: black, noisy frames gave an accepted shift of (-266, -172) px).
func blackFrame(_ seed: UInt64) -> CIImage {
    var r = SplitMix(state: seed)
    return render((0..<(W * H)).map { _ in Float(max(0, 0.004 + 0.003 * r.normal())) })
}
let b1 = blackFrame(301), b2 = blackFrame(302)
gate(StarField.pictureShift(of: b2, onto: b1, context: context) == nil,
     "two black, noisy frames: no false alignment accepted (normalised correlation below \(StarField.minPictureCorrelation))")
let dBlack = StarField.detail(b1, context: context), dNight = StarField.detail(night, context: context)
gate(dBlack < StarField.minDetail && dNight >= StarField.minDetail,
     String(format: "detail: black frame %.4f (combined as taken), night scene %.4f (lined up by picture); limit %.2f",
            dBlack, dNight, StarField.minDetail))
if let today = PhotoStacker.alignment(of: moved, to: night) {
    // Information for the lead: today's Stack alignment on the same frames (not used by long stacks).
    print(String(format: "  (info) today's Stack alignment on the same night scene: (%.2f, %.2f) for (-7.40, 3.20)", today.x, today.y))
}

// MARK: - Star trails

print("\n== Star trails (lighten)")
let full = CGRect(x: 0, y: 0, width: W, height: H)
let gpu = greyOf(trails.image, full)
var cpuTop = [Float](repeating: 0, count: W * H)
for row in 0..<H { for col in 0..<W { cpuTop[row * W + col] = cpuMax[row * W + col] } }
let lighten = zip(gpu, cpuTop).map { abs($0 - $1) }.max() ?? 1
gate(lighten < 0.002, String(format: "each pixel keeps its brightest value over %d frames (largest difference %.4f, half-float buffer)", trails.count, lighten))
let star = skyStars.max { $0.amp < $1.amp }!
let startPt = CGPoint(x: star.x, y: star.y).applying(skyToFrame(0)), endPt = CGPoint(x: star.x, y: star.y).applying(skyToFrame(count - 1))
let mid = CGPoint(x: (startPt.x + endPt.x) / 2, y: (startPt.y + endPt.y) / 2)
let midValue = greyOf(trails.image, CGRect(x: floor(mid.x) - 1, y: floor(mid.y) - 1, width: 3, height: 3)).max() ?? 0
gate(Double(midValue) > Double(skyLevel + darkLevel) + 0.3 * star.amp,
     String(format: "the brightest star leaves a trail (%.0f px long; middle of the trail at %.3f over a sky of %.3f)",
            hypot(endPt.x - startPt.x, endPt.y - startPt.y), midValue, skyLevel + darkLevel))

print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
