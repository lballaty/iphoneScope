//
// File: Tools/LogTests/TestLogFilesTests.swift
// Description: Mac test of the test-log rotation (DigiScope/TestLogFiles.swift, compiled with this file by run.sh), on
//              real files in a temporary folder. Reproduces defect 2026-12-12 00:12 (an 8 MB log.jsonl that could no
//              longer be copied off the phone): the first line of a launch rotates it, only the newest 2 MB is kept as
//              log.1.jsonl (whole lines), a running launch rotates at 3 MB, a small file is left alone, and the file
//              never passes the 4 MB alarm. PASS/FAIL per case; exit status 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-12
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

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
