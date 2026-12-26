//
// File: Tools/ReviewMeasurements/ReviewTopBarCheck/main.swift
// Description: Mac check of the review module's top at 320 pt (operator 2026-12-25, iPhone 12 Display Zoom: "the tabs
//              seem to overlap in the photo review making them unreadable at some times"):
//              1. ReviewTopBarCheck (DigiScope/Review/ReviewTopBarCheck.swift) finds overlapping and off-screen items
//                 and passes a top that fits; hidden items are skipped; the log line says PASS or FAILED;
//              2. the source row's names, in every language of DigiScope/Localizable.xcstrings, fit a third of a
//                 320 pt row each on one line at the app's footnote size (13 pt; FitSegments may shrink to 75 % before
//                 it wraps, so one line at full size is the strict test), and the old long names ("justScope album",
//                 "All photos") are shown not to, which is what overlapped.
//              Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/ReviewTopBarCheck Tools/ReviewMeasurements/ReviewTopBarCheck/main.swift \
//                     DigiScope/Review/ReviewTopBarCheck.swift   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, review bar)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               device evidence): 1b, a Mac's title-bar toolbar items are not compared
//

import AppKit
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// 1. The overlap rules, on a 320 pt screen.
let screen = CGRect(x: 0, y: 0, width: 320, height: 693)
let fits: [(name: String, frame: CGRect)] = [
    ("Done", CGRect(x: 16, y: 50, width: 44, height: 44)), ("quick check", CGRect(x: 64, y: 50, width: 44, height: 44)),
    ("title", CGRect(x: 130, y: 55, width: 60, height: 22)), ("Compare", CGRect(x: 216, y: 50, width: 44, height: 44)),
    ("More", CGRect(x: 262, y: 50, width: 44, height: 44)), ("source row", CGRect(x: 8, y: 100, width: 304, height: 32)),
]
check("a top that fits: no problems", ReviewTopBarCheck.problems(fits, screen: screen).isEmpty, "\(ReviewTopBarCheck.problems(fits, screen: screen))")
check("its line says PASS", ReviewTopBarCheck.line(fits, screen: screen, state: "browsing", language: "cs").hasPrefix("review top bar check PASS"))
var overlap = fits
overlap[2].frame = CGRect(x: 100, y: 55, width: 130, height: 22)   // a long title under quick check and Compare
let p = ReviewTopBarCheck.problems(overlap, screen: screen)
check("a long title over its neighbours: both overlaps named", p.count == 2 && p.contains { $0.hasPrefix("quick check") && $0.contains("overlaps title") }
      && p.contains { $0.hasPrefix("title") && $0.contains("overlaps Compare") }, "\(p)")
check("its line says FAILED", ReviewTopBarCheck.line(overlap, screen: screen, state: "comparing", language: "de").hasPrefix("layout self-check FAILED: review top bar:"))
var outside = fits
outside[4].frame = CGRect(x: 300, y: 50, width: 44, height: 44)
check("an item past the right edge: named", ReviewTopBarCheck.problems(outside, screen: screen).contains { $0.hasPrefix("More") && $0.contains("outside the screen") })
var hidden = fits
hidden[1].frame = .zero
hidden.append(("Cancel", .zero))
check("hidden items are skipped", ReviewTopBarCheck.problems(hidden, screen: screen).isEmpty)
var touching = fits
touching[3].frame = CGRect(x: 218.4, y: 50, width: 44, height: 44)   // 0.4 pt into More: rounding, not an overlap
check("a 0.4 pt touch is not an overlap", ReviewTopBarCheck.problems(touching, screen: screen).isEmpty)

// 1b. A Mac (Mac remote device run 2026-12-26 08:08, Review opened from the remote, 1280 pt window): the title-bar
// toolbar items each report a frame in their own host view, so they "overlapped" (Done 0–45, quick check 0–30, More
// 8–56) while the screenshot showed them apart. With toolbarApart only the content items are compared.
let mac = CGRect(x: 0, y: 0, width: 1280, height: 748)
let macItems: [(name: String, frame: CGRect)] = [
    ("Done", CGRect(x: 0, y: 0, width: 45, height: 30)), ("quick check", CGRect(x: 0, y: 0, width: 30, height: 30)),
    ("More", CGRect(x: 8, y: 0, width: 48, height: 30)), ("source row", CGRect(x: 8, y: 52, width: 1264, height: 32)),
]
check("Mac: the device run's frames compared as one space fail (what the log said)",
      ReviewTopBarCheck.line(macItems, screen: mac, state: "browsing, with quick check", language: "en").hasPrefix("layout self-check FAILED"))
let macLine = ReviewTopBarCheck.line(macItems, screen: mac, state: "browsing, with quick check", language: "en", toolbarApart: true)
check("Mac: toolbar items left to macOS, the source row checked: PASS", macLine.hasPrefix("review top bar check PASS: source row fit 1280 pt")
      && macLine.contains("toolbar by macOS, not compared"), macLine)
var macWide = macItems
macWide[3].frame = CGRect(x: 8, y: 52, width: 1300, height: 32)
check("Mac: a source row past the window's edge still fails", ReviewTopBarCheck.line(macWide, screen: mac, state: "browsing", language: "en",
      toolbarApart: true).hasPrefix("layout self-check FAILED"))
check("iPhone/iPad unchanged: every item compared", ReviewTopBarCheck.comparable(fits, toolbarApart: false).count == fits.count)

// 2. The source names in every language fit a third of the 320 pt row (8 pt padding each side, 2 pt inside, 8 pt label padding).
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let catalog = root.appendingPathComponent("DigiScope/Localizable.xcstrings")
let strings = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: catalog))) as? [String: Any])?["strings"] as? [String: Any] ?? [:]
func shown(_ key: String) -> [String: String] {
    var out = ["en": key]
    if let locs = (strings[key] as? [String: Any])?["localizations"] as? [String: Any] {
        for (lang, v) in locs { if let s = ((v as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String { out[lang] = s } }
    }
    return out
}
let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
func width(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }
let third: CGFloat = (320 - 16 - 4) / 3 - 8
check("catalog read", !strings.isEmpty, catalog.path)
var langs = Set<String>()
for key in ["Recent", "justScope", "All"] {
    let names = shown(key)
    langs.formUnion(names.keys)
    for (lang, text) in names.sorted(by: { $0.key < $1.key }) {
        check(String(format: "\"%@\" (%@) fits a third of the row on one line: %.0f of %.0f pt", text, lang, width(text), third), width(text) <= third)
    }
}
check("every language checked (en, cs, de, pt-PT)", langs.isSuperset(of: ["en", "cs", "de", "pt-PT"]), "\(langs)")
// The names they replace, in the system control's equal thirds, were cut (what the operator saw).
for name in ["justScope album", "Album justScope", "Todas as fotografias"] {
    check(String(format: "the old name \"%@\" (%.0f pt) did not fit a third (%.0f pt)", name, width(name), third), width(name) > third)
}

print(failures == 0 ? "ReviewTopBarCheck: all passed" : "ReviewTopBarCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
