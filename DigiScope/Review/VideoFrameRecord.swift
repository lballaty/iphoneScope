//
// File: DigiScope/Review/VideoFrameRecord.swift
// Description: Review's video frames without the screen (release plan E11, Design/Video-Settings.md "Review" and
//              decision 6, Design/Review-And-Editing.md "Videos in Review"): a video's facts (upright size, frame
//              rate, duration, frames), the setup record a justScope video carries (the QuickTime keys written from
//              SetupRecord.quickTimeMetadata) read back, one frame taken from the file with zero tolerance at full
//              resolution and upright, the new photo's record ("Frame 12 of 150 at 0:00.40 from <video name>" added
//              to the video's caption and fields) and the photo's bytes (HEIC, or JPEG when HEIC can't be written)
//              with the caption, the record in the DigiScope XMP namespace and the video's location as EXIF GPS.
//              Foundation, ImageIO and AVFoundation only (no UIKit, no Photos, no logging), so
//              Tools/ReviewMeasurements/VideoFrameCheck builds and checks it on a Mac; the screen and PhotoKit are in
//              ReviewVideoView.swift. Frame maths: VideoFrameStep (VideoSettings.swift).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 Review video frames)
// Created: 2026-12-30
//

import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - The video's facts

struct VideoFacts: Equatable {
    /// Upright pixels (the track's turn applied), as the frames are saved.
    var width: Int
    var height: Int
    var fps: Double
    var duration: Double
    var frameCount: Int

    /// "1080x1920, 30.00 fps, 5.03 s, 151 frames" (for the log).
    var logText: String {
        String(format: "%dx%d, %.2f fps, %.2f s, %d frames", width, height, fps, duration, frameCount)
    }

    /// Reads the first video track. Throws when the file has none.
    static func read(_ asset: AVAsset) async throws -> VideoFacts {
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoFrameError.noVideoTrack
        }
        let (size, transform, nominal) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let duration = try await asset.load(.duration).seconds
        let upright = size.applying(transform)
        // A track without a nominal rate (rare): 30, the app's own default, so the stepping still works.
        let fps = nominal > 0 ? Double(nominal) : 30
        let d = duration.isFinite ? max(0, duration) : 0
        return VideoFacts(width: Int(abs(upright.width).rounded()), height: Int(abs(upright.height).rounded()), fps: fps,
                          duration: d, frameCount: VideoFrameStep.frameCount(duration: d, fps: fps))
    }
}

enum VideoFrameError: LocalizedError, Equatable {
    case noVideoTrack
    case encode(String)
    var errorDescription: String? {
        switch self {
        case .noVideoTrack: return "the file has no video track"
        case .encode(let s): return s
        }
    }
}

// MARK: - The setup record in a video

/// The setup record a justScope video carries: SetupRecord.quickTimeMetadata wrote the caption as the QuickTime
/// description and every field as "com.liborballaty.digiscope.<name>" (framingFields joined with "; ").
struct VideoSetupRecord: Equatable {
    static let keyPrefix = "com.liborballaty.digiscope."
    static let descriptionKey = "com.apple.quicktime.description"

    var caption: String?
    /// Property name (as in photos' XMP) -> text.
    var fields: [String: String] = [:]
    var framingFields: [String] = []

    var isEmpty: Bool { fields.isEmpty && caption == nil }

    /// From the QuickTime metadata's (key, text) pairs; keys may come as "mdta/<key>" identifiers too.
    static func parse(_ pairs: [(key: String, value: String)]) -> VideoSetupRecord {
        var r = VideoSetupRecord()
        for (rawKey, value) in pairs {
            let key = rawKey.hasPrefix("mdta/") ? String(rawKey.dropFirst(5)) : rawKey
            if key == descriptionKey {
                r.caption = value
            } else if key.hasPrefix(keyPrefix) {
                let name = String(key.dropFirst(keyPrefix.count))
                guard !name.isEmpty else { continue }
                if name == "framingFields" {
                    r.framingFields = value.components(separatedBy: "; ").filter { !$0.isEmpty }
                } else {
                    r.fields[name] = value
                }
            }
        }
        return r
    }

    /// Reads the QuickTime metadata of a video file (empty when it carries none).
    static func read(_ asset: AVAsset) async -> VideoSetupRecord {
        let items = (try? await asset.loadMetadata(for: .quickTimeMetadata)) ?? []
        var pairs: [(key: String, value: String)] = []
        for item in items {
            guard let key = (item.key as? String) ?? item.identifier?.rawValue,
                  let value = try? await item.load(.stringValue) else { continue }
            pairs.append((key, value))
        }
        return parse(pairs)
    }
}

// MARK: - The frame photo's record

enum VideoFrameRecord {
    /// The record's mode for a photo taken from a video (ReviewKind.from(mode:) lists it as a single photo).
    static let mode = "VideoFrame"

    /// Which frame of which video.
    struct Frame: Equatable {
        /// 0-based.
        var index: Int
        var count: Int
        var fps: Double
        /// The video's name (its justScope name, else its file name without extension).
        var videoName: String
    }

    /// "0:00.40": the frame's start, minutes:seconds with hundredths (the same as VideoFrameStep.logText).
    static func timeText(frame: Int, fps: Double) -> String {
        let t = Double(max(0, frame)) / max(fps, 1)
        return String(format: "%d:%05.2f", Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
    }

    /// A grid badge's length: "0:05", "12:34", "1:02:03" (whole seconds, rounded down like Photos).
    static func durationText(_ seconds: Double) -> String {
        let s = seconds.isFinite ? max(0, Int(seconds)) : 0
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// "Frame 12 of 150 at 0:00.40 from justScope_…_Video_003": in the photo's caption, in English like the rest
    /// of the setup record (the record is data, the same on every phone).
    static func frameLine(_ f: Frame) -> String {
        "Frame \(f.index + 1) of \(f.count) at \(timeText(frame: f.index, fps: f.fps)) from \(f.videoName)"
    }

    /// The new photo's caption, fields and framing list. `keepSetup` false ("Record setup in photos" off): only the
    /// frame line and where it came from, nothing of the video's setup.
    static func photo(from video: VideoSetupRecord, frame: Frame, photoName: String?, keepSetup: Bool)
        -> (caption: String, fields: [(String, String)], framingFields: [String]) {
        var base = "justScope"
        var fields: [String: String] = [:]
        var framing: [String] = []
        if keepSetup {
            fields = video.fields
            framing = video.framingFields
            if var c = video.caption, !c.isEmpty {
                // The video's caption ends with the video's own name: the photo's name replaces it (at the end).
                for name in [video.fields["photoName"], frame.videoName].compactMap({ $0 }) where !name.isEmpty {
                    if c.hasSuffix(" · " + name) { c.removeLast(name.count + 3); break }
                }
                base = c
            }
        }
        var parts = [base, frameLine(frame)]
        if let photoName, !photoName.isEmpty { parts.append(photoName) }
        fields["schemaVersion"] = fields["schemaVersion"] ?? "1"
        fields["mode"] = mode
        if let photoName, !photoName.isEmpty { fields["photoName"] = photoName } else { fields.removeValue(forKey: "photoName") }
        fields["sourceVideoName"] = frame.videoName
        fields["sourceFrame"] = "\(frame.index + 1)"
        fields["sourceFrameCount"] = "\(frame.count)"
        fields["sourceFrameSeconds"] = number(Double(frame.index) / max(frame.fps, 1))
        fields["sourceVideoFPS"] = number(frame.fps)
        // schemaVersion first (as SetupRecord writes it), then by name: the same order every time.
        let ordered = fields.sorted { a, b in
            if (a.key == "schemaVersion") != (b.key == "schemaVersion") { return a.key == "schemaVersion" }
            return a.key < b.key
        }.map { ($0.key, $0.value) }
        return (parts.joined(separator: " · "), ordered, framing)
    }

    /// Plain decimal with "." whatever the phone's region, at most 6 decimals, no trailing zeros (as SetupRecord.number).
    static func number(_ value: Double) -> String {
        var s = String(format: "%.6f", value)
        while s.contains("."), s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    // MARK: The frame from the file

    /// Frame `index` from the file: zero tolerance (the exact frame, not the nearest keyframe), full resolution,
    /// upright (Design/Video-Settings.md decision 6). Returns the image and the time actually read.
    static func image(_ asset: AVAsset, frame index: Int, fps: Double) async throws -> (image: CGImage, seconds: Double) {
        let g = AVAssetImageGenerator(asset: asset)
        g.appliesPreferredTrackTransform = true
        g.requestedTimeToleranceBefore = .zero
        g.requestedTimeToleranceAfter = .zero
        g.maximumSize = .zero
        let t = CMTime(seconds: VideoFrameStep.time(ofFrame: index, fps: fps), preferredTimescale: 600_000)
        let (image, actual) = try await g.image(at: t)
        return (image, actual.seconds)
    }

    // MARK: The photo's bytes

    /// A location to write as EXIF GPS.
    struct Place: Equatable {
        var latitude: Double
        var longitude: Double
        var altitude: Double?
    }

    /// The frame as a photo: HEIC (`heic` true) or JPEG at quality 0.92, upright (orientation 1), with the caption
    /// (IPTC Caption-Abstract and TIFF ImageDescription, which Photos shows), the record in the DigiScope namespace
    /// (the same XMP as SetupRecord.xmp), EXIF GPS when `place` is set and the taken time when `date` is set.
    /// Two steps, as the camera's own photos: encode with the standard properties, then merge the XMP without
    /// re-encoding (CaptureStamp's lossless rewrite).
    static func encode(_ image: CGImage, caption: String, fields: [(String, String)], framingFields: [String],
                       place: Place?, date: Date?, heic: Bool) throws -> Data {
        let type = (heic ? UTType.heic : UTType.jpeg).identifier as CFString
        let first = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(first, type, 1, nil) else {
            throw VideoFrameError.encode("no \(heic ? "HEIC" : "JPEG") writer")
        }
        var props: [CFString: Any] = [kCGImagePropertyOrientation: 1, kCGImageDestinationLossyCompressionQuality: 0.92]
        props[kCGImagePropertyIPTCDictionary] = [kCGImagePropertyIPTCCaptionAbstract: caption]
        props[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFImageDescription: caption, kCGImagePropertyTIFFOrientation: 1]
        if let date {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy:MM:dd HH:mm:ss"
            props[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: f.string(from: date),
                                                     kCGImagePropertyExifDateTimeDigitized: f.string(from: date)]
        }
        if let place { props[kCGImagePropertyGPSDictionary] = gps(place) }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw VideoFrameError.encode("\(heic ? "HEIC" : "JPEG") encoding failed") }

        // The record, merged in without re-encoding.
        guard let source = CGImageSourceCreateWithData(first as CFData, nil) else { throw VideoFrameError.encode("encoded photo unreadable") }
        let metadata = CGImageMetadataCreateMutable()
        var error: Unmanaged<CFError>?
        guard CGImageMetadataRegisterNamespaceForPrefix(metadata, namespace as CFString, prefix as CFString, &error) else {
            throw VideoFrameError.encode("the DigiScope namespace was refused")
        }
        CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyIPTCDictionary,
                                                     kCGImagePropertyIPTCCaptionAbstract, caption as CFString)
        CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyTIFFDictionary,
                                                     kCGImagePropertyTIFFImageDescription, caption as CFString)
        for (name, value) in fields {
            CGImageMetadataSetValueWithPath(metadata, nil, "\(prefix):\(name)" as CFString, value as CFString)
        }
        if !framingFields.isEmpty,
           let list = CGImageMetadataTagCreate(namespace as CFString, prefix as CFString, "framingFields" as CFString,
                                               .arrayOrdered, framingFields as CFArray) {
            CGImageMetadataSetTagWithPath(metadata, nil, "\(prefix):framingFields" as CFString, list)
        }
        let output = NSMutableData()
        guard let final = CGImageDestinationCreateWithData(output, type, 1, nil) else {
            throw VideoFrameError.encode("no writer for the record")
        }
        let options: [CFString: Any] = [kCGImageDestinationMetadata: metadata, kCGImageDestinationMergeMetadata: true]
        guard CGImageDestinationCopyImageSource(final, source, options as CFDictionary, &error) else {
            let reason = error.map { String(describing: $0.takeRetainedValue()) } ?? "no reason given"
            throw VideoFrameError.encode("record not written: \(reason)")
        }
        return output as Data
    }

    /// The DigiScope XMP namespace and prefix (SetupRecord.namespace / .prefix; repeated here so this file builds
    /// without SetupRecord's sources; VideoFrameCheck checks they are the same).
    static let namespace = "https://github.com/lballaty/iphoneScope/ns/setup/1.0/"
    static let prefix = "digiscope"

    static func gps(_ p: Place) -> [CFString: Any] {
        var gps: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: abs(p.latitude), kCGImagePropertyGPSLatitudeRef: p.latitude >= 0 ? "N" : "S",
            kCGImagePropertyGPSLongitude: abs(p.longitude), kCGImagePropertyGPSLongitudeRef: p.longitude >= 0 ? "E" : "W",
        ]
        if let alt = p.altitude {
            gps[kCGImagePropertyGPSAltitude] = abs(alt)
            gps[kCGImagePropertyGPSAltitudeRef] = alt >= 0 ? 0 : 1
        }
        return gps
    }
}
