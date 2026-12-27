//
// File: DigiScope/ExposureAnalysis.swift
// Description: Brightness histogram and blown-highlight mask for the exposure warnings.
//              Works on a small (240 px wide) copy of a frame so it is cheap enough to run
//              several times a second.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis):
//              analyze(pixelBuffer:luma:circle:) for the camera phone: histogram from the shared grey copy (LiveLuma),
//              clipping from the frame's own Y and CbCr samples; no Core Image render (research live analysis item 3)
//

import CoreGraphics
import CoreImage
import CoreVideo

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

    /// The camera phone's version (research 2026-12-27, live analysis item 3): the histogram from the frame's shared
    /// upright grey copy (LiveLuma.upright, the same 240 px width as before), and the clipping test from the frame's
    /// own Y and CbCr samples at the same grid, turned to colour per sample (BT.709, or BT.601 when the frame says so),
    /// so a colour blown in one channel only still counts, as before. Point samples rather than an average, so a small
    /// blown highlight is not averaged away. No Core Image render, colour matching or GPU read back.
    static func analyze(pixelBuffer pb: CVPixelBuffer, luma: LumaImage, circle: Circle? = nil) -> ExposureAnalysis? {
        let width = luma.width, height = luma.height
        guard width > 1, height > 1, CVPixelBufferIsPlanar(pb), CVPixelBufferGetPlaneCount(pb) >= 2 else { return nil }
        let format = CVPixelBufferGetPixelFormatType(pb)
        let fullRange = format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        guard fullRange || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange else { return nil }
        let matrix = CVBufferCopyAttachment(pb, kCVImageBufferYCbCrMatrixKey, nil) as? String
        let bt601 = matrix == (kCVImageBufferYCbCrMatrix_ITU_R_601_4 as String)
        let (kr, kgCb, kgCr, kb) = bt601 ? (1.402, 0.344136, 0.714136, 1.772) : (1.5748, 0.187324, 0.468124, 1.8556)
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let yBase = CVPixelBufferGetBaseAddressOfPlane(pb, 0)?.assumingMemoryBound(to: UInt8.self),
              let cBase = CVPixelBufferGetBaseAddressOfPlane(pb, 1)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let sensorW = CVPixelBufferGetWidthOfPlane(pb, 0), sensorH = CVPixelBufferGetHeightOfPlane(pb, 0)
        let yRow = CVPixelBufferGetBytesPerRowOfPlane(pb, 0), cRow = CVPixelBufferGetBytesPerRowOfPlane(pb, 1)
        let cW = CVPixelBufferGetWidthOfPlane(pb, 1), cH = CVPixelBufferGetHeightOfPlane(pb, 1)

        var counts = [Int](repeating: 0, count: bins)
        let rowBytes = width * 4
        var mask = [UInt8](repeating: 0, count: rowBytes * height)
        var clipped = 0, counted = 0
        let cx = (circle?.centreX ?? 0) * Double(width), cy = (circle?.centreY ?? 0) * Double(height)
        let rr = (circle?.radius ?? 0) * Double(height) * 0.97
        // Upright (x, y) is the sensor's column y and row (width − 1 − x), scaled (the turn in LiveLuma.upright).
        let colScale = Double(sensorW) / Double(height), rowScale = Double(sensorH) / Double(width)
        for y in 0..<height {
            let sx = min(sensorW - 1, Int((Double(y) + 0.5) * colScale))
            for x in 0..<width {
                if circle != nil {
                    let dx = Double(x) - cx, dy = Double(y) - cy
                    if dx * dx + dy * dy > rr * rr { continue }
                }
                counted += 1
                counts[min(bins - 1, Int(luma.pixels[y * width + x]) * bins / 256)] += 1
                let sy = min(sensorH - 1, Int((Double(width - 1 - x) + 0.5) * rowScale))
                var yv = Double(yBase[sy * yRow + sx])
                let ci = min(cH - 1, sy / 2) * cRow + min(cW - 1, sx / 2) * 2
                var cb = Double(cBase[ci]) - 128, cr = Double(cBase[ci + 1]) - 128
                if !fullRange { yv = (yv - 16) * 255 / 219; cb *= 255.0 / 224; cr *= 255.0 / 224 }
                let r = yv + kr * cr, g = yv - kgCb * cb - kgCr * cr, b = yv + kb * cb
                if r >= 250 || g >= 250 || b >= 250 {
                    clipped += 1
                    let i = (y * width + x) * 4
                    mask[i] = 205
                    mask[i + 3] = 205
                }
            }
        }
        let peak = Float(counts.max() ?? 1)
        let histogram = counts.map { peak > 0 ? Float($0) / peak : 0 }
        let maskImage: CGImage? = clipped == 0 ? nil : {
            guard let provider = CGDataProvider(data: Data(mask) as CFData),
                  let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                           bytesPerRow: rowBytes, space: space,
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }()
        return ExposureAnalysis(histogram: histogram, clippedFraction: Float(clipped) / Float(max(1, counted)), clipMask: maskImage)
    }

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
