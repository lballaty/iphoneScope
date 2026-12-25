//
// File: Tools/PinchControls/HoldRulesCheck/main.swift
// Description: Mac check of the press-and-hold rules (DigiScope/PressAndHold.swift, Design/Press-And-Hold.md): the
//              0.5 s duration, log names hold.<name>, the tap that ends a hold is swallowed (and only that one), the
//              one-time hints (once per hold, remembered, unknown names dropped), and what a hold resets (tabs:
//              Focus / Expo / Colour, none on Zoom and Shoot, AE unlocked before Auto; sliders: their defaults).
//              Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/HoldRulesCheck Tools/PinchControls/HoldRulesCheck/main.swift DigiScope/PressAndHold.swift
//              (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
//

import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "PASS" : "FAIL") \(what)")
    if !ok { failures += 1 }
}

check(HoldTiming.minimumDuration == 0.5, "hold is 0.5 s")
check(HoldAction.livePicture.logName == "hold.livePicture" && HoldAction.allCases.count == 10, "log names hold.<name>, 10 holds")
check(!HoldAction.allCases.map(\.rawValue).contains { $0.lowercased().contains("shutter") }, "no hold on the shutter")

// Tap gate
let t0 = Date()
var gate = HoldTapGate()
check(gate.tapAllowed("Focus", at: t0), "a plain tap acts")
gate.fired("Focus", at: t0)
check(!gate.tapAllowed("Focus", at: t0.addingTimeInterval(0.3)), "the release after a hold is swallowed")
check(gate.tapAllowed("Focus", at: t0.addingTimeInterval(0.4)), "only that one: the next tap acts")
gate.fired("Expo", at: t0)
check(gate.tapAllowed("Focus", at: t0.addingTimeInterval(0.1)), "a hold on another control does not swallow this tap")
check(gate.tapAllowed("Expo", at: t0.addingTimeInterval(5)), "a tap long after a hold acts")

// Hints
var hints = HoldHints(stored: "tab,bogus,slider")
check(!hints.shouldShow(.tab) && !hints.shouldShow(.slider) && hints.shouldShow(.zoomOne), "stored hints read, unknown dropped")
check(hints.next(among: [.tab, .zoomOne, .more]) == .zoomOne, "first hint not yet shown, in order")
check(hints.markShown(.zoomOne) && !hints.markShown(.zoomOne), "shown once")
check(HoldHints(stored: hints.stored) == hints && hints.stored == "slider,tab,zoomOne", "hints round trip: \(hints.stored)")
check(hints.next(among: [.tab, .slider]) == nil, "nothing left to show")

// Tab resets
check(HoldReset.steps(tab: "Focus", exposureLocked: false, scopeFocusOn: true) == [.autoFocus, .scopeFocusOff], "Focus: AF, helper off")
check(HoldReset.steps(tab: "Focus", exposureLocked: true, scopeFocusOn: false) == [.autoFocus], "Focus leaves exposure alone")
check(HoldReset.steps(tab: "Expo", exposureLocked: true, scopeFocusOn: false) == [.unlockExposure, .autoExposure, .exposureBiasZero, .shutterLimitAny],
      "Expo: unlock first, then Auto, EV 0, Slowest Any")
check(HoldReset.steps(tab: "Expo", exposureLocked: false, scopeFocusOn: false)?.contains(.unlockExposure) == false, "Expo: no toggle when not locked")
check(HoldReset.steps(tab: "Colour", exposureLocked: false, scopeFocusOn: false) == [.autoWhiteBalance, .pictureDefaults], "Colour: WB auto, picture defaults")
check(HoldReset.steps(tab: "Zoom", exposureLocked: false, scopeFocusOn: false) == nil
      && HoldReset.steps(tab: "Shoot", exposureLocked: false, scopeFocusOn: false) == nil, "Zoom and Shoot: no hold")

// Slider defaults
check(HoldReset.sliderDefault("EV") == .exposureBiasZero, "EV -> 0")
check(HoldReset.sliderDefault("Shutter") == .autoExposure && HoldReset.sliderDefault("ISO") == .autoExposure, "shutter, ISO -> Auto exposure")
check(HoldReset.sliderDefault("Focus") == .autoFocus, "manual focus -> AF")
check(HoldReset.sliderDefault("Temp") == .autoWhiteBalance && HoldReset.sliderDefault("Tint") == .autoWhiteBalance, "Temp/Tint -> WB Auto")
check(HoldReset.sliderDefault("Contrast") == .pictureField("Contrast"), "adjustment slider -> its default")
check(HoldReset.sliderDefault("Zoom") == nil, "zoom slider: no hold")

print(failures == 0 ? "HoldRulesCheck: all passed" : "HoldRulesCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
