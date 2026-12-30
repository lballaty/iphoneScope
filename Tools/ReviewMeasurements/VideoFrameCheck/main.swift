//
// File: Tools/ReviewMeasurements/VideoFrameCheck/main.swift
// Description: Mac check of Review's video frames (DigiScope/Review/VideoFrameRecord.swift, release plan E11,
//              Design/Video-Settings.md decision 6): the frame and length texts, the setup record a video carries read
//              back from SetupRecord.quickTimeMetadata, the frame photo's caption and fields ("Frame n of N at t from
//              <video>", Record setup in photos on and off), Kind: Video in the filter (ReviewFilter.swift), and end to
//              end on a real movie written here (15 frames at 30 fps, each carrying its number in black and white
//              bands, turned 90°, H.264 with
//              keyframes only every 30 frames, carrying the setup record): the video's upright size, frame rate and
//              frame count, the record read from the file, each frame taken with zero tolerance being exactly that
//              frame (not a neighbour or the keyframe) at full size and upright, and the saved HEIC and JPEG keeping
//              the caption, the record, the location (EXIF GPS) and the upright size. The movie is written to the
//              system temporary folder and removed at the end. Exit status 0 = all gates passed.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/videoframe-check Tools/ReviewMeasurements/VideoFrameCheck/main.swift \
//                  DigiScope/Review/VideoFrameRecord.swift DigiScope/VideoSettings.swift DigiScope/Review/ReviewFilter.swift \
//                  DigiScope/SetupRecord.swift DigiScope/PhotoNamePattern.swift DigiScope/CaptureGeo.swift DigiScope/ImageMotionMeter.swift \
//                  DigiScope/PhotoTools.swift DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift DigiScope/EdgeProtection.swift \
//                  DigiScope/DiagnosticsText.swift
//                /tmp/videoframe-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 Review video frames)
// Created: 2026-12-30
//

import AVFoundation
import CoreVideo
import Darwin
import Foundation
import ImageIO

setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: - Texts

check("time of frame 1 is 0:00.00", VideoFrameRecord.timeText(frame: 0, fps: 30) == "0:00.00", VideoFrameRecord.timeText(frame: 0, fps: 30))
check("time of frame 13 at 30 fps is 0:00.40", VideoFrameRecord.timeText(frame: 12, fps: 30) == "0:00.40", VideoFrameRecord.timeText(frame: 12, fps: 30))
check("time of frame 1801 at 30 fps is 1:00.00", VideoFrameRecord.timeText(frame: 1800, fps: 30) == "1:00.00", VideoFrameRecord.timeText(frame: 1800, fps: 30))
check("time at 24 fps", VideoFrameRecord.timeText(frame: 30, fps: 24) == "0:01.25", VideoFrameRecord.timeText(frame: 30, fps: 24))
for (f, fps) in [(0, 30.0), (11, 30.0), (149, 30.0), (7, 25.0), (2000, 60.0)] {
    let log = VideoFrameStep.logText(frame: f, of: 3000, fps: fps)
    check("screen time matches the log's for frame \(f + 1) at \(Int(fps)) fps", log.hasSuffix(" · " + VideoFrameRecord.timeText(frame: f, fps: fps)), log)
}
check("length 5.9 s shows 0:05", VideoFrameRecord.durationText(5.9) == "0:05", VideoFrameRecord.durationText(5.9))
check("length 754 s shows 12:34", VideoFrameRecord.durationText(754) == "12:34", VideoFrameRecord.durationText(754))
check("length 3723 s shows 1:02:03", VideoFrameRecord.durationText(3723) == "1:02:03", VideoFrameRecord.durationText(3723))
check("length NaN shows 0:00", VideoFrameRecord.durationText(.nan) == "0:00")
let line = VideoFrameRecord.frameLine(.init(index: 11, count: 150, fps: 30, videoName: "justScope_x_Video_003"))
check("frame line", line == "Frame 12 of 150 at 0:00.37 from justScope_x_Video_003", line)

// MARK: - The video's setup record

var record = SetupRecord()
record.appVersion = "1.13"
record.appBuild = "13"
record.mode = .video
record.framingName = "Railing east"
record.framingFields = ["Scope: ATX 95", "Eyepiece: 25-60x"]
record.exposureSeconds = 1.0 / 60
record.iso = 200
record.zoom = 1.5
record.videoStabilization = false
record.scopeMode = "Scope"
record.photoName = "justScope_2026-12-30_2210_Video_003"
let items = record.quickTimeMetadata
let pairs = items.compactMap { item -> (key: String, value: String)? in
    guard let k = item.key as? String, let v = item.stringValue else { return nil }
    return (k, v)
}
check("every QuickTime item has a text key and value", pairs.count == items.count, "\(pairs.count) of \(items.count)")
let parsed = VideoSetupRecord.parse(pairs)
let expectedFields = Dictionary(record.fields, uniquingKeysWith: { a, _ in a })
check("caption read back", parsed.caption == record.caption, parsed.caption ?? "nil")
check("fields read back", parsed.fields == expectedFields, "\(parsed.fields.count) vs \(expectedFields.count)")
check("framing list read back", parsed.framingFields == record.framingFields, "\(parsed.framingFields)")
let parsedIDs = VideoSetupRecord.parse(pairs.map { ("mdta/" + $0.key, $0.value) })
check("identifier-form keys read the same", parsedIDs == parsed)
check("other apps' keys ignored", VideoSetupRecord.parse([("com.apple.quicktime.make", "Apple")]).isEmpty)
check("namespace and prefix match SetupRecord's", VideoFrameRecord.namespace == SetupRecord.namespace && VideoFrameRecord.prefix == SetupRecord.prefix)

// MARK: - The frame photo's record

let newName = "justScope_2026-12-30_2215_VideoFrame_004"
let frame12 = VideoFrameRecord.Frame(index: 11, count: 150, fps: 30, videoName: record.photoName!)
let photo = VideoFrameRecord.photo(from: parsed, frame: frame12, photoName: newName, keepSetup: true)
let videoCaptionWithoutName = String(record.caption.dropLast(record.photoName!.count + 3))
check("caption: the video's, its name replaced by the frame line and the photo's name",
      photo.caption == videoCaptionWithoutName + " · Frame 12 of 150 at 0:00.37 from " + record.photoName! + " · " + newName, photo.caption)
let pf = Dictionary(photo.fields, uniquingKeysWith: { a, _ in a })
check("mode VideoFrame", pf["mode"] == "VideoFrame", pf["mode"] ?? "nil")
check("photo name is the new one", pf["photoName"] == newName)
check("source fields", pf["sourceVideoName"] == record.photoName && pf["sourceFrame"] == "12" && pf["sourceFrameCount"] == "150"
      && pf["sourceFrameSeconds"] == "0.366667" && pf["sourceVideoFPS"] == "30", "\(pf.filter { $0.key.hasPrefix("source") })")
check("the video's setup kept", pf["framingName"] == "Railing east" && pf["iso"] == "200" && pf["zoom"] == "1.5" && pf["scopeMode"] == "Scope")
check("schemaVersion first", photo.fields.first?.0 == "schemaVersion")
check("framing list kept", photo.framingFields == record.framingFields)
let bare = VideoFrameRecord.photo(from: parsed, frame: frame12, photoName: newName, keepSetup: false)
let bf = Dictionary(bare.fields, uniquingKeysWith: { a, _ in a })
check("Record setup off: caption only the frame", bare.caption == "justScope · Frame 12 of 150 at 0:00.37 from \(record.photoName!) · \(newName)", bare.caption)
check("Record setup off: none of the video's setup", bf["framingName"] == nil && bf["iso"] == nil && bare.framingFields.isEmpty
      && bf["mode"] == "VideoFrame" && bf["sourceFrame"] == "12", "\(bf.keys.sorted())")
let unnamed = VideoFrameRecord.photo(from: VideoSetupRecord(), frame: .init(index: 0, count: 1, fps: 25, videoName: "IMG_0001"),
                                     photoName: nil, keepSetup: true)
check("a library video without a record", unnamed.caption == "justScope · Frame 1 of 1 at 0:00.00 from IMG_0001", unnamed.caption)

// MARK: - Kind: Video in the filter

check("VideoFrame mode is a single photo", ReviewKind.from(mode: "VideoFrame") == .single)
let now = Date()
var videoOnly = ReviewFilterState()
videoOnly.kinds = [.video]
let libraryVideo = ReviewPhotoFacts(id: "v1", date: now, isVideo: true)
let scopeVideoEntry = ReviewIndexEntry.make(id: "v2", modified: nil, fileName: "justScope_2026-12-30_2210_Video_003.mov",
                                            caption: parsed.caption, fields: parsed.fields, framingFields: parsed.framingFields,
                                            edited: false, hasRaw: false)
let framePhotoEntry = ReviewIndexEntry.make(id: "p1", modified: nil, fileName: newName + ".heic", caption: photo.caption,
                                            fields: pf, framingFields: photo.framingFields, edited: false, hasRaw: false)
check("a library video (no record, no index entry) is Kind: Video", ReviewFilter.matches(libraryVideo, nil, videoOnly, now: now))
check("a justScope video is Kind: Video", ReviewFilter.matches(ReviewPhotoFacts(id: "v2", date: now, isVideo: true), scopeVideoEntry, videoOnly, now: now))
check("a frame photo is not Kind: Video", !ReviewFilter.matches(ReviewPhotoFacts(id: "p1", date: now), framePhotoEntry, videoOnly, now: now))
var singles = ReviewFilterState()
singles.kinds = [.single]
check("a frame photo is Kind: Single", ReviewFilter.matches(ReviewPhotoFacts(id: "p1", date: now), framePhotoEntry, singles, now: now))
check("a video is not Kind: Single", !ReviewFilter.matches(libraryVideo, nil, singles, now: now))
let facets = ReviewFacets.build([(libraryVideo, nil), (ReviewPhotoFacts(id: "v2", date: now, isVideo: true), scopeVideoEntry),
                                 (ReviewPhotoFacts(id: "p1", date: now), framePhotoEntry)])
let videoCount = facets.kinds.first { $0.0 == .video }?.1
check("the panel counts both videos under Video", videoCount == 2, "\(facets.kinds)")

// MARK: - A real movie, end to end

let width = 320, height = 240, frames = 15, fps: Int32 = 30
/// Each frame carries its number as black and white bands across the picture, 40 px each: bits 0-3 then 3-0 (a
/// mirror, so the number reads the same whichever way the turn goes). Black and white survive the encoder and the
/// colour conversions exactly; greys did not (a mid grey came back 11 levels lighter, 2026-12-30).
func bandIsWhite(_ frame: Int, x: Int) -> Bool {
    let band = min(7, x / 40)
    let bit = band < 4 ? band : 7 - band
    return frame >> bit & 1 == 1
}
let movieURL = FileManager.default.temporaryDirectory.appendingPathComponent("VideoFrameCheck-\(UUID().uuidString).mov")
defer { try? FileManager.default.removeItem(at: movieURL) }

func writeMovie() async throws {
    let writer = try AVAssetWriter(outputURL: movieURL, fileType: .mov)
    writer.metadata = record.quickTimeMetadata
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [AVVideoMaxKeyFrameIntervalKey: 30, AVVideoAllowFrameReorderingKey: false],
    ])
    // Turned a quarter, as a phone held upright records: the frames must come out upright (240 x 320).
    input.transform = CGAffineTransform(rotationAngle: .pi / 2)
    input.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
    ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? NSError(domain: "VideoFrameCheck", code: 1) }
    writer.startSession(atSourceTime: .zero)
    for i in 0..<frames {
        while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        guard let pb = buffer else { throw NSError(domain: "VideoFrameCheck", code: 2) }
        CVPixelBufferLockBaseAddress(pb, [])
        let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(pb)
        for y in 0..<height {
            for x in 0..<width {
                let p = base + y * rowBytes + x * 4
                let v: UInt8 = bandIsWhite(i, x: x) ? 235 : 20
                p[0] = v; p[1] = v; p[2] = v; p[3] = 255
            }
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    }
    input.markAsFinished()
    await writer.finishWriting()
    if writer.status != .completed { throw writer.error ?? NSError(domain: "VideoFrameCheck", code: 3) }
}

/// The frame number an upright (240 x 320) image carries: its bands run down the picture after the turn. Each band is
/// averaged over a 20 x 20 px patch in its middle; -1 when a band is neither clearly black nor clearly white or the
/// mirrored half disagrees.
func frameNumber(_ image: CGImage) -> Int {
    let w = image.width, h = image.height
    guard h >= 320 else { return -1 }
    var px = [UInt8](repeating: 0, count: w * h)
    let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var bits: [Int] = []
    for band in 0..<8 {
        var sum = 0.0
        for y in (band * 40 + 10)..<(band * 40 + 30) { for x in (w / 2 - 10)..<(w / 2 + 10) { sum += Double(px[y * w + x]) } }
        let mean = sum / 400
        if mean > 170 { bits.append(1) } else if mean < 85 { bits.append(0) } else { return -1 }
    }
    guard bits[0..<4].elementsEqual(bits[4..<8].reversed()) else { return -1 }
    return bits[0] | bits[1] << 1 | bits[2] << 2 | bits[3] << 3
}

do {
    try await writeMovie()
    let av = AVURLAsset(url: movieURL)
    let facts = try await VideoFacts.read(av)
    check("movie facts: upright 240x320, 30 fps, 15 frames", facts.width == 240 && facts.height == 320 && abs(facts.fps - 30) < 0.01
          && facts.frameCount == frames, facts.logText)
    let fromFile = await VideoSetupRecord.read(av)
    check("the setup record read from the movie file", fromFile == parsed,
          "caption \(fromFile.caption ?? "nil"), \(fromFile.fields.count) fields, framing \(fromFile.framingFields)")
    var lastImage: CGImage?
    for i in [0, 1, 2, 7, 13, 14] {
        let (img, seconds) = try await VideoFrameRecord.image(av, frame: i, fps: facts.fps)
        let got = frameNumber(img)
        check("frame \(i + 1) is exactly that frame", got == i, "read frame \(got + 1)")
        check("frame \(i + 1) read inside its own time", seconds >= Double(i) / 30 - 1e-6 && seconds < Double(i + 1) / 30,
              String(format: "%.4f s", seconds))
        check("frame \(i + 1) full size and upright", img.width == 240 && img.height == 320, "\(img.width)x\(img.height)")
        if i == 7 { lastImage = img }
    }
    // For the record (not a gate): what the default tolerance would have given for frame 8.
    let loose = AVAssetImageGenerator(asset: av)
    loose.appliesPreferredTrackTransform = true
    if let (img, t) = try? await loose.image(at: CMTime(seconds: VideoFrameStep.time(ofFrame: 7, fps: 30), preferredTimescale: 600)) {
        print(String(format: "INFO default tolerance for frame 8 gave frame %d at %.4f s (zero tolerance is what makes it exact)", frameNumber(img) + 1, t.seconds))
    }
    check("one step past the last frame stays on it", VideoFrameStep.step(14, by: 1, frameCount: facts.frameCount) == 14)

    // The saved photo.
    let frame8 = VideoFrameRecord.Frame(index: 7, count: facts.frameCount, fps: facts.fps, videoName: record.photoName!)
    let rec = VideoFrameRecord.photo(from: fromFile, frame: frame8, photoName: newName, keepSetup: true)
    let place = VideoFrameRecord.Place(latitude: 38.690831, longitude: -9.216671, altitude: 12.5)
    for heic in [true, false] {
        let kind = heic ? "HEIC" : "JPEG"
        let data = try VideoFrameRecord.encode(lastImage!, caption: rec.caption, fields: rec.fields, framingFields: rec.framingFields,
                                               place: place, date: Date(timeIntervalSince1970: 1_767_133_800), heic: heic)
        let back = SetupRecord.readFields(from: data)
        check("\(kind): caption", back.caption == rec.caption && rec.caption.contains("Frame 8 of 15 at 0:00.23 from \(record.photoName!)"),
              back.caption ?? "nil")
        check("\(kind): record fields", back.fields["mode"] == "VideoFrame" && back.fields["sourceFrame"] == "8"
              && back.fields["framingName"] == "Railing east" && back.fields["photoName"] == newName
              && back.fields.count == rec.fields.count, "\(back.fields.count) of \(rec.fields.count): \(back.fields.keys.sorted())")
        check("\(kind): framing list", back.framingFields == record.framingFields, "\(back.framingFields)")
        let src = CGImageSourceCreateWithData(data as CFData, nil)!
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as! [CFString: Any]
        let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
        let lat = gps[kCGImagePropertyGPSLatitude] as? Double ?? 0, lon = gps[kCGImagePropertyGPSLongitude] as? Double ?? 0
        check("\(kind): location", abs(lat - 38.690831) < 1e-4 && gps[kCGImagePropertyGPSLatitudeRef] as? String == "N"
              && abs(lon - 9.216671) < 1e-4 && gps[kCGImagePropertyGPSLongitudeRef] as? String == "W", "\(gps)")
        check("\(kind): upright 240x320", props[kCGImagePropertyPixelWidth] as? Int == 240 && props[kCGImagePropertyPixelHeight] as? Int == 320
              && (props[kCGImagePropertyOrientation] as? Int ?? 1) == 1, "\(props[kCGImagePropertyPixelWidth] ?? "?")x\(props[kCGImagePropertyPixelHeight] ?? "?")")
        let type = CGImageSourceGetType(src) as String? ?? "?"
        check("\(kind): file type", type == (heic ? "public.heic" : "public.jpeg"), type)
        if let img = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            check("\(kind): the pixels are frame 8's", frameNumber(img) == 7, "read frame \(frameNumber(img) + 1)")
        } else {
            check("\(kind): decodes", false)
        }
    }
} catch {
    check("movie written and read", false, "\(error)")
}

print(failures == 0 ? "VideoFrameCheck: all gates passed" : "VideoFrameCheck: \(failures) gate(s) FAILED")
exit(failures == 0 ? 0 : 1)
