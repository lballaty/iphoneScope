//
// File: DigiScope/PhotoTools.swift
// Description: Image processing for captured photos (Core Image / ImageIO only, so it can be
//              tested on a Mac): sharpness scoring for bursts and stacks, encoding adjusted or
//              stacked photos with the original's metadata, and the review images sent to the remote.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-10 by Claude Opus 5.5 (iphonescope lead-7fdc9f): shared encode for stacks
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): cropped (aspect ratio, adjustments in the same encoding), encode with a crop and quality
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and sharpest from before the press (J11, PreRoll.swift)
//

import CoreImage
import ImageIO

enum PhotoTools {
    /// Decoded photo, rotated upright, with its origin at (0, 0).
    static func uprightImage(_ data: Data) -> CIImage? {
        guard let image = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return nil }
        let e = image.extent
        return image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
    }

    /// Higher = sharper. Average edge strength over the central half of the photo.
    static func sharpness(_ data: Data, context: CIContext) -> Float {
        guard let image = uprightImage(data) else { return 0 }
        return sharpness(image: image, context: context)
    }

    /// The same measure on an image already decoded (a live frame for "Sharpest from before the press", J11).
    static func sharpness(image source: CIImage, context: CIContext) -> Float {
        let s = source.extent
        let image = source.transformed(by: CGAffineTransform(translationX: -s.minX, y: -s.minY))
        let e = image.extent
        let centre = CGRect(x: e.width / 4, y: e.height / 4, width: e.width / 2, height: e.height / 2)
        let edges = image.cropped(to: centre)
            .applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 1.0])
        let average = edges.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: centre)])
        var pixel = [Float](repeating: 0, count: 4)
        context.render(average, toBitmap: &pixel, rowBytes: 16,
                       bounds: CGRect(x: average.extent.minX, y: average.extent.minY, width: 1, height: 1),
                       format: .RGBAf, colorSpace: nil)
        return pixel[0] + pixel[1] + pixel[2]
    }

    /// Re-encodes a processed photo with the picture adjustments applied, keeping its metadata.
    static func adjusted(_ data: Data, settings: PictureSettings, context: CIContext) -> Data? {
        guard !settings.isNeutral, let image = uprightImage(data) else { return nil }
        return encode(PictureFilter.apply(image, settings: settings, context: context),
                      likeOriginal: data, context: context)
    }

    /// A photo cropped to `rect` (upright pixels, origin top left; AspectCrop.photoRect), with the picture adjustments
    /// applied when `settings` is given and not neutral, encoded once in the original's file type at `quality` with the
    /// original's metadata (EXIF, TIFF, GPS; pixel sizes set to the crop). Nil when it cannot be made.
    static func cropped(_ data: Data, to rect: (x: Int, y: Int, width: Int, height: Int), settings: PictureSettings? = nil,
                        context: CIContext, quality: Double = 0.95) -> Data? {   // AspectCrop.encodeQuality
        guard var image = uprightImage(data) else { return nil }
        if let settings, !settings.isNeutral { image = PictureFilter.apply(image, settings: settings, context: context) }
        return encode(image, likeOriginal: data, context: context, cropTopLeft: rect, quality: quality)
    }

    /// Encodes an upright image (origin 0,0, same size as the original once upright) in the original's
    /// file type, with the original's metadata. Used for adjusted photos and for stacks. `cropTopLeft`: only that part
    /// (upright pixels, origin top left), with the EXIF pixel sizes set to it.
    static func encode(_ image: CIImage, likeOriginal data: Data, context: CIContext,
                       cropTopLeft: (x: Int, y: Int, width: Int, height: Int)? = nil, quality: Double = 0.9) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source),
              var properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let original = uprightImage(data)
        else { return nil }
        let colourSpace = original.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        var area = original.extent
        if let c = cropTopLeft {
            // Core Image's origin is bottom left.
            area = CGRect(x: CGFloat(c.x), y: original.extent.height - CGFloat(c.y + c.height),
                          width: CGFloat(c.width), height: CGFloat(c.height))
            guard area.width >= 1, area.height >= 1, original.extent.contains(area) else { return nil }
            if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                exif[kCGImagePropertyExifPixelXDimension] = c.width
                exif[kCGImagePropertyExifPixelYDimension] = c.height
                properties[kCGImagePropertyExifDictionary] = exif
            }
        }
        guard let cgImage = context.createCGImage(image, from: area, format: .RGBA8, colorSpace: colourSpace)
        else { return nil }

        // Orientation is already applied to the pixels.
        properties[kCGImagePropertyOrientation] = 1
        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }
        properties[kCGImagePropertyPixelWidth] = nil
        properties[kCGImagePropertyPixelHeight] = nil
        // Drop Apple's private maker notes: re-writing them produces a malformed MakerNotes block
        // (exiftool flags it). Standard EXIF/TIFF/GPS (what Photos shows) is kept.
        // (The damaged EXIF seen 2026-12-10 came from the camera's JPEG output, not from here;
        // capture now uses HEIC, see CameraModel.takePhoto.)
        properties[kCGImagePropertyMakerAppleDictionary] = nil
        properties[kCGImageDestinationLossyCompressionQuality] = quality

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// Review for the remote: [4-byte big-endian length][overview JPEG][centre crop JPEG].
    /// Overview is at most 1280 px on the long side; the centre crop is 1024 px square at full resolution.
    static func reviewPayload(_ data: Data, context: CIContext) -> Data? {
        guard let image = uprightImage(data),
              let colourSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let e = image.extent
        let scale = min(1, 1280 / max(e.width, e.height))
        let overview = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let side = min(1024, min(e.width, e.height))
        let x0 = ((e.width - side) / 2).rounded(), y0 = ((e.height - side) / 2).rounded()
        let centre = image.cropped(to: CGRect(x: x0, y: y0, width: side, height: side))
            .transformed(by: CGAffineTransform(translationX: -x0, y: -y0))
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        guard let o = context.jpegRepresentation(of: overview, colorSpace: colourSpace, options: [quality: 0.8]),
              let c = context.jpegRepresentation(of: centre, colorSpace: colourSpace, options: [quality: 0.85])
        else { return nil }
        var length = UInt32(o.count).bigEndian
        var payload = Data(bytes: &length, count: 4)
        payload.append(o)
        payload.append(c)
        return payload
    }
}
