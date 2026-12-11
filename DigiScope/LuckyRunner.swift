//
// File: DigiScope/LuckyRunner.swift
// Description: Lucky mode's frame collector. The camera's frame queue hands it each live-stream frame; it copies
//              the frame out of the camera's buffer pool, scores it on its own queue (LuckyImaging.measure), keeps
//              only the best N in memory (LuckyImaging.Selector), and counts what it received, scored, skipped
//              while busy and could not use. No camera or UI code, so the Mac check drives it with synthetic frames
//              (Tools/AstroMeasurements/LuckyImagingCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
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
        var orientation: CGImagePropertyOrientation
    }

    struct Summary {
        var plan: Plan
        /// Frames the camera delivered during the run.
        var received = 0
        /// Frames scored.
        var measured = 0
        /// Frames skipped because the previous one was still being scored.
        var skippedBusy = 0
        /// Frames with nothing to score, by reason.
        var unmeasured: [String: Int] = [:]
        /// The kept frames and their measurements, best first.
        var kept: [(image: CIImage, measure: LuckyImaging.Measure)] = []
        /// Every score, in arrival order (for the log's spread).
        var qualities: [Float] = []
        var started = Date()
        var ended = Date()
        var stopReason = ""

        var seconds: Double { max(0.001, ended.timeIntervalSince(started)) }
        var receivedPerSecond: Double { Double(received) / seconds }
        var usablePerSecond: Double { Double(measured) / seconds }
    }

    private struct Run {
        var summary: Summary
        var selector: LuckyImaging.Selector<(image: CIImage, measure: LuckyImaging.Measure)>
        var pending = 0
        var finished = false
        var progress: (Int) -> Void
        var completion: (Summary) -> Void
    }

    /// Frames waiting to be scored at most; more are skipped (counted) rather than held.
    static let maxPending = 2

    private let queue = DispatchQueue(label: "DigiScope.lucky", qos: .userInitiated)
    private let context = CIContext()
    private let run = OSAllocatedUnfairLock<Run?>(initialState: nil)

    /// A run is collecting frames (any queue; cheap).
    var isActive: Bool { run.withLock { $0.map { !$0.finished } ?? false } }

    /// Starts collecting. progress: frames handled so far (main); completion: once, on main.
    func start(_ plan: Plan, progress: @escaping (Int) -> Void, completion: @escaping (Summary) -> Void) {
        let selector = LuckyImaging.Selector<(image: CIImage, measure: LuckyImaging.Measure)>(capacity: plan.keep)
        run.withLock { $0 = Run(summary: Summary(plan: plan), selector: selector, progress: progress, completion: completion) }
    }

    /// Ends the run now (time limit, or the user stopped); the frames so far are used.
    func finish(reason: String) {
        queue.async { self.complete(reason: reason) }
    }

    /// Camera frame queue: copies the frame (the camera's buffers must go back at once) and scores it.
    func offer(_ pixelBuffer: CVPixelBuffer) {
        let accepted = run.withLock { r -> CGImagePropertyOrientation? in
            guard var current = r, !current.finished else { return nil }
            current.summary.received += 1
            defer { r = current }
            guard current.pending < Self.maxPending else {
                current.summary.skippedBusy += 1
                return nil
            }
            current.pending += 1
            return current.summary.plan.orientation
        }
        guard let orientation = accepted else { return }
        guard let copy = Self.copy(pixelBuffer) else {
            run.withLock { r in
                r?.pending -= 1
                r?.summary.unmeasured["frame could not be copied", default: 0] += 1
            }
            return
        }
        queue.async { self.score(copy, orientation: orientation) }
    }

    private func score(_ buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) {
        let oriented = CIImage(cvPixelBuffer: buffer).oriented(orientation)
        let e = oriented.extent
        let image = oriented.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
        let outcome = LuckyImaging.measure(image, context: context)
        let (handled, done, progress) = run.withLock { r -> (Int, Bool, ((Int) -> Void)?) in
            guard var current = r else { return (0, false, nil) }
            current.pending -= 1
            defer { r = current }
            guard !current.finished else { return (0, false, nil) }
            switch outcome {
            case .success(let m):
                current.summary.measured += 1
                current.summary.qualities.append(m.quality)
                current.selector.offer((image, m), quality: m.quality)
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
            current.summary.kept = current.selector.best
            r = current
            return (current.summary, current.completion)
        }
        guard let (summary, completion) = finished else { return }
        // Frames still being scored land on this queue after this point and are ignored (finished).
        run.withLock { $0 = nil }
        DispatchQueue.main.async { completion(summary) }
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
