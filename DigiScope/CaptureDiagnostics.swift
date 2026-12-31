//
// File: DigiScope/CaptureDiagnostics.swift
// Description: Log calls (mark) and test-mode capture diagnostics.
//              mark() always writes to the always-on log (DiagnosticsLog.swift), with capture IDs
//              (beginCapture / endCapture) and levels. Everything below is test mode:
//              off unless the app is launched with the argument "-diagCapture YES"
//              (e.g. xcrun devicectl device process launch ... -- -diagCapture YES).
//              When on, for every photo it writes to Documents/Diagnostics/:
//                - the exact bytes the camera delivered ("camera") and the bytes handed to Photos ("saved")
//                - one JSON line per stage in log.jsonl: format, size, and the key EXIF/TIFF fields,
//                  parsed from the bytes, plus the camera's own metadata dictionary for comparison.
//              Further launch arguments for reproducing without touching the phone:
//                -diagCaptureFormat jpeg|hevc   force the photo format
//                -diagAutoShoot N               take N photos automatically, 5 s apart, after launch
//                -diagAutoShootEvery MS         milliseconds between those photos (default 5000)
//                -diagAutoShootFirst S          seconds before the first of them (default 5)
//                -diagSinglePriority speed      Single photos with speed (not quality) processing
//                -diagZoom Z                    set zoom to Z before those photos
//                -diagAutoShootDelay S|steady   shutter delay for those photos: seconds, or Steady
//                                               (default 0)
//                -diagFakeThermal serious|critical, -diagFakeBattery N, -diagFakeStorageMB N,
//                -diagFakeSaveFailure YES       fake conditions for the on-screen warnings
//                -diagRepeatEvery S, -diagRepeatCount N, -diagRepeatTimelapse YES|NO, -diagRepeatTrails YES
//                                               Repeat on for this launch (start with -diagAutoShoot 1)
//                -diagLogCapBytes N             always-on log rotates at N bytes (test the rotation)
//                -diagSendDiagnostics YES       open Send diagnostics 4 s after the screen appears
//                -diagLogForgetState YES        remove the always-on log's two preference keys (hand-back)
//                -diagClearCaptures YES         remove the kept photo bytes and video copies (hand-back; capped at 50 MB)
//                -diagDeleteTestPhotos YES      delete the Photos items test mode saved (recorded by id; iOS asks to confirm)
//                -diagViewLog YES               open View the log 4 s after the screen appears
//                -diagSendFeedback YES          open Send feedback 4 s after the screen appears, fill in and send it
//                                               (-diagFeedbackKind idea|problem|praise, -diagFeedbackNote "…"; FeedbackSend.swift)
//                -diagPictureCheck dark|long, -diagNudgeLens YES   live-picture check tests (CameraPictureChecks.swift)
//              log.jsonl is rotated by size (TestLogFiles.swift): over 1 MB at a launch's first line, 3 MB while
//              running; the newest 2 MB is kept as log.1.jsonl.
//              Pull the folder with: xcrun devicectl device copy from --device <id>
//                --domain-type appDataContainer --domain-identifier <bundle id>
//                --source Documents/Diagnostics --destination <dir>
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix): captures started/ended counts (UI tests' readout)
// Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-astro): -diagRepeatTrails YES
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): auto-shoot interval, Single priority override (fast-shutter stall)
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): mark() always-on, levels, capture IDs
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): -diagSendFeedback documented
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): "picture second" and per-jump "picture steadiness" lines are test-mode only
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): -diagAutoShootFirst (video pre-roll device test)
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

    /// Shutter delay for auto-shoot: -diagAutoShootDelay S (seconds) or "steady" (CameraModel.steadyDelay),
    /// so Steady can be tested without touching the phone. 0 when diagnostics are off or it isn't given.
    /// ("-1" doesn't work: a value starting with "-" is read as the next option; seen on the device
    /// 2026-12-11, the Steady test shot with no delay.)
    static var autoShootDelay: Int {
        guard isEnabled, let value = UserDefaults.standard.string(forKey: "diagAutoShootDelay") else { return 0 }
        if value.lowercased() == "steady" { return CameraModel.steadyDelay }
        guard let seconds = Int(value), seconds >= 0 else {
            log.error("diagAutoShootDelay \(value, privacy: .public) not understood; using 0")
            mark("diagAutoShootDelay \(value) not understood (seconds or steady); using 0")
            return 0
        }
        return seconds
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
        // -diagAutoShootFirst S: the first after S seconds instead of 5 (video pre-roll: armed long enough first).
        let firstSeconds = UserDefaults.standard.double(forKey: "diagAutoShootFirst")
        let first = UInt64((firstSeconds > 0 ? firstSeconds : 5) * 1_000_000_000)
        Task { @MainActor in
            if zoom >= 1 {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                log.info("auto-shoot zoom \(zoom)")
                setZoom(zoom)
            }
            for i in 1...count {
                // The first after 5 s (camera ready), then every -diagAutoShootEvery ms (default 5000).
                try? await Task.sleep(nanoseconds: i == 1 ? first : every)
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
        // -diagRepeatTrails YES: star trails on for this run (build 5).
        if UserDefaults.standard.bool(forKey: "diagRepeatTrails") { settings.trails = true }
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

    /// -diagFakeCameraPause YES: the camera counts as paused (as after an interruption) from launch, so the refusal of
    /// Repeat and of the shutter while paused can be tested without sending the app to the background
    /// (device suite 2026-12-16: a Repeat stack started 2 s after an interruption hung without a word).
    static var fakeCameraPause: Bool {
        isEnabled && UserDefaults.standard.bool(forKey: "diagFakeCameraPause")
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

    /// Log line. Always written to the always-on log (DiagnosticsLog), except the high-rate
    /// test-only lines (see `testOnlyPrefixes`); with test mode on (-diagCapture YES) also one JSON
    /// line {"stage":"mark","event":..., "ms": since first mark} in log.jsonl, as before.
    /// The level is taken from the text when not given ("FAIL", "failed", "error" -> error;
    /// "warning" -> warning). The capture ID defaults to the capture running now (beginCapture).
    static func mark(_ event: String, level: DiagLevel? = nil, capture: String? = nil,
                     file: String = #fileID, line: Int = #line) {
        if !isTestOnly(event) {
            let source = "\((file as NSString).lastPathComponent):\(line)"
            DiagnosticsLog.shared.write(event, level: level ?? inferredLevel(event),
                                        capture: capture ?? currentCapture, source: source)
        }
        guard isEnabled else { return }
        let now = Date()
        let plain = plainUserText(event)
        queue.async {
            if firstMark == nil { firstMark = now }
            let ms = Int(now.timeIntervalSince(firstMark ?? now) * 1000)
            appendLine(["stage": "mark", "event": plain, "ms": ms,
                        "time": ISO8601DateFormatter().string(from: now)])
            log.info("mark \(plain, privacy: .public) +\(ms) ms")
        }
    }

    /// Lines that come several times a second while something runs: kept in the test-mode log only,
    /// so the always-on log costs nothing noticeable (the events around them are always logged).
    static let testOnlyPrefixes = ["armed tick", "detect tick", "motion score", "loupe moving",
                                   "stream loupe crop", "load:",
                                   // feat/loglonger: 43 % of a windy field day's log (2026-12-29). The always-on log
                                   // gets "picture 10 s: …" instead, with the jumps counted; steadiness.sh and the
                                   // drift arrow test read the once-a-second line from the test-mode log.
                                   "picture second:", "picture steadiness: picture jumped",
                                   // The setups device test names its own fixtures in plain text: test mode only.
                                   "setups test:",
                                   // The controls tests (test mode) compare setups names in their lines.
                                   "controls test"]

    private static func isTestOnly(_ event: String) -> Bool {
        testOnlyPrefixes.contains { event.hasPrefix($0) }
    }

    static func inferredLevel(_ event: String) -> DiagLevel {
        let lower = event.lowercased()
        if event.contains("FAIL") || lower.contains("failed") || lower.contains(" error") || lower.hasPrefix("error")
            || lower.contains("unexpectedly") || lower.contains("could not") || lower.contains("not delivered")
            || lower.contains("not saved") {
            return .error
        }
        let uiOnly = ["warning cleared", "warning shrunk", "warning shown", "warning tips"].contains { lower.hasPrefix($0) }
        if (lower.hasPrefix("warning") && !uiOnly) || lower.contains("interrupted") || lower.contains("given up") {
            return .warning
        }
        return .info
    }

    // MARK: - Capture IDs

    /// The capture running now (photo, burst, stack, video, timelapse), named on every line
    /// logged while it runs, and on its save lines.
    private static let current = OSAllocatedUnfairLock<(id: String?, count: Int)>(initialState: (nil, 0))

    /// A capture's ID carried into work that runs after the capture has ended (the queued save):
    /// set with `$savingCapture.withValue(id) { ... }`; wins over the running capture.
    @TaskLocal static var savingCapture: String?

    static var currentCapture: String? { savingCapture ?? current.withLock { $0.id } }

    /// Captures ended in this launch (any outcome). With `capturesStarted`, in the UI tests' hidden readout
    /// ("local.capturesStarted/Ended"): Steady shoots at once when the phone is still (about 180 ms on the iPhone 12,
    /// build 7 device run 2026-12-25), too short for a test to see the wait, so the test checks the shot was taken.
    private static let endedCount = OSAllocatedUnfairLock<Int>(initialState: 0)
    static var capturesStarted: Int { current.withLock { $0.count } }
    static var capturesEnded: Int { endedCount.withLock { $0 } }

    /// Starts a capture: a new ID ("burst-3": kind and number in this session) becomes current.
    @discardableResult
    static func beginCapture(_ kind: String, detail: String = "",
                             file: String = #fileID, line: Int = #line) -> String {
        let id = current.withLock { value -> String in
            value.count += 1
            let id = "\(kind)-\(value.count)"
            value.id = id
            return id
        }
        mark("capture start: \(kind)\(detail.isEmpty ? "" : ", \(detail)")", capture: id, file: file, line: line)
        return id
    }

    /// Ends a capture with its outcome; it stops being current (unless another has started since).
    static func endCapture(_ id: String, outcome: String, level: DiagLevel = .info,
                           file: String = #fileID, line: Int = #line) {
        mark("capture end: \(outcome)", level: level, capture: id, file: file, line: line)
        endedCount.withLock { $0 += 1 }
        current.withLock { if $0.id == id { $0.id = nil } }
    }

    /// Time of the first mark (queue only).
    private static var firstMark: Date?

    private static func appendLine(_ entry: [String: Any]) {
        do {
            let line = try JSONSerialization.data(withJSONObject: sanitized(entry), options: [.sortedKeys])
            try appendTestLog(line)
        } catch {
            log.error("diag log write failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The first test-log line of this launch has been written (queue only).
    private static var testLogStarted = false
    /// The over-size self-check has been logged in this launch (queue only).
    private static var testLogAlarmed = false

    /// Queue only. Appends one line to the test log, rotated by size (TestLogFiles.swift): each launch starts a
    /// small file (rotated at its first line when over 1 MB), and a running launch rotates at 3 MB.
    private static func appendTestLog(_ line: Data) throws {
        let cap = testLogStarted ? TestLogFiles.runCap : TestLogFiles.launchCap
        testLogStarted = true
        let outcome = try TestLogFiles.append(line, in: try folder(), cap: cap)
        if let rotated = outcome.rotated {
            log.info("\(rotated, privacy: .public)")
            // Logged through mark (queued after this line): the test log and the always-on log both show it.
            queue.async { mark(rotated) }
        }
        if outcome.tooBig, !testLogAlarmed {
            testLogAlarmed = true
            let text = String(format: "log self-check: test log over %d MB (%.1f MB): rotation is not working",
                              TestLogFiles.alarmBytes / 1_000_000, Double(outcome.size) / 1_000_000)
            DiagnosticsLog.shared.write(text, level: .error, capture: nil, source: "CaptureDiagnostics")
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
            queue.async { capCaptureCopies() }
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
                try appendTestLog(line)
                if data != nil { capCaptureCopies() }
                log.info("diag \(stage, privacy: .public) id=\(id) \(String(decoding: line, as: UTF8.self), privacy: .public)")
            } catch {
                log.error("diag \(stage, privacy: .public) id=\(id) failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Queue only. Keeps the capture copies (photo bytes, video copies) within 50 MB, oldest removed first
    /// (TestLogFiles.capCaptureCopies), with a line saying what went.
    private static func capCaptureCopies() {
        guard let dir = try? folder(), let text = TestLogFiles.capCaptureCopies(in: dir) else { return }
        mark(text)
    }

    /// Test mode, at launch (DiagnosticsLog.start): -diagClearCaptures YES removes every capture copy and the Send
    /// diagnostics test copy, for a device hand-back (lead 2026-12-12 00:19). Logged with what was removed.
    static func clearCapturesIfRequested() {
        guard isEnabled, UserDefaults.standard.bool(forKey: "diagClearCaptures") else { return }
        queue.async {
            guard let dir = try? folder() else { return }
            var text = TestLogFiles.clearCaptureCopies(in: dir)
            let sent = dir.appendingPathComponent("last-sent.zip")
            if (try? FileManager.default.removeItem(at: sent)) != nil { text += "; last-sent.zip removed" }
            mark(text + " (-diagClearCaptures)")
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
