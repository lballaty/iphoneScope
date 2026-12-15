//
// File: DigiScope/Review/ReviewRenderer.swift
// Description: Full-size rendering of a review edit to the file PhotoKit stores as the photo's new version.
//              Keeps the photo's whole metadata (XMP setup record, caption, location, camera data), with the
//              orientation set upright and the pixel size updated, because the pixels are now upright and
//              may be cropped. Core Image and ImageIO only, so the Mac check proves the setup record
//              survives an edit (Tools/ReviewMeasurements/EditPipelineCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
//

import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ReviewRenderError: LocalizedError {
    case unreadable(String), draw(String), write(String)
    var errorDescription: String? {
        switch self {
        case .unreadable(let s), .draw(let s), .write(let s): return s
        }
    }
}

enum ReviewRenderer {
    static let context = CIContext(options: [.cacheIntermediates: false])

    /// Writes the edited photo to `url` as `type`; returns the file's size in bytes.
    static func render(_ edits: PhotoEdits, from source: URL, to url: URL, type: UTType) throws -> Int {
        guard let input = CIImage(contentsOf: source, options: [.applyOrientationProperty: true]),
              let src = CGImageSourceCreateWithURL(source as CFURL, nil) else {
            throw ReviewRenderError.unreadable("The original couldn't be read (\(source.pathExtension)).")
        }
        let out = PhotoEditPipeline.apply(edits, to: input, context: context)
        let space = input.colorSpace ?? CGColorSpace(name: CGColorSpace.displayP3)!
        guard let cg = context.createCGImage(out, from: out.extent, format: .RGBA8, colorSpace: space) else {
            throw ReviewRenderError.draw("The edited photo couldn't be drawn (\(Int(out.extent.width))x\(Int(out.extent.height))).")
        }
        let metadata = CGImageSourceCopyMetadataAtIndex(src, 0, nil).flatMap { CGImageMetadataCreateMutableCopy($0) }
            ?? CGImageMetadataCreateMutable()
        func set(_ dictionary: CFString, _ key: CFString, _ value: Int) {
            _ = CGImageMetadataSetValueMatchingImageProperty(metadata, dictionary, key, value as CFNumber)
        }
        set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation, 1)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifPixelXDimension, cg.width)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifPixelYDimension, cg.height)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw ReviewRenderError.write("No writer for \(type.identifier).")
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92, kCGImagePropertyOrientation: 1]
        CGImageDestinationAddImageAndMetadata(dest, cg, metadata, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ReviewRenderError.write("Writing \(type.identifier) failed.") }
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? -1
    }
}
