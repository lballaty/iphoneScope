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
//                 Stack), and Moon frames turned out of the picture search lined up by the sensor's prediction.
//              3. Real material (optional): a folder of photos or a video (.mov/.mp4) -> stacked PNG + report.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root; keep outputs out of git):
//                swiftc -O -o /tmp/lucky-check Tools/AstroMeasurements/LuckyImagingCheck/main.swift \
//                  DigiScope/LuckyImaging.swift DigiScope/LuckyRunner.swift DigiScope/PhotoStacker.swift
//                /tmp/lucky-check                                  (synthetic gates)
//                /tmp/lucky-check <folder|video> [keep fraction] [output.png]   (real frames)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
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
func moonTruth() -> [Float] {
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
        let daylight = 1 / (1 + exp(t))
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

    // Today's Stack (Vision alignment), given the same scores and keep count; for comparison only.
    let keptFrames = out.kept.map { s.frames[$0] }, keptScores = out.kept.map { out.measures[$0]!.quality }
    if let today = PhotoStacker.stack(keptFrames, scores: keptScores, keep: keptFrames.count) {
        let todayRef = out.kept[today.reference]
        let tw = window.offsetBy(dx: s.offset[todayRef].x.rounded(), dy: s.offset[todayRef].y.rounded())
        let tt = luminance(image(from: truth, width: W, height: H)
            .transformed(by: .init(translationX: s.offset[todayRef].x, y: s.offset[todayRef].y)), rect: tw)
        let todayError = rmse(luminance(today.image, rect: tw), truth: tt)
        print(String(format: "  today's Stack (Vision alignment) on the same kept frames: error %.4f, used %d of %d",
                     todayError, today.used, keptFrames.count))
        gate(lucky <= todayError, "\(name): lucky alignment at least as good as today's Stack on the same frames")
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
         && record.text == "justScope Lucky Planet: best 3 of \(r.measured) frames, 1/250 s, ISO 640, zoom 2.0x, focus 0.812, configuration Planets",
         "photo records the setup in its description")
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
    print("\n== Spare frames and the motion sensor (plan B6)")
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

    // Lucky with spares: 10 kept frames of which 6 moved too far to find (the view moved); 10 spares that line up.
    let moon = moonTruth()
    let goodOffsets = (0..<14).map { _ in CGPoint(x: 3 * rng.normal(), y: 3 * rng.normal()) }
    let good = shiftedFrames(moon, offsets: goodOffsets, seed: 8)
    let junk = shiftedFrames(moon, offsets: (0..<6).map { CGPoint(x: 260 + 15 * Double($0), y: -240) }, seed: 9)
    let keptFrames = Array(good.prefix(4)) + junk, spareFrames = Array(good.dropFirst(4))
    let all = keptFrames + spareFrames
    let measures = all.compactMap { LuckyImaging.measure($0, context: context).value }
    if measures.count == all.count {
        // The sharpest of the kept must be a real frame: give the junk the lowest qualities in the kept part.
        var ms = measures
        for i in 4..<10 { ms[i].quality = 0.0001 }
        ms[0].quality = 100
        let before = LuckyImaging.combine(keptFrames, measures: Array(ms.prefix(10)), context: context)
        let after = LuckyImaging.combine(all, measures: ms, context: context, spares: spareFrames.count)
        gate(before.map { $0.used.count <= 4 } == true, "without spares: \(before?.used.count ?? 0) of 10 lined up (the 6 far-moved frames fail)")
        gate(after.map { $0.used.count == 10 && $0.fromSpares == 6 } == true,
             "with spares: \(after?.used.count ?? 0) of 10 lined up, \(after?.fromSpares ?? 0) from spares (want 10, 6)")
    } else { gate(false, "spare test frames measured (\(measures.count) of \(all.count))") }

    // The motion sensor: Moon close-up frames turned far enough that the picture search (about ±120 px) can't find them.
    let turns: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(0.004, -0.003), SIMD2(-0.005, 0.002), SIMD2(0.003, 0.005),
                                  SIMD2(-0.002, -0.006), SIMD2(0.21, 0.02), SIMD2(-0.03, 0.19), SIMD2(0.17, -0.12)]
    let offsets = turns.map(shift)
    let far = shiftedFrames(moon, offsets: offsets, seed: 21)
    let fms = far.compactMap { LuckyImaging.measure($0, context: context).value }
    if fms.count == far.count {
        var ms = fms
        ms[0].quality = 100
        let attitudes = turns.map { Optional(turned($0.x, $0.y)) }
        let without = LuckyImaging.combine(far, measures: ms, context: context)
        let with = LuckyImaging.combine(far, measures: ms, context: context, attitudes: attitudes)
        gate(without.map { $0.used.count < 8 } == true, "without the motion sensor: \(without?.used.count ?? 0) of 8 lined up (3 turned out of the search)")
        if let w = with {
            let errors = zip(w.used, w.shifts).map { i, s in hypot(s.x + offsets[i].x, s.y + offsets[i].y) }
            gate(w.used.count == 8 && w.byMotion >= 1 && (errors.max() ?? 99) < 2,
                 String(format: "with the motion sensor: %d of 8 lined up, %d by the sensor, largest error %.1f px", w.used.count, w.byMotion, errors.max() ?? 99))
        } else { gate(false, "with the motion sensor: combined") }
    } else { gate(false, "motion test frames measured (\(fms.count) of \(far.count))") }

    // Stack: frames that can't be used (wrong size) are replaced by the next sharpest.
    let stackGood = shiftedFrames(moon, offsets: (0..<9).map { _ in CGPoint(x: 2 * rng.normal(), y: 2 * rng.normal()) }, seed: 31)
    let small = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
    let stackFrames = [stackGood[0], small, small, small] + Array(stackGood.dropFirst())
    let stackScores: [Float] = [10, 9, 8, 7] + (0..<8).map { Float(6 - Double($0) * 0.5) }
    if let s = PhotoStacker.stack(stackFrames, scores: stackScores, keep: 6) {
        gate(s.used == 6 && s.fromSpares == 3, "stack: 3 of the 6 sharpest unusable, replaced by the next sharpest (used \(s.used), from spares \(s.fromSpares))")
    } else { gate(false, "stack with unusable frames combined") }
    gate(PhotoStacker.medianShift([CGPoint(x: 3, y: 4), CGPoint(x: 0, y: 1), CGPoint(x: 6, y: 8)]) == 5 && PhotoStacker.medianShift([]) == 0,
         "median shift (5 of 1, 5, 10; 0 when none)")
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
// Planets need short exposures at high ISO (noisy frames); the Moon is bright (quieter frames).
// Keep fractions are the app's defaults (LuckyImaging.Target).
runScene("Planet", truth: planet, seed: 1, window: planetWindow, noise: 0.04, fraction: LuckyImaging.Target.planet.keepFraction)
runScene("Moon", truth: moon, seed: 2, window: moonWindow, noise: 0.015, fraction: LuckyImaging.Target.moon.keepFraction)
runEdgeCases()
runCollector()
runAlignmentFallback()
// Few frames lined up (iPhone 13 outdoors 2026-12-26: "best 2 of 200", stacks of 1–6 of 9 with no word).
gate(FewFramesLinedUp.isFew(used: 2, intended: 20), "2 of 20 lined up is few")
gate(!FewFramesLinedUp.isFew(used: 19, intended: 20), "19 of 20 is not few")
gate(FewFramesLinedUp.isFew(used: 4, intended: 9), "4 of 9 is few")
gate(!FewFramesLinedUp.isFew(used: 5, intended: 9), "5 of 9 is not few")
gate(!FewFramesLinedUp.isFew(used: 1, intended: 3), "a 3-frame run is never judged")
print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
