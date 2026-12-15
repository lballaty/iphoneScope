//
// File: DigiScope/TimelapseWriter.swift
// Description: Builds a timelapse video from a Repeat run's photos (HEIC/JPEG files): each photo
//              is decoded upright, fitted to at most 1920 px on the long side and written as one
//              frame (HEVC, H.264 if HEVC is unavailable). Only one photo is decoded at a time.
//              AVFoundation and Core Image only, so it can be tested on a Mac. Call off the main thread.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-06): errors with domain and code
//               (and underlying ones), a line per stage, a bounded finish (warn 10 s, cancel 60 s), one H.264 retry
//               after an HEVC failure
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

        /// For the screen: no error codes (they are in the log).
        var userText: String {
            switch self {
            case .notEnoughPhotos: return "it needs at least 2 photos"
            case .cannotStart: return "the video could not be started"
            case .failed: return "the video could not be finished"
            }
        }

        /// `userText` on screen, in the phone's language (userText stays English for the log).
        var shownText: LocalizedStringResource {
            switch self {
            case .notEnoughPhotos: return LocalizedStringResource("it needs at least 2 photos", comment: "Why a timelapse was not made")
            case .cannotStart: return LocalizedStringResource("the video could not be started", comment: "Why a timelapse was not made")
            case .failed: return LocalizedStringResource("the video could not be finished", comment: "Why a timelapse was not made")
            }
        }
    }

    /// An error as "text (domain code; underlying domain code …)", so the log carries what failed, not only the
    /// localized text (final Build 5 device run 2026-12-15: "Cannot Complete Action" after 36 s, nothing more).
    static func errorDetail(_ error: Error?) -> String {
        guard let error else { return "no error given" }
        var parts: [String] = []
        var seen = 0
        var next: NSError? = error as NSError
        while let e = next, seen < 6 {
            parts.append("\(e.domain) \(e.code)")
            seen += 1
            next = (e.userInfo[NSUnderlyingErrorKey] as? NSError)
                ?? (e.userInfo[NSMultipleUnderlyingErrorsKey] as? [NSError])?.first
        }
        let first = parts.removeFirst()
        return "\(error.localizedDescription) (\(first)\(parts.isEmpty ? "" : "; underlying " + parts.joined(separator: "; underlying ")))"
    }

    /// Longest a finish may take before the writer is cancelled; a warning is logged at `finishWarnAfter`.
    static let finishWarnAfter: Double = 10
    static let finishGiveUpAfter: Double = 60

    /// Writes `photos` (in order) to `url` at `fps` frames per second. Photos that can't be decoded
    /// are skipped. Blocks until the file is finished. metadata: QuickTime items written into the movie
    /// (the Repeat run's setup record). `progress` gets one line per stage (frames appended, finish asked,
    /// finished with status and time). If an HEVC file cannot be finished, it is made once more with H.264 from
    /// the same photos. `failFirstAttemptForTest` (Mac test only) makes the first attempt fail, to test that.
    static func write(photos: [URL], fps: Int, to url: URL, maxLongSide: CGFloat = 1920,
                      context: CIContext, metadata: [AVMetadataItem] = [],
                      progress: ((String) -> Void)? = nil, failFirstAttemptForTest: Bool = false) throws -> Result {
        do {
            return try writeOnce(photos: photos, fps: fps, to: url, maxLongSide: maxLongSide, context: context,
                                 metadata: metadata, allowHEVC: true, progress: progress, failForTest: failFirstAttemptForTest)
        } catch WriterError.failed(let why) where why.hasPrefix("[hvc1]") {
            progress?("timelapse writer: the HEVC file could not be finished (\(why)); making it once more with H.264")
            return try writeOnce(photos: photos, fps: fps, to: url, maxLongSide: maxLongSide, context: context,
                                 metadata: metadata, allowHEVC: false, progress: progress, failForTest: false)
        }
    }

    private static func writeOnce(photos: [URL], fps: Int, to url: URL, maxLongSide: CGFloat, context: CIContext,
                                  metadata: [AVMetadataItem], allowHEVC: Bool, progress: ((String) -> Void)?,
                                  failForTest: Bool) throws -> Result {
        let started = Date()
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
            throw WriterError.cannotStart(errorDetail(error))
        }
        var codec: AVVideoCodecType = allowHEVC ? .hevc : .h264
        var settings: [String: Any] = [AVVideoCodecKey: codec, AVVideoWidthKey: width, AVVideoHeightKey: height]
        if codec == .hevc && !writer.canApply(outputSettings: settings, forMediaType: .video) {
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
            throw WriterError.cannotStart(errorDetail(writer.error))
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
            let waitStarted = Date()
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed { break }
                if Date().timeIntervalSince(waitStarted) > finishWarnAfter {
                    writer.cancelWriting()
                    try? FileManager.default.removeItem(at: url)
                    throw WriterError.failed(String(format: "[%@] the encoder took no frame for %.0f s at frame %d (status %d)",
                                                    codec.rawValue, finishWarnAfter, written + 1, writer.status.rawValue))
                }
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

        let tag = "[\(codec.rawValue)]"
        if writer.status == .failed {
            try? FileManager.default.removeItem(at: url)
            throw WriterError.failed("\(tag) while appending frame \(written + 1): \(errorDetail(writer.error))")
        }
        guard written >= 2 else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            throw WriterError.notEnoughPhotos(written)
        }
        progress?(String(format: "timelapse writer: %d of %d frames appended (%@) in %.2f s; finishing", written, photos.count,
                         codec.rawValue, Date().timeIntervalSince(started)))
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(written), timescale: CMTimeScale(fps)))
        let finishAsked = Date()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        if done.wait(timeout: .now() + finishWarnAfter) == .timedOut {
            progress?(String(format: "timelapse writer: still finishing after %.0f s (status %d)", finishWarnAfter, writer.status.rawValue))
            if done.wait(timeout: .now() + (finishGiveUpAfter - finishWarnAfter)) == .timedOut {
                writer.cancelWriting()
                try? FileManager.default.removeItem(at: url)
                throw WriterError.failed(String(format: "%@ finish did not return in %.0f s (status %d)", tag, finishGiveUpAfter, writer.status.rawValue))
            }
        }
        if failForTest {
            try? FileManager.default.removeItem(at: url)
            throw WriterError.failed("\(tag) failure made for the test")
        }
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: url)
            throw WriterError.failed(String(format: "%@ after %.2f s finishing: %@", tag, Date().timeIntervalSince(finishAsked),
                                            writer.status == .failed ? errorDetail(writer.error) : "status \(writer.status.rawValue)"))
        }
        progress?(String(format: "timelapse writer: finished (%@) in %.2f s", codec.rawValue, Date().timeIntervalSince(finishAsked)))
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
