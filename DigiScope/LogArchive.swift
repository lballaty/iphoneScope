//
// File: DigiScope/LogArchive.swift
// Description: Weeks of the always-on log instead of hours, and never the hours around a problem lost (operator
//              2027-01-01: "we need to improve the logging and saving to more logs this is again a situation where we
//              lost logs"; the iPhone 13's field session lost 12:32-12:56, with the first CPU report's window, because
//              the three raw parts (9 MB) had rolled over before the phone was copied).
//              - Archive: the part that leaves the raw chain (app-log.2.jsonl) is no longer deleted. The rotation only
//                renames it to archive/pending-<stamp>.jsonl (instant, on the log queue); here, on a low-priority
//                queue, it is compressed once to archive/app-log-<first line>-<last line>.jsonl.gz (gzip: Apple's
//                DEFLATE plus the RFC 1952 header and CRC-32, so zcat, gunzip, Python and Android all read it), checked
//                by decompressing, and the pending file removed. Measured on the copied field logs of 2027-01-01:
//                13.1:1 (iPhone 13) and 23.8:1 (iPhone 12) (Design/Log-Retention.md).
//              - Cap: the archive is kept under 50 MB, removing the oldest unprotected part first, one file at a time,
//                only files named app-log-*.jsonl.gz in archive/. Pinned parts may take it up to 100 MB; past that the
//                oldest pinned part goes too (said in the log). A removal of a part newer than 7 days is a warning.
//              - Pins: a MetricKit crash, hang, CPU or disk-write report, or a launch after an unexpected end, pins a
//                time window (10 minutes before it included). Every part overlapping an active pin is protected from the
//                cap until the pin is sent (Mail Sent or the share sheet completed with it in the package) or the part
//                is 30 days old. A pin is a time window, not a file, so it follows a part through rotation and archive.
//              - Session index: log-index.json next to the log: every part (archived and raw), every session (first and
//                last line, app version with build and revision, lines, bytes, which parts hold it, whether its start
//                or lines in its middle are missing), the pins and every dropped part. A copied log says at once what is
//                missing. A session from the last 24 h that lost any part is a warning in the log (once per session).
//              - Storage: below 500 MB free no new compressed part is added (logged once; again when it recovers), except
//                a pinned one (~0.15 MB). LogWriteBudget keeps the log's own writes far under iOS's disk-write limit.
//              Pure Foundation, no UIKit: tested on a Mac (Tools/LogTests/LogArchiveTests.swift). Not thread-safe: one
//              serial queue only (DiagnosticsLog's archive queue). Android: LogArchive.kt, the same rules.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, log archive)
// Created: 2027-01-01
//

import Foundation

// MARK: - gzip

/// gzip (RFC 1952) around Apple's raw DEFLATE (NSData .zlib is RFC 1951 at zlib level 5). One member per file.
enum Gzip {
    enum Failure: Error, CustomStringConvertible {
        case notGzip, truncated, crcMismatch, sizeMismatch, deflate(String)
        var description: String {
            switch self {
            case .notGzip: return "not a gzip file"
            case .truncated: return "truncated gzip file"
            case .crcMismatch: return "CRC-32 does not match"
            case .sizeMismatch: return "length does not match"
            case .deflate(let s): return "DEFLATE failed: \(s)"
            }
        }
    }

    private static let table: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for b in raw { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        }
        return c ^ 0xFFFF_FFFF
    }

    static func compress(_ data: Data) throws -> Data {
        let body: Data
        do { body = try (data as NSData).compressed(using: .zlib) as Data } catch { throw Failure.deflate("\(error)") }
        var out = Data([0x1F, 0x8B, 0x08, 0x00, 0, 0, 0, 0, 0x00, 0xFF])  // no name, no time (reproducible), OS unknown
        out.append(body)
        var crc = crc32(data).littleEndian
        var size = UInt32(truncatingIfNeeded: data.count).littleEndian
        withUnsafeBytes(of: &crc) { out.append(contentsOf: $0) }
        withUnsafeBytes(of: &size) { out.append(contentsOf: $0) }
        return out
    }

    static func decompress(_ gz: Data) throws -> Data {
        let b = [UInt8](gz)
        guard b.count >= 18 else { throw Failure.truncated }
        guard b[0] == 0x1F, b[1] == 0x8B, b[2] == 8 else { throw Failure.notGzip }
        let flags = b[3]
        var i = 10
        if flags & 0x04 != 0 { guard i + 2 <= b.count else { throw Failure.truncated }; i += 2 + Int(b[i]) + Int(b[i + 1]) << 8 }
        if flags & 0x08 != 0 { while i < b.count, b[i] != 0 { i += 1 }; i += 1 }
        if flags & 0x10 != 0 { while i < b.count, b[i] != 0 { i += 1 }; i += 1 }
        if flags & 0x02 != 0 { i += 2 }
        guard i <= b.count - 8 else { throw Failure.truncated }
        let body = Data(b[i..<(b.count - 8)])
        let out: Data
        do { out = try (body as NSData).decompressed(using: .zlib) as Data } catch { throw Failure.deflate("\(error)") }
        let t = b.count - 8
        let crc = UInt32(b[t]) | UInt32(b[t + 1]) << 8 | UInt32(b[t + 2]) << 16 | UInt32(b[t + 3]) << 24
        let size = UInt32(b[t + 4]) | UInt32(b[t + 5]) << 8 | UInt32(b[t + 6]) << 16 | UInt32(b[t + 7]) << 24
        guard size == UInt32(truncatingIfNeeded: out.count) else { throw Failure.sizeMismatch }
        guard crc == crc32(out) else { throw Failure.crcMismatch }
        return out
    }
}

// MARK: - What a part holds

/// One session's lines within one part.
struct SessionSpan: Codable, Equatable {
    var id: String
    var app: String
    var first: String
    var last: String
    var lines: Int
    var bytes: Int
    var minSeq: Int
    var maxSeq: Int
}

/// One log part: its name, first and last line times, sizes and the sessions in it.
struct PartInfo: Codable, Equatable {
    var name: String
    var first: String?
    var last: String?
    var rawBytes: Int
    /// Bytes on disk (compressed for an archived part).
    var bytes: Int
    var sessions: [SessionSpan]
}

enum LogScan {
    private static let keysTime = [Array("\"t\":\"".utf8), Array("\"time\":\"".utf8)]
    private static let keysSession = [Array("\"sess\":\"".utf8), Array("\"session\":\"".utf8)]
    private static let keyApp = Array("\"app\":\"".utf8)
    private static let keySeq = Array("\"seq\":".utf8)

    /// Reads every complete line (a last line without its newline is skipped: it is still being written) for its time,
    /// session, app and sequence number. The iPhone's keys (t, sess) and Android's (time, session) both.
    static func scan(_ data: Data, name: String, bytes: Int? = nil) -> PartInfo {
        var sessions: [SessionSpan] = []
        var at: [String: Int] = [:]
        var first: String?, last: String?
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            let n = raw.count
            var start = 0
            while start < n {
                guard let nl = memchr(base + start, 0x0A, n - start) else { break }
                let end = base.distance(to: nl.assumingMemoryBound(to: UInt8.self))
                let line = UnsafeBufferPointer(start: base + start, count: end - start)
                defer { start = end + 1 }
                guard let t = stringValue(line, keysTime) else { continue }
                if first == nil { first = t }
                last = t
                let id = stringValue(line, keysSession) ?? "?"
                let seq = intValue(line, keySeq) ?? 0
                let size = end - start + 1
                if let i = at[id] {
                    sessions[i].last = t
                    sessions[i].lines += 1
                    sessions[i].bytes += size
                    if seq > 0 { sessions[i].minSeq = sessions[i].minSeq == 0 ? seq : min(sessions[i].minSeq, seq) }
                    sessions[i].maxSeq = max(sessions[i].maxSeq, seq)
                } else {
                    at[id] = sessions.count
                    sessions.append(SessionSpan(id: id, app: stringValue(line, [keyApp]) ?? "?", first: t, last: t, lines: 1,
                                                bytes: size, minSeq: seq, maxSeq: seq))
                }
            }
        }
        return PartInfo(name: name, first: first, last: last, rawBytes: data.count, bytes: bytes ?? data.count, sessions: sessions)
    }

    private static func find(_ line: UnsafeBufferPointer<UInt8>, _ key: [UInt8]) -> Int? {
        guard let base = line.baseAddress, line.count >= key.count else { return nil }
        return key.withUnsafeBytes { k -> Int? in
            guard let hit = memmem(base, line.count, k.baseAddress, key.count) else { return nil }
            return base.distance(to: hit.assumingMemoryBound(to: UInt8.self)) + key.count
        }
    }

    private static func stringValue(_ line: UnsafeBufferPointer<UInt8>, _ keys: [[UInt8]]) -> String? {
        for key in keys {
            guard let from = find(line, key) else { continue }
            var to = from
            while to < line.count, line[to] != 0x22 { to += 1 }
            return String(decoding: UnsafeBufferPointer(rebasing: line[from..<to]), as: UTF8.self)
        }
        return nil
    }

    private static func intValue(_ line: UnsafeBufferPointer<UInt8>, _ key: [UInt8]) -> Int? {
        guard var i = find(line, key) else { return nil }
        var v = 0, digits = 0
        while i < line.count, line[i] >= 0x30, line[i] <= 0x39 { v = v * 10 + Int(line[i] - 0x30); i += 1; digits += 1 }
        return digits > 0 ? v : nil
    }
}

// MARK: - Index

/// A time window whose parts are kept until sent or 30 days old.
struct LogPin: Codable, Equatable {
    var id: String
    var reason: String
    /// Window start (10 minutes before the report or end included) and end, ISO 8601 UTC.
    var from: String
    var to: String
    var pinnedAt: String
    var sentAt: String?
}

/// A part that was removed (cap, low storage, a failed compression) or found missing.
struct DroppedPart: Codable, Equatable {
    var name: String
    var first: String?
    var last: String?
    var sessions: [String]
    var reason: String
    var at: String
    var bytes: Int
}

/// One session as the parts on the phone hold it.
struct SessionEntry: Codable, Equatable {
    var id: String
    var app: String
    var first: String
    var last: String
    var lines: Int
    var bytes: Int
    /// Parts holding it, oldest first (archive/app-log-….jsonl.gz, app-log.2.jsonl, …, app-log.jsonl).
    var parts: [String]
    /// Its first line (sequence 1) is not on the phone any more: the start of the session is missing.
    var startMissing: Bool
    /// Lines between its first and last kept line that are not on the phone (sequence numbers missing).
    var missingLines: Int
    /// Parts named in the dropped list that held lines of it.
    var droppedParts: [String]
}

struct LogIndex: Codable, Equatable {
    var version = 1
    var updated = ""
    /// What the file is, for whoever opens it.
    var about = "justScope always-on log index: archived (compressed) and raw parts, sessions, pins, dropped parts. Read the parts oldest first: archive/ by name, then app-log.2.jsonl, app-log.1.jsonl, app-log.jsonl (Tools/LogTests/join-app-logs.py)."
    var archived: [PartInfo] = []
    var chain: [PartInfo] = []
    var sessions: [SessionEntry] = []
    var pins: [LogPin] = []
    var dropped: [DroppedPart] = []
    var archiveBytes = 0
    var capBytes = 0
    /// Days from the oldest kept line to the newest.
    var daysHeld = 0.0
    /// Sessions already warned about as incomplete (so the warning comes once).
    var warnedSessions: [String] = []
    /// The log's own writes in the current 24 h window (LogWriteBudget), carried across launches.
    var writeWindowStart: Double = 0
    var writeWindowBytes = 0
    /// Since when no compressed part is added for low storage (nil: storage enough).
    var storageLowSince: String?
}

// MARK: - The archive

struct LogArchive {
    struct Limits {
        var capBytes = 50_000_000
        var hardCapBytes = 100_000_000
        var minFreeBytes: Int64 = 500_000_000
        var pinBefore: TimeInterval = 600
        var pinMaxAge: TimeInterval = 30 * 86400
        var wantedDays = 7.0
        /// Archived parts in one Send diagnostics package besides the pinned ones (Mail takes about 20 MB).
        var sendBudget = 15_000_000
        var chainCount = LogRotation.fileCount
        /// A pin lasts at most this long into the past from its report end (a whole long session is not pinned).
        var maxPinSpan: TimeInterval = 6 * 3600
    }

    /// A line for the log (the archive never writes the log itself).
    struct Note: Equatable {
        let level: String
        let text: String
    }

    static let folderName = "archive"
    static let indexName = "log-index.json"
    static let pendingPrefix = "pending-"
    static let partPrefix = "app-log-"
    static let partSuffix = ".jsonl.gz"

    let diagnostics: URL
    let limits: Limits
    private(set) var index: LogIndex
    private var lowDisk = false
    /// Pins in the last package made (sent once the user's Mail or share reports success).
    private var packagedPins: [String] = []

    var folder: URL { diagnostics.appendingPathComponent(Self.folderName, isDirectory: true) }
    var indexURL: URL { diagnostics.appendingPathComponent(Self.indexName) }

    /// Loads the index (a missing or unreadable one starts fresh; `loadNote` says which) and reconciles it with the
    /// files: an archived part missing from disk is recorded as dropped, a file the index does not know is added.
    init(diagnostics: URL, limits: Limits = Limits(), now: Date = Date()) {
        self.diagnostics = diagnostics
        self.limits = limits
        if let data = try? Data(contentsOf: diagnostics.appendingPathComponent(Self.indexName)),
           let decoded = try? JSONDecoder().decode(LogIndex.self, from: data) {
            index = decoded
        } else {
            index = LogIndex()
        }
        index.capBytes = limits.capBytes
        lowDisk = index.storageLowSince != nil
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        reconcile(now: now)
    }

    static func load(diagnostics: URL) -> LogIndex? {
        guard let data = try? Data(contentsOf: diagnostics.appendingPathComponent(indexName)) else { return nil }
        return try? JSONDecoder().decode(LogIndex.self, from: data)
    }

    // MARK: Names and times

    private static let isoFull: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()
    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    static func iso(_ d: Date) -> String { isoFull.string(from: d) }
    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        return isoFull.date(from: s) ?? isoPlain.date(from: s)
    }

    /// "20270101T123200Z" from a line time (sorts by time, no characters a file system dislikes).
    static func stamp(_ iso: String?) -> String {
        guard let d = date(iso) else { return "unknown" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f.string(from: d)
    }

    /// "20270101T123200815Z" from a line time ("unknown" when it cannot be read).
    static func stampMillis(_ iso: String?) -> String { date(iso).map { stampMillis($0) } ?? "unknown" }

    static func stampMillis(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmssSSS'Z'"
        return f.string(from: d)
    }

    static func isPart(_ name: String) -> Bool { name.hasPrefix(partPrefix) && name.hasSuffix(partSuffix) }

    /// "50 MB", or "8 kB" under 1 MB (a test cap read "archive over 0 MB" on the device check).
    static func sizeText(_ bytes: Int) -> String {
        bytes >= 1_000_000 ? String(format: "%.0f MB", Double(bytes) / 1e6) : String(format: "%.0f kB", Double(bytes) / 1e3)
    }

    // MARK: Compressing (archive queue)

    /// Compresses every pending part (oldest first), then keeps the archive under the cap and writes the index.
    /// `freeBytes`: free storage now (nil: unknown, treated as enough).
    mutating func processPending(now: Date, freeBytes: Int64?) -> [Note] {
        var notes: [Note] = []
        let fm = FileManager.default
        let pending = ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasPrefix(Self.pendingPrefix) && $0.hasSuffix(".jsonl") }.sorted()
        for name in pending {
            let url = folder.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url) else {
                notes.append(Note(level: "error", text: "log archive: \(name) could not be read (LOG_ARCHIVE_READ_FAILED)"))
                continue
            }
            var info = LogScan.scan(data, name: name)
            guard info.first != nil else {
                try? fm.removeItem(at: url)
                continue
            }
            let protected = isProtected(info, now: now)
            let low = freeBytes.map { $0 < limits.minFreeBytes } ?? false
            if low && !protected {
                if !lowDisk {
                    lowDisk = true
                    // Also in the index: the warning line itself can be in a part later dropped for the same reason
                    // (device check 2027-01-01 20:46).
                    index.storageLowSince = Self.iso(now)
                    notes.append(Note(level: "warning", text: String(format: "log archive: storage low (%.0f MB free, under %.0f MB): no new compressed parts until there is room; the raw parts go on as before",
                                                                     Double(freeBytes ?? 0) / 1e6, Double(limits.minFreeBytes) / 1e6)))
                }
                try? fm.removeItem(at: url)
                notes += drop(info, reason: "storage low", now: now)
                continue
            }
            if !low && lowDisk {
                lowDisk = false
                index.storageLowSince = nil
                notes.append(Note(level: "info", text: String(format: "log archive: storage back above %.0f MB, compressed parts are added again", Double(limits.minFreeBytes) / 1e6)))
            }
            // Millisecond stamps: with small parts (test caps, or a burst) several parts share a second, and a "-2" suffix
            // sorts before the plain name (device check 2027-01-01 20:35: parts joined out of order).
            let final = uniqueName("\(Self.partPrefix)\(Self.stampMillis(info.first))-\(Self.stampMillis(info.last))\(Self.partSuffix)")
            do {
                let gz = try Gzip.compress(data)
                guard try Gzip.decompress(gz) == data else { throw Gzip.Failure.sizeMismatch }
                let tmp = folder.appendingPathComponent(final + ".tmp")
                try gz.write(to: tmp, options: .atomic)
                try fm.moveItem(at: tmp, to: folder.appendingPathComponent(final))
                try fm.removeItem(at: url)
                info.name = final
                info.bytes = gz.count
                index.archived.append(info)
                index.archived.sort { $0.name < $1.name }
                notes.append(Note(level: "info", text: String(format: "log archive: %@ compressed %.2f MB to %.2f MB (%.1f:1)%@",
                                                              final, Double(data.count) / 1e6, Double(gz.count) / 1e6,
                                                              Double(data.count) / Double(max(gz.count, 1)), protected ? ", pinned" : "")))
            } catch {
                notes.append(Note(level: "error", text: "log archive: \(name) not compressed (\(error)); the raw part is kept for the next try (LOG_ARCHIVE_COMPRESS_FAILED)"))
            }
        }
        notes += enforceCap(now: now)
        notes += rebuildIndex(now: now)
        return notes
    }

    private func uniqueName(_ name: String) -> String {
        let fm = FileManager.default
        guard fm.fileExists(atPath: folder.appendingPathComponent(name).path) else { return name }
        // "_0002" sorts after the plain name ("_" is after ".") and the numbers, zero-padded, sort among themselves, so
        // the archive read by name stays in time order.
        let base = String(name.dropLast(Self.partSuffix.count))
        var n = 2
        func candidate() -> String { "\(base)_\(String(format: "%04d", n))\(Self.partSuffix)" }
        while fm.fileExists(atPath: folder.appendingPathComponent(candidate()).path) { n += 1 }
        return candidate()
    }

    // MARK: Cap

    /// Removes the oldest unprotected archived parts, one file at a time, until the archive is under the cap; pinned
    /// parts only past the hard cap. Only files named app-log-*.jsonl.gz in archive/ are ever removed.
    mutating func enforceCap(now: Date) -> [Note] {
        var notes: [Note] = []
        var total = index.archived.reduce(0) { $0 + $1.bytes }
        while total > limits.capBytes {
            var pick = index.archived.firstIndex { !isProtected($0, now: now) }
            var why = "archive over \(Self.sizeText(limits.capBytes))"
            if pick == nil {
                guard total > limits.hardCapBytes else { break }
                pick = index.archived.indices.first
                why = "archive over \(Self.sizeText(limits.hardCapBytes)) even with only pinned parts left"
            }
            guard let i = pick else { break }
            let part = index.archived[i]
            guard Self.isPart(part.name) else { index.archived.remove(at: i); continue }
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(part.name))
            index.archived.remove(at: i)
            total -= part.bytes
            notes.append(Note(level: isProtected(part, now: now) ? "warning" : "info",
                              text: String(format: "log archive: oldest part %@ removed (%.2f MB, %@ to %@): %@",
                                           part.name, Double(part.bytes) / 1e6, part.first ?? "?", part.last ?? "?", why)))
            if let last = Self.date(part.last), now.timeIntervalSince(last) < limits.wantedDays * 86400 {
                notes.append(Note(level: "warning", text: String(format: "log archive: holds under %.0f days: a part only %.1f days old was removed to stay under the cap (the log is filling fast)",
                                                                 limits.wantedDays, now.timeIntervalSince(last) / 86400)))
            }
            notes += drop(part, reason: why, now: now)
        }
        return notes
    }

    /// Records a dropped part; warns when a session from the last 24 h lost lines with it.
    private mutating func drop(_ part: PartInfo, reason: String, now: Date) -> [Note] {
        index.dropped.append(DroppedPart(name: part.name, first: part.first, last: part.last, sessions: part.sessions.map(\.id),
                                         reason: reason, at: Self.iso(now), bytes: part.bytes))
        let recent = part.sessions.filter { (Self.date($0.last).map { now.timeIntervalSince($0) < 86400 }) ?? false }
        guard !recent.isEmpty else { return [] }
        return [Note(level: "warning", text: "log archive: lines of session\(recent.count == 1 ? "" : "s") \(recent.map(\.id).joined(separator: ", ")) from the last 24 h are gone (\(part.name), \(part.first ?? "?") to \(part.last ?? "?"), \(reason)) (LOG_SESSION_PART_DROPPED)")]
    }

    // MARK: Pins

    func isActive(_ pin: LogPin) -> Bool { pin.sentAt == nil }

    /// A part overlapping an active pin, and younger than the pin's maximum age, is protected.
    func isProtected(_ part: PartInfo, now: Date) -> Bool {
        guard let first = Self.date(part.first), let last = Self.date(part.last) else { return false }
        guard now.timeIntervalSince(last) < limits.pinMaxAge else { return false }
        return index.pins.contains { pin in
            guard isActive(pin), let from = Self.date(pin.from), let to = Self.date(pin.to) else { return false }
            return first <= to && last >= from
        }
    }

    /// Pins the window [from - 10 min, to] (at most maxPinSpan long). Names the parts it covers now. A pin identical to
    /// an earlier one is not added twice.
    mutating func pin(reason: String, from: Date, to: Date, now: Date) -> [Note] {
        let start = max(from, to.addingTimeInterval(-limits.maxPinSpan)).addingTimeInterval(-limits.pinBefore)
        let p = LogPin(id: Self.stampMillis(now) + "-\(index.pins.count + 1)", reason: reason, from: Self.iso(start), to: Self.iso(to),
                       pinnedAt: Self.iso(now), sentAt: nil)
        // The same report delivered again (MetricKit's past payloads at a later launch) is not pinned again, sent or not.
        if index.pins.contains(where: { $0.reason == p.reason && $0.from == p.from && $0.to == p.to }) { return [] }
        index.pins.append(p)
        var notes = rebuildIndex(now: now)
        let covered = (index.archived + index.chain).filter { part in
            guard let f = Self.date(part.first), let l = Self.date(part.last) else { return false }
            return f <= to && l >= start
        }.map(\.name)
        notes.insert(Note(level: "info", text: "log pinned: \(p.from) to \(p.to) (\(reason)); kept from the cap until sent or 30 days old; parts now: \(covered.isEmpty ? "none on the phone (that time is no longer in the log)" : covered.joined(separator: ", "))"), at: 0)
        return notes
    }

    /// The pins in the last package are sent (the user's Mail reported Sent or the share sheet completed).
    mutating func markSent(now: Date) -> [Note] {
        guard !packagedPins.isEmpty else { return [] }
        var n = 0
        for i in index.pins.indices where packagedPins.contains(index.pins[i].id) && index.pins[i].sentAt == nil {
            index.pins[i].sentAt = Self.iso(now)
            n += 1
        }
        packagedPins = []
        guard n > 0 else { return [] }
        let notes = rebuildIndex(now: now)
        return [Note(level: "info", text: "log pins sent: \(n); their parts are ordinary archive parts again (removed oldest first at the cap)")] + notes
    }

    // MARK: Sending

    /// Archived parts for a package, oldest first: every protected part, then the newest others within the budget. The
    /// pins now active are remembered for markSent. The index file is not included here (the caller adds it).
    mutating func partsForSending(now: Date) -> [URL] {
        var chosen = Set<String>()
        var budget = limits.sendBudget
        for p in index.archived where isProtected(p, now: now) { chosen.insert(p.name); budget -= p.bytes }
        for p in index.archived.reversed() where !chosen.contains(p.name) {
            guard p.bytes <= budget else { break }
            chosen.insert(p.name)
            budget -= p.bytes
        }
        packagedPins = index.pins.filter { isActive($0) }.map(\.id)
        return index.archived.filter { chosen.contains($0.name) }.map { folder.appendingPathComponent($0.name) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    // MARK: Index

    /// Reconciles the archive folder with the index: missing files become dropped parts; unknown app-log-*.jsonl.gz
    /// files are added (their lines read back).
    private mutating func reconcile(now: Date) {
        let fm = FileManager.default
        let files = Set(((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).filter(Self.isPart))
        let known = Set(index.archived.map(\.name))
        for p in index.archived where !files.contains(p.name) {
            index.dropped.append(DroppedPart(name: p.name, first: p.first, last: p.last, sessions: p.sessions.map(\.id),
                                             reason: "missing from the archive folder", at: Self.iso(now), bytes: p.bytes))
        }
        index.archived.removeAll { !files.contains($0.name) }
        for name in files.subtracting(known).sorted() {
            let url = folder.appendingPathComponent(name)
            guard let gz = try? Data(contentsOf: url), let data = try? Gzip.decompress(gz) else { continue }
            var info = LogScan.scan(data, name: name, bytes: gz.count)
            info.name = name
            index.archived.append(info)
        }
        index.archived.sort { $0.name < $1.name }
    }

    /// Reads the raw chain (the live part every time, the older ones only when changed), rebuilds the session list and
    /// writes log-index.json. Warns once per session from the last 24 h that is missing its start or lines.
    mutating func rebuildIndex(now: Date) -> [Note] {
        var notes: [Note] = []
        var chain: [PartInfo] = []
        for name in LogRotation.namesOldestFirst(count: limits.chainCount) {
            let url = diagnostics.appendingPathComponent(name)
            guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int, size > 0 else { continue }
            if name != LogRotation.fileName, var cached = index.chain.first(where: { $0.rawBytes == size && $0.first != nil && firstLineTime(url) == $0.first }) {
                cached.name = name
                chain.append(cached)
                continue
            }
            guard let data = try? Data(contentsOf: url) else { continue }
            chain.append(LogScan.scan(data, name: name))
        }
        index.chain = chain
        let all = index.archived.map { p -> PartInfo in var q = p; q.name = "\(Self.folderName)/\(p.name)"; return q } + chain
        var order: [String] = []
        var merged: [String: SessionEntry] = [:]
        var seqs: [String: (min: Int, max: Int)] = [:]
        for part in all {
            for s in part.sessions {
                if var e = merged[s.id] {
                    e.first = min(e.first, s.first)
                    e.last = max(e.last, s.last)
                    e.lines += s.lines
                    e.bytes += s.bytes
                    if !e.parts.contains(part.name) { e.parts.append(part.name) }
                    merged[s.id] = e
                    let old = seqs[s.id] ?? (0, 0)
                    seqs[s.id] = (old.min == 0 ? s.minSeq : (s.minSeq == 0 ? old.min : min(old.min, s.minSeq)), max(old.max, s.maxSeq))
                } else {
                    order.append(s.id)
                    merged[s.id] = SessionEntry(id: s.id, app: s.app, first: s.first, last: s.last, lines: s.lines, bytes: s.bytes,
                                                parts: [part.name], startMissing: false, missingLines: 0, droppedParts: [])
                    seqs[s.id] = (s.minSeq, s.maxSeq)
                }
            }
        }
        var sessions: [SessionEntry] = order.compactMap { id in
            guard var e = merged[id] else { return nil }
            let s = seqs[id] ?? (0, 0)
            if s.min > 0 {
                e.startMissing = s.min > 1
                e.missingLines = max(0, (s.max - s.min + 1) - e.lines)
            }
            e.droppedParts = index.dropped.filter { $0.sessions.contains(id) }.map(\.name)
            return e
        }
        sessions.sort { $0.first < $1.first }
        index.sessions = sessions
        for e in sessions where !index.warnedSessions.contains(e.id) && (e.startMissing || e.missingLines > 0 || !e.droppedParts.isEmpty) {
            guard let last = Self.date(e.last), now.timeIntervalSince(last) < 86400 else { continue }
            index.warnedSessions.append(e.id)
            var what: [String] = []
            if e.startMissing { what.append("its start (lines before the first kept one)") }
            if e.missingLines > 0 { what.append("\(e.missingLines) lines in the middle") }
            if !e.droppedParts.isEmpty { what.append("dropped part\(e.droppedParts.count == 1 ? "" : "s") \(e.droppedParts.joined(separator: ", "))") }
            notes.append(Note(level: "warning", text: "log index: session \(e.id) from the last 24 h (\(e.first) to \(e.last)) is incomplete on the phone: \(what.joined(separator: "; ")) (LOG_SESSION_INCOMPLETE)"))
        }
        // Keep the index small: pins and dropped records older than 60 days go.
        let horizon = now.addingTimeInterval(-60 * 86400)
        index.pins.removeAll { (Self.date($0.pinnedAt) ?? now) < horizon }
        index.dropped.removeAll { (Self.date($0.at) ?? now) < horizon }
        let known = Set(sessions.map(\.id))
        index.warnedSessions.removeAll { !known.contains($0) }
        index.archiveBytes = index.archived.reduce(0) { $0 + $1.bytes }
        let firsts = all.compactMap { Self.date($0.first) }, lasts = all.compactMap { Self.date($0.last) }
        if let a = firsts.min(), let b = lasts.max() { index.daysHeld = (b.timeIntervalSince(a) / 86400 * 100).rounded() / 100 }
        index.updated = Self.iso(now)
        save(&notes)
        return notes
    }

    /// Writes the window of the log's own writes into the index (saved with it).
    mutating func setWriteWindow(start: Double, bytes: Int) {
        index.writeWindowStart = start
        index.writeWindowBytes = bytes
    }

    private func firstLineTime(_ url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        guard let head = try? h.read(upToCount: 4096) else { return nil }
        guard let nl = head.firstIndex(of: 0x0A) else { return nil }
        return LogScan.scan(Data(head[head.startIndex...nl]), name: "").first
    }

    private func save(_ notes: inout [Note]) {
        do {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try enc.encode(index).write(to: indexURL, options: .atomic)
        } catch {
            notes.append(Note(level: "error", text: "log index not written: \(error.localizedDescription) (LOG_INDEX_WRITE_FAILED)"))
        }
    }

    /// One line for the log at launch.
    var summary: String {
        let pinned = index.archived.filter { isProtected($0, now: Date()) }.count
        let active = index.pins.filter(isActive).count
        return String(format: "log index: %d sessions over %.1f days; archive %d parts, %.2f MB of %@ (%d pinned by %d active pin%@); raw parts %d, %.1f MB; %d dropped parts recorded",
                      index.sessions.count, index.daysHeld, index.archived.count, Double(index.archiveBytes) / 1e6, Self.sizeText(limits.capBytes),
                      pinned, active, active == 1 ? "" : "s", index.chain.count, Double(index.chain.reduce(0) { $0 + $1.rawBytes }) / 1e6, index.dropped.count)
            + (index.storageLowSince.map { "; no new compressed parts since \($0) (storage low)" } ?? "")
    }
}

// MARK: - The log's own disk writes

/// Keeps the log's own writes far under iOS's disk-write limit (a diskwrites_resource report at 1073.74 MB in 24 h on
/// iPhones; Apple "Reducing disk writes"). Above `limit` in a 24 h window, info lines are dropped (warnings and errors
/// still written) until the window ends. Normal use writes about 40 MB a day; the 60-lines-a-second limiter alone would
/// allow 1.5 GB.
struct LogWriteBudget {
    static let limit = 300_000_000
    static let window: Double = 86400
    let limit: Int
    private(set) var start: Double
    private(set) var bytes: Int
    private var noted = false

    init(start: Double, bytes: Int, limit: Int = LogWriteBudget.limit) {
        self.start = start
        self.bytes = bytes
        self.limit = limit
    }

    /// Whether an info line may be written now (seconds since 1970); a new window starts when the old one is over.
    /// `announce` is true once per window, when the first line is held back.
    mutating func allowsInfo(now: Double) -> (ok: Bool, announce: Bool) {
        if now - start >= Self.window || now < start {
            start = now
            bytes = 0
            noted = false
        }
        guard bytes >= limit else { return (true, false) }
        defer { noted = true }
        return (false, !noted)
    }

    mutating func wrote(_ n: Int) { bytes += n }
}
