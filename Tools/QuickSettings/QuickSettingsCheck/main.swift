//
// File: Tools/QuickSettings/QuickSettingsCheck/main.swift
// Description: Checks the Settings button's quick choice (DigiScope/QuickSettings.swift) on a Mac: nothing pinned gives
//              the most recent; pinned ones come first and the most recent fill the rest; all five can be pinned; a
//              sixth pin is refused; names that no longer exist are left out; the rest of the library fills an
//              otherwise short list; loading moves a name to the front of the recent list; a rename follows. The
//              shutter hold's presets: pinned first, then the ready-made ones the phone has (in their fixed order),
//              then recent, each once, ten at most, renamed or deleted ready-made ones not offered as ready-made.
//              Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/QuickSettingsCheck Tools/QuickSettings/QuickSettingsCheck/main.swift \
//                     DigiScope/QuickSettings.swift DigiScope/ReadyMadeConfigurations.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter hold's presets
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

// The shutter hold's presets (QuickSettings.presets, Design/Press-And-Hold.md).
func pnames(_ l: [(name: String, source: QuickSettings.PresetSource)]) -> [String] { l.map(\.name) }
let library = ["Action", "Birds", "Moon", "Night scene", "Planets", "Stars", "Sun filter", "Video"]
let ready = ["Action": "action", "Moon": "moon", "Planets": "planets", "Stars": "stars", "Night scene": "nightScene"]
var p = QuickSettings.presets(pinned: ["Video", "Moon"], recent: ["Birds", "Stars", "Sun filter"], all: library, readyMade: ready)
check("presets: pinned first, in pin order", pnames(p).prefix(2) == ["Video", "Moon"], "\(pnames(p))")
check("presets: then the ready-made in their order, a pinned one not twice",
      pnames(p) == ["Video", "Moon", "Action", "Planets", "Stars", "Night scene", "Birds", "Sun filter"], "\(pnames(p))")
check("presets: sources say why", p.map(\.source) == [.pinned, .pinned, .readyMade, .readyMade, .readyMade, .readyMade, .recent, .recent],
      "\(p.map(\.source))")
check("presets: a recent one already listed comes once", pnames(p).filter { $0 == "Stars" }.count == 1)

p = QuickSettings.presets(pinned: [], recent: [], all: ["Birds"], readyMade: [:])
check("presets: no pins, no ready-made, nothing recent gives none (only All settings…)", p.isEmpty, "\(pnames(p))")

// A ready-made one the user renamed is the user's own (no id): not offered as ready-made. A deleted one is gone.
p = QuickSettings.presets(pinned: [], recent: ["Gone"], all: ["Action", "My moon"], readyMade: ["Action": "action"])
check("presets: renamed and deleted ready-made ones are not offered", pnames(p) == ["Action"], "\(pnames(p))")

let many = (1...8).map { "U\($0)" }
p = QuickSettings.presets(pinned: Array(many.prefix(5)), recent: Array(many.suffix(3)), all: many + library, readyMade: ready)
// Meteors and Aurora (build 12) come after the night ones; with five pins and all seven ready-made, the list stops at ten.
let ready7 = ready.merging(["Meteors": "meteors", "Aurora": "aurora"]) { a, _ in a }
p = QuickSettings.presets(pinned: [], recent: [], all: library + ["Meteors", "Aurora"], readyMade: ready7)
check("presets: Meteors and Aurora after the night ones",
      pnames(p) == ["Action", "Moon", "Planets", "Stars", "Night scene", "Meteors", "Aurora"], "\(pnames(p))")
p = QuickSettings.presets(pinned: Array(many.prefix(5)), recent: [], all: many + library + ["Meteors", "Aurora"], readyMade: ready7)
check("presets: five pins and seven ready-made stop at ten", p.count == QuickSettings.presetMax && pnames(p).last == "Night scene",
      "\(pnames(p))")
p = QuickSettings.presets(pinned: Array(many.prefix(5)), recent: Array(many.suffix(3)), all: many + library, readyMade: ready)
check("presets: ten at most", p.count == QuickSettings.presetMax && pnames(p).suffix(5) == ["Action", "Moon", "Planets", "Stars", "Night scene"],
      "\(pnames(p))")
p = QuickSettings.presets(pinned: many, recent: [], all: many, readyMade: [:])
check("presets: no more than five pinned taken (as the quick choice)", p.filter { $0.source == .pinned }.count == QuickSettings.count,
      "\(pnames(p))")

print(failures == 0 ? "QuickSettingsCheck: all passed" : "QuickSettingsCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
