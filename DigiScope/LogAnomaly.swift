//
// File: DigiScope/LogAnomaly.swift
// Description: What counts as an anomaly in the always-on log, in one table (operator 2026-12-30: "if anomalies are
//              detected then the logs don't get overwritten till they're sent or user says go ahead and delete them";
//              "anomalies can be anything that is functioning out of ordinary expectations"). Each expectation names
//              its signal (a line the app already writes), the expected range, how long it must be out of range
//              before it counts, and the reason text; a new one is one entry in `table`. The detector reads the log
//              lines as they are written (DiagnosticsLog, log queue): a few string checks per line, at most a few
//              lines a second, never per frame. Kinds:
//                line   - any matching line counts (an error line, a crash found at the next launch, a failed save,
//                         thermal serious/critical, a camera interruption, a self-check FAIL, Send diagnostics or
//                         Send feedback started: the user's own "something went wrong");
//                value  - the latest value from its lines is outside the range for `outFor` seconds, optionally only
//                         while a flag is on (the remote's picture aids);
//                count  - `n` matching lines within `within` seconds (link drops);
//                fall   - the value falls by `by` or more within `within` seconds (battery);
//                follow - a value the remote sent is not what the camera reports `after` seconds later (focus).
//              Thresholds come from the 29 Dec field logs (iPhone 13 camera, iPad Air remote; Tools/LogTests/
//              AnomalyReplay replays them): wind shake and normal use stay quiet; the remote's 4 and 1 a second
//              while peaking was on fires. An expectation that has fired is quiet for `cooldown` (30 min), so a
//              lasting condition gives one snapshot, not one every window. KeptLogs.swift keeps the log around it.
//              Pure Foundation, no UIKit: tested on a Mac (Tools/LogTests/LogKeepTests.swift).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30
//

import Foundation

/// One always-on log line as the detector sees it.
struct AnomalyLine {
    /// Seconds (any monotonic or wall clock; the replay uses the line's own time).
    let time: Double
    /// "info", "warning" or "error".
    let level: String
    let event: String
}

struct Expectation {
    enum Kind {
        case line
        case value(extract: (String) -> Double?, range: ClosedRange<Double>, outFor: Double, whileFlag: String?)
        case count(n: Int, within: Double)
        case fall(extract: (String) -> Double?, by: Double, within: Double)
        case follow(sent: (String) -> Double?, reported: (String) -> Double?, tolerance: Double, after: Double)
        /// The value's mean over `smooth` seconds stays under `ratio` of its best mean since the last reset line, for
        /// `outFor` seconds.
        case collapse(extract: (String) -> Double?, resetOn: (String) -> Bool, ratio: Double, smooth: Double, outFor: Double)
    }

    let id: String
    /// Plain words for the snapshot's reasons and the log line.
    let reason: String
    /// Cheap first test (prefix or substring); `kind` extracts the value.
    let matches: (AnomalyLine) -> Bool
    let kind: Kind
    var cooldown: Double = 1800
}

/// A flag that lines turn on and off (an aid shown on the remote).
struct AnomalyFlag {
    let id: String
    let on: (String) -> Bool
    let off: (String) -> Bool
}

enum LogAnomaly {
    /// The first number after `marker` in `s` ("for 4 a second" → 4).
    static func number(after marker: String, in s: String) -> Double? {
        guard let r = s.range(of: marker) else { return nil }
        var digits = ""
        for ch in s[r.upperBound...] {
            if ch.isNumber || ch == "." || (ch == "-" && digits.isEmpty) { digits.append(ch) } else if !digits.isEmpty { break }
            else if ch != " " { return nil }
        }
        return Double(digits.trimmingCharacters(in: CharacterSet(charactersIn: ".")))
    }

    static let flags: [AnomalyFlag] = [
        // The remote's picture aids (peaking is restored at launch, so its line is "peaking on (remote, restored …)").
        AnomalyFlag(id: "remote aid: peaking", on: { $0.hasPrefix("peaking on (remote") }, off: { $0.hasPrefix("peaking off (remote") }),
        AnomalyFlag(id: "remote aid: loupe", on: { $0.hasPrefix("loupe on (remote)") }, off: { $0.hasPrefix("loupe off (remote)") }),
        AnomalyFlag(id: "remote aid: focus aid", on: { $0.hasPrefix("focus aid on: remote") }, off: { $0.hasPrefix("focus aid off (remote") }),
        // The camera phone's focus aid (either loupe): its last reading must not outlive it (29 Dec replay: the aid
        // was closed at 14:09:09 and its last "Focus 61 · best 172" counted for 2 min).
        AnomalyFlag(id: "focus aid", on: { $0.hasPrefix("focus aid on:") }, off: { $0.hasPrefix("focus aid off") }),
    ]

    /// Any of the remote's aids on.
    static let remoteAid = "remote aid"
    static let focusAid = "focus aid"

    static let table: [Expectation] = [
        // Lines that count at once.
        // Error lines other than failed self-checks (their own entry below).
        Expectation(id: "error", reason: "an error line",
                    matches: { $0.level == "error" && !$0.event.contains("self-check") && !$0.event.contains("SELF-CHECK") },
                    kind: .line, cooldown: 600),
        // Every one counts, but at most one new snapshot per 10 min (an install from Xcode also ends a session).
        Expectation(id: "crash", reason: "the previous session ended unexpectedly (crash, freeze or out of memory)",
                    matches: { $0.event.hasPrefix("previous session") && $0.event.contains("ended UNEXPECTEDLY") }, kind: .line, cooldown: 600),
        Expectation(id: "metrickit", reason: "iOS reported a crash or hang (MetricKit)",
                    matches: { $0.event.hasPrefix("MetricKit report") && !$0.event.contains(": 0 crashes, 0 hangs") }, kind: .line, cooldown: 0),
        Expectation(id: "save-failed", reason: "a photo or video was not saved",
                    matches: { $0.event.hasPrefix("photo save FAILED") || $0.event.hasPrefix("video save FAILED")
                        || $0.event.hasPrefix("single photo not saved") || $0.event.contains("was NOT saved") }, kind: .line, cooldown: 0),
        Expectation(id: "thermal", reason: "the phone got hot (thermal serious or critical)",
                    matches: { ($0.event.hasPrefix("device: thermal state") || $0.event.hasPrefix("thermal state:"))
                        && ($0.event.contains("serious") || $0.event.contains("critical")) }, kind: .line),
        Expectation(id: "memory", reason: "iOS warned that memory is low", matches: { $0.event.hasPrefix("device: memory warning") }, kind: .line),
        // Not the ordinary pause when the app goes to the background (reason 1, videoDeviceNotAvailableInBackground;
        // the 29 Dec camera log ended with one).
        Expectation(id: "camera-interrupted", reason: "the camera was interrupted or failed",
                    matches: { ($0.event.hasPrefix("camera interrupted") && !$0.event.contains("rawValue: 1)"))
                        || $0.event.hasPrefix("camera runtime error") }, kind: .line),
        Expectation(id: "self-check", reason: "a self-check failed",
                    matches: { $0.event.contains("SELF-CHECK FAIL") || $0.event.contains("self-check FAILED") || $0.event.hasPrefix("log self-check") },
                    kind: .line, cooldown: 600),
        Expectation(id: "user-report", reason: "the user started Send diagnostics or Send feedback",
                    matches: { $0.event.hasPrefix("diagnostics: Send diagnostics tapped (") || $0.event.hasPrefix("feedback: screen shown from") },
                    kind: .line, cooldown: 0),

        // Behaviour outside its expected range.
        // The remote's live picture: 12 a second while an aid is on. Below that for 20 s while an aid is shown is the
        // 29 Dec defect (4 a second "idle", 1 a second "no touch for 2 min", while peaking was on).
        Expectation(id: "remote-rate-low-with-aid", reason: "the remote asked for a slow live picture while a picture aid was on",
                    matches: { $0.event.hasPrefix("live picture: asking the camera phone for") },
                    kind: .value(extract: { number(after: "asking the camera phone for", in: $0) }, range: 12...1000, outFor: 20, whileFlag: remoteAid)),
        // The camera: delivered under half of what the remote asked, for 30 s.
        Expectation(id: "remote-rate-below-asked", reason: "the live picture to the remote ran far below the asked rate",
                    matches: { $0.event.hasPrefix("live picture to the remote:") },
                    kind: .value(extract: { s in
                        guard let sent = number(after: "live picture to the remote:", in: s), let asked = number(after: "(asked", in: s), asked > 0 else { return nil }
                        return sent / asked
                    }, range: 0.5...100, outFor: 30, whileFlag: nil)),
        Expectation(id: "link-drops", reason: "the link dropped 3 times within 10 minutes",
                    matches: { $0.event.hasPrefix("link:") && $0.event.contains("not connected – dropped") }, kind: .count(n: 3, within: 600)),
        // FrameRateWatch writes its own line after a long slow stretch; the line itself is the anomaly.
        Expectation(id: "live-picture-slow", reason: "the live picture ran slow", matches: { $0.event.hasPrefix("live picture slow:") }, kind: .line),
        // Saves took 1.7-2.5 s on 29 Dec (pre-capture 10 photos, high-speed burst); 15 s is far outside.
        Expectation(id: "save-slow", reason: "a save took far longer than usual",
                    matches: { $0.event.hasPrefix("save done:") },
                    kind: .value(extract: { number(after: " after", in: $0) }, range: 0...15, outFor: 0, whileFlag: nil)),
        // 10 % within 15 min is 40 % an hour or more (iOS reports 5 % steps, so slower drains cannot reach it). 29 Dec,
        // iPhone 13 in the cold: 75 % at 14:08, 65 % at 14:18 (about 60 % an hour). The remote's "battery rings" lines
        // carry the camera phone's level, which the camera phone logs itself.
        Expectation(id: "battery-fast", reason: "the battery fell faster than expected (10 % within 15 minutes)",
                    matches: { $0.event.contains("battery ") && $0.event.contains("%") && !$0.event.hasPrefix("battery rings") },
                    kind: .fall(extract: { number(after: "battery", in: $0) }, by: 10, within: 900)),
        Expectation(id: "location-no-fix", reason: "no location good enough for a photo",
                    matches: { $0.event.hasPrefix("location for a shot: no fix") }, kind: .line),
        // The focus aid's reading under half its best for 2 min while it keeps reading (the user focusing in vain).
        Expectation(id: "focus-far-from-best", reason: "the focus aid stayed far from its best for 2 minutes",
                    matches: { $0.event.hasPrefix("focus aid: Focus") },
                    kind: .value(extract: { s in
                        guard let f = number(after: "focus aid: Focus", in: s), let b = number(after: "· best", in: s), b > 0 else { return nil }
                        return f / b
                    }, range: 0.5...10, outFor: 120, whileFlag: focusAid)),
        // Picture detail collapsed: the share of picture checks with detail (measured of checks without a jump; "picture
        // 10 s", or the old "picture second" in a replay), as a 60 s mean, under 40 % of its best mean since zoom, focus or
        // the camera last changed, for 2 min. 29 Dec, iPhone 13 in drizzle: about 0.5-0.8 after the zoom change at
        // 14:20, then 0.04-0.10 from 14:27 to 14:41 with nothing changed. A scope turned to a blank sky looks the same;
        // that only keeps a log (no tip is shown).
        Expectation(id: "detail-collapsed", reason: "picture softer than earlier with focus unchanged: possible drops or fog on the eyepiece or phone lens",
                    matches: { $0.event.hasPrefix("picture 10 s:") || $0.event.hasPrefix("picture second:") },
                    kind: .collapse(extract: { s in
                        // "picture 10 s: 98 checks (90 measured, 5 no detail, 3 jumps, …"
                        guard let checks = number(after: ":", in: s), let measured = number(after: "checks (", in: s),
                              let jumps = number(after: "no detail,", in: s), checks - jumps >= 3 else { return nil }
                        return measured / (checks - jumps)
                    }, resetOn: { e in
                        e.hasPrefix("command setZoom") || e.hasPrefix("command setLensPosition") || e.hasPrefix("command fitZoom")
                            || e.hasPrefix("command focusAt") || e.hasPrefix("focus set:") || e.hasPrefix("tap at")
                            || e.hasPrefix("session running") || e.hasPrefix("app on screen") || e.hasPrefix("camera interruption ended")
                    }, ratio: 0.4, smooth: 60, outFor: 120)),
        // The remote's focus slider: the camera's reported lens still away from the last sent position 3 s later.
        Expectation(id: "lens-not-following", reason: "the lens did not follow the focus the remote sent",
                    matches: { $0.event.hasPrefix("link sent setLensPosition(") || $0.event.hasPrefix("remote shows focus locked at lens") },
                    kind: .follow(sent: { number(after: "link sent setLensPosition(", in: $0) },
                                  reported: { number(after: "remote shows focus locked at lens", in: $0) }, tolerance: 0.08, after: 3)),
    ]
}

/// One anomaly found.
struct AnomalyHit: Equatable {
    let id: String
    let reason: String
    /// The value or line that made it count (short).
    let evidence: String
    let time: Double
}

/// Runs the table over the lines in order (log queue only).
struct AnomalyDetector {
    let table: [Expectation]
    let flags: [AnomalyFlag]
    private var flagOn: Set<String> = []
    private var lastFired: [String: Double] = [:]
    private var latest: [String: (value: Double, line: String)] = [:]
    private var outSince: [String: Double] = [:]
    private var counts: [String: [Double]] = [:]
    private var readings: [String: [(Double, Double)]] = [:]
    private var sent: [String: (value: Double, time: Double, judged: Bool)] = [:]
    private var reported: [String: Double] = [:]
    private var best: [String: Double] = [:]

    init(table: [Expectation] = LogAnomaly.table, flags: [AnomalyFlag] = LogAnomaly.flags) {
        self.table = table
        self.flags = flags
    }

    func isFlagOn(_ id: String) -> Bool { flagOn.contains { $0 == id || $0.hasPrefix(id + ":") } }

    /// The anomalies this line completes (usually none).
    mutating func observe(_ line: AnomalyLine) -> [AnomalyHit] {
        for f in flags {
            if f.on(line.event) { flagOn.insert(f.id) } else if f.off(line.event) { flagOn.remove(f.id) }
        }
        var hits: [AnomalyHit] = []
        for e in table {
            let matched = e.matches(line)
            var hit: String?
            switch e.kind {
            case .line:
                if matched { hit = String(line.event.prefix(160)) }
            case let .value(extract, range, outFor, whileFlag):
                if matched, let v = extract(line.event) { latest[e.id] = (v, String(line.event.prefix(160))) }
                guard let v = latest[e.id] else { break }
                let out = !range.contains(v.value) && (whileFlag.map(isFlagOn) ?? true)
                if !out { outSince[e.id] = nil; break }
                let since = outSince[e.id] ?? line.time
                outSince[e.id] = since
                if line.time - since >= outFor {
                    hit = v.line + (outFor > 0 ? String(format: " (for %.0f s)", line.time - since) : "")
                    outSince[e.id] = nil
                    latest[e.id] = nil
                }
            case let .count(n, within):
                guard matched else { break }
                var times = counts[e.id, default: []].filter { line.time - $0 < within }
                times.append(line.time)
                counts[e.id] = times
                if times.count >= n {
                    hit = "\(times.count) in \(Int(within / 60)) min; last: " + String(line.event.prefix(120))
                    counts[e.id] = []
                }
            case let .fall(extract, by, within):
                guard matched, let v = extract(line.event) else { break }
                var r = readings[e.id, default: []].filter { line.time - $0.0 <= within }
                r.append((line.time, v))
                readings[e.id] = r
                if let top = r.max(by: { $0.1 < $1.1 }), top.1 - v >= by {
                    let minutes = max(line.time - top.0, 1) / 60
                    hit = String(format: "%.0f %% to %.0f %% in %.0f min (%.0f %% an hour)", top.1, v, minutes, (top.1 - v) / minutes * 60)
                    readings[e.id] = []
                }
            case let .follow(sentValue, reportedValue, tolerance, after):
                if matched, let v = sentValue(line.event) { sent[e.id] = (v, line.time, false) }
                if matched, let v = reportedValue(line.event) { reported[e.id] = v }
                guard let s = sent[e.id], !s.judged, line.time - s.time >= after else { break }
                sent[e.id]?.judged = true
                if let r = reported[e.id], abs(r - s.value) > tolerance {
                    hit = String(format: "sent %.3f, camera reports %.3f %.0f s later", s.value, r, line.time - s.time)
                }
            case let .collapse(extract, resetOn, ratio, smooth, outFor):
                if resetOn(line.event) {
                    readings[e.id] = []
                    best[e.id] = nil
                    outSince[e.id] = nil
                    break
                }
                guard matched, let v = extract(line.event) else { break }
                var r = readings[e.id, default: []].filter { line.time - $0.0 <= smooth }
                r.append((line.time, v))
                readings[e.id] = r
                // A mean only once the readings span most of the smoothing time.
                guard let oldest = r.first?.0, line.time - oldest >= smooth * 0.8 else { break }
                let mean = r.reduce(0) { $0 + $1.1 } / Double(r.count)
                let top = max(best[e.id] ?? mean, mean)
                best[e.id] = top
                guard top > 0, mean < ratio * top else { outSince[e.id] = nil; break }
                let since = outSince[e.id] ?? line.time
                outSince[e.id] = since
                if line.time - since >= outFor {
                    hit = String(format: "detail %.2f (%.0f s mean) against %.2f earlier, for %.0f s", mean, smooth, top, line.time - since)
                    outSince[e.id] = nil
                }
            }
            guard let evidence = hit else { continue }
            if let last = lastFired[e.id], line.time - last < e.cooldown { continue }
            lastFired[e.id] = line.time
            hits.append(AnomalyHit(id: e.id, reason: e.reason, evidence: evidence, time: line.time))
        }
        return hits
    }
}
