//
// File: Tools/LogTests/AnomalyReplay/main.swift
// Description: Replays pulled logs (always-on app-log*.jsonl with t/lvl/ev, or the test log with time/level/event)
//              through the app's own anomaly table (DigiScope/LogAnomaly.swift, compiled with this file) and prints
//              every anomaly that would have fired, with its time and evidence, then a count per expectation. Used to
//              pick thresholds that ordinary wind shake and normal use do not reach (29 Dec field logs).
//              Build: xcrun swiftc -O -parse-as-library DigiScope/LogAnomaly.swift Tools/LogTests/AnomalyReplay/main.swift -o /tmp/anomaly-replay
//              Usage: anomaly-replay <log.jsonl> [more, oldest first]   (each file replayed on its own)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30
//

import Foundation

@main
struct AnomalyReplay {
    static func main() {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        for path in CommandLine.arguments.dropFirst() {
            guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { print("cannot read \(path)"); continue }
            var detector = AnomalyDetector()
            var counts: [String: Int] = [:]
            var lines = 0, first = "", last = ""
            print("== \(path)")
            for raw in text.split(separator: "\n") {
                guard let j = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] else { continue }
                let t = (j["t"] ?? j["time"]) as? String ?? ""
                guard let date = iso.date(from: t) ?? isoPlain.date(from: t) else { continue }
                let level = ((j["lvl"] ?? j["level"]) as? String ?? "info").lowercased()
                let event = (j["ev"] ?? j["event"]) as? String ?? ""
                lines += 1
                if first.isEmpty { first = t }
                last = t
                for hit in detector.observe(AnomalyLine(time: date.timeIntervalSince1970, level: level == "erro" ? "error" : level, event: event)) {
                    counts[hit.id, default: 0] += 1
                    print("\(t.prefix(19)) \(hit.id): \(hit.evidence)")
                }
            }
            print("-- \(lines) lines, \(first.prefix(19)) to \(last.prefix(19)); fired: "
                  + (counts.isEmpty ? "none" : counts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")))
        }
    }
}
