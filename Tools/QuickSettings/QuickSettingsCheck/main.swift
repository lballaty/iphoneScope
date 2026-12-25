//
// File: Tools/QuickSettings/QuickSettingsCheck/main.swift
// Description: Checks the Settings button's quick choice (DigiScope/QuickSettings.swift) on a Mac: nothing pinned gives
//              the most recent; pinned ones come first and the most recent fill the rest; all five can be pinned; a
//              sixth pin is refused; names that no longer exist are left out; the rest of the library fills an
//              otherwise short list; loading moves a name to the front of the recent list; a rename follows. Exit 1 on
//              any failure.
//              Build: xcrun swiftc -o /tmp/QuickSettingsCheck Tools/QuickSettings/QuickSettingsCheck/main.swift \
//                     DigiScope/QuickSettings.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func names(_ l: [(name: String, source: QuickSettings.Source)]) -> [String] { l.map(\.name) }

let all = ["Birds", "Moon", "Night", "Planets", "Stars", "Sun filter", "Video"]

var l = QuickSettings.list(pinned: [], recent: ["Moon", "Birds"], all: all)
check("nothing pinned: the most recent first", names(l).prefix(2) == ["Moon", "Birds"], "\(names(l))")
check("nothing pinned: filled to five from the library", names(l) == ["Moon", "Birds", "Night", "Planets", "Stars"], "\(names(l))")
check("sources say why", l.map(\.source) == [.recent, .recent, .other, .other, .other], "\(l.map(\.source))")

l = QuickSettings.list(pinned: ["Stars", "Video"], recent: ["Moon", "Video", "Birds", "Night", "Sun filter"], all: all)
check("two pinned, then the three most recent (a pinned recent not twice)",
      names(l) == ["Stars", "Video", "Moon", "Birds", "Night"], "\(names(l))")

let five = ["Video", "Sun filter", "Stars", "Planets", "Night"]
l = QuickSettings.list(pinned: five, recent: ["Moon", "Birds"], all: all)
check("all five pinned: only the pinned, in pin order", names(l) == five && l.allSatisfy { $0.source == .pinned }, "\(names(l))")

check("a sixth pin is refused", QuickSettings.pinned("Moon", pin: true, in: five) == nil)
check("unpinning frees a place", QuickSettings.pinned("Stars", pin: false, in: five) == ["Video", "Sun filter", "Planets", "Night"])
check("pinning twice keeps one", QuickSettings.pinned("Moon", pin: true, in: ["Moon"]) == ["Moon"])

l = QuickSettings.list(pinned: ["Deleted"], recent: ["Gone", "Moon"], all: all)
check("names no longer saved are left out", !names(l).contains("Deleted") && !names(l).contains("Gone") && names(l).first == "Moon", "\(names(l))")

l = QuickSettings.list(pinned: [], recent: [], all: ["Only"])
check("a library of one gives one", names(l) == ["Only"], "\(names(l))")
check("an empty library gives none", QuickSettings.list(pinned: ["X"], recent: ["Y"], all: []).isEmpty)

check("loading moves to the front", QuickSettings.recent(after: "Birds", in: ["Moon", "Birds", "Night"]) == ["Birds", "Moon", "Night"])
let long = (1...12).map { "C\($0)" }
check("the recent list keeps ten", QuickSettings.recent(after: "New", in: long).count == QuickSettings.recentKept)
check("a rename follows in the lists", QuickSettings.renamed(["Moon", "Birds"], from: "Birds", to: "Birds, dawn") == ["Moon", "Birds, dawn"])

print(failures == 0 ? "QuickSettingsCheck: all passed" : "QuickSettingsCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
