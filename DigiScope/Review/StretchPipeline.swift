//
// File: DigiScope/Review/StretchPipeline.swift
// Description: Stretch for faint star stacks (E8, Design/Stretch.md): the Core Image side, ImageIO and Core Image only
//              so it is checked on a Mac against StretchMath's reference (Tools/ReviewMeasurements/StretchCheck).
//              The picture is taken into the stretch's domain (the file's encoded samples for HEIC/JPEG, linear for the
//              16-bit TIFF), flattened by the background map (bilinear, subtracted), clamped at 0, sent through the curve
//              (CIColorCurves, 4096 entries) and back. The histogram and the background map come from one copy at most
//              1024 px long. The copy is written as a new HEIC with the original's metadata, orientation 1, its pixel
//              size, and the setup record's `stretch` field.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, E8)
// Created: 2026-12-30
//

import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum StretchPipeline {
    /// Working space that leaves values as they are (no tone curve): the stretch's domain values pass through it.
    static let passThrough = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!

    /// Into the stretch's domain: encoded samples (sRGB tone curve; Display P3 has the same curve) or linear.
    static func toDomain(_ image: CIImage, linear: Bool) -> CIImage {
        linear ? image : image.applyingFilter("CILinearToSRGBToneCurve")
    }

    static func fromDomain(_ image: CIImage, linear: Bool) -> CIImage {
        linear ? image : image.applyingFilter("CISRGBToneCurveToLinear")
    }

    /// The analysis copy (at most 1024 px long), in the domain, as interleaved RGB rows top first.
    static func analysisCopy(_ image: CIImage, linear: Bool, context: CIContext) -> (rgb: [Float], width: Int, height: Int)? {
        let e = image.extent
        guard e.width > 0, e.height > 0 else { return nil }
        let scale = min(1, StretchMath.analysisLongSide / max(e.width, e.height))
        let w = max(1, Int((e.width * scale).rounded())), h = max(1, Int((e.height * scale).rounded()))
        let small = toDomain(image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
            .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1]), linear: linear)
        var rgba = [Float](repeating: 0, count: w * h * 4)
        context.render(small, toBitmap: &rgba, rowBytes: w * 16, bounds: CGRect(x: 0, y: 0, width: w, height: h),
                       format: .RGBAf, colorSpace: passThrough)
        var rgb = [Float](repeating: 0, count: w * h * 3)
        for i in 0..<(w * h) { rgb[i * 3] = rgba[i * 4]; rgb[i * 3 + 1] = rgba[i * 4 + 1]; rgb[i * 3 + 2] = rgba[i * 4 + 2] }
        return (rgb, w, h)
    }

    /// Auto from the analysis copy's histogram (after flattening when it is on).
    static func auto(copy: (rgb: [Float], width: Int, height: Int), map: StretchMath.BackgroundMap?, flatten: Double)
        -> (params: StretchParams, median: Double, madN: Double) {
        var rgb = copy.rgb
        if flatten > 0, let map {
            for y in 0..<copy.height { for x in 0..<copy.width {
                let off = map.offset(u: (Double(x) + 0.5) / Double(copy.width), v: (Double(y) + 0.5) / Double(copy.height), amount: flatten)
                for c in 0..<3 { let k = (y * copy.width + x) * 3 + c; rgb[k] = max(0, rgb[k] - off[c]) }
            } }
        }
        return StretchMath.auto(histogram: StretchMath.histogram(luminance: StretchMath.luminance(rgb: rgb)), flatten: flatten)
    }

    /// The stretch on a picture (any size; `map` from its analysis copy, used when flatten > 0).
    static func apply(_ params: StretchParams, to image: CIImage, linear: Bool, map: StretchMath.BackgroundMap?) -> CIImage {
        let p = params.clamped
        let extent = image.extent
        var d = toDomain(image, linear: linear)
        if p.flatten > 0, let map {
            var px = [Float](repeating: 1, count: map.width * map.height * 4)
            for k in 0..<(map.width * map.height) {
                for c in 0..<3 { px[k * 4 + c] = Float(p.flatten) * (map.values[k * 3 + c] - map.median[c]) }
            }
            let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
            let offsets = CIImage(bitmapData: data, bytesPerRow: map.width * 16,
                                  size: CGSize(width: map.width, height: map.height), format: .RGBAf, colorSpace: passThrough)
            // Cell centres at (i + 0.5) x cell size: a plain scale of the cell picture puts them there; the sampler is
            // bilinear, and the clamp repeats the edge cells as StretchMath.BackgroundMap.sample does.
            let sx = extent.width / CGFloat(map.width), sy = extent.height / CGFloat(map.height)
            let scaled = offsets.clampedToExtent()
                .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                .transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
                .cropped(to: extent)
            d = scaled.applyingFilter("CISubtractBlendMode", parameters: [kCIInputBackgroundImageKey: d])
                .applyingFilter("CIColorClamp", parameters: [
                    "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputMaxComponents": CIVector(x: 64, y: 64, z: 64, w: 1),
                ])
                .cropped(to: extent)
        }
        let lut = StretchMath.lut(p)
        var triplets = [Float](repeating: 0, count: lut.count * 3)
        for (i, v) in lut.enumerated() { triplets[i * 3] = v; triplets[i * 3 + 1] = v; triplets[i * 3 + 2] = v }
        let curves = triplets.withUnsafeBufferPointer { Data(buffer: $0) }
        d = d.applyingFilter("CIColorCurves", parameters: [
            "inputCurvesData": curves,
            "inputCurvesDomain": CIVector(x: 0, y: 1),
            "inputColorSpace": passThrough,
        ])
        return fromDomain(d, linear: linear).cropped(to: extent)
    }

    /// The stretched copy as HEIC with `metadataSource`'s metadata (setup record, caption, GPS, camera data),
    /// orientation 1, its own pixel size, and the setup record's `stretch` field. 16 bits a channel are handed to
    /// ImageIO when `deep` (a 16-bit TIFF source); the file's own depth is read back and returned.
    static func encode(_ image: CIImage, params: StretchParams, metadataSource: Data?, colorSpace: CGColorSpace?, deep: Bool,
                       context: CIContext) throws -> (data: Data, width: Int, height: Int, depth: Int) {
        let space = colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let cg = context.createCGImage(image, from: image.extent, format: deep ? .RGBA16 : .RGBA8, colorSpace: space) else {
            throw ReviewRenderError.draw("The stretched photo couldn't be drawn (\(Int(image.extent.width))x\(Int(image.extent.height))).")
        }
        let metadata = metadataSource.flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
            .flatMap { CGImageSourceCopyMetadataAtIndex($0, 0, nil) }
            .flatMap { CGImageMetadataCreateMutableCopy($0) } ?? CGImageMetadataCreateMutable()
        func set(_ dictionary: CFString, _ key: CFString, _ value: Int) {
            _ = CGImageMetadataSetValueMatchingImageProperty(metadata, dictionary, key, value as CFNumber)
        }
        set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation, 1)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifPixelXDimension, cg.width)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifPixelYDimension, cg.height)
        var error: Unmanaged<CFError>?
        if CGImageMetadataRegisterNamespaceForPrefix(metadata, SetupRecord.namespace as CFString, SetupRecord.prefix as CFString, &error) {
            CGImageMetadataSetValueWithPath(metadata, nil, "\(SetupRecord.prefix):stretch" as CFString, params.text as CFString)
        }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.heic.identifier as CFString, 1, nil) else {
            throw ReviewRenderError.write("No HEIC writer.")
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92, kCGImagePropertyOrientation: 1]
        CGImageDestinationAddImageAndMetadata(dest, cg, metadata, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ReviewRenderError.write("Writing the HEIC copy failed.") }
        let data = out as Data
        let depth = CGImageSourceCreateWithData(data as CFData, nil)
            .flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }?[kCGImagePropertyDepth] as? Int ?? 8
        return (data, cg.width, cg.height, depth)
    }
}
