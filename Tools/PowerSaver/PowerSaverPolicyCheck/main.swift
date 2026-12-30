//
// File: Tools/PowerSaver/PowerSaverPolicyCheck/main.swift
// Description: Mac check of PowerSaverPolicy (DigiScope/PowerSaverPolicy.swift): the camera is capped at 15 fps only
//              while the power saver is on and nothing is being taken; motion 15 Hz; the screen dimmed to 60 % of the
//              person's brightness, never below 25 % and never brighter than it was.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, feat/powersaver)
// Created: 2026-12-26
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/b11battery): the Automatic rule, the setting at launch (earlier choices kept), the reason line
//

import CoreGraphics
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 1e-6 }

check("power saver off: full camera rate", PowerSaverPolicy.cameraFPSCap(saver: false, capturing: false, recording: false) == nil)
check("power saver on, idle: 15 fps", PowerSaverPolicy.cameraFPSCap(saver: true, capturing: false, recording: false) == 15)
check("power saver on, a shot (Lucky needs 30 fps): full rate", PowerSaverPolicy.cameraFPSCap(saver: true, capturing: true, recording: false) == nil)
check("power saver on, recording: full rate", PowerSaverPolicy.cameraFPSCap(saver: true, capturing: false, recording: true) == nil)
check("power saver on, still scene: 10 fps", PowerSaverPolicy.cameraFPSCap(saver: true, capturing: false, recording: false, still: true) == 10)
check("power saver on, still scene but a shot: full rate", PowerSaverPolicy.cameraFPSCap(saver: true, capturing: true, recording: false, still: true) == nil)
check("power saver off, still scene: full rate", PowerSaverPolicy.cameraFPSCap(saver: false, capturing: false, recording: false, still: true) == nil)
check("Low Power Mode turns the power saver on", PowerSaverPolicy.automatic(lowPowerMode: true, battery: 90, threshold: 0))
check("battery at the threshold turns it on", PowerSaverPolicy.automatic(lowPowerMode: false, battery: 20, threshold: 20))
check("neither: off", !PowerSaverPolicy.automatic(lowPowerMode: false, battery: 80, threshold: 20)
      && !PowerSaverPolicy.automatic(lowPowerMode: false, battery: nil, threshold: 20))
// The Automatic rule (build 11, feat/b11battery): on battery only, then Low Power Mode or at most 50 %.
let t = PowerSaverPolicy.automaticThreshold
check("Automatic's level is 50 %", t == 50)
check("Automatic: on battery at 50 %: on", PowerSaverPolicy.modeTurnsOn(.automatic, lowPowerMode: false, battery: 50, threshold: t))
check("Automatic: on battery at 51 %: off", !PowerSaverPolicy.modeTurnsOn(.automatic, lowPowerMode: false, battery: 51, threshold: t))
check("Automatic: on battery at 5 %: on", PowerSaverPolicy.modeTurnsOn(.automatic, lowPowerMode: false, battery: 5, threshold: t))
check("Automatic: Low Power Mode on battery at 90 %: on", PowerSaverPolicy.modeTurnsOn(.automatic, lowPowerMode: true, battery: 90, threshold: t))
check("Automatic: charging at 20 % (battery nil): off", !PowerSaverPolicy.modeTurnsOn(.automatic, lowPowerMode: false, battery: nil, threshold: t))
check("Automatic: charging with Low Power Mode: off", !PowerSaverPolicy.modeTurnsOn(.automatic, lowPowerMode: true, battery: nil, threshold: t))
check("Off: never, even at 5 % in Low Power Mode", !PowerSaverPolicy.modeTurnsOn(.off, lowPowerMode: true, battery: 5, threshold: t))
check("Always on: on, even charging", PowerSaverPolicy.modeTurnsOn(.alwaysOn, lowPowerMode: false, battery: nil, threshold: t))
// The setting at launch: saved setting wins; an earlier "Auto power saver at" choice is kept; never chose: Automatic 50 %.
func launch(_ m: String?, _ th: Int?) -> String { let s = PowerSaverPolicy.launchSetting(storedMode: m, storedThreshold: th); return "\(s.mode.rawValue) \(s.threshold)" }
check("never chose anything: Automatic at 50 %", launch(nil, nil) == "automatic 50", launch(nil, nil))
check("chose Auto power saver at 20 % before: Automatic at 20 %", launch(nil, 20) == "automatic 20", launch(nil, 20))
check("chose Auto power saver at Off before: Off", launch(nil, 0) == "off 50", launch(nil, 0))
check("saved Always on wins over an old level", launch("on", 20) == "on 20", launch("on", 20))
check("saved Off kept", launch("off", nil) == "off 50", launch("off", nil))
check("saved Automatic with a level", launch("automatic", 30) == "automatic 30", launch("automatic", 30))
check("an unknown saved setting falls back to the old rule", launch("bogus", nil) == "automatic 50", launch("bogus", nil))
check("menu tags round-trip", FieldPowerMode.allCases.allSatisfy { FieldPowerMode(tag: $0.tag) == $0 } && FieldPowerMode(tag: 9) == nil)
// The reason logged with each switch names the cause and the battery %.
let why = PowerSaverPolicy.reason(mode: .automatic, manual: nil, lowPowerMode: false, battery: 48, threshold: 50)
check("reason: Automatic at 48 %", why.contains("Automatic") && why.contains("48 %") && why.contains("at or below 50 %"), why)
let whyLow = PowerSaverPolicy.reason(mode: .automatic, manual: nil, lowPowerMode: true, battery: 80, threshold: 50)
check("reason: Low Power Mode", whyLow.contains("Low Power Mode") && whyLow.contains("80 %"), whyLow)
let whyCharging = PowerSaverPolicy.reason(mode: .automatic, manual: nil, lowPowerMode: false, battery: nil, threshold: 50)
check("reason: charging", whyCharging.contains("charging"), whyCharging)
let whyHand = PowerSaverPolicy.reason(mode: .automatic, manual: false, lowPowerMode: false, battery: 30, threshold: 50)
check("reason: switched by hand", whyHand.contains("by hand") && whyHand.contains("30 %"), whyHand)
check("motion 30 Hz normally, 15 Hz with the power saver",
      PowerSaverPolicy.motionRate(saver: false) == 30 && PowerSaverPolicy.motionRate(saver: true) == 15)
check("full brightness dims to 60 %", near(PowerSaverPolicy.dimmedBrightness(user: 1), 0.6))
check("a low brightness is not dimmed below 25 %", near(PowerSaverPolicy.dimmedBrightness(user: 0.3), 0.25))
check("never brighter than the person had it", near(PowerSaverPolicy.dimmedBrightness(user: 0.1), 0.1))
check("the log line names what it does", PowerSaverPolicy.summary(true).contains("15 fps") && PowerSaverPolicy.summary(false) == "off")

print(failures == 0 ? "PowerSaverPolicyCheck: all passed" : "PowerSaverPolicyCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
