//
// File: Tools/PinchControls/HoldRulesCheck/main.swift
// Description: Mac check of the press-and-hold rules (DigiScope/PressAndHold.swift, Design/Press-And-Hold.md): the
//              0.5 s duration, log names hold.<name>, the tap that ends a hold is swallowed (and only that one), the
//              one-time hints (once per hold, remembered, unknown names dropped), and what a hold resets (tabs:
//              Focus / Expo / Colour, none on Zoom and Shoot, AE unlocked before Auto; sliders: their defaults).
//              Where the remote's last-photo menu acts (its own copy when the camera keeps none). Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/HoldRulesCheck Tools/PinchControls/HoldRulesCheck/main.swift DigiScope/PressAndHold.swift
//              (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               device evidence): LastPhotoRules.remoteActsHere
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter's hold (presets) and the rule that its release never takes a photo
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate4): LateHoldRule (a tap delivered late by a busy main thread is not a hold)
//

import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "PASS" : "FAIL") \(what)")
    if !ok { failures += 1 }
}

check(HoldTiming.minimumDuration == 0.5, "hold is 0.5 s")
check(HoldAction.livePicture.logName == "hold.livePicture" && HoldAction.allCases.count == 11, "log names hold.<name>, 11 holds")
check(HoldAction.presets.logName == "hold.presets", "the shutter's hold is hold.presets")

// The shutter's hold (presets): its release never takes a photo; a plain tap still does.
check(ShutterHold.tapTakesPhoto(holdFiredThisPress: false, listOpen: false), "shutter: a plain tap takes a photo")
check(!ShutterHold.tapTakesPhoto(holdFiredThisPress: true, listOpen: false), "shutter: the release after a hold takes none")
check(!ShutterHold.tapTakesPhoto(holdFiredThisPress: false, listOpen: true), "shutter: no photo while the preset list is open")
check(!ShutterHold.tapTakesPhoto(holdFiredThisPress: true, listOpen: true), "shutter: hold and open list, no photo")
check(ShutterHold.offered(hasSetups: true, mounting: false), "shutter hold offered with saved settings")
check(!ShutterHold.offered(hasSetups: false, mounting: false), "shutter hold not offered by an older camera phone")
check(!ShutterHold.offered(hasSetups: true, mounting: true), "shutter hold not offered in mounting mode")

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

// Part 2: live picture (AE/AF lock), last photo, quick-choice pin
check(HoldAEAF.plan(manualFocus: false, manualExposure: false, focusHelper: false) == .both, "auto: AE/AF lock")
check(HoldAEAF.plan(manualFocus: false, manualExposure: true, focusHelper: false) == .focusOnly, "manual exposure: focus only")
check(HoldAEAF.plan(manualFocus: true, manualExposure: false, focusHelper: false) == .exposureOnly, "manual focus: exposure only")
check(HoldAEAF.plan(manualFocus: false, manualExposure: false, focusHelper: true) == .exposureOnly, "focus helper holds the lens: exposure only")
check(HoldAEAF.plan(manualFocus: true, manualExposure: true, focusHelper: false) == .none, "both manual: nothing to lock")
check(HoldLockPlan.both.label == "AE/AF LOCK" && HoldLockPlan.focusOnly.label == "AF LOCK"
      && HoldLockPlan.exposureOnly.label == "AE LOCK" && HoldLockPlan.none.label == nil, "lock labels")
check(LastPhotoRules.deleteAllowed(isAppPhoto: true, testMode: false, recordedByTest: false), "a justScope photo may be deleted")
check(!LastPhotoRules.deleteAllowed(isAppPhoto: false, testMode: false, recordedByTest: true), "never another app's photo")
check(!LastPhotoRules.deleteAllowed(isAppPhoto: true, testMode: true, recordedByTest: false), "a test deletes only its own captures")
check(LastPhotoRules.deleteAllowed(isAppPhoto: true, testMode: true, recordedByTest: true), "a test's own capture may be deleted")
check(LastPhotoRules.target(newestFirst: ["x", "a", "b"], appIDs: ["a", "b"]) == "a", "the newest justScope photo, not a newer one from another app")
check(LastPhotoRules.target(newestFirst: ["x"], appIDs: []) == nil, "no justScope photo: no menu target")
// Mac remote device run 2026-12-26: with Save photos on Remote the camera keeps no copy, so the remote's hold must act
// on its own copy (the photo the slot shows), never on the camera phone's newest (an older photo).
check(LastPhotoRules.remoteActsHere(cameraKeepsPhotos: false), "Save photos on Remote: the remote's menu acts on its own copy")
check(!LastPhotoRules.remoteActsHere(cameraKeepsPhotos: true), "Camera phone or Both: the remote's menu acts on the camera phone's photo")
check(LastPhotoAction.allCases == [.delete, .flag, .reject, .share], "menu: Delete, Flag, Reject, Share")
check(HoldQuickPin.change("Moon", pinned: []) == true, "hold pins")
check(HoldQuickPin.change("Moon", pinned: ["Moon"]) == false, "hold on a pinned one unpins")
check(HoldQuickPin.change("Moon", pinned: ["a", "b", "c", "d", "e"]) == nil, "a sixth pin is refused")
check(HoldQuickPin.change("a", pinned: ["a", "b", "c", "d", "e"]) == false, "at five, a pinned one can still be unpinned")

// Build 13 gate round 4 (2027-01-01 17:47:50-53): a 58 ms tap handled 2.8 s after it came down (main thread busy)
// opened the preset list as a hold. LateHoldRule judges such a touch by its own down/up times.
check(LateHoldRule.judge(down: 100, delivered: 100.02, up: nil, now: 100.5) == .hold, "late-tap rule: a touch delivered on time and held 0.5 s is a hold")
check(LateHoldRule.judge(down: 100, delivered: 102.8, up: nil, now: 102.8) == .undecided, "late-tap rule: a touch delivered 2.8 s late waits for its queued release")
check(LateHoldRule.judge(down: 100, delivered: 102.8, up: 100.058, now: 102.81) == .tap, "late-tap rule: the gate's 58 ms tap delivered 2.8 s late is a tap, not a hold")
check(LateHoldRule.judge(down: 100, delivered: 102.8, up: 100.9, now: 102.81) == .hold, "late-tap rule: a real 0.9 s hold delivered late is still a hold")
check(LateHoldRule.judge(down: 100, delivered: 102.8, up: nil, now: 103.2) == .hold, "late-tap rule: still down 0.4 s after a late delivery: a hold")
check(LateHoldRule.judge(down: 100, delivered: 100.1, up: 100.3, now: 100.31) == .tap, "late-tap rule: released before 0.5 s by its own times: a tap")

print(failures == 0 ? "HoldRulesCheck: all passed" : "HoldRulesCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
