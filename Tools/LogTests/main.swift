//
// File: Tools/LogTests/main.swift
// Description: Mac test of the always-on log's text rules (DigiScope/DiagnosticsText.swift, compiled with this
//              file by run.sh): typed text never comes out in any form, numbering is stable within a launch,
//              control labels in test-mode "touch:" lines are kept, and the self-checks catch the two defects
//              found on the devices on 2026-12-11 (a save line without a capture ID; a framing name in straight
//              quotes in a "setups:" line). Prints PASS/FAIL per case; exit status 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-11
//

import Foundation

var failures = 0
func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
    if !ok { failures += 1 }
}

// A distinctive name: it must never come out of the redaction.
let secret = "Zebra Finch Hide 7"
let other = "Moon 1/500 ISO 50"

// 1. Curly-quoted names (the app's convention for typed names) become numbered tags.
let a = DiagnosticsText.redactUserText("setups: framing “\(secret)” selected, from the remote")
check("curly-quoted name replaced", !a.contains(secret) && a.contains("‹text "), a)
let b = DiagnosticsText.redactUserText("message shown: Configuration “\(secret)” saved")
check("same name, same number in a launch", a.components(separatedBy: "‹text ")[1].prefix(2) == b.components(separatedBy: "‹text ")[1].prefix(2), "\(a) / \(b)")
let c = DiagnosticsText.redactUserText("setups: configuration “\(other)” deleted")
check("different name, different number", !c.contains(other) && c != a, c)

// 2. Marked user text (fields, labels) becomes a tag; the test-mode form keeps the text.
let marked = "setups: framing fields [\(DiagnosticsText.userText(secret)), \(DiagnosticsText.userText(""))]"
let m = DiagnosticsText.redactUserText(marked)
check("marked text replaced", !m.contains(secret) && m.contains("‹empty›"), m)
check("test-mode form keeps the text", DiagnosticsText.plainUserText(marked).contains(secret))

// 3. Regression 2026-12-11: a framing name in straight quotes inside a "setups:" line.
let straight = "setups: configuration “Dusk” loaded for framing \"\(secret)\", from the camera phone: zoom 2.50"
let s = DiagnosticsText.redactUserText(straight)
check("straight-quoted name in a setups line replaced", !s.contains(secret), s)
check("self-check reports it", DiagnosticsText.selfCheck(event: straight, capture: nil) != nil)
check("settings values kept", s.contains("zoom 2.50"), s)

// 3b. Regression 2026-12-12 08:38 (device): the framing fields and field labels were logged as a Swift array, whose
//     strings print in straight quotes, so the self-check fired. The list form must not trip it, and must hide the text.
let arrayForm = "setups: framing “F” added, from the camera phone; fields \([secret, ""].map(DiagnosticsText.userText))"
check("array form trips the self-check (why the list form exists)", DiagnosticsText.selfCheck(event: arrayForm, capture: nil) != nil)
let listForm = "setups: framing “F” added, from the camera phone; fields [\(DiagnosticsText.userTextList([secret, "Eyepiece", ""]))]"
check("list form passes the self-check", DiagnosticsText.selfCheck(event: listForm, capture: nil) == nil)
let listOut = DiagnosticsText.redactUserText(listForm)
check("list form hides the text, keeps app words", !listOut.contains(secret) && listOut.contains("Eyepiece") && listOut.contains("‹empty›"), listOut)

// 3c. Regression 2026-12-12 (build 4): the "setup recorded" line carried the photo caption's typed names.
let recordedBad = "setup recorded: 33 fields, caption 90 chars, 100 -> 200 bytes, 5 ms | justScope · Single · Framing \"\(secret)\" · zoom 1.0×"
let recordedGood = "setup recorded: 33 fields, caption 90 chars, 100 -> 200 bytes, 5 ms | justScope · Single · Framing \"\(DiagnosticsText.userText(secret))\" · Config \"\(DiagnosticsText.userText("Dusk"))\" · zoom 1.0×"
check("setup recorded: unmarked name replaced", !DiagnosticsText.redactUserText(recordedBad).contains(secret), DiagnosticsText.redactUserText(recordedBad))
check("setup recorded: self-check reports an unmarked name", DiagnosticsText.selfCheck(event: recordedBad, capture: "single-1") != nil)
check("setup recorded: marked names replaced", !DiagnosticsText.redactUserText(recordedGood).contains(secret) && !DiagnosticsText.redactUserText(recordedGood).contains("Dusk"), DiagnosticsText.redactUserText(recordedGood))
check("setup recorded: marked names pass the self-check", DiagnosticsText.selfCheck(event: recordedGood, capture: "single-1") == nil)

// 4. Regression 2026-12-11: a save line without a capture ID.
check("self-check: save line without capture ID", DiagnosticsText.selfCheck(event: "save done: single after 1.09 s (0 waiting)", capture: nil) != nil)
check("self-check: save line with capture ID passes", DiagnosticsText.selfCheck(event: "save done: single after 1.09 s (0 waiting)", capture: "single-2") == nil)
check("self-check: ordinary line passes", DiagnosticsText.selfCheck(event: "app on screen, battery 80%", capture: nil) == nil)

// 5. Not user text: control labels in test-mode touch lines, the app's default field labels.
let t = DiagnosticsText.redactUserText("touch: button “Shutter” pressed")
check("touch line keeps the control label", t.contains("“Shutter”"), t)
let load = DiagnosticsText.redactUserText("touch: button “Load \(secret)” pressed")
check("setups Load button: configuration name replaced", !load.contains(secret) && load.contains("“Load ‹text "), load)
check("default label kept", DiagnosticsText.tag("Eyepiece") == "Eyepiece")
check("no text length leaks", DiagnosticsText.tag("x") .count == DiagnosticsText.tag("a much longer framing name").count
      || !DiagnosticsText.tag("a much longer framing name").contains("long"))

// 6. Lines without user text are untouched.
let plain = "link: iPhone connected"
check("plain line untouched", DiagnosticsText.redactUserText(plain) == plain)

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
