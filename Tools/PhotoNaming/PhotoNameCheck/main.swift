//
// File: Tools/PhotoNaming/PhotoNameCheck/main.swift
// Description: Checks the photo name pattern (DigiScope/PhotoNamePattern.swift) on a Mac: the full name, test names,
//              session names with spaces, refused characters, accents and great length, the daily number, the
//              albums, and that the log form never contains the typed session name. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/PhotoNameCheck Tools/PhotoNaming/PhotoNameCheck/main.swift \
//                     DigiScope/PhotoNamePattern.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
// Created: 2026-12-17
//

import Foundation

var failures = 0
func check(_ label: String, _ got: String, _ want: String) {
    if got == want { print("PASS \(label): \(got)") } else { print("FAIL \(label): got \(got), want \(want)"); failures += 1 }
}
func check(_ label: String, _ ok: Bool, _ detail: String) {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail)"); failures += 1 }
}

let utc = TimeZone(identifier: "UTC")!
// 2026-12-17 22:45:30 UTC
let date = Date(timeIntervalSince1970: 1_797_547_530)
check("plain name", PhotoNamePattern.name(date: date, timeZone: utc, session: "", mode: "Single", number: 7, test: false),
      "justScope_2026-12-17_2245_Single_007")
check("session and mode", PhotoNamePattern.name(date: date, timeZone: utc, session: "Jupiter 17 Dec", mode: "Lucky", number: 14, test: false),
      "justScope_2026-12-17_2245_Jupiter-17-Dec_Lucky_014")
check("test name", PhotoNamePattern.name(date: date, timeZone: utc, session: "", mode: nil, number: 1, test: true),
      "TEST_justScope_2026-12-17_2245_001")
check("time zone", PhotoNamePattern.name(date: date, timeZone: TimeZone(identifier: "Europe/Lisbon")!, session: "", mode: nil, number: 1, test: false),
      "justScope_2026-12-17_2245_001")
check("refused characters", PhotoNamePattern.sessionPart("  a/b:c*d?\"e<f>g|h_i.j  "), "abcdefghij")
check("spaces collapse", PhotoNamePattern.sessionPart("Moon   -  rise"), "Moon-rise")
check("accents kept", PhotoNamePattern.sessionPart("Měsíc nad Lisabonem"), "Měsíc-nad-Lisabonem")
let long = PhotoNamePattern.sessionPart(String(repeating: "word ", count: 20))
check("long session cut", long.count <= PhotoNamePattern.maxSessionLength && !long.hasSuffix("-"), "\(long.count) characters: \(long)")
check("only refused characters", PhotoNamePattern.name(date: date, timeZone: utc, session: "///", mode: "Burst", number: 2, test: false),
      "justScope_2026-12-17_2245_Burst_002")
check("first number of a day", "\(PhotoNamePattern.nextNumber(stored: nil, today: "2026-12-17").number)", "1")
check("next number", "\(PhotoNamePattern.nextNumber(stored: "2026-12-17 41", today: "2026-12-17").number)", "42")
check("new day starts at 1", "\(PhotoNamePattern.nextNumber(stored: "2026-12-16 41", today: "2026-12-17").number)", "1")
check("unreadable counter starts at 1", "\(PhotoNamePattern.nextNumber(stored: "garbage", today: "2026-12-17").number)", "1")
check("album without session", PhotoNamePattern.album(session: " ", test: false), "justScope")
check("album with session", PhotoNamePattern.album(session: "Jupiter 17 Dec", test: false), "justScope – Jupiter 17 Dec")
check("test album", PhotoNamePattern.album(session: "Jupiter", test: true), "justScope Tests")
// Review's "justScope album" covers every album the app files into (2026-12-17 defect: it opened only "justScope").
for title in [PhotoNamePattern.album(session: "", test: false), PhotoNamePattern.album(session: "Jupiter 17 Dec", test: false),
              PhotoNamePattern.album(session: "x", test: true)] {
    check("app album \(title)", PhotoNamePattern.isAppAlbum(title), "not taken as an app album")
}
for title in ["justScoped", "Holiday", "My justScope", "justScope-old", nil] as [String?] {
    check("not an app album: \(title ?? "untitled")", !PhotoNamePattern.isAppAlbum(title), "taken as an app album")
}
check("test name recognised", PhotoNamePattern.isTestName("TEST_justScope_2026-12-17_2245_001"), "not recognised")
check("real name not a test", !PhotoNamePattern.isTestName("justScope_2026-12-17_2245_001"), "taken for a test name")
let named = PhotoNamePattern.name(date: date, timeZone: utc, session: "Secret Place", mode: "Single", number: 3, test: false)
let logged = PhotoNamePattern.logText(named, session: "Secret Place")
check("log form hides the session", !logged.contains("Secret") && logged.contains("‹session›"), logged)

print(failures == 0 ? "PhotoNameCheck: all passed" : "PhotoNameCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
