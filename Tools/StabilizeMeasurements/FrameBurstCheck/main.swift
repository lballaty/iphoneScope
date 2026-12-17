//
// File: Tools/StabilizeMeasurements/FrameBurstCheck/main.swift
// Description: Mac checks for DigiScope/FrameBurst.swift (build 4: pre-capture and the high-speed burst), on
//              synthetic 1504 x 1128 4:2:0 frames (the iPhone 12's live-frame size) fed at 30 a second:
//              1. pre-capture ring: 10 frames a second, only the last N seconds, only frames before the press,
//                 emptied when pre-capture is turned off;
//              2. high-speed burst: the next 10 frames, every frame, in order, each an independent copy with
//                 the source's pixels (the camera's buffer can go straight back to it);
//              3. a burst with no frames ends at its timeout with a log line;
//              4. the buffer limit: beyond FrameCollector.maximumBuffers held copies, a frame is refused and
//                 the 10 s line says "NOT KEPT";
//              5. a kept frame becomes an upright HEIC photo (1128 x 1504) with its exposure time in the EXIF;
//              6. cost: copy and HEIC time per frame on this Mac.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/framecheck Tools/StabilizeMeasurements/FrameBurstCheck/*.swift \
//                  DigiScope/FrameBurst.swift DigiScope/CaptureGeo.swift DigiScope/SetupRecord.swift DigiScope/PhotoNamePattern.swift \
//                  DigiScope/DiagnosticsText.swift DigiScope/ImageMotionMeter.swift
//                /tmp/framecheck
//              Exits 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, build 4)
// Created: 2026-12-12
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): build line adds
//               CaptureGeo.swift and what it uses (FrameBurst.swift uses it since capture location)
//

import CoreImage
import CoreVideo
import Foundation
import ImageIO

var failures = 0
func check(_ name: String, _ ok: Bool, _ detail: String) {
    print("\(ok ? "PASS" : "FAIL") \(name): \(detail)")
    if !ok { failures += 1 }
}

let W = 1504, H = 1128
/// A 4:2:0 frame whose brightness plane is filled with `value` (and a gradient, so it isn't flat).
func frame(_ value: UInt8) -> CVPixelBuffer {
    var pb: CVPixelBuffer?
    let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
    CVPixelBufferCreate(nil, W, H, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attributes, &pb)
    let b = pb!
    CVPixelBufferLockBaseAddress(b, [])
    let y = CVPixelBufferGetBaseAddressOfPlane(b, 0)!.assumingMemoryBound(to: UInt8.self)
    let row = CVPixelBufferGetBytesPerRowOfPlane(b, 0)
    for r in 0..<H { for c in 0..<W { y[r * row + c] = r < 10 ? value : UInt8((c / 6) % 256) } }
    let uv = CVPixelBufferGetBaseAddressOfPlane(b, 1)!.assumingMemoryBound(to: UInt8.self)
    memset(uv, 128, CVPixelBufferGetBytesPerRowOfPlane(b, 1) * CVPixelBufferGetHeightOfPlane(b, 1))
    CVPixelBufferUnlockBaseAddress(b, [])
    return b
}
func marker(_ b: CVPixelBuffer) -> UInt8 {
    CVPixelBufferLockBaseAddress(b, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
    return CVPixelBufferGetBaseAddressOfPlane(b, 0)!.assumingMemoryBound(to: UInt8.self)[5]
}

let queue = DispatchQueue(label: "check.frames")
let sources = (0..<8).map { frame(UInt8(20 + $0 * 20)) }
for sourceRate in [15, 30, 60] {
    var cadence = FrameCadence()
    let samples = (0..<(sourceRate * 10)).filter { frame in
        cadence.take(Double(frame) / Double(sourceRate), rate: 10)
    }
    check("cadence at \(sourceRate) fps", samples.count == 100, "\(samples.count) samples in 10 s")
    check("cadence after a gap at \(sourceRate) fps", cadence.take(20, rate: 10), "samples the first frame after a gap")
}
func run(_ body: @escaping () async -> Void) {
    let done = DispatchSemaphore(value: 0)
    Task { await body(); done.signal() }
    done.wait()
}

// 1. Pre-capture ring
do {
    let c = FrameCollector()
    queue.sync {
        for i in 0..<90 {   // 3 s at 30 a second, pre-capture 1.5 s
            c.offer(sources[i % 8], time: Double(i) / 30, exposure: { 0.001 }, pictureSpeed: nil, preCaptureSeconds: 1.5)
        }
    }
    run {
        let all = await c.preCapture(before: 2.98, duration: 1.5, on: queue)
        let times = all.map(\.time)
        let span = (times.last ?? 0) - (times.first ?? 0)
        check("pre-capture: 10 a second for the last 1.5 s", all.count >= 14 && all.count <= 16 && span <= 1.51 && (times.last ?? 0) > 2.85,
              "\(all.count) frames, \(String(format: "%.2f-%.2f s", times.first ?? -1, times.last ?? -1))")
        let before = await c.preCapture(before: 2.5, duration: 1.5, on: queue)
        check("pre-capture: only frames before the press", before.allSatisfy { $0.time <= 2.5 } && before.count < all.count,
              "\(before.count) frames at or before 2.5 s")
        let betweenFrames = await c.preCapture(before: 3.04, duration: 1.5, on: queue)
        check("pre-capture: expired frames are dropped at the press", !betweenFrames.isEmpty
              && betweenFrames.count < all.count && betweenFrames.allSatisfy { $0.time >= 1.54 },
              "\(betweenFrames.count) frames at or after 1.54 s")
    }
    queue.sync { c.offer(sources[0], time: 3.1, exposure: { 0.001 }, pictureSpeed: nil, preCaptureSeconds: 0) }
    run {
        let off = await c.preCapture(before: 3.1, duration: 1.5, on: queue)
        check("pre-capture off empties the ring", off.isEmpty, "\(off.count) frames")
    }
}

// 2. High-speed burst: every frame, in order, independent copies
do {
    let c = FrameCollector()
    let feeder = DispatchQueue(label: "check.feeder")
    var t = 0.0
    feeder.async {
        for i in 0..<40 {
            usleep(33_000)
            queue.async { c.offer(sources[i % 8], time: t, exposure: { 1.0 / 500 }, pictureSpeed: 12, preCaptureSeconds: 0); t += 1.0 / 30 }
        }
    }
    run {
        let frames = await c.collect(count: 10, timeout: 3, on: queue)
        let ordered = zip(frames, frames.dropFirst()).allSatisfy { $0.time < $1.time }
        let copies = frames.allSatisfy { f in !sources.contains { $0 === f.buffer } }
        let firstMarker = frames.first.map { marker($0.buffer) } ?? 0
        let pixels = frames.enumerated().allSatisfy { i, f in marker(f.buffer) == UInt8((Int(firstMarker) - 20 + i * 20) % 160 + 20) }
        check("high-speed burst: 10 frames in order", frames.count == 10 && ordered, "\(frames.count) frames")
        check("high-speed burst: own copies with the source's pixels", copies && pixels,
              "copies \(copies), pixels \(pixels), exposure \(frames.first?.exposure ?? 0), speed \(frames.first?.pictureSpeed ?? -1)")
    }
}

// 3. Timeout
do {
    let c = FrameCollector()
    run {
        let started = Date()
        let frames = await c.collect(count: 10, timeout: 0.3, on: queue)
        let waited = Date().timeIntervalSince(started)
        let logged = CaptureDiagnostics.lines.withLock { $0 }.contains { $0.hasPrefix("high-speed burst: only 0 of 10") }
        check("a burst without frames ends at its timeout, logged", frames.isEmpty && waited < 1 && logged,
              String(format: "%d frames after %.2f s, logged %@", frames.count, waited, logged ? "yes" : "no"))
    }
}

// 4. Buffer limit
do {
    let c = FrameCollector()
    var held: [KeptFrame] = []
    run {
        // Hold every copy (as slow saves would) while a long burst asks for more than the limit.
        let feeder = DispatchQueue(label: "check.feeder2")
        feeder.async {
            for i in 0..<(FrameCollector.maximumBuffers + 30) {
                queue.sync { c.offer(sources[i % 8], time: Double(i) / 30, exposure: { 0 }, pictureSpeed: nil, preCaptureSeconds: 0) }
            }
        }
        held = await c.collect(count: FrameCollector.maximumBuffers + 20, timeout: 2, on: queue)
    }
    let line = queue.sync { () -> String? in
        _ = c.lineIfDue(now: 0, preCaptureSeconds: 0)
        return c.lineIfDue(now: 11, preCaptureSeconds: 0)
    }
    check("buffer limit: copies refused beyond it, and logged", held.count <= FrameCollector.maximumBuffers && (line ?? "").contains("NOT KEPT"),
          "\(held.count) kept; line: \(line ?? "none")")
}

// 5. A kept frame as a photo; 6. cost
do {
    let c = FrameCollector()
    let context = CIContext()
    var frames: [KeptFrame] = []
    let started = CFAbsoluteTimeGetCurrent()
    run {
        let feeder = DispatchQueue(label: "check.feeder3")
        feeder.async { for i in 0..<30 { queue.sync { c.offer(sources[i % 8], time: Double(i) / 30, exposure: { 1.0 / 250 }, pictureSpeed: 3, preCaptureSeconds: 0) } } }
        frames = await c.collect(count: 30, timeout: 3, on: queue)
    }
    let copyMs = (CFAbsoluteTimeGetCurrent() - started) / 30 * 1000
    let t0 = CFAbsoluteTimeGetCurrent()
    let shots = frames.prefix(5).compactMap { FrameSaving.photo($0, context: context) }
    let heicMs = (CFAbsoluteTimeGetCurrent() - t0) / 5 * 1000
    if let data = shots.first?.processed, let source = CGImageSourceCreateWithData(data as CFData, nil),
       let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] {
        let w = props[kCGImagePropertyPixelWidth as String] as? Int ?? 0, h = props[kCGImagePropertyPixelHeight as String] as? Int ?? 0
        let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any]
        let exposure = exif?[kCGImagePropertyExifExposureTime as String] as? Double ?? 0
        let type = CGImageSourceGetType(source) as String? ?? ""
        check("frame photo: upright HEIC 1128 x 1504 with its exposure", w == H && h == W && abs(exposure - 1.0 / 250) < 1e-6 && type.contains("heic"),
              "\(w) x \(h), \(type), exposure \(exposure), \(data.count / 1024) KB; speed carried: \(shots.first?.pictureSpeed ?? -1)")
    } else {
        check("frame photo: upright HEIC 1128 x 1504 with its exposure", false, "no photo")
    }
    print(String(format: "  cost on this Mac: %.2f ms per frame kept (offer + copy at 30 a second, incl. waiting), %.1f ms per HEIC", copyMs, heicMs))
}

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
