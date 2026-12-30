//
// File: Tools/ReviewMeasurements/ReviewFilterCheck/main.swift
// Description: Mac check of Review's choose-several and search-and-filter logic (DigiScope/Review/ReviewFilter.swift,
//              Design/Review-Select-And-Filter.md): search normalisation (Czech "zabradli" finds "Zábradlí"), the
//              kind from the record and from the name, the filter predicate section by section (AND across, OR
//              within), photos without a record, range snapping and stops, the facets offered, the index merge
//              (new / changed / deleted), persistence of the state, and the selection bookkeeping (hidden counts,
//              Compare 2–4, delete only justScope's own photos). Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/ReviewFilterCheck Tools/ReviewMeasurements/ReviewFilterCheck/main.swift \
//                     DigiScope/Review/ReviewFilter.swift   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
//

import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "PASS" : "FAIL") \(what)")
    if !ok { failures += 1 }
}

// MARK: Search
check(ReviewSearch.normalise("Zábradlí") == "zabradli", "normalise Zábradlí -> zabradli")
check(ReviewSearch.normalise("ŁÓDŹ Øre Straße") == "lodz ore strasse", "normalise ł ø ß")
check(ReviewSearch.words("  Jupiter   ZÁBRADLÍ ") == ["jupiter", "zabradli"], "search words")

// MARK: Kind
check(ReviewKind.from(name: "justScope_2026-12-17_2245_Jupiter-17-Dec_Lucky_014") == .lucky, "kind from name: Lucky")
check(ReviewKind.from(name: "TEST_justScope_2026-12-17_2245_Stack_003.HEIC") == .stack, "kind from TEST_ name with extension")
check(ReviewKind.from(name: "justScope_2026-12-17_2245_001") == .single, "kind from name without mode: Single")
check(ReviewKind.from(name: "justScope_2026-12-17_2245_Moon_HighSpeedBurst_002") == .burst, "HighSpeedBurst is Burst")
check(ReviewKind.from(name: "IMG_1234.HEIC") == nil, "not a justScope name: no kind")
check(ReviewKind.from(mode: "LongStack") == .stack && ReviewKind.from(mode: "StarTrails") == .starTrails, "kind from mode")

// MARK: Entries
let now = ISO8601DateFormatter().date(from: "2026-12-25T12:00:00Z")!
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!; cal.firstWeekday = 2
let a = ReviewIndexEntry.make(id: "A", modified: now, fileName: "x.HEIC", caption: "justScope · Stack 9 of 12",
                              fields: ["photoName": "justScope_2026-12-25_1100_Zabradli_Stack_001", "sessionName": "Zábradlí",
                                       "framingName": "Railing east", "configurationName": "Daylight 1x", "mode": "Stack",
                                       "exposureSeconds": "0.003012", "iso": "32", "zoom": "1", "aimHeadingDeg": "92.4",
                                       "aimElevationDeg": "3.5", "aimSource": "scope", "raw": "False"],
                              framingFields: ["Scope: Swarovski ATX 95", "Eyepiece: 25-70x"], edited: false, hasRaw: false)
let b = ReviewIndexEntry.make(id: "B", modified: now, fileName: "justScope_2026-12-20_2230_Lucky_004.HEIC", caption: nil,
                              fields: ["mode": "Lucky", "exposureSeconds": "0.5", "iso": "800", "zoom": "3",
                                       "aimHeadingDeg": "200", "aimElevationDeg": "40", "raw": "True"],
                              framingFields: [], edited: true, hasRaw: false)
check(a.hasRecord && a.kind == .stack && a.name == "justScope_2026-12-25_1100_Zabradli_Stack_001", "entry A from the record")
check(b.name == "justScope_2026-12-20_2230_Lucky_004" && b.hasRaw && b.edited, "entry B: name from the file, RAW from the record")
let noRecord = ReviewIndexEntry.make(id: "C", modified: nil, fileName: "IMG_0001.HEIC", caption: nil, fields: [:],
                                     framingFields: [], edited: false, hasRaw: false)
check(!noRecord.hasRecord && noRecord.kind == nil, "entry without a record")

let fa = ReviewPhotoFacts(id: "A", date: now.addingTimeInterval(-3600), latitude: 50.08, longitude: 14.42, flagged: true)
let fb = ReviewPhotoFacts(id: "B", date: now.addingTimeInterval(-5 * 86400), latitude: nil, longitude: nil, rejected: true)
let fc = ReviewPhotoFacts(id: "C", date: now.addingTimeInterval(-40 * 86400))
let items: [(facts: ReviewPhotoFacts, entry: ReviewIndexEntry?)] = [(fa, a), (fb, b), (fc, noRecord)]
func ids(_ s: ReviewFilterState) -> [String] { ReviewFilter.apply(items, s, now: now, calendar: cal) }

// MARK: Predicate
var s = ReviewFilterState()
check(!s.isActive && ids(s) == ["A", "B", "C"], "no filter: all, newest first")
s.newestFirst = false
check(!s.isActive && ids(s) == ["C", "B", "A"], "sort oldest first is not a filter")
s = ReviewFilterState(); s.search = "zabradli"
check(ids(s) == ["A"], "search: zabradli finds Zábradlí (session)")
s.search = "swarovski railing"
check(ids(s) == ["A"], "search: words AND, framing field text")
s.search = "swarovski lucky"
check(ids(s).isEmpty, "search: every word must match")
s = ReviewFilterState(); s.date = .today
check(ids(s) == ["A"], "date today")
s.date = .week
check(ids(s) == ["A"], "date this week (Mon 22 Dec – ): B on the 20th is outside")
s.date = .month
check(ids(s) == ["A", "B"], "date this month")
s.date = .custom; s.from = now.addingTimeInterval(-6 * 86400); s.to = now.addingTimeInterval(-5 * 86400)
check(ids(s) == ["B"], "date custom from–to (whole days)")
s = ReviewFilterState(); s.kinds = [.lucky, .stack]
check(ids(s) == ["A", "B"], "kind: OR within")
s.kinds = [.single]
check(ids(s).isEmpty, "kind: C has no justScope name, no kind")
s = ReviewFilterState(); s.marked = [.unmarked]
check(ids(s) == ["C"], "marked: unmarked")
s.marked = [.flagged, .rejected]
check(ids(s) == ["A", "B"], "marked: flagged OR rejected")
s = ReviewFilterState(); s.kinds = [.lucky, .stack]; s.marked = [.flagged]
check(ids(s) == ["A"], "kind AND marked")
s = ReviewFilterState(); s.sessions = ["Zábradlí"]
check(ids(s) == ["A"], "setup: session")
s = ReviewFilterState(); s.iso = 100...1600
check(ids(s) == ["B"], "exposure: ISO range")
s = ReviewFilterState(); s.shutter = 0.003012...0.003012
check(ids(s) == ["A"], "exposure: shutter at one stop (tolerance)")
s = ReviewFilterState(); s.location = .with
check(ids(s) == ["A"], "location: with")
s.location = .without
check(ids(s) == ["B", "C"], "location: without")
s = ReviewFilterState(); s.nearKm = 1; s.nearLatitude = 50.085; s.nearLongitude = 14.42
check(ids(s) == ["A"], "near here 1 km")
s.nearLatitude = 50.2
check(ids(s).isEmpty, "near here: 13 km away is outside 1 km")
s.nearKm = 20
check(ids(s) == ["A"], "near here 20 km")
s = ReviewFilterState(); s.sectors = [.e]
check(ids(s) == ["A"], "direction: E (92°)")
s.sectors = [.s]; s.tilts = [.up]
check(ids(s) == ["B"], "direction S and Up (200°, 40°)")
s = ReviewFilterState(); s.tilts = [.level]
check(ids(s) == ["A"], "tilt level (3.5°)")
s = ReviewFilterState(); s.other = [.edited]
check(ids(s) == ["B"], "other: edited")
s.other = [.raw, .edited]
check(ids(s) == ["B"], "other: RAW or edited")
check(ReviewSector.from(headingDeg: 359) == .n && ReviewSector.from(headingDeg: 22.4) == .n && ReviewSector.from(headingDeg: 22.6) == .ne
      && ReviewSector.from(headingDeg: -10) == .n && ReviewSector.from(headingDeg: 315) == .nw, "compass sectors")
check(ReviewTilt.from(elevationDeg: 10) == .level && ReviewTilt.from(elevationDeg: 10.1) == .up && ReviewTilt.from(elevationDeg: -11) == .down, "tilt bands")
check(abs(ReviewFilter.distanceKm(50, 14, 51, 14) - 111.2) < 0.5, "distance 1° of latitude ≈ 111 km")

// Not yet indexed: only date / marked / location
s = ReviewFilterState(); s.marked = [.rejected]
check(ReviewFilter.matches(fb, nil, s, now: now, calendar: cal), "not indexed: marked still filters")
s = ReviewFilterState(); s.search = "x"
check(!ReviewFilter.matches(fb, nil, s, now: now, calendar: cal), "not indexed: search does not match")

// MARK: State persistence and clear
s = ReviewFilterState(); s.search = "Žlutý"; s.kinds = [.lucky]; s.iso = 100...800; s.newestFirst = false; s.sectors = [.ne]
let back = ReviewFilterState.decoded(s.encoded())
check(back == s, "state round trip (JSON)")
check(s.activeSections == 4, "active sections counted (search, kind, exposure, direction): \(s.activeSections)")
s.clear()
check(!s.isActive && s.newestFirst == false, "clear keeps the sort")
check(ReviewFilterState.decoded(Data("garbage".utf8)) == nil, "unreadable state: nil (starts clear)")

// MARK: Ranges
let stops = ReviewRange.stops([0.5, nil, 0.003012, 0.5, 1 / 8000, 0.0030120001])
check(stops == [1 / 8000, 0.003012, 0.5], "stops: distinct, sorted, nils dropped: \(stops)")
check(ReviewRange.snap(0.004, to: stops, logarithmic: true) == 0.003012, "snap shutter (log)")
check(ReviewRange.snap(0.2, to: stops, logarithmic: true) == 0.5, "snap 1/5 s to 1/2 s on a log scale")
check(ReviewRange.snap(450, to: [100, 400, 800]) == 400, "snap ISO 450 -> 400")
check(ReviewRange.range(0, 2, stops: stops) == nil, "range over every stop: no filter")
check(ReviewRange.range(2, 1, stops: stops) == 0.003012...0.5, "range from handles in any order")
check(ReviewRange.index(of: 0.6, in: stops) == 2, "index of nearest stop")

// MARK: Facets
let facets = ReviewFacets.build(items)
check(facets.kinds.map(\.0) == [.stack, .lucky], "facets: kinds present only")
check(facets.sessions.map(\.0) == ["Zábradlí"] && facets.sessions.first?.1 == 1, "facets: sessions with counts")
check(facets.isoStops == [32, 800] && facets.zoomStops == [1, 3], "facets: stops")
check(facets.scopeAims == 1 && facets.phoneAims == 1, "facets: aim source counts (scope / phone camera)")
check(facets.withLocation == 1 && facets.withoutLocation == 2 && facets.edited == 1 && facets.raw == 1, "facets: location, edited, RAW")

// MARK: Index merge
let t0 = now, t1 = now.addingTimeInterval(60)
let existing = ["A": a, "B": b]
var plan = ReviewIndexMerge.plan(existing: existing, listed: [("N", t0), ("A", t0), ("B", t1)], complete: false)
check(plan.toRead == ["N", "B"] && plan.kept.keys.sorted() == ["A"] && plan.dropped == 0, "merge: new and changed read, unchanged kept")
plan = ReviewIndexMerge.plan(existing: existing, listed: [("A", t0)], complete: false)
check(plan.kept.keys.sorted() == ["A", "B"] && plan.toRead.isEmpty, "merge: partial list keeps the others")
plan = ReviewIndexMerge.plan(existing: existing, listed: [("A", t0)], complete: true)
check(plan.kept.keys.sorted() == ["A"] && plan.dropped == 1, "merge: whole library drops deleted photos")
let merged = ReviewIndexMerge.merged(plan.kept, [noRecord])
check(merged.keys.sorted() == ["A", "C"], "merge: read entries added")
let entryData = try? JSONEncoder().encode(merged)
check(entryData.flatMap { try? JSONDecoder().decode([String: ReviewIndexEntry].self, from: $0) } == merged, "index round trip (JSON)")

// MARK: Selection
var sel = ReviewSelection()
sel.toggle("A")
check(!sel.active && sel.count == 0, "toggle outside select mode does nothing")
sel.begin(with: "B")
check(sel.active && sel.count == 1, "long-press starts select mode with that photo")
sel.toggle("A"); sel.toggle("C")
check(sel.count == 3 && sel.canCompare, "3 selected: Compare allowed")
check(sel.hidden(visible: ["A"]) == 2, "hidden by the filter counted")
sel.toggle("C")
check(sel.count == 2 && sel.canCompare && sel.order == ["B", "A"], "untick; order kept for Compare")
sel.selectAll(["A", "B", "C", "D", "E"])
check(sel.count == 5 && !sel.canCompare && sel.allSelected(["A", "E"]), "select all shown; 5 is too many to compare")
let del = sel.deletable(appIDs: ["A", "B", "E"])
check(del.ids == ["B", "A", "E"] && del.skipped == 2, "delete only justScope's own photos, others counted as skipped")
sel.keep(only: ["A", "B"])
check(sel.count == 2 && sel.order == ["B", "A"], "after a deletion, only existing ids stay")
sel.selectNone()
check(sel.active && sel.count == 0 && !sel.canCompare, "select none stays in select mode")
sel.end()
check(!sel.active && sel.count == 0, "Done ends select mode and clears")
check(ReviewSelection.newValue(marked: 1, of: 3) && !ReviewSelection.newValue(marked: 3, of: 3), "flag a group: set unless all already")
// ⋯ → Select photos (J1): the same select mode, nothing ticked; taps then tick as after a long-press.
var menuSel = ReviewSelection()
menuSel.beginEmpty()
check(menuSel.active && menuSel.count == 0 && !menuSel.canCompare, "⋯ Select photos: select mode on, nothing ticked")
menuSel.toggle("A"); menuSel.toggle("B")
check(menuSel.count == 2 && menuSel.order == ["A", "B"] && menuSel.deletable(appIDs: ["A", "B"]).ids == ["A", "B"],
      "⋯ Select photos: two taps tick two, both deletable")
menuSel.end()
check(!menuSel.active && menuSel.count == 0, "⋯ Select photos: Done ends it")

print(failures == 0 ? "ReviewFilterCheck: all passed" : "ReviewFilterCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
