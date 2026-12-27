//
// File: DigiScope/LuckyRunner.swift
// Description: Lucky mode's frame collector. The camera's frame queue hands it each live-stream frame; it scores the
//              frame on its own queue (LuckyImaging.measure) straight from the camera's buffer, copies it out of the
//              pool only if it would be kept, keeps only the best N (plus spares) in memory (LuckyImaging.Selector),
//              and counts what it received, scored, copied, skipped while busy and could not use. No camera or UI
//              code, so the Mac check drives it with synthetic frames (Tools/AstroMeasurements/LuckyImagingCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-27 by Claude Opus 5.5 (iphonescope lead-f11abb, B6 rework): score before copying; frame times
//

import CoreImage
import CoreVideo
import ImageIO
import os

/// Collects and scores lucky-imaging frames. offer() is called on the camera's frame queue; scoring runs on
/// its own queue, so the live view and the remote stream keep their rate.
final class LuckyRunner {
    struct Plan {
        var target: LuckyImaging.Target
        var frames: Int
        var keep: Int
        /// Next-sharpest frames kept as well, to stand in for kept ones that don't line up (plan B6).
        var spares = 0
        var orientation: CGImagePropertyOrientation
        /// Test mode only (-diagLuckyTestDisc YES): a bright disc that wanders a little is drawn into every frame
        /// before scoring, so a device test runs the whole path (score, keep, align, combine, save) in a dark room.
        var testDisc = false
    }

    struct Summary {
        var plan: Plan
        /// Frames the camera delivered during the run.
        var received = 0
        /// Frames scored.
        var measured = 0
        /// Frames skipped because the previous one was still being scored.
        var skippedBusy = 0
        /// Frames the camera dropped during the run (its buffer pool ran dry or the frame queue was late).
        var droppedByCamera = 0
        /// Frames with nothing to score, by reason.
        var unmeasured: [String: Int] = [:]
        /// The kept frames and their measurements, best first.
        var kept: [Frame] = []
        /// The spare frames (the next sharpest after the kept ones), best first.
        var spares: [Frame] = []
        /// Every score, in arrival order (for the log's spread).
        var qualities: [Float] = []
        /// Frames copied out of the camera's pool (only those that would be kept; the rest were scored in place).
        var copied = 0
        var started = Date()
        var ended = Date()
        var stopReason = ""

        var seconds: Double { max(0.001, ended.timeIntervalSince(started)) }
        var receivedPerSecond: Double { Double(received) / seconds }
        var usablePerSecond: Double { Double(measured) / seconds }
    }

    /// A scored frame, the phone's attitude when it arrived (MotionMonitor matrix; nil when not known) and when it was
    /// exposed (seconds).
    typealias Frame = (image: CIImage, measure: LuckyImaging.Measure, attitude: [Double]?, time: Double)

    /// Spares kept for a run that keeps `keep`: as many again, at most 30 (each is one camera frame in memory,
    /// about 2.5 MB at 1504 × 1128 in 4:2:0).
    static func spareCount(keep: Int) -> Int { min(keep, 30) }

    private struct Run {
        var summary: Summary
        var selector: LuckyImaging.Selector<Frame>
        var pending = 0
        var finished = false
        var progress: (Int) -> Void
        var completion: (Summary) -> Void
    }

    /// Frames waiting to be scored at most; more are skipped (counted) rather than held. 1, not 2 (independent review
    /// M2, 2026-12-27): frames are now scored straight from the camera's buffer, so each pending frame holds one of the
    /// camera's few pool buffers (FrameBurst: "the camera's small pool must never run dry"). Holding at most one costs
    /// nothing extra; copying the luma plane instead would cost ~0.2 ms and 1.7 MB per frame for every frame, about
    /// 160 copies a Moon run that are never kept. A frame skipped while one is being scored is counted (skippedBusy),
    /// and frames the camera itself drops during a run are counted too (droppedByCamera).
    static let maxPending = 1

    private let queue = DispatchQueue(label: "DigiScope.lucky", qos: .userInitiated)
    private let context = CIContext()
    private let run = OSAllocatedUnfairLock<Run?>(initialState: nil)

    /// A run is collecting frames (any queue; cheap).
    var isActive: Bool { run.withLock { $0.map { !$0.finished } ?? false } }

    /// Starts collecting. progress: frames handled so far (main); completion: once, on main.
    func start(_ plan: Plan, progress: @escaping (Int) -> Void, completion: @escaping (Summary) -> Void) {
        let selector = LuckyImaging.Selector<Frame>(capacity: plan.keep + max(0, plan.spares))
        run.withLock { $0 = Run(summary: Summary(plan: plan), selector: selector, progress: progress, completion: completion) }
    }

    /// Camera frame queue: the camera dropped a frame while a run is collecting (counted for the log).
    func noteDropped() {
        run.withLock { r in
            guard r?.finished == false else { return }
            r?.summary.droppedByCamera += 1
        }
    }

    /// Ends the run now (time limit, or the user stopped); the frames so far are used.
    func finish(reason: String) {
        queue.async { self.complete(reason: reason) }
    }

    /// Camera frame queue: hands the frame to the scoring queue. time: when it was exposed (sample presentation time,
    /// seconds); attitude: the phone's attitude now (MotionMonitor.latestMatrix), logged beside the measured shifts.
    /// The frame is scored straight from the camera's buffer and copied only if it would be kept (research review
    /// recommendation 7, as Android already does): a 200-frame Moon run keeps 20 + 20 spares, so about four in five
    /// frames are never copied (each copy is ~2.5 MB at 1504 x 1128). At most `maxPending` camera buffers are held
    /// while being scored, a few milliseconds each.
    func offer(_ pixelBuffer: CVPixelBuffer, time: Double = 0, attitude: [Double]? = nil) {
        let accepted = run.withLock { r -> (CGImagePropertyOrientation, Bool)? in
            guard var current = r, !current.finished else { return nil }
            current.summary.received += 1
            defer { r = current }
            // A frame without a usable time would make every frame "off the drift line" (independent review L3).
            guard time.isFinite else {
                current.summary.unmeasured["no frame time", default: 0] += 1
                return nil
            }
            guard current.pending < Self.maxPending else {
                current.summary.skippedBusy += 1
                return nil
            }
            current.pending += 1
            return (current.summary.plan.orientation, current.summary.plan.testDisc)
        }
        guard let (orientation, testDisc) = accepted else { return }
        if testDisc {
            // The test disc is drawn at random: score and keep the same drawn picture, so copy first.
            guard let copy = Self.copy(pixelBuffer) else {
                run.withLock { r in
                    r?.pending -= 1
                    r?.summary.unmeasured["frame could not be copied", default: 0] += 1
                }
                return
            }
            queue.async { self.score(copy, orientation: orientation, testDisc: true, time: time, attitude: attitude, copied: true) }
            return
        }
        queue.async { self.score(pixelBuffer, orientation: orientation, testDisc: false, time: time, attitude: attitude, copied: false) }
    }

    private static func upright(_ buffer: CVPixelBuffer, _ orientation: CGImagePropertyOrientation) -> CIImage {
        let oriented = CIImage(cvPixelBuffer: buffer).oriented(orientation)
        let e = oriented.extent
        return oriented.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
    }

    /// Lucky queue (serial): scores the frame; a frame from the camera's pool is copied only when it would be kept.
    private func score(_ buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, testDisc: Bool, time: Double,
                       attitude: [Double]?, copied: Bool) {
        let base = Self.upright(buffer, orientation)
        let image = testDisc ? Self.withTestDisc(base) : base
        let outcome = LuckyImaging.measure(image, context: context)
        // Only this queue changes the selector, so "would keep" still holds when the frame is offered below.
        var keptImage: CIImage? = copied ? image : nil
        var failedCopy = false
        if !copied, let m = outcome.value, run.withLock({ $0?.selector.wouldKeep(m.quality) ?? false }) {
            if let copy = Self.copy(buffer) { keptImage = Self.upright(copy, orientation) } else { failedCopy = true }
        }
        let kept = keptImage, copyFailed = failedCopy
        let (handled, done, progress) = run.withLock { r -> (Int, Bool, ((Int) -> Void)?) in
            guard var current = r else { return (0, false, nil) }
            current.pending -= 1
            defer { r = current }
            guard !current.finished else { return (0, false, nil) }
            switch outcome {
            case .success(let m) where copyFailed:
                _ = m
                current.summary.unmeasured["frame could not be copied", default: 0] += 1
            case .success(let m):
                current.summary.measured += 1
                current.summary.qualities.append(m.quality)
                if let kept {
                    if !copied { current.summary.copied += 1 }
                    current.selector.offer((kept, m, attitude, time), quality: m.quality)
                }
            case .failure(let f):
                current.summary.unmeasured[f.rawValue, default: 0] += 1
            }
            let handled = current.summary.measured + current.summary.unmeasured.values.reduce(0, +)
            return (handled, handled >= current.summary.plan.frames, current.progress)
        }
        if handled > 0, handled % 10 == 0 || done, let progress {
            DispatchQueue.main.async { progress(handled) }
        }
        if done { complete(reason: "all frames taken") }
    }

    /// Lucky queue only.
    private func complete(reason: String) {
        let finished = run.withLock { r -> (Summary, (Summary) -> Void)? in
            guard var current = r, !current.finished else { return nil }
            current.finished = true
            current.summary.ended = Date()
            current.summary.stopReason = reason
            let best = current.selector.best
            current.summary.kept = Array(best.prefix(current.summary.plan.keep))
            current.summary.spares = Array(best.dropFirst(current.summary.plan.keep))
            r = current
            return (current.summary, current.completion)
        }
        guard let (summary, completion) = finished else { return }
        // Frames still being scored land on this queue after this point and are ignored (finished).
        run.withLock { $0 = nil }
        DispatchQueue.main.async { completion(summary) }
    }

    /// Test mode: a bright banded disc near the centre, moved up to 6 px each way and blurred by a random amount,
    /// drawn over the frame (as a planet would be through moving air).
    static func withTestDisc(_ image: CIImage) -> CIImage {
        let e = image.extent
        let radius = max(12, min(e.width, e.height) / 25)
        let centre = CIVector(x: e.midX + CGFloat.random(in: -6...6), y: e.midY + CGFloat.random(in: -6...6))
        let disc = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": centre, "inputRadius0": radius * 0.85, "inputRadius1": radius,
            "inputColor0": CIColor(red: 0.95, green: 0.85, blue: 0.7), "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0),
        ])?.outputImage?.cropped(to: e)
        let bands = CIFilter(name: "CIStripesGenerator", parameters: [
            "inputCenter": centre, "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 0),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0.35), "inputWidth": radius / 4, "inputSharpness": 0.5,
        ])?.outputImage?.transformed(by: CGAffineTransform(rotationAngle: .pi / 2)).cropped(to: e)
        guard let disc else { return image }
        let banded = bands.map { $0.composited(over: disc).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: disc]) } ?? disc
        return banded.applyingGaussianBlur(sigma: Double.random(in: 0.3...3)).cropped(to: e).composited(over: image)
    }

    /// A copy of a camera frame in a buffer of our own, so the camera's pool is never held.
    static func copy(_ source: CVPixelBuffer) -> CVPixelBuffer? {
        var out: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary
        guard CVPixelBufferCreate(nil, CVPixelBufferGetWidth(source), CVPixelBufferGetHeight(source),
                                  CVPixelBufferGetPixelFormatType(source), attributes, &out) == kCVReturnSuccess,
              let out else { return nil }
        CVPixelBufferLockBaseAddress(source, .readOnly)
        CVPixelBufferLockBaseAddress(out, [])
        defer {
            CVPixelBufferUnlockBaseAddress(out, [])
            CVPixelBufferUnlockBaseAddress(source, .readOnly)
        }
        func copyRows(_ from: UnsafeMutableRawPointer?, _ to: UnsafeMutableRawPointer?, rows: Int, fromStride: Int, toStride: Int) -> Bool {
            guard let from, let to else { return false }
            let bytes = min(fromStride, toStride)
            for row in 0..<rows { memcpy(to + row * toStride, from + row * fromStride, bytes) }
            return true
        }
        if CVPixelBufferIsPlanar(source) {
            for plane in 0..<CVPixelBufferGetPlaneCount(source) {
                guard copyRows(CVPixelBufferGetBaseAddressOfPlane(source, plane), CVPixelBufferGetBaseAddressOfPlane(out, plane),
                               rows: CVPixelBufferGetHeightOfPlane(source, plane),
                               fromStride: CVPixelBufferGetBytesPerRowOfPlane(source, plane),
                               toStride: CVPixelBufferGetBytesPerRowOfPlane(out, plane)) else { return nil }
            }
        } else {
            guard copyRows(CVPixelBufferGetBaseAddress(source), CVPixelBufferGetBaseAddress(out),
                           rows: CVPixelBufferGetHeight(source), fromStride: CVPixelBufferGetBytesPerRow(source),
                           toStride: CVPixelBufferGetBytesPerRow(out)) else { return nil }
        }
        if let attachments = CVBufferCopyAttachments(source, .shouldPropagate) {
            CVBufferSetAttachments(out, attachments, .shouldPropagate)
        }
        return out
    }
}
