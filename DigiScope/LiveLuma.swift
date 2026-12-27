//
// File: DigiScope/LiveLuma.swift
// Description: One small upright grey copy of the live frame, made once per analysed frame straight from the camera's
//              own brightness (Y) plane and shared by the analyses that only need brightness (research 2026-12-27, live
//              analysis item 3): the eyepiece ring (120 px wide), the Armed trigger's grid (48 × 64 of the centre) and the
//              exposure histogram (240 px wide). Up to build 11 each of these ran its own Core Image render of the same
//              frame: a YCbCr → RGB conversion with colour matching, a GPU submit, a blocking read back to the CPU, then an
//              RGB → grey loop. Now: one vImage scale of the Y plane (no colour conversion, no GPU round trip), one
//              90° turn to the upright picture (the same turn as CIImage.oriented(.right)), and cheap box averages for
//              the smaller copies. The exposure warnings' per-colour clipping test reads the frame's own Y and CbCr
//              samples at the same grid (ExposureAnalysis.analyze(pixelBuffer:…)).
//              Video-range frames (16–235) are stretched to 0–255, and the camera's BT.709 tone curve is re-encoded as
//              sRGB's (one 256-entry table), so the numbers match what the Core Image path gave and the tuned thresholds
//              (ring, trigger, histogram) keep their meaning.
//              The four tone tables are built once and cached; a frame with any other tone curve (HLG, PQ, none) gets no
//              copy and the caller keeps the Core Image path, logging why once (review 2026-12-27).
//              Checked on a Mac against the Core Image path (Tools/LiveAnalysis/LiveLumaCheck): same orientation, grey
//              levels within a few steps, ring and trigger results unchanged, and the time per frame of both paths.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis)
// Created: 2026-12-27
//

import Accelerate
import CoreVideo
import Foundation

/// A grey picture: rows top first, 0...255.
struct LumaImage: Equatable {
    var pixels: [UInt8]
    var width: Int
    var height: Int
}

enum LiveLuma {
    /// The shared copy's width (portrait), the exposure histogram's width up to build 11.
    static let sharedWidth = 240

    /// The frame's tone curve, from its transfer-function attachment (review 2026-12-27): only the two curves the table
    /// knows are used; anything else (HLG, PQ, linear, a missing attachment) is `.unknown` and the caller keeps the Core
    /// Image path, whose colour matching handles every curve.
    enum Transfer: Equatable {
        case itu709, srgb
        case unknown(String)

        init(attachment: String?) {
            if attachment == kCVImageBufferTransferFunction_ITU_R_709_2 as String {
                self = .itu709
            } else if attachment == kCVImageBufferTransferFunction_sRGB as String {
                self = .srgb
            } else {
                self = .unknown(attachment ?? "none")
            }
        }

        static func of(_ pb: CVPixelBuffer) -> Transfer {
            Transfer(attachment: CVBufferCopyAttachment(pb, kCVImageBufferTransferFunctionKey, nil) as? String)
        }
    }

    /// Why a frame gets no copy from its Y plane (the caller then uses Core Image and logs the reason once).
    static func unsupportedReason(_ pb: CVPixelBuffer) -> String? {
        let format = CVPixelBufferGetPixelFormatType(pb)
        guard format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              CVPixelBufferIsPlanar(pb) else { return "pixel format \(format) is not 4:2:0 YCbCr" }
        if case .unknown(let name) = Transfer.of(pb) { return "tone curve \(name) is not BT.709 or sRGB" }
        return nil
    }

    /// The frame's Y plane scaled and turned upright (portrait, as CIImage.oriented(.right) shows it), `width` px wide.
    /// Nil for a frame that is not 4:2:0 YCbCr (the camera's own format) or whose tone curve is not BT.709 or sRGB
    /// (`unsupportedReason`): the caller keeps the Core Image path for it.
    static func upright(_ pb: CVPixelBuffer, width: Int = sharedWidth) -> LumaImage? {
        let format = CVPixelBufferGetPixelFormatType(pb)
        let fullRange = format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        guard fullRange || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, CVPixelBufferIsPlanar(pb) else { return nil }
        let transfer = Transfer.of(pb)
        if case .unknown = transfer { return nil }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return nil }
        let sensorW = CVPixelBufferGetWidthOfPlane(pb, 0), sensorH = CVPixelBufferGetHeightOfPlane(pb, 0)
        guard sensorW > 1, sensorH > 1, width > 1 else { return nil }
        // Upright: width comes from the sensor's height, height from its width.
        let outW = width, outH = max(1, Int((Double(sensorW) * Double(width) / Double(sensorH)).rounded()))
        var src = vImage_Buffer(data: base, height: vImagePixelCount(sensorH), width: vImagePixelCount(sensorW),
                                rowBytes: CVPixelBufferGetBytesPerRowOfPlane(pb, 0))
        // Scaled, still lying down (sensor layout): outH wide, outW high.
        var lying = [UInt8](repeating: 0, count: outH * outW)
        var upright = [UInt8](repeating: 0, count: outW * outH)
        let ok = lying.withUnsafeMutableBytes { lyingBytes -> Bool in
            var mid = vImage_Buffer(data: lyingBytes.baseAddress, height: vImagePixelCount(outW), width: vImagePixelCount(outH), rowBytes: outH)
            guard vImageScale_Planar8(&src, &mid, nil, vImage_Flags(kvImageNoFlags)) == kvImageNoError else { return false }
            return upright.withUnsafeMutableBytes { upBytes -> Bool in
                var dst = vImage_Buffer(data: upBytes.baseAddress, height: vImagePixelCount(outH), width: vImagePixelCount(outW), rowBytes: outW)
                return vImageRotate90_Planar8(&mid, &dst, UInt8(kRotate90DegreesClockwise), 0, vImage_Flags(kvImageNoFlags)) == kvImageNoError
            }
        }
        guard ok else { return nil }
        // The table is built once per (range, curve) and reused (review 2026-12-27: it was rebuilt, 256 pow() pairs, on
        // every copy).
        let table = cachedTable(fullRange: fullRange, srgbTransfer: transfer == .srgb)
        table.withUnsafeBufferPointer { tab in
            for i in upright.indices { upright[i] = tab[Int(upright[i])] }
        }
        return LumaImage(pixels: upright, width: outW, height: outH)
    }

    /// The four tone tables (video/full range × BT.709/sRGB), each built once on first use (Swift initialises static
    /// lets once, thread-safely).
    private static let tables: [[UInt8]] = [
        toneTable(fullRange: false, srgbTransfer: false), toneTable(fullRange: false, srgbTransfer: true),
        toneTable(fullRange: true, srgbTransfer: false), toneTable(fullRange: true, srgbTransfer: true),
    ]

    /// The cached table for a frame's range and curve.
    static func cachedTable(fullRange: Bool, srgbTransfer: Bool) -> [UInt8] {
        tables[(fullRange ? 2 : 0) + (srgbTransfer ? 1 : 0)]
    }

    /// The table turning the Y plane's values into the sRGB-encoded grey Core Image gave (its colour matching): a
    /// video-range frame (16–235) is stretched to 0–255, and the camera's BT.709 tone curve is re-encoded as sRGB's
    /// (Mac check: without it the copy read about 7 levels brighter in the mid-tones than Core Image's, which moved
    /// the trigger grid and the histogram). A frame already in sRGB's curve is only stretched.
    static func toneTable(fullRange: Bool, srgbTransfer: Bool) -> [UInt8] {
        (0..<256).map { v -> UInt8 in
            var e = Double(v) / 255
            if !fullRange { e = (Double(v) - 16) / 219 }
            e = max(0, min(1, e))
            guard !srgbTransfer else { return UInt8((e * 255).rounded()) }
            // BT.709 back to linear light, then sRGB's encoding.
            let linear = e < 0.081 ? e / 4.5 : pow((e + 0.099) / 1.099, 1 / 0.45)
            let s = linear <= 0.0031308 ? 12.92 * linear : 1.055 * pow(linear, 1 / 2.4) - 0.055
            return UInt8(max(0, min(255, (s * 255).rounded())))
        }
    }

    /// Half the size by 2 × 2 averages (the ring's 120 px copy from the shared 240 px one).
    static func halved(_ img: LumaImage) -> LumaImage {
        let w = img.width / 2, h = img.height / 2
        var out = [UInt8](repeating: 0, count: w * h)
        img.pixels.withUnsafeBufferPointer { p in
            for y in 0..<h {
                let r0 = 2 * y * img.width, r1 = r0 + img.width
                for x in 0..<w {
                    let s = Int(p[r0 + 2 * x]) + Int(p[r0 + 2 * x + 1]) + Int(p[r1 + 2 * x]) + Int(p[r1 + 2 * x + 1])
                    out[y * w + x] = UInt8((s + 2) / 4)
                }
            }
        }
        return LumaImage(pixels: out, width: w, height: h)
    }

    /// The middle `fraction` of the picture (each way) averaged into `gridWidth` × `gridHeight` cells, 0...1 (the Armed
    /// trigger's grid, SceneMotionDetector.grid). Each cell is the mean of the pixels it covers (area average).
    static func centreGrid(_ img: LumaImage, fraction: Double, gridWidth: Int, gridHeight: Int) -> [Float] {
        let cw = Double(img.width) * fraction, ch = Double(img.height) * fraction
        let x0 = (Double(img.width) - cw) / 2, y0 = (Double(img.height) - ch) / 2
        var grid = [Float](repeating: 0, count: gridWidth * gridHeight)
        for gy in 0..<gridHeight {
            let ya = y0 + ch * Double(gy) / Double(gridHeight), yb = y0 + ch * Double(gy + 1) / Double(gridHeight)
            for gx in 0..<gridWidth {
                let xa = x0 + cw * Double(gx) / Double(gridWidth), xb = x0 + cw * Double(gx + 1) / Double(gridWidth)
                grid[gy * gridWidth + gx] = Float(areaMean(img, xa, xb, ya, yb) / 255)
            }
        }
        return grid
    }

    /// Mean of the pixels covering [xa, xb) × [ya, yb), each weighted by how much of it is covered.
    static func areaMean(_ img: LumaImage, _ xa: Double, _ xb: Double, _ ya: Double, _ yb: Double) -> Double {
        var sum = 0.0, weight = 0.0
        var y = Int(ya.rounded(.down))
        while Double(y) < yb, y < img.height {
            let wy = min(yb, Double(y + 1)) - max(ya, Double(y))
            var x = Int(xa.rounded(.down))
            while Double(x) < xb, x < img.width {
                let wx = min(xb, Double(x + 1)) - max(xa, Double(x))
                if wx > 0, wy > 0, x >= 0, y >= 0 { sum += Double(img.pixels[y * img.width + x]) * wx * wy; weight += wx * wy }
                x += 1
            }
            y += 1
        }
        return weight > 0 ? sum / weight : 0
    }
}
