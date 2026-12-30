//
// File: DigiScope/VideoRecorder.swift
// Description: Writes a video file from the live camera frames (AVAssetWriter, HEVC if available,
//              else H.264, no sound). Every frame is scaled to at most 1920 px on the long side
//              (the live frames can be larger than video encoders accept) and, when picture
//              adjustments are on, adjusted on the way. If adjusting is consistently too slow
//              for the frame rate, the rest of the recording is written unadjusted rather than
//              dropping frames. AVFoundation + Core Image only, so it can be tested on a Mac.
//              Segmented mode (video pre-roll, PreRoll.swift): the same frames go into 1-second fragmented-MP4
//              segments delivered in memory to a PreRollRing instead of a file; exportPreRoll turns the kept segments
//              into the saved, trimmed .mov.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): segmented mode for video pre-roll (J11)
//

import AVFoundation
import CoreImage
import UniformTypeIdentifiers

// @unchecked: used from one queue at a time (recordingQueue); the delegate callbacks only touch `ring` (locked) and the
// segment bookkeeping, which nothing else reads while the writer runs.
final class VideoRecorder: NSObject, AVAssetWriterDelegate, @unchecked Sendable {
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

    /// The movie file; nil in segmented mode (the segments go to `ring`).
    let url: URL?
    /// Segmented mode (pre-roll): where the segments go.
    let ring: PreRollRing?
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

    private let segmentSeconds: Double
    private var lastSegmentEnd: Double?
    private(set) var segmentsOut = 0

    private(set) var framesWritten = 0
    private(set) var framesDropped = 0
    private(set) var framesUnadjusted = 0

    /// The last written frame's time (seconds, the camera clock).
    var lastFrameSeconds: Double? { lastTime?.seconds }

    /// The encoder takes another frame now (a test feeding frames faster than real time waits for this).
    var readyForMore: Bool { input.isReadyForMoreMediaData }

    /// Seconds between the first and the last written frame.
    var duration: Double {
        guard let firstTime, let lastTime else { return 0 }
        return max(0, (lastTime - firstTime).seconds)
    }

    /// sourceWidth/Height: size of the camera frames (landscape). transform: track rotation for playback.
    /// metadata: QuickTime items written into the movie (the setup record, SetupRecord.quickTimeMetadata).
    convenience init(url: URL, sourceWidth: Int, sourceHeight: Int, transform: CGAffineTransform,
                     metadata: [AVMetadataItem] = []) throws {
        try self.init(url: url, ring: nil, segmentSeconds: 0, sourceWidth: sourceWidth, sourceHeight: sourceHeight,
                      transform: transform, metadata: metadata)
    }

    /// Segmented mode (video pre-roll): `segmentSeconds`-long fragmented-MP4 segments into `ring`, each starting with a key
    /// frame. The setup record is added when the clip is exported (exportPreRoll), not here.
    convenience init(ring: PreRollRing, segmentSeconds: Double, sourceWidth: Int, sourceHeight: Int,
                     transform: CGAffineTransform) throws {
        try self.init(url: nil, ring: ring, segmentSeconds: segmentSeconds, sourceWidth: sourceWidth,
                      sourceHeight: sourceHeight, transform: transform, metadata: [])
    }

    private init(url: URL?, ring: PreRollRing?, segmentSeconds: Double, sourceWidth: Int, sourceHeight: Int,
                 transform: CGAffineTransform, metadata: [AVMetadataItem]) throws {
        let scale = min(1, Double(Self.maxLongSide) / Double(max(sourceWidth, sourceHeight)))
        // Encoders want even dimensions.
        let w = Int((Double(sourceWidth) * scale / 2).rounded()) * 2
        let h = Int((Double(sourceHeight) * scale / 2).rounded()) * 2
        width = w
        height = h
        self.url = url
        self.ring = ring
        self.segmentSeconds = segmentSeconds
        let writer: AVAssetWriter
        if let url {
            writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            writer.metadata = metadata
        } else {
            writer = AVAssetWriter(contentType: UTType(AVFileType.mp4.rawValue) ?? .mpeg4Movie)
            writer.outputFileTypeProfile = .mpeg4AppleHLS
            writer.preferredOutputSegmentInterval = CMTime(seconds: segmentSeconds, preferredTimescale: 600)
        }
        self.writer = writer

        func settings(_ codec: AVVideoCodecType) -> [String: Any] {
            var s: [String: Any] = [AVVideoCodecKey: codec, AVVideoWidthKey: w, AVVideoHeightKey: h]
            // Segments are cut at key frames: one at least every segment.
            if ring != nil { s[AVVideoCompressionPropertiesKey] = [AVVideoMaxKeyFrameIntervalDurationKey: segmentSeconds] }
            return s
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
        super.init()
        // Segmented: started on the first frame, whose time is the first segment's start.
        if ring != nil {
            writer.delegate = self
            return
        }
        guard writer.startWriting() else {
            throw RecorderError.cannotStart(writer.error?.localizedDescription ?? "writer did not start")
        }
    }

    // MARK: Segmented mode

    func assetWriter(_ writer: AVAssetWriter, didOutputSegmentData segmentData: Data, segmentType: AVAssetSegmentType,
                     segmentReport: AVAssetSegmentReport?) {
        guard let ring else { return }
        switch segmentType {
        case .initialization:
            ring.addInit(segmentData)
        case .separable:
            let report = segmentReport?.trackReports.first
            let start = report.map { $0.earliestPresentationTimeStamp.seconds } ?? (lastSegmentEnd ?? firstTime?.seconds ?? 0)
            let duration = report.map { $0.duration.seconds } ?? segmentSeconds
            lastSegmentEnd = start + duration
            segmentsOut += 1
            ring.add(segmentData, start: start, duration: duration)
        @unknown default:
            break
        }
    }

    /// Segmented mode: delivers the last segment to the ring. The completion runs on an arbitrary queue.
    func finishSegments(completion: @escaping (Error?) -> Void) {
        guard sessionStarted, framesWritten > 0 else {
            if writer.status == .writing { writer.cancelWriting() }
            completion(RecorderError.noFrames)
            return
        }
        input.markAsFinished()
        if let lastTime { writer.endSession(atSourceTime: lastTime) }
        writer.finishWriting { [writer] in
            completion(writer.status == .completed ? nil
                : RecorderError.failed(writer.error?.localizedDescription ?? "status \(writer.status.rawValue)"))
        }
    }

    /// Segmented mode, abandoned (disarmed without a press): stops the writer, keeps nothing.
    func cancelSegments() {
        if writer.status == .writing { writer.cancelWriting() }
    }

    /// The pre-roll file (init segment + kept segments, PreRollRing) as a .mov at `out`, starting `trimOffset` seconds
    /// after its first frame, with `metadata` (the setup record). Returns the saved clip's length in seconds.
    static func exportPreRoll(file: URL, trimOffset: Double, metadata: [AVMetadataItem], to out: URL) async throws -> Double {
        let asset = AVURLAsset(url: file)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw RecorderError.failed("the pre-roll file has no video")
        }
        let range = try await track.load(.timeRange)
        let start = range.start + CMTime(seconds: max(0, trimOffset), preferredTimescale: 600)
        guard start < range.end else { throw RecorderError.failed("nothing after the trim start") }
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw RecorderError.failed("no passthrough export")
        }
        export.timeRange = CMTimeRange(start: start, end: range.end)
        export.metadata = metadata
        try await export.export(to: out, as: .mov)
        let saved = AVURLAsset(url: out)
        return try await saved.load(.duration).seconds
    }

    /// Appends one camera frame (call from one queue only). `adjust`, if given, is applied to the
    /// scaled frame unless adjusting has been switched off for being too slow.
    func append(_ pixelBuffer: CVPixelBuffer, time: CMTime, context: CIContext,
                frameInterval: Double = 1.0 / 30, adjust: ((CIImage) -> CIImage)?) {
        if !sessionStarted {
            if ring != nil {
                writer.initialSegmentStartTime = time
                guard writer.startWriting() else {
                    framesDropped += 1
                    return
                }
            }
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
        guard let url else {
            completion(.failure(RecorderError.failed("segmented recorder: use finishSegments")))
            return
        }
        guard sessionStarted, framesWritten > 0 else {
            writer.cancelWriting()
            completion(.failure(RecorderError.noFrames))
            return
        }
        input.markAsFinished()
        if let lastTime { writer.endSession(atSourceTime: lastTime) }
        writer.finishWriting { [writer] in
            if writer.status == .completed {
                completion(.success(url))
            } else {
                completion(.failure(RecorderError.failed(writer.error?.localizedDescription ?? "status \(writer.status.rawValue)")))
            }
        }
    }
}
