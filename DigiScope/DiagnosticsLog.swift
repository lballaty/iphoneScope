//
// File: DigiScope/DiagnosticsLog.swift
// Description: Always-on diagnostics log, kept on the device in every build and launch, so a problem
//              can be traced afterwards (operator, 2026-12-11: "make sure the logging is very robust").
//              - JSON lines in Documents/Diagnostics/app-log.jsonl, rotated at 2 MB into app-log.1.jsonl
//                (two files, the newest kept). Written on a background queue; never blocks the camera
//                or the stream. A write failure goes to os_log and is counted, never thrown.
//              - Every line: time (UTC, ms), level, event, code path, capture ID (when a capture is
//                running), app version and build, device model, iOS version, role, session ID, sequence.
//              - At most 60 lines a second are kept; any above that are counted and reported.
//              - A session that ended while the app was on screen (crash, freeze, forced end) is
//                reported as a warning at the start of the next one, naming that session.
//              - Permissions (camera, Photos add-only), battery, low power, thermal state and app
//                state are logged when they change. MetricKit diagnostic reports (crashes, hangs,
//                CPU and disk-write exceptions) are kept in Documents/Diagnostics/MetricKit/.
//              User text (framing and configuration names, notes) is replaced by a short tag in this
//              log (CaptureDiagnostics.userText); the summary sent with "Send diagnostics" has the text.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-11
//

import AVFoundation
import CryptoKit
import Foundation
import MetricKit
import Photos
import UIKit
import os

enum DiagLevel: String {
    case info
    case warning
    case error
}

final class DiagnosticsLog: NSObject {
    static let shared = DiagnosticsLog()

    /// One file is rotated out at this size; two files are kept. Test mode only: -diagLogCapBytes N
    /// lowers it (at least 4000), to check the rotation on a device without writing 2 MB.
    static let maxFileBytes: Int = {
        let d = UserDefaults.standard
        if d.bool(forKey: "diagCapture"), d.integer(forKey: "diagLogCapBytes") > 0 {
            return max(4000, d.integer(forKey: "diagLogCapBytes"))
        }
        return 2_000_000
    }()
    /// Lines kept per second; more are counted and reported once the second is over.
    static let maxLinesPerSecond = 60
    static let fileName = "app-log.jsonl"
    static let previousFileName = "app-log.1.jsonl"
    static let metricKitFolderName = "MetricKit"
    /// MetricKit reports kept (newest).
    static let maxMetricKitFiles = 30

    private let osLog = Logger(subsystem: "DigiScope", category: "applog")
    private let queue = DispatchQueue(label: "DigiScope.applog", qos: .utility)

    /// This launch's ID (8 characters).
    let sessionID = String(UUID().uuidString.prefix(8)).lowercased()
    let appVersion: String
    let deviceModel: String
    let systemVersion: String
    let started = Date()

    /// Role shown on every line: "camera", "remote" or "iPad remote" (any thread).
    private let roleLock = OSAllocatedUnfairLock(initialState: DiagnosticsLog.initialRole())
    var role: String { roleLock.withLock { $0 } }

    // Queue only.
    private var handle: FileHandle?
    private var fileSize = 0
    private var sequence = 0
    private var windowStart = Date.distantPast
    private var windowCount = 0
    private var droppedInWindow = 0
    private let timeFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    /// Counters for the summary (any thread).
    private let counters = OSAllocatedUnfairLock(initialState: (writeFailures: 0, dropped: 0, lines: 0))
    var writeFailures: Int { counters.withLock { $0.writeFailures } }
    var droppedLines: Int { counters.withLock { $0.dropped } }

    private var started_ = false
    /// Last logged permission and device states (main), so only changes are logged.
    private var lastPermissions: String?
    private var lastBattery: Int?
    private var lastBatteryState: String?

    private override init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        appVersion = "\(version) (\(build))"
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: &system.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        #if targetEnvironment(simulator)
        deviceModel = "Simulator " + (ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine)
        #else
        deviceModel = machine
        #endif
        systemVersion = UIDevice.current.systemVersion
        super.init()
    }

    private static func initialRole() -> String {
        if UIDevice.current.userInterfaceIdiom == .pad { return "iPad remote" }
        return UserDefaults.standard.bool(forKey: "isRemoteMode") ? "remote" : "camera"
    }

    /// Sets the role on later lines (main; ContentView when the mode is chosen or switched).
    func setRole(_ role: String) {
        let old = roleLock.withLock { value -> String in
            defer { value = role }
            return value
        }
        if old != role { write("role: \(old) -> \(role)", level: .info, capture: nil, source: "DiagnosticsLog") }
    }

    // MARK: - Files

    static func folder() throws -> URL {
        let docs = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = docs.appendingPathComponent("Diagnostics", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// The log files, oldest first, and the MetricKit reports (after pending lines are written).
    func filesForSending() -> [URL] {
        queue.sync {
            try? handle?.synchronize()
            guard let dir = try? Self.folder() else { return [] }
            var files = [Self.previousFileName, Self.fileName]
                .map { dir.appendingPathComponent($0) }
                .filter { FileManager.default.fileExists(atPath: $0.path) }
            let mk = dir.appendingPathComponent(Self.metricKitFolderName, isDirectory: true)
            if FileManager.default.fileExists(atPath: mk.path) { files.append(mk) }
            return files
        }
    }

    // MARK: - Start, state and the previous session

    private static let sessionKey = "diagLog.session"
    private static let launchesKey = "diagLog.launches"

    /// Test mode only (-diagLogForgetState YES): removes this log's two preference keys and writes them
    /// no more in this launch, so a device can be handed back with its preferences exactly as found
    /// (a build without the always-on log never removes them).
    private let forgetState = UserDefaults.standard.bool(forKey: "diagCapture")
        && UserDefaults.standard.bool(forKey: "diagLogForgetState")

    /// Main, once at launch (DigiScopeApp.init).
    func start() {
        guard !started_ else { return }
        started_ = true
        let previous = UserDefaults.standard.dictionary(forKey: Self.sessionKey)
        let launches = (UserDefaults.standard.integer(forKey: Self.launchesKey)) + 1
        if forgetState {
            UserDefaults.standard.removeObject(forKey: Self.sessionKey)
            UserDefaults.standard.removeObject(forKey: Self.launchesKey)
            UserDefaults.standard.synchronize()
            write("log: bookkeeping keys removed and not written in this launch (-diagLogForgetState, test)",
                  level: .info, capture: nil, source: "DiagnosticsLog")
        } else {
            UserDefaults.standard.set(launches, forKey: Self.launchesKey)
        }
        saveSession(phase: "starting")
        let args = ProcessInfo.processInfo.arguments.dropFirst().filter { $0.hasPrefix("-diag") }
        write("app start: launch \(launches), \(appVersion), \(deviceModel), iOS \(systemVersion), role \(role)"
              + (args.isEmpty ? "" : ", test switches \(args.joined(separator: " "))")
              + (CaptureDiagnostics.isEnabled ? ", test mode on" : ""),
              level: .info, capture: nil, source: "DiagnosticsLog")
        reportPreviousSession(previous)

        UIDevice.current.isBatteryMonitoringEnabled = true
        let center = NotificationCenter.default
        center.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.logBattery()
        }
        center.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.logBattery()
        }
        center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.write("device: thermal state \(Self.thermalName(ProcessInfo.processInfo.thermalState))",
                        level: ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue ? .warning : .info,
                        capture: nil, source: "DiagnosticsLog")
        }
        center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.write("device: low power mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off")",
                        level: .info, capture: nil, source: "DiagnosticsLog")
        }
        center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.appState("terminating")
        }
        center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            self?.write("device: memory warning", level: .warning, capture: nil, source: "DiagnosticsLog")
        }
        write("device: thermal state \(Self.thermalName(ProcessInfo.processInfo.thermalState)), low power mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off"), free storage \(Self.freeStorageText())",
              level: .info, capture: nil, source: "DiagnosticsLog")
        logBattery()
        checkPermissions(reason: "app start")
        MXMetricManager.shared.add(self)
        // Reports delivered while the app was not running are kept by iOS for the next launch.
        let past = MXMetricManager.shared.pastDiagnosticPayloads
        if !past.isEmpty { didReceive(past) }
    }

    /// App state change (main): "on screen", "inactive", "in the background", "terminating".
    /// The line itself is logged by the caller (DigiScopeApp's mark, with the battery).
    func appState(_ name: String) {
        saveSession(phase: name)
        if name == "terminating" { write("app terminating", level: .info, capture: nil, source: "DiagnosticsLog") }
        if name == "on screen" { checkPermissions(reason: "app on screen") }
        if name == "in the background" || name == "terminating" {
            queue.async { try? self.handle?.synchronize() }
        }
    }

    private func saveSession(phase: String) {
        guard !forgetState else { return }
        UserDefaults.standard.set(["id": sessionID, "phase": phase, "app": appVersion,
                                   "started": timeFormatter.string(from: started)], forKey: Self.sessionKey)
    }

    /// Warns when the previous session ended while the app was on screen or starting: iOS only
    /// ends an app that is on screen when it crashes, freezes (watchdog) or runs out of memory.
    /// Ended in the background is normal (iOS closes suspended apps, or the user swiped it away).
    private func reportPreviousSession(_ previous: [String: Any]?) {
        guard let previous, let id = previous["id"] as? String else {
            write("previous session: none recorded (first launch of this build of the log)", level: .info,
                  capture: nil, source: "DiagnosticsLog")
            return
        }
        let phase = previous["phase"] as? String ?? "?"
        let app = previous["app"] as? String ?? "?"
        let startedAt = previous["started"] as? String ?? "?"
        queue.async {
            let last = self.lastLineOfPreviousLog(session: id)
            let lastText = last.map { " Its last line: \($0)." } ?? ""
            switch phase {
            case "in the background", "terminating":
                self.writeOnQueue("previous session \(id) (\(app), started \(startedAt)) ended normally (\(phase)).\(lastText)",
                                  level: .info, capture: nil, source: "DiagnosticsLog", time: Date())
            default:
                self.writeOnQueue("previous session \(id) (\(app), started \(startedAt)) ended UNEXPECTEDLY while \(phase): crash, freeze, out of memory, or stopped by Xcode or an install. Look for a MetricKit report or a crash report.\(lastText)",
                                  level: .warning, capture: nil, source: "DiagnosticsLog", time: Date())
            }
        }
    }

    /// Queue only: time, sequence and event of the last line the given session wrote.
    private func lastLineOfPreviousLog(session: String) -> String? {
        guard let url = try? Self.folder().appendingPathComponent(Self.fileName),
              let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let size = try? file.seekToEnd(), size > 0 else { return nil }
        let start = size > 16_384 ? size - 16_384 : 0
        try? file.seek(toOffset: start)
        guard let data = try? file.readToEnd() else { return nil }
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n").reversed()
        for line in lines {
            guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  json["sess"] as? String == session else { continue }
            let event = (json["ev"] as? String).map { String($0.prefix(160)) } ?? "?"
            return "\(json["t"] ?? "?") #\(json["seq"] ?? "?") \(event)"
        }
        return nil
    }

    // MARK: - Device states

    /// Main. Battery level (every 1 % iOS reports) and charging state.
    private func logBattery() {
        let level = UIDevice.current.batteryLevel
        let percent = level < 0 ? nil : Int((level * 100).rounded())
        let state: String
        switch UIDevice.current.batteryState {
        case .charging: state = "charging"
        case .full: state = "full"
        case .unplugged: state = "on battery"
        default: state = "unknown"
        }
        guard percent != lastBattery || state != lastBatteryState else { return }
        lastBattery = percent
        lastBatteryState = state
        write("device: battery \(percent.map { "\($0)%" } ?? "unknown"), \(state)",
              level: (percent ?? 100) <= 10 && state == "on battery" ? .warning : .info, capture: nil, source: "DiagnosticsLog")
    }

    /// Main. Logs camera and Photos (add-only) permissions when they differ from the last logged.
    /// Local network has no status call in iOS: refusals show as link errors (RemoteLink).
    func checkPermissions(reason: String) {
        let camera = Self.authName(AVCaptureDevice.authorizationStatus(for: .video))
        let photos = Self.photosName(PHPhotoLibrary.authorizationStatus(for: .addOnly))
        let text = "camera \(camera), Photos (add) \(photos)"
        guard text != lastPermissions else { return }
        let first = lastPermissions == nil
        lastPermissions = text
        write("permissions\(first ? "" : " changed") (\(reason)): \(text)",
              level: camera == "denied" || camera == "restricted" || photos == "denied" || photos == "restricted" ? .warning : .info,
              capture: nil, source: "DiagnosticsLog")
    }

    var permissionsText: String { lastPermissions ?? "not checked yet" }

    static func authName(_ s: AVAuthorizationStatus) -> String {
        switch s {
        case .authorized: return "allowed"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "not asked yet"
        @unknown default: return "unknown"
        }
    }

    static func photosName(_ s: PHAuthorizationStatus) -> String {
        switch s {
        case .authorized: return "allowed"
        case .limited: return "limited"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "not asked yet"
        @unknown default: return "unknown"
        }
    }

    static func thermalName(_ s: ProcessInfo.ThermalState) -> String {
        switch s {
        case .nominal: return "normal"
        case .fair: return "warm"
        case .serious: return "hot"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    static func freeStorageText() -> String {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let bytes = values.volumeAvailableCapacityForImportantUsage else { return "unknown" }
        return "\(bytes / 1_000_000) MB"
    }

    // MARK: - Writing

    /// Any thread. Never blocks: the line is formatted and written on the log queue.
    func write(_ event: String, level: DiagLevel, capture: String?, source: String) {
        let now = Date()
        queue.async { self.writeOnQueue(event, level: level, capture: capture, source: source, time: now) }
    }

    private func writeOnQueue(_ event: String, level: DiagLevel, capture: String?, source: String, time: Date) {
        // Rate limit: a runaway caller must not fill the log or cost battery.
        if time.timeIntervalSince(windowStart) >= 1 {
            let dropped = droppedInWindow
            windowStart = time
            windowCount = 0
            droppedInWindow = 0
            if dropped > 0 {
                writeLine("log: \(dropped) lines dropped in one second (over \(Self.maxLinesPerSecond) a second)",
                          level: .warning, capture: nil, source: "DiagnosticsLog", time: time)
            }
        }
        windowCount += 1
        // Errors and warnings are always kept.
        if windowCount > Self.maxLinesPerSecond && level == .info {
            droppedInWindow += 1
            counters.withLock { $0.dropped += 1 }
            return
        }
        writeLine(event, level: level, capture: capture, source: source, time: time)
    }

    private func writeLine(_ event: String, level: DiagLevel, capture: String?, source: String, time: Date) {
        sequence += 1
        var entry: [String: Any] = [
            "t": timeFormatter.string(from: time),
            "lvl": level.rawValue,
            "ev": CaptureDiagnostics.redactUserText(event),
            "src": source,
            "app": appVersion,
            "dev": deviceModel,
            "ios": systemVersion,
            "role": role,
            "sess": sessionID,
            "seq": sequence,
        ]
        if let capture { entry["cap"] = capture }
        do {
            var line = try JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys, .withoutEscapingSlashes])
            line.append(0x0A)
            try append(line)
            counters.withLock { $0.lines += 1 }
        } catch {
            counters.withLock { $0.writeFailures += 1 }
            handle = nil
            osLog.error("app log write failed (\(self.writeFailures) so far): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Queue only. Appends, rotating first when the line would take the file past the cap.
    private func append(_ line: Data) throws {
        let dir = try Self.folder()
        let url = dir.appendingPathComponent(Self.fileName)
        if handle == nil {
            if !FileManager.default.fileExists(atPath: url.path) {
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            let h = try FileHandle(forWritingTo: url)
            fileSize = Int(try h.seekToEnd())
            handle = h
        }
        if fileSize + line.count > Self.maxFileBytes {
            try? handle?.close()
            handle = nil
            let previous = dir.appendingPathComponent(Self.previousFileName)
            try? FileManager.default.removeItem(at: previous)
            try FileManager.default.moveItem(at: url, to: previous)
            FileManager.default.createFile(atPath: url.path, contents: nil)
            handle = try FileHandle(forWritingTo: url)
            fileSize = 0
            osLog.info("app log rotated")
        }
        try handle?.write(contentsOf: line)
        fileSize += line.count
    }
}

// MARK: - MetricKit

extension DiagnosticsLog: MXMetricManagerSubscriber {
    /// Daily metrics: kept as files (small), one line each.
    func didReceive(_ payloads: [MXMetricPayload]) {
        for payload in payloads {
            let name = "metrics-\(Self.fileStamp(payload.timeStampBegin))-\(Self.fileStamp(payload.timeStampEnd)).json"
            keepMetricKitFile(payload.jsonRepresentation(), name: name)
            write("MetricKit: daily metrics \(payload.timeStampBegin) to \(payload.timeStampEnd) kept as \(name)",
                  level: .info, capture: nil, source: "MetricKit")
        }
    }

    /// Diagnostic reports: crashes, hangs, CPU and disk-write exceptions (iOS delivers them
    /// at the next launch, or up to a day later).
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let name = "diagnostic-\(Self.fileStamp(payload.timeStampBegin))-\(Self.fileStamp(payload.timeStampEnd)).json"
            keepMetricKitFile(payload.jsonRepresentation(), name: name)
            let crashes = payload.crashDiagnostics ?? []
            let hangs = payload.hangDiagnostics ?? []
            let cpu = payload.cpuExceptionDiagnostics ?? []
            let disk = payload.diskWriteExceptionDiagnostics ?? []
            let launches = payload.appLaunchDiagnostics ?? []
            var details: [String] = []
            for c in crashes.prefix(5) {
                details.append("crash in \(c.metaData.applicationBuildVersion): exception \(c.exceptionType.map { "\($0)" } ?? "-"), signal \(c.signal.map { "\($0)" } ?? "-"), \(c.terminationReason ?? "no reason given")")
            }
            for h in hangs.prefix(3) {
                details.append("hang \(h.hangDuration)")
            }
            let anything = !(crashes.isEmpty && hangs.isEmpty && cpu.isEmpty && disk.isEmpty)
            write("MetricKit report \(payload.timeStampBegin) to \(payload.timeStampEnd): \(crashes.count) crashes, \(hangs.count) hangs, \(cpu.count) CPU exceptions, \(disk.count) disk-write exceptions, \(launches.count) slow launches; kept as \(name)"
                  + (details.isEmpty ? "" : "; " + details.joined(separator: "; ")),
                  level: anything ? .warning : .info, capture: nil, source: "MetricKit")
        }
    }

    private static func fileStamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: date)
    }

    private func keepMetricKitFile(_ data: Data, name: String) {
        queue.async {
            do {
                let dir = try Self.folder().appendingPathComponent(Self.metricKitFolderName, isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try data.write(to: dir.appendingPathComponent(name), options: .atomic)
                // Keep the newest only.
                let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
                let sorted = files.sorted {
                    let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return a > b
                }
                for old in sorted.dropFirst(Self.maxMetricKitFiles) {
                    try? FileManager.default.removeItem(at: old)
                }
            } catch {
                self.counters.withLock { $0.writeFailures += 1 }
                self.osLog.error("MetricKit file \(name, privacy: .public) not kept: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

// MARK: - User text

extension CaptureDiagnostics {
    /// Marker around user-typed text (names, notes) inside a log message.
    static let userTextMark: Character = "\u{E000}"

    /// Wraps user text so the always-on log shows a tag instead ("‹name a1b2›"); the test-mode
    /// log and os_log show the text itself.
    static func userText(_ text: String) -> String {
        "\(userTextMark)\(text)\(userTextMark)"
    }

    /// Short stable tag for user text, also listed in the diagnostics summary next to the text.
    static func userTextTag(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.prefix(2).map { String(format: "%02x", $0) }.joined()
    }

    /// Always-on log form: each marked text, and each text in curly quotes (“…”, used for names
    /// the user typed), becomes "‹text tag›". Test-mode "touch:" lines quote control labels (the
    /// app's own words), so their curly quotes are kept.
    static func redactUserText(_ event: String) -> String {
        let quotesAreUserText = !event.hasPrefix("touch:")
        guard event.contains(userTextMark) || (quotesAreUserText && event.contains("“")) else { return event }
        var out = ""
        var closing: Character?
        var current = ""
        for ch in event {
            if let close = closing {
                if ch == close {
                    out += "‹text \(userTextTag(current))›"
                    current = ""
                    closing = nil
                } else {
                    current.append(ch)
                }
            } else if ch == userTextMark {
                closing = userTextMark
            } else if ch == "“" && quotesAreUserText {
                closing = "”"
            } else {
                out.append(ch)
            }
        }
        if closing != nil { out += "‹text \(userTextTag(current))›" }
        return out
    }

    /// Test-mode log and os_log form: markers removed, text kept.
    static func plainUserText(_ event: String) -> String {
        event.contains(userTextMark) ? event.replacingOccurrences(of: String(userTextMark), with: "") : event
    }
}

// MARK: - Commands in the log

extension SetupAction {
    /// Names marked as user text, so the always-on log shows tags instead.
    var logText: String {
        func q(_ s: String) -> String { "“\(s)”" }
        switch self {
        case .saveConfigurationAsNew(let name): return "saveConfigurationAsNew \(q(name))"
        case .overwriteConfiguration(let name): return "overwriteConfiguration \(q(name))"
        case .loadConfiguration(let name): return "loadConfiguration \(q(name))"
        case .renameConfiguration(let from, let to): return "renameConfiguration \(q(from)) -> \(q(to))"
        case .deleteConfiguration(let name): return "deleteConfiguration \(q(name))"
        case .saveFraming(let original, let framing):
            return "saveFraming \(q(framing.name))\(original.map { " (was \(q($0)))" } ?? " (new)")"
        case .selectFraming(let name): return "selectFraming \(q(name))"
        case .deleteFraming(let name): return "deleteFraming \(q(name))"
        case .setFieldLabels(let labels): return "setFieldLabels \(labels.map(q))"
        }
    }
}

extension RemoteCommand {
    /// The command for the log; setups names are marked as user text.
    var logText: String {
        if case .setups(let action) = self { return "setups(\(action.logText))" }
        return "\(self)"
    }
}
