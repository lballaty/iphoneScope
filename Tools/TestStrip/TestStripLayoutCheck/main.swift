// File: Tools/TestStrip/TestStripLayoutCheck/main.swift
// Description: Mac check of the diagnostics test strip's geometry (DigiScope/TestStripLayout.swift, compiled as it is):
//              the iPhone Air simulator case of 2026-12-27 (window at y 818–878, its diag.set field drawn at y 879.7–892;
//              at the top, a window at 68–128 with its controls at 114–158) is reported outside, a field laid out
//              inside its window is not, and the UI test strip's hosting view ignores the safe area (source check).
//              Run: zsh Tools/run-mac-checks.sh TestStripLayoutCheck (the repo root is the first argument).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, test strip contents)
// Created: 2026-12-27
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               strip and keyboard): the strip above the keyboard, and diag.set dismissing it on Return

import CoreGraphics
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "PASS" : "FAIL", what)
    if !ok { failures += 1 }
}

// The strip window: 140 x 60 pt at the safe area's left edge.
let bottomWindow = CGRect(x: 0, y: 818, width: 140, height: 60)
let topWindow = CGRect(x: 0, y: 68, width: 140, height: 60)

// Screen conversion: a window-local rectangle moves by the window's origin.
check(TestStripLayout.screenRect(CGRect(x: 96, y: 8, width: 28, height: 44), windowFrame: bottomWindow)
      == CGRect(x: 96, y: 826, width: 28, height: 44), "window-local field → screen coordinates")

// The reported cases are outside.
let seenBottom = CGRect(x: 96, y: 879.7, width: 28, height: 12.3)
check(TestStripLayout.contentOutside(seenBottom, windowFrame: bottomWindow), "field at y 879.7–892 below a window at 818–878 is outside")
check(TestStripLayout.outsideMessage(field: seenBottom, windowFrame: bottomWindow)?.contains("879.7–892.0") == true,
      "the error names where the field was drawn")
let seenTop = CGRect(x: 96, y: 114, width: 28, height: 44)
check(TestStripLayout.contentOutside(seenTop, windowFrame: topWindow), "controls at y 114–158 in a window at 68–128 are outside")
// The same field drawn 46 pt low in window coordinates (safe area added twice), converted, is outside.
let doubled = TestStripLayout.screenRect(CGRect(x: 96, y: 8 + 38, width: 28, height: 44), windowFrame: topWindow)
check(TestStripLayout.contentOutside(doubled, windowFrame: topWindow), "a field pushed down by the safe area inside the window is outside")

// Laid out correctly: inside, no message.
let good = TestStripLayout.screenRect(CGRect(x: 96, y: 8, width: 28, height: 44), windowFrame: bottomWindow)
check(!TestStripLayout.contentOutside(good, windowFrame: bottomWindow), "field 8 pt inside its window is inside")
check(TestStripLayout.outsideMessage(field: good, windowFrame: bottomWindow) == nil, "no message when the field fits")
let edge = TestStripLayout.screenRect(CGRect(x: 0, y: 0.3, width: 140, height: 60), windowFrame: topWindow)
check(!TestStripLayout.contentOutside(edge, windowFrame: topWindow), "within half a point of the edge is inside (rounding)")
check(!TestStripLayout.contentOutside(.null, windowFrame: topWindow), "a field not laid out yet is not reported")
check(!TestStripLayout.contentOutside(.zero, windowFrame: topWindow), "an empty field is not reported")

// The keyboard (upright iPad remote 2026-12-27: Check covered at (52, 1296)): the strip moves just above it.
let padStrip = CGRect(x: 0, y: 1286, width: 140, height: 60)   // bottom left of a 1366 pt tall screen
let padKeyboard = CGRect(x: 0, y: 1000, width: 1024, height: 366)
check(TestStripLayout.avoidingKeyboard(padStrip, keyboard: padKeyboard, safeTop: 24) == CGRect(x: 0, y: 940, width: 140, height: 60),
      "a strip under the keyboard sits just above it")
check(TestStripLayout.avoidingKeyboard(padStrip, keyboard: nil, safeTop: 24) == padStrip, "no keyboard: the strip stays")
check(TestStripLayout.avoidingKeyboard(topWindow, keyboard: padKeyboard, safeTop: 68) == topWindow, "a strip clear of the keyboard stays")
check(TestStripLayout.avoidingKeyboard(padStrip, keyboard: CGRect(x: 0, y: 10, width: 1024, height: 1356), safeTop: 24).minY == 24,
      "a keyboard taller than the room: the strip stops at the safe area's top")
check(TestStripLayout.avoidingKeyboard(padStrip, keyboard: .zero, safeTop: 24) == padStrip, "an empty keyboard frame is no keyboard")

// Source: the strip's hosting view must not add the safe area inside its own window, and the field reports its frame.
let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath
let source = (try? String(contentsOfFile: root + "/DigiScope/UITestSupport.swift", encoding: .utf8)) ?? ""
check(source.contains("host.safeAreaRegions = []"), "UITestSupport.swift: the strip's hosting controller ignores the safe area")
check(source.contains("model.fieldLaidOut("), "UITestSupport.swift: the diag.set field reports its frame for TEST_STRIP_OUTSIDE")
check(source.contains("keyboardWillChangeFrameNotification") && source.contains("TestStripLayout.avoidingKeyboard("),
      "UITestSupport.swift: the strip follows the keyboard and is placed above it")
check(source.contains("w.endEditing(true)"), "UITestSupport.swift: a submitted diag.set dismisses the keyboard")

print(failures == 0 ? "TestStripLayoutCheck: all passed" : "TestStripLayoutCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
