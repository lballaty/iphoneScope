//
// File: Tools/FocusBracket/FocusBracketCheck/main.swift
// Description: Mac check of the focus bracket and the bracket setting's new fields (build 13 E14/E3;
//              DigiScope/FocusBracket.swift, DigiScope/Bracketing.swift, DigiScope/SetupRecord.swift): lens positions
//              near to far around the focus now on the lens's own stops, the window sliding back inside at both ends,
//              Scope's small and No scope's wider steps, 9 wide steps; the check of where the lens went; the one
//              Bracket menu (exposure or focus, never both), the JSON an older build sends and reads, the saved
//              settings; the focus bracket's and the merged bracket's captions and record fields. Exit 0 = all pass.
//              Build and run (from the repo root): zsh Tools/run-mac-checks.sh FocusBracketCheck
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E14)
// Created: 2026-12-31
//

import Foundation

setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func gate(_ ok: Bool, _ text: String) {
    print("\(ok ? "PASS" : "FAIL") \(text)")
    if !ok { failures += 1 }
}
func stops(_ p: [Double]) -> [Int] { p.map { Int(($0 * 255).rounded()) } }
func onGrid(_ p: [Double]) -> Bool { p.allSatisfy { abs($0 * 255 - ($0 * 255).rounded()) < 1e-6 } }

// MARK: Lens positions

let scopeStep = FocusBracket.step(scope: true), freeStep = FocusBracket.step(scope: false)
gate(abs(scopeStep - 3.0 / 255) < 1e-9 && abs(freeStep - 10.0 / 255) < 1e-9,
     String(format: "steps: Scope %.4f (3 of 255), No scope %.4f (10 of 255)", scopeStep, freeStep))

var p = FocusBracket.plan(shots: 5, current: 128.0 / 255, step: scopeStep)
gate(stops(p) == [122, 125, 128, 131, 134] && onGrid(p), "Scope 5 photos around 128/255: \(stops(p))")
p = FocusBracket.plan(shots: 3, current: 0.5, step: freeStep)
gate(stops(p) == [118, 128, 138] && p == p.sorted(), "No scope 3 photos around 0.5, near to far: \(stops(p))")
p = FocusBracket.plan(shots: 5, current: 1.0, step: scopeStep)
gate(stops(p) == [243, 246, 249, 252, 255], "at infinity (1.0) the window slides nearer, same step: \(stops(p))")
p = FocusBracket.plan(shots: 9, current: 0.01, step: freeStep)
gate(stops(p) == [0, 10, 20, 30, 40, 50, 60, 70, 80], "at the nearest the window slides farther: \(stops(p))")
p = FocusBracket.plan(shots: 9, current: 0.5, step: freeStep)
gate(p.count == 9 && Set(p).count == 9 && p.first! >= 0 && p.last! <= 1 && stops(p)[4] == 128,
     "9 wide steps centred: \(stops(p))")
p = FocusBracket.plan(shots: 9, current: 0.5, step: 0.2)
gate(p.count == 9 && p.first == 0 && p.last == 1, "9 steps that cannot fit spread over the whole travel: \(p.map { String(format: "%.3f", $0) })")
p = FocusBracket.plan(shots: 5, current: 0.4, step: 0.04, grid: nil)
gate(p == [0.32, 0.36, 0.4, 0.44, 0.48], "continuous travel (Android's diopters) without the iPhone's stops: \(p)")

// MARK: Where the lens went

let ok = [FocusBracket.Taken(index: 1, asked: 0.4, reached: 0.401), FocusBracket.Taken(index: 2, asked: 0.44, reached: 0.443)]
gate(FocusBracket.check(ok) == nil, "lens within 1.5 stops of every asked position: as asked")
let refused = [FocusBracket.Taken(index: 1, asked: 0.4, reached: 0.9)]
gate(FocusBracket.check(refused)?.contains("photo 1") ?? false, "a lens that stayed elsewhere: \(FocusBracket.check(refused) ?? "nil")")
gate(FocusBracket.check([FocusBracket.Taken(index: 1, asked: 0.4, reached: nil)]) != nil, "a lens position never reported fails")
let line = FocusBracket.shotLine(id: "F00000001", ok[0], of: 2, settleMs: 84)
gate(line == "focus bracket F00000001: photo 1 of 2, lens asked 0.400, reached 0.401 (ok) after 84 ms [FOCUS_BRACKET]", "photo line: \(line)")
let plan = FocusBracket.planLine(id: "F00000001", current: 0.5, step: freeStep, positions: [0.4, 0.5], camera: "main lens", scope: false)
gate(plan.contains("step 0.0392 (10 of 255, No scope)") && plan.contains("positions 0.400 0.500") && plan.hasSuffix("[FOCUS_BRACKET]"), "plan line: \(plan)")
gate(FocusBracket.newId().hasPrefix("F") && FocusBracket.newId().count == 9 && Bracketing.newId().hasPrefix("B"), "ids: F… for focus, B… for exposure")

// MARK: The setting: one menu, never both kinds, old and new JSON

var b = BracketSettings(shots: 3, stepThirds: 3, merge: true)
gate(b.mergesExposures && b.summary == "3 photos, 1 EV steps (0, -1, +1), merge on", "exposure bracket with Merge: \(b.summary)")
let focus = b.choosing(menu: -5)
gate(focus.isFocusOn && !focus.isOn && focus.focusShots == 5 && focus.merge == true && focus.stepThirds == 3 && focus.summary == "focus 5 photos",
     "choosing Focus 5 turns the exposure bracket off, keeps Step and Merge: \(focus)")
let back = focus.choosing(menu: 5)
gate(back.isOn && back.shots == 5 && !back.isFocusOn && back.mergesExposures, "choosing 5 photos turns the focus bracket off: \(back)")
gate(BracketSettings(shots: 5, stepThirds: 3, merge: nil, focusShots: 9).clamped == BracketSettings(shots: 0, stepThirds: 3, merge: nil, focusShots: 9),
     "both asked: the focus bracket wins, shots 0 (an older camera phone reads it as off)")
gate(BracketSettings(shots: 0, focusShots: 7).clamped.focusShots == 5 || BracketSettings(shots: 0, focusShots: 7).clamped.focusShots == 9,
     "an unknown focus count reads as the nearest offered")
gate(BracketSettings(shots: 0, focusShots: 1).clamped.focusShots == nil, "a focus count under 3 is off")
gate(BracketSettings.off.menuValue == 0 && b.menuValue == 3 && focus.menuValue == -5, "menu values: off 0, exposure 3, focus -5")
gate(BracketSettings(shots: 3, merge: false).clamped.merge == nil, "Merge off is stored as absent")

let dec = JSONDecoder(), enc = JSONEncoder()
enc.outputFormatting = .sortedKeys
let old = try! dec.decode(BracketSettings.self, from: Data(#"{"shots":3,"stepThirds":2}"#.utf8))
gate(old == BracketSettings(shots: 3, stepThirds: 2) && old.merge == nil && old.focusShots == nil, "an older build's JSON decodes (no merge, no focus)")
let newJSON = String(data: try! enc.encode(focus), encoding: .utf8)!
gate(newJSON == #"{"focusShots":5,"merge":true,"shots":0,"stepThirds":3}"#, "the new fields on the wire: \(newJSON)")
let offJSON = String(data: try! enc.encode(BracketSettings.off), encoding: .utf8)!
gate(offJSON == #"{"shots":0,"stepThirds":3}"#, "off sends only the old keys: \(offJSON)")
// An older build's decoder: the two fields it knows.
struct OldBracket: Codable, Equatable { var shots: Int; var stepThirds: Int }
let seenByOld = try! dec.decode(OldBracket.self, from: Data(newJSON.utf8))
gate(seenByOld == OldBracket(shots: 0, stepThirds: 3), "an older camera phone reads a focus bracket as off (shots 0)")

// MARK: Records and captions

var r = SetupRecord()
r.appVersion = "1.1.0"; r.appBuild = "13"; r.exposureSeconds = 1.0 / 250; r.iso = 100
r.mode = .focusBracket; r.bracketId = "F12345678"; r.bracketIndex = 2; r.bracketCount = 5
r.focusBracketLens = 0.612; r.focusBracketStep = 0.0118; r.lensPosition = 0.6118
let fields = Dictionary(r.fields, uniquingKeysWith: { a, _ in a })
gate(r.caption.hasPrefix("justScope · Focus bracket 2 of 5, lens 0.612 · 1/250 s ISO 100"), "focus bracket caption: \(r.caption)")
gate(fields["mode"] == "FocusBracket" && fields["bracketId"] == "F12345678" && fields["focusBracketLens"] == "0.612"
     && fields["focusBracketStep"] == "0.0118" && fields["lensPosition"] == "0.6118",
     "focus bracket fields: mode, id, asked lens, step, reached lens")
var m = SetupRecord()
m.mode = .mergedBracket; m.bracketId = "B1A2B3C4D"; m.bracketCount = 3
gate(m.caption.hasPrefix("justScope · Merged bracket of 3 (B1A2B3C4D)"), "merged bracket caption: \(m.caption)")

print(failures == 0 ? "FocusBracketCheck: all gates passed" : "FocusBracketCheck: \(failures) gate(s) FAILED")
exit(failures == 0 ? 0 : 1)
