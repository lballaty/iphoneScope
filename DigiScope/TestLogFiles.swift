//
// File: DigiScope/TestLogFiles.swift
// Description: The test-mode log file (Documents/Diagnostics/log.jsonl, written only with -diagCapture YES) kept small
//              enough to copy off the phone. Defect 2026-12-12 00:12: it held all history since first test use (8 MB+,
//              never rotated), and devicectl could no longer copy it ("CoreDeviceError 7000"; one copy hung 17.5 min),
//              which blocked every device run. Now:
//              - at the first line of a launch it is rotated when over 1 MB (each test launch starts a small file);
//              - while running, when a line would take it over 3 MB;
//              - rotating keeps only the newest 2 MB, as log.1.jsonl (one old file), so even the old 8 MB file comes
//                back small; the device tests copy log.1.jsonl too (Tools/DeviceTests/lib.sh), so a part never loses
//                its own lines to a rotation.
//              The caller logs each rotation ("test log rotated (…)") and, should the file still pass 4 MB, the
//              self-check "log self-check: test log over 4 MB (…)" at error level. Free of UIKit: tested on the Mac
//              (Tools/LogTests/run.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-12
//

import Foundation

enum TestLogFiles {
    static let fileName = "log.jsonl"
    static let previousName = "log.1.jsonl"
    static let launchCap = 1_000_000
    static let runCap = 3_000_000
    static let keepBytes = 2_000_000
    static let alarmBytes = 4_000_000

    /// What happened to the file while appending one line.
    struct Outcome {
        var rotated: String?
        var size = 0
        /// Over `alarmBytes` after the write (rotation did not work).
        var tooBig: Bool { size > TestLogFiles.alarmBytes }
    }

    /// Appends `line` (a newline is added) to `dir`/log.jsonl, rotating first when it would pass `cap`.
    static func append(_ line: Data, in dir: URL, cap: Int) throws -> Outcome {
        let fm = FileManager.default
        let url = dir.appendingPathComponent(fileName)
        var outcome = Outcome()
        let size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size > 0, size + line.count + 1 > cap {
            outcome.rotated = try rotate(dir: dir, size: size)
        }
        if !fm.fileExists(atPath: url.path) {
            fm.createFile(atPath: url.path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        let end = try handle.seekToEnd()
        try handle.write(contentsOf: line + Data("\n".utf8))
        outcome.size = Int(end) + line.count + 1
        return outcome
    }

    /// Moves the newest `keepBytes` of log.jsonl (whole lines) to log.1.jsonl, replacing it, and removes log.jsonl.
    static func rotate(dir: URL, size: Int) throws -> String {
        let fm = FileManager.default
        let url = dir.appendingPathComponent(fileName)
        let previous = dir.appendingPathComponent(previousName)
        let reader = try FileHandle(forReadingFrom: url)
        let start = max(0, size - keepBytes)
        try reader.seek(toOffset: UInt64(start))
        var tail = try reader.readToEnd() ?? Data()
        try reader.close()
        if start > 0, let newline = tail.firstIndex(of: 0x0A) {
            tail = Data(tail[tail.index(after: newline)...])  // drop the cut first line
        }
        try tail.write(to: previous, options: .atomic)
        try fm.removeItem(at: url)
        return String(format: "test log rotated (%.1f MB; newest %.1f MB kept as %@)",
                      Double(size) / 1_000_000, Double(tail.count) / 1_000_000, previousName)
    }
}
