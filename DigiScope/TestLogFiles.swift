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
//              Also the capture copies test mode keeps in the same folder (each photo's bytes, copies of videos): capped
//              at 50 MB, oldest removed first, and all removed at a device hand-back (-diagClearCaptures YES).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-12
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): every always-on log part (app-log.2.jsonl too) is kept, never taken for a capture copy
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 regression fixes): the run's pair-group file is kept too (pairGroupFileName)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               log archive): log-index.json is kept too, never taken for a capture copy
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

    // MARK: - Capture copies (test mode: each photo's bytes, copies of videos)

    /// Total size of the capture copies kept in the folder (lead 2026-12-12 00:19: they must not pile up on the
    /// operator's phone).
    static let captureCap = 50_000_000
    /// The run's pair-group token the device scripts copy in (PairingStore.testGroupToken reads it); never a capture copy.
    static let pairGroupFileName = "test-pair-group.txt"

    /// Files in the diagnostics folder that are not capture copies: the logs, the Send diagnostics test copy, and
    /// the MetricKit folder.
    static func isCaptureCopy(_ name: String) -> Bool {
        // Every always-on log part (app-log.jsonl, .1, .2; LogRotation.swift): app-log.2.jsonl came with feat/loglonger.
        // The run's pair group (test-pair-group.txt, lib.sh install_app): build 13 regression 2026-12-31, the 50 MB cap took
        // it for the oldest capture copy, so every later UI-test launch had no group and the remote refused the camera.
        // The log index (LogArchive.indexName, 2027-01-01) too; the archive/ folder is a folder, never a capture copy.
        let keep: Set<String> = [fileName, previousName, "last-sent.zip", "MetricKit", pairGroupFileName, "log-index.json"]
        let alwaysOnLog = name.hasPrefix("app-log") && name.hasSuffix(".jsonl")
        return !keep.contains(name) && !alwaysOnLog && !name.hasPrefix(".")
    }

    /// The capture copies, oldest first, with their sizes.
    static func captureCopies(in dir: URL) -> [(url: URL, size: Int, date: Date)] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys)) ?? []
        return items.compactMap { url in
            guard isCaptureCopy(url.lastPathComponent),
                  let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { return nil }
            return (url, v.fileSize ?? 0, v.contentModificationDate ?? .distantPast)
        }
        .sorted { $0.date == $1.date ? $0.url.lastPathComponent < $1.url.lastPathComponent : $0.date < $1.date }
    }

    /// Removes the oldest capture copies until the rest fit in `cap`. Returns a log text when anything was removed.
    static func capCaptureCopies(in dir: URL, cap: Int = captureCap) -> String? {
        var files = captureCopies(in: dir)
        var total = files.reduce(0) { $0 + $1.size }
        guard total > cap else { return nil }
        var removed = 0, freed = 0
        while total > cap, !files.isEmpty {
            let oldest = files.removeFirst()
            guard (try? FileManager.default.removeItem(at: oldest.url)) != nil else { continue }
            removed += 1
            freed += oldest.size
            total -= oldest.size
        }
        return String(format: "test captures over %d MB: %d oldest removed (%.1f MB); %d kept (%.1f MB)",
                      cap / 1_000_000, removed, Double(freed) / 1_000_000, files.count, Double(total) / 1_000_000)
    }

    /// Removes every capture copy (hand-back: -diagClearCaptures YES). Returns the log text.
    static func clearCaptureCopies(in dir: URL) -> String {
        let files = captureCopies(in: dir)
        var removed = 0, freed = 0, failed = 0
        for f in files {
            if (try? FileManager.default.removeItem(at: f.url)) != nil {
                removed += 1
                freed += f.size
            } else {
                failed += 1
            }
        }
        return String(format: "test captures cleared: %d files (%.1f MB)%@", removed, Double(freed) / 1_000_000,
                      failed > 0 ? ", \(failed) could not be removed" : "")
    }
}
