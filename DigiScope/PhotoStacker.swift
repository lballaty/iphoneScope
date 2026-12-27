//
// File: DigiScope/PhotoStacker.swift
// Description: Stack mode: combines a series of photos of a still subject into one with much less
//              grain. Drops the blurriest frames, aligns the rest to the sharpest (Vision
//              translational registration, coarse on a downscaled frame then fine on a full-resolution
//              centre crop), rejects frames that moved too far, and averages them in Core Image.
//              Core Image + Vision only, so it can be tested on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
//

import CoreImage
import Vision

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
        /// Frames combined unshifted because the motion sensor saw the phone still (the picture had too little detail).
        var unshifted = 0
    }

    /// Long side used for the coarse alignment pass.
    private static let coarseLongSide: CGFloat = 1024
    /// Side of the full-resolution centre crop used for the fine alignment pass.
    private static let fineSide: CGFloat = 1024
    /// Frames shifted further than this fraction of the width are left out (scope was bumped).
    private static let maxShiftFraction: CGFloat = 0.05

    /// frames: upright images of equal size (origin 0,0). scores: sharpness per frame (higher = sharper).
    /// keep: how many of the sharpest frames to try to average. still: per frame, whether the motion sensor saw the
    /// phone still while it was taken (nil: not known).
    /// A frame that does not line up is replaced by the next sharpest (plan B6): stacks of low-detail scenes merged
    /// only 1–6 of 9 when the sharpest frames failed, though spare frames were in memory. When the picture still
    /// can't be lined up but the sensor saw the phone still and the frames that did line up barely moved, a still
    /// frame is combined where it is.
    static func stack(_ frames: [CIImage], scores: [Float], keep: Int, still: [Bool]? = nil) -> Result? {
        guard !frames.isEmpty, frames.count == scores.count else { return nil }
        let order = frames.indices.sorted { scores[$0] > scores[$1] }
        let target = min(frames.count, max(1, keep))
        let refIndex = order[0]
        let reference = frames[refIndex]
        let extent = reference.extent

        var aligned: [CIImage] = [reference]
        var shifts: [CGPoint] = [.zero]
        var usedSet: Set<Int> = [refIndex]
        let filled = AlignmentFallback.fill(order: Array(order.dropFirst()), target: target - 1) { i in
            let frame = frames[i]
            guard frame.extent.size == extent.size,
                  let shift = alignment(of: frame, to: reference),
                  abs(shift.x) <= extent.width * maxShiftFraction,
                  abs(shift.y) <= extent.width * maxShiftFraction
            else { return false }
            aligned.append(frame
                .transformed(by: CGAffineTransform(translationX: shift.x, y: shift.y))
                .clampedToExtent()
                .cropped(to: extent))
            shifts.append(shift)
            usedSet.insert(i)
            return true
        }
        let fromSpares = filled.kept.filter { order.firstIndex(of: $0)! >= target }.count

        // Sensor-still frames, combined where they are, only while the lined-up frames show the picture barely moving.
        var unshifted = 0
        if aligned.count < target, let still, still.count == frames.count,
           Self.medianShift(shifts.dropFirst()) <= stillShiftLimit {
            for i in order where !usedSet.contains(i) && still[i] && frames[i].extent.size == extent.size {
                guard aligned.count < target else { break }
                aligned.append(frames[i])
                shifts.append(.zero)
                usedSet.insert(i)
                unshifted += 1
            }
        }

        guard let mean = average(aligned, extent: extent) else { return nil }
        return Result(image: mean, reference: refIndex, used: aligned.count,
                      dropped: frames.count - aligned.count, shifts: shifts,
                      fromSpares: fromSpares, unshifted: unshifted)
    }

    /// The lined-up frames moved at most this much (median, pixels) for still frames to be combined unshifted.
    static let stillShiftLimit: CGFloat = 2

    /// Median length of the shifts (0 when there are none: only the reference lined up).
    static func medianShift<S: Sequence>(_ shifts: S) -> CGFloat where S.Element == CGPoint {
        let lengths = shifts.map { hypot($0.x, $0.y) }.sorted()
        return lengths.isEmpty ? 0 : lengths[lengths.count / 2]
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

    /// Translation (pixels, full resolution) that moves `frame` onto `reference`; nil if Vision fails.
    static func alignment(of frame: CIImage, to reference: CIImage) -> CGPoint? {
        let extent = reference.extent
        // Coarse: whole frame, downscaled.
        let scale = min(1, coarseLongSide / max(extent.width, extent.height))
        let small = CGAffineTransform(scaleX: scale, y: scale)
        guard let coarse = register(frame.transformed(by: small), onto: reference.transformed(by: small))
        else { return nil }
        let coarseShift = CGPoint(x: coarse.x / scale, y: coarse.y / scale)

        // Fine: full-resolution centre crop, after applying the coarse shift.
        let side = min(fineSide, extent.width, extent.height)
        let crop = CGRect(x: extent.midX - side / 2, y: extent.midY - side / 2, width: side, height: side)
        let moved = frame.transformed(by: CGAffineTransform(translationX: coarseShift.x, y: coarseShift.y))
            .clampedToExtent().cropped(to: crop)
        let toOrigin = CGAffineTransform(translationX: -crop.minX, y: -crop.minY)
        let fine = register(moved.transformed(by: toOrigin), onto: reference.cropped(to: crop).transformed(by: toOrigin))
            ?? .zero
        return CGPoint(x: coarseShift.x + fine.x, y: coarseShift.y + fine.y)
    }

    /// Vision translational registration: the shift to apply to `floating` so it lines up with `reference`.
    private static func register(_ floating: CIImage, onto reference: CIImage) -> CGPoint? {
        let request = VNTranslationalImageRegistrationRequest(targetedCIImage: floating, options: [:])
        let handler = VNImageRequestHandler(ciImage: reference, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = request.results?.first else { return nil }
        let t = observation.alignmentTransform
        return CGPoint(x: t.tx, y: t.ty)
    }
}
