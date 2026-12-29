//
// File: Tools/ReviewMeasurements/SessionLogCheck/main.swift
// Description: Mac check of Review's session log (DigiScope/Review/SessionLog.swift, plan E18): CSV columns, quoting,
//              numbers with a point, oldest first, no location when the photo has none, the summary's counts and the
//              file name.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E18)
// Created: 2026-12-27
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): the last "Scope mode" column (E23)
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

let t0 = Date(timeIntervalSince1970: 1_767_000_000)   // 2025-12-29 09:20:00 UTC
var a = SessionLogRow(date: t0.addingTimeInterval(120), fileName: "justScope_b.heic", session: "Dawn", framing: "Railing, east",
                      configuration: "Birds", mode: "Single", flagged: true, latitude: 38.690831, longitude: -9.216671,
                      elevationDeg: 12.34, headingDeg: 271.0, scopeMode: "No scope")
let b = SessionLogRow(date: t0, fileName: "justScope_a.heic", session: "Dawn", framing: nil, configuration: "He said \"hi\"",
                      mode: "Burst", rejected: true)
let c = SessionLogRow(date: nil, fileName: "no-date.jpg")

let forced = NSError(domain: "sentinel-provider", code: 17,
                     userInfo: [NSLocalizedDescriptionKey: "sentinel-private-name.csv"])
check("share failure exposes only a count and fixed code",
      SessionLog.shareResult(fileCount: 2, completed: false, error: forced) == "share FAILED: 2 file(s) [SHARE_FAILED]")
check("write failure uses a fixed code", SessionLog.writeFailure(photoCount: 3) == "select: session log FAILED: 3 photo(s) [SESSION_LOG_NOT_WRITTEN]")
check("share completion omits destination", SessionLog.shareResult(fileCount: 2, completed: true, error: nil) == "share 2 file(s): done")

for separator in ["\r", "\n", "\r\n"] {
    let pasted = "first" + separator + "second"
    check("pasted two-line session is one quoted cell", SessionLog.field(pasted) == "\"" + pasted + "\"")
}

let csv = SessionLog.csv([a, c, b])
let lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
check("header first, Scope mode last (E23)", lines.first == "Time (UTC),File,Session,Framing,Configuration,Mode,Marked,Latitude,Longitude,Elevation angle (deg),Bearing (deg),Scope mode",
      lines.first ?? "")
check("one row per photo", lines.count == 4, "\(lines.count)")
check("oldest first, no date last", lines[1].contains("justScope_a") && lines[2].contains("justScope_b") && lines[3].contains("no-date"))
check("time in UTC ISO 8601", lines[1].hasPrefix("2025-12-29T09:20:00Z,"), lines[1])
check("a comma is quoted", lines[2].contains("\"Railing, east\""), lines[2])
check("quotes are doubled", lines[1].contains("\"He said \"\"hi\"\"\""), lines[1])
check("marked flagged / rejected", lines[2].contains(",flagged,") && lines[1].contains(",rejected,"))
check("numbers with a point, trailing zeros dropped; the scope mode last", lines[2].hasSuffix(",38.690831,-9.216671,12.3,271,No scope"), lines[2])
check("no location and no scope mode when the photo has none", lines[1].hasSuffix(",,,,,"), lines[1])
check("number never uses a comma", SessionLog.number(1234.5, digits: 1) == "1234.5")
check("CRLF line ends (RFC 4180)", csv.hasSuffix("\r\n") && csv.contains("\r\n"))

let text = SessionLog.summary([a, b, c])
let tl = text.components(separatedBy: "\n")
check("summary title and count", tl[0] == "justScope session log" && tl[1] == "3 photos", text)
check("summary span", tl[2] == "From 2025-12-29T09:20:00Z to 2025-12-29T09:22:00Z", tl[2])
check("summary flagged count", tl[3] == "Flagged: 1", tl[3])
check("summary explains the grid estimate", tl[4] == "Estimated places (0.001° grid): 1", tl[4])
check("nearby points can cross grid boundaries", SessionLog.placeCount([
    SessionLogRow(latitude: 49.00049, longitude: 14), SessionLogRow(latitude: 49.00051, longitude: 14)
]) == 2)
check("summary line has the place and bearing", text.contains("38.69083, -9.21667 · bearing 271° · elevation 12°"), text)
let none = SessionLog.summary([b])
check("no place: says why", none.contains("Photos with a place: none"), none)
a.latitude = 38.6902   // about 10 m away: the same place
check("points in one grid cell count once", SessionLog.placeCount([a, SessionLogRow(latitude: 38.6903, longitude: -9.2168)]) == 1)
check("file name from the first photo's UTC time", SessionLog.baseName([a, b], now: Date()) == "justScope-log-20251229-0920",
      SessionLog.baseName([a, b], now: Date()))
check("empty list: header only", SessionLog.csv([]) == SessionLog.header.joined(separator: ",") + "\r\n")

print(failures == 0 ? "SessionLogCheck: all passed" : "SessionLogCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
