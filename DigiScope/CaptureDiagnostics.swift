//
// File: DigiScope/CaptureDiagnostics.swift
// Description: Optional capture diagnostics for tracing damaged photo metadata (EXIF).
//              Off unless the app is launched with the argument "-diagCapture YES"
//              (e.g. xcrun devicectl device process launch ... -- -diagCapture YES).
//              When on, for every photo it writes to Documents/Diagnostics/:
//                - the exact bytes the camera delivered ("camera") and the bytes handed to Photos ("saved")
//                - one JSON line per stage in log.jsonl: format, size, and the key EXIF/TIFF fields,
//                  parsed from the bytes, plus the camera's own metadata dictionary for comparison.
//              Further launch arguments for reproducing without touching the phone:
//                -diagCaptureFormat jpeg|hevc   force the photo format
//                -diagAutoShoot N               take N photos automatically, 5 s apart, after launch
//                -diagAutoShootEvery MS         milliseconds between those photos (default 5000)
//                -diagSinglePriority speed      Single photos with speed (not quality) processing
//                -diagZoom Z                    set zoom to Z before those photos
//                -diagFakeThermal serious|critical, -diagFakeBattery N, -diagFakeStorageMB N,
//                -diagFakeSaveFailure YES       fake conditions for the on-screen warnings
//                -diagRepeatEvery S, -diagRepeatCount N, -diagRepeatTimelapse YES|NO
//                                               Repeat on for this launch (start with -diagAutoShoot 1)
//              Pull the folder with: xcrun devicectl device copy from --device <id>
//                --domain-type appDataContainer --domain-identifier <bundle id>
//                --source Documents/Diagnostics --destination <dir>
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): auto-shoot interval, Single priority override (fast-shutter stall)
//

import AVFoundation
import Foundation
import ImageIO
import os

enum CaptureDiagnostics {
    private static let log = Logger(subsystem: "DigiScope", category: "diagnostics")
    private static let queue = DispatchQueue(label: "DigiScope.diagnostics")

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: "diagCapture") }

    /// Photo codec to use: forced by -diagCaptureFormat when diagnostics are on, else `preferred`.
    static func photoCodec(preferred: AVVideoCodecType, available: [AVVideoCodecType]) -> AVVideoCodecType {
        guard isEnabled, let forced = UserDefaults.standard.string(forKey: "diagCaptureFormat") else { return preferred }
        let codec: AVVideoCodecType = forced.lowercased() == "jpeg" ? .jpeg : .hevc
        guard available.contains(codec) else {
            log.error("diagCaptureFormat \(forced, privacy: .public) not available; using \(preferred.rawValue, privacy: .public)")
            return preferred
        }
        return codec
    }

    /// -diagSinglePriority speed: Single photos use speed (not quality) processing, to test whether
    /// overlapping quality captures are what iOS fails to deliver (fast shutter, 2026-12-11).
    static var singleSpeedPriority: Bool {
        isEnabled && UserDefaults.standard.string(forKey: "diagSinglePriority") == "speed"
    }

    /// Same without zoom control (-diagZoom is ignored).
    static func scheduleAutoShoot(_ shoot: @escaping @MainActor () -> Void) {
        scheduleAutoShoot(setZoom: { _ in }, shoot: shoot)
    }

    /// Takes -diagAutoShoot N photos, 5 s apart, starting 5 s after this call (diagnostics only).
    /// With -diagZoom Z, sets the zoom to Z first.
    static func scheduleAutoShoot(setZoom: @escaping @MainActor (Double) -> Void,
                                  shoot: @escaping @MainActor () -> Void) {
        guard isEnabled else { return }
        let count = UserDefaults.standard.integer(forKey: "diagAutoShoot")
        guard count > 0 else { return }
        let zoom = UserDefaults.standard.double(forKey: "diagZoom")
        let everyMs = UserDefaults.standard.integer(forKey: "diagAutoShootEvery")
        let every = UInt64(everyMs > 0 ? everyMs : 5000) * 1_000_000
        Task { @MainActor in
            if zoom >= 1 {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                log.info("auto-shoot zoom \(zoom)")
                setZoom(zoom)
            }
            for i in 1...count {
                // The first after 5 s (camera ready), then every -diagAutoShootEvery ms (default 5000).
                try? await Task.sleep(nanoseconds: i == 1 ? 5_000_000_000 : every)
                mark("auto-shoot \(i) of \(count)")
                log.info("auto-shoot \(i) of \(count)")
                shoot()
            }
        }
    }

    /// Repeat settings for an unattended run (diagnostics only, not saved):
    /// -diagRepeatEvery S (seconds) turns Repeat on; -diagRepeatCount N stops after N photos
    /// (default 5); -diagRepeatTimelapse YES|NO (default YES). Start it with -diagAutoShoot 1.
    static var repeatOverride: RepeatSettings? {
        guard isEnabled else { return nil }
        let every = UserDefaults.standard.integer(forKey: "diagRepeatEvery")
        guard every > 0 else { return nil }
        let count = UserDefaults.standard.integer(forKey: "diagRepeatCount")
        var settings = RepeatSettings()
        settings.enabled = true
        settings.interval = every
        settings.limitCount = true
        settings.count = count > 0 ? count : 5
        settings.limitTime = false
        settings.timelapse = UserDefaults.standard.object(forKey: "diagRepeatTimelapse") == nil
            || UserDefaults.standard.bool(forKey: "diagRepeatTimelapse")
        // -diagRepeatBattery P: stop level in percent (0 = off), to test the battery stop.
        if UserDefaults.standard.object(forKey: "diagRepeatBattery") != nil {
            settings.batteryStop = UserDefaults.standard.integer(forKey: "diagRepeatBattery")
        }
        return settings
    }

    // Fake device conditions, to test the on-screen warnings without a hot or empty phone.

    /// -diagFakeThermal serious|critical
    static var fakeThermal: ProcessInfo.ThermalState? {
        guard isEnabled, let value = UserDefaults.standard.string(forKey: "diagFakeThermal") else { return nil }
        switch value.lowercased() {
        case "critical": return .critical
        case "serious": return .serious
        case "fair": return .fair
        default: return .nominal
        }
    }

    /// -diagFakeBattery N (percent)
    static var fakeBattery: Int? {
        guard isEnabled, UserDefaults.standard.object(forKey: "diagFakeBattery") != nil else { return nil }
        return UserDefaults.standard.integer(forKey: "diagFakeBattery")
    }

    /// -diagFakeStorageMB N (free megabytes)
    static var fakeStorageMB: Int? {
        guard isEnabled, UserDefaults.standard.object(forKey: "diagFakeStorageMB") != nil else { return nil }
        return UserDefaults.standard.integer(forKey: "diagFakeStorageMB")
    }

    /// -diagFakeSaveFailure YES: the next save (photo, video or timelapse) fails once.
    private static let fakeSaveFailurePending = OSAllocatedUnfairLock(
        initialState: UserDefaults.standard.bool(forKey: "diagCapture") && UserDefaults.standard.bool(forKey: "diagFakeSaveFailure"))

    /// Returns a failure message once if a fake save failure was requested.
    static func consumeFakeSaveFailure() -> String? {
        let pending = fakeSaveFailurePending.withLock { value -> Bool in
            defer { value = false }
            return value
        }
        guard pending else { return nil }
        mark("fake save failure used")
        return "test failure (-diagFakeSaveFailure)"
    }

    /// Start with "RAW (DNG) too" on (-diagRaw YES), diagnostics only.
    static var startWithRaw: Bool { isEnabled && UserDefaults.standard.bool(forKey: "diagRaw") }

    /// Remote shows a sample camera state and picture without a camera phone (-diagFakeRemote YES),
    /// for checking the remote layout in the Simulator and on iPad. Diagnostics only.
    static var fakeRemote: Bool { isEnabled && UserDefaults.standard.bool(forKey: "diagFakeRemote") }

    /// Test of the "photo not delivered" path (-diagGiveUpCapture N, diagnostics only): the Nth
    /// capture after launch is given up at once, as if iOS never delivered it, so the device
    /// suite can check the shutter and later saves carry on and the warning shows.
    static var giveUpCapture: Int? {
        guard isEnabled else { return nil }
        let n = UserDefaults.standard.integer(forKey: "diagGiveUpCapture")
        return n > 0 ? n : nil
    }

    /// Capture mode to start in (-diagCaptureMode single|burst|stack), diagnostics only.
    static var startMode: String? {
        isEnabled ? UserDefaults.standard.string(forKey: "diagCaptureMode") : nil
    }

    /// Timing mark: one JSON line {"stage":"mark","event":..., "ms": since first mark}.
    static func mark(_ event: String) {
        guard isEnabled else { return }
        let now = Date()
        queue.async {
            if firstMark == nil { firstMark = now }
            let ms = Int(now.timeIntervalSince(firstMark ?? now) * 1000)
            appendLine(["stage": "mark", "event": event, "ms": ms,
                        "time": ISO8601DateFormatter().string(from: now)])
            log.info("mark \(event, privacy: .public) +\(ms) ms")
        }
    }

    /// Time of the first mark (queue only).
    private static var firstMark: Date?

    private static func appendLine(_ entry: [String: Any]) {
        do {
            let dir = try folder()
            let line = try JSONSerialization.data(withJSONObject: sanitized(entry), options: [.sortedKeys])
            let logURL = dir.appendingPathComponent("log.jsonl")
            if !FileManager.default.fileExists(atPath: logURL.path) {
                FileManager.default.createFile(atPath: logURL.path, contents: nil)
            }
            let handle = try FileHandle(forWritingTo: logURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line + Data("\n".utf8))
        } catch {
            log.error("diag log write failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Copies a finished file (e.g. a recorded video) into the diagnostics folder, synchronously,
    /// before it is moved into Photos. Diagnostics only.
    static func keepCopy(of url: URL) {
        guard isEnabled else { return }
        do {
            let target = try folder().appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: url, to: target)
            mark("kept copy \(url.lastPathComponent)")
        } catch {
            log.error("diag copy of \(url.lastPathComponent, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Records one stage of one photo: writes the bytes and a JSON summary line.
    static func record(stage: String, id: Int64, data: Data?, cameraMetadata: [String: Any]? = nil) {
        guard isEnabled else { return }
        queue.async {
            do {
                let dir = try folder()
                var entry: [String: Any] = [
                    "time": ISO8601DateFormatter().string(from: Date()),
                    "stage": stage,
                    "id": id,
                    "bytes": data?.count ?? 0,
                ]
                if let data {
                    let source = CGImageSourceCreateWithData(data as CFData, nil)
                    let type = source.flatMap { CGImageSourceGetType($0) as String? } ?? "unknown"
                    entry["type"] = type
                    let ext = type.contains("heic") ? "heic" : type.contains("jpeg") ? "jpg" : type.contains("raw") ? "dng" : "bin"
                    let name = "\(id)-\(stage).\(ext)"
                    try data.write(to: dir.appendingPathComponent(name))
                    entry["file"] = name
                    if let source,
                       let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] {
                        entry["parsed"] = summary(props)
                    }
                }
                if let cameraMetadata {
                    entry["cameraMetadata"] = summary(cameraMetadata)
                }
                let line = try JSONSerialization.data(withJSONObject: sanitized(entry), options: [.sortedKeys])
                let logURL = dir.appendingPathComponent("log.jsonl")
                if !FileManager.default.fileExists(atPath: logURL.path) {
                    FileManager.default.createFile(atPath: logURL.path, contents: nil)
                }
                let handle = try FileHandle(forWritingTo: logURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: line + Data("\n".utf8))
                log.info("diag \(stage, privacy: .public) id=\(id) \(String(decoding: line, as: UTF8.self), privacy: .public)")
            } catch {
                log.error("diag \(stage, privacy: .public) id=\(id) failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private static func folder() throws -> URL {
        let docs = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = docs.appendingPathComponent("Diagnostics", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// The fields that came out damaged, from an ImageIO-style properties dictionary.
    private static func summary(_ props: [String: Any]) -> [String: Any] {
        let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
        var out: [String: Any] = [:]
        out["Make"] = tiff[kCGImagePropertyTIFFMake as String]
        out["Model"] = tiff[kCGImagePropertyTIFFModel as String]
        out["Software"] = tiff[kCGImagePropertyTIFFSoftware as String]
        out["ExposureTime"] = exif[kCGImagePropertyExifExposureTime as String]
        out["FNumber"] = exif[kCGImagePropertyExifFNumber as String]
        out["FocalLength"] = exif[kCGImagePropertyExifFocalLength as String]
        out["FocalLength35mm"] = exif[kCGImagePropertyExifFocalLenIn35mmFilm as String]
        out["DigitalZoomRatio"] = exif[kCGImagePropertyExifDigitalZoomRatio as String]
        out["ISO"] = exif[kCGImagePropertyExifISOSpeedRatings as String]
        out["DateTimeOriginal"] = exif[kCGImagePropertyExifDateTimeOriginal as String]
        out["LensModel"] = exif[kCGImagePropertyExifLensModel as String]
        out["hasMakerApple"] = props[kCGImagePropertyMakerAppleDictionary as String] != nil
        out["orientation"] = props[kCGImagePropertyOrientation as String]
        return out
    }

    /// JSON-safe copy (numbers, strings, arrays, dictionaries; everything else described).
    private static func sanitized(_ value: Any) -> Any {
        switch value {
        case let d as [String: Any]: return d.mapValues { sanitized($0) }
        case let a as [Any]: return a.map { sanitized($0) }
        case is String, is NSNumber: return value
        default: return String(describing: value)
        }
    }
}
