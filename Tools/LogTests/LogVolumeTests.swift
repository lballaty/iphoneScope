//
// File: Tools/LogTests/LogVolumeTests.swift
// Description: Mac test of the always-on log's volume rules (feat/loglonger; field log 2026-12-29: two files of 2 MB held
//              only 43 minutes of a windy session): LogCoalescer (DigiScope/LogCoalescer.swift: a change is logged
//              only once held 1 s, brief changes counted on it, a summary per 10 s in which the state changed),
//              LogRotation (DigiScope/LogRotation.swift: app-log.jsonl → .1 → .2 on real files in a temporary
//              folder, nothing lost between parts, never over the cap) and PictureSummary (DigiScope/
//              ImageMotionMeter.swift: the once-a-second line keeps its exact text for the device tests, the 10 s
//              line comes once per 10 s). Compiled with those three files by run.sh. PASS/FAIL per case; exit 1 on
//              any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30
//

import Foundation

@main
struct LogVolumeTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    /// Ticks every 1/30 s from `from` to `to` (as the app's motion handler does) and collects what comes out.
    static func run(_ c: inout LogCoalescer, from: Double, to: Double,
                    changes: [(Double, String)] = []) -> (held: [LogCoalescer.Held], summaries: [LogCoalescer.Summary]) {
        var held: [LogCoalescer.Held] = [], summaries: [LogCoalescer.Summary] = []
        var pending = changes.sorted { $0.0 < $1.0 }
        var t = from
        while t <= to + 1e-9 {
            while let first = pending.first, first.0 <= t {
                c.change(to: first.1, detail: "at \(first.0)", now: first.0)
                pending.removeFirst()
            }
            let out = c.tick(now: t)
            if let h = out.held { held.append(h) }
            if let s = out.summary { summaries.append(s) }
            t += 1.0 / 30
        }
        return (held, summaries)
    }

    /// A small seeded generator, so the wind case sees the same numbers on every run.
    struct Seeded {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
    }

    static func main() {
        coalescer()
        rotation()
        pictureSummary()
        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }

    static func coalescer() {
        // 1. A brief change is not logged.
        var c = LogCoalescer(initial: "still")
        var out = run(&c, from: 0, to: 3, changes: [(0.2, "settling"), (0.7, "still")])
        check("coalescer: a 0.5 s change is not logged", out.held.isEmpty, "\(out.held)")

        // 2. A change that holds is logged after 1 s, not before, with the detail from when it began.
        c = LogCoalescer(initial: "still")
        c.change(to: "settling", detail: "decided by sensors", now: 0)
        check("coalescer: not logged before 1 s", c.tick(now: 0.95).held == nil)
        let h = c.tick(now: 1.0).held
        check("coalescer: logged at 1 s", h == LogCoalescer.Held(from: "still", to: "settling", detail: "decided by sensors", brief: 0),
              "\(String(describing: h))")
        check("coalescer: logged once", c.tick(now: 2).held == nil)
        check("coalescer: no suffix without brief changes", h.map { LogCoalescer.heldSuffix($0, hold: 1) } == "")

        // 3. Brief changes before a held one are counted on it; "from" is the last logged state.
        c = LogCoalescer(initial: "still")
        out = run(&c, from: 0, to: 3, changes: [(0.1, "settling"), (0.3, "still"), (0.5, "shaking"), (0.7, "settling")])
        check("coalescer: one line for four changes", out.held.count == 1, "\(out.held)")
        check("coalescer: still -> settling after 2 brief changes",
              out.held.first.map { $0.from == "still" && $0.to == "settling" && $0.brief == 2 && $0.detail == "at 0.7" } == true,
              "\(out.held)")
        check("coalescer: suffix names them", out.held.first.map { LogCoalescer.heldSuffix($0, hold: 1) } == "; held 1 s, after 2 brief changes",
              out.held.first.map { LogCoalescer.heldSuffix($0, hold: 1) } ?? "nil")

        // 4. Summary: one per 10 s in which the state changed, with the time shares; none in a quiet 10 s.
        c = LogCoalescer(initial: "still")
        out = run(&c, from: 0, to: 30, changes: [(2, "settling"), (7, "still")])
        check("coalescer: one summary for the 10 s with changes, none for quiet ones", out.summaries.count == 1, "\(out.summaries)")
        if let s = out.summaries.first {
            check("coalescer: summary counts 2 changes, 2 logged", s.changes == 2 && s.logged == 2, "\(s)")
            let share = Dictionary(uniqueKeysWithValues: s.shares.map { ($0.state, $0.share) })
            check("coalescer: time shares still 50 %, settling 50 %",
                  abs((share["still"] ?? 0) - 0.5) < 0.02 && abs((share["settling"] ?? 0) - 0.5) < 0.02, "\(s.shares)")
            let line = LogCoalescer.summaryLine("shake", s)
            check("coalescer: summary line", line.hasPrefix("shake 10 s: 2 changes (2 logged); still 50%, settling 50%; now still"), line)
        }
        var quiet = LogCoalescer(initial: "a", period: nil)
        out = run(&quiet, from: 0, to: 30, changes: [(1, "b"), (1.2, "a"), (5, "b")])
        check("coalescer: no summaries without a period", out.summaries.isEmpty && out.held.count == 1, "\(out)")

        // 5. Wind (the field log's pattern): about 3 changes a second for 10 minutes, random dwell times.
        var g = Seeded(state: 20261229)
        let states = ["still", "settling", "shaking"]
        var changes: [(Double, String)] = []
        var t = 0.0, current = "still"
        while t < 600 {
            t += -log(1 - g.next()) / 3   // exponential dwell, mean 1/3 s
            var next = states[Int(g.next() * 3) % 3]
            if next == current { next = states[(states.firstIndex(of: current)! + 1) % 3] }
            changes.append((t, next))
            current = next
        }
        c = LogCoalescer(initial: "still")
        // To 611 s, so the last period (600-610 s, which holds the last changes) is summarised too.
        out = run(&c, from: 0, to: 611, changes: changes)
        let lines = out.held.count + out.summaries.count
        check("coalescer wind: under 15 % of the change lines", Double(lines) < 0.15 * Double(changes.count),
              "\(lines) lines for \(changes.count) changes")
        let chained = zip(out.held, out.held.dropFirst()).allSatisfy { $0.to == $1.from } && out.held.allSatisfy { $0.from != $0.to }
        check("coalescer wind: each line starts where the last ended, never x -> x", chained)
        let counted = out.held.reduce(0) { $0 + $1.brief + 1 }
        check("coalescer wind: no change goes uncounted (logged + brief <= changes)", counted <= changes.count && counted > 0,
              "\(counted) of \(changes.count)")
        let summed = out.summaries.reduce(0) { $0 + $1.changes }
        check("coalescer wind: the summaries count every change", summed == changes.count, "\(summed) of \(changes.count)")
    }

    static func rotation() {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("logvolume-\(UUID().uuidString)")
        try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        func write(_ name: String, _ text: String) { try! Data(text.utf8).write(to: dir.appendingPathComponent(name)) }
        func read(_ name: String) -> String? { try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8) }

        check("rotation: names oldest first", LogRotation.namesOldestFirst() == ["app-log.2.jsonl", "app-log.1.jsonl", "app-log.jsonl"],
              "\(LogRotation.namesOldestFirst())")
        check("rotation: 3 files of 3 MB", LogRotation.fileCount == 3 && LogRotation.fileBytes == 3_000_000)
        // Fill-fast warning: a 3 MB part in 37 min (the 29 Dec rate) is said; one in 2 h is not.
        let fast = LogRotation.fillWarning(seconds: 37 * 60, bytes: 3_000_000)
        check("fill warning: 3 MB in 37 min is said", fast?.hasPrefix("log: filling fast: the last part took 3.0 MB in 37 min, so the 3 parts hold about 1.9 h") == true,
              fast ?? "nil")
        check("fill warning: 3 MB in 2 h is quiet", LogRotation.fillWarning(seconds: 7200, bytes: 3_000_000) == nil)
        check("fill warning: not a self-check line (device tests fail on those)", fast?.hasPrefix("log self-check") == false)
        write("app-log.jsonl", "A")
        try! LogRotation.rotate(dir: dir)
        check("rotation 1: current becomes .1", read("app-log.1.jsonl") == "A" && read("app-log.jsonl") == nil)
        write("app-log.jsonl", "B")
        try! LogRotation.rotate(dir: dir)
        check("rotation 2: .1 becomes .2", read("app-log.2.jsonl") == "A" && read("app-log.1.jsonl") == "B")
        write("app-log.jsonl", "C")
        try! LogRotation.rotate(dir: dir)
        check("rotation 3: the oldest is dropped", read("app-log.2.jsonl") == "B" && read("app-log.1.jsonl") == "C" && read("app-log.jsonl") == nil)
        try! fm.removeItem(at: dir.appendingPathComponent("app-log.1.jsonl"))
        write("app-log.jsonl", "D")
        try! LogRotation.rotate(dir: dir)
        check("rotation: a missing middle part is skipped", read("app-log.1.jsonl") == "D")

        // A writer as DiagnosticsLog.append: rotate when the next line would pass the cap; 40 kB through a 3000-byte cap.
        let w = fm.temporaryDirectory.appendingPathComponent("logvolume-writer-\(UUID().uuidString)")
        try! fm.createDirectory(at: w, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: w) }
        let cap = 3000
        var size = 0, seq = 0, biggest = 0
        let current = w.appendingPathComponent(LogRotation.fileName)
        fm.createFile(atPath: current.path, contents: nil)
        while seq < 400 {
            seq += 1
            let line = Data("{\"seq\":\(seq),\"ev\":\"line \(String(repeating: "x", count: seq % 40))\"}\n".utf8)
            if size + line.count > cap {
                try! LogRotation.rotate(dir: w)
                fm.createFile(atPath: current.path, contents: nil)
                size = 0
            }
            let h = try! FileHandle(forWritingTo: current)
            _ = try! h.seekToEnd()
            try! h.write(contentsOf: line)
            try! h.close()
            size += line.count
            biggest = max(biggest, size)
        }
        let files = (try? fm.contentsOfDirectory(atPath: w.path).sorted()) ?? []
        check("writer: three files kept", files == ["app-log.1.jsonl", "app-log.2.jsonl", "app-log.jsonl"], "\(files)")
        check("writer: never over the cap", biggest <= cap, "\(biggest)")
        let seqs = LogRotation.namesOldestFirst().flatMap { name -> [Int] in
            let text = (try? String(contentsOf: w.appendingPathComponent(name), encoding: .utf8)) ?? ""
            return text.split(separator: "\n").compactMap { line in
                line.range(of: #"(?<="seq":)\d+"#, options: .regularExpression).flatMap { Int(line[$0]) }
            }
        }
        let continuous = zip(seqs, seqs.dropFirst()).allSatisfy { $1 == $0 + 1 }
        check("writer: oldest first, nothing lost between parts, ends at the last line",
              continuous && seqs.last == 400 && seqs.count > 150, "\(seqs.first ?? -1)...\(seqs.last ?? -1), \(seqs.count) lines")
    }

    static func pictureSummary() {
        func sample(_ t: Double, speed: Float, tiles: Int = 12, jumped: Bool = false) -> PictureSteadiness.Sample {
            var s = PictureSteadiness.Sample(time: t, speed: speed, confirmedSpeed: speed, shimmer: 0.1, tiles: tiles, cost: 0.002)
            s.jumped = jumped
            return s
        }
        var second = PictureSummary()
        var ten = PictureSummary(period: 10)
        var secondLines: [String] = [], tenLines: [String] = []
        // 10 checks a second for 25 s (a line is due at the first check 1 s or 10 s after the period began, so the
        // checks' timing decides whether a line comes at 1.0 or 1.1 s: hence the ranges).
        for i in 0...250 {
            let t = Double(i) / 10
            let s = sample(t, speed: Float(i % 20), tiles: i % 7 == 0 ? 2 : 12, jumped: i % 50 == 13)
            second.add(s)
            ten.add(s)
            if let l = second.lineIfDue(now: t) { secondLines.append(l) }
            if let l = ten.lineIfDue(now: t) { tenLines.append(l) }
        }
        check("picture second: one line a second", (22...25).contains(secondLines.count), "\(secondLines.count)")
        let pattern = #"^picture second: \d+ checks \(\d+ measured, \d+ no detail, \d+ jumps, \d+ slow path\), speed median -?[\d.]+ max -?[\d.]+ photo px/s, shimmer median [\d.]+ px, fewest tiles \d+, [\d.]+ ms per check \(CPU [\d.]+ ms\)$"#
        check("picture second: the device tests' text unchanged", secondLines.allSatisfy { $0.range(of: pattern, options: .regularExpression) != nil },
              secondLines.first ?? "none")
        check("picture 10 s: one line per 10 s", tenLines.count == 2, "\(tenLines.count)")
        check("picture 10 s: min, median, p90, max and the jumps",
              tenLines.first.map { $0.hasPrefix("picture 10 s: ") && $0.contains("speed min 0.0 median") && $0.contains(" p90 ")
                  && $0.contains("max 19.0") && $0.contains(" jumps,") } == true, tenLines.first ?? "none")
        check("picture 10 s: not taken for the once-a-second line", !tenLines.contains { $0.hasPrefix("picture second:") })
    }
}
