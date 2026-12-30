//
// File: DigiScope/LogRotation.swift
// Description: The always-on log's files and their rotation chain: app-log.jsonl (being written) → app-log.1.jsonl →
//              app-log.2.jsonl (oldest), each up to 3 MB, so about 9 MB in all. Two files of 2 MB held only the last
//              43 minutes of a windy field session on 2026-12-29 (iPhone 13); with the motion lines coalesced
//              (LogCoalescer.swift) the replay of that session gives 1.7 MB an hour, so 9 MB holds about 5 hours
//              (Tools/LogTests/replay-log-rules.py). Send diagnostics zips the parts (about 20 to 1 for this text).
//              Pure Foundation, no UIKit: tested on a Mac (Tools/LogTests/LogVolumeTests.swift).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30
//

import Foundation

enum LogRotation {
    /// Files kept, the one being written included.
    static let fileCount = 3
    /// One file is rotated out at this size.
    static let fileBytes = 3_000_000
    static let fileName = "app-log.jsonl"

    /// Hours of field use the parts should hold (a field day of active camera use in wind).
    static let wantedHours = 4.0

    /// The warning written when a part filled so fast that all the parts hold under `wantedHours` at that rate
    /// (nil otherwise): so a future noisy line shows up in the log itself, not only after a lost afternoon.
    /// `seconds`: from the part's creation to its rotation; `bytes`: its size.
    static func fillWarning(seconds: Double, bytes: Int, count: Int = fileCount) -> String? {
        guard seconds > 0, bytes > 0 else { return nil }
        let holds = seconds * Double(count) / 3600
        guard holds < wantedHours else { return nil }
        return String(format: "log: filling fast: the last part took %.1f MB in %.0f min, so the %d parts hold about %.1f h at this rate (%.0f h wanted)",
                      Double(bytes) / 1_000_000, seconds / 60, count, holds, wantedHours)
    }

    /// "app-log.jsonl" for 0, "app-log.N.jsonl" for the older parts.
    static func name(part: Int) -> String { part == 0 ? fileName : "app-log.\(part).jsonl" }

    /// Every part's name, oldest first (the order to read or send them in).
    static func namesOldestFirst(count: Int = fileCount) -> [String] {
        (0..<count).reversed().map { name(part: $0) }
    }

    /// Moves each part one place older (the oldest is removed) and leaves no current file; the caller creates the
    /// new one. A missing part is skipped, so a gap left by an earlier failure closes up.
    static func rotate(dir: URL, count: Int = fileCount) throws {
        let fm = FileManager.default
        let oldest = dir.appendingPathComponent(name(part: count - 1))
        if fm.fileExists(atPath: oldest.path) { try fm.removeItem(at: oldest) }
        for part in stride(from: count - 2, through: 0, by: -1) {
            let from = dir.appendingPathComponent(name(part: part))
            guard fm.fileExists(atPath: from.path) else { continue }
            try fm.moveItem(at: from, to: dir.appendingPathComponent(name(part: part + 1)))
        }
    }
}
