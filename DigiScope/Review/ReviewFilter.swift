//
// File: DigiScope/Review/ReviewFilter.swift
// Description: The pure logic of Review's choose-several and search-and-filter (Design/Review-Select-And-Filter.md,
//              the same behaviour as Android's Review): the photo index entry built from the setup record justScope
//              writes into each photo (SetupRecord + CaptureGeo XMP fields), the filter state (persisted as JSON),
//              the filter predicate (AND across sections, OR within one), accent- and case-insensitive search, range
//              snapping to the values present, the lists the panel offers (only values that exist, with counts),
//              the index merge (incremental: new and changed photos are read, deleted ones dropped) and the
//              selection bookkeeping (hidden-selected counts, Compare 2–4, delete only justScope's own photos).
//              Foundation only, so Tools/ReviewMeasurements/ReviewFilterCheck builds and checks it on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-29
// Last Updated By: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopemode):
//               the index keeps each photo's scope mode (E23)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 Review video frames): videos are Kind: Video (ReviewPhotoFacts.isVideo); a frame saved from a
//               video (mode VideoFrame) is a single photo
//

import Foundation

// MARK: - Kind

/// The kinds the panel offers. Taken from the setup record's mode, else from the photo's name
/// (justScope_<date>_<time>_<session>_<mode>_<number>, PhotoNamePattern).
enum ReviewKind: String, Codable, CaseIterable, Hashable {
    case single, burst, stack, lucky, starTrails, video, timelapse

    /// SetupRecord.Mode raw value -> kind (the Build 4/5 modes join the kind people know them as).
    static func from(mode: String?) -> ReviewKind? {
        switch mode {
        // A photo saved from a video's frame in Review (VideoFrameRecord.mode) is a single photo.
        case "Single", "VideoFrame": return .single
        case "Burst", "HighSpeedBurst", "PreCapture": return .burst
        case "Stack", "LongStack": return .stack
        case "Lucky": return .lucky
        case "StarTrails": return .starTrails
        case "Video": return .video
        case "Timelapse": return .timelapse
        default: return nil
        }
    }

    /// From a justScope name (with or without TEST_ and extension); nil for a name justScope did not give.
    /// A justScope name without a mode part is a single photo.
    static func from(name: String?) -> ReviewKind? {
        guard var n = name else { return nil }
        if n.hasPrefix("TEST_") { n.removeFirst(5) }
        guard n.hasPrefix("justScope_") else { return nil }
        if let dot = n.lastIndex(of: "."), n.distance(from: dot, to: n.endIndex) <= 5 { n = String(n[..<dot]) }
        let parts = n.split(separator: "_").map(String.init)
        // justScope, date, time, [session], [mode], number
        guard parts.count >= 4 else { return nil }
        return from(mode: parts[parts.count - 2]) ?? .single
    }
}

// MARK: - Index entry

/// What the index keeps of one photo (photo id -> fields), read once from the photo's own metadata.
struct ReviewIndexEntry: Codable, Equatable {
    var id: String
    /// The library's modification date when read: a later one means the photo changed (edited) and is read again.
    var modified: Date?
    /// The photo's name (justScope_…), from the record or the original file name.
    var name: String?
    var session: String?
    var framing: String?
    var configuration: String?
    /// "label: value" of the framing (scope, eyepiece, magnification, adapter, notes…).
    var framingFields: [String] = []
    var caption: String?
    var mode: String?
    /// "Scope" or "No scope" (E23); nil in photos from before it. Optional, so an index saved before still reads.
    var scopeMode: String?
    var shutter: Double?
    var iso: Double?
    var zoom: Double?
    var headingDeg: Double?
    var elevationDeg: Double?
    /// "scope" (calibrated) or "phone camera".
    var aimSource: String?
    var edited = false
    var hasRaw = false
    /// The photo carries justScope's setup record.
    var hasRecord = false
    /// Normalised text the search looks in (ReviewSearch.normalise), built once.
    var searchKey = ""

    var kind: ReviewKind? { ReviewKind.from(mode: mode) ?? ReviewKind.from(name: name) }

    /// An entry from the record's fields (SetupRecord.readFields: XMP property name -> text).
    static func make(id: String, modified: Date?, fileName: String?, caption: String?, fields: [String: String],
                     framingFields: [String], edited: Bool, hasRaw: Bool) -> ReviewIndexEntry {
        func text(_ k: String) -> String? { fields[k].flatMap { $0.isEmpty ? nil : $0 } }
        func number(_ k: String) -> Double? { fields[k].flatMap { Double($0) }.flatMap { $0.isFinite ? $0 : nil } }
        var e = ReviewIndexEntry(id: id, modified: modified)
        e.name = text("photoName") ?? fileName.map { name in
            if let dot = name.lastIndex(of: "."), name.distance(from: dot, to: name.endIndex) <= 5 { return String(name[..<dot]) }
            return name
        }
        e.session = text("sessionName")
        e.framing = text("framingName")
        e.configuration = text("configurationName")
        e.framingFields = framingFields
        e.caption = caption
        e.mode = text("mode")
        e.scopeMode = text("scopeMode")
        e.shutter = number("exposureSeconds").flatMap { $0 > 0 ? $0 : nil }
        e.iso = number("iso")
        e.zoom = number("zoom")
        e.headingDeg = number("aimHeadingDeg")
        e.elevationDeg = number("aimElevationDeg")
        e.aimSource = text("aimSource")
        e.edited = edited
        e.hasRaw = hasRaw || text("raw") == "True"
        e.hasRecord = !fields.isEmpty
        e.searchKey = ReviewSearch.normalise(([e.name, e.session, e.framing, e.configuration, e.caption].compactMap { $0 }
                                              + framingFields).joined(separator: " \u{1F} "))
        return e
    }
}

/// What the library itself knows about a photo (no metadata read needed), passed to the predicate.
struct ReviewPhotoFacts: Equatable {
    var id: String
    var date: Date?
    var latitude: Double?
    var longitude: Double?
    var flagged = false
    var rejected = false
    /// A video in the library (PHAsset.mediaType): its kind is Video whatever its name or record says, so a video
    /// justScope did not take also answers Kind: Video.
    var isVideo = false
    var hasLocation: Bool { latitude != nil && longitude != nil }
    /// The kind: Video for every video, else the one the index read (setup record, else the justScope name).
    func kind(_ entry: ReviewIndexEntry?) -> ReviewKind? { isVideo ? .video : entry?.kind }
}

// MARK: - Search

enum ReviewSearch {
    /// Case-, accent- and width-insensitive form ("Zábradlí" -> "zabradli"); letters that do not decompose are
    /// spelled out (ł, ø, ß, æ, œ, đ).
    static func normalise(_ s: String) -> String {
        var out = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                            locale: Locale(identifier: "en_US_POSIX"))
        for (a, b) in [("ł", "l"), ("ø", "o"), ("ß", "ss"), ("æ", "ae"), ("œ", "oe"), ("đ", "d"), ("ı", "i")] {
            out = out.replacingOccurrences(of: a, with: b)
        }
        return out
    }

    /// The search's words, normalised; every word must be found (AND).
    static func words(_ search: String) -> [String] {
        normalise(search).split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    static func matches(_ words: [String], in key: String) -> Bool {
        words.allSatisfy { key.contains($0) }
    }
}

// MARK: - Direction

enum ReviewSector: String, Codable, CaseIterable, Hashable {
    case n, ne, e, se, s, sw, w, nw
    static func from(headingDeg h: Double) -> ReviewSector {
        let d = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return allCases[Int(((d + 22.5) / 45).rounded(.down)) % 8]
    }
}

enum ReviewTilt: String, Codable, CaseIterable, Hashable {
    case up, level, down
    /// More than this above or below the horizon is Up / Down.
    static let levelBandDeg = 10.0
    static func from(elevationDeg e: Double) -> ReviewTilt {
        e > levelBandDeg ? .up : (e < -levelBandDeg ? .down : .level)
    }
}

// MARK: - Filter state

struct ReviewFilterState: Codable, Equatable {
    enum DateChoice: String, Codable, CaseIterable { case any, today, week, month, custom }
    enum Marked: String, Codable, CaseIterable, Hashable { case flagged, rejected, unmarked }
    enum LocationChoice: String, Codable, CaseIterable { case any, with, without }
    enum Other: String, Codable, CaseIterable, Hashable { case edited, raw }

    var search = ""
    var date = DateChoice.any
    var from: Date?
    var to: Date?
    var kinds: Set<ReviewKind> = []
    var marked: Set<Marked> = []
    var sessions: Set<String> = []
    var framings: Set<String> = []
    var configurations: Set<String> = []
    var shutter: ClosedRange<Double>?
    var iso: ClosedRange<Double>?
    var zoom: ClosedRange<Double>?
    var location = LocationChoice.any
    /// "Near here": radius in km (1 or 10) around `nearLatitude/nearLongitude`.
    var nearKm: Double?
    var nearLatitude: Double?
    var nearLongitude: Double?
    var sectors: Set<ReviewSector> = []
    var tilts: Set<ReviewTilt> = []
    var other: Set<Other> = []
    var newestFirst = true

    static let storageKey = "reviewFilterState.v1"

    /// Any filter set (the sort alone is not a filter): the grid then shows "Filtered: X of Y ✕".
    var isActive: Bool { activeSections > 0 }

    /// How many sections filter (logged with the counts).
    var activeSections: Int {
        var n = 0
        if !ReviewSearch.words(search).isEmpty { n += 1 }
        if date != .any { n += 1 }
        if !kinds.isEmpty { n += 1 }
        if !marked.isEmpty { n += 1 }
        if !sessions.isEmpty || !framings.isEmpty || !configurations.isEmpty { n += 1 }
        if shutter != nil || iso != nil || zoom != nil { n += 1 }
        if location != .any || nearActive { n += 1 }
        if !sectors.isEmpty || !tilts.isEmpty { n += 1 }
        if !other.isEmpty { n += 1 }
        return n
    }

    var nearActive: Bool { nearKm != nil && nearLatitude != nil && nearLongitude != nil }

    /// Clears every filter; the sort stays.
    mutating func clear() {
        let sort = newestFirst
        self = ReviewFilterState()
        newestFirst = sort
    }

    func encoded() -> Data? { try? JSONEncoder().encode(self) }
    static func decoded(_ data: Data?) -> ReviewFilterState? {
        data.flatMap { try? JSONDecoder().decode(ReviewFilterState.self, from: $0) }
    }
}

// MARK: - Predicate

enum ReviewFilter {
    /// Whether a photo passes. `entry` nil: not indexed yet, or no setup record: it then passes only the filters
    /// the library itself answers (date, marked, location) and a kind from its name.
    static func matches(_ facts: ReviewPhotoFacts, _ entry: ReviewIndexEntry?, _ s: ReviewFilterState,
                        now: Date, calendar: Calendar = .current) -> Bool {
        let words = ReviewSearch.words(s.search)
        if !words.isEmpty {
            guard let key = entry?.searchKey, ReviewSearch.matches(words, in: key) else { return false }
        }
        if s.date != .any {
            guard let d = facts.date, dateMatches(d, s, now: now, calendar: calendar) else { return false }
        }
        if !s.kinds.isEmpty {
            guard let k = facts.kind(entry), s.kinds.contains(k) else { return false }
        }
        if !s.marked.isEmpty {
            let ok = (s.marked.contains(.flagged) && facts.flagged) || (s.marked.contains(.rejected) && facts.rejected)
                || (s.marked.contains(.unmarked) && !facts.flagged && !facts.rejected)
            if !ok { return false }
        }
        if !s.sessions.isEmpty { guard let v = entry?.session, s.sessions.contains(v) else { return false } }
        if !s.framings.isEmpty { guard let v = entry?.framing, s.framings.contains(v) else { return false } }
        if !s.configurations.isEmpty { guard let v = entry?.configuration, s.configurations.contains(v) else { return false } }
        if let r = s.shutter { guard let v = entry?.shutter, ReviewRange.contains(r, v) else { return false } }
        if let r = s.iso { guard let v = entry?.iso, ReviewRange.contains(r, v) else { return false } }
        if let r = s.zoom { guard let v = entry?.zoom, ReviewRange.contains(r, v) else { return false } }
        switch s.location {
        case .any: break
        case .with: if !facts.hasLocation { return false }
        case .without: if facts.hasLocation { return false }
        }
        if s.nearActive, let km = s.nearKm, let lat = s.nearLatitude, let lon = s.nearLongitude {
            guard let plat = facts.latitude, let plon = facts.longitude,
                  distanceKm(lat, lon, plat, plon) <= km else { return false }
        }
        if !s.sectors.isEmpty {
            guard let h = entry?.headingDeg, s.sectors.contains(ReviewSector.from(headingDeg: h)) else { return false }
        }
        if !s.tilts.isEmpty {
            guard let e = entry?.elevationDeg, s.tilts.contains(ReviewTilt.from(elevationDeg: e)) else { return false }
        }
        if !s.other.isEmpty {
            let ok = (s.other.contains(.edited) && entry?.edited == true) || (s.other.contains(.raw) && entry?.hasRaw == true)
            if !ok { return false }
        }
        return true
    }

    static func dateMatches(_ d: Date, _ s: ReviewFilterState, now: Date, calendar: Calendar) -> Bool {
        switch s.date {
        case .any: return true
        case .today: return calendar.isDate(d, inSameDayAs: now)
        case .week: return calendar.dateInterval(of: .weekOfYear, for: now)?.contains(d) ?? false
        case .month: return calendar.dateInterval(of: .month, for: now)?.contains(d) ?? false
        case .custom:
            if let from = s.from, d < calendar.startOfDay(for: from) { return false }
            if let to = s.to, let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)), d >= end { return false }
            return true
        }
    }

    /// Great-circle distance (km).
    static func distanceKm(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6371.0088, rad = Double.pi / 180
        let dLat = (lat2 - lat1) * rad, dLon = (lon2 - lon1) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * rad) * cos(lat2 * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, a.squareRoot()))
    }

    /// The ids shown, in the order chosen: `items` come newest first (as the library lists them).
    static func apply(_ items: [(facts: ReviewPhotoFacts, entry: ReviewIndexEntry?)], _ s: ReviewFilterState,
                      now: Date, calendar: Calendar = .current) -> [String] {
        let kept = items.filter { matches($0.facts, $0.entry, s, now: now, calendar: calendar) }
        let sorted = kept.sorted { a, b in
            let da = a.facts.date ?? .distantPast, db = b.facts.date ?? .distantPast
            return s.newestFirst ? da > db : da < db
        }
        return sorted.map(\.facts.id)
    }
}

// MARK: - Ranges

enum ReviewRange {
    /// A value inside a range, with a relative tolerance for the decimal text in the record (1/332 s written as 0.003012).
    static func contains(_ r: ClosedRange<Double>, _ v: Double) -> Bool {
        let tol = max(abs(r.lowerBound), abs(r.upperBound), 1e-9) * 1e-6
        return v >= r.lowerBound - tol && v <= r.upperBound + tol
    }

    /// The distinct values present, ascending (the slider's stops).
    static func stops(_ values: [Double?]) -> [Double] {
        var seen: [Double] = []
        for v in values.compactMap({ $0 }).sorted() where v.isFinite {
            if let last = seen.last, abs(v - last) <= max(abs(v), 1e-9) * 1e-6 { continue }
            seen.append(v)
        }
        return seen
    }

    /// The stop nearest to `value` (on a log scale for shutter times, which span 1/8000 s to 30 s).
    static func snap(_ value: Double, to stops: [Double], logarithmic: Bool = false) -> Double? {
        guard !stops.isEmpty else { return nil }
        func d(_ a: Double) -> Double {
            logarithmic && a > 0 && value > 0 ? abs(log(a) - log(value)) : abs(a - value)
        }
        return stops.min { d($0) < d($1) }
    }

    /// The index of the stop nearest to `value`.
    static func index(of value: Double, in stops: [Double]) -> Int {
        guard let s = snap(value, to: stops), let i = stops.firstIndex(of: s) else { return 0 }
        return i
    }

    /// A range from two handle positions (indices into `stops`, any order); nil when it covers every stop (no filter).
    static func range(_ a: Int, _ b: Int, stops: [Double]) -> ClosedRange<Double>? {
        guard !stops.isEmpty else { return nil }
        let lo = max(0, min(a, b)), hi = min(stops.count - 1, max(a, b))
        if lo == 0 && hi == stops.count - 1 { return nil }
        return stops[lo]...stops[hi]
    }
}

// MARK: - What the panel offers

/// The values present in the photos listed, with counts (only those are offered).
struct ReviewFacets: Equatable {
    var kinds: [(ReviewKind, Int)] = []
    var sessions: [(String, Int)] = []
    var framings: [(String, Int)] = []
    var configurations: [(String, Int)] = []
    var shutterStops: [Double] = []
    var isoStops: [Double] = []
    var zoomStops: [Double] = []
    var sectors: [(ReviewSector, Int)] = []
    var tilts: [(ReviewTilt, Int)] = []
    var scopeAims = 0
    var phoneAims = 0
    var withLocation = 0
    var withoutLocation = 0
    var edited = 0
    var raw = 0

    static func == (a: Self, b: Self) -> Bool {
        a.kinds.map(\.0) == b.kinds.map(\.0) && a.kinds.map(\.1) == b.kinds.map(\.1)
            && a.sessions.map(\.0) == b.sessions.map(\.0) && a.sessions.map(\.1) == b.sessions.map(\.1)
            && a.framings.map(\.0) == b.framings.map(\.0) && a.configurations.map(\.0) == b.configurations.map(\.0)
            && a.shutterStops == b.shutterStops && a.isoStops == b.isoStops && a.zoomStops == b.zoomStops
            && a.sectors.map(\.0) == b.sectors.map(\.0) && a.sectors.map(\.1) == b.sectors.map(\.1)
            && a.tilts.map(\.0) == b.tilts.map(\.0) && a.scopeAims == b.scopeAims && a.phoneAims == b.phoneAims
            && a.withLocation == b.withLocation && a.withoutLocation == b.withoutLocation
            && a.edited == b.edited && a.raw == b.raw
    }

    static func build(_ items: [(facts: ReviewPhotoFacts, entry: ReviewIndexEntry?)]) -> ReviewFacets {
        var f = ReviewFacets()
        var kinds: [ReviewKind: Int] = [:], sessions: [String: Int] = [:], framings: [String: Int] = [:]
        var configs: [String: Int] = [:], sectors: [ReviewSector: Int] = [:], tilts: [ReviewTilt: Int] = [:]
        for (facts, entry) in items {
            if facts.hasLocation { f.withLocation += 1 } else { f.withoutLocation += 1 }
            if let k = facts.kind(entry) { kinds[k, default: 0] += 1 }
            guard let e = entry else { continue }
            if let v = e.session { sessions[v, default: 0] += 1 }
            if let v = e.framing { framings[v, default: 0] += 1 }
            if let v = e.configuration { configs[v, default: 0] += 1 }
            if let h = e.headingDeg { sectors[ReviewSector.from(headingDeg: h), default: 0] += 1 }
            if let el = e.elevationDeg {
                tilts[ReviewTilt.from(elevationDeg: el), default: 0] += 1
                if e.aimSource == "scope" { f.scopeAims += 1 } else { f.phoneAims += 1 }
            }
            if e.edited { f.edited += 1 }
            if e.hasRaw { f.raw += 1 }
        }
        let entries = items.compactMap(\.entry)
        f.kinds = ReviewKind.allCases.compactMap { k in kinds[k].map { (k, $0) } }
        f.sessions = sorted(sessions)
        f.framings = sorted(framings)
        f.configurations = sorted(configs)
        f.sectors = ReviewSector.allCases.compactMap { s in sectors[s].map { (s, $0) } }
        f.tilts = ReviewTilt.allCases.compactMap { t in tilts[t].map { (t, $0) } }
        f.shutterStops = ReviewRange.stops(entries.map(\.shutter))
        f.isoStops = ReviewRange.stops(entries.map(\.iso))
        f.zoomStops = ReviewRange.stops(entries.map(\.zoom))
        return f
    }

    /// Names in the reader's order (accents ignored), each with its count.
    private static func sorted(_ d: [String: Int]) -> [(String, Int)] {
        d.sorted { ReviewSearch.normalise($0.key) < ReviewSearch.normalise($1.key) }.map { ($0.key, $0.value) }
    }
}

// MARK: - Index merge

enum ReviewIndexMerge {
    struct Plan: Equatable {
        /// Entries kept as they are.
        var kept: [String: ReviewIndexEntry]
        /// Photos to read (new, or changed since read), in the order listed (newest first).
        var toRead: [String]
        /// Entries dropped: their photos are no longer in the library.
        var dropped: Int
    }

    /// `listed`: the photos the library lists now, with their modification dates. `complete`: the list is the whole
    /// library (All photos), so an entry not in it belongs to a deleted photo; otherwise entries outside it are kept.
    static func plan(existing: [String: ReviewIndexEntry], listed: [(id: String, modified: Date?)], complete: Bool) -> Plan {
        var kept: [String: ReviewIndexEntry] = complete ? [:] : existing
        var toRead: [String] = []
        for item in listed {
            if let e = existing[item.id], sameDate(e.modified, item.modified) {
                kept[item.id] = e
            } else {
                kept[item.id] = nil
                toRead.append(item.id)
            }
        }
        let dropped = complete ? existing.keys.filter { kept[$0] == nil && !toRead.contains($0) }.count : 0
        return Plan(kept: kept, toRead: toRead, dropped: dropped)
    }

    /// Entries just read, added in.
    static func merged(_ kept: [String: ReviewIndexEntry], _ read: [ReviewIndexEntry]) -> [String: ReviewIndexEntry] {
        var out = kept
        for e in read { out[e.id] = e }
        return out
    }

    private static func sameDate(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (x?, y?): return abs(x.timeIntervalSince(y)) < 0.001
        default: return false
        }
    }
}

// MARK: - Selection

/// Select mode in the grid: started by a long-press, ended by Done; survives scrolling and filter changes (hidden
/// photos stay selected and are counted).
struct ReviewSelection: Equatable {
    private(set) var active = false
    private(set) var ids: Set<String> = []
    /// Selection order (Compare shows the photos in the order they were ticked).
    private(set) var order: [String] = []

    static let compareRange = 2...4

    mutating func begin(with id: String) {
        active = true
        ids = [id]
        order = [id]
    }

    /// ⋯ → Select photos (J1, build 13): select mode with nothing ticked yet, the same mode the long-press gives.
    mutating func beginEmpty() {
        active = true
        ids = []
        order = []
    }

    mutating func toggle(_ id: String) {
        guard active else { return }
        if ids.remove(id) != nil { order.removeAll { $0 == id } } else { ids.insert(id); order.append(id) }
    }

    /// Ticks every photo shown (others stay as they are).
    mutating func selectAll(_ visible: [String]) {
        for id in visible where !ids.contains(id) { ids.insert(id); order.append(id) }
    }

    mutating func selectNone() { ids = []; order = [] }

    mutating func end() { active = false; ids = []; order = [] }

    /// After a deletion or reload: drops ids no longer in the library.
    mutating func keep(only existing: Set<String>) {
        ids.formIntersection(existing)
        order.removeAll { !ids.contains($0) }
    }

    var count: Int { ids.count }
    func hidden(visible: Set<String>) -> Int { ids.subtracting(visible).count }
    func allSelected(_ visible: [String]) -> Bool { !visible.isEmpty && visible.allSatisfy(ids.contains) }
    var canCompare: Bool { Self.compareRange.contains(ids.count) }

    /// Delete acts only on photos justScope took (controller condition 2026-12-25): those, and how many are skipped.
    func deletable(appIDs: Set<String>) -> (ids: [String], skipped: Int) {
        let ok = order.filter(appIDs.contains)
        return (ok, ids.count - ok.count)
    }

    /// Flag/Reject on a selection: set when any selected photo lacks it, else clear it (a toggle for the group).
    static func newValue(marked: Int, of total: Int) -> Bool { marked < total }
}
