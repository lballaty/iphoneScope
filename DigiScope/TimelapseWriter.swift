//
// File: DigiScope/TimelapseWriter.swift
// Description: Builds a timelapse video from a Repeat run's photos (HEIC/JPEG files): each photo
//              is decoded upright, fitted to at most 1920 px on the long side and written as one
//              frame (HEVC, H.264 if HEVC is unavailable). Only one photo is decoded at a time.
//              AVFoundation and Core Image only, so it can be tested on a Mac. Call off the main thread.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
//

import AVFoundation
import CoreImage
import ImageIO

enum TimelapseWriter {
    struct Result {
        var url: URL
        var frames: Int
        var width: Int
        var height: Int
        var codec: AVVideoCodecType
        /// Seconds.
        var duration: Double
    }

    enum WriterError: LocalizedError {
        case notEnoughPhotos(Int)
        case cannotStart(String)
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .notEnoughPhotos(let n): return "a timelapse needs at least 2 photos (got \(n))"
            case .cannotStart(let why): return "timelapse could not start: \(why)"
            case .failed(let why): return "timelapse could not be finished: \(why)"
            }
        }
    }

    /// Writes `photos` (in order) to `url` at `fps` frames per second. Photos that can't be decoded
    /// are skipped. Blocks until the file is finished. metadata: QuickTime items written into the movie
    /// (the Repeat run's setup record).
    static func write(photos: [URL], fps: Int, to url: URL, maxLongSide: CGFloat = 1920,
                      context: CIContext, metadata: [AVMetadataItem] = []) throws -> Result {
        // Size from the first photo that decodes; every frame is fitted into it.
        guard let firstSize = photos.lazy.compactMap({ uprightImage($0, maxPixels: maxLongSide)?.extent.size }).first else {
            throw WriterError.notEnoughPhotos(0)
        }
        let scale = min(1, maxLongSide / max(firstSize.width, firstSize.height))
        let width = Int((firstSize.width * scale / 2).rounded()) * 2
        let height = Int((firstSize.height * scale / 2).rounded()) * 2

        try? FileManager.default.removeItem(at: url)
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            writer.metadata = metadata
        } catch {
            throw WriterError.cannotStart(error.localizedDescription)
        }
        var codec: AVVideoCodecType = .hevc
        var settings: [String: Any] = [AVVideoCodecKey: codec, AVVideoWidthKey: width, AVVideoHeightKey: height]
        if !writer.canApply(outputSettings: settings, forMediaType: .video) {
            codec = .h264
            settings[AVVideoCodecKey] = codec
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ])
        guard writer.canAdd(input) else { throw WriterError.cannotStart("video input not accepted") }
        writer.add(input)
        guard writer.startWriting() else {
            throw WriterError.cannotStart(writer.error?.localizedDescription ?? "writer did not start")
        }
        writer.startSession(atSourceTime: .zero)

        let colourSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let canvas = CGRect(x: 0, y: 0, width: width, height: height)
        var written = 0
        for photo in photos {
            // One decoded photo at a time, at video size; nothing is kept between frames.
            guard let image = autoreleasepool(invoking: { uprightImage(photo, maxPixels: maxLongSide) }) else { continue }
            let e = image.extent
            let s = min(CGFloat(width) / e.width, CGFloat(height) / e.height)
            let fitted = image
                .transformed(by: CGAffineTransform(scaleX: s, y: s))
                .transformed(by: CGAffineTransform(translationX: (CGFloat(width) - e.width * s) / 2,
                                                   y: (CGFloat(height) - e.height * s) / 2))
                .composited(over: CIImage(color: .black).cropped(to: canvas))
                .cropped(to: canvas)
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed { break }
                Thread.sleep(forTimeInterval: 0.005)
            }
            guard writer.status == .writing, let pool = adaptor.pixelBufferPool else { break }
            var buffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer else { continue }
            context.render(fitted, to: buffer, bounds: canvas, colorSpace: colourSpace)
            if adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(written), timescale: CMTimeScale(fps))) {
                written += 1
            }
        }

        guard written >= 2 else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            throw WriterError.notEnoughPhotos(written)
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(written), timescale: CMTimeScale(fps)))
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: url)
            throw WriterError.failed(writer.error?.localizedDescription ?? "status \(writer.status.rawValue)")
        }
        return Result(url: url, frames: written, width: width, height: height, codec: codec,
                      duration: Double(written) / Double(fps))
    }

    /// The photo upright, decoded straight at no more than `maxPixels` on the long side (ImageIO
    /// thumbnail decode: a full 12 MP decode per frame peaked at 453 MB on a Mac test run).
    private static func uprightImage(_ url: URL, maxPixels: CGFloat = 1920) -> CIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                  kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary)
        else { return nil }
        return CIImage(cgImage: cgImage)
    }
}
