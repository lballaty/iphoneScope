//
// File: DigiScope/CaptureGeo.swift
// Description: Where a photo or video was taken and which way the scope pointed, snapshotted on the camera phone
//              when the shot is taken (Design/Capture-Location-And-Direction.md): GPS position and GPS altitude,
//              the rear camera's compass direction and its elevation above the horizon (from the camera axis, not
//              the phone's travel course), and an outside air temperature when a credible, authorised source gives
//              one (none is approved yet, so it is omitted). Each input is checked when the snapshot is taken;
//              a missing, stale or unreliable input is left out on its own and the rest is still recorded.
//              Written as standard EXIF GPS (position, altitude, image direction), standard QuickTime location
//              and facing direction for videos, and the full detail in the DigiScope XMP namespace / QuickTime
//              keys. Plain Foundation + ImageIO + AVFoundation, so it builds and is checked on a Mac
//              (Tools/StabilizeMeasurements/CaptureGeoCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-13-worker-d03fd7-02)
// Created: 2026-12-13
//

import AVFoundation
import Foundation
import ImageIO

/// One snapshot of where and which way, as recorded in one photo or video. Every part is optional.
struct CaptureGeo: Equatable {
    /// UserDefaults key of "Record location and direction" (off unless turned on: it needs location permission).
    static let settingKey = "recordLocationInPhotos"

    struct Position: Equatable {
        var latitude: Double
        var longitude: Double
        /// Radius of uncertainty (m), as Core Location reports it.
        var horizontalAccuracyM: Double
        /// When the fix was made.
        var time: Date
        /// GPS altitude above mean sea level (m), only with a valid vertical accuracy. Not the camera's aim.
        var altitudeM: Double?
        var verticalAccuracyM: Double?
    }

    /// Which way the rear camera points, from the phone's attitude (device motion).
    struct Aim: Equatable {
        /// Angle of the camera axis above the horizon (degrees, + up, − down).
        var elevationDeg: Double
        /// Compass direction of the camera axis (degrees clockwise from north), nil when unreliable
        /// (camera pointing nearly straight up or down, or the compass uncalibrated).
        var headingDeg: Double? = nil
        /// "T" true north, "M" magnetic north (EXIF GPSImgDirectionRef).
        var headingReference: String? = nil
        /// Compass calibration as Core Motion reports it: high, medium, low.
        var headingCalibration: String? = nil
        var time: Date
    }

    /// Outside air temperature from an authorised source (a weather service, an external sensor). Never the
    /// phone's battery or body temperature, never inferred from white balance.
    struct AirTemperature: Equatable {
        var celsius: Double
        /// Who measured it, e.g. "WeatherKit" or "BLE sensor <model>".
        var source: String
        var measuredAt: Date
    }

    var position: Position?
    var aim: Aim?
    var temperature: AirTemperature?
    /// Why each left-out part was left out (for the log; never the coordinates themselves).
    var omitted: [String] = []

    var isEmpty: Bool { position == nil && aim == nil && temperature == nil }

    // MARK: - Validation

    /// Limits for a usable input. A digiscope stands still, so a fix a few minutes old is still where the
    /// scope is; a fix older than this, or vaguer, is left out.
    static let maxPositionAge: TimeInterval = 600
    static let maxHorizontalAccuracyM = 1000.0
    static let maxVerticalAccuracyM = 200.0
    /// The attitude sample must be this fresh (device motion runs at ~30 Hz).
    static let maxAimAge: TimeInterval = 1
    /// Above this elevation the compass direction of the camera axis is meaningless (it points at the sky
    /// or the ground), so no heading is recorded.
    static let maxHeadingElevationDeg = 75.0
    static let maxTemperatureAge: TimeInterval = 3600
    static let temperatureRangeC = -90.0...60.0

    /// The snapshot keeping only valid parts, each dropped part with its reason in `omitted`.
    func validated(now: Date) -> CaptureGeo {
        var out = CaptureGeo(omitted: omitted)
        if var p = position {
            let age = now.timeIntervalSince(p.time)
            if !(-90...90).contains(p.latitude) || !(-180...180).contains(p.longitude)
                || !p.latitude.isFinite || !p.longitude.isFinite {
                out.omitted.append("location: invalid coordinates")
            } else if !(p.horizontalAccuracyM > 0) || p.horizontalAccuracyM > Self.maxHorizontalAccuracyM {
                out.omitted.append(String(format: "location: accuracy %.0f m not usable", p.horizontalAccuracyM))
            } else if age > Self.maxPositionAge || age < -60 {
                out.omitted.append(String(format: "location: fix %.0f s old (limit %.0f s)", age, Self.maxPositionAge))
            } else {
                if let alt = p.altitudeM, let va = p.verticalAccuracyM, alt.isFinite, va > 0, va <= Self.maxVerticalAccuracyM {
                    // kept
                } else if p.altitudeM != nil {
                    out.omitted.append("GPS altitude: no valid vertical accuracy")
                    p.altitudeM = nil
                    p.verticalAccuracyM = nil
                }
                out.position = p
            }
        }
        if var a = aim {
            let age = now.timeIntervalSince(a.time)
            if !a.elevationDeg.isFinite || abs(a.elevationDeg) > 90 {
                out.omitted.append("aim: invalid elevation")
            } else if age > Self.maxAimAge || age < -1 {
                out.omitted.append(String(format: "aim: attitude %.1f s old", age))
            } else {
                if let h = a.headingDeg {
                    if !h.isFinite {
                        a.headingDeg = nil
                        out.omitted.append("direction: invalid")
                    } else if abs(a.elevationDeg) > Self.maxHeadingElevationDeg {
                        a.headingDeg = nil
                        out.omitted.append(String(format: "direction: camera %.0f° from level, compass direction meaningless", a.elevationDeg))
                    } else if a.headingCalibration == nil || a.headingCalibration == "uncalibrated" {
                        a.headingDeg = nil
                        out.omitted.append("direction: compass uncalibrated")
                    } else {
                        a.headingDeg = Self.normalisedDegrees(h)
                    }
                }
                if a.headingDeg == nil { a.headingReference = nil; a.headingCalibration = nil }
                out.aim = a
            }
        }
        if let t = temperature {
            let age = now.timeIntervalSince(t.measuredAt)
            if t.source.trimmingCharacters(in: .whitespaces).isEmpty {
                out.omitted.append("temperature: no source")
            } else if !Self.temperatureRangeC.contains(t.celsius) {
                out.omitted.append("temperature: out of range")
            } else if age > Self.maxTemperatureAge || age < -60 {
                out.omitted.append(String(format: "temperature: %.0f s old", age))
            } else {
                out.temperature = t
            }
        }
        return out
    }

    static func normalisedDegrees(_ d: Double) -> Double {
        let r = d.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }

    // MARK: - Camera axis from the phone's attitude

    /// Elevation and compass direction of the rear camera axis from the bottom row (m31, m32, m33) of Core
    /// Motion's attitude rotation matrix in a north-referenced frame (x north, y west, z up). The matrix maps
    /// reference coordinates to the phone's, so its third row is the phone's z axis (out of the screen) in the
    /// reference frame; the rear camera looks along −z. The phone's travel course plays no part.
    static func cameraAxis(m31: Double, m32: Double, m33: Double) -> (elevationDeg: Double, headingDeg: Double) {
        let north = -m31, east = m32, up = -m33
        let elevation = asin(max(-1, min(1, up))) * 180 / .pi
        let heading = normalisedDegrees(atan2(east, north) * 180 / .pi)
        return (elevation, heading)
    }

    // MARK: - Log (no coordinates)

    /// One line for the always-on log: what was recorded and what was left out, never the coordinates.
    var logText: String {
        var parts: [String] = []
        if let p = position {
            parts.append(String(format: "location recorded (±%.0f m%@, coordinates not logged)", p.horizontalAccuracyM,
                                p.altitudeM != nil ? String(format: ", GPS altitude ±%.0f m", p.verticalAccuracyM ?? 0) : ", no GPS altitude"))
        }
        if let a = aim {
            parts.append(String(format: "aim %.1f° %@", abs(a.elevationDeg), a.elevationDeg >= 0 ? "up" : "down"))
            if let h = a.headingDeg {
                parts.append(String(format: "direction %.0f° %@ (%@ calibration)", h, a.headingReference == "T" ? "true" : "magnetic",
                                    a.headingCalibration ?? "?"))
            }
        }
        if let t = temperature { parts.append(String(format: "outside %.1f °C from %@", t.celsius, t.source)) }
        if parts.isEmpty { parts.append("nothing recorded") }
        if !omitted.isEmpty { parts.append("left out: " + omitted.joined(separator: "; ")) }
        return parts.joined(separator: ", ")
    }

    // MARK: - Photos: standard EXIF GPS

    /// The EXIF GPS dictionary (ImageIO property names) for position, GPS altitude and the camera's direction.
    /// Nil if there is nothing to write. No GPSTrack/GPSSpeed: the phone's travel course is not the scope's.
    var gpsDictionary: [CFString: Any]? {
        var gps: [CFString: Any] = [:]
        if let p = position {
            gps[kCGImagePropertyGPSLatitude] = abs(p.latitude)
            gps[kCGImagePropertyGPSLatitudeRef] = p.latitude >= 0 ? "N" : "S"
            gps[kCGImagePropertyGPSLongitude] = abs(p.longitude)
            gps[kCGImagePropertyGPSLongitudeRef] = p.longitude >= 0 ? "E" : "W"
            gps[kCGImagePropertyGPSHPositioningError] = p.horizontalAccuracyM
            let utc = Self.utcFormatter
            utc.dateFormat = "yyyy:MM:dd"
            gps[kCGImagePropertyGPSDateStamp] = utc.string(from: p.time)
            utc.dateFormat = "HH:mm:ss.SS"
            gps[kCGImagePropertyGPSTimeStamp] = utc.string(from: p.time)
            if let alt = p.altitudeM {
                gps[kCGImagePropertyGPSAltitude] = abs(alt)
                gps[kCGImagePropertyGPSAltitudeRef] = alt >= 0 ? 0 : 1
            }
        }
        if let a = aim, let h = a.headingDeg, let ref = a.headingReference {
            gps[kCGImagePropertyGPSImgDirection] = h
            gps[kCGImagePropertyGPSImgDirectionRef] = ref
        }
        return gps.isEmpty ? nil : gps
    }

    private static var utcFormatter: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }

    /// Image properties with this snapshot's GPS added (any existing GPS dictionary replaced).
    func addGPS(to properties: inout [CFString: Any]) {
        guard let gps = gpsDictionary else { return }
        properties[kCGImagePropertyGPSDictionary] = gps
    }

    /// The same, for AVFoundation's String-keyed metadata (AVCapturePhoto.metadata, CIImage properties).
    func addGPS(to metadata: inout [String: Any]) {
        guard let gps = gpsDictionary else { return }
        metadata[kCGImagePropertyGPSDictionary as String] = Dictionary(uniqueKeysWithValues: gps.map { ($0.key as String, $0.value) })
    }

    // MARK: - Full detail: DigiScope namespace fields

    /// Fields for the DigiScope XMP namespace / QuickTime keys (Design/Capture-Location-And-Direction.md §3).
    var fields: [(String, String)] {
        var f: [(String, String)] = []
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let p = position {
            f.append(("gpsHorizontalAccuracyM", SetupRecord.number(p.horizontalAccuracyM)))
            f.append(("gpsFixTime", iso.string(from: p.time)))
            if let alt = p.altitudeM { f.append(("gpsAltitudeM", SetupRecord.number(alt))) }
            if let va = p.verticalAccuracyM { f.append(("gpsVerticalAccuracyM", SetupRecord.number(va))) }
        }
        if let a = aim {
            f.append(("aimElevationDeg", SetupRecord.number((a.elevationDeg * 10).rounded() / 10)))
            if let h = a.headingDeg {
                f.append(("aimHeadingDeg", SetupRecord.number((h * 10).rounded() / 10)))
                if let r = a.headingReference { f.append(("aimHeadingReference", r == "T" ? "true" : "magnetic")) }
                if let c = a.headingCalibration { f.append(("aimHeadingCalibration", c)) }
            }
            f.append(("aimTime", iso.string(from: a.time)))
        }
        if let t = temperature {
            f.append(("outsideTemperatureC", SetupRecord.number(t.celsius)))
            f.append(("outsideTemperatureSource", t.source))
            f.append(("outsideTemperatureTime", iso.string(from: t.measuredAt)))
        }
        return f
    }

    // MARK: - Videos: standard QuickTime location and direction

    /// ISO 6709 location string as QuickTime and Photos read it, e.g. "+47.123456+008.123456+512.300/".
    var iso6709: String? {
        guard let p = position else { return nil }
        var s = String(format: "%+010.6f%+011.6f", p.latitude, p.longitude)
        if let alt = p.altitudeM { s += String(format: "%+.3f", alt) }
        return s + "/"
    }

    /// QuickTime metadata items: standard location, horizontal accuracy and facing direction, plus the
    /// full detail as DigiScope keys.
    var quickTimeMetadata: [AVMetadataItem] {
        func item(_ key: String, _ value: String) -> AVMetadataItem {
            let m = AVMutableMetadataItem()
            m.keySpace = .quickTimeMetadata
            m.key = key as NSString
            m.value = value as NSString
            m.dataType = kCMMetadataBaseDataType_UTF8 as String
            return m
        }
        var items: [AVMetadataItem] = []
        if let iso6709 { items.append(item(AVMetadataKey.quickTimeMetadataKeyLocationISO6709.rawValue, iso6709)) }
        if let p = position {
            items.append(item(Self.quickTimeHorizontalAccuracyKey, SetupRecord.number(p.horizontalAccuracyM)))
        }
        if let h = aim?.headingDeg {
            items.append(item(AVMetadataKey.quickTimeMetadataKeyDirectionFacing.rawValue, SetupRecord.number((h * 10).rounded() / 10)))
        }
        for (name, value) in fields { items.append(item(SetupRecord.quickTimeKeyPrefix + name, value)) }
        return items
    }

    static let quickTimeHorizontalAccuracyKey = "com.apple.quicktime.location.accuracy.horizontal"
}

/// The latest position fix, tied to the location permission it was given under (thread-safe). A fix is only
/// handed out while the permission in force now allows a precise position: revoking access, switching to
/// approximate location, or turning the setting off clears it, and a fix arriving after that (a late callback)
/// is refused. So a phone can never go on writing coordinates the user has since withdrawn.
final class GeoPositionCache {
    enum Permission: Equatable {
        case notAsked, denied
        /// Allowed; `precise` false means approximate location only.
        case allowed(precise: Bool)
        var allowsPrecise: Bool { self == .allowed(precise: true) }
    }

    private let lock = NSLock()
    private var permission: Permission
    private var position: CaptureGeo.Position?

    init(permission: Permission) { self.permission = permission }

    /// Records the permission now in force; any change clears the cached fix. Returns true if a fix was cleared.
    @discardableResult
    func setPermission(_ new: Permission) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard new != permission else { return false }
        permission = new
        let had = position != nil
        position = nil
        return had
    }

    var currentPermission: Permission { lock.lock(); defer { lock.unlock() }; return permission }

    /// Offers a new fix from Core Location. Refused unless a precise position is allowed now. A much vaguer
    /// fix shortly after a good one is ignored (the good one is kept). Returns true if it is now the cached fix.
    @discardableResult
    func offer(_ fix: CaptureGeo.Position) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard permission.allowsPrecise, fix.horizontalAccuracyM >= 0 else { return false }
        if let old = position, fix.time.timeIntervalSince(old.time) < 30, fix.horizontalAccuracyM > old.horizontalAccuracyM * 3 {
            return false
        }
        position = fix
        return true
    }

    /// Clears the cached fix (setting turned off).
    func clear() { lock.lock(); position = nil; lock.unlock() }

    /// The cached fix if the permission in force allows it, else nil and why.
    func current() -> (position: CaptureGeo.Position?, reason: String?) {
        lock.lock(); defer { lock.unlock() }
        switch permission {
        case .notAsked: return (nil, "location: permission not asked yet")
        case .denied: return (nil, "location: not allowed")
        case .allowed(precise: false): return (nil, "location: approximate only (Precise Location off)")
        case .allowed(precise: true): return position.map { ($0, nil) } ?? (nil, "location: no fix yet")
        }
    }

    var hasFix: Bool { current().position != nil }

    /// The permission sequence a phone can go through, on a fresh cache (Mac check and the in-app geo check):
    /// fix -> revoked -> late callback -> allowed again -> approximate -> late callback. Returns the failed
    /// steps (empty: all hold).
    static func checkSequence(fix: CaptureGeo.Position) -> [String] {
        var failed: [String] = []
        let c = GeoPositionCache(permission: .allowed(precise: true))
        if !c.offer(fix) || c.current().position != fix { failed.append("fix not cached while allowed") }
        c.setPermission(.denied)
        if c.current().position != nil { failed.append("fix handed out after revocation") }
        if c.offer(fix) { failed.append("late callback accepted after revocation") }
        c.setPermission(.allowed(precise: true))
        if c.current().position != nil { failed.append("old fix came back when allowed again") }
        _ = c.offer(fix)
        c.setPermission(.allowed(precise: false))
        if c.current().position != nil { failed.append("fix handed out after switch to approximate") }
        if c.offer(fix) { failed.append("late callback accepted while approximate") }
        return failed
    }
}

/// The XMP stamp for one photo: the setup record (if "Record setup in photos" is on) and the location and
/// direction detail (if "Record location and direction" is on), in one lossless metadata rewrite.
enum CaptureStamp {
    /// The photo with the records added, without re-encoding the image. Nil and the reason on failure.
    static func stamped(_ data: Data, setup: SetupRecord?, geo: CaptureGeo?) -> (data: Data?, problem: String?) {
        let geoFields = geo?.fields ?? []
        guard setup != nil || !geoFields.isEmpty else { return (data, nil) }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(source)
        else { return (nil, "the photo could not be read") }
        let metadata: CGMutableImageMetadata
        if let setup {
            guard let xmp = setup.xmp() else { return (nil, "the DigiScope namespace was refused") }
            metadata = xmp
        } else {
            metadata = CGImageMetadataCreateMutable()
            var error: Unmanaged<CFError>?
            guard CGImageMetadataRegisterNamespaceForPrefix(metadata, SetupRecord.namespace as CFString,
                                                            SetupRecord.prefix as CFString, &error)
            else { return (nil, "the DigiScope namespace was refused") }
            CGImageMetadataSetValueWithPath(metadata, nil, "\(SetupRecord.prefix):schemaVersion" as CFString,
                                            "\(SetupRecord.schemaVersion)" as CFString)
        }
        for (name, value) in geoFields {
            CGImageMetadataSetValueWithPath(metadata, nil, "\(SetupRecord.prefix):\(name)" as CFString, value as CFString)
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil)
        else { return (nil, "no writer for \(type)") }
        let options: [CFString: Any] = [kCGImageDestinationMetadata: metadata, kCGImageDestinationMergeMetadata: true]
        var error: Unmanaged<CFError>?
        guard CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, &error) else {
            let reason = error.map { String(describing: $0.takeRetainedValue()) } ?? "no reason given"
            return (nil, "metadata rewrite failed (\(type)): \(reason)")
        }
        return (output as Data, nil)
    }

    /// The EXIF GPS dictionary read back from a photo (tests and the self-check).
    static func readGPS(from data: Data) -> [CFString: Any]? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return nil }
        return props[kCGImagePropertyGPSDictionary] as? [CFString: Any]
    }
}
