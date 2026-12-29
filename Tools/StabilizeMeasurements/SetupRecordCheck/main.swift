//
// File: Tools/StabilizeMeasurements/SetupRecordCheck/main.swift
// Description: Mac check of SetupRecord (item 4): caption, XMP in the DigiScope namespace, IPTC/TIFF caption, read back
//              from a HEIC stamped two ways: (a) ImageIO lossless metadata rewrite (CGImageDestinationCopyImageSource,
//              the design note's probe 3: are the pixels untouched?) and (b) re-encode with the metadata (the path
//              adjusted photos and Stacks take). Then a short video written with AVAssetWriter and the QuickTime keys,
//              read back. Exit status 1 on any failed check. Not part of the app.
//              Build and run (from the repo root; any HEIC photo as input, output folder outside git):
//                swiftc -O -o /tmp/setupcheck Tools/StabilizeMeasurements/SetupRecordCheck/main.swift \
//                  DigiScope/SetupRecord.swift DigiScope/PhotoNamePattern.swift DigiScope/CaptureGeo.swift DigiScope/ImageMotionMeter.swift DigiScope/PhotoTools.swift \
//                  DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift DigiScope/EdgeProtection.swift DigiScope/DiagnosticsText.swift
//                /tmp/setupcheck <photo.heic> /tmp/setupcheck-out
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): Build 5 Astro records
//               (Lucky, long stack, star trails) stamped onto a photo carrying Lucky's own EXIF record
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               Lucky caption "Lucky best N of M" names no target; target field "Whole picture"
//

import AVFoundation
import CoreImage
import Foundation
import ImageIO

let arguments = CommandLine.arguments
guard arguments.count == 3, let input = try? Data(contentsOf: URL(fileURLWithPath: arguments[1])) else {
    print("usage: setupcheck <photo.heic> <output folder>")
    exit(2)
}
let outDir = URL(fileURLWithPath: arguments[2])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "PASS" : "FAIL", what)
    if !ok { failures += 1 }
}

var r = SetupRecord()
r.appVersion = "1.0"; r.appBuild = "4"
r.framingName = "Railing east"; r.framingFields = ["Scope: test scope", "Eyepiece: 25x"]
r.configurationName = "Daylight 1x"; r.configurationChanged = true; r.configurationChanges = ["exposure", "zoom"]
r.mode = .stack; r.framesTaken = 12; r.framesUsed = 9
r.trigger = .steady; r.steadyWaitSeconds = 1.4
r.focusMode = "locked"; r.lensPosition = 1
r.exposureMode = "manual"; r.exposureSeconds = 1.0 / 332; r.iso = 32; r.exposureBiasEV = -3
r.whiteBalanceMode = "auto"; r.zoom = 1; r.raw = false
r.pictureHaze = "High"; r.pictureDetail = 1
r.shakeLevel = .still; r.sensorPeakRadPerSec = 0.004; r.pictureSpeedPhotoPxPerSec = 14; r.shimmerPhotoPx = 0.3
r.thermalState = "nominal"; r.batteryPercent = 80; r.charging = false
let expectedCaption = "justScope · Stack 9 of 12 · Steady · Framing \"Railing east\" · Config \"Daylight 1x\" (changed) · 1/332 s ISO 32 · zoom 1.0×"
print("caption:", r.caption)
check(r.caption == expectedCaption, "caption matches the design note's example")
check(SetupRecord.number(0.1 + 0.2) == "0.3" && SetupRecord.number(-3) == "-3", "numbers are plain decimals")
// Typed names never reach the log (build 4, operator rule 2026-12-11): the logged caption marks them as user
// text, and the always-on log's redaction turns them into tags.
let logged = DiagnosticsText.redactUserText(r.caption(name: DiagnosticsText.userText))
print("logged caption:", logged)
check(!logged.contains("Railing east") && !logged.contains("Daylight 1x") && logged.contains("‹text"),
      "logged caption carries no typed name (tags instead)")

func pixels(_ data: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let provider = image.dataProvider?.data else { return nil }
    return provider as Data
}
func verify(_ data: Data, _ label: String) {
    let back = SetupRecord.readFields(from: data)
    check(back.caption == r.caption, "\(label): dc:description caption read back")
    let expected = Dictionary(r.fields, uniquingKeysWith: { a, _ in a })
    let missing = expected.filter { back.fields[$0.key] != $0.value }.map(\.key)
    check(missing.isEmpty, "\(label): all \(expected.count) DigiScope fields read back" + (missing.isEmpty ? "" : " (missing/different: \(missing))"))
    check(back.framingFields == r.framingFields, "\(label): framing fields read back as an ordered list")
    let props = CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) } as? [CFString: Any]
    let iptc = (props?[kCGImagePropertyIPTCDictionary] as? [CFString: Any])?[kCGImagePropertyIPTCCaptionAbstract] as? String
    let tiff = (props?[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFImageDescription] as? String
    check(iptc == r.caption, "\(label): IPTC Caption-Abstract")
    check(tiff == r.caption, "\(label): TIFF/EXIF ImageDescription")
}

guard let source = CGImageSourceCreateWithData(input as CFData, nil), let type = CGImageSourceGetType(source),
      let xmp = r.xmp() else { print("FAIL cannot read input or build XMP"); exit(1) }
print("input type:", type)

// (a) Lossless rewrite (merge into the existing metadata).
let lossless = NSMutableData()
if let dest = CGImageDestinationCreateWithData(lossless, type, 1, nil) {
    var props: [CFString: Any] = [:]
    r.addCaption(to: &props)
    let options: [CFString: Any] = [kCGImageDestinationMetadata: xmp, kCGImageDestinationMergeMetadata: true]
    var error: Unmanaged<CFError>?
    let ok = CGImageDestinationCopyImageSource(dest, source, options as CFDictionary, &error)
    print("lossless rewrite reported:", ok, error.map { String(describing: $0.takeRetainedValue()) } ?? "")
    if ok {
        let data = lossless as Data
        try? data.write(to: outDir.appendingPathComponent("stamped-lossless.heic"))
        verify(data, "lossless")
        check(pixels(data) == pixels(input), "lossless: decoded pixels identical to the input (not re-encoded)")
        print(String(format: "lossless: %d -> %d bytes", input.count, data.count))
    } else {
        check(false, "lossless rewrite succeeded")
    }
}

// (b) Re-encode with the metadata (adjusted photos and Stacks are re-encoded anyway).
let encoded = NSMutableData()
if let dest = CGImageDestinationCreateWithData(encoded, type, 1, nil),
   let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
    var props = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
    r.addCaption(to: &props)
    // Properties and XMP together: the XMP is merged with the properties' own XMP equivalents.
    CGImageDestinationAddImageAndMetadata(dest, image, xmp, nil)
    CGImageDestinationSetProperties(dest, props as CFDictionary)
    if CGImageDestinationFinalize(dest) {
        let data = encoded as Data
        try? data.write(to: outDir.appendingPathComponent("stamped-encoded.heic"))
        verify(data, "re-encoded")
    } else {
        check(false, "re-encode finalised")
    }
}

// (c) The app's own stamping function (SetupRecord.stamped), as used before saving: on the camera's HEIC, and on a
// photo re-encoded by PhotoTools.encode (the Stack and adjusted-photo path).
let direct = r.stamped(input)
if let data = direct.data {
    verify(data, "stamped() camera HEIC")
    check(pixels(data) == pixels(input), "stamped() camera HEIC: pixels identical (not re-encoded)")
} else { check(false, "stamped() camera HEIC: \(direct.problem ?? "?")") }
if let upright = PhotoTools.uprightImage(input),
   let encoded = PhotoTools.encode(upright, likeOriginal: input, context: CIContext()) {
    let st = r.stamped(encoded)
    if let data = st.data {
        verify(data, "stamped() re-encoded photo")
        check(pixels(data) == pixels(encoded), "stamped() re-encoded photo: pixels identical to the encode")
    } else { check(false, "stamped() re-encoded photo: \(st.problem ?? "?")") }
} else { check(false, "PhotoTools.encode produced a photo") }
let garbage = r.stamped(Data([1, 2, 3]))
check(garbage.data == nil && garbage.problem != nil, "stamped() on unreadable bytes returns a reason, not a crash")

// Video: 10 frames with the QuickTime keys, read back.
let videoURL = outDir.appendingPathComponent("stamped.mov")
try? FileManager.default.removeItem(at: videoURL)
let writer = try! AVAssetWriter(outputURL: videoURL, fileType: .mov)
writer.metadata = r.quickTimeMetadata
let input2 = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input2, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
writer.add(input2)
writer.startWriting()
writer.startSession(atSourceTime: .zero)
for i in 0..<10 {
    while !input2.isReadyForMoreMediaData { usleep(1000) }
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    adaptor.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 10))
}
input2.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
let asset = AVURLAsset(url: videoURL)
let readGroup = DispatchSemaphore(value: 0)
var videoItems: [AVMetadataItem] = []
Task {
    videoItems = (try? await asset.loadMetadata(for: .quickTimeMetadata)) ?? []
    readGroup.signal()
}
readGroup.wait()
var keys: [String: String] = [:]
for item in videoItems {
    if let key = item.key as? String {
        keys[key] = (try? awaitValue(item)) ?? nil
    }
}
func awaitValue(_ item: AVMetadataItem) throws -> String? {
    let s = DispatchSemaphore(value: 0)
    var out: String?
    Task { out = try? await item.load(.stringValue); s.signal() }
    s.wait()
    return out
}
check(keys[AVMetadataKey.quickTimeMetadataKeyDescription.rawValue] == r.caption, "video: description = caption")
let missingVideo = r.fields.filter { keys[SetupRecord.quickTimeKeyPrefix + $0.0] != $0.1 }.map(\.0)
check(missingVideo.isEmpty, "video: all \(r.fields.count) DigiScope keys read back" + (missingVideo.isEmpty ? "" : " (missing: \(missingVideo))"))

// Build 5 Astro results (2026-12-14): Lucky, long stack and star trails get the same setup record as every other
// photo. Each is stamped (CaptureStamp, as the app does) onto a combined photo that already carries Lucky's own
// EXIF record, which must survive; the picture must not be re-encoded.
func astro(_ mode: SetupRecord.Mode, target: String?, taken: Int, used: Int) -> SetupRecord {
    var a = r
    a.mode = mode; a.target = target; a.framesTaken = taken; a.framesUsed = used
    a.trigger = .shutter; a.steadyWaitSeconds = nil
    return a
}
// The target as the app records it (LuckyCapture: LuckyImaging.Target.recordName; E30, was "Moon").
let luckyRecord = astro(.lucky, target: "Whole picture", taken: 400, used: 38)
let longRecord = astro(.longStack, target: nil, taken: 300, used: 287)
var trailsRecord = astro(.starTrails, target: nil, taken: 60, used: 60)
trailsRecord.trigger = .repeatRun; trailsRecord.repeatTotal = 60; trailsRecord.repeatIntervalSeconds = 30
check(luckyRecord.caption.hasPrefix("justScope · Lucky best 38 of 400 · "), "Lucky caption: \(luckyRecord.caption)")
// E30 (operator 2026-12-29, "I didn't shoot the moon though"): the caption names no celestial body and no target.
check(!["Moon", "Planet", "Whole picture"].contains { luckyRecord.caption.contains($0) }, "Lucky caption names no target: \(luckyRecord.caption)")
check(longRecord.caption.hasPrefix("justScope · Long stack 287 of 300 · "), "long stack caption: \(longRecord.caption)")
check(trailsRecord.caption.hasPrefix("justScope · Star trails of 60 · Repeat · "), "star trails caption: \(trailsRecord.caption)")
check(luckyRecord.fields.contains { $0 == ("target", "Whole picture") } && !longRecord.fields.contains { $0.0 == "target" },
      "target field only on Lucky")
let luckyText = "justScope Lucky (whole picture): best 38 of 400 frames, 1/500 s, ISO 100"
let withLuckyExif = NSMutableData()
if let dest = CGImageDestinationCreateWithData(withLuckyExif, type, 1, nil) {
    let props: [CFString: Any] = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: luckyText]]
    CGImageDestinationAddImageFromSource(dest, source, 0, props as CFDictionary)
    CGImageDestinationFinalize(dest)
}
let combined = withLuckyExif as Data
for (label, record) in [("Lucky", luckyRecord), ("long stack", longRecord), ("star trails", trailsRecord)] {
    let out = CaptureStamp.stamped(combined, setup: record, geo: nil)
    guard let data = out.data else { check(false, "\(label): stamped (\(out.problem ?? "no reason"))"); continue }
    let back = SetupRecord.readFields(from: data)
    check(back.fields["mode"] == record.mode.rawValue && back.fields["framesUsed"] == "\(record.framesUsed ?? -1)"
          && back.fields["framesTaken"] == "\(record.framesTaken ?? -1)" && back.fields["target"] == record.target,
          "\(label): mode, frames and target read back (\(back.fields["mode"] ?? "-"), \(back.fields["framesUsed"] ?? "-") of \(back.fields["framesTaken"] ?? "-"))")
    check(back.caption == record.caption, "\(label): caption read back")
    let exif = CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) } as? [CFString: Any]
    let comment = (exif?[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifUserComment] as? String
    check(comment == luckyText, "\(label): the photo's own EXIF record kept (\(comment ?? "missing"))")
    check(pixels(data) == pixels(combined), "\(label): pixels identical (not re-encoded)")
}

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
