//
// File: DigiScope/VideoRecorder.swift
// Description: Writes a video file from the live camera frames (AVAssetWriter, HEVC if available,
//              else H.264, no sound). Every frame is scaled to at most 1920 px on the long side
//              (the live frames can be larger than video encoders accept) and, when picture
//              adjustments are on, adjusted on the way. If adjusting is consistently too slow
//              for the frame rate, the rest of the recording is written unadjusted rather than
//              dropping frames. AVFoundation + Core Image only, so it can be tested on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
//

import AVFoundation
import CoreImage

final class VideoRecorder {
    enum RecorderError: LocalizedError {
        case cannotStart(String)
        case noFrames
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .cannotStart(let why): return "video could not start: \(why)"
            case .noFrames: return "no video frames were recorded"
            case .failed(let why): return "video could not be finished: \(why)"
            }
        }
    }

    /// Longest side of the recorded video, in pixels.
    static let maxLongSide = 1920

    let url: URL
    let width: Int
    let height: Int
    let codec: AVVideoCodecType

    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let colourSpace = CGColorSpace(name: CGColorSpace.itur_709) ?? CGColorSpaceCreateDeviceRGB()
    private var sessionStarted = false
    private var firstTime: CMTime?
    private var lastTime: CMTime?
    /// Frames in a row whose adjusting took longer than one frame interval.
    private var slowStreak = 0
    /// Set once adjusting has been too slow; the rest is written unadjusted.
    private(set) var adjustmentsDisabled = false

    private(set) var framesWritten = 0
    private(set) var framesDropped = 0
    private(set) var framesUnadjusted = 0

    /// Seconds between the first and the last written frame.
    var duration: Double {
        guard let firstTime, let lastTime else { return 0 }
        return max(0, (lastTime - firstTime).seconds)
    }

    /// sourceWidth/Height: size of the camera frames (landscape). transform: track rotation for playback.
    /// metadata: QuickTime items written into the movie (the setup record, SetupRecord.quickTimeMetadata).
    init(url: URL, sourceWidth: Int, sourceHeight: Int, transform: CGAffineTransform,
         metadata: [AVMetadataItem] = []) throws {
        let scale = min(1, Double(Self.maxLongSide) / Double(max(sourceWidth, sourceHeight)))
        // Encoders want even dimensions.
        let w = Int((Double(sourceWidth) * scale / 2).rounded()) * 2
        let h = Int((Double(sourceHeight) * scale / 2).rounded()) * 2
        width = w
        height = h
        self.url = url
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.metadata = metadata
        self.writer = writer

        func settings(_ codec: AVVideoCodecType) -> [String: Any] {
            [AVVideoCodecKey: codec, AVVideoWidthKey: w, AVVideoHeightKey: h]
        }
        let chosen: AVVideoCodecType
        if writer.canApply(outputSettings: settings(.hevc), forMediaType: .video) {
            chosen = .hevc
        } else if writer.canApply(outputSettings: settings(.h264), forMediaType: .video) {
            chosen = .h264
        } else {
            throw RecorderError.cannotStart("no supported video codec for \(w)x\(h)")
        }
        codec = chosen
        input = AVAssetWriterInput(mediaType: .video, outputSettings: settings(chosen))
        input.expectsMediaDataInRealTime = true
        input.transform = transform
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        ])
        guard writer.canAdd(input) else { throw RecorderError.cannotStart("writer refused the video track") }
        writer.add(input)
        guard writer.startWriting() else {
            throw RecorderError.cannotStart(writer.error?.localizedDescription ?? "writer did not start")
        }
    }

    /// Appends one camera frame (call from one queue only). `adjust`, if given, is applied to the
    /// scaled frame unless adjusting has been switched off for being too slow.
    func append(_ pixelBuffer: CVPixelBuffer, time: CMTime, context: CIContext,
                frameInterval: Double = 1.0 / 30, adjust: ((CIImage) -> CIImage)?) {
        if !sessionStarted {
            writer.startSession(atSourceTime: time)
            sessionStarted = true
            firstTime = time
        }
        guard input.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else {
            framesDropped += 1
            return
        }
        var output: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &output) == kCVReturnSuccess, let output else {
            framesDropped += 1
            return
        }
        let source = CIImage(cvPixelBuffer: pixelBuffer)
        let e = source.extent
        var image = source
            .transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(width) / e.width, y: CGFloat(height) / e.height))
        let started = Date()
        if let adjust, !adjustmentsDisabled {
            image = adjust(image)
        } else if adjust != nil {
            framesUnadjusted += 1
        }
        context.render(image, to: output, bounds: CGRect(x: 0, y: 0, width: width, height: height), colorSpace: colourSpace)
        if adjust != nil, !adjustmentsDisabled {
            // 15 slow frames in a row (half a second): stop adjusting rather than drop frames.
            slowStreak = Date().timeIntervalSince(started) > frameInterval ? slowStreak + 1 : 0
            if slowStreak >= 15 { adjustmentsDisabled = true }
        }
        if adaptor.append(output, withPresentationTime: time) {
            framesWritten += 1
            lastTime = time
        } else {
            framesDropped += 1
        }
    }

    /// Finishes the file. The completion runs on an arbitrary queue.
    func finish(completion: @escaping (Result<URL, Error>) -> Void) {
        guard sessionStarted, framesWritten > 0 else {
            writer.cancelWriting()
            completion(.failure(RecorderError.noFrames))
            return
        }
        input.markAsFinished()
        if let lastTime { writer.endSession(atSourceTime: lastTime) }
        writer.finishWriting { [writer, url] in
            if writer.status == .completed {
                completion(.success(url))
            } else {
                completion(.failure(RecorderError.failed(writer.error?.localizedDescription ?? "status \(writer.status.rawValue)")))
            }
        }
    }
}
