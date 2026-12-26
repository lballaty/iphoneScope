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
    }

    /// Long side used for the coarse alignment pass.
    private static let coarseLongSide: CGFloat = 1024
    /// Side of the full-resolution centre crop used for the fine alignment pass.
    private static let fineSide: CGFloat = 1024
    /// Frames shifted further than this fraction of the width are left out (scope was bumped).
    private static let maxShiftFraction: CGFloat = 0.05

    /// frames: upright images of equal size (origin 0,0). scores: sharpness per frame (higher = sharper).
    /// keep: how many of the sharpest frames to try to average.
    static func stack(_ frames: [CIImage], scores: [Float], keep: Int) -> Result? {
        guard !frames.isEmpty, frames.count == scores.count else { return nil }
        let order = frames.indices.sorted { scores[$0] > scores[$1] }
        let chosen = Array(order.prefix(max(1, keep)))
        let refIndex = chosen[0]
        let reference = frames[refIndex]
        let extent = reference.extent

        var aligned: [CIImage] = [reference]
        var shifts: [CGPoint] = [.zero]
        for i in chosen.dropFirst() {
            let frame = frames[i]
            guard frame.extent.size == extent.size,
                  let shift = alignment(of: frame, to: reference),
                  abs(shift.x) <= extent.width * maxShiftFraction,
                  abs(shift.y) <= extent.width * maxShiftFraction
            else { continue }
            aligned.append(frame
                .transformed(by: CGAffineTransform(translationX: shift.x, y: shift.y))
                .clampedToExtent()
                .cropped(to: extent))
            shifts.append(shift)
        }

        guard let mean = average(aligned, extent: extent) else { return nil }
        return Result(image: mean, reference: refIndex, used: aligned.count,
                      dropped: frames.count - aligned.count, shifts: shifts)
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
