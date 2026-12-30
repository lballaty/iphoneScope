//
// File: Tools/VolumeHold/VolumeHoldCheck/main.swift
// Description: Mac check of the volume-up hold to lock (DigiScope/VolumeHold.swift, plan J6): a short press (a clicker's
//              ~100 ms tap) is the shutter, a 0.5 s hold toggles the lock and its release does nothing more, a late
//              timer still locks at release, the setting off or mounting mode leaves the press as before, the toggle
//              per lock kind, and the log line's milliseconds. Also scans the app's sources so the wiring stays: volume
//              up is the secondary action and the tracker is used.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 merge): the Shoot → More… "Side buttons" row (SideButtonsChoice, sideButtonsPicker)
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

check("hold is 0.5 s, as every hold", VolumeHold.holdSeconds == 0.5)
// Shoot → More… "Side buttons" row (build 13 merge): Off / Photo / Photo + hold lock and back.
check("side buttons: Off / Photo / Photo + hold lock",
      SideButtonsChoice.index(sideButtons: false, volumeHold: true) == 0 && SideButtonsChoice.index(sideButtons: true, volumeHold: false) == 1
        && SideButtonsChoice.index(sideButtons: true, volumeHold: true) == 2)
check("side buttons Off keeps the hold setting", SideButtonsChoice.settings(0, volumeHoldNow: true) == (false, true))
check("side buttons round trip", (0...2).allSatisfy { i in
    let s = SideButtonsChoice.settings(i, volumeHoldNow: true); return SideButtonsChoice.index(sideButtons: s.sideButtons, volumeHold: s.volumeHold) == i })
check("armed with the setting on", VolumeHold.armsHold(enabled: true, mounting: false))
check("setting off: press as before", !VolumeHold.armsHold(enabled: false, mounting: false))
check("mounting: press as before", !VolumeHold.armsHold(enabled: true, mounting: true))

// Clicker taps measured as 60–200 ms down-to-up; a finger press 80–250 ms: all shutter.
for ms in [40, 60, 100, 150, 200, 250, 499] {
    check("\(ms) ms press is the shutter", VolumeHold.release(heldSeconds: Double(ms) / 1000, holdFired: false) == .shutter)
}
check("hold fired: release does nothing", VolumeHold.release(heldSeconds: 0.9, holdFired: true) == .nothingHoldDone)
check("hold fired even if measured short: nothing (never a photo after a lock)",
      VolumeHold.release(heldSeconds: 0.45, holdFired: true) == .nothingHoldDone)
check("late timer: 0.5 s at release locks", VolumeHold.release(heldSeconds: 0.5, holdFired: false) == .toggleLockLate)
check("late timer: 2 s at release locks", VolumeHold.release(heldSeconds: 2.0, holdFired: false) == .toggleLockLate)

check("no lock → lock", VolumeHold.toggle(currentLock: nil) == .lock)
check("\"none\" plan → lock", VolumeHold.toggle(currentLock: "none") == .lock)
check("both → unlock both", VolumeHold.toggle(currentLock: "both") == .unlockBoth)
check("focus only → focus auto", VolumeHold.toggle(currentLock: "focusOnly") == .autoFocus)
check("exposure only → exposure auto", VolumeHold.toggle(currentLock: "exposureOnly") == .autoExposure)

let line = VolumeHold.logLine("released", heldSeconds: 0.1234, outcome: "shutter")
check("log line names ms and code", line == "side button: volume up released after 123 ms [VOLUME_HOLD] – shutter", line)

// Source wiring (argument: the app's source folder).
if CommandLine.arguments.count > 1 {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1])
    let screen = (try? String(contentsOf: dir.appendingPathComponent("CameraScreen.swift"), encoding: .utf8)) ?? ""
    check("volume up is the secondary action", screen.contains("secondaryAction: { event in") && screen.contains("volumeUpCaptureEvent(event)"))
    check("the tracker is used", screen.contains("volumeHoldTracker.began(") && screen.contains("volumeHoldTracker.ended("))
    check("the setting is read", screen.contains("@AppStorage(VolumeHold.enabledKey)"))
    let panel = (try? String(contentsOf: dir.appendingPathComponent("ControlPanel.swift"), encoding: .utf8)) ?? ""
    check("the Side buttons row is in Shoot → More…", panel.contains("\"sideButtonsPicker\"") && panel.contains("SideButtonsChoice.index("))
    // Rules and their Android copy agree on the hold (VolumeHold.kt HOLD_MS).
    let kt = dir.deletingLastPathComponent().appendingPathComponent("android/app/src/main/java/com/searchingfool/justscope/VolumeHold.kt")
    let android = (try? String(contentsOf: kt, encoding: .utf8)) ?? ""
    check("Android's hold is 500 ms", android.contains("const val HOLD_MS = 500L"))
} else {
    check("source folder given", false, "pass DigiScope as the argument")
}

print(failures == 0 ? "VolumeHoldCheck: all passed" : "VolumeHoldCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
