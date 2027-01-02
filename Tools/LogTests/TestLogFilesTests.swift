//
// File: Tools/LogTests/TestLogFilesTests.swift
// Description: Mac test of the test-log rotation and the capture-copy cap (DigiScope/TestLogFiles.swift, compiled with
//              this file by run.sh; the cap and the hand-back clear: lead 2026-12-12 00:19), on
//              real files in a temporary folder. Reproduces defect 2026-12-12 00:12 (an 8 MB log.jsonl that could no
//              longer be copied off the phone): the first line of a launch rotates it, only the newest 2 MB is kept as
//              log.1.jsonl (whole lines), a running launch rotates at 3 MB, a small file is left alone, and the file
//              never passes the 4 MB alarm. PASS/FAIL per case; exit status 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-12
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): the capture-copy cap and hand-back keep the third always-on log part (app-log.2.jsonl)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 regression fixes): the run's pair-group file survives the cap and the hand-back
//

import Foundation

@main
struct TestLogFilesTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    static func size(_ url: URL) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? -1
    }

    /// n lines of about 200 bytes, numbered.
    static func lines(_ n: Int, from first: Int = 0) -> Data {
        var s = ""
        for i in first..<(first + n) {
            s += "{\"time\":\"2026-12-11T15:28:00Z\",\"n\":\(i),\"event\":\"\(String(repeating: "x", count: 160))\"}\n"
        }
        return Data(s.utf8)
    }

    static func main() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("testlog-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let log = dir.appendingPathComponent(TestLogFiles.fileName)
        let old = dir.appendingPathComponent(TestLogFiles.previousName)

        // The night's case: an 8 MB file from earlier runs, then a test launch writes its first line.
        try! lines(40_000).write(to: log)
        check("setup: about 8 MB", size(log) > 7_500_000, "\(size(log))")
        let first = try! TestLogFiles.append(Data("{\"event\":\"launch\"}".utf8), in: dir, cap: TestLogFiles.launchCap)
        check("launch: rotated", first.rotated != nil)
        check("launch: new file holds only the new line", size(log) == 19, "\(size(log))")
        check("launch: log.1.jsonl at most 2 MB", size(old) <= TestLogFiles.keepBytes && size(old) > 1_900_000, "\(size(old))")
        let kept = String(decoding: try! Data(contentsOf: old), as: UTF8.self).split(separator: "\n")
        check("launch: kept whole lines only", kept.allSatisfy { $0.hasPrefix("{\"time\"") && $0.hasSuffix("\"}") })
        check("launch: kept the newest lines", kept.last?.contains("\"n\":39999") == true, String(kept.last?.prefix(60) ?? ""))
        check("launch: rotation text", first.rotated?.hasPrefix("test log rotated (8.") == true, first.rotated ?? "nil")

        // A small file at launch is left alone.
        let small = try! TestLogFiles.append(Data("{\"event\":\"second\"}".utf8), in: dir, cap: TestLogFiles.launchCap)
        check("small file: not rotated", small.rotated == nil && size(log) == 19 + 19, "\(size(log))")

        // A running launch rotates at 3 MB and never passes the 4 MB alarm.
        var rotations = 0
        var biggest = 0
        let chunk = lines(1)
        for _ in 0..<25_000 {  // about 5 MB written line by line
            let o = try! TestLogFiles.append(chunk.dropLast(), in: dir, cap: TestLogFiles.runCap)
            if o.rotated != nil { rotations += 1 }
            biggest = max(biggest, o.size)
            if o.tooBig { break }
        }
        check("running: rotated once over 5 MB written", rotations == 1, "\(rotations)")
        check("running: never over 3 MB", biggest <= TestLogFiles.runCap, "\(biggest)")
        check("running: never over the alarm", biggest <= TestLogFiles.alarmBytes)
        check("running: one old file only", (try? FileManager.default.contentsOfDirectory(atPath: dir.path).sorted())
              == [TestLogFiles.previousName, TestLogFiles.fileName].sorted())

        // Capture copies (photo bytes, video copies): capped at 50 MB, oldest first; logs never touched.
        let caps = FileManager.default.temporaryDirectory.appendingPathComponent("captures-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: caps.appendingPathComponent("MetricKit"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: caps) }
        let twoMB = Data(count: 2_000_000)
        for i in 0..<30 {  // 60 MB of photo copies, one a minute apart
            let f = caps.appendingPathComponent("\(1000 + i)-camera.heic")
            try! twoMB.write(to: f)
            try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000 + Double(i) * 60)],
                                                   ofItemAtPath: f.path)
        }
        for name in ["log.jsonl", "log.1.jsonl", "app-log.jsonl", "app-log.1.jsonl", "app-log.2.jsonl", "last-sent.zip", "MetricKit/diag.json"] {
            try! twoMB.write(to: caps.appendingPathComponent(name))
        }
        // The run's pair group, copied in at install so it is the oldest file (build 13 regression 2026-12-31: the cap
        // removed it first, the UI tests' launches then had no group and the remote refused the camera on every step).
        let group = caps.appendingPathComponent(TestLogFiles.pairGroupFileName)
        try! Data("fcbfcc0123456789\n".utf8).write(to: group)
        try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 999_000)], ofItemAtPath: group.path)
        check("pair group: the file is named as PairingStore reads it", TestLogFiles.pairGroupFileName == "test-pair-group.txt")
        check("pair group: not a capture copy", !TestLogFiles.isCaptureCopy(TestLogFiles.pairGroupFileName))
        check("log index (log archive, 2027-01-01): not a capture copy", !TestLogFiles.isCaptureCopy("log-index.json"))
        let capped = TestLogFiles.capCaptureCopies(in: caps)
        check("pair group: kept by the 50 MB cap although oldest", FileManager.default.fileExists(atPath: group.path))
        let left = TestLogFiles.captureCopies(in: caps)
        check("captures: capped at 50 MB", left.reduce(0) { $0 + $1.size } <= TestLogFiles.captureCap, "\(left.count) left")
        check("captures: the 5 oldest removed", left.count == 25 && left.first?.url.lastPathComponent == "1005-camera.heic",
              left.first?.url.lastPathComponent ?? "none")
        check("captures: log line says so", capped?.hasPrefix("test captures over 50 MB: 5 oldest removed (10.0 MB)") == true, capped ?? "nil")
        check("captures: under the cap, nothing removed", TestLogFiles.capCaptureCopies(in: caps) == nil)
        let logsKept = ["log.jsonl", "log.1.jsonl", "app-log.jsonl", "app-log.1.jsonl", "app-log.2.jsonl", "last-sent.zip", "MetricKit/diag.json"]
            .allSatisfy { FileManager.default.fileExists(atPath: caps.appendingPathComponent($0).path) }
        check("captures: logs, MetricKit and last-sent.zip never removed by the cap", logsKept)
        let cleared = TestLogFiles.clearCaptureCopies(in: caps)
        check("hand-back: all capture copies removed", TestLogFiles.captureCopies(in: caps).isEmpty)
        check("hand-back: log line", cleared == "test captures cleared: 25 files (50.0 MB)", cleared)
        check("hand-back: logs kept", FileManager.default.fileExists(atPath: caps.appendingPathComponent("log.jsonl").path))
        check("hand-back: the pair-group file is left to the scripts (they empty it)", FileManager.default.fileExists(atPath: group.path))

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
