//
// File: Tools/AstroMeasurements/LuckyImagingCheck/main.swift
// Description: Mac proof of the app's lucky-imaging code (DigiScope/LuckyImaging.swift), with pass/fail gates.
//              1. Synthetic runs: a banded planet on a dark sky and a Moon close-up with a terminator, each as
//                 120 frames with known seeing blur (varying per frame), known drift and jitter, brightness
//                 flicker and sensor noise. Gates: the score ranks frames by their true blur; alignment matches
//                 the known shifts; the lucky stack is closer to the true picture than the best single frame and
//                 than averaging every frame; brightness is kept. Today's Stack (PhotoStacker) is reported for
//                 comparison only.
//              2. Edge cases: dark frames are refused with a reason, one frame comes back as itself, the
//                 streaming selector keeps exactly the best N, and the score ignores brightness changes.
//              2b. The app's frame collector (LuckyRunner) fed camera-format (4:2:0) frames at 30 a second: every
//                 frame counted, the best kept, faithful frame copies, the in-app brightness self-check, and the
//                 saved HEIC with the setup in its description and the shutter and ISO in EXIF.
//              2c. Spare frames and the motion sensor (plan B6): a small turn read from two attitudes, the motion
//                 model fitted and refused when it can't be trusted, failed frames replaced by spares (Lucky and
//                 Stack), frames of another scene refused, and the sensor off by default (predictions logged) but
//                 able, behind its switch, to find frames moved beyond the picture search.
//              2d. The alignment (FrameAlignment, B6 rework after the research review): one-channel grey readback,
//                 phase correlation on a known sub-pixel move, unrelated pictures untrusted, the ±2 px edge refused,
//                 the drift line and its outlier test, a drifting Moon behind a fixed eyepiece ring, 150 and 330 px
//                 moves found or refused (never wrong), a wrong start never accepted, low detail never wrong, noise
//                 and brightness changes, Stack's sharpness, and the cost per frame at 1504 x 1128.
//              3. Real material (optional): a folder of photos or a video (.mov/.mp4) -> stacked PNG + report.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root; keep outputs out of git):
//                swiftc -O -o /tmp/lucky-check Tools/AstroMeasurements/LuckyImagingCheck/main.swift \
//                  DigiScope/LuckyImaging.swift DigiScope/LuckyRunner.swift DigiScope/PhotoStacker.swift \
//                  DigiScope/FrameAlignment.swift DigiScope/EyepieceRing.swift
//                /tmp/lucky-check                                  (synthetic gates)
//                /tmp/lucky-check <folder|video> [keep fraction] [output.png]   (real frames)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//              the photo's record says "Lucky (small bright object)"; no target's record names the Moon or a planet
//

import AVFoundation
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
var failures: [String] = []

func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

// MARK: - Seeded random numbers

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

// MARK: - Images from and to float buffers (RGBA, top row first)

func image(from rgba: [Float], width w: Int, height h: Int) -> CIImage {
    let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
    return CIImage(bitmapData: data, bytesPerRow: w * 16, size: CGSize(width: w, height: h),
                   format: .RGBAf, colorSpace: nil)
}

func pixels(_ img: CIImage, width w: Int, height h: Int) -> [Float] {
    var out = [Float](repeating: 0, count: w * h * 4)
    context.render(img, toBitmap: &out, rowBytes: w * 16, bounds: CGRect(x: 0, y: 0, width: w, height: h),
                   format: .RGBAf, colorSpace: nil)
    return out
}

// MARK: - Synthetic scenes

let W = 720, H = 960

/// Planet: limb-darkened disc with bands and a spot, on a dark sky. Colour tint like Jupiter.
func planetTruth() -> [Float] {
    var p = [Float](repeating: 0, count: W * H * 4)
    let cx = Float(W) / 2, cy = Float(H) / 2, r: Float = 48
    for y in 0..<H { for x in 0..<W {
        let i = (y * W + x) * 4
        let dx = (Float(x) + 0.5 - cx) / r, dy = (Float(y) + 0.5 - cy) / r
        var v: Float = 0.02
        let d2 = dx * dx + dy * dy
        if d2 < 1 {
            let mu = (1 - d2).squareRoot()
            let bands = 1 + 0.28 * sin(dy * 11) + 0.12 * sin(dy * 27 + 0.7)
            let spotX = dx - 0.3, spotY = dy - 0.35
            let spot: Float = spotX * spotX * 6 + spotY * spotY * 20 < 0.05 ? 0.75 : 1
            v = 0.02 + 0.78 * (0.55 + 0.45 * mu) * bands * spot
        }
        p[i] = v; p[i + 1] = v * 0.9; p[i + 2] = v * 0.75; p[i + 3] = 1
    } }
    return p
}

/// Moon close-up: crater field lit from the left, terminator crossing the frame, fills the frame.
/// terminator: false lights the whole field (a sunlit landscape-like target, or a full Moon close-up).
func moonTruth(terminator: Bool = true) -> [Float] {
    var rng = SplitMix(state: 42)
    var h = [Float](repeating: 0, count: W * H)
    for _ in 0..<260 {
        let cx = Float(rng.uniform()) * Float(W), cy = Float(rng.uniform()) * Float(H)
        let r = Float(4 + 36 * pow(rng.uniform(), 2))
        let x0 = max(0, Int(cx - 1.6 * r)), x1 = min(W - 1, Int(cx + 1.6 * r))
        let y0 = max(0, Int(cy - 1.6 * r)), y1 = min(H - 1, Int(cy + 1.6 * r))
        guard x0 < x1, y0 < y1 else { continue }
        for y in y0...y1 { for x in x0...x1 {
            let d = ((Float(x) - cx) * (Float(x) - cx) + (Float(y) - cy) * (Float(y) - cy)).squareRoot() / r
            // Bowl inside, raised rim around 1, fading outside.
            let bowl: Float = d < 1 ? (d * d - 1) * 0.6 : 0
            let rim: Float = exp(-pow((d - 1) / 0.18, 2)) * 0.35
            h[y * W + x] += (bowl + rim) * r * 0.08
        } }
    }
    var p = [Float](repeating: 0, count: W * H * 4)
    for y in 0..<H { for x in 0..<W {
        // Terminator: a slanted line; lit to its left, falling off over ~40 px.
        let t = (Float(x) - 0.62 * Float(W) - 0.15 * (Float(y) - Float(H) / 2)) / 40
        let daylight: Float = terminator ? 1 / (1 + exp(t)) : 1
        let gx = x > 0 && x < W - 1 ? (h[y * W + x + 1] - h[y * W + x - 1]) / 2 : 0
        // Low sun near the terminator: slopes show strongly there.
        let slopeGain: Float = 1.5 + 4 * exp(-pow(t / 3, 2))
        let shade = max(0, min(1.6, 1 - slopeGain * gx))
        let albedo: Float = 0.45 + 0.08 * sin(Float(x) * 0.013 + Float(y) * 0.007)
        let v = 0.015 + 0.75 * albedo * shade * daylight
        let i = (y * W + x) * 4
        p[i] = v; p[i + 1] = v * 0.98; p[i + 2] = v * 0.95; p[i + 3] = 1
    } }
    return p
}

struct Synthetic {
    var frames: [CIImage] = []
    var sigma: [Double] = []
    /// True object offset of each frame (Core Image coordinates: +y up).
    var offset: [CGPoint] = []
    var gain: [Double] = []
}

func makeFrames(_ truth: [Float], count: Int, seed: UInt64, noise: Double) -> Synthetic {
    var rng = SplitMix(state: seed)
    let base = image(from: truth, width: W, height: H)
    var s = Synthetic()
    for i in 0..<count {
        let sigma = min(6, max(0.6, exp(log(2.2) + 0.45 * rng.normal())))
        let off = CGPoint(x: 0.25 * Double(i) + 2.5 * rng.normal(), y: -0.15 * Double(i) + 2.5 * rng.normal())
        let gain = 0.85 + 0.3 * rng.uniform()
        let blurred = base.clampedToExtent().applyingGaussianBlur(sigma: sigma)
            .transformed(by: CGAffineTransform(translationX: off.x, y: off.y))
            .cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
        var px = pixels(blurred, width: W, height: H)
        for j in stride(from: 0, to: px.count, by: 4) {
            for c in 0..<3 { px[j + c] = Float(max(0, min(1, Double(px[j + c]) * gain + noise * rng.normal()))) }
            px[j + 3] = 1
        }
        s.frames.append(image(from: px, width: W, height: H))
        s.sigma.append(sigma); s.offset.append(off); s.gain.append(gain)
    }
    return s
}

// MARK: - Metrics

func spearman(_ a: [Double], _ b: [Double]) -> Double {
    func ranks(_ v: [Double]) -> [Double] {
        var r = [Double](repeating: 0, count: v.count)
        for (rank, i) in v.indices.sorted(by: { v[$0] < v[$1] }).enumerated() { r[i] = Double(rank) }
        return r
    }
    let ra = ranks(a), rb = ranks(b), n = Double(a.count)
    let ma = ra.reduce(0, +) / n, mb = rb.reduce(0, +) / n
    var num = 0.0, da = 0.0, db = 0.0
    for i in ra.indices { num += (ra[i] - ma) * (rb[i] - mb); da += pow(ra[i] - ma, 2); db += pow(rb[i] - mb, 2) }
    return num / (da * db).squareRoot()
}

func luminance(_ img: CIImage, rect: CGRect) -> [Float] {
    LuckyImaging.grey(img, rect: rect, scale: 1, width: Int(rect.width), height: Int(rect.height), context: context)
}

/// RMS difference from the truth after the best brightness gain (flicker changes overall level).
func rmse(_ a: [Float], truth: [Float]) -> Double {
    var at = 0.0, tt = 0.0
    for i in a.indices { at += Double(a[i] * truth[i]); tt += Double(truth[i] * truth[i]) }
    let g = tt > 0 ? at / tt : 1
    var e = 0.0
    for i in a.indices { e += pow(Double(a[i]) - g * Double(truth[i]), 2) }
    return (e / Double(a.count)).squareRoot()
}

func mean(_ v: [Float]) -> Double { v.isEmpty ? 0 : Double(v.reduce(0, +)) / Double(v.count) }

// MARK: - Synthetic run

func runScene(_ name: String, truth: [Float], seed: UInt64, window: CGRect, noise: Double, fraction: Double) {
    print(String(format: "\n== %@: 120 frames, %dx%d, seeing blur sigma 0.6-6 px, drift + jitter, flicker, noise %.3f, keep %.0f%%",
                 name, W, H, noise, fraction * 100))
    let s = makeFrames(truth, count: 120, seed: seed, noise: noise)
    let t0 = Date()
    let out = LuckyImaging.process(s.frames, fraction: fraction, context: context)
    let seconds = Date().timeIntervalSince(t0)
    guard let r = out.result else {
        gate(false, "\(name): lucky stack produced (unmeasured \(out.unmeasured.count))")
        return
    }
    let measured = out.measures.indices.filter { out.measures[$0] != nil }
    let q = measured.map { Double(out.measures[$0]!.quality) }
    let rho = spearman(q, measured.map { s.sigma[$0] })
    print(String(format: "  measured %d/120 in %.2f s total (incl. combine); kept %d, used %d, rejected %d",
                 measured.count, seconds, out.kept.count, r.used.count, r.rejected.count))
    gate(measured.count == 120, "\(name): every frame measured")
    gate(rho <= -0.8, String(format: "\(name): score ranks by true blur (Spearman %.3f <= -0.80)", rho))

    let sharpestTrue = Set(s.sigma.indices.sorted { s.sigma[$0] < s.sigma[$1] }.prefix(2 * out.kept.count))
    let hit = Double(out.kept.filter { sharpestTrue.contains($0) }.count) / Double(out.kept.count)
    let keptSigma = out.kept.map { s.sigma[$0] }.reduce(0, +) / Double(out.kept.count)
    let allSigma = s.sigma.reduce(0, +) / Double(s.sigma.count)
    print(String(format: "  kept frames' true blur mean %.2f px vs all %.2f px; %.0f%% of kept are in the truly sharpest %d",
                 keptSigma, allSigma, hit * 100, 2 * out.kept.count))
    gate(hit >= 0.7, "\(name): >= 70% of kept frames are among the truly sharpest 2N")

    // Alignment: shift applied to frame i should equal ref offset - frame offset.
    let ref = r.reference
    var errs: [Double] = []
    for (k, i) in r.used.enumerated() {
        let want = CGPoint(x: s.offset[ref].x - s.offset[i].x, y: s.offset[ref].y - s.offset[i].y)
        errs.append(hypot(r.shifts[k].x - want.x, r.shifts[k].y - want.y))
    }
    let rms = (errs.map { $0 * $0 }.reduce(0, +) / Double(errs.count)).squareRoot()
    print(String(format: "  alignment error vs known shifts: RMS %.3f px, worst %.3f px", rms, errs.max() ?? 0))
    gate(rms <= 0.35 && (errs.max() ?? 9) <= 1.0, "\(name): alignment RMS <= 0.35 px and worst <= 1.0 px")

    // Truth placed where the reference frame has the object.
    let truthImage = image(from: truth, width: W, height: H)
        .transformed(by: CGAffineTransform(translationX: s.offset[ref].x, y: s.offset[ref].y))
    let win = window.offsetBy(dx: s.offset[ref].x.rounded(), dy: s.offset[ref].y.rounded())
    let truthL = luminance(truthImage, rect: win)
    let lucky = rmse(luminance(r.image, rect: win), truth: truthL)

    let bestSingle = s.sigma.indices.min { s.sigma[$0] < s.sigma[$1] }!
    let bestShift = CGPoint(x: s.offset[ref].x - s.offset[bestSingle].x, y: s.offset[ref].y - s.offset[bestSingle].y)
    let single = rmse(luminance(s.frames[bestSingle].transformed(by: .init(translationX: bestShift.x, y: bestShift.y)),
                                rect: win), truth: truthL)
    // Every frame averaged with the TRUE shifts (a perfect conventional stack).
    let all = s.frames.indices.map { i in
        s.frames[i].transformed(by: .init(translationX: s.offset[ref].x - s.offset[i].x, y: s.offset[ref].y - s.offset[i].y))
            .clampedToExtent().cropped(to: s.frames[0].extent)
    }
    let everything = rmse(luminance(PhotoStacker.average(all, extent: s.frames[0].extent)!, rect: win), truth: truthL)
    print(String(format: "  error vs truth (lower is better): lucky %.4f, sharpest single frame %.4f, all 120 averaged %.4f",
                 lucky, single, everything))
    gate(lucky < single, "\(name): lucky stack beats the sharpest single frame")
    gate(lucky < 0.9 * everything, "\(name): lucky stack beats averaging every frame by >= 10%")

    // Stack, given the same scores and keep count; for comparison.
    let keptFrames = out.kept.map { s.frames[$0] }, keptScores = out.kept.map { out.measures[$0]!.quality }
    if let today = PhotoStacker.stack(keptFrames, scores: keptScores, keep: keptFrames.count) {
        let todayRef = out.kept[today.reference]
        let tw = window.offsetBy(dx: s.offset[todayRef].x.rounded(), dy: s.offset[todayRef].y.rounded())
        let tt = luminance(image(from: truth, width: W, height: H)
            .transformed(by: .init(translationX: s.offset[todayRef].x, y: s.offset[todayRef].y)), rect: tw)
        let todayError = rmse(luminance(today.image, rect: tw), truth: tt)
        print(String(format: "  Stack (FrameAlignment, 512 px window) on the same kept frames: error %.4f, used %d of %d",
                     todayError, today.used, keptFrames.count))
        gate(lucky <= todayError * 1.02, "\(name): lucky alignment at least as good as Stack's on the same frames (within 2%)")
    } else {
        print("  today's Stack could not combine these frames")
    }

    // Brightness kept: stack mean equals the mean of the frames it used (each moved onto the reference).
    let usedMeans = r.used.enumerated().map { k, i in
        mean(luminance(s.frames[i].transformed(by: .init(translationX: r.shifts[k].x, y: r.shifts[k].y)), rect: win))
    }
    let expected = usedMeans.reduce(0, +) / Double(usedMeans.count)
    let got = mean(luminance(r.image, rect: win))
    gate(abs(got / expected - 1) < 0.01, String(format: "\(name): brightness kept (stack %.4f vs frames %.4f)", got, expected))
}

func runEdgeCases() {
    print("\n== Edge cases")
    let dark = image(from: [Float](repeating: 0.01, count: 64 * 64 * 4).enumerated().map { $0.offset % 4 == 3 ? 1 : $0.element },
                     width: 64, height: 64)
    gate(LuckyImaging.measure(dark, context: context).failure == .tooDark, "dark frame refused: \"\(LuckyImaging.MeasureFailure.tooDark.rawValue)\"")

    let one = makeFrames(planetTruth(), count: 1, seed: 7, noise: 0.01)
    let r = LuckyImaging.process(one.frames, fraction: 0.1, context: context)
    gate(r.result?.used == [0] && r.result?.shifts == [.zero], "a single frame comes back as itself")

    var rng = SplitMix(state: 99)
    let qs = (0..<500).map { _ in Float(rng.uniform()) }
    var sel = LuckyImaging.Selector<Int>(capacity: 25)
    for (i, q) in qs.enumerated() { sel.offer(i, quality: q) }
    let want = Array(qs.indices.sorted { qs[$0] > qs[$1] }.prefix(25))
    gate(sel.best == want && sel.offered == 500, "selector keeps exactly the best 25 of 500, best first")
    gate(LuckyImaging.keepCount(of: 300, fraction: 0.05) == 15 && LuckyImaging.keepCount(of: 20, fraction: 0.05) == 3
         && LuckyImaging.keepCount(of: 2, fraction: 0.05) == 2, "keep count: 5% of 300 = 15, minimum 3, never more than taken")

    let f = makeFrames(planetTruth(), count: 1, seed: 11, noise: 0.01).frames[0]
    let dim = f.applyingFilter("CIColorMatrix", parameters: [
        "inputRVector": CIVector(x: 0.7, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0.7, z: 0, w: 0),
        "inputBVector": CIVector(x: 0, y: 0, z: 0.7, w: 0)])
    if let a = LuckyImaging.measure(f, context: context).value, let b = LuckyImaging.measure(dim, context: context).value {
        gate(abs(b.quality / a.quality - 1) < 0.03, String(format: "score ignores brightness (70%% bright: %.2f vs %.2f)", b.quality, a.quality))
    } else {
        gate(false, "score ignores brightness (frames measured)")
    }
}

// MARK: - The app's frame collector and the saved photo

/// A frame as the camera delivers it: 4:2:0 YUV in a pixel buffer.
func cameraBuffer(_ img: CIImage) -> CVPixelBuffer? {
    var pb: CVPixelBuffer?
    let attrs = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary
    guard CVPixelBufferCreate(nil, Int(img.extent.width), Int(img.extent.height),
                              kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attrs, &pb) == kCVReturnSuccess, let pb
    else { return nil }
    context.render(img, to: pb)
    return pb
}

func waitFor(_ seconds: Double, until done: () -> Bool) {
    let end = Date().addingTimeInterval(seconds)
    while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
}

func runCollector() {
    print("\n== The app's frame collector (LuckyRunner), fed 4:2:0 camera frames at 30 a second")
    let s = makeFrames(planetTruth(), count: 60, seed: 5, noise: 0.04)
    let buffers = s.frames.compactMap(cameraBuffer)
    gate(buffers.count == 60, "60 synthetic frames turned into camera-format buffers")
    let runner = LuckyRunner()
    var summary: LuckyRunner.Summary?
    var progressSeen = 0
    let plan = LuckyRunner.Plan(target: .planet, frames: 60, keep: 3, orientation: .up)
    runner.start(plan, progress: { progressSeen = $0 }) { summary = $0 }
    gate(runner.isActive, "collector is active once started")
    let feeder = DispatchQueue(label: "feeder")
    feeder.async {
        for b in buffers { runner.offer(b); Thread.sleep(forTimeInterval: 1.0 / 30) }
        // As in the app: frames keep coming until the run has what it needs or its time limit ends it.
        Thread.sleep(forTimeInterval: 0.5)
        if runner.isActive { runner.finish(reason: "time limit (test)") }
    }
    waitFor(20) { summary != nil }
    guard let r = summary else { gate(false, "collector finished"); return }
    let unusable = r.unmeasured.values.reduce(0, +)
    print(String(format: "  %@ after %.2f s: received %d (%.1f/s), scored %d (%.1f/s), skipped while scoring %d, unusable %d, progress shown %d",
                 r.stopReason, r.seconds, r.received, r.receivedPerSecond, r.measured, r.usablePerSecond, r.skippedBusy, unusable, progressSeen))
    gate(r.received == 60 && r.measured + r.skippedBusy + unusable == 60, "every frame counted: scored + skipped + unusable = received = 60")
    gate(r.skippedBusy > 0 || r.stopReason == "all frames taken", "a run with nothing skipped ends with all frames taken")
    gate(r.kept.count == 3 && r.kept.map(\.measure.quality) == r.kept.map(\.measure.quality).sorted(by: >),
         "keeps 3, best first")
    gate(r.copied >= 3 && r.copied < r.measured,
         "frames scored in place, copied only when they would be kept (copied \(r.copied) of \(r.measured) scored)")
    gate(!runner.isActive, "collector is idle after the run")
    if let best = r.kept.first, let i = s.frames.indices.min(by: { s.sigma[$0] < s.sigma[$1] }) {
        print(String(format: "  sharpest kept score %.2f; truly sharpest frame #%d blur %.2f px", best.measure.quality, i, s.sigma[i]))
    }
    // The copy must be a faithful frame (the camera's buffer goes back to its pool at once).
    if let first = buffers.first, let copy = LuckyRunner.copy(first) {
        let a = luminance(CIImage(cvPixelBuffer: first), rect: CGRect(x: 0, y: 0, width: W, height: H))
        let b = luminance(CIImage(cvPixelBuffer: copy), rect: CGRect(x: 0, y: 0, width: W, height: H))
        let diff = zip(a, b).map { abs($0 - $1) }.max() ?? 1
        gate(diff == 0 && copy != first, "frame copy is a separate, identical buffer")
    } else {
        gate(false, "frame copy is a separate, identical buffer")
    }
    // Combining what the collector kept, and the photo that is saved.
    guard let combined = LuckyImaging.combine(r.kept.map(\.image), measures: r.kept.map(\.measure), context: context) else {
        gate(false, "kept frames combine"); return
    }
    if let check = LuckyImaging.brightnessCheck(combined, frames: r.kept.map(\.image), context: context) {
        gate(abs(check.stack / check.frames - 1) < 0.01, String(format: "in-app brightness self-check passes (%.4f vs %.4f)", check.stack, check.frames))
    }
    let record = LuckyImaging.Record(target: .planet, kept: 3, scored: r.measured, exposureSeconds: 1.0 / 250, iso: 640,
                                     zoom: 2, lensPosition: 0.812, configuration: "Planets", taken: Date(timeIntervalSince1970: 1_797_033_600))
    guard let data = LuckyImaging.encodeHEIC(combined.image, record: record, context: context),
          let source = CGImageSourceCreateWithData(data as CFData, nil),
          let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    else { gate(false, "photo encodes as HEIC and reads back"); return }
    let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
    let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
    let w = props[kCGImagePropertyPixelWidth] as? Int, h = props[kCGImagePropertyPixelHeight] as? Int
    print("  photo: \(data.count) bytes, \(w ?? 0)x\(h ?? 0), \"\(tiff[kCGImagePropertyTIFFImageDescription] as? String ?? "")\"")
    gate(CGImageSourceGetType(source) as String? == "public.heic" && w == W && h == H, "photo is HEIC at full frame size")
    gate(tiff[kCGImagePropertyTIFFImageDescription] as? String == record.text
         && record.text == "justScope Lucky (small bright object): best 3 of \(r.measured) frames, 1/250 s, ISO 640, zoom 2.0x, focus 0.812, configuration Planets",
         "photo records the setup in its description")
    // E30 (operator 2026-12-29, "I didn't shoot the moon though"): no target's record or record name names a celestial
    // body (a configuration the person named is their own text and may).
    for t in LuckyImaging.Target.allCases {
        var plain = record
        plain.target = t
        plain.configuration = nil
        gate(!["Moon", "moon", "Planet", "planet"].contains { plain.text.contains($0) || t.recordName.contains($0) },
             "Lucky \(t.rawValue): record names no celestial body (\(plain.text))")
    }
    gate(abs((exif[kCGImagePropertyExifExposureTime] as? Double ?? 0) - 0.004) < 1e-6
         && (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int]) == [640], "photo's EXIF has the shutter and ISO")
}

// MARK: - Real material

func loadFrames(_ path: String) -> [CIImage] {
    let url = URL(fileURLWithPath: path)
    var isDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { return [] }
    func upright(_ img: CIImage) -> CIImage {
        img.transformed(by: CGAffineTransform(translationX: -img.extent.minX, y: -img.extent.minY))
    }
    if isDir.boolValue {
        let files = ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [])
            .filter { ["heic", "jpg", "jpeg", "png", "tif", "tiff", "dng"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        return files.compactMap { CIImage(contentsOf: $0, options: [.applyOrientationProperty: true]).map(upright) }
    }
    // Video: every frame.
    let asset = AVURLAsset(url: url)
    let sem = DispatchSemaphore(value: 0)
    var track: AVAssetTrack?
    Task { track = try? await asset.loadTracks(withMediaType: .video).first; sem.signal() }
    sem.wait()
    guard let track, let reader = try? AVAssetReader(asset: asset) else { return [] }
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    reader.add(output)
    reader.startReading()
    var frames: [CIImage] = []
    while let sample = output.copyNextSampleBuffer(), let pb = CMSampleBufferGetImageBuffer(sample) {
        // Copy out of the reader's buffer pool.
        let img = CIImage(cvPixelBuffer: pb)
        if let cg = context.createCGImage(img, from: img.extent) { frames.append(CIImage(cgImage: cg)) }
    }
    return frames
}

func runReal(_ path: String, fraction: Double, outPath: String?) {
    let frames = loadFrames(path)
    print("== Real material: \(frames.count) frames from \(URL(fileURLWithPath: path).lastPathComponent)")
    guard frames.count >= 2 else { print("  need at least 2 frames"); exit(2) }
    let t0 = Date()
    let out = LuckyImaging.process(frames, fraction: fraction, context: context)
    let reasons = Dictionary(grouping: out.unmeasured) { LuckyImaging.measure(frames[$0], context: context).failure?.rawValue ?? "?" }
    print(String(format: "  measured %d, unmeasured %d%@, kept %d (%.0f%%) in %.1f s",
                 frames.count - out.unmeasured.count, out.unmeasured.count,
                 reasons.isEmpty ? "" : " \(reasons.mapValues(\.count))", out.kept.count, fraction * 100,
                 Date().timeIntervalSince(t0)))
    guard let r = out.result else { print("  could not combine"); exit(1) }
    let q = out.measures.compactMap { $0?.quality }.sorted()
    if let m = out.measures[r.reference] {
        print(String(format: "  object %.0f px%@, contrast %.2f; score best %.2f, median %.2f, worst %.2f",
                     m.objectSide, m.filled ? " (fills frame)" : "", m.contrast, q.last ?? 0, q[q.count / 2], q.first ?? 0))
    }
    print("  used \(r.used.count), rejected \(r.rejected.count); shifts " +
          r.shifts.prefix(12).map { String(format: "(%.1f,%.1f)", $0.x, $0.y) }.joined(separator: " "))
    if let outPath, let cg = context.createCGImage(r.image, from: r.image.extent),
       let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: outPath) as CFURL, UTType.png.identifier as CFString, 1, nil) {
        CGImageDestinationAddImage(dest, cg, nil)
        print(CGImageDestinationFinalize(dest) ? "  wrote \(outPath)" : "  could not write \(outPath)")
    }
}

// MARK: - Spare frames and the motion sensor (plan B6)

/// Frames of `truth` moved by known offsets, all equally sharp (the spare/motion paths, not the score, are tested).
func shiftedFrames(_ truth: [Float], offsets: [CGPoint], seed: UInt64) -> [CIImage] {
    var rng = SplitMix(state: seed)
    let base = image(from: truth, width: W, height: H).clampedToExtent().applyingGaussianBlur(sigma: 1.2)
    return offsets.map { off in
        var px = pixels(base.transformed(by: CGAffineTransform(translationX: off.x, y: off.y))
            .cropped(to: CGRect(x: 0, y: 0, width: W, height: H)), width: W, height: H)
        for j in stride(from: 0, to: px.count, by: 4) {
            for c in 0..<3 { px[j + c] = Float(max(0, min(1, Double(px[j + c]) + 0.01 * rng.normal()))) }
            px[j + 3] = 1
        }
        return image(from: px, width: W, height: H)
    }
}

/// Phone→world matrix (row-major) turned by `ax` about the phone's x axis, then `ay` about its y axis.
func turned(_ ax: Double, _ ay: Double) -> [Double] {
    let rx: [Double] = [1, 0, 0, 0, cos(ax), -sin(ax), 0, sin(ax), cos(ax)]
    let ry: [Double] = [cos(ay), 0, sin(ay), 0, 1, 0, -sin(ay), 0, cos(ay)]
    var m = [Double](repeating: 0, count: 9)
    for i in 0..<3 { for j in 0..<3 { m[i * 3 + j] = (0..<3).reduce(0) { $0 + rx[i * 3 + $1] * ry[$1 * 3 + j] } } }
    return m
}

func runAlignmentFallback() {
    print("\n== Spare frames, the drift line and the motion sensor (plan B6, reworked after the research review)")
    let identity: [Double] = [1, 0, 0, 0, 1, 0, 0, 0, 1]
    if let a = AlignmentFallback.smallRotation(from: identity, to: turned(0.01, 0)),
       let b = AlignmentFallback.smallRotation(from: identity, to: turned(0, -0.02)) {
        gate(abs(a.x - 0.01) < 1e-4 && abs(a.y) < 1e-4 && abs(b.y + 0.02) < 1e-4 && abs(b.x) < 1e-4,
             String(format: "small turn read from two attitudes: x %.4f (0.0100), y %.4f (-0.0200)", a.x, b.y))
    } else { gate(false, "small turn read from two attitudes") }
    gate(AlignmentFallback.smallRotation(from: nil, to: identity) == nil && AlignmentFallback.smallRotation(from: [1, 2], to: identity) == nil,
         "no turn without both attitudes")

    // Fit: G known, turns random, shifts with 0.5 px of noise.
    var rng = SplitMix(state: 5)
    let g: [Double] = [820, 35, -25, 910]
    func shift(_ a: SIMD2<Double>) -> CGPoint { CGPoint(x: g[0] * a.x + g[1] * a.y, y: g[2] * a.x + g[3] * a.y) }
    let samples = (0..<8).map { _ -> (angle: SIMD2<Double>, shift: CGPoint) in
        let a = SIMD2(0.05 * rng.normal(), 0.05 * rng.normal())
        let s = shift(a)
        return (a, CGPoint(x: s.x + 0.5 * rng.normal(), y: s.y + 0.5 * rng.normal()))
    }
    if let m = AlignmentFallback.MotionModel.fit(samples) {
        let probe = SIMD2(0.2, -0.15), p = m.predict(probe), want = shift(probe)
        gate(hypot(p.x - want.x, p.y - want.y) < 3,
             String(format: "motion model from 8 frames predicts a 0.2/-0.15 rad turn within 3 px (missed by %.1f px, fit %.2f px)",
                    hypot(p.x - want.x, p.y - want.y), m.residual))
    } else { gate(false, "motion model fitted from 8 frames") }
    gate(AlignmentFallback.MotionModel.fit(Array(samples.prefix(2))) == nil, "no motion model from 2 frames")
    let oneAxis = samples.map { (angle: SIMD2($0.angle.x, 0), shift: $0.shift) }
    gate(AlignmentFallback.MotionModel.fit(oneAxis) == nil, "no motion model when the phone only turned about one axis")
    let still = samples.map { (angle: SIMD2(0.0, 0.0), shift: $0.shift) }
    gate(AlignmentFallback.MotionModel.fit(still) == nil, "no motion model when the phone did not turn")

    let filled = AlignmentFallback.fill(order: [4, 7, 1, 9, 2, 5], target: 3) { $0 != 7 && $0 != 1 }
    gate(filled.kept == [4, 9, 2] && filled.tried == 5, "fill: failed frames 7 and 1 replaced by the next ones (4, 9, 2 after 5 tried)")

    // Lucky with spares: 4 good kept frames and 6 of a different scene (they must be refused, never lined up wrongly),
    // then 10 good spares.
    let moon = moonTruth(), planet = planetTruth()
    let goodOffsets = (0..<14).map { _ in CGPoint(x: 3 * rng.normal(), y: 3 * rng.normal()) }
    let good = shiftedFrames(moon, offsets: goodOffsets, seed: 8)
    let junk = shiftedFrames(planet, offsets: (0..<6).map { CGPoint(x: 10 * Double($0), y: -20) }, seed: 9)
    let keptFrames = Array(good.prefix(4)) + junk, spareFrames = Array(good.dropFirst(4))
    let all = keptFrames + spareFrames
    let measures = all.compactMap { LuckyImaging.measure($0, context: context).value }
    if measures.count == all.count {
        var ms = measures
        for i in 4..<10 { ms[i].quality = 0.0001; ms[i].filled = true }
        ms[0].quality = 100
        let before = LuckyImaging.combine(keptFrames, measures: Array(ms.prefix(10)), context: context)
        let after = LuckyImaging.combine(all, measures: ms, context: context, spares: spareFrames.count)
        gate(before.map { $0.used.count == 4 && Set($0.used).isDisjoint(with: 4..<10) } == true,
             "without spares: \(before?.used.count ?? 0) of 10 lined up; the 6 frames of another scene refused")
        gate(after.map { $0.used.count == 10 && $0.fromSpares == 6 && Set($0.used).isDisjoint(with: 4..<10) } == true,
             "with spares: \(after?.used.count ?? 0) of 10 lined up, \(after?.fromSpares ?? 0) from spares (want 10, 6), none of the other scene")
    } else { gate(false, "spare test frames measured (\(measures.count) of \(all.count))") }

    // The motion sensor: off by default (its predictions only logged); behind the switch it finds frames moved beyond
    // the picture search's range.
    let turns: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(0.004, -0.003), SIMD2(-0.005, 0.002), SIMD2(0.003, 0.005),
                                  SIMD2(-0.002, -0.006), SIMD2(0.006, 0.004), SIMD2(0.33, 0.02), SIMD2(-0.02, 0.31)]
    let offsets = turns.map(shift)
    let far = shiftedFrames(moon, offsets: offsets, seed: 21)
    let fms = far.compactMap { LuckyImaging.measure($0, context: context).value }
    if fms.count == far.count {
        var ms = fms
        // Frame 0 is the reference (a frame moved far scores high on its smeared edge).
        for i in ms.indices { ms[i].quality = i == 0 ? 100 : 1 }
        let attitudes = turns.map { Optional(turned($0.x, $0.y)) }
        let off = LuckyImaging.combine(far, measures: ms, context: context, attitudes: attitudes)
        let on = LuckyImaging.combine(far, measures: ms, context: context, attitudes: attitudes, useMotionSensor: true)
        if let o = off {
            let logged = o.records.filter { $0.frame != o.reference && $0.gyro != nil }.count
            gate(o.byMotion == 0 && logged >= 5,
                 "motion sensor off by default: lined up \(o.used.count) of 8, none by the sensor, its prediction logged for \(logged) frames")
            let wrong = zip(o.used, o.shifts).filter { i, s in hypot(s.x + offsets[i].x, s.y + offsets[i].y) > 2 }.count
            gate(wrong == 0, "motion sensor off: no frame lined up wrongly (\(wrong))")
        } else { gate(false, "motion sensor off: combined") }
        if let w = on {
            let errors = zip(w.used, w.shifts).map { i, s in hypot(s.x + offsets[i].x, s.y + offsets[i].y) }
            gate(w.used.count == 8 && w.byMotion >= 1 && (errors.max() ?? 99) < 2,
                 String(format: "motion sensor switched on: %d of 8 lined up, %d by the sensor, largest error %.1f px", w.used.count, w.byMotion, errors.max() ?? 99))
        } else { gate(false, "motion sensor on: combined") }
    } else { gate(false, "motion test frames measured (\(fms.count) of \(far.count))") }

    // Stack: frames that can't be used (wrong size) are replaced by the next sharpest.
    let stackGood = shiftedFrames(moon, offsets: (0..<9).map { _ in CGPoint(x: 2 * rng.normal(), y: 2 * rng.normal()) }, seed: 31)
    let small = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
    let stackFrames = [stackGood[0], small, small, small] + Array(stackGood.dropFirst())
    let stackScores: [Float] = [10, 9, 8, 7] + (0..<8).map { Float(6 - Double($0) * 0.5) }
    if let s = PhotoStacker.stack(stackFrames, scores: stackScores, keep: 6, context: context) {
        gate(s.used == 6 && s.fromSpares == 3, "stack: 3 of the 6 sharpest unusable, replaced by the next sharpest (used \(s.used), from spares \(s.fromSpares))")
    } else { gate(false, "stack with unusable frames combined") }
}

// MARK: - The alignment itself (research review recommendations 1–6, 8)

/// Moon frames seen through an eyepiece: the picture drifts, the round black ring stays where it is.
func ringFrames(_ truth: [Float], offsets: [CGPoint], gains: [Double] = [], noise: Double = 0.01, seed: UInt64,
                radius: CGFloat = 0.44 * CGFloat(H)) -> [CIImage] {
    var rng = SplitMix(state: seed)
    let base = image(from: truth, width: W, height: H).clampedToExtent().applyingGaussianBlur(sigma: 1.2)
    let cx = Float(W) / 2, cy = Float(H) / 2, r = Float(radius)
    return offsets.enumerated().map { k, off in
        var px = pixels(base.transformed(by: CGAffineTransform(translationX: off.x, y: off.y))
            .cropped(to: CGRect(x: 0, y: 0, width: W, height: H)), width: W, height: H)
        let gain = gains.indices.contains(k) ? gains[k] : 1
        for y in 0..<H { for x in 0..<W {
            let d = ((Float(x) + 0.5 - cx) * (Float(x) + 0.5 - cx) + (Float(y) + 0.5 - cy) * (Float(y) + 0.5 - cy)).squareRoot()
            let inside: Float = d < r - 3 ? 1 : (d > r + 3 ? 0 : (r + 3 - d) / 6)
            let j = (y * W + x) * 4
            for c in 0..<3 { px[j + c] = Float(max(0, min(1, (Double(px[j + c]) * gain + noise * rng.normal()) * Double(inside) + 0.004 * rng.normal()))) }
            px[j + 3] = 1
        } }
        return image(from: px, width: W, height: H)
    }
}

func runAlignment() {
    print("\n== The alignment (FrameAlignment): gates, eyepiece circle, phase correlation, drift line")
    let moon = moonTruth()
    // Behind an eyepiece ring: a field lit right across (a dark terminator at the ring hides the ring's edge there,
    // and EyepieceRing rightly says "no ring"; the whole-frame path is checked by the other scenes).
    let lit = moonTruth(terminator: false)
    var rng = SplitMix(state: 77)

    // grey(): one float channel from the GPU equals the old RGBA readback weighted on the CPU.
    let probe = makeFrames(moon, count: 1, seed: 4, noise: 0.02).frames[0]
    let rect = CGRect(x: 100, y: 120, width: 200, height: 150)
    let g = luminance(probe, rect: rect)
    var rgba = [Float](repeating: 0, count: 200 * 150 * 4)
    context.render(probe.cropped(to: rect).transformed(by: .init(translationX: -100, y: -120)), toBitmap: &rgba, rowBytes: 200 * 16,
                   bounds: CGRect(x: 0, y: 0, width: 200, height: 150), format: .RGBAf, colorSpace: nil)
    let worst = (0..<(200 * 150)).map { abs(g[$0] - (0.299 * rgba[$0 * 4] + 0.587 * rgba[$0 * 4 + 1] + 0.114 * rgba[$0 * 4 + 2])) }.max() ?? 1
    gate(worst < 1e-3, String(format: "grey(): one-channel readback equals the RGBA luminance (worst %.6f)", worst))

    // Phase correlation alone: a known sub-pixel shift on a 256² window.
    if let c = FrameAlignment.Correlator(n: 256) {
        let base = image(from: moon, width: W, height: H).clampedToExtent().applyingGaussianBlur(sigma: 1)
        let win = CGRect(x: 230, y: 350, width: 256, height: 256)
        let a = LuckyImaging.grey(base, rect: win, scale: 1, width: 256, height: 256, context: context)
        let moved = base.transformed(by: CGAffineTransform(translationX: 7.3, y: 12.6))
        let b = LuckyImaging.grey(moved, rect: win, scale: 1, width: 256, height: 256, context: context)
        let w = FrameAlignment.weights(n: 256, covering: win, circle: nil)
        if let sa = c.spectrum(a, weights: w), let sb = c.spectrum(b, weights: w), let p = c.correlate(sb, sa) {
            // frame(x + d) = reference(x): moved right 7.3 → d.x = 7.3; moved up 12.6 (y up) → d.y = -12.6 (rows down).
            gate(abs(p.d.x - 7.3) < 0.3 && abs(p.d.y + 12.6) < 0.3 && p.psr > FrameAlignment.minPSR,
                 String(format: "phase correlation finds a 7.3, 12.6 px move: %.2f, %.2f (PSR %.1f)", p.d.x, -p.d.y, p.psr))
        } else { gate(false, "phase correlation ran") }
        // Two unrelated pictures: no trustworthy peak.
        let other = LuckyImaging.grey(image(from: planetTruth(), width: W, height: H), rect: win, scale: 1, width: 256, height: 256, context: context)
        let noise = (0..<(256 * 256)).map { _ in Float(0.5 + 0.1 * rng.normal()) }
        if let sa = c.spectrum(a, weights: w), let so = c.spectrum(other, weights: w), let sn = c.spectrum(noise, weights: w),
           let p1 = c.correlate(so, sa), let p2 = c.correlate(sn, sa) {
            gate(p1.psr < FrameAlignment.minPSR && p2.psr < FrameAlignment.minPSR,
                 String(format: "unrelated pictures give no trusted match (PSR %.1f and %.1f < %.0f)", p1.psr, p2.psr, FrameAlignment.minPSR))
        }
    } else { gate(false, "phase correlator made") }

    // The edge of a search is "not lined up": a true offset of 5 px searched ±2.
    let base = image(from: moon, width: W, height: H).clampedToExtent().applyingGaussianBlur(sigma: 1)
    let win = CGRect(x: 230, y: 350, width: 128, height: 128)
    let r0 = LuckyImaging.normalised(LuckyImaging.grey(base, rect: win, scale: 1, width: 128, height: 128, context: context))
    let f0 = LuckyImaging.normalised(LuckyImaging.grey(base.transformed(by: .init(translationX: -5, y: 0)), rect: win, scale: 1, width: 128, height: 128, context: context))
    gate(LuckyImaging.bestOffset(frame: f0, reference: r0, width: 128, height: 128, inset: 4, range: 2) == nil,
         "a best match on the edge of the ±2 px search is refused, not used")

    // The drift line: slope found, a wrong match outside its tolerance.
    let pts = (0..<12).map { k -> (t: Double, shift: CGPoint) in
        (Double(k) / 30, CGPoint(x: 1.5 + 90 * Double(k) / 30 + 0.4 * rng.normal(), y: -60 * Double(k) / 30 + 0.4 * rng.normal()))
    } + [(t: 0.2, shift: CGPoint(x: 140, y: 60))]
    if let line = FrameAlignment.DriftLine.fit(pts) {
        gate(abs(line.v.x - 90) < 5 && abs(line.v.y + 60) < 5 && !line.fits(0.2, CGPoint(x: 140, y: 60)) && line.fits(0.2, line.predict(0.2)),
             String(format: "drift line through 12 frames and one wrong match: %.1f, %.1f px/s (90, -60), the wrong match outside it", line.v.x, line.v.y))
    } else { gate(false, "drift line fitted") }
    gate(FrameAlignment.DriftLine.fit(Array(pts.prefix(3))) == nil, "no drift line from 3 frames")

    // 1. A drifting Moon behind a fixed eyepiece ring (the untracked-mount case): every frame lined up, close to truth.
    let n = 20
    let drift = (0..<n).map { k in CGPoint(x: 2.6 * Double(k) + 1.5 * rng.normal(), y: -1.8 * Double(k) + 1.5 * rng.normal()) }
    let times = (0..<n).map { Double($0) / 30 }
    let frames = ringFrames(lit, offsets: drift, seed: 51)
    let ms = frames.compactMap { LuckyImaging.measure($0, context: context).value }
    if ms.count == n, let r = LuckyImaging.combine(frames, measures: ms, context: context, times: times) {
        let errs = zip(r.used, r.shifts).map { i, s in hypot(s.x - (drift[r.reference].x - drift[i].x), s.y - (drift[r.reference].y - drift[i].y)) }
        let rms = (errs.map { $0 * $0 }.reduce(0, +) / Double(max(1, errs.count))).squareRoot()
        gate(r.circle != nil, "the eyepiece circle was found and used (\(r.circle.map { String(format: "r %.0f px", $0.radius) } ?? "none"))")
        gate(r.used.count >= n - 1 && rms <= 0.5 && (errs.max() ?? 9) <= 1.5,
             String(format: "drifting Moon behind a fixed ring: %d of %d lined up, error RMS %.2f px, worst %.2f px", r.used.count, n, rms, errs.max() ?? 9))
        let refTime = times[r.reference], mid = times[n / 4]...times[(3 * n) / 4]
        gate(mid.contains(refTime), String(format: "reference from the middle of the run (t %.2f s of 0–%.2f)", refTime, times.last!))
        if let d = r.drift {
            gate(abs(d.v.x + 2.6 * 30) < 8 && abs(d.v.y - 1.8 * 30) < 8,
                 String(format: "drift line %.0f, %.0f px/s (want -78, 54: the shift onto the reference)", d.v.x, d.v.y))
        } else { gate(false, "drift line fitted over the run") }
        gate(r.records.count == n && r.records.allSatisfy { !$0.line.isEmpty }, "one alignment record per frame (\(r.records.count))")
    } else { gate(false, "drifting Moon behind a ring combined (measured \(ms.count) of \(n))") }

    // 2. A 150 px move (Android's wrong-match case) and a 330 px move: found correctly or refused, never wrong.
    for big in [CGPoint(x: 150, y: -40), CGPoint(x: -330, y: 60)] {
        let pair = shiftedFrames(moon, offsets: [.zero, big], seed: 61)
        let pm = pair.compactMap { LuckyImaging.measure($0, context: context).value }
        guard pm.count == 2 else { gate(false, "big-move frames measured"); continue }
        var q = pm; q[0].quality = 10; q[1].quality = 1
        if let r = LuckyImaging.combine(pair, measures: q, context: context) {
            let ok = r.used == [0] || (r.used == [0, 1] && hypot(r.shifts[1].x + big.x, r.shifts[1].y + big.y) < 2)
            gate(ok, String(format: "a %.0f px move is %@", hypot(big.x, big.y),
                            r.used.count == 2 ? String(format: "found (error %.1f px)", hypot(r.shifts[1].x + big.x, r.shifts[1].y + big.y)) : "refused (\(r.records.first { $0.frame == 1 }?.how ?? "?"))"))
        } else { gate(false, "big-move pair combined") }
    }
    // A wrong start (120 px off) is never accepted.
    if let a = FrameAlignment.Aligner(reference: frames[0], context: context) {
        switch a.refine(frames[1], from: CGPoint(x: 120, y: -120)) {
        case .lined(let s, _, _):
            let want = CGPoint(x: drift[0].x - drift[1].x, y: drift[0].y - drift[1].y)
            gate(hypot(s.x - want.x, s.y - want.y) < 2, String(format: "a start 120 px off still finds the true shift (error %.1f px)", hypot(s.x - want.x, s.y - want.y)))
        case .failed(let why, _, _, _):
            gate(true, "a start 120 px off is refused (\(why)), not accepted")
        }
    }

    // 3. Low detail: a faint smooth gradient in noise. Anything accepted must be right.
    var flat = [Float](repeating: 0, count: W * H * 4)
    for y in 0..<H { for x in 0..<W {
        let v = Float(0.35 + 0.02 * sin(Double(x) / 300) + 0.015 * cos(Double(y) / 260))
        let i = (y * W + x) * 4; flat[i] = v; flat[i + 1] = v; flat[i + 2] = v; flat[i + 3] = 1
    } }
    let lowOffsets = (0..<8).map { _ in CGPoint(x: 6 * rng.normal(), y: 6 * rng.normal()) }
    let low = shiftedFrames(flat, offsets: lowOffsets, seed: 71)
    let lowScores = (0..<8).map { Float(8 - $0) }
    if let s = PhotoStacker.stack(low, scores: lowScores, keep: 8, context: context) {
        let order = (0..<8).sorted { lowScores[$0] > lowScores[$1] }
        let usedFrames = s.records.filter { $0.shift != nil }.map(\.frame)
        let wrong = usedFrames.filter { i in
            guard let sh = s.records.first(where: { $0.frame == i })?.shift else { return false }
            return hypot(sh.x - (lowOffsets[order[0]].x - lowOffsets[i].x), sh.y - (lowOffsets[order[0]].y - lowOffsets[i].y)) > 2
        }.count
        gate(wrong == 0, "low-detail frames: \(s.used) of 8 combined, none lined up wrongly (\(wrong))")
    } else { gate(false, "low-detail stack ran") }

    // 4. Noise and brightness changes: Moon frames at 60–130 % brightness with more noise.
    let nOffsets = (0..<10).map { _ in CGPoint(x: 8 * rng.normal(), y: 8 * rng.normal()) }
    let gains = (0..<10).map { _ in 0.6 + 0.7 * rng.uniform() }
    let noisy = ringFrames(lit, offsets: nOffsets, gains: gains, noise: 0.03, seed: 81)
    let nm = noisy.compactMap { LuckyImaging.measure($0, context: context).value }
    if nm.count == 10, let r = LuckyImaging.combine(noisy, measures: nm, context: context, times: (0..<10).map { Double($0) / 30 }) {
        let errs = zip(r.used, r.shifts).map { i, s in hypot(s.x - (nOffsets[r.reference].x - nOffsets[i].x), s.y - (nOffsets[r.reference].y - nOffsets[i].y)) }
        let rms = (errs.map { $0 * $0 }.reduce(0, +) / Double(max(1, errs.count))).squareRoot()
        gate(r.used.count >= 9 && rms <= 0.6, String(format: "noise and 60–130%% brightness: %d of 10 lined up, error RMS %.2f px", r.used.count, rms))
    } else { gate(false, "noisy frames combined") }

    // 5. Stack's sharpness: the Lucky measure inside the circle ranks blur and ignores brightness and the ring.
    let sharpSet = makeFrames(moon, count: 24, seed: 91, noise: 0.01)
    let scores = sharpSet.frames.map { Double(FrameAlignment.sharpness($0, context: context)) }
    let rho = spearman(scores, sharpSet.sigma)
    gate(rho <= -0.8, String(format: "Stack sharpness ranks frames by true blur (Spearman %.3f <= -0.80)", rho))
    let ringed = ringFrames(lit, offsets: [.zero, .zero], gains: [1, 0.7], seed: 92)
    let s1 = FrameAlignment.sharpness(ringed[0], context: context), s2 = FrameAlignment.sharpness(ringed[1], context: context)
    gate(abs(s2 / s1 - 1) < 0.05, String(format: "Stack sharpness ignores brightness inside the ring (70%%: %.2f vs %.2f)", s2, s1))

    // 6. Cost on this Mac (a proxy for the phone): 1504 × 1128 frames, the Lucky measure and combine per frame.
    let bigW = 1504, bigH = 1128
    let scaled = image(from: moon, width: W, height: H).clampedToExtent()
        .transformed(by: CGAffineTransform(scaleX: CGFloat(bigW) / CGFloat(W), y: CGFloat(bigW) / CGFloat(W)))
    let bigFrames = (0..<20).map { k -> CIImage in
        let f = scaled.transformed(by: .init(translationX: CGFloat(3 * k) + CGFloat(rng.normal()), y: CGFloat(-2 * k) + CGFloat(rng.normal())))
            .cropped(to: CGRect(x: 0, y: 0, width: bigW, height: bigH))
        return CIImage(cgImage: context.createCGImage(f, from: f.extent)!)
    }
    _ = LuckyImaging.measure(bigFrames[0], context: context)
    let t0 = Date()
    let bm = bigFrames.compactMap { LuckyImaging.measure($0, context: context).value }
    let measureMs = Date().timeIntervalSince(t0) * 1000 / 20
    let t1 = Date()
    let br = LuckyImaging.combine(bigFrames, measures: bm, context: context, times: (0..<20).map { Double($0) / 30 })
    let combineMs = Date().timeIntervalSince(t1) * 1000 / 20
    print(String(format: "  cost: measure %.1f ms/frame, combine %.1f ms/frame at 1504 x 1128 (used %d of 20); before the rework (c48737c, same Mac): measure 3.5, combine 11–12.5",
                 measureMs, combineMs, br?.used.count ?? 0))
    // The copy a frame costs at intake (now made only for frames that would be kept: about 1 in 5 of a Moon run).
    if let pb = cameraBuffer(bigFrames[0]) {
        _ = LuckyRunner.copy(pb)
        let t2 = Date()
        for _ in 0..<20 { _ = LuckyRunner.copy(pb) }
        print(String(format: "  cost: copying one 1504 x 1128 4:2:0 camera frame %.2f ms (2.5 MB); a 200-frame Moon run keeping 20 + 20 spares now copies about 40-60 frames instead of all 200",
                     Date().timeIntervalSince(t2) * 1000 / 20))
    }
    gate((br?.used.count ?? 0) >= 19, "1504 x 1128 drifting frames: \(br?.used.count ?? 0) of 20 lined up")
    gate(combineMs < 25, String(format: "combine costs under 25 ms a frame on this Mac (%.1f)", combineMs))
}

// MARK: - Independent review fixes (2026-12-27: M1 off-centre subject, M3 photo times, L3 frame times)

func runReviewFixes() {
    print("\n== Review fixes: off-centre subject, uneven photo times, frame times that are not numbers")
    var rng = SplitMix(state: 404)
    // M1: a small detailed subject (a bird) at 0.6 R from the circle's centre, blank sky everywhere else.
    let ringR = 0.44 * Double(H)
    let birdX = W / 2, birdY = Int(Double(H) / 2 + 0.6 * ringR), birdR = 45
    var sky = [Float](repeating: 0, count: W * H * 4)
    for y in 0..<H { for x in 0..<W {
        var v: Float = 0.30
        let d = hypot(Double(x - birdX), Double(y - birdY))
        if d < Double(birdR) { v = Float(0.15 + 0.6 * rng.uniform()) }
        let i = (y * W + x) * 4; sky[i] = v; sky[i + 1] = v; sky[i + 2] = v; sky[i + 3] = 1
    } }
    let birdOffsets = (0..<8).map { _ in CGPoint(x: 5 * rng.normal(), y: 5 * rng.normal()) }
    let birds = ringFrames(sky, offsets: birdOffsets, noise: 0.01, seed: 405)
    let birdScores = (0..<8).map { Float(8 - $0) }
    if let s = PhotoStacker.stack(birds, scores: birdScores, keep: 8, context: context) {
        let order = (0..<8).sorted { birdScores[$0] > birdScores[$1] }
        let errs = s.records.compactMap { r -> Double? in
            guard let sh = r.shift, r.frame != order[0] else { return nil }
            return hypot(sh.x - (birdOffsets[order[0]].x - birdOffsets[r.frame].x), sh.y - (birdOffsets[order[0]].y - birdOffsets[r.frame].y))
        }
        gate(s.windowPlacement == "most detail", "off-centre bird: the fine window goes on the most detailed part (\(s.windowPlacement))")
        gate(s.used >= 7 && (errs.max() ?? 99) < 1.5,
             String(format: "off-centre bird at 0.6 R: %d of 8 stacked, worst error %.2f px", s.used, errs.max() ?? 99))
        // Lucky's 256² window, where the circle's centre is surely blank sky: the new placement against the old one.
        let ref = birds[order[0]]
        func lined(_ a: FrameAlignment.Aligner) -> Int {
            order.dropFirst().filter { i in
                guard case .lined(let sh, _, _) = a.align(birds[i]) else { return false }
                return hypot(sh.x - (birdOffsets[order[0]].x - birdOffsets[i].x), sh.y - (birdOffsets[order[0]].y - birdOffsets[i].y)) < 1.5
            }.count
        }
        if let fresh = FrameAlignment.Aligner(reference: ref, context: context, windowSide: 256),
           let old = FrameAlignment.Aligner(reference: ref, context: context, windowCentre: fresh.circle?.centre, windowSide: 256) {
            let new = lined(fresh), before = lined(old)
            gate(new >= 6 && new > before,
                 "off-centre bird, 256² window: \(new) of 7 lined up on the most detailed part, \(before) of 7 with the window at the circle's centre (before the fix)")
        } else { gate(false, "256² aligners made for the bird") }
    } else { gate(false, "off-centre bird stack ran") }

    // Re-review follow-up: a crescent limb hugging the eyepiece ring (0.72–0.95 R on one side), drifting. The fine
    // window lands on the limb, so it holds part of the fixed black ring: the ±2 px search must leave the ring out
    // (weighted), or the ring pulls the match to zero shift and onto the search's edge and the frame is refused.
    var limb = [Float](repeating: 0, count: W * H * 4)
    let lcx = Double(W) / 2, lcy = Double(H) / 2
    for y in 0..<H { for x in 0..<W {
        let dx = Double(x) - lcx, dy = Double(y) - lcy
        let d = hypot(dx, dy)
        var v: Float = 0.02
        if d > 0.72 * ringR, d < 0.95 * ringR, dx > 0.35 * ringR { v = Float(0.25 + 0.6 * rng.uniform()) }
        let i = (y * W + x) * 4; limb[i] = v; limb[i + 1] = v; limb[i + 2] = v; limb[i + 3] = 1
    } }
    let limbOffsets = (0..<8).map { k in CGPoint(x: -2.0 * Double(k) + 0.5 * rng.normal(), y: 1.5 * Double(k) + 0.5 * rng.normal()) }
    let limbs = ringFrames(limb, offsets: limbOffsets, noise: 0.01, seed: 408)
    if let a = FrameAlignment.Aligner(reference: limbs[0], context: context, windowSide: 256) {
        let ok = (1..<8).filter { i in
            guard case .lined(let sh, _, _) = a.align(limbs[i]) else { return false }
            return hypot(sh.x - (limbOffsets[0].x - limbOffsets[i].x), sh.y - (limbOffsets[0].y - limbOffsets[i].y)) < 1.5
        }.count
        gate(a.windowPlacement == "most detail" && ok >= 6,
             "crescent limb at the ring, drifting: window \(a.windowPlacement), \(ok) of 7 lined up (weighted ±2 px search)")
        // Cost of the weighted search against the plain one (25 offsets over a 256² window) on this Mac.
        let n = 256
        let f = (0..<(n * n)).map { _ in Float(rng.normal()) }, r = (0..<(n * n)).map { _ in Float(rng.normal()) }
        let wts = [Float](repeating: 1, count: n * n)
        let t0 = Date()
        for _ in 0..<10 { _ = LuckyImaging.bestOffset(frame: f, reference: r, width: n, height: n, inset: 5, range: 2, centre: (0, 0)) }
        let plainMs = Date().timeIntervalSince(t0) * 100
        let t1 = Date()
        for _ in 0..<10 { _ = FrameAlignment.bestOffsetWeighted(frame: f, reference: r, frameWeights: wts, referenceWeights: wts,
                                                                width: n, height: n, inset: 5, range: 2, centre: (0, 0)) }
        let weightedMs = Date().timeIntervalSince(t1) * 100
        print(String(format: "  cost: ±2 px search on 256²: plain %.2f ms, weighted %.2f ms per frame", plainMs, weightedMs))
    } else { gate(false, "aligner made for the crescent limb") }

    // M3: photos taken at uneven times while the sky drifts linearly in time.
    let lit = moonTruth(terminator: false)
    let photoTimes: [Double] = [0, 0.05, 0.1, 1.5, 1.55, 1.6, 3.0, 3.05]
    let v = CGPoint(x: 11, y: -7.5)
    let uneven = photoTimes.map { t in CGPoint(x: v.x * t + 0.4 * rng.normal(), y: v.y * t + 0.4 * rng.normal()) }
    let unevenFrames = ringFrames(lit, offsets: uneven, seed: 406)
    let unevenScores = (0..<8).map { Float(8 - $0) }
    if let timed = PhotoStacker.stack(unevenFrames, scores: unevenScores, keep: 8, times: photoTimes, context: context) {
        gate(timed.used == 8 && timed.offLine == 0,
             "uneven photo times: \(timed.used) of 8 stacked with the photos' times, off the drift line \(timed.offLine)")
        // The same measured shifts fitted over the photos' times and over the order taken (before the fix): with times
        // the line runs through them; over the order its spread (and so its tolerance for wrong matches) balloons.
        let measured = timed.records.compactMap { r in r.shift.map { (i: r.frame, s: $0) } }
        if let byTime = FrameAlignment.DriftLine.fit(measured.map { (t: photoTimes[$0.i], shift: $0.s) }),
           let byOrder = FrameAlignment.DriftLine.fit(measured.map { (t: Double($0.i), shift: $0.s) }) {
            gate(byTime.spread < 1.5 && byOrder.spread > 2 * byTime.spread,
                 String(format: "drift line over photo times: spread %.1f px (tolerance %.0f); over the order taken: spread %.1f px (tolerance %.0f)",
                        byTime.spread, byTime.tolerance, byOrder.spread, byOrder.tolerance))
        } else { gate(false, "drift lines fitted for the uneven-times comparison") }
    } else { gate(false, "uneven-times stack ran") }

    // L3: one frame time that is not a number must not make every frame "off the drift line".
    let n = 10
    let drift = (0..<n).map { k in CGPoint(x: 2.0 * Double(k) + rng.normal(), y: -1.5 * Double(k) + rng.normal()) }
    let frames = ringFrames(lit, offsets: drift, seed: 407)
    let ms = frames.compactMap { LuckyImaging.measure($0, context: context).value }
    var times = (0..<n).map { Double($0) / 30 }
    times[3] = .nan
    if ms.count == n, let r = LuckyImaging.combine(frames, measures: ms, context: context, times: times) {
        gate(r.used.count >= n - 1 && r.offLine == 0,
             "a NaN frame time: \(r.used.count) of \(n) lined up, off the drift line \(r.offLine) (times ignored)")
    } else { gate(false, "NaN-time frames combined (measured \(ms.count))") }
    // The collector refuses a frame whose time is not a number and counts it.
    let runner = LuckyRunner()
    var summary: LuckyRunner.Summary?
    runner.start(LuckyRunner.Plan(target: .planet, frames: 3, keep: 1, orientation: .up), progress: { _ in }) { summary = $0 }
    if let pb = cameraBuffer(frames[0]) {
        for _ in 0..<3 { runner.offer(pb, time: .nan) }
    }
    // Refused frames are never scored, so the run ends by its time limit (as in the app).
    if runner.isActive { runner.finish(reason: "time limit (test)") }
    waitFor(5) { summary != nil }
    gate(summary?.unmeasured["no frame time"] == 3, "the collector counts frames without a time (\(summary?.unmeasured["no frame time"] ?? 0) of 3)")
    // Cost of the fixes on this Mac (a proxy for the phone): the detail search once per run, the frame's own weights
    // once per frame with a circle and a shift.
    let n256 = (0..<(256 * 256)).map { _ in Float(rng.uniform()) }
    let rect256 = CGRect(x: 0, y: 0, width: 768, height: 768)
    let circ = FrameAlignment.Circle(centre: CGPoint(x: 384, y: 384), radius: 380)
    let w256 = FrameAlignment.weights(n: 256, covering: rect256, circle: circ)
    let tA = Date()
    for _ in 0..<20 { _ = FrameAlignment.detailCentre(n256, n: 256, covering: rect256, weights: w256, side: 256) }
    let detailMs = Date().timeIntervalSince(tA) * 1000 / 20
    let tB = Date()
    for k in 0..<20 { _ = FrameAlignment.weights(n: 256, covering: rect256.offsetBy(dx: CGFloat(k), dy: 0), circle: circ) }
    let w256Ms = Date().timeIntervalSince(tB) * 1000 / 20
    let tC = Date()
    for k in 0..<5 { _ = FrameAlignment.weights(n: 512, covering: rect256.offsetBy(dx: CGFloat(k), dy: 0), circle: circ) }
    let w512Ms = Date().timeIntervalSince(tC) * 1000 / 5
    print(String(format: "  cost: detail search %.2f ms once per run; frame weights %.2f ms (256²) / %.2f ms (512²) per frame with a shift", detailMs, w256Ms, w512Ms))

    // L2/L4: the log shows the PSR margin and the coarse shift.
    let rec = FrameAlignment.Record(frame: 1, time: 0.1, shift: nil, ncc: 0, psr: 5, how: "coarse match weak", coarse: CGPoint(x: 3, y: -2))
    gate(rec.line.hasSuffix("coarse 3.0,-2.0"), "a failed frame's record logs its coarse shift (\(rec.line))")
    let margin = FrameAlignment.Record.psrMargin([
        FrameAlignment.Record(frame: 0, time: 0, shift: .zero, ncc: 1, psr: 0, how: "reference"),
        FrameAlignment.Record(frame: 1, time: 0.1, shift: CGPoint(x: 1, y: 1), ncc: 0.9, psr: 12, how: "picture"),
        FrameAlignment.Record(frame: 2, time: 0.2, shift: CGPoint(x: 2, y: 2), ncc: 0.9, psr: 20, how: "picture"),
    ])
    gate(margin.hasPrefix("psr accepted n 2 min 12.0"), "the accepted frames' PSR margin is summarised (\(margin))")
}

// MARK: - Main

let args = CommandLine.arguments
if args.count >= 2 {
    runReal(args[1], fraction: args.count >= 3 ? Double(args[2]) ?? 0.1 : 0.1, outPath: args.count >= 4 ? args[3] : nil)
    exit(0)
}
let planet = planetTruth(), moon = moonTruth()
let planetWindow = CGRect(x: W / 2 - 80, y: H / 2 - 80, width: 160, height: 160)
let moonWindow = CGRect(x: W / 2 - 200, y: H / 2 - 200, width: 400, height: 400)
if let dir = ProcessInfo.processInfo.environment["LUCKY_WRITE_FRAMES"] {
    // Writes 40 synthetic Moon frames as PNG, to try the real-material path on files.
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let s = makeFrames(moon, count: 40, seed: 3, noise: 0.015)
    for (i, f) in s.frames.enumerated() {
        let url = URL(fileURLWithPath: dir).appendingPathComponent(String(format: "frame-%03d.png", i))
        if let cg = context.createCGImage(f, from: f.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!),
           let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(d, cg, nil)
            CGImageDestinationFinalize(d)
        }
    }
    print("wrote 40 frames to \(dir)")
    exit(0)
}
if ProcessInfo.processInfo.environment["LUCKY_SWEEP"] != nil {
    // Information only: how noise and the keep fraction trade off (gates are not meaningful here).
    for noise in [0.015, 0.04] { for fraction in [0.03, 0.05, 0.1, 0.2] {
        runScene("Planet", truth: planet, seed: 1, window: planetWindow, noise: noise, fraction: fraction)
    } }
    exit(0)
}
if ProcessInfo.processInfo.environment["LUCKY_ONLY_REVIEW_FIXES"] != nil {
    // Developer shortcut: only the review-fix gates (the full run is the Mac check).
    runReviewFixes()
    print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
    exit(failures.isEmpty ? 0 : 1)
}
// Planets need short exposures at high ISO (noisy frames); the Moon is bright (quieter frames).
// Keep fractions are the app's defaults (LuckyImaging.Target).
runScene("Planet", truth: planet, seed: 1, window: planetWindow, noise: 0.04, fraction: LuckyImaging.Target.planet.keepFraction)
runScene("Moon", truth: moon, seed: 2, window: moonWindow, noise: 0.015, fraction: LuckyImaging.Target.moon.keepFraction)
runEdgeCases()
runCollector()
runAlignmentFallback()
runAlignment()
runReviewFixes()
// Few frames lined up (iPhone 13 outdoors 2026-12-26: "best 2 of 200", stacks of 1–6 of 9 with no word).
gate(FewFramesLinedUp.isFew(used: 2, intended: 20), "2 of 20 lined up is few")
gate(!FewFramesLinedUp.isFew(used: 19, intended: 20), "19 of 20 is not few")
gate(FewFramesLinedUp.isFew(used: 4, intended: 9), "4 of 9 is few")
gate(!FewFramesLinedUp.isFew(used: 5, intended: 9), "5 of 9 is not few")
gate(!FewFramesLinedUp.isFew(used: 1, intended: 3), "a 3-frame run is never judged")
print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
