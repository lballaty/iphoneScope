//
// File: Tools/LogTests/FileLocationTests.swift
// Description: Mac test of DigiScope/FileLocation.swift (compiled with it and the camera phone's own location writer,
//              CaptureGeo.swift, by run.sh): sample files written exactly as the camera phone writes them — a photo
//              with CaptureGeo's EXIF GPS and a video with CaptureGeo's QuickTime location — give back the same
//              location for the remote's Photos item; the same files without location give none. Also: southern and
//              western signs, altitude below sea level, ISO 6709 parsing, the bounded wait for a video, and the log
//              text never carrying coordinates. Prints PASS/FAIL per case; exit status 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-04)
// Created: 2026-12-14
//

import AVFoundation
import CoreLocation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct FileLocationTests {
    static var failures = 0
    static let dir = FileManager.default.temporaryDirectory.appendingPathComponent("filelocation-test-\(UUID().uuidString)")

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    /// A small photo; with `gps`, the EXIF GPS dictionary the camera phone writes.
    static func photo(_ name: String, gps: [CFString: Any]?) -> URL {
        let url = dir.appendingPathComponent(name)
        let ctx = CGContext(data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(gray: 0.5, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        var props: [CFString: Any] = [:]
        if let gps { props[kCGImagePropertyGPSDictionary] = gps }
        CGImageDestinationAddImage(dest, ctx.makeImage()!, props as CFDictionary)
        CGImageDestinationFinalize(dest)
        return url
    }

    /// A 10-frame video; with `metadata`, the QuickTime items the camera phone writes.
    static func video(_ name: String, metadata: [AVMetadataItem]) -> URL {
        let url = dir.appendingPathComponent(name)
        let writer = try! AVAssetWriter(outputURL: url, fileType: .mov)
        writer.metadata = metadata
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for i in 0..<10 {
            while !input.isReadyForMoreMediaData { usleep(1000) }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
            adaptor.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 10))
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        return url
    }

    static func near(_ a: Double, _ b: Double, _ tolerance: Double = 1e-6) -> Bool { abs(a - b) <= tolerance }

    static func main() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        var geo = CaptureGeo()
        let fixTime = Date(timeIntervalSince1970: 1_797_000_000.25)
        geo.position = CaptureGeo.Position(latitude: 32.648333, longitude: -16.908611, horizontalAccuracyM: 6,
                                           time: fixTime, altitudeM: 512.3, verticalAccuracyM: 4)

        // Photos: the camera phone's EXIF GPS → the same location.
        let withGPS = photo("with-gps.jpg", gps: geo.gpsDictionary)
        let p = FileLocation.fromPhoto(withGPS)
        check("photo with GPS: a location", p != nil)
        if let p {
            check("photo: latitude (N) and longitude (W, negative)", near(p.coordinate.latitude, 32.648333) && near(p.coordinate.longitude, -16.908611),
                  "\(p.coordinate)")
            check("photo: altitude", near(p.altitude, 512.3, 0.01) && p.verticalAccuracy >= 0, "\(p.altitude)")
            check("photo: horizontal accuracy", near(p.horizontalAccuracy, 6), "\(p.horizontalAccuracy)")
            // ImageIO stores the EXIF GPS time in whole seconds ("14:40:00.25" reads back "14:40:00"), so the file
            // carries the fix time to the second.
            check("photo: fix time from the GPS stamps (to the second)", p.timestamp.timeIntervalSince(fixTime) <= 0
                  && p.timestamp.timeIntervalSince(fixTime) > -1, "\(p.timestamp.timeIntervalSince1970) vs \(fixTime.timeIntervalSince1970)")
        }
        check("photo without GPS: none", FileLocation.fromPhoto(photo("no-gps.jpg", gps: nil)) == nil)

        var south = geo
        south.position = CaptureGeo.Position(latitude: -33.856784, longitude: 151.215297, horizontalAccuracyM: 12,
                                             time: fixTime, altitudeM: -3.5, verticalAccuracyM: 2)
        let s = FileLocation.fromPhoto(photo("south.jpg", gps: south.gpsDictionary))
        check("photo: southern latitude, eastern longitude, below sea level",
              s.map { near($0.coordinate.latitude, -33.856784) && near($0.coordinate.longitude, 151.215297) && near($0.altitude, -3.5, 0.01) } == true,
              "\(String(describing: s))")
        var noAltitude = geo
        noAltitude.position?.altitudeM = nil
        let n = FileLocation.fromPhoto(photo("no-alt.jpg", gps: noAltitude.gpsDictionary))
        check("photo without altitude: vertical accuracy invalid", n.map { $0.verticalAccuracy < 0 } == true)

        // Videos: the camera phone's QuickTime location → the same location.
        let v = FileLocation.fromVideoWaiting(video("with-location.mov", metadata: geo.quickTimeMetadata))
        check("video with location: a location", v != nil)
        if let v {
            check("video: latitude and longitude", near(v.coordinate.latitude, 32.648333) && near(v.coordinate.longitude, -16.908611), "\(v.coordinate)")
            check("video: altitude", near(v.altitude, 512.3, 0.01), "\(v.altitude)")
            check("video: horizontal accuracy", near(v.horizontalAccuracy, 6), "\(v.horizontalAccuracy)")
        }
        check("video without location: none", FileLocation.fromVideoWaiting(video("no-location.mov", metadata: [])) == nil)
        check("missing video file: none, within the wait",
              FileLocation.fromVideoWaiting(dir.appendingPathComponent("absent.mov")) == nil)

        // ISO 6709 as CaptureGeo writes it.
        let iso = FileLocation.parseISO6709(geo.iso6709 ?? "")
        check("ISO 6709 round trip", iso.map { near($0.latitude, 32.648333) && near($0.longitude, -16.908611) && near($0.altitude ?? 0, 512.3, 0.01) } == true,
              geo.iso6709 ?? "nil")
        check("ISO 6709 without altitude", FileLocation.parseISO6709("-33.856784+151.215297/").map { $0.altitude == nil && near($0.latitude, -33.856784) } == true)
        check("ISO 6709 unreadable: none", FileLocation.parseISO6709("nowhere") == nil && FileLocation.parseISO6709("+95.0+010.0/") == nil)

        // The log says what was used, never where.
        let line = FileLocation.logText(p, from: "EXIF GPS")
        check("log text: source and accuracy, no coordinates", line.contains("EXIF GPS") && line.contains("±6 m")
              && !line.contains("32.6") && !line.contains("16.9"), line)
        check("log text without location", FileLocation.logText(nil, from: "EXIF GPS") == "none in file")

        print(failures == 0 ? "file location: all PASS" : "file location: \(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
