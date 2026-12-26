//
// File: Tools/PinchControls/PinchMappingCheck/main.swift
// Description: Checks the pinch mapping (DigiScope/PinchMapping.swift) on a Mac: two fingers zoom and three focus; the
//              zoom follows the spread and stays between 1x and the maximum; the lens moves a fixed share per doubling,
//              farther when spreading and nearer when pinching, never past 0 or 1; small movements do not start a pinch;
//              the spread of the fingers. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/PinchMappingCheck Tools/PinchControls/PinchMappingCheck/main.swift \
//                     DigiScope/PinchMapping.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-18)
// Created: 2026-12-18
//

import CoreGraphics
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

check("one finger does nothing", PinchMapping.kind(fingers: 1) == nil)
check("two fingers zoom", PinchMapping.kind(fingers: 2) == .zoom)
check("three fingers focus", PinchMapping.kind(fingers: 3) == .focus)
check("four fingers still focus", PinchMapping.kind(fingers: 4) == .focus)

check("spread twice as wide doubles the zoom", near(PinchMapping.zoom(start: 2, scale: 2, maxZoom: 10), 4))
check("pinch halves the zoom", near(PinchMapping.zoom(start: 4, scale: 0.5, maxZoom: 10), 2))
check("zoom stops at the maximum", near(PinchMapping.zoom(start: 6, scale: 3, maxZoom: 10), 10))
check("zoom stops at 1x", near(PinchMapping.zoom(start: 1.5, scale: 0.2, maxZoom: 10), 1))
check("unreadable scale keeps the zoom", near(PinchMapping.zoom(start: 3, scale: .nan, maxZoom: 10), 3)
      && near(PinchMapping.zoom(start: 3, scale: 0, maxZoom: 10), 3))

let farther = PinchMapping.lens(start: 0.5, scale: 2)
check("spreading three fingers focuses farther by one step per doubling", near(farther, 0.5 + PinchMapping.lensPerDoubling), "\(farther)")
let nearer = PinchMapping.lens(start: 0.5, scale: 0.5)
check("pinching three fingers focuses nearer by the same step", near(nearer, 0.5 - PinchMapping.lensPerDoubling), "\(nearer)")
check("focus stops at infinity end", near(PinchMapping.lens(start: 0.98, scale: 8), 1))
check("focus stops at the near end", near(PinchMapping.lens(start: 0.02, scale: 0.1), 0))
check("a fine pinch is a fine step (10% wider moves under 4%)", PinchMapping.lens(start: 0.5, scale: 1.1) - 0.5 < 0.04)
check("a full three-finger spread (3x) reaches a third of the range", PinchMapping.lens(start: 0.3, scale: 3) - 0.3 > 0.33)

check("a resting hand does not start a pinch", !PinchMapping.started(scale: 1.03) && !PinchMapping.started(scale: 0.97))
check("a real pinch starts", PinchMapping.started(scale: 1.1) && PinchMapping.started(scale: 0.9))

let s = PinchMapping.spread([CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0)])
check("two fingers 100 pt apart spread 50 pt", abs(s - 50) < 1e-9, "\(s)")
let tri = PinchMapping.spread([CGPoint(x: 0, y: 0), CGPoint(x: 60, y: 0), CGPoint(x: 30, y: 30)])
check("three fingers: mean distance from their centre", tri > 0 && tri < 40, "\(tri)")
check("one finger has no spread", PinchMapping.spread([CGPoint(x: 5, y: 5)]) == 0)

// A tap right after a pinch is fingers lifting, not a tap (iPhone 13 outdoors 2026-12-26 16:16:34).
PinchTapGuard.reset()
check("no pinch yet: a tap is a tap", PinchTapGuard.ignoreReason(at: 100) == nil)
PinchTapGuard.noteMultiTouch(at: 100)
check("a tap 0.12 s after two fingers were down is ignored", PinchTapGuard.ignoreReason(at: 100.12) != nil)
check("a tap 0.6 s after is a real tap", PinchTapGuard.ignoreReason(at: 100.6) == nil)
check("the ignore reason names the pinch", PinchTapGuard.ignoreReason(at: 100.2)?.contains("pinch") == true)
PinchTapGuard.reset()

print(failures == 0 ? "PinchMappingCheck: all passed" : "PinchMappingCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
