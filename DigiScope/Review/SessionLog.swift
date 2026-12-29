//
// File: DigiScope/Review/SessionLog.swift
// Description: Review's session log (plan E18, operator 2026-12-27): for the chosen photos, a CSV file (one row per
//              photo: time, file name, session, framing, configuration, mode, flagged or rejected, latitude, longitude,
//              elevation angle, bearing) and a plain-text summary (how many, the time span, flagged count, places,
//              then one line per photo), shared with the share sheet. Only what is already in each photo: no location
//              unless the photo has one (the "Record location" setting decides that when it is taken). Pure
//              (Foundation only), so Tools/ReviewMeasurements/SessionLogCheck builds and checks it on a Mac. Same
//              columns and words as Android (SessionLog.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E18)
// Created: 2026-12-27
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): a last "Scope mode" column (E23; Android's SessionLog.kt gets the same)
//

import Foundation

/// One photo in the log.
struct SessionLogRow: Equatable {
    var date: Date?
    var fileName: String?
    var session: String?
    var framing: String?
    var configuration: String?
    var mode: String?
    var flagged = false
    var rejected = false
    var latitude: Double?
    var longitude: Double?
    /// How far above the horizon the phone pointed (degrees), from the setup record.
    var elevationDeg: Double?
    /// Compass bearing the phone pointed (degrees), from the setup record.
    var headingDeg: Double?
    /// "Scope" or "No scope" from the setup record (E23); nil in photos from before it.
    var scopeMode: String? = nil

    var hasLocation: Bool { latitude != nil && longitude != nil }
}

enum SessionLog {
    // Export errors can contain private paths and provider messages. Only emit fixed outcomes and counts.
    static func writeFailure(photoCount: Int) -> String {
        "select: session log FAILED: \(photoCount) photo(s) [SESSION_LOG_NOT_WRITTEN]"
    }

    static func shareResult(fileCount: Int, completed: Bool, error: Error?) -> String {
        if error != nil { return "share FAILED: \(fileCount) file(s) [SHARE_FAILED]" }
        return "share \(fileCount) file(s): \(completed ? "done" : "cancelled")"
    }

    /// The CSV header (English, as the column names other programs read).
    /// "Scope mode" (E23) is last, so programs reading the earlier columns by position are not disturbed.
    static let header = ["Time (UTC)", "File", "Session", "Framing", "Configuration", "Mode", "Marked",
                         "Latitude", "Longitude", "Elevation angle (deg)", "Bearing (deg)", "Scope mode"]

    /// ISO 8601 in UTC, so spreadsheets in any time zone read the same instant.
    static func time(_ d: Date?) -> String {
        guard let d else { return "" }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = TimeZone(identifier: "UTC")
        return f.string(from: d)
    }

    /// RFC 4180: a field with a comma, quote, or line break is quoted, and quotes inside are doubled.
    static func field(_ s: String) -> String {
        // Swift treats CRLF as a single Character. Inspect both line-break scalars independently.
        guard s.unicodeScalars.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return s }
        return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// A number with a point (never a comma, whatever the phone's language) and at most `digits` decimals.
    static func number(_ v: Double?, digits: Int) -> String {
        guard let v, v.isFinite else { return "" }
        var s = String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s
    }

    static func marked(_ r: SessionLogRow) -> String { r.flagged ? "flagged" : r.rejected ? "rejected" : "" }

    /// Oldest first, which is how a log is read.
    static func ordered(_ rows: [SessionLogRow]) -> [SessionLogRow] {
        rows.enumerated().sorted { a, b in
            switch (a.element.date, b.element.date) {
            case let (x?, y?) where x != y: return x < y
            case (nil, _?): return false
            case (_?, nil): return true
            default: return a.offset < b.offset
            }
        }.map(\.element)
    }

    static func csv(_ rows: [SessionLogRow]) -> String {
        var lines = [header.map(field).joined(separator: ",")]
        for r in ordered(rows) {
            let cells = [time(r.date), r.fileName ?? "", r.session ?? "", r.framing ?? "", r.configuration ?? "", r.mode ?? "",
                         marked(r), number(r.latitude, digits: 6), number(r.longitude, digits: 6),
                         number(r.elevationDeg, digits: 1), number(r.headingDeg, digits: 1), r.scopeMode ?? ""]
            lines.append(cells.map(field).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// The words of the plain-text summary, in the phone's language (the app passes localised ones; the check uses
    /// English).
    struct Words {
        var title = "justScope session log"
        var photos: (Int) -> String = { "\($0) photos" }
        var from = "From"
        var to = "to"
        var flagged: (Int) -> String = { "Flagged: \($0)" }
        var places: (Int) -> String = { "Estimated places (0.001° grid): \($0)" }
        var noPlace = "Photos with a place: none (the place is only in photos taken with Record location and direction on)"
        var bearing = "bearing"
        var elevation = "elevation"
    }

    /// Count occupied grid cells. Nearby photos can straddle a boundary.
    static func placeCount(_ rows: [SessionLogRow]) -> Int {
        Set(rows.compactMap { r -> String? in
            guard let la = r.latitude, let lo = r.longitude else { return nil }
            return number(la, digits: 3) + "," + number(lo, digits: 3)
        }).count
    }

    /// `timeText`: how a time is shown (the app passes the phone's local format; the check UTC).
    static func summary(_ rows: [SessionLogRow], words: Words = Words(), timeText: (Date) -> String = { time($0) }) -> String {
        let list = ordered(rows)
        var out = [words.title, words.photos(list.count)]
        let dates = list.compactMap(\.date)
        if let first = dates.first, let last = dates.last {
            out.append("\(words.from) \(timeText(first)) \(words.to) \(timeText(last))")
        }
        out.append(words.flagged(list.filter(\.flagged).count))
        let places = placeCount(list)
        out.append(places > 0 ? words.places(places) : words.noPlace)
        out.append("")
        for r in list {
            var parts = [r.date.map(timeText) ?? "", r.fileName ?? ""]
            for s in [r.session, r.framing, r.configuration, r.mode] { if let s, !s.isEmpty { parts.append(s) } }
            if r.flagged { parts.append("⚑") }
            if r.hasLocation { parts.append(number(r.latitude, digits: 5) + ", " + number(r.longitude, digits: 5)) }
            if let h = r.headingDeg { parts.append("\(words.bearing) \(number(h, digits: 0))°") }
            if let e = r.elevationDeg { parts.append("\(words.elevation) \(number(e, digits: 0))°") }
            out.append(parts.filter { !$0.isEmpty }.joined(separator: " · "))
        }
        return out.joined(separator: "\n") + "\n"
    }

    /// The two files' names: justScope-log-<first photo's UTC date and time>.csv / .txt.
    static func baseName(_ rows: [SessionLogRow], now: Date) -> String {
        let d = ordered(rows).first?.date ?? now
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd-HHmm"
        return "justScope-log-\(f.string(from: d))"
    }
}
