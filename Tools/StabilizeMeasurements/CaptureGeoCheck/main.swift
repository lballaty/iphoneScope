//
// File: Tools/StabilizeMeasurements/CaptureGeoCheck/main.swift
// Description: Mac check of CaptureGeo (capture location, direction, elevation, temperature): snapshot validation
//              (missing, stale, vague, uncalibrated, pointing straight up), the rear-camera axis maths, EXIF GPS
//              written through the properties path (the camera customiser's and the live-frame encoder's form) and
//              read back on HEIC and JPEG, GPS kept through the re-encode path (PhotoTools.encode: adjusted photos,
//              Stacks), the lossless stamp (CaptureStamp) keeping GPS, other EXIF and the pixels, a location-only
//              stamp with the setup record off, QuickTime location/direction read back from a video, and the cached
//              fix across permission changes (revoked, approximate, late callbacks, allowed again).
//              Exit status 1 on any failed check. Not part of the app.
//              Build and run (from the repo root; output folder outside git):
//                swiftc -O -o /tmp/geocheck Tools/StabilizeMeasurements/CaptureGeoCheck/main.swift \
//                  DigiScope/CaptureGeo.swift DigiScope/SetupRecord.swift DigiScope/PhotoNamePattern.swift DigiScope/ImageMotionMeter.swift \
//                  DigiScope/PhotoTools.swift DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift DigiScope/EdgeProtection.swift \
//                  DigiScope/DiagnosticsText.swift
//                /tmp/geocheck /tmp/geocheck-out
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-13-worker-d03fd7-02)
// Created: 2026-12-13
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               geofix): no position worse than 100 m
//

import AVFoundation
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else { print("usage: geocheck <output folder>"); exit(2) }
let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "PASS" : "FAIL", what)
    if !ok { failures += 1 }
}
func near(_ a: Double?, _ b: Double, _ tol: Double) -> Bool { a.map { abs($0 - b) <= tol } ?? false }
func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init) }

let now = Date(timeIntervalSince1970: 1_797_170_706) // 2026-12-13 14:05:06 UTC
var full = CaptureGeo()
full.position = .init(latitude: -33.856789, longitude: 151.215123, horizontalAccuracyM: 6, time: now.addingTimeInterval(-20),
                      altitudeM: 42.25, verticalAccuracyM: 4)
full.aim = .init(elevationDeg: 12.34, headingDeg: 231.56, headingReference: "T", headingCalibration: "high", time: now.addingTimeInterval(-0.05))

// 1. Validation
let v = full.validated(now: now)
check(v.position == full.position && v.aim?.headingDeg != nil && v.omitted.isEmpty, "valid snapshot kept whole")
var stale = full; stale.position?.time = now.addingTimeInterval(-3600)
check(stale.validated(now: now).position == nil && stale.validated(now: now).aim != nil, "stale fix dropped, aim kept")
check(stale.validated(now: now, positionMaxAge: .infinity).position != nil, "the same fix kept when the location setting says it is still current (tracking with a distance filter, or one fix per session)")
var vague = full; vague.position?.horizontalAccuracyM = 5000
check(vague.validated(now: now).position == nil, "vague fix (5 km) dropped")
// Lead decision 2026-12-29: no position worse than 100 m (a field log showed a ±349 m fix written); 100 m itself is kept.
var coarse = full; coarse.position?.horizontalAccuracyM = 349
let coarseV = coarse.validated(now: now)
check(coarseV.position == nil && coarseV.omitted.contains("location: fix ±349 m worse than the 100 m limit"),
      "a ±349 m fix is left out, and the reason says so (\(coarseV.omitted))")
var edge = full; edge.position?.horizontalAccuracyM = 100
check(edge.validated(now: now).position != nil, "a ±100 m fix is kept (its accuracy goes into the photo)")
var invalid = full; invalid.position?.horizontalAccuracyM = -1
check(invalid.validated(now: now).position == nil, "invalid accuracy (-1, Core Location's 'no fix') dropped")
var noAlt = full; noAlt.position?.verticalAccuracyM = -1
let noAltV = noAlt.validated(now: now)
check(noAltV.position != nil && noAltV.position?.altitudeM == nil, "GPS altitude without valid vertical accuracy dropped, position kept")
var up = full; up.aim?.elevationDeg = 80
let upV = up.validated(now: now)
check(upV.aim?.headingDeg == nil && near(upV.aim?.elevationDeg, 80, 0.001), "pointing 80° up: elevation kept, heading dropped")
var uncal = full; uncal.aim?.headingCalibration = "uncalibrated"
check(uncal.validated(now: now).aim?.headingDeg == nil, "uncalibrated compass: heading dropped")
var oldAim = full; oldAim.aim?.time = now.addingTimeInterval(-5)
check(oldAim.validated(now: now).aim == nil, "attitude 5 s old dropped")
var temp = full; temp.temperature = .init(celsius: 4.5, source: "", measuredAt: now)
check(temp.validated(now: now).temperature == nil, "temperature without a source dropped")
temp.temperature = .init(celsius: 4.5, source: "Test sensor", measuredAt: now.addingTimeInterval(-60))
check(temp.validated(now: now).temperature?.celsius == 4.5, "temperature with source and time kept")
temp.temperature?.celsius = 85
check(temp.validated(now: now).temperature == nil, "temperature 85 °C (phone-body range) rejected")
check(CaptureGeo().validated(now: now).isEmpty && CaptureGeo().gpsDictionary == nil, "nothing available: empty, no GPS written")
let logged = v.logText
check(!logged.contains("33.85") && !logged.contains("151.2"), "log line carries no coordinates: \(logged)")

// 2. Camera axis (rows of Core Motion's attitude matrix; x north, y west, z up)
func axis(_ r: (Double, Double, Double)) -> (Double, Double) { let a = CaptureGeo.cameraAxis(m31: r.0, m32: r.1, m33: r.2); return (a.elevationDeg, a.headingDeg) }
var a = axis((-1, 0, 0)); check(near(a.0, 0, 1e-9) && near(a.1, 0, 1e-9), "upright, screen to the south: camera level, north")
a = axis((0, 1, 0)); check(near(a.1, 90, 1e-9), "screen faces west: camera east (90°)")
a = axis((0, -1, 0)); check(near(a.1, 270, 1e-9), "screen faces east: camera west (270°)")
a = axis((0, 0, 1)); check(near(a.0, -90, 1e-9), "flat, screen up: camera straight down (-90°)")
let t = 30 * Double.pi / 180
a = axis((-cos(t), 0, -sin(t))); check(near(a.0, 30, 1e-9) && near(a.1, 0, 1e-9), "tilted back 30°: camera 30° up, north")

// 3. EXIF GPS through the properties path (what the camera customiser and FrameSaving write)
let w = 96, h = 64
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
for x in 0..<w { ctx.setFillColor(red: Double(x) / Double(w), green: 0.4, blue: 0.6, alpha: 1); ctx.fill(CGRect(x: x, y: 0, width: 1, height: h)) }
let image = ctx.makeImage()!
func gpsChecks(_ gps: [CFString: Any]?, _ label: String) {
    check(near(num(gps?[kCGImagePropertyGPSLatitude]), 33.856789, 1e-5) && gps?[kCGImagePropertyGPSLatitudeRef] as? String == "S", "\(label): latitude (S) read back")
    check(near(num(gps?[kCGImagePropertyGPSLongitude]), 151.215123, 1e-5) && gps?[kCGImagePropertyGPSLongitudeRef] as? String == "E", "\(label): longitude (E) read back")
    check(near(num(gps?[kCGImagePropertyGPSAltitude]), 42.25, 0.01) && num(gps?[kCGImagePropertyGPSAltitudeRef]) == 0, "\(label): GPS altitude read back")
    check(near(num(gps?[kCGImagePropertyGPSImgDirection]), 231.56, 0.01) && gps?[kCGImagePropertyGPSImgDirectionRef] as? String == "T", "\(label): camera direction (true) read back")
    check(near(num(gps?[kCGImagePropertyGPSHPositioningError]), 6, 0.01), "\(label): horizontal error read back")
    check(gps?[kCGImagePropertyGPSDateStamp] as? String == "2026:12:13", "\(label): GPS date (UTC) read back: \(gps?[kCGImagePropertyGPSDateStamp] ?? "none")")
    check(gps?[kCGImagePropertyGPSTrack] == nil && gps?[kCGImagePropertyGPSSpeed] == nil, "\(label): no travel course or speed written")
}
var originals: [String: Data] = [:]
for type in [UTType.heic, UTType.jpeg] {
    let d = NSMutableData()
    let dest = CGImageDestinationCreateWithData(d, type.identifier as CFString, 1, nil)!
    var props: [CFString: Any] = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifLensModel: "check lens", kCGImagePropertyExifExposureTime: 0.004]]
    v.addGPS(to: &props)
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    CGImageDestinationFinalize(dest)
    let data = d as Data
    originals[type.preferredFilenameExtension!] = data
    try? data.write(to: outDir.appendingPathComponent("gps.\(type.preferredFilenameExtension!)"))
    gpsChecks(CaptureStamp.readGPS(from: data), "\(type.preferredFilenameExtension!) written with GPS")
}
// The String-keyed form (AVCapturePhoto.metadata / CIImage properties) holds the same dictionary.
var avMeta: [String: Any] = ["{Exif}": ["LensModel": "x"]]
v.addGPS(to: &avMeta)
check((avMeta[kCGImagePropertyGPSDictionary as String] as? [String: Any])?.count == v.gpsDictionary?.count, "String-keyed GPS dictionary for the camera customiser")
// Live-frame path: CIContext.heifRepresentation with the properties (FrameSaving.photo).
let ci = CIContext()
var frameProps: [String: Any] = [kCGImagePropertyExifDictionary as String: [kCGImagePropertyExifExposureTime as String: 0.01]]
v.addGPS(to: &frameProps)
if let heif = ci.heifRepresentation(of: CIImage(cgImage: image).settingProperties(frameProps), format: .RGBA8,
                                    colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [:]) {
    gpsChecks(CaptureStamp.readGPS(from: heif), "live-frame HEIC (CIContext)")
} else { check(false, "live-frame HEIC encoded") }

// 4. Re-encode path keeps GPS (adjusted photos, Stacks from the reference frame)
let heic = originals["heic"]!
if let upright = PhotoTools.uprightImage(heic), let enc = PhotoTools.encode(upright, likeOriginal: heic, context: ci) {
    gpsChecks(CaptureStamp.readGPS(from: enc), "PhotoTools.encode (adjusted/Stack)")
} else { check(false, "PhotoTools.encode produced a photo") }

// 5. Lossless stamp: setup + geo, and geo only
func pixels(_ data: Data) -> Data? {
    CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }?.dataProvider?.data as Data?
}
func exifLens(_ data: Data) -> String? {
    ((CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) } as? [CFString: Any])?[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifLensModel] as? String
}
var setup = SetupRecord(); setup.appVersion = "1.0"; setup.mode = .single; setup.zoom = 1
for (ext, data) in originals {
    for (label, rec) in [("setup+geo", Optional(setup)), ("geo only", nil)] {
        let st = CaptureStamp.stamped(data, setup: rec, geo: v)
        guard let out = st.data else { check(false, "\(ext) \(label): stamp \(st.problem ?? "?")"); continue }
        gpsChecks(CaptureStamp.readGPS(from: out), "\(ext) \(label) stamp keeps GPS")
        check(pixels(out) == pixels(data), "\(ext) \(label): pixels identical (not re-encoded)")
        check(exifLens(out) == "check lens", "\(ext) \(label): other EXIF kept")
        let back = SetupRecord.readFields(from: out)
        check(back.fields["aimElevationDeg"] == "12.3" && back.fields["aimHeadingReference"] == "true" && back.fields["gpsAltitudeM"] == "42.25",
              "\(ext) \(label): elevation, heading reference, GPS altitude in the DigiScope namespace")
        check((rec == nil) == (back.caption == nil), "\(ext) \(label): caption only with the setup record")
        try? out.write(to: outDir.appendingPathComponent("stamped-\(label.replacingOccurrences(of: " ", with: "-")).\(ext)"))
    }
}
let nothing = CaptureStamp.stamped(heic, setup: nil, geo: CaptureGeo())
check(nothing.data == heic, "nothing to record: bytes returned untouched")
let garbage = CaptureStamp.stamped(Data([1, 2, 3]), setup: nil, geo: v)
check(garbage.data == nil && garbage.problem != nil, "unreadable bytes: a reason, not a crash")

// 6. Video: QuickTime location and direction
check(v.iso6709 == "-33.856789+151.215123+42.250/", "ISO 6709 string: \(v.iso6709 ?? "nil")")
let videoURL = outDir.appendingPathComponent("geo.mov")
try? FileManager.default.removeItem(at: videoURL)
let writer = try! AVAssetWriter(outputURL: videoURL, fileType: .mov)
writer.metadata = setup.quickTimeMetadata + v.quickTimeMetadata
let vin = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vin, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
writer.add(vin); writer.startWriting(); writer.startSession(atSourceTime: .zero)
for i in 0..<5 {
    while !vin.isReadyForMoreMediaData { usleep(1000) }
    var pb: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    adaptor.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 10))
}
vin.markAsFinished()
let sem = DispatchSemaphore(value: 0); writer.finishWriting { sem.signal() }; sem.wait()
var keys: [String: String] = [:]
let rs = DispatchSemaphore(value: 0)
Task {
    let items = (try? await AVURLAsset(url: videoURL).loadMetadata(for: .quickTimeMetadata)) ?? []
    for item in items { if let k = item.key as? String { keys[k] = try? await item.load(.stringValue) } }
    rs.signal()
}
rs.wait()
check(keys[AVMetadataKey.quickTimeMetadataKeyLocationISO6709.rawValue] == v.iso6709, "video: ISO 6709 location read back")
check(keys[AVMetadataKey.quickTimeMetadataKeyDirectionFacing.rawValue] == "231.6", "video: facing direction read back")
check(keys[SetupRecord.quickTimeKeyPrefix + "aimElevationDeg"] == "12.3", "video: aim elevation key read back")
check(keys[AVMetadataKey.quickTimeMetadataKeyDescription.rawValue] == setup.caption, "video: setup caption still there")

// 7. Cached fix and permission changes (lead review 2026-12-13 14:22): a fix from before a revocation or a switch
// to approximate is never handed out again, and late callbacks are refused.
check(GeoPositionCache.checkSequence(fix: full.position!).isEmpty, "permission sequence: " + (GeoPositionCache.checkSequence(fix: full.position!).first ?? "all steps hold"))
let cache = GeoPositionCache(permission: .allowed(precise: true))
check(cache.offer(full.position!) && cache.current().position == full.position, "allowed + precise: fix cached and handed out")
check(cache.setPermission(.denied) && cache.current().position == nil, "revoked: cached fix cleared at once")
check(!cache.offer(full.position!) && cache.current().reason == "location: not allowed", "late callback after revocation refused")
cache.setPermission(.allowed(precise: true))
check(cache.current().position == nil && cache.current().reason == "location: no fix yet", "allowed again: the old fix does not come back")
check(cache.offer(full.position!), "allowed again: a new fix is taken")
check(cache.setPermission(.allowed(precise: false)) && cache.current().position == nil, "switched to approximate: fix cleared")
check(!cache.offer(full.position!) && cache.current().reason?.contains("approximate") == true, "approximate: new fixes refused, reason given")
cache.setPermission(.allowed(precise: true)); cache.offer(full.position!); cache.clear()
check(cache.current().position == nil, "setting off: fix cleared")
check(!cache.setPermission(.allowed(precise: true)), "same permission again: nothing cleared")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
