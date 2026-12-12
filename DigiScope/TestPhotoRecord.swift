//
// File: DigiScope/TestPhotoRecord.swift
// Description: Test mode only (-diagCapture YES): the Photos local identifiers of every asset the app saves (photos,
//              RAW, videos, timelapses) are kept in Documents/Diagnostics/test-photo-ids.txt, one per line, so a device
//              test can remove exactly what it created and never the operator's own photos (lead 2026-12-12 08:59;
//              operator: test actions may remove what the tests created, never the operator's photos). Never by date
//              range or album guess. -diagDeleteTestPhotos YES (PhotoCapture.swift) deletes the recorded assets and
//              clears the record. Free of UIKit and Photos: tested on the Mac (Tools/LogTests/run.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-12
//

import Foundation

enum TestPhotoRecord {
    static let fileName = "test-photo-ids.txt"

    /// Adds identifiers (duplicates and empty ones ignored). Returns how many are recorded now.
    @discardableResult
    static func add(_ ids: [String], in dir: URL) throws -> Int {
        var known = read(in: dir)
        var seen = Set(known)
        for id in ids where !id.isEmpty && !seen.contains(id) {
            known.append(id)
            seen.insert(id)
        }
        try (known.joined(separator: "\n") + (known.isEmpty ? "" : "\n"))
            .write(to: dir.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
        return known.count
    }

    /// The recorded identifiers, in the order saved (none when there is no record).
    static func read(in dir: URL) -> [String] {
        guard let text = try? String(contentsOf: dir.appendingPathComponent(fileName), encoding: .utf8) else { return [] }
        return text.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Keeps only `remaining` (the ones that could not be deleted), or removes the record when none remain.
    static func keepOnly(_ remaining: [String], in dir: URL) throws {
        let url = dir.appendingPathComponent(fileName)
        if remaining.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        } else {
            try (remaining.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// The log line after a deletion: "test photos deleted: N (M not found)".
    static func deletedText(deleted: Int, notFound: Int) -> String {
        "test photos deleted: \(deleted) (\(notFound) not found)"
    }
}
