//
// File: DigiScope/PhotoStacker.swift
// Description: Stack mode: combines a series of photos of a still subject into one with much less
//              grain. Drops the blurriest frames, lines the rest up to the sharpest with FrameAlignment
//              (inside the eyepiece circle; phase correlation, then ±2 px with a correlation gate; Vision's
//              registration had no confidence and fell back to zero shift silently), rejects frames that
//              moved too far or lie off the drift line, and averages them in Core Image.
//              Core Image + Accelerate only, so it can be tested on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-27 by Claude Opus 5.5 (iphonescope lead-f11abb, B6 rework): FrameAlignment instead of Vision;
//              the "still, so combine unshifted" fallback removed
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import CoreImage

/// Too few of the frames meant for a stack or a Lucky photo lined up (the view moved, or the picture has too little
/// detail to line up): the photo is still saved, and the person is told why it is noisier than usual. iPhone 13
/// outdoors 2026-12-26: a Lucky run saved "best 2 of 200" (18 of its 20 sharpest frames rejected by alignment, shifts
/// up to 117 px) and stacks merged 1, 4, 5 and 6 of 9 without a word.
enum FewFramesLinedUp {
    /// Fewer than half of `intended` frames were combined (only judged when at least 4 were meant to be).
    static func isFew(used: Int, intended: Int) -> Bool { intended >= 4 && used * 2 < intended }
}

/// Help for frames that fail to line up (plan B6, operator 2026-12-27): spare frames are tried in place of the ones
/// that failed, and the motion sensor predicts where a frame's picture should be when the picture alone can't say.
/// The sensor's predictions are logged beside every measured shift but used to line frames up only behind the
/// diagnostics switch -diagLuckyGyroAlign (research review 2026-12-27: at 60× its noise is tens of pixels, and it
/// cannot see the sky drifting on an untracked mount); the scope session measures how good they really are.
enum AlignmentFallback {
    /// The phone's small turn from `reference` to `frame` about its own x and y axes (radians), from two phone→world
    /// rotation matrices (row-major, 9 values, as MotionMonitor records them). nil when either is missing or malformed.
    static func smallRotation(from reference: [Double]?, to frame: [Double]?) -> SIMD2<Double>? {
        guard let a = reference, let b = frame, a.count == 9, b.count == 9 else { return nil }
        // Relative rotation R = Aᵀ·B (the frame's attitude seen from the reference's); for small turns its
        // antisymmetric part holds the angles.
        func r(_ i: Int, _ j: Int) -> Double { (0..<3).reduce(0) { $0 + a[$1 * 3 + i] * b[$1 * 3 + j] } }
        let ax = (r(2, 1) - r(1, 2)) / 2
        let ay = (r(0, 2) - r(2, 0)) / 2
        guard ax.isFinite, ay.isFinite else { return nil }
        return SIMD2(ax, ay)
    }

    /// How a turn of the phone moves the picture, learnt from the frames that did line up: shift ≈ G · angle, with a
    /// 2×2 G fitted by least squares. It needs no zoom, lens or scope magnification: whatever they are, the frames
    /// that lined up already show it.
    struct MotionModel: Equatable {
        /// Row-major 2×2: shift.x = g[0]·ax + g[1]·ay, shift.y = g[2]·ax + g[3]·ay.
        let g: [Double]
        /// Frames the fit used.
        let samples: Int
        /// Root-mean-square miss of the fit on those frames (pixels).
        let residual: Double

        /// Fewest lined-up frames a fit is made from.
        static let minimumSamples = 3
        /// A fit that misses its own frames by more than this (pixels) is not trusted.
        static let maxResidual: Double = 6
        /// Turns smaller than this (radians, ~0.01°) carry no information for the fit.
        static let minSpread: Double = 0.0002

        func predict(_ angle: SIMD2<Double>) -> CGPoint {
            CGPoint(x: g[0] * angle.x + g[1] * angle.y, y: g[2] * angle.x + g[3] * angle.y)
        }

        /// nil when there are too few frames, the turns are too alike to separate the two axes, or the fit misses.
        static func fit(_ samples: [(angle: SIMD2<Double>, shift: CGPoint)]) -> MotionModel? {
            guard samples.count >= minimumSamples else { return nil }
            var sxx = 0.0, sxy = 0.0, syy = 0.0
            var bx = SIMD2<Double>(0, 0), by = SIMD2<Double>(0, 0)
            for s in samples {
                sxx += s.angle.x * s.angle.x; sxy += s.angle.x * s.angle.y; syy += s.angle.y * s.angle.y
                bx += s.angle * Double(s.shift.x); by += s.angle * Double(s.shift.y)
            }
            let n = Double(samples.count)
            let det = sxx * syy - sxy * sxy
            guard sxx / n > minSpread * minSpread, syy / n > minSpread * minSpread,
                  abs(det) > 1e-6 * sxx * syy else { return nil }
            func solve(_ b: SIMD2<Double>) -> (Double, Double) {
                ((syy * b.x - sxy * b.y) / det, (sxx * b.y - sxy * b.x) / det)
            }
            let (g0, g1) = solve(bx), (g2, g3) = solve(by)
            let model = MotionModel(g: [g0, g1, g2, g3], samples: samples.count, residual: 0)
            let miss = samples.reduce(0.0) { sum, s in
                let p = model.predict(s.angle)
                return sum + pow(Double(p.x - s.shift.x), 2) + pow(Double(p.y - s.shift.y), 2)
            }
            let rms = (miss / n).squareRoot()
            guard rms.isFinite, rms <= maxResidual else { return nil }
            return MotionModel(g: model.g, samples: samples.count, residual: rms)
        }
    }

    /// Goes through `order` (best first) and keeps every frame `lineUp` accepts until `target` are kept or the
    /// frames run out: a frame that fails is replaced by the next one. Returns the kept frames in order and how
    /// many were tried.
    static func fill(order: [Int], target: Int, lineUp: (Int) -> Bool) -> (kept: [Int], tried: Int) {
        var kept: [Int] = [], tried = 0
        for i in order {
            guard kept.count < target else { break }
            tried += 1
            if lineUp(i) { kept.append(i) }
        }
        return (kept, tried)
    }
}

enum PhotoStacker {
    struct Result {
        /// Averaged image (upright, origin at 0,0).
        let image: CIImage
        /// Index (into the input frames) of the reference frame, whose metadata the result keeps.
        let reference: Int
        /// Frames averaged, including the reference.
        let used: Int
        /// Frames left out: blurriest, failed alignment, or moved too far.
        let dropped: Int
        /// Measured shift (pixels) of each averaged frame relative to the reference, for testing.
        let shifts: [CGPoint]
        /// Frames from beyond the sharpest `keep` that stood in for ones that did not line up.
        var fromSpares = 0
        /// Frames that matched but lay far off the drift line through the others (wrong matches), left out.
        var offLine = 0
        /// The eyepiece circle the alignment worked inside (nil: the picture filled the frame).
        var circle: FrameAlignment.Circle?
        /// One record per frame tried (logged and plotted), frame numbers into the input.
        var records: [FrameAlignment.Record] = []
        /// How the fine window was placed (FrameAlignment.Aligner.windowPlacement), for the log.
        var windowPlacement = ""
    }

    /// Side of the full-resolution window used for the fine alignment (power of two; photos are 12 MP).
    static let fineSide = 512
    /// Frames shifted further than this fraction of the width are left out (scope was bumped).
    private static let maxShiftFraction: CGFloat = 0.05

    /// frames: upright images of equal size (origin 0,0). scores: sharpness per frame (higher = sharper;
    /// FrameAlignment.sharpness). keep: how many of the sharpest frames to try to average.
    /// Lines frames up with FrameAlignment (inside the eyepiece circle; phase correlation, ±2 px, a correlation gate),
    /// replaces a frame that does not line up by the next sharpest (plan B6: stacks of low-detail scenes merged only 1–6
    /// of 9), and leaves out matches far off the drift line through the others (frames in the order taken). The old
    /// "the motion sensor saw the phone still, so combine it unshifted" fallback is gone: it assumed the subject did not
    /// move, which is false for wildlife and for the sky on an untracked mount (research review, 2026-12-27); fewer
    /// frames and the "few frames lined up" message are the honest result.
    /// times: when each photo was taken (seconds, any origin). The drift line is fitted over them, so uneven gaps between
    /// photos do not make a linear drift look bent (independent review M3); without (or with non-finite) times, the
    /// order taken stands in.
    static func stack(_ frames: [CIImage], scores: [Float], keep: Int, times: [Double] = [],
                      context: CIContext = CIContext()) -> Result? {
        guard !frames.isEmpty, frames.count == scores.count else { return nil }
        let timed = times.count == frames.count && times.allSatisfy { $0.isFinite }
        func time(_ i: Int) -> Double { timed ? times[i] : Double(i) }
        let order = frames.indices.sorted { scores[$0] > scores[$1] }
        let target = min(frames.count, max(1, keep))
        let refIndex = order[0]
        let reference = frames[refIndex]
        let extent = reference.extent
        guard frames.count > 1 else {
            return Result(image: reference, reference: refIndex, used: 1, dropped: 0, shifts: [.zero])
        }
        guard let aligner = FrameAlignment.Aligner(reference: reference, context: context, windowSide: fineSide) else { return nil }

        var shiftOf: [Int: CGPoint] = [refIndex: .zero]
        var record: [Int: FrameAlignment.Record] = [:]
        record[refIndex] = FrameAlignment.Record(frame: refIndex, time: time(refIndex), shift: .zero, ncc: 1, psr: 0, how: "reference")
        func lineUp(_ i: Int, hint: CGPoint? = nil, how: String = "picture") -> Bool {
            let frame = frames[i]
            let outcome = hint.map { aligner.refine(frame, from: $0) } ?? aligner.align(frame)
            switch outcome {
            case .lined(let s, let ncc, let psr):
                guard abs(s.x) <= extent.width * maxShiftFraction, abs(s.y) <= extent.width * maxShiftFraction else {
                    record[i] = FrameAlignment.Record(frame: i, time: time(i), shift: nil, ncc: ncc, psr: psr, how: "moved too far",
                                                      coarse: aligner.lastCoarse)
                    return false
                }
                shiftOf[i] = s
                record[i] = FrameAlignment.Record(frame: i, time: time(i), shift: s, ncc: ncc, psr: psr, how: how,
                                                  coarse: aligner.lastCoarse)
                return true
            case .failed(let why, let ncc, let psr, let edge):
                record[i] = FrameAlignment.Record(frame: i, time: time(i), shift: nil, ncc: ncc, psr: psr, edge: edge, how: why,
                                                  coarse: aligner.lastCoarse)
                return false
            }
        }
        // The sharpest `target`, then spares in sharpness order for any that failed.
        _ = AlignmentFallback.fill(order: Array(order.dropFirst()), target: target - 1) { lineUp($0) }
        // The drift line over the photos' times: wrong matches out, then the gaps refilled.
        var offLine = 0
        func line() -> FrameAlignment.DriftLine? { FrameAlignment.DriftLine.fit(shiftOf.map { (t: time($0.key), shift: $0.value) }) }
        if let l = line() {
            for (i, s) in shiftOf where i != refIndex && !l.fits(time(i), s) {
                shiftOf[i] = nil
                record[i]?.shift = nil
                record[i]?.how = "off the drift line"
                offLine += 1
            }
            if shiftOf.count < target, let l2 = line() {
                for i in order where shiftOf[i] == nil && shiftOf.count < target {
                    if lineUp(i, hint: l2.predict(time(i)), how: "drift"), !l2.fits(time(i), shiftOf[i]!) {
                        shiftOf[i] = nil
                        record[i]?.shift = nil
                        record[i]?.how = "off the drift line"
                    }
                }
            }
        }
        let used = [refIndex] + shiftOf.keys.filter { $0 != refIndex }.sorted { order.firstIndex(of: $0)! < order.firstIndex(of: $1)! }
        let fromSpares = used.filter { order.firstIndex(of: $0)! >= target }.count
        let aligned = used.map { i in
            i == refIndex ? reference
                : frames[i].transformed(by: CGAffineTransform(translationX: shiftOf[i]!.x, y: shiftOf[i]!.y))
                    .clampedToExtent().cropped(to: extent)
        }
        guard let mean = average(aligned, extent: extent) else { return nil }
        return Result(image: mean, reference: refIndex, used: aligned.count, dropped: frames.count - aligned.count,
                      shifts: used.map { shiftOf[$0]! }, fromSpares: fromSpares, offLine: offLine,
                      circle: aligner.circle, records: record.values.sorted { $0.frame < $1.frame },
                      windowPlacement: aligner.windowPlacement)
    }

    /// The frames (by index) of the first frame's size, in order: a Stack frame of another size (the phone turned
    /// mid-run, before the hold was kept for a run) is left out rather than cropped to the first (Design/Phone-Hold.md).
    static func sameSizeIndices(_ sizes: [(Int, Int)]) -> [Int] {
        guard let first = sizes.first else { return [] }
        return sizes.indices.filter { sizes[$0] == first }
    }

    /// Pixel-by-pixel mean of aligned images, cropped to `extent`. Also used by LuckyImaging.
    static func average(_ aligned: [CIImage], extent: CGRect) -> CIImage? {
        guard !aligned.isEmpty else { return nil }
        // Mean: each frame's alpha set to 1/n, then summed. CIColorMatrix works on unpremultiplied
        // colour and Core Image premultiplies afterwards, so scaling alpha alone weights the colour by
        // 1/n; the sum then has colour = mean and alpha = 1. (Scaling colour too weighted it by 1/n²:
        // measured on a Mac, a 9-frame stack came out at a quarter of the brightness.)
        let w = 1 / CGFloat(aligned.count)
        var sum: CIImage?
        for image in aligned {
            let scaled = image.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: w),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            ])
            sum = sum.map { scaled.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: $0]) } ?? scaled
        }
        return sum?.cropped(to: extent)
    }

    /// Translation (pixels, full resolution) that moves `frame` onto `reference`; nil when it does not line up
    /// (FrameAlignment's gates). For the prototype tools; the app stacks with stack().
    static func alignment(of frame: CIImage, to reference: CIImage, context: CIContext = CIContext()) -> CGPoint? {
        guard let aligner = FrameAlignment.Aligner(reference: reference, context: context, windowSide: fineSide),
              case .lined(let s, _, _) = aligner.align(frame) else { return nil }
        return s
    }
}
