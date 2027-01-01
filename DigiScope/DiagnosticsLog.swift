//
// File: DigiScope/DiagnosticsLog.swift
// Description: Always-on diagnostics log, kept on the device in every build and launch, so a problem
//              can be traced afterwards (operator, 2026-12-11: "make sure the logging is very robust").
//              - JSON lines in Documents/Diagnostics/app-log.jsonl, rotated at 3 MB into app-log.1.jsonl and
//                app-log.2.jsonl (three files, about 9 MB, the newest kept; LogRotation.swift). Written on a
//                background queue; never blocks the camera or the stream. A write failure goes to os_log and is
//                counted, never thrown.
//              - Every line: time (UTC, ms), level, event, code path, capture ID (when a capture is
//                running), app version and build, device model, iOS version, role, session ID, sequence.
//              - At most 60 lines a second are kept; any above that are counted and reported.
//              - A session that ended while the app was on screen (crash, freeze, forced end) is
//                reported as a warning at the start of the next one, naming that session.
//              - Permissions (camera, Photos add-only), battery, low power, thermal state and app
//                state are logged when they change. MetricKit diagnostic reports (crashes, hangs,
//                CPU and disk-write exceptions) are kept in Documents/Diagnostics/MetricKit/.
//              Text the user typed (framing and configuration names, field values and labels) never reaches
//              the log or the summary: it is replaced by "‹text N›" (DiagnosticsText.swift). No device name,
//              serial or per-install ID is logged; the per-launch session ID is the only identifier.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-11
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, scope aim): calibrateAim
//              and clearAimCalibration in the command log text
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//              uncaught Objective-C exceptions recorded before the app ends (error line flushed to disk, os_log, a record
//              file) and named in the next launch's "previous session … ended UNEXPECTEDLY" line (iPhone 13 crash, build 8)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               Mac: model identifier, role "Mac", battery from macOS
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): setLocationMode in the log
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): three files of 3 MB (app-log.jsonl → .1 → .2; two of 2 MB held 43 minutes of a windy
//               field session), all three sent; a "log: filling fast" warning when a part fills in under 80 min
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               log archive): the part leaving the chain is compressed into archive/ (50 MB cap, weeks of use), MetricKit
//               reports and unexpected ends pin the log around them until sent, log-index.json lists every session and
//               part, low storage stops new compressed parts, and a 300 MB/24 h budget on the log's own writes
//               (LogArchive.swift; Design/Log-Retention.md)
//

import AVFoundation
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

    /// One file is rotated out at this size; LogRotation.fileCount files are kept. Test mode only: -diagLogCapBytes N
    /// lowers it (at least 4000), to check the rotation on a device without writing 3 MB.
    static let maxFileBytes: Int = {
        let d = UserDefaults.standard
        if d.bool(forKey: "diagCapture"), d.integer(forKey: "diagLogCapBytes") > 0 {
            return max(4000, d.integer(forKey: "diagLogCapBytes"))
        }
        return LogRotation.fileBytes
    }()
    /// Lines kept per second; more are counted and reported once the second is over.
    static let maxLinesPerSecond = 60
    static let fileName = LogRotation.fileName
    static let metricKitFolderName = "MetricKit"
    /// MetricKit reports kept (newest).
    static let maxMetricKitFiles = 30

    private let osLog = Logger(subsystem: "DigiScope", category: "applog")
    private let queue = DispatchQueue(label: "DigiScope.applog", qos: .utility)

    // MARK: Archive (LogArchive.swift)

    /// Compression, the cap, pins and the session index: one part compressed per rotation, at background priority.
    private let archiveQueue = DispatchQueue(label: "DigiScope.applog.archive", qos: .background)
    /// Archive queue only.
    private var archive: LogArchive?
    /// Test mode only: -diagLogArchiveCapBytes N lowers the archive cap (at least 2000), -diagLogFreeMB N fakes the free
    /// storage the archive sees, -diagLogFakePin S pins the last minute S seconds after the start (device check).
    static let archiveLimits: LogArchive.Limits = {
        var l = LogArchive.Limits()
        let d = UserDefaults.standard
        if d.bool(forKey: "diagCapture"), d.integer(forKey: "diagLogArchiveCapBytes") > 0 {
            l.capBytes = max(2000, d.integer(forKey: "diagLogArchiveCapBytes"))
            l.hardCapBytes = l.capBytes * 2
        }
        return l
    }()
    private static func archiveFreeBytes() -> Int64? {
        let d = UserDefaults.standard
        if d.bool(forKey: "diagCapture"), d.object(forKey: "diagLogFreeMB") != nil { return Int64(d.integer(forKey: "diagLogFreeMB")) * 1_000_000 }
        let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
    /// The log's own writes in 24 h (LogWriteBudget); log queue only. Loaded from the index at the first write.
    private var writeBudget: LogWriteBudget?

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
    /// Set by a rotation when the part filled too fast (LogRotation.fillWarning); written right after (queue only).
    private var fillWarning: String?
    /// Problem logs (KeptLogs.swift) and the anomaly table that starts them (LogAnomaly.swift); queue only. Off in test
    /// mode unless -diagKeepLogs YES, so device tests leave no kept logs (or menu row) on a tester's phone.
    private lazy var keeper: KeptLogs? = keepEnabled ? (try? Self.folder()).map { KeptLogs(diagnostics: $0) } : nil
    private var detector = AnomalyDetector()
    /// True while the keeper's own lines are written (they are never anomalies themselves).
    private var writingKeeperLine = false
    let keepEnabled: Bool = {
        let d = UserDefaults.standard
        return !d.bool(forKey: "diagCapture") || d.bool(forKey: "diagKeepLogs")
    }()
    /// Kept problem-log snapshots now (any thread); the ⋯ menu shows the count when it is above 0.
    private let keptState = OSAllocatedUnfairLock(initialState: 0)
    var keptCount: Int { keptState.withLock { $0 } }
    /// Posted on the main queue when keptCount changes.
    static let keptChanged = Notification.Name("DiagnosticsLog.keptChanged")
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
        // "1.0 (5), built 2026-12-16 21:40 UTC" (AppVersion.swift): a sent log names the exact build.
        appVersion = AppVersion.current.logText
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: &system.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        #if targetEnvironment(simulator)
        deviceModel = "Simulator " + (ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine)
        #elseif targetEnvironment(macCatalyst)
        // uname says only "arm64" on a Mac: its model identifier instead ("Mac16,5").
        deviceModel = MacModelName.identifier().isEmpty ? machine : MacModelName.identifier()
        #else
        deviceModel = machine
        #endif
        systemVersion = UIDevice.current.systemVersion
        super.init()
        queue.setSpecific(key: Self.onLogQueue, value: true)
    }

    // MARK: - Uncaught Objective-C exceptions

    /// Build 1.1.0 (8) aborted on an iPhone 13 with an NSException from AVFoundation (white-balance gains out of range,
    /// 2026-12-25); this log said only "previous session … ended UNEXPECTEDLY" and the reason needed Apple's crash report.
    /// Now an uncaught exception's name, reason and first 30 stack frames are written before the app ends: one error
    /// line in this log (flushed to disk), os_log, and a small record the next launch reads back into its
    /// "previous session" line (exceptionFileName).
    static let exceptionFileName = "last-uncaught-exception.json"
    private static let onLogQueue = DispatchSpecificKey<Bool>()
    private nonisolated(unsafe) static var previousExceptionHandler: (@convention(c) (NSException) -> Void)?
    private nonisolated(unsafe) static var exceptionHandlerInstalled = false

    /// First thing at launch (DigiScopeApp.init, main). Keeps any handler already installed and calls it afterwards.
    static func installExceptionHandler() {
        guard !exceptionHandlerInstalled else { return }
        exceptionHandlerInstalled = true
        previousExceptionHandler = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            DiagnosticsLog.shared.recordUncaughtException(exception)
            DiagnosticsLog.previousExceptionHandler?(exception)
        }
    }

    /// The crashing thread, just before the process aborts: everything is written synchronously. The record file goes
    /// first (the next launch needs it most); the log line is written on the log queue and waited for (at most 2 s), so
    /// its sequence number and file handle stay the queue's own; if the exception was raised on the log queue itself,
    /// the line is written directly (waiting would deadlock).
    func recordUncaughtException(_ exception: NSException) {
        let now = Date()
        let name = exception.name.rawValue
        let reason = exception.reason ?? "no reason given"
        let frames = exception.callStackSymbols.prefix(30).map { $0.split(separator: " ").joined(separator: " ") }
        let stamp = timeFormatter.string(from: now)
        osLog.fault("uncaught exception \(name, privacy: .public): \(reason, privacy: .public)")
        let record: [String: Any] = ["sess": sessionID, "t": stamp, "app": appVersion, "name": name,
                                     "reason": String(reason.prefix(600)), "frames": Array(frames.prefix(8))]
        do {
            let data = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
            try data.write(to: try Self.folder().appendingPathComponent(Self.exceptionFileName), options: .atomic)
        } catch {
            osLog.fault("uncaught exception record not written: \(error.localizedDescription, privacy: .public)")
        }
        let event = "uncaught exception \(name): \(reason) – the app ends now. Stack (first \(frames.count) frames): "
            + frames.joined(separator: " | ")
        let writeNow = {
            self.writeLine(event, level: .error, capture: nil, source: "DiagnosticsLog", time: now)
            try? self.handle?.synchronize()
        }
        if DispatchQueue.getSpecific(key: Self.onLogQueue) == true {
            writeNow()
        } else {
            let done = DispatchSemaphore(value: 0)
            queue.async { writeNow(); done.signal() }
            if done.wait(timeout: .now() + 2) == .timedOut {
                osLog.fault("uncaught exception: the log queue did not answer in 2 s; only the record file was written")
            }
        }
    }

    /// Log queue: the uncaught exception recorded by the given session, if any ("name: reason, at <time>"). The record
    /// is removed once read, whichever session wrote it, so it is reported once.
    private func takeRecordedException(session: String) -> String? {
        guard let url = try? Self.folder().appendingPathComponent(Self.exceptionFileName),
              let data = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            writeOnQueue("previous session: an uncaught-exception record was there but unreadable (\(data.count) bytes), removed",
                         level: .warning, capture: nil, source: "DiagnosticsLog", time: Date())
            return nil
        }
        guard json["sess"] as? String == session else {
            writeOnQueue("previous session: an older uncaught-exception record (session \(json["sess"] as? String ?? "?"), \(json["name"] as? String ?? "?")) removed",
                         level: .info, capture: nil, source: "DiagnosticsLog", time: Date())
            return nil
        }
        return "\(json["name"] as? String ?? "?"): \(json["reason"] as? String ?? "?"), at \(json["t"] as? String ?? "?")"
    }

    private static func initialRole() -> String {
        if DeviceKind.isMac { return "Mac" }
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

    /// The log files, oldest first: the archived (compressed) parts chosen by LogArchive (every pinned one, then the
    /// newest within 15 MB; they go into the package's archive/ folder) and the index, then the raw parts; the MetricKit
    /// reports and the kept problem logs (after pending lines are written).
    func filesForSending() -> [URL] {
        queue.sync { try? handle?.synchronize() }
        let archived: [URL] = archiveQueue.sync {
            guard var a = openArchive() else { return [] }
            let now = Date()
            writeArchiveNotes(a.rebuildIndex(now: now))
            let parts = a.partsForSending(now: now)
            archive = a
            return parts + [a.indexURL].filter { FileManager.default.fileExists(atPath: $0.path) }
        }
        return archived + queue.sync {
            try? handle?.synchronize()
            guard let dir = try? Self.folder() else { return [] }
            var files = LogRotation.namesOldestFirst()
                .map { dir.appendingPathComponent($0) }
                .filter { FileManager.default.fileExists(atPath: $0.path) }
            let mk = dir.appendingPathComponent(Self.metricKitFolderName, isDirectory: true)
            if FileManager.default.fileExists(atPath: mk.path) { files.append(mk) }
            // Kept problem logs (KeptLogs.swift), as their own folder in the package.
            if !KeptLogs.snapshots(in: dir).isEmpty { files.append(dir.appendingPathComponent(KeptLogs.folderName, isDirectory: true)) }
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
        startArchive()
        reportPreviousSession(previous)
        countKeptAtLaunch()
        CaptureDiagnostics.clearCapturesIfRequested()
        PhotoLibrary.deleteTestPhotosIfRequested()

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
    /// How the previous session ended, as this launch reported it ("pending" until then; "none", "normal",
    /// "unexpected, no exception recorded" or "unexpected, uncaught exception <name>: <reason>, at <time>"). Any thread;
    /// the UI-test strip shows it (log.previousEnd) for the crash-logging test.
    private let previousEndLock = OSAllocatedUnfairLock(initialState: "pending")
    var previousSessionEnd: String { previousEndLock.withLock { $0 } }

    private func reportPreviousSession(_ previous: [String: Any]?) {
        guard let previous, let id = previous["id"] as? String else {
            write("previous session: none recorded (first launch of this build of the log)", level: .info,
                  capture: nil, source: "DiagnosticsLog")
            previousEndLock.withLock { $0 = "none" }
            return
        }
        let phase = previous["phase"] as? String ?? "?"
        let app = previous["app"] as? String ?? "?"
        let startedAt = previous["started"] as? String ?? "?"
        queue.async {
            let last = self.lastLineOfPreviousLog(session: id)
            let lastText = last.map { " Its last line: \($0)." } ?? ""
            // An uncaught exception recorded by that session names the reason, whatever phase it was in.
            if let exception = self.takeRecordedException(session: id) {
                self.writeOnQueue("previous session \(id) (\(app), started \(startedAt)) ended UNEXPECTEDLY while \(phase): uncaught exception \(exception). Its stack is in that session's \"uncaught exception\" line.\(lastText)",
                                  level: .error, capture: nil, source: "DiagnosticsLog", time: Date())
                self.previousEndLock.withLock { $0 = "unexpected, uncaught exception \(exception)" }
                self.pinSession(id, reason: "previous session \(id) ended by an uncaught exception")
                return
            }
            switch phase {
            case "in the background", "terminating":
                self.writeOnQueue("previous session \(id) (\(app), started \(startedAt)) ended normally (\(phase)).\(lastText)",
                                  level: .info, capture: nil, source: "DiagnosticsLog", time: Date())
                self.previousEndLock.withLock { $0 = "normal" }
            default:
                self.writeOnQueue("previous session \(id) (\(app), started \(startedAt)) ended UNEXPECTEDLY while \(phase): crash, freeze, out of memory, or stopped by Xcode or an install. Look for a MetricKit report or a crash report.\(lastText)",
                                  level: .warning, capture: nil, source: "DiagnosticsLog", time: Date())
                self.previousEndLock.withLock { $0 = "unexpected, no exception recorded" }
                self.pinSession(id, reason: "previous session \(id) ended unexpectedly while \(phase)")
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

    // MARK: - Archive, pins and the session index (LogArchive.swift)

    /// Archive queue only: the archive, opened (and reconciled with its folder) on first use.
    private func openArchive() -> LogArchive? {
        if archive == nil, let dir = try? Self.folder() { archive = LogArchive(diagnostics: dir, limits: Self.archiveLimits) }
        return archive
    }

    /// The archive's lines, written like any other (source LogArchive).
    private func writeArchiveNotes(_ notes: [LogArchive.Note]) {
        for n in notes {
            write(n.text, level: n.level == "error" ? .error : n.level == "warning" ? .warning : .info, capture: nil, source: "LogArchive")
        }
    }

    /// Start: parts left pending by an earlier launch are compressed, the index rebuilt and summed up in one line.
    private func startArchive() {
        let fakePin = CaptureDiagnostics.isEnabled ? UserDefaults.standard.double(forKey: "diagLogFakePin") : 0
        archiveQueue.async {
            guard var a = self.openArchive() else { return }
            let notes = a.processPending(now: Date(), freeBytes: Self.archiveFreeBytes())
            self.archive = a
            self.writeArchiveNotes(notes)
            self.write(a.summary, level: .info, capture: nil, source: "LogArchive")
        }
        if fakePin > 0 {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + fakePin) {
                let now = Date()
                self.pin(reason: "test pin (-diagLogFakePin \(Int(fakePin)))", from: now.addingTimeInterval(-60), to: now)
            }
        }
    }

    /// Log queue, right after a rotation: the part that left the chain is compressed on the archive queue.
    private func archiveAfterRotation() {
        let budget = writeBudget
        archiveQueue.async {
            guard var a = self.openArchive() else { return }
            if let budget { a.setWriteWindow(start: budget.start, bytes: budget.bytes) }
            let notes = a.processPending(now: Date(), freeBytes: Self.archiveFreeBytes())
            self.archive = a
            self.writeArchiveNotes(notes)
        }
    }

    /// Keeps the parts holding [from − 10 min, to] from the cap until sent or 30 days old (any thread). Logs what.
    func pin(reason: String, from: Date, to: Date) {
        queue.async { try? self.handle?.synchronize() }
        archiveQueue.async {
            guard var a = self.openArchive() else { return }
            let notes = a.pin(reason: reason, from: from, to: to, now: Date())
            self.archive = a
            self.writeArchiveNotes(notes)
        }
    }

    /// Log queue: pins the given (previous) session from its first to its last line as the index has them (its last
    /// 6 h at most), or the last 6 h before now when the index does not know it.
    private func pinSession(_ id: String, reason: String) {
        try? handle?.synchronize()
        archiveQueue.async {
            guard var a = self.openArchive() else { return }
            let now = Date()
            _ = a.rebuildIndex(now: now)
            let s = a.index.sessions.first { $0.id == id }
            let from = LogArchive.date(s?.first) ?? now.addingTimeInterval(-6 * 3600)
            let to = LogArchive.date(s?.last) ?? now
            let notes = a.pin(reason: reason, from: from, to: to, now: now)
            self.archive = a
            self.writeArchiveNotes(notes)
        }
    }

    /// The package was sent (Mail reported Sent or the share sheet completed): its pins stop protecting their parts.
    func markPinsSent() {
        archiveQueue.async {
            guard var a = self.openArchive() else { return }
            let notes = a.markSent(now: Date())
            self.archive = a
            self.writeArchiveNotes(notes)
        }
    }

    /// For View the log: archived parts and their total, pins active (any thread).
    func archiveSummary() -> String {
        archiveQueue.sync { openArchive()?.summary ?? "log index: not available" }
    }

    // MARK: - Device states

    /// Main. Battery level (every 1 % iOS reports) and charging state.
    private func logBattery() {
        // A Mac's battery from macOS (UIDevice reports "1%, full" there: Mac remote as-is check 2026-12-25).
        if DeviceKind.isMac {
            let r = MacPower.reading()
            let percent = r.percent
            let state = percent == nil ? "no battery" : r.onBattery ? "on battery" : "on mains power"
            guard percent != lastBattery || state != lastBatteryState else { return }
            lastBattery = percent
            lastBatteryState = state
            write("device: Mac battery \(percent.map { "\($0)%" } ?? "none"), \(state)",
                  level: (percent ?? 100) <= 10 && r.onBattery ? .warning : .info, capture: nil, source: "DiagnosticsLog")
            return
        }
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
        // With Low Power Mode and the thermal state on the same line (29 Dec: a field session's drain is read from these
        // lines; LogAnomaly's battery-fast expectation reads the level). iOS reports the level in 5 % steps.
        write("device: battery \(percent.map { "\($0)%" } ?? "unknown"), \(state); low power mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off"), thermal \(Self.thermalName(ProcessInfo.processInfo.thermalState))",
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
        // The log's own disk writes stay far under iOS's daily limit (LogWriteBudget): past 300 MB in 24 h, info lines wait.
        if level == .info {
            if writeBudget == nil {
                let saved = (try? Self.folder()).flatMap { LogArchive.load(diagnostics: $0) }
                writeBudget = LogWriteBudget(start: saved?.writeWindowStart ?? time.timeIntervalSince1970, bytes: saved?.writeWindowBytes ?? 0)
            }
            let verdict = writeBudget!.allowsInfo(now: time.timeIntervalSince1970)
            if !verdict.ok {
                counters.withLock { $0.dropped += 1 }
                if verdict.announce {
                    writeLine(String(format: "log: %.0f MB written by the log in 24 h (limit %.0f MB, iOS reports an app at about 1074 MB): info lines are left out until the window ends; warnings and errors still written (LOG_WRITE_BUDGET)",
                                     Double(writeBudget!.bytes) / 1e6, Double(LogWriteBudget.limit) / 1e6),
                              level: .warning, capture: nil, source: "DiagnosticsLog", time: time)
                }
                return
            }
        }
        writeLine(event, level: level, capture: capture, source: source, time: time)
        // Self-checks: a known defect that comes back shows as an error line (DiagnosticsText.selfCheck).
        if let problem = DiagnosticsText.selfCheck(event: event, capture: capture) {
            writeLine("log self-check: \(problem) (from \(source))", level: .error, capture: capture,
                      source: "DiagnosticsLog", time: time)
        }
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
            if let warning = fillWarning {
                fillWarning = nil
                writeLine(warning, level: .warning, capture: nil, source: "DiagnosticsLog", time: time)
            }
            keep(line: line, event: entry["ev"] as? String ?? event, level: level, time: time)
        } catch {
            counters.withLock { $0.writeFailures += 1 }
            handle = nil
            osLog.error("app log write failed (\(self.writeFailures) so far): \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Kept problem logs

    /// Queue only, after each line is written: into the open snapshot, then the anomaly table; an anomaly takes or
    /// joins a snapshot (KeptLogs). The keeper's own lines go into the snapshot but are never anomalies.
    private func keep(line: Data, event: String, level: DiagLevel, time: Date) {
        guard keeper != nil else { return }
        if let closed = keeper?.lineWritten(line, now: time) {
            keeperLine(String(format: "problem log kept: %@ closed after its 10 minutes, %.1f MB", closed.name, Double(closed.bytes) / 1_000_000),
                       level: .info, time: time)
        }
        guard !writingKeeperLine else { return }
        let hits = detector.observe(AnomalyLine(time: time.timeIntervalSinceReferenceDate, level: level.rawValue, event: event))
        for hit in hits {
            try? handle?.synchronize()
            do {
                switch try keeper?.anomaly(id: hit.id, reason: hit.reason, evidence: hit.evidence, now: time) {
                case let .created(name, bytes)?:
                    refreshKeptCount()
                    keeperLine(String(format: "problem log kept: %@ – %@ (%@); %.1f MB of log before it copied, the next 10 minutes follow",
                                      name, hit.reason, String(hit.evidence.prefix(120)), Double(bytes) / 1_000_000), level: .warning, time: time)
                case let .joined(name)?:
                    keeperLine("problem log kept: \(hit.id) – \(hit.reason) joins \(name)", level: .info, time: time)
                case let .atCap(firstTime, bytes)?:
                    if firstTime {
                        keeperLine(String(format: "problem log NOT kept: the kept problem logs reached %.0f MB (cap %.0f MB); nothing old is deleted – send or delete them from the ⋯ menu (%@: %@)",
                                          Double(bytes) / 1_000_000, Double(KeptLogs.capBytes) / 1_000_000, hit.id, hit.reason),
                                   level: .warning, time: time)
                    }
                case nil:
                    break
                }
            } catch {
                keeperLine("problem log could not be kept (\(hit.id)): \(error.localizedDescription) (KEPT_LOG_FAILED)", level: .error, time: time)
            }
        }
    }

    private func keeperLine(_ event: String, level: DiagLevel, time: Date) {
        writingKeeperLine = true
        writeLine(event, level: level, capture: nil, source: "DiagnosticsLog", time: time)
        writingKeeperLine = false
    }

    /// Queue only: recounts the snapshots and tells the screens on the main queue.
    private func refreshKeptCount() {
        guard let dir = try? Self.folder() else { return }
        let n = KeptLogs.snapshots(in: dir).count
        let changed = keptState.withLock { (old: inout Int) -> Bool in
            let differs = old != n
            old = n
            return differs
        }
        if changed { DispatchQueue.main.async { NotificationCenter.default.post(name: Self.keptChanged, object: nil) } }
    }

    /// The kept snapshots now (count, bytes), for Send diagnostics (any thread; waits for pending lines).
    func keptSummary() -> (count: Int, bytes: Int) {
        queue.sync {
            guard let dir = try? Self.folder() else { return (0, 0) }
            let s = KeptLogs.snapshots(in: dir)
            return (s.count, s.reduce(0) { $0 + $1.bytes })
        }
    }

    /// Deletes every kept snapshot: only with the user's yes (the dialog's Delete makes the confirmation). `from` says
    /// which dialog, for the log. Calls back on the main queue with what was deleted.
    func deleteKept(_ confirmation: KeptLogs.Confirmation, from: String, done: (@MainActor (Int, Int) -> Void)? = nil) {
        queue.async {
            guard let dir = try? Self.folder() else { return }
            var k = self.keeper ?? KeptLogs(diagnostics: dir)
            let (count, bytes) = k.deleteAll(confirmation)
            if self.keeper != nil { self.keeper = k }
            self.refreshKeptCount()
            self.keeperLine(String(format: "problem logs deleted: %d (%.1f MB), the user said Delete (%@)", count, Double(bytes) / 1_000_000, from),
                            level: .info, time: Date())
            DispatchQueue.main.async { done?(count, bytes) }
        }
    }

    /// Once at launch (start): counts the snapshots left from earlier launches. Not in test mode (keepEnabled off), so
    /// a tester's kept logs never add a menu row during a device test.
    private func countKeptAtLaunch() {
        guard keepEnabled else { return }
        queue.async {
            self.refreshKeptCount()
            let n = self.keptCount
            if n > 0 {
                self.keeperLine("problem logs kept from earlier: \(n) (shown in the ⋯ menu until sent or deleted)", level: .info, time: Date())
            }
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
            // A part that filled in under 80 min (the parts then hold under 4 h): said in the log, after this line.
            // Not with a test cap (-diagLogCapBytes), which fills in seconds on purpose.
            if Self.maxFileBytes == LogRotation.fileBytes,
               let created = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.creationDate] as? Date {
                fillWarning = LogRotation.fillWarning(seconds: Date().timeIntervalSince(created), bytes: fileSize)
            }
            // The oldest part is kept: renamed into archive/ and compressed there at background priority (LogArchive).
            try LogRotation.rotate(dir: dir, archive: dir.appendingPathComponent(LogArchive.folderName, isDirectory: true))
            FileManager.default.createFile(atPath: url.path, contents: nil)
            handle = try FileHandle(forWritingTo: url)
            fileSize = 0
            osLog.info("app log rotated")
            archiveAfterRotation()
        }
        try handle?.write(contentsOf: line)
        fileSize += line.count
        writeBudget?.wrote(line.count)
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
            // The log around the report is kept until sent (LogArchive): 2027-01-01 the iPhone 13's first CPU report window
            // had rolled out of the log before the phone was copied.
            if anything {
                let kinds = [crashes.isEmpty ? nil : "\(crashes.count) crash", hangs.isEmpty ? nil : "\(hangs.count) hang",
                             cpu.isEmpty ? nil : "\(cpu.count) CPU", disk.isEmpty ? nil : "\(disk.count) disk-write"].compactMap { $0 }
                pin(reason: "MetricKit report \(name) (\(kinds.joined(separator: ", ")))", from: payload.timeStampBegin, to: payload.timeStampEnd)
            }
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

// MARK: - User text (rules in DiagnosticsText.swift)

extension CaptureDiagnostics {
    /// Wraps user text (names, notes, labels) so the always-on log shows "‹text N›" instead; the
    /// test-mode log and os_log show the text itself.
    static func userText(_ text: String) -> String { DiagnosticsText.userText(text) }
    /// A list of user texts for a log line, comma-separated, each marked. Not "\(array)": Swift prints an array's
    /// strings in straight quotes, which the self-check rightly flags in a setups line (device test 2026-12-12 08:38).
    static func userTextList(_ texts: [String]) -> String { DiagnosticsText.userTextList(texts) }
    static func redactUserText(_ event: String) -> String { DiagnosticsText.redactUserText(event) }
    static func plainUserText(_ event: String) -> String { DiagnosticsText.plainUserText(event) }
}

// MARK: - Commands in the log

extension SetupAction {
    /// Names marked as user text, so the always-on log shows tags instead.
    var logText: String {
        func q(_ s: String) -> String { "“\(s)”" }
        switch self {
        case .saveConfigurationAsNew(let name, _): return "saveConfigurationAsNew \(q(name))"
        case .overwriteConfiguration(let name, _): return "overwriteConfiguration \(q(name))"
        case .loadConfiguration(let name): return "loadConfiguration \(q(name))"
        case .renameConfiguration(let from, let to): return "renameConfiguration \(q(from)) -> \(q(to))"
        case .deleteConfiguration(let name): return "deleteConfiguration \(q(name))"
        case .saveFraming(let original, let framing):
            return "saveFraming \(q(framing.name))\(original.map { " (was \(q($0)))" } ?? " (new)")"
        case .selectFraming(let name): return "selectFraming \(q(name))"
        case .deleteFraming(let name): return "deleteFraming \(q(name))"
        case .setFieldLabels(let labels): return "setFieldLabels \(labels.map(q))"
        case .setRecordInPhotos(let on): return "setRecordInPhotos \(on)"
        case .setRecordLocation(let on): return "setRecordLocation \(on)"
        case .setLocationMode(let raw): return "setLocationMode \(raw)"
        case .calibrateAim(let bearing, let elevation):
            return "calibrateAim \(bearing.map { "bearing \(SetupRecord.number($0))°" } ?? "level") elevation \(SetupRecord.number(elevation))°"
        case .clearAimCalibration: return "clearAimCalibration"
        case .pinConfiguration(let name, let pinned): return "pinConfiguration \(q(name)) \(pinned)"
        case .setConfigurationMount(let name, let mount): return "setConfigurationMount \(q(name)) \(mount)"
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
