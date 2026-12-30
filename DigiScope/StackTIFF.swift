//
// File: DigiScope/StackTIFF.swift
// Description: Stack with "RAW (DNG) too" on (Design/RAW-And-High-Resolution.md): the combined result written as a
//              16-bit TIFF (LZW, the reference frame's colour space and camera EXIF, upright), from the stack's
//              floating-point image before it is squeezed into the 8-bit photo. Averaging N frames adds about log2(N)/2
//              bits of real precision in the shadows, which an 8-bit HEIC throws away; the TIFF keeps it for stretching
//              star fields and faint detail later. A DNG of the result is not possible here (ImageIO cannot write DNG).
//              Checked on a Mac by Tools/RawCapture/StackTIFFCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
// Created: 2026-12-30
//

import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum StackTIFF {
    /// TIFF compression tag value for LZW (TIFF 6.0 section 13).
    static let lzw = 5

    /// The 16-bit TIFF of `image` (already upright), with the metadata of `original` (a camera HEIC/JPEG frame) when
    /// given. Returns nil when Core Image or ImageIO cannot make it (the caller logs and saves the photo anyway).
    static func encode(_ image: CIImage, likeOriginal original: Data?, context: CIContext) -> Data? {
        var properties: [CFString: Any] = [:]
        var colourSpace = CGColorSpace(name: CGColorSpace.displayP3)!
        if let original, let source = CGImageSourceCreateWithData(original as CFData, nil),
           let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            // Camera facts (EXIF, GPS, maker) kept; the pixel layout is the TIFF's own.
            for key in [kCGImagePropertyExifDictionary, kCGImagePropertyGPSDictionary] {
                if let v = p[key] { properties[key] = v }
            }
            if let decoded = CIImage(data: original), let cs = decoded.colorSpace, cs.model == .rgb { colourSpace = cs }
        }
        if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = Int(image.extent.width)
            exif[kCGImagePropertyExifPixelYDimension] = Int(image.extent.height)
            properties[kCGImagePropertyExifDictionary] = exif
        }
        properties[kCGImagePropertyOrientation] = 1
        properties[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFCompression: lzw,
                                                      kCGImagePropertyTIFFOrientation: 1,
                                                      kCGImagePropertyTIFFSoftware: "justScope stack"] as [CFString: Any]
        guard image.extent.width >= 1, image.extent.height >= 1,
              let cg = context.createCGImage(image, from: image.extent, format: .RGBA16, colorSpace: colourSpace) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.tiff.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, properties as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    /// Bits per sample and size of an encoded image (for the log and the checks).
    static func describe(_ data: Data) -> (bits: Int, width: Int, height: Int, type: String)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return nil }
        return ((p[kCGImagePropertyDepth] as? Int) ?? 0, (p[kCGImagePropertyPixelWidth] as? Int) ?? 0,
                (p[kCGImagePropertyPixelHeight] as? Int) ?? 0, (CGImageSourceGetType(source) as String?) ?? "?")
    }
}
