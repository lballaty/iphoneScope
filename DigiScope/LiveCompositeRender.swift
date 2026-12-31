//
// File: DigiScope/LiveCompositeRender.swift
// Description: Watch a long exposure build up (J18, Design/Live-Long-Exposure.md): the preview render, Core Image and
//              ImageIO only so it is measured on a Mac (Tools/LiveComposite/LiveCompositeCheck). The accumulator's
//              picture scaled to 960 px (LiveCompositeRules), its mean measured as the stack measures its result (for the
//              self-check), the time it took; and a photo decoded straight at preview size (12-frame Stack).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18)
// Created: 2026-12-30
//

import CoreImage
import Foundation
import ImageIO
import QuartzCore

/// The preview render, any queue: the picture scaled to 960 px, its CGImage, its mean (the self-check's measure,
/// the same as the stack's own) and the time it took.
enum LiveCompositeRender {
    static func preview(_ image: CIImage, context: CIContext) -> (cg: CGImage, mean: Double, ms: Double)? {
        let started = CACurrentMediaTime()
        let e = image.extent
        guard e.width > 0, e.height > 0, !e.isInfinite else { return nil }
        let scale = LiveCompositeRules.previewScale(width: e.width, height: e.height)
        let size = LiveCompositeRules.previewSize(width: e.width, height: e.height)
        let small = image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = context.createCGImage(small, from: rect, format: .RGBA8, colorSpace: space) else { return nil }
        let mean = DarkFrames.measure(small.cropped(to: rect).transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25)), context: context).mean
        return (cg, mean, (CACurrentMediaTime() - started) * 1000)
    }

    /// A photo decoded at preview size (12-frame Stack: frames are not combined until the end), upright.
    static func decodeSmall(_ data: Data) -> CIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(LiveCompositeRules.previewLongSide),
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return CIImage(cgImage: cg)
    }
}
