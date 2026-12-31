// File: Tools/PresetHold/PresetListFitCheck/main.swift
// Description: Mac check of the shutter preset list's height limit (DigiScope/PresetListFit.swift, compiled as it is).
//              The iPad Air remote held sideways (iPad run 2026-12-31, IOS-REM-STATE-MOUNTING-PRESETS: rows at y -6 pt
//              EN and -28 pt CS, above the 1373x954 pt screen): the shutter's top about 275 pt down and a 32 pt safe area
//              gave the list its full 520 pt. Checks: that case now fits (popover top at or below the safe area), a phone
//              with the shutter low keeps 520, a tiny room gives the smallest and says so, an unmeasured shutter and the
//              Mac keep 520, and PresetHold.swift passes the limit to the list and logs it when the list opens.
//              Run: zsh Tools/run-mac-checks.sh PresetListFitCheck (the app folder is the first argument).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 iPad run fixes)
// Created: 2026-12-31

import CoreGraphics
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "PASS" : "FAIL", what)
    if !ok { failures += 1 }
}

// The iPad Air sideways case: shutter top 275 pt, safe area top 32 pt.
let ipad = PresetListFit.height(shutterTop: 275, safeTop: 32)
check(ipad < 520, "iPad sideways: limit \(Int(ipad)) pt, below the old 520")
// The popover's top: the shutter's top less the arrow (13 pt) and the list; it must stay at or below the safe area.
check(275 - 13 - ipad >= 32, "iPad sideways: popover top \(Int(275 - 13 - ipad)) pt at or below the safe area top 32 pt")
check(ipad >= PresetListFit.smallest, "iPad sideways: at least the heading and two rows (\(Int(ipad)) pt)")

// The run's own numbers: rows 44 pt, the heading about 30 pt; nine rows did not fit, so the old list overflowed.
check(30 + 9 * 44 > 275 - 13 - 32, "the run's nine rows (\(30 + 9 * 44) pt) are taller than the room (\(275 - 13 - 32) pt): the old list overflowed")

// A 320 x 693 pt phone (Display Zoom): the shutter low on the screen, the list keeps its full height.
check(PresetListFit.height(shutterTop: 600, safeTop: 47) == 520, "phone, shutter at 600 pt: 520 as before")
// iPad upright: the shutter far down.
check(PresetListFit.height(shutterTop: 1250, safeTop: 32) == 520, "iPad upright: 520 as before")

// Too little room: the smallest, and the log says so.
check(PresetListFit.height(shutterTop: 80, safeTop: 32) == PresetListFit.smallest, "tiny room: the smallest (\(Int(PresetListFit.smallest)) pt)")
check(PresetListFit.logLine(phone: "remote", shutterTop: 80, safeTop: 32).contains("TOO LITTLE ROOM"), "tiny room is logged")

// Not measured yet, and the Mac: the old limit.
check(PresetListFit.height(shutterTop: 0, safeTop: 32) == 520, "shutter not measured: 520")
check(PresetListFit.height(shutterTop: 275, safeTop: 32, popoverMayLeaveWindow: true) == 520, "Mac: 520 (its popover may leave the window)")

// The log line carries the actual values.
let line = PresetListFit.logLine(phone: "remote", shutterTop: 275, safeTop: 32)
check(line.contains("shutter top 275 pt") && line.contains("safe area top 32 pt") && line.contains("room 213 pt")
      && line.contains("up to 213 pt"), "log line: \(line)")

// PresetHold.swift uses it (source check).
let app = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
if let source = try? String(contentsOfFile: app + "/PresetHold.swift", encoding: .utf8) {
    check(source.contains(".frame(maxHeight: maxHeight)"), "PresetListView is limited by maxHeight")
    check(!source.contains(".frame(maxHeight: 520)"), "the fixed 520 pt limit is gone")
    check(source.contains("maxHeight: listHeight"), "the popover passes the measured limit")
    check(source.contains("PresetListFit.logLine("), "the limit is logged when the list opens")
} else {
    check(false, "PresetHold.swift readable at \(app)")
}

print(failures == 0 ? "PresetListFitCheck: all passed" : "PresetListFitCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
