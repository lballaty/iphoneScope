//
// File: DigiScope/ExposureAnalysis.swift
// Description: Brightness histogram and blown-highlight mask for the exposure warnings.
//              Works on a small (240 px wide) copy of a frame so it is cheap enough to run
//              several times a second.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import CoreGraphics
import CoreImage

struct ExposureAnalysis {
    static let bins = 64

    /// Brightness distribution, dark → bright, scaled so the tallest bin is 1.
    var histogram: [Float]
    /// Share of pixels with at least one colour channel blown out (0...1).
    var clippedFraction: Float
    /// Red, semi-transparent where highlights are blown; same aspect as the analysed image.
    var clipMask: CGImage?

    /// The eyepiece's image circle (EyepieceRing.swift): centre as fractions of the frame, radius as a fraction of its
    /// height. Pixels outside it are not counted (the black edge is not part of the picture).
    struct Circle { var centreX: Double, centreY: Double, radius: Double }

    static func analyze(_ image: CIImage, context: CIContext, width: Int = 240, circle: Circle? = nil) -> ExposureAnalysis? {
        let extent = image.extent
        guard extent.width > 1, extent.height > 1 else { return nil }
        let scale = CGFloat(width) / extent.width
        let height = max(1, Int((extent.height * scale).rounded()))
        let small = image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rowBytes = width * 4
        var pixels = [UInt8](repeating: 0, count: rowBytes * height)
        // Rows come out top-first (verified), so the mask below is upright.
        context.render(small, toBitmap: &pixels, rowBytes: rowBytes,
                       bounds: CGRect(x: 0, y: 0, width: width, height: height),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))

        var counts = [Int](repeating: 0, count: bins)
        var mask = [UInt8](repeating: 0, count: rowBytes * height)
        var clipped = 0
        var counted = 0
        let cx = (circle?.centreX ?? 0) * Double(width), cy = (circle?.centreY ?? 0) * Double(height)
        let rr = (circle?.radius ?? 0) * Double(height) * 0.97
        var i = 0
        while i < pixels.count {
            if circle != nil {
                let p = i / 4, x = Double(p % width), y = Double(p / width)
                if (x - cx) * (x - cx) + (y - cy) * (y - cy) > rr * rr { i += 4; continue }
            }
            counted += 1
            let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
            let luma = (r * 54 + g * 183 + b * 19) >> 8   // Rec. 709 weights
            counts[min(bins - 1, luma * bins / 256)] += 1
            if r >= 250 || g >= 250 || b >= 250 {
                clipped += 1
                // Premultiplied red at ~80% opacity.
                mask[i] = 205
                mask[i + 3] = 205
            }
            i += 4
        }

        let peak = Float(counts.max() ?? 1)
        let histogram = counts.map { peak > 0 ? Float($0) / peak : 0 }
        let total = Float(max(1, counted))
        let maskImage: CGImage? = clipped == 0 ? nil : {
            guard let provider = CGDataProvider(data: Data(mask) as CFData),
                  let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                           bytesPerRow: rowBytes, space: space,
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }()
        return ExposureAnalysis(histogram: histogram, clippedFraction: Float(clipped) / total, clipMask: maskImage)
    }
}
