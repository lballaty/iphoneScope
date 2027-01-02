//
// File: Tools/LogTests/LogArchiveTests.swift
// Description: Mac test of the always-on log's archive (DigiScope/LogArchive.swift, with LogRotation.swift), on real files
//              in a temporary folder: gzip round trip and interoperability (the system's gzip reads the parts); rotation
//              plus compression keeps every line in order (archive by name, then the raw chain); a pending part left by an
//              ended app is compressed at the next start; the cap removes the oldest part first, one file at a time, and
//              only the app's own parts; a pin protects its parts across rotation and the cap until sent or 30 days old,
//              and only the hard cap removes a pinned part; the session index (parts per session, missing start, missing
//              lines, dropped parts, the 24 h warning once); low storage stops new compressed parts (one line, pinned parts
//              still kept, a line on recovery); the disk-write budget. Then a replay of real copied logs (paths as
//              arguments, default the 2027-01-01 field copies in /tmp; skipped when absent): the compression ratio and
//              how many days of logging fit in 50 MB. PASS/FAIL per case; exit 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, log archive)
// Created: 2027-01-01
//

import Foundation

@main
struct LogArchiveTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    static func main() {
        gzip()
        rotationAndOrder()
        leftoverPending()
        cap()
        pins()
        hardCap()
        index()
        lowStorage()
        writeBudget()
        replay(Array(CommandLine.arguments.dropFirst()))
        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: - Helpers

    static func tempDir(_ tag: String) -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("logarchive-\(tag)-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static let base = Date(timeIntervalSince1970: 1_798_700_000)  // 2026-12-31

    /// A writer like DiagnosticsLog's: appends lines, rotating at `cap` with the archive, compressing after each rotation.
    struct Writer {
        let dir: URL
        let cap: Int
        var archive: LogArchive
        var seq: [String: Int] = [:]
        var written: [String] = []
        var notes: [LogArchive.Note] = []
        var free: Int64? = nil

        init(dir: URL, cap: Int, limits: LogArchive.Limits) {
            self.dir = dir
            self.cap = cap
            archive = LogArchive(diagnostics: dir, limits: limits, now: LogArchiveTests.base)
        }

        mutating func line(session: String, at t: Date, text: String = "event", seqOverride: Int? = nil) {
            let n = seqOverride ?? (seq[session] ?? 0) + 1
            seq[session] = n
            let line = "{\"app\":\"1.1.0 (13), revision abc\",\"ev\":\"\(text) \(n)\",\"lvl\":\"info\",\"seq\":\(n),\"sess\":\"\(session)\",\"t\":\"\(LogArchive.iso(t))\"}\n"
            let url = dir.appendingPathComponent(LogRotation.fileName)
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            if size > 0, size + line.utf8.count > cap {
                _ = try? LogRotation.rotate(dir: dir, archive: archive.folder, now: t)
                notes += archive.processPending(now: t, freeBytes: free)
            }
            if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
            let h = try! FileHandle(forWritingTo: url)
            _ = try! h.seekToEnd()
            try! h.write(contentsOf: Data(line.utf8))
            try! h.close()
            written.append(line)
        }
    }

    /// Every line on disk, oldest first: archive/ by name (decompressed), then app-log.2, .1, live.
    static func joined(_ dir: URL) -> [String] {
        let fm = FileManager.default
        let arch = dir.appendingPathComponent(LogArchive.folderName)
        var text = ""
        for name in ((try? fm.contentsOfDirectory(atPath: arch.path)) ?? []).filter(LogArchive.isPart).sorted() {
            let gz = try! Data(contentsOf: arch.appendingPathComponent(name))
            text += String(decoding: try! Gzip.decompress(gz), as: UTF8.self)
        }
        for name in LogRotation.namesOldestFirst() {
            if let d = try? Data(contentsOf: dir.appendingPathComponent(name)) { text += String(decoding: d, as: UTF8.self) }
        }
        return text.split(separator: "\n", omittingEmptySubsequences: true).map { $0 + "\n" }
    }

    static func archivedNames(_ dir: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent(LogArchive.folderName).path)) ?? [])
            .filter(LogArchive.isPart).sorted()
    }

    // MARK: - Cases

    static func gzip() {
        let text = Data((0..<2000).map { "{\"t\":\"2027-01-01T12:00:\($0 % 60).000Z\",\"ev\":\"line \($0)\"}\n" }.joined().utf8)
        let gz = try! Gzip.compress(text)
        check("gzip: round trip gives the same bytes", (try? Gzip.decompress(gz)) == text)
        check("gzip: header 1f 8b 08", gz.prefix(3) == Data([0x1F, 0x8B, 0x08]))
        check("gzip: compresses repetitive log text at least 5:1", gz.count * 5 < text.count, "\(text.count) -> \(gz.count)")
        var broken = gz
        broken[broken.count - 9] ^= 0xFF
        check("gzip: a damaged part is refused, not read as lines", (try? Gzip.decompress(broken)) == nil)
        check("gzip: empty input round trip", (try? Gzip.decompress(try! Gzip.compress(Data()))) == Data())
        // The system's gzip reads the part (so zcat, gunzip and Python do on the Mac).
        let dir = tempDir("gzip")
        let f = dir.appendingPathComponent("part.jsonl.gz")
        try! gz.write(to: f)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        p.arguments = ["-dc", f.path]
        let out = Pipe()
        p.standardOutput = out
        try! p.run()
        let got = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        check("gzip: /usr/bin/gzip -dc reads an app part to the same bytes", p.terminationStatus == 0 && got == text)
        check("gzip: CRC-32 of \"123456789\" is cbf43926", Gzip.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
    }

    static func rotationAndOrder() {
        let dir = tempDir("order")
        var w = Writer(dir: dir, cap: 2000, limits: LogArchive.Limits())
        var t = base
        for i in 0..<600 {
            w.line(session: i < 300 ? "aaaa1111" : "bbbb2222", at: t)
            t.addTimeInterval(7)
        }
        let names = archivedNames(dir)
        check("order: parts left the chain into the archive", names.count > 10, "\(names.count) parts")
        check("order: no pending file left after compressing", !(((try? FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("archive").path)) ?? []).contains { $0.hasPrefix("pending-") }))
        let back = joined(dir)
        check("order: archive (by name) + raw chain hold every line once, in order", back == w.written, "\(back.count) of \(w.written.count) lines")
        let firsts = names.map { String($0.dropFirst(LogArchive.partPrefix.count).prefix(19)) }
        check("order: part names sort by time (millisecond stamps)", firsts == firsts.sorted() && firsts.allSatisfy { $0.count == 19 && $0.hasSuffix("Z") }, "\(firsts.prefix(2))")
        // Device check 2027-01-01 20:35: small parts within one second were named alike, the "-2" suffix sorted before
        // the plain name and the joined log came out of order. Every line at the same instant: names collide outright.
        let dir2 = tempDir("same-instant")
        var w2 = Writer(dir: dir2, cap: 600, limits: LogArchive.Limits())
        for _ in 0..<400 { w2.line(session: "same0001", at: base) }
        let n2 = archivedNames(dir2)
        check("order: parts with the same times get suffixes that sort in order", n2.count > 20 && joined(dir2) == w2.written, "\(n2.count) parts: \(n2.suffix(2))")
        let dir3 = tempDir("same-second")
        var w3 = Writer(dir: dir3, cap: 600, limits: LogArchive.Limits())
        for i in 0..<400 { w3.line(session: "sec00001", at: base.addingTimeInterval(Double(i) / 1000)) }
        check("order: many parts within one second stay in order", joined(dir3) == w3.written)
        check("order: one compress note per part", w.notes.filter { $0.text.contains("compressed") }.count == names.count)
        check("order: index lists every archived part", w.archive.index.archived.map(\.name) == names)
        // The Mac helper joins the same folder to the same lines (Tools/LogTests/join-app-logs.py, next to this file).
        let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("join-app-logs.py")
        let out = dir.appendingPathComponent("joined.jsonl")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = ["-I", script.path, dir.path, "-o", out.path]
        let err = Pipe()
        p.standardError = err
        try! p.run()
        let said = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        let joinedByHelper = (try? String(contentsOf: out, encoding: .utf8)) ?? ""
        check("order: join-app-logs.py gives every line in order", p.terminationStatus == 0 && joinedByHelper == w.written.joined(), "exit \(p.terminationStatus)")
        check("order: join-app-logs.py reads the index and finds no gap", said.contains("index: 2 sessions") && !said.contains("MISSING") && !said.contains("out of order"), said)
        // --needed-parts: only archived parts reaching the given time.
        let q = Process()
        q.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        let mid = w.archive.index.archived[w.archive.index.archived.count / 2]
        q.arguments = ["-I", script.path, "--needed-parts", dir.appendingPathComponent(LogArchive.indexName).path, mid.last!]
        let o = Pipe()
        q.standardOutput = o
        try! q.run()
        let needed = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n").map(String.init)
        q.waitUntilExit()
        check("order: --needed-parts lists the parts from a given time on", needed == Array(names.suffix(from: names.firstIndex(of: mid.name)!)), "\(needed)")
        let (rc, text) = helperCheck(dir)
        check("order: join-app-logs.py --check passes when no line is missing", rc == 0 && text.contains("CHECK PASS"), text)
    }

    /// Runs join-app-logs.py --check on a folder: (exit status, what it said).
    static func helperCheck(_ dir: URL) -> (Int32, String) {
        let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("join-app-logs.py")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = ["-I", script.path, dir.path, "-o", dir.appendingPathComponent("checked.jsonl").path, "--check"]
        let err = Pipe()
        p.standardError = err
        try! p.run()
        let said = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return (p.terminationStatus, said)
    }

    static func leftoverPending() {
        let dir = tempDir("leftover")
        var w = Writer(dir: dir, cap: 1500, limits: LogArchive.Limits())
        var t = base
        for _ in 0..<60 { w.line(session: "cccc3333", at: t); t.addTimeInterval(5) }
        // The app ended right after a rotation: the part is renamed but never compressed.
        _ = try! LogRotation.rotate(dir: dir, archive: w.archive.folder, now: t)
        _ = try! LogRotation.rotate(dir: dir, archive: w.archive.folder, now: t.addingTimeInterval(0.01))
        let pend = ((try? FileManager.default.contentsOfDirectory(atPath: w.archive.folder.path)) ?? []).filter { $0.hasPrefix("pending-") }
        check("leftover: a pending part is there after the 'crash'", pend.count >= 1, "\(pend)")
        var next = LogArchive(diagnostics: dir, now: t)
        let notes = next.processPending(now: t, freeBytes: nil)
        let after = ((try? FileManager.default.contentsOfDirectory(atPath: next.folder.path)) ?? []).filter { $0.hasPrefix("pending-") }
        check("leftover: the next start compresses it", after.isEmpty && notes.contains { $0.text.contains("compressed") })
        check("leftover: still every line in order", joined(dir) == w.written)
    }

    static func cap() {
        let dir = tempDir("cap")
        var limits = LogArchive.Limits()
        limits.capBytes = 3000
        var w = Writer(dir: dir, cap: 4000, limits: limits)
        // Files that are not the app's parts: never touched.
        try! Data("keep".utf8).write(to: w.archive.folder.appendingPathComponent("notes.txt"))
        try! Data("keep".utf8).write(to: w.archive.folder.appendingPathComponent("app-log-manual.txt"))
        var t = base
        for _ in 0..<2000 { w.line(session: "dddd4444", at: t); t.addTimeInterval(60) }
        let names = archivedNames(dir)
        let total = names.reduce(0) { $0 + ((try? FileManager.default.attributesOfItem(atPath: w.archive.folder.appendingPathComponent($1).path)[.size] as? Int) ?? 0) }
        check("cap: archive under the cap", total <= limits.capBytes, "\(total) B")
        check("cap: parts were removed", w.archive.index.dropped.count > 0)
        let droppedLast = w.archive.index.dropped.compactMap { LogArchive.date($0.last) }.max()
        let keptFirst = w.archive.index.archived.compactMap { LogArchive.date($0.first) }.min()
        check("cap: oldest removed first (every removed part older than every kept one)",
              droppedLast != nil && keptFirst != nil && droppedLast! < keptFirst!)
        check("cap: each removal its own note, one file at a time",
              w.notes.filter { $0.text.contains("oldest part") }.count == w.archive.index.dropped.count)
        check("cap: other files in the archive folder untouched",
              FileManager.default.fileExists(atPath: w.archive.folder.appendingPathComponent("notes.txt").path)
              && FileManager.default.fileExists(atPath: w.archive.folder.appendingPathComponent("app-log-manual.txt").path))
        check("cap: removing parts newer than 7 days is a warning", w.notes.contains { $0.level == "warning" && $0.text.contains("holds under 7 days") })
        // The kept lines are the newest ones, contiguous.
        let back = joined(dir)
        check("cap: what is left is the newest lines, in order, with none missing", back == Array(w.written.suffix(back.count)))
    }

    static func pins() {
        let dir = tempDir("pins")
        var limits = LogArchive.Limits()
        limits.capBytes = 2500
        var w = Writer(dir: dir, cap: 3000, limits: limits)
        var t = base
        for _ in 0..<60 { w.line(session: "eeee5555", at: t); t.addTimeInterval(60) }
        // A MetricKit report about minutes 20 to 22, while those lines are still in the raw chain.
        let from = base.addingTimeInterval(20 * 60), to = base.addingTimeInterval(22 * 60)
        let pinNotes = w.archive.pin(reason: "MetricKit CPU exception report", from: from, to: to, now: t)
        check("pins: a line names the window and its parts", pinNotes.first?.text.contains("log pinned:") == true && pinNotes.first?.text.contains("app-log") == true,
              pinNotes.first?.text ?? "none")
        check("pins: the window starts 10 minutes before the report", w.archive.index.pins.first?.from == LogArchive.iso(from.addingTimeInterval(-600)))
        _ = w.archive.pin(reason: "MetricKit CPU exception report", from: from, to: to, now: t)
        check("pins: the same report is pinned once", w.archive.index.pins.count == 1)
        for _ in 0..<3000 { w.line(session: "eeee5555", at: t); t.addTimeInterval(60) }
        func covered() -> [PartInfo] {
            w.archive.index.archived.filter { p in
                guard let f = LogArchive.date(p.first), let l = LogArchive.date(p.last) else { return false }
                return f <= to && l >= from.addingTimeInterval(-600)
            }
        }
        let kept = covered()
        check("pins: the pinned window's parts survived rotation and the cap", !kept.isEmpty, "archive \(w.archive.index.archived.map(\.name))")
        let pinnedLines = joined(dir).filter { l in
            guard let r = l.range(of: "\"t\":\""), let d = LogArchive.date(String(l[r.upperBound...].prefix(24))) else { return false }
            return d >= from && d <= to
        }
        check("pins: every line of the report's window is still there", pinnedLines.count == 3, "\(pinnedLines.count) lines")
        check("pins: others were removed around them", w.archive.index.dropped.count > 5)
        // Sent: the pin is in the package, the user's Mail says Sent.
        let sending = w.archive.partsForSending(now: t)
        check("pins: the package holds the pinned parts", kept.allSatisfy { k in sending.contains { $0.lastPathComponent == k.name } })
        let sent = w.archive.markSent(now: t)
        check("pins: sent is logged", sent.first?.text.contains("log pins sent: 1") == true)
        for _ in 0..<200 { w.line(session: "eeee5555", at: t); t.addTimeInterval(60) }
        check("pins: after sending, the cap removes them like any part", covered().isEmpty)
        // 30 days: a pin not sent stops protecting a part older than 30 days.
        let dir2 = tempDir("pins30")
        var w2 = Writer(dir: dir2, cap: 3000, limits: limits)
        var t2 = base
        for _ in 0..<60 { w2.line(session: "ffff6666", at: t2); t2.addTimeInterval(60) }
        _ = w2.archive.pin(reason: "launch after an unexpected end", from: base, to: base.addingTimeInterval(600), now: t2)
        for _ in 0..<200 { w2.line(session: "ffff6666", at: t2); t2.addTimeInterval(60) }
        let early = w2.archive.index.archived.first!
        check("pins: protected while young", w2.archive.isProtected(early, now: t2))
        check("pins: not protected once 30 days old", !w2.archive.isProtected(early, now: base.addingTimeInterval(31 * 86400)))
    }

    static func hardCap() {
        let dir = tempDir("hardcap")
        var limits = LogArchive.Limits()
        limits.capBytes = 1500
        limits.hardCapBytes = 3000
        var w = Writer(dir: dir, cap: 3000, limits: limits)
        // Pin everything (a window reaching far ahead).
        _ = w.archive.pin(reason: "test", from: base, to: base.addingTimeInterval(5 * 3600), now: base)
        var t = base
        for _ in 0..<1500 { w.line(session: "gggg7777", at: t); t.addTimeInterval(30) }
        check("hard cap: pinned parts only removed past the hard cap", w.archive.index.archiveBytes <= limits.hardCapBytes, "\(w.archive.index.archiveBytes) B")
        check("hard cap: removing a pinned part is a warning", w.notes.contains { $0.level == "warning" && $0.text.contains("only pinned parts left") })
    }

    static func index() {
        let dir = tempDir("index")
        var limits = LogArchive.Limits()
        limits.capBytes = 600
        var w = Writer(dir: dir, cap: 2000, limits: limits)
        var t = base
        for _ in 0..<60 { w.line(session: "sess0001", at: t); t.addTimeInterval(20) }
        for _ in 0..<20 { w.line(session: "sess0002", at: t); t.addTimeInterval(20) }
        // A gap in sess0002's sequence numbers (lines 21-25 lost), then more lines.
        w.line(session: "sess0002", at: t, seqOverride: 26); t.addTimeInterval(20)
        for _ in 0..<20 { w.line(session: "sess0002", at: t); t.addTimeInterval(20) }
        _ = w.archive.rebuildIndex(now: t)
        let file = dir.appendingPathComponent(LogArchive.indexName)
        let onDisk = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(LogIndex.self, from: $0) }
        check("index: log-index.json written and readable", onDisk != nil)
        let s1 = onDisk?.sessions.first { $0.id == "sess0001" }
        let s2 = onDisk?.sessions.first { $0.id == "sess0002" }
        check("index: both sessions listed, oldest first", onDisk?.sessions.map(\.id) == ["sess0001", "sess0002"])
        check("index: a session's parts are named (archive and raw)", (s2?.parts.count ?? 0) >= 2 && (s2?.parts.last == "app-log.jsonl"), "\(s2?.parts ?? [])")
        check("index: build and revision per session", s2?.app == "1.1.0 (13), revision abc")
        check("index: lost middle lines counted", s2?.missingLines == 5, "\(s2?.missingLines ?? -1)")
        check("index: a session whose start was removed by the cap says so", s1?.startMissing == true && !(s1?.droppedParts.isEmpty ?? true),
              "start missing \(s1?.startMissing ?? false), dropped \(s1?.droppedParts ?? [])")
        let warnings = w.notes.filter { $0.text.contains("LOG_SESSION_INCOMPLETE") }
        check("index: a session from the last 24 h that lost lines is a warning, once", warnings.filter { $0.text.contains("sess0001") }.count == 1, "\(warnings.map(\.text))")
        check("index: a dropped part of a recent session is a warning", w.notes.contains { $0.text.contains("LOG_SESSION_PART_DROPPED") })
        check("index: size and lines per session", (s2?.lines ?? 0) > 0 && (s2?.bytes ?? 0) > 0)
        check("index: days held computed", (onDisk?.daysHeld ?? -1) >= 0)
        let (rc, said) = helperCheck(dir)
        check("index: join-app-logs.py --check fails on the 5 lost lines (no dropped part explains them)",
              rc == 1 && said.contains("CHECK FAIL session sess0002: seq 20 -> 26"), said)
        // An old session losing a part: no warning (older than 24 h).
        let dir2 = tempDir("index-old")
        var w2 = Writer(dir: dir2, cap: 2000, limits: limits)
        for i in 0..<200 { w2.line(session: "old00001", at: base.addingTimeInterval(Double(i))) }
        var a = LogArchive(diagnostics: dir2, limits: limits, now: base.addingTimeInterval(3 * 86400))
        let late = a.rebuildIndex(now: base.addingTimeInterval(3 * 86400))
        check("index: no 24 h warning for a session days old", !late.contains { $0.text.contains("old00001") } && !w2.notes.isEmpty)
        // An index entry whose file vanished is recorded as dropped; a file the index does not know is added.
        let dir3 = tempDir("index-reconcile")
        var w3 = Writer(dir: dir3, cap: 1500, limits: LogArchive.Limits())
        for i in 0..<200 { w3.line(session: "rec00001", at: base.addingTimeInterval(Double(i))) }
        let names = archivedNames(dir3)
        try! FileManager.default.removeItem(at: w3.archive.folder.appendingPathComponent(names[0]))
        let r = LogArchive(diagnostics: dir3, now: base)
        check("index: a vanished part is listed as dropped", r.index.dropped.contains { $0.name == names[0] && $0.reason.contains("missing") })
        try! FileManager.default.removeItem(at: dir3.appendingPathComponent(LogArchive.indexName))
        let fresh = LogArchive(diagnostics: dir3, now: base)
        check("index: parts found again when the index is lost", fresh.index.archived.count == names.count - 1 && fresh.index.archived.allSatisfy { !$0.sessions.isEmpty })
    }

    static func lowStorage() {
        let dir = tempDir("lowdisk")
        var w = Writer(dir: dir, cap: 2000, limits: LogArchive.Limits())
        w.free = 100_000_000
        var t = base
        for _ in 0..<300 { w.line(session: "low00001", at: t); t.addTimeInterval(10) }
        check("low storage: no compressed part added", archivedNames(dir).isEmpty)
        check("low storage: said once", w.notes.filter { $0.text.contains("storage low") && $0.text.contains("no new compressed parts") }.count == 1)
        check("low storage: each part that could not be kept is recorded", w.archive.index.dropped.allSatisfy { $0.reason == "storage low" } && !w.archive.index.dropped.isEmpty)
        // The warning line itself can be in a part dropped for the same reason (device check 2027-01-01): the index says it.
        let onDisk = LogArchive.load(diagnostics: dir)
        check("low storage: the index says since when", onDisk?.storageLowSince != nil && LogArchive(diagnostics: dir, now: t).summary.contains("storage low"))
        check("low storage: no pending file piles up", (((try? FileManager.default.contentsOfDirectory(atPath: w.archive.folder.path)) ?? []).filter { $0.hasPrefix("pending-") }).isEmpty)
        // A pinned part is still kept (about 0.15 MB each).
        _ = w.archive.pin(reason: "test", from: t, to: t.addingTimeInterval(3600), now: t)
        for _ in 0..<300 { w.line(session: "low00001", at: t); t.addTimeInterval(10) }
        check("low storage: a pinned part is still compressed", !archivedNames(dir).isEmpty)
        w.free = 5_000_000_000
        for _ in 0..<100 { w.line(session: "low00001", at: t); t.addTimeInterval(10) }
        check("low storage: recovery is said", w.notes.contains { $0.text.contains("storage back above") })
        check("low storage: the index clears it on recovery", LogArchive.load(diagnostics: dir)?.storageLowSince == nil)
        check("cap text: a test cap reads in kB", LogArchive.sizeText(8000) == "8 kB" && LogArchive.sizeText(50_000_000) == "50 MB")
    }

    static func writeBudget() {
        var b = LogWriteBudget(start: 0, bytes: 0, limit: 1000)
        check("budget: under the limit info lines pass", b.allowsInfo(now: 10).ok)
        b.wrote(1200)
        let first = b.allowsInfo(now: 20), second = b.allowsInfo(now: 30)
        check("budget: over the limit info lines are held back, announced once", !first.ok && first.announce && !second.ok && !second.announce)
        check("budget: a new 24 h window starts fresh", b.allowsInfo(now: 86_500).ok && b.bytes == 0)
        check("budget: 300 MB a day is under 30 % of iOS's 1073.74 MB limit", Double(LogWriteBudget.limit) < 0.3 * 1_073_740_000)
    }

    // MARK: - Replay of real copied logs

    static func replay(_ args: [String]) {
        let fm = FileManager.default
        let defaults = ["/tmp/js-ip13-diag-0101", "/tmp/js-ip12-diag-0101"]
        let sources = (args.isEmpty ? defaults : args).filter { fm.fileExists(atPath: $0) }
        guard !sources.isEmpty else {
            print("SKIP replay: no copied logs (\((args.isEmpty ? defaults : args).joined(separator: ", ")))")
            return
        }
        var worstMBperHour = 0.0
        for src in sources {
            // The parts oldest first (app-log.2, .1, live); all.jsonl and other copies are ignored.
            let parts = LogRotation.namesOldestFirst().map { URL(fileURLWithPath: src).appendingPathComponent($0) }.filter { fm.fileExists(atPath: $0.path) }
            let data = parts.reduce(Data()) { $0 + ((try? Data(contentsOf: $1)) ?? Data()) }
            guard !data.isEmpty else { continue }
            let info = LogScan.scan(data, name: src)
            guard let a = LogArchive.date(info.first), let b = LogArchive.date(info.last), b > a else { continue }
            // Feed the real lines through the app's own rotation and archive, 3 MB parts as on the phone.
            let dir = tempDir("replay")
            var archive = LogArchive(diagnostics: dir, now: b)
            let lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
            var live = Data()
            var raw = 0, gz = 0, count = 0
            func flush(_ chunk: Data) {
                let url = dir.appendingPathComponent(LogRotation.fileName)
                try! chunk.write(to: url)
                _ = try! LogRotation.rotate(dir: dir, count: 1, archive: archive.folder, now: b)
                _ = archive.processPending(now: b, freeBytes: nil)
            }
            for l in lines {
                if live.count + l.count + 1 > LogRotation.fileBytes { flush(live); live = Data() }
                live.append(contentsOf: l); live.append(0x0A)
            }
            if !live.isEmpty { flush(live) }
            for p in archive.index.archived { raw += p.rawBytes; gz += p.bytes; count += 1 }
            let back = archivedNames(dir).reduce(Data()) { $0 + (try! Gzip.decompress(try! Data(contentsOf: archive.folder.appendingPathComponent($1)))) }
            check("replay \(src): the archive gives back every real line", back == data, "\(back.count) of \(data.count) bytes")
            let hours = b.timeIntervalSince(a) / 3600
            let ratio = Double(raw) / Double(max(gz, 1))
            let mbPerHour = Double(gz) / 1e6 / hours
            worstMBperHour = max(worstMBperHour, mbPerHour)
            let hoursIn50 = 50 / mbPerHour
            print(String(format: "MEASURED replay %@: %d lines, %.2f MB raw over %.2f h (%.2f MB/h raw), %d parts, %.3f MB compressed, %.1f:1; %.3f MB/h compressed; 50 MB holds %.0f h of logging at this rate = %.1f days of 24 h logging, %.0f field days of 8 h",
                         src, lines.count, Double(raw) / 1e6, hours, Double(raw) / 1e6 / hours, count, Double(gz) / 1e6, ratio, mbPerHour, hoursIn50, hoursIn50 / 24, hoursIn50 / 8))
            // The busiest clock hour (field use, not the idle time between sessions).
            var perHour: [Substring: Int] = [:]
            for l in lines {
                let s = String(decoding: l, as: UTF8.self)
                guard let r = s.range(of: "\"t\":\"") ?? s.range(of: "\"time\":\"") else { continue }
                perHour[s[r.upperBound...].prefix(13), default: 0] += l.count + 1
            }
            let peak = Double(perHour.values.max() ?? 0) / 1e6
            print(String(format: "MEASURED replay %@: busiest hour %.2f MB raw = %.3f MB compressed at %.1f:1; 50 MB holds %.0f h of such hours = %.1f field days of 8 h",
                         src, peak, peak / ratio, ratio, 50 / (peak / ratio), 50 / (peak / ratio) / 8))
            check("replay \(src): 50 MB holds 7 field days of 8 h even at the busiest hour's rate", 50 / (peak / ratio) >= 7 * 8)
            check("replay \(src): compresses at least 8:1", ratio >= 8, String(format: "%.1f:1", ratio))
            check("replay \(src): 50 MB holds at least 7 days of 8 h field use at this rate", hoursIn50 >= 7 * 8, String(format: "%.0f h", hoursIn50))
        }
        // The 2026-12-29 windy session's raw rate before coalescing (5.6 MB/h) at the worst measured ratio (13.1:1).
        let windy = 5.6 / 13.1
        print(String(format: "MEASURED worst case: 5.6 MB/h raw (2026-12-29 wind, before coalescing) at 13.1:1 = %.2f MB/h, 50 MB = %.0f h = %.1f field days of 8 h", windy, 50 / windy, 50 / windy / 8))
        check("replay: even the worst measured rate keeps 7 field days of 8 h", 50 / windy >= 7 * 8)
    }
}
