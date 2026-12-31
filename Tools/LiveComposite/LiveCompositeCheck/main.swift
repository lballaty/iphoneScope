//
// File: Tools/LiveComposite/LiveCompositeCheck/main.swift
// Description: Mac check of "watch a long exposure build up" (J18, Design/Live-Long-Exposure.md): the rules in
//              DigiScope/LiveCompositeRules.swift (refresh cadence, preview size, label time, the gap tracker and its
//              self-check) and the render in DigiScope/LiveCompositeRender.swift on the app's own accumulators
//              (RunningMean / RunningMax, DigiScope/StarStack.swift): the preview of a mean run is the mean of its
//              frames, of a star-trail run the lighten (brightest each pixel had), at 960 px; its render time at the
//              iPhone's photo size is measured and printed (the cost stated in the design note). The 12-frame Stack's
//              decode at preview size is checked on a HEIC. Same numbers as android LiveCompositeRulesTest.
//              Build and run (from the repo root; run by Tools/run-mac-checks.sh):
//                swiftc -O -o /tmp/livecomposite-check Tools/LiveComposite/LiveCompositeCheck/main.swift \
//                  DigiScope/LiveCompositeRules.swift DigiScope/LiveCompositeRender.swift DigiScope/StarStack.swift \
//                  DigiScope/DarkFrames.swift DigiScope/LuckyImaging.swift DigiScope/PhotoStacker.swift \
//                  DigiScope/FrameAlignment.swift DigiScope/EyepieceRing.swift
//                /tmp/livecomposite-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18)
// Created: 2026-12-30
//

import CoreImage
import Foundation
import ImageIO
import QuartzCore
import UniformTypeIdentifiers

// Stand-ins for the app's logging (DiagnosticsLog / CaptureDiagnostics are iOS-only).
enum DiagLevel { case info, warning, error }
enum CaptureDiagnostics {
    static var lines: [String] = []
    static func mark(_ event: String, level: DiagLevel? = nil, capture: String? = nil, file: String = #fileID, line: Int = #line) {
        lines.append(event)
    }
}

setvbuf(stdout, nil, _IONBF, 0)
var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

typealias R = LiveCompositeRules

// MARK: Cadence

/// Simulates frames combined at `times`; returns the render times the rule allows.
func renders(frameTimes: [Double]) -> [Double] {
    var last: Double?
    var new = 0
    var out: [Double] = []
    for t in frameTimes {
        new += 1
        if R.shouldRefresh(now: t, lastRefresh: last, newFramesSinceLast: new) {
            out.append(t); last = t; new = 0
        }
    }
    return out
}

print("Cadence")
let fast = renders(frameTimes: stride(from: 0.2, through: 10.0, by: 0.2).map { $0 })
gate(fast.count == 10, "frames every 0.2 s for 10 s: \(fast.count) renders (want 10)")
let gaps = zip(fast.dropFirst(), fast).map { $0 - $1 }
gate(gaps.allSatisfy { $0 >= R.shortestAllowedGap }, String(format: "  no two renders closer than %.2f s (shortest %.2f s)", R.shortestAllowedGap, gaps.min() ?? 0))
let slow = renders(frameTimes: stride(from: 3.0, through: 30.0, by: 3.0).map { $0 })
gate(slow.count == 10, "frames every 3 s for 30 s (star trails): one render per frame, \(slow.count) (want 10)")
gate(!R.shouldRefresh(now: 100, lastRefresh: 1, newFramesSinceLast: 0), "nothing new combined: no render, however long ago the last")
gate(R.shouldRefresh(now: 0, lastRefresh: nil, newFramesSinceLast: 1), "the first combined frame renders at once")
gate(R.shouldRefresh(now: 1.985, lastRefresh: 1.0, newFramesSinceLast: 1) && !R.shouldRefresh(now: 1.97, lastRefresh: 1.0, newFramesSinceLast: 1),
     "a render 15 ms early counts as on time, 30 ms early does not (20 ms tolerance)")

print("Tracker")
var tracker = R.Tracker()
tracker.record(at: 0, renderMS: 10)
tracker.record(at: 1.0, renderMS: 20)
tracker.record(at: 2.5, renderMS: 30)
gate(tracker.refreshes == 3 && abs(tracker.averageRenderMS - 20) < 1e-9 && tracker.shortestGap == 1.0 && tracker.cadenceKept,
     "3 renders, average 20 ms, shortest gap 1.00 s, cadence kept")
tracker.record(at: 3.0, renderMS: 10)
gate(!tracker.cadenceKept, "a 0.5 s gap fails the cadence self-check")
gate(R.Tracker().cadenceKept, "no renders: nothing to fail")

print("Size and text")
let s1 = R.previewSize(width: 3024, height: 4032)
gate(s1.width == 720 && s1.height == 960, "3024x4032 photo -> \(s1.width)x\(s1.height) preview (want 720x960)")
let s2 = R.previewSize(width: 640, height: 480)
gate(s2.width == 640 && s2.height == 480, "640x480 is never enlarged (\(s2.width)x\(s2.height))")
gate(R.previewBytes(width: 720, height: 960) == 2_764_800, "one preview picture is 2.76 MB (RGBA8)")
gate(R.elapsedText(0) == "0:00" && R.elapsedText(8.9) == "0:08" && R.elapsedText(75) == "1:15" && R.elapsedText(3725) == "1:02:05",
     "elapsed 0 / 8.9 / 75 / 3725 s -> \(R.elapsedText(0)) \(R.elapsedText(8.9)) \(R.elapsedText(75)) \(R.elapsedText(3725))")
gate(R.Kind.starTrails.blend == .lighten && R.Kind.allCases.filter { $0 != .starTrails }.allSatisfy { $0.blend == .mean },
     "star trails lighten, Long exposure / Stack / long stack mean")
let state = LiveCompositeState(kind: .longExposure, blend: .mean, frames: 8, elapsedSeconds: 8.2)
if let data = try? JSONEncoder().encode(state), let text = String(data: data, encoding: .utf8),
   let back = try? JSONDecoder().decode(LiveCompositeState.self, from: data) {
    gate(back == state && text.contains("\"kind\":\"longExposure\"") && text.contains("\"blend\":\"mean\""),
         "remote state JSON uses the names Android sends: \(text)")
} else { gate(false, "remote state JSON round trip") }

// MARK: Render on the app's accumulators

print("Render")
let context = CIContext()
let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!

/// A flat frame of linear value v with one bright 'star' pixel block at (sx, sy) (Core Image coordinates).
func frame(_ v: Float, star: (x: Int, y: Int)?, width: Int, height: Int) -> CIImage {
    var px = [Float](repeating: 0, count: width * height * 4)
    for i in 0..<(width * height) { px[i * 4] = v; px[i * 4 + 1] = v; px[i * 4 + 2] = v; px[i * 4 + 3] = 1 }
    if let star {
        for y in max(0, star.y - 8)..<min(height, star.y + 8) { for x in max(0, star.x - 8)..<min(width, star.x + 8) {
            let row = height - 1 - y  // top-first bitmap rows
            let k = (row * width + x) * 4
            px[k] = 1; px[k + 1] = 1; px[k + 2] = 1
        } }
    }
    let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
    return CIImage(bitmapData: data, bytesPerRow: width * 16, size: CGSize(width: width, height: height), format: .RGBAf, colorSpace: linear)
}

/// Linear mean of a rendered sRGB preview's middle row region (skips the star), read back.
func previewValue(_ cg: CGImage, atX x: Int, y: Int) -> Double {
    let img = CIImage(cgImage: cg)
    var px = [Float](repeating: 0, count: 4)
    context.render(img, toBitmap: &px, rowBytes: 16, bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBAf, colorSpace: linear)
    return Double(px[1])
}

let W = 2016, H = 1512
let values: [Float] = [0.10, 0.20, 0.30, 0.40]
guard let mean = RunningMean(extent: CGRect(x: 0, y: 0, width: W, height: H)),
      let maxAcc = RunningMax(extent: CGRect(x: 0, y: 0, width: W, height: H)) else {
    print("FAIL: accumulators"); exit(1)
}
for (k, v) in values.enumerated() {
    let f = frame(v, star: (x: 200 + 400 * k, y: 700), width: W, height: H)
    mean.add(f)
    maxAcc.add(f)
}
if let out = LiveCompositeRender.preview(mean.image, context: context) {
    gate(out.cg.width == 960 && out.cg.height == 720, "mean preview is \(out.cg.width)x\(out.cg.height) (want 960x720)")
    let v = previewValue(out.cg, atX: 480, y: 100)
    gate(abs(v - 0.25) < 0.01, String(format: "mean preview's sky is the mean of 0.1…0.4: %.4f (want 0.25)", v))
    print(String(format: "  info  mean preview render %.1f ms at %dx%d, preview mean %.4f", out.ms, W, H, out.mean))
} else { gate(false, "mean preview rendered") }
if let out = LiveCompositeRender.preview(maxAcc.image, context: context) {
    let sky = previewValue(out.cg, atX: 480, y: 100)
    gate(abs(sky - 0.40) < 0.01, String(format: "lighten preview's sky is the brightest frame's 0.4: %.4f", sky))
    // Every frame's star is still there (each was bright in one frame only): x 200, 600, 1000, 1400 -> /2.1.
    let scale = 960.0 / Double(W)
    let starsKept = (0..<4).allSatisfy { k in
        previewValue(out.cg, atX: Int(Double(200 + 400 * k) * scale), y: Int(700 * scale)) > 0.9
    }
    gate(starsKept, "lighten preview keeps all 4 stars, each bright in one frame only (a trail)")
    let meanOut = LiveCompositeRender.preview(mean.image, context: context)!
    let starInMean = previewValue(meanOut.cg, atX: Int(200 * scale), y: Int(700 * scale))
    gate(starInMean < 0.5, String(format: "the mean preview averages that star down to %.3f (ND look, not a trail)", starInMean))
} else { gate(false, "lighten preview rendered") }

// Cost at the iPhone's photo size: one render of a 12 MP RGBA float accumulator.
if let big = RunningMean(extent: CGRect(x: 0, y: 0, width: 4032, height: 3024)) {
    big.add(frame(0.2, star: nil, width: 4032, height: 3024))
    big.add(frame(0.3, star: nil, width: 4032, height: 3024))
    _ = LiveCompositeRender.preview(big.image, context: context)  // warm-up
    var times: [Double] = []
    for _ in 0..<5 { if let o = LiveCompositeRender.preview(big.image, context: context) { times.append(o.ms) } }
    let median = times.sorted()[times.count / 2]
    print(String(format: "  info  12 MP accumulator -> 960 px preview: median %.1f ms over %d renders (this Mac)", median, times.count))
    gate(median < 250, String(format: "render of a 12 MP accumulator under 250 ms on this Mac (%.1f ms); once a second at most", median))
} else { gate(false, "12 MP accumulator") }

// 12-frame Stack: frames decoded straight at preview size.
print("Decode at preview size")
let photoCI = frame(0.3, star: (x: 500, y: 500), width: 4032, height: 3024)
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
if let heic = context.heifRepresentation(of: photoCI, format: .RGBA8, colorSpace: srgb) {
    let started = CACurrentMediaTime()
    if let small = LiveCompositeRender.decodeSmall(heic) {
        let ms = (CACurrentMediaTime() - started) * 1000
        gate(Int(small.extent.width) == 960 && Int(small.extent.height) == 720,
             String(format: "a 4032x3024 HEIC decodes at %.0fx%.0f in %.1f ms", small.extent.width, small.extent.height, ms))
    } else { gate(false, "HEIC decoded at preview size") }
} else { print("  info  HEIC encoder not available on this Mac; decode check skipped") }

print(failures.isEmpty ? "LiveCompositeCheck: all passed" : "LiveCompositeCheck: \(failures.count) FAILED")
exit(failures.isEmpty ? 0 : 1)
