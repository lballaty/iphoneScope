//
// File: DigiScope/HazeFilter.swift
// Description: Haze reduction for distant subjects (sea haze, humidity, mist).
//              1. Removes the veil: measures how far each colour's darkest tones have been lifted
//                 and pulls them back down (also reduces the blue cast of sea haze).
//              2. Restores large-scale local contrast (wide, gentle unsharp mask).
//              3. Adds a little colour (vibrance).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import CoreImage

enum HazeLevel: String, Codable, CaseIterable {
    case off = "Off"
    case low = "Low"
    case high = "High"

    // Tuned on a real hazy landscape: stronger local contrast or a wider radius left dark halos
    // around bright water; more vibrance turned distant hills blue.
    fileprivate var veilStrength: CGFloat { self == .high ? 0.9 : 0.6 }
    fileprivate var contrast: Double { self == .high ? 0.26 : 0.18 }
    fileprivate var vibrance: Double { self == .high ? 0.12 : 0.06 }
}

enum HazeFilter {
    /// Returns the image with haze reduced; unchanged when level is .off.
    /// `black`: the image's black levels if already measured (video reuses them for several frames).
    static func apply(_ image: CIImage, level: HazeLevel, context: CIContext,
                      black measured: BlackLevels? = nil, edgeProtection: Double = 0) -> CIImage {
        guard level != .off else { return image }
        let extent = image.extent
        let black = measured ?? blackLevels(of: image, context: context)

        // Work in gamma-encoded space so the black levels (measured in sRGB) line up.
        var out = image.applyingFilter("CILinearToSRGBToneCurve")
        let s = level.veilStrength
        func vector(_ b: CGFloat, _ index: Int) -> CIVector {
            let lift = min(b * s, 0.35)
            let gain = 1 / (1 - lift)
            var v: [CGFloat] = [0, 0, 0, 0]
            v[index] = gain
            return CIVector(x: v[0], y: v[1], z: v[2], w: v[3])
        }
        func bias(_ b: CGFloat) -> CGFloat {
            let lift = min(b * s, 0.35)
            return -lift / (1 - lift)
        }
        out = out.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": vector(black.r, 0),
            "inputGVector": vector(black.g, 1),
            "inputBVector": vector(black.b, 2),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias(black.r), y: bias(black.g), z: bias(black.b), w: 0),
        ])
        out = out.applyingFilter("CIColorClamp")
        out = out.applyingFilter("CISRGBToneCurveToLinear")

        // Large-radius, low-intensity unsharp mask = local contrast ("clarity").
        let radius = max(extent.width, extent.height) * 0.01
        let contrast = out.clampedToExtent()
            .applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: radius, kCIInputIntensityKey: level.contrast])
            .cropped(to: extent)
        let protected = EdgeProtection.limit(contrast, reference: out, strength: edgeProtection)
        return protected.applyingFilter("CIVibrance", parameters: ["inputAmount": level.vibrance])
    }

    /// Per-channel brightness (0...1, sRGB) below which the darkest 0.5% of pixels fall.
    typealias BlackLevels = (r: CGFloat, g: CGFloat, b: CGFloat)

    /// Measuring needs a small render read back to the CPU, the slow part of haze reduction.
    static func blackLevels(of image: CIImage, context: CIContext) -> BlackLevels {
        let extent = image.extent
        guard extent.width > 1, extent.height > 1 else { return (0, 0, 0) }
        let width = 256
        let scale = CGFloat(width) / extent.width
        let height = max(1, Int((extent.height * scale).rounded()))
        let small = image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        context.render(small, toBitmap: &pixels, rowBytes: width * 4,
                       bounds: CGRect(x: 0, y: 0, width: width, height: height),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        var hist = [[Int]](repeating: [Int](repeating: 0, count: 256), count: 3)
        var i = 0
        while i < pixels.count {
            hist[0][Int(pixels[i])] += 1
            hist[1][Int(pixels[i + 1])] += 1
            hist[2][Int(pixels[i + 2])] += 1
            i += 4
        }
        let threshold = max(1, width * height / 200)
        func percentile(_ h: [Int]) -> CGFloat {
            var sum = 0
            for (value, count) in h.enumerated() {
                sum += count
                if sum >= threshold { return CGFloat(value) / 255 }
            }
            return 0
        }
        return (percentile(hist[0]), percentile(hist[1]), percentile(hist[2]))
    }
}
