//
// File: DigiScope/FileLocation.swift
// Description: The location a received photo or video carries in its own file, as the Photos item's location: the
//              remote's "Save photos on" path (PhotoTransferService.saveReceived) sets it explicitly, matching the
//              camera phone's own save (PhotoLibrary: request.location = geo.photosLocation). Photos: EXIF GPS
//              (latitude, longitude, altitude, horizontal error, fix time) as CaptureGeo.gpsDictionary writes it.
//              Videos: the QuickTime ISO 6709 location (and horizontal accuracy) as CaptureGeo.quickTimeMetadata
//              writes it. Nil when the file has none ("Record location and direction" off, or no fix).
//              UIKit-free, so the Mac test (Tools/LogTests/FileLocationTests.swift) compiles it as it is.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-04)
// Created: 2026-12-14
//

import AVFoundation
import CoreLocation
import Foundation
import ImageIO

enum FileLocation {
    /// The QuickTime key CaptureGeo writes the horizontal accuracy under.
    static let quickTimeAccuracyKey = "com.apple.quicktime.location.accuracy.horizontal"

    /// The location in a photo's EXIF GPS; nil without latitude and longitude.
    static func fromPhoto(_ url: URL) -> CLLocation? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] else { return nil }
        return fromGPS(gps)
    }

    /// EXIF GPS dictionary → location (signs from the N/S, E/W and altitude references).
    static func fromGPS(_ gps: [CFString: Any]) -> CLLocation? {
        guard let lat = number(gps[kCGImagePropertyGPSLatitude]), let lon = number(gps[kCGImagePropertyGPSLongitude]) else { return nil }
        let latitude = (gps[kCGImagePropertyGPSLatitudeRef] as? String) == "S" ? -lat : lat
        let longitude = (gps[kCGImagePropertyGPSLongitudeRef] as? String) == "W" ? -lon : lon
        guard CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: latitude, longitude: longitude)) else { return nil }
        var altitude: Double?
        if let alt = number(gps[kCGImagePropertyGPSAltitude]) {
            altitude = number(gps[kCGImagePropertyGPSAltitudeRef]) == 1 ? -alt : alt
        }
        let accuracy = number(gps[kCGImagePropertyGPSHPositioningError]) ?? 0
        var time = Date()
        if let day = gps[kCGImagePropertyGPSDateStamp] as? String, let clock = gps[kCGImagePropertyGPSTimeStamp] as? String {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            for format in ["yyyy:MM:dd HH:mm:ss.SS", "yyyy:MM:dd HH:mm:ss"] {
                f.dateFormat = format
                if let d = f.date(from: "\(day) \(clock)") { time = d; break }
            }
        }
        return CLLocation(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                          altitude: altitude ?? 0, horizontalAccuracy: accuracy,
                          verticalAccuracy: altitude != nil ? 0 : -1, timestamp: time)
    }

    /// The location in a video's QuickTime metadata (ISO 6709); nil when it has none.
    static func fromVideo(_ url: URL) async -> CLLocation? {
        let asset = AVURLAsset(url: url)
        guard let items = try? await asset.loadMetadata(for: .quickTimeMetadata) else { return nil }
        var iso: String?
        var accuracy: Double?
        for item in items {
            if item.identifier == .quickTimeMetadataLocationISO6709 {
                iso = try? await item.load(.stringValue)
            } else if (item.key as? String) == quickTimeAccuracyKey, let s = try? await item.load(.stringValue) {
                accuracy = Double(s)
            }
        }
        guard let iso, let p = parseISO6709(iso) else { return nil }
        return CLLocation(coordinate: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude),
                          altitude: p.altitude ?? 0, horizontalAccuracy: accuracy ?? 0,
                          verticalAccuracy: p.altitude != nil ? 0 : -1, timestamp: Date())
    }

    /// fromVideo for a caller on an ordinary dispatch queue (never the main thread or a Swift concurrency task): waits at
    /// most `timeout` seconds for the local file's metadata, then gives up (nil, said in the log by the caller).
    static func fromVideoWaiting(_ url: URL, timeout: Double = 2) -> CLLocation? {
        final class Box: @unchecked Sendable {
            private let lock = NSLock()
            private var stored: CLLocation?
            var value: CLLocation? {
                get { lock.lock(); defer { lock.unlock() }; return stored }
                set { lock.lock(); stored = newValue; lock.unlock() }
            }
        }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            box.value = await fromVideo(url)
            done.signal()
        }
        return done.wait(timeout: .now() + timeout) == .success ? box.value : nil
    }

    /// "+47.123456+008.123456+512.300/" (decimal degrees, optional altitude) → its parts; nil if unreadable.
    static func parseISO6709(_ s: String) -> (latitude: Double, longitude: Double, altitude: Double?)? {
        let body = s.hasSuffix("/") ? String(s.dropLast()) : s
        var parts: [String] = []
        var current = ""
        for ch in body {
            if (ch == "+" || ch == "-") && !current.isEmpty { parts.append(current); current = "" }
            current.append(ch)
        }
        if !current.isEmpty { parts.append(current) }
        guard parts.count >= 2, let lat = Double(parts[0]), let lon = Double(parts[1]),
              CLLocationCoordinate2DIsValid(CLLocationCoordinate2D(latitude: lat, longitude: lon)) else { return nil }
        return (lat, lon, parts.count >= 3 ? Double(parts[2]) : nil)
    }

    /// For the log: what was used, never the coordinates (as CaptureGeo.logText).
    static func logText(_ location: CLLocation?, from source: String) -> String {
        guard let location else { return "none in file" }
        return String(format: "from the file's %@ (±%.0f m, %@, coordinates not logged)", source, location.horizontalAccuracy,
                      location.verticalAccuracy >= 0 ? "with altitude" : "no altitude")
    }

    private static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s) }
        return nil
    }
}
