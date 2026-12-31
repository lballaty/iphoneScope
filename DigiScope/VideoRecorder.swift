//
// File: DigiScope/VideoRecorder.swift
// Description: Writes a video file from the live camera frames (AVAssetWriter, HEVC if available, else H.264), with
//              sound when asked (AAC mono from the microphone's buffers). With video settings (Design/Video-Settings.md)
//              the file is the frame's centred 16:9 band at the chosen resolution, frame rate and bitrate; without them
//              (older callers) every frame is scaled to at most 1920 px on the long side. When picture adjustments are
//              on, frames are adjusted on the way; if adjusting is consistently too slow for the frame rate, the rest of
//              the recording is written unadjusted rather than dropping frames. A frame that needs neither crop, scale
//              nor adjusting is handed to the encoder as it is. AVFoundation + Core Image only, so it can be tested on a Mac.
//              Segmented mode (video pre-roll, PreRoll.swift): the same frames go into 1-second fragmented-MP4
//              segments delivered in memory to a PreRollRing instead of a file (with the video settings' crop, size,
//              rate and bitrate, no sound); exportPreRoll turns the kept segments into the saved, trimmed .mov.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): resolution, 16:9 centre crop, frame rate and bitrate from the video settings; sound;
//               frames passed straight through when nothing changes them
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): segmented mode for video pre-roll (J11)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 13
//               integration): video settings' plan and the pre-roll's segmented mode together (segments never carry sound)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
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

    /// What a recording with video settings asks for.
    struct Plan {
        /// Landscape pixels of the file (VideoResolution's width and height).
        var width: Int
        var height: Int
        var fps: Int
        /// Average bits a second (VideoFormatRules.bitrate).
        var bitrate: Int
        var sound: Bool
    }

    /// Longest side of the recorded video without a plan, in pixels.
    static let maxLongSide = 1920

    /// The movie file; nil in segmented mode (the segments go to `ring`).
    let url: URL?
    /// Segmented mode (pre-roll): where the segments go.
    let ring: PreRollRing?
    let width: Int
    let height: Int
    let codec: AVVideoCodecType
    /// The part of each camera frame written (Core Image coordinates; the whole frame without a plan).
    let sourceCrop: CGRect
    let fps: Int
    let bitrate: Int?
    var hasAudio: Bool { audioInput != nil }

    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let audioInput: AVAssetWriterInput?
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
    /// Frames handed to the encoder untouched.
    private(set) var framesPassedThrough = 0
    private(set) var audioBuffers = 0
    private(set) var audioDropped = 0

    /// The last written frame's time (seconds, the camera clock).
    var lastFrameSeconds: Double? { lastTime?.seconds }

    /// The encoder takes another frame now (a test feeding frames faster than real time waits for this).
    var readyForMore: Bool { input.isReadyForMoreMediaData }

    /// Seconds between the first and the last written frame.
    var duration: Double {
        guard let firstTime, let lastTime else { return 0 }
        return max(0, (lastTime - firstTime).seconds)
    }

    /// sourceWidth/Height: size of the camera frames. transform: track rotation for playback.
    /// metadata: QuickTime items written into the movie (the setup record, SetupRecord.quickTimeMetadata).
    /// plan: the video settings' size, rate and sound (nil: the whole frame, at most 1920 px, no sound).
    convenience init(url: URL, sourceWidth: Int, sourceHeight: Int, transform: CGAffineTransform,
                     metadata: [AVMetadataItem] = [], plan: Plan? = nil) throws {
        try self.init(url: url, ring: nil, segmentSeconds: 0, sourceWidth: sourceWidth, sourceHeight: sourceHeight,
                      transform: transform, metadata: metadata, plan: plan)
    }

    /// Segmented mode (video pre-roll): `segmentSeconds`-long fragmented-MP4 segments into `ring`, each starting with a key
    /// frame. The setup record is added when the clip is exported (exportPreRoll), not here. `plan`: the video settings'
    /// crop, size, rate and bitrate (its sound is ignored: segments carry video only).
    convenience init(ring: PreRollRing, segmentSeconds: Double, sourceWidth: Int, sourceHeight: Int,
                     transform: CGAffineTransform, plan: Plan? = nil) throws {
        try self.init(url: nil, ring: ring, segmentSeconds: segmentSeconds, sourceWidth: sourceWidth,
                      sourceHeight: sourceHeight, transform: transform, metadata: [], plan: plan)
    }

    private init(url: URL?, ring: PreRollRing?, segmentSeconds: Double, sourceWidth: Int, sourceHeight: Int,
                 transform: CGAffineTransform, metadata: [AVMetadataItem], plan: Plan?) throws {
        let w: Int, h: Int, crop: CGRect
        if let plan {
            // The frame's centred 16:9 band; a frame turned upright by its connection is the band turned too.
            let landscape = sourceWidth >= sourceHeight
            let c = landscape ? VideoFormatRules.centreCrop(frameWidth: sourceWidth, frameHeight: sourceHeight)
                              : { let t = VideoFormatRules.centreCrop(frameWidth: sourceHeight, frameHeight: sourceWidth)
                                  return (x: t.y, y: t.x, width: t.height, height: t.width) }()
            crop = CGRect(x: c.x, y: c.y, width: c.width, height: c.height)
            // Never larger than the band itself (no upscaling), keeping 16:9 and even numbers.
            let long = min(plan.width, max(c.width, c.height)), short = min(plan.height, min(c.width, c.height))
            let fitLong = min(long, short * 16 / 9) / 2 * 2, fitShort = min(short, fitLong * 9 / 16) / 2 * 2
            w = landscape ? fitLong : fitShort
            h = landscape ? fitShort : fitLong
            fps = plan.fps
            bitrate = plan.bitrate
        } else {
            let scale = min(1, Double(Self.maxLongSide) / Double(max(sourceWidth, sourceHeight)))
            // Encoders want even dimensions.
            w = Int((Double(sourceWidth) * scale / 2).rounded()) * 2
            h = Int((Double(sourceHeight) * scale / 2).rounded()) * 2
            crop = CGRect(x: 0, y: 0, width: sourceWidth, height: sourceHeight)
            fps = 30
            bitrate = nil
        }
        width = w
        height = h
        sourceCrop = crop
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

        let rate = bitrate, frameRate = fps
        func settings(_ codec: AVVideoCodecType) -> [String: Any] {
            var s: [String: Any] = [AVVideoCodecKey: codec, AVVideoWidthKey: w, AVVideoHeightKey: h]
            var props: [String: Any] = [:]
            if let rate {
                props[AVVideoAverageBitRateKey] = rate
                props[AVVideoExpectedSourceFrameRateKey] = frameRate
                props[AVVideoMaxKeyFrameIntervalKey] = frameRate
            }
            // Segments are cut at key frames: one at least every segment.
            if ring != nil { props[AVVideoMaxKeyFrameIntervalDurationKey] = segmentSeconds }
            if !props.isEmpty { s[AVVideoCompressionPropertiesKey] = props }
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
        // Sound only into a file: the pre-roll's segments carry video only.
        if plan?.sound == true, ring == nil {
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1, AVSampleRateKey: 48_000,
                AVEncoderBitRateKey: VideoFormatRules.audioBitrate,
            ])
            audio.expectsMediaDataInRealTime = true
            if writer.canAdd(audio) {
                writer.add(audio)
                audioInput = audio
            } else {
                audioInput = nil
            }
        } else {
            audioInput = nil
        }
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
    /// `rotation`: the track's turn for the phone's hold at the press (PhoneHold.trackRotation; the writer was made when
    /// pre-roll was armed, perhaps held another way), set on a passthrough composition (no re-encoding); nil keeps the
    /// file's own.
    static func exportPreRoll(file: URL, trimOffset: Double, metadata: [AVMetadataItem], to out: URL,
                              rotation: Double? = nil) async throws -> Double {
        let asset = AVURLAsset(url: file)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw RecorderError.failed("the pre-roll file has no video")
        }
        let range = try await track.load(.timeRange)
        let start = range.start + CMTime(seconds: max(0, trimOffset), preferredTimescale: 600)
        guard start < range.end else { throw RecorderError.failed("nothing after the trim start") }
        var source: AVAsset = asset
        var exportRange = CMTimeRange(start: start, end: range.end)
        if let rotation {
            let composition = AVMutableComposition()
            guard let turned = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw RecorderError.failed("no composition track for the hold")
            }
            try turned.insertTimeRange(exportRange, of: track, at: .zero)
            turned.preferredTransform = CGAffineTransform(rotationAngle: rotation)
            source = composition
            exportRange = CMTimeRange(start: .zero, duration: exportRange.duration)
        }
        guard let export = AVAssetExportSession(asset: source, presetName: AVAssetExportPresetPassthrough) else {
            throw RecorderError.failed("no passthrough export")
        }
        export.timeRange = exportRange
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
        guard input.isReadyForMoreMediaData else {
            framesDropped += 1
            return
        }
        let sourceW = CVPixelBufferGetWidth(pixelBuffer), sourceH = CVPixelBufferGetHeight(pixelBuffer)
        let untouched = sourceW == width && sourceH == height && sourceCrop.width == CGFloat(width)
            && sourceCrop.height == CGFloat(height) && (adjust == nil || adjustmentsDisabled)
        if untouched {
            if adjust != nil { framesUnadjusted += 1 }
            if adaptor.append(pixelBuffer, withPresentationTime: time) {
                framesWritten += 1
                framesPassedThrough += 1
                lastTime = time
            } else {
                framesDropped += 1
            }
            return
        }
        guard let pool = adaptor.pixelBufferPool else {
            framesDropped += 1
            return
        }
        var output: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &output) == kCVReturnSuccess, let output else {
            framesDropped += 1
            return
        }
        let source = CIImage(cvPixelBuffer: pixelBuffer)
        // The crop from the top-left frame coordinates to Core Image's bottom-left ones (centred, so the same unless odd).
        let e = source.extent
        let crop = CGRect(x: e.minX + sourceCrop.minX, y: e.minY + (e.height - sourceCrop.maxY),
                          width: sourceCrop.width, height: sourceCrop.height).intersection(e)
        var image = source.cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(width) / crop.width, y: CGFloat(height) / crop.height))
        let started = Date()
        if let adjust, !adjustmentsDisabled {
            image = adjust(image)
        } else if adjust != nil {
            framesUnadjusted += 1
        }
        context.render(image, to: output, bounds: CGRect(x: 0, y: 0, width: width, height: height), colorSpace: colourSpace)
        if adjust != nil, !adjustmentsDisabled {
            // 15 slow frames in a row (half a second at 30 fps): stop adjusting rather than drop frames.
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

    /// Appends one microphone buffer (same queue as `append`). Buffers from before the first frame are left out.
    func appendAudio(_ buffer: CMSampleBuffer) {
        guard let audioInput, sessionStarted, let firstTime else { return }
        guard CMSampleBufferGetPresentationTimeStamp(buffer) >= firstTime else { return }
        if audioInput.isReadyForMoreMediaData, audioInput.append(buffer) {
            audioBuffers += 1
        } else {
            audioDropped += 1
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
        audioInput?.markAsFinished()
        if let lastTime { writer.endSession(atSourceTime: lastTime) }
        writer.finishWriting { [writer] in
            if writer.status == .completed {
                completion(.success(url))
            } else {
                completion(.failure(RecorderError.failed(writer.error?.localizedDescription ?? "status \(writer.status.rawValue)")))
            }
        }
    }

    /// What the finished file holds, read back from it (the always-on "file" line): size, frame rate, codec, sound.
    static func fileFacts(_ url: URL) async -> String {
        let asset = AVURLAsset(url: url)
        do {
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            let audioTracks = try await asset.loadTracks(withMediaType: .audio)
            guard let track = videoTracks.first else { return "file: no video track" }
            let (size, transform, fps, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate, .estimatedDataRate)
            let shown = size.applying(transform)
            let seconds = try await asset.load(.duration).seconds
            let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            return String(format: "file [VIDEO_FILE]: %dx%d (shown %dx%d), %.2f fps, %.1f Mb/s, %.2f s, %.1f MB, audio %@",
                          Int(size.width), Int(size.height), Int(abs(shown.width)), Int(abs(shown.height)), fps,
                          Double(rate) / 1_000_000, seconds, Double(bytes) / 1_000_000, audioTracks.isEmpty ? "none" : "yes")
        } catch {
            return "file [VIDEO_FILE]: could not be read: \(error.localizedDescription)"
        }
    }
}
