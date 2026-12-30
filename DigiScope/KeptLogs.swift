//
// File: DigiScope/KeptLogs.swift
// Description: Problem logs kept until they are sent or the user deletes them (operator 2026-12-30: "if anomalies are
//              detected then the logs don't get overwritten till they're sent or user says go ahead and delete them").
//              On an anomaly (LogAnomaly.swift) logging goes on as before, and a snapshot is taken in
//              Documents/Diagnostics/kept/<UTC stamp>-<first reason>/: the previous part (app-log.1.jsonl) and the
//              live part up to now are copied, the reasons go to reasons.txt, and for the next 10 minutes every
//              line is also written to app-log.after.jsonl there, so the aftermath is kept too. Anomalies inside
//              that window join the same snapshot (their reasons added; the window grows to at most 30 min from
//              its start), so a burst gives one snapshot, not many. Rotation never touches kept/. The kept total
//              is capped at 30 MB: at the cap no new snapshot is made (one line says so per launch) and nothing
//              old is deleted; the ⋯ menu then shows the kept count. Deleting needs the user's yes: deleteAll only
//              acts on a Confirmation, which only the confirmation dialog makes. Only the previous and live parts
//              are copied (not all three): at 1.7 MB an hour they hold 2-3 hours before the anomaly, and a
//              snapshot stays under ~6 MB (about 0.3 MB zipped), so the cap holds at least five.
//              Pure Foundation, no UIKit: tested on a Mac (Tools/LogTests/LogKeepTests.swift). Not thread-safe:
//              the log queue only (DiagnosticsLog).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30
//

import Foundation

struct KeptLogs {
    /// The user's yes to deleting kept problem logs. Made only by the confirmation dialog's Delete button
    /// (DiagnosticsSender.confirmDeleteKept) and by the tests.
    struct Confirmation {
        fileprivate init() {}
        static func userSaidDelete() -> Confirmation { Confirmation() }
    }

    enum Outcome: Equatable {
        /// A new snapshot: its folder name and the bytes copied.
        case created(name: String, bytes: Int)
        /// Added to the snapshot still open.
        case joined(name: String)
        /// The cap is reached: nothing new is kept. `firstTime`: the first refusal since the last deletion (log it).
        case atCap(firstTime: Bool, bytes: Int)
    }

    static let folderName = "kept"
    static let afterFileName = "app-log.after.jsonl"
    static let reasonsFileName = "reasons.txt"
    /// Total size of all snapshots beyond which no new one is made.
    static let capBytes = 30_000_000
    /// Lines written into a new snapshot after its anomaly.
    static let window = 600.0
    /// A snapshot stays open at most this long from its first anomaly, however many join.
    static let maxWindow = 1800.0

    let diagnostics: URL
    let cap: Int
    private(set) var open: (name: String, started: Date, until: Date)?
    private var capNoted = false

    init(diagnostics: URL, cap: Int = KeptLogs.capBytes) {
        self.diagnostics = diagnostics
        self.cap = cap
    }

    var folder: URL { diagnostics.appendingPathComponent(Self.folderName, isDirectory: true) }

    // MARK: - Reading

    /// Snapshot folders, oldest first, with their sizes.
    static func snapshots(in diagnostics: URL) -> [(url: URL, bytes: Int)] {
        let dir = diagnostics.appendingPathComponent(folderName, isDirectory: true)
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { ($0, size(of: $0)) }
    }

    /// A file's size, or a folder's total.
    static func size(of url: URL) -> Int {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
        if values?.isDirectory != true { return values?.fileSize ?? 0 }
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total = 0
        for case let file as URL in walker { total += (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        return total
    }

    static func totalBytes(in diagnostics: URL) -> Int { snapshots(in: diagnostics).reduce(0) { $0 + $1.bytes } }

    // MARK: - Keeping

    /// An anomaly at `now`. Copies the previous and live parts into a new snapshot, or joins the open one, or refuses
    /// at the cap (deleting nothing). The live part must be flushed before (DiagnosticsLog does).
    mutating func anomaly(id: String, reason: String, evidence: String, now: Date) throws -> Outcome {
        let fm = FileManager.default
        let stamp = Self.stamp(now)
        let reasonLine = "\(Self.iso(now)) \(id): \(reason) – \(evidence)\n"
        if let o = open, now < o.until {
            let dir = folder.appendingPathComponent(o.name, isDirectory: true)
            try Self.append(Data(reasonLine.utf8), to: dir.appendingPathComponent(Self.reasonsFileName))
            let until = min(o.started.addingTimeInterval(Self.maxWindow), max(o.until, now.addingTimeInterval(Self.window)))
            open = (o.name, o.started, until)
            return .joined(name: o.name)
        }
        open = nil
        let total = Self.totalBytes(in: diagnostics)
        if total >= cap {
            defer { capNoted = true }
            return .atCap(firstTime: !capNoted, bytes: total)
        }
        let slug = id.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let name = "\(stamp)-\(String(slug).prefix(40))"
        let dir = folder.appendingPathComponent(name, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var bytes = 0
        for part in [LogRotation.name(part: 1), LogRotation.fileName] {
            let from = diagnostics.appendingPathComponent(part)
            guard fm.fileExists(atPath: from.path) else { continue }
            let to = dir.appendingPathComponent(part)
            try fm.copyItem(at: from, to: to)
            bytes += Self.size(of: to)
        }
        try Data(reasonLine.utf8).write(to: dir.appendingPathComponent(Self.reasonsFileName))
        open = (name, now, now.addingTimeInterval(Self.window))
        return .created(name: name, bytes: bytes)
    }

    /// Every line written while a snapshot is open (after its anomaly) also goes into it. Returns the snapshot's name
    /// and size when this call closed it (its window is over), for the log.
    mutating func lineWritten(_ line: Data, now: Date) -> (name: String, bytes: Int)? {
        guard let o = open else { return nil }
        let dir = folder.appendingPathComponent(o.name, isDirectory: true)
        if now >= o.until {
            open = nil
            return (o.name, Self.size(of: dir))
        }
        try? Self.append(line, to: dir.appendingPathComponent(Self.afterFileName))
        return nil
    }

    // MARK: - Deleting (only with the user's yes)

    /// Deletes every snapshot. Without a confirmation it deletes nothing. Returns what was deleted.
    @discardableResult
    mutating func deleteAll(_ confirmation: Confirmation?) -> (count: Int, bytes: Int) {
        guard confirmation != nil else { return (0, 0) }
        let all = Self.snapshots(in: diagnostics)
        var count = 0, bytes = 0
        for s in all where (try? FileManager.default.removeItem(at: s.url)) != nil {
            count += 1
            bytes += s.bytes
        }
        open = nil
        capNoted = false
        return (count, bytes)
    }

    // MARK: - Helpers

    private static func append(_ data: Data, to url: URL) throws {
        if !FileManager.default.fileExists(atPath: url.path) {
            try data.write(to: url)
            return
        }
        let h = try FileHandle(forWritingTo: url)
        defer { try? h.close() }
        _ = try h.seekToEnd()
        try h.write(contentsOf: data)
    }

    /// "20261229T141032Z" (sorts by time, no characters a file system dislikes).
    static func stamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f.string(from: date)
    }

    static func iso(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        return f.string(from: date)
    }
}
