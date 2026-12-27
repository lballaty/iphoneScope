//
// File: Tools/PowerSaver/PowerSaverPolicyCheck/main.swift
// Description: Mac check of PowerSaverPolicy (DigiScope/PowerSaverPolicy.swift): the camera is capped at 15 fps only
//              while the power saver is on and nothing is being taken; motion 15 Hz; the screen dimmed to 60 % of the
//              person's brightness, never below 25 % and never brighter than it was.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, feat/powersaver)
// Created: 2026-12-26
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
check("motion 30 Hz normally, 15 Hz with the power saver",
      PowerSaverPolicy.motionRate(saver: false) == 30 && PowerSaverPolicy.motionRate(saver: true) == 15)
check("full brightness dims to 60 %", near(PowerSaverPolicy.dimmedBrightness(user: 1), 0.6))
check("a low brightness is not dimmed below 25 %", near(PowerSaverPolicy.dimmedBrightness(user: 0.3), 0.25))
check("never brighter than the person had it", near(PowerSaverPolicy.dimmedBrightness(user: 0.1), 0.1))
check("the log line names what it does", PowerSaverPolicy.summary(true).contains("15 fps") && PowerSaverPolicy.summary(false) == "off")

print(failures == 0 ? "PowerSaverPolicyCheck: all passed" : "PowerSaverPolicyCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
