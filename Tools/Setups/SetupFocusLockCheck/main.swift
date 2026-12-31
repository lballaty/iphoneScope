//
// File: Tools/Setups/SetupFocusLockCheck/main.swift
// Description: Mac check of the loaded-configuration focus rule (DigiScope/SetupFocusLock.swift). Operator's iPhone 13,
//              build 12, 2026-12-31 16:08:19 UTC: a configuration with focus locked at 1.0 loaded in No scope on the
//              ultra wide (a camera that cannot hold a lens position) logged "check FAIL – app: focus; camera: focus
//              auto 0.0" and told the user to load it again. Checks: that exact case is now not a failure but
//              "unsupported" (and the app's "focus" difference is dropped); a camera that can hold a lens position
//              still fails when the focus is not locked or is elsewhere; automatic focus still fails when the camera is
//              left locked; the [SETUP_FOCUS_UNSUPPORTED] line; and a source scan that Setups.swift's check uses the
//              rule, shows the new message instead of "load it again", and the camera readback fills canLockLens.
//              Usage: SetupFocusLockCheck <DigiScope folder>   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//         worktree-agent-afcdf55e167454309, build 13 hot-phone crash log review)
// Created: 2026-12-31
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

typealias V = SetupFocusLock.Verdict
// The field case: locked 1.0 asked, the camera can't lock, reads back auto at 0.0.
let field = SetupFocusLock.judge(expectedLens: 1.0, canLockLens: false, focusLocked: false, lens: 0)
check("field case (iPhone 13 No scope ultra wide): not a failure, unsupported", field == V(failure: nil, unsupported: true), "\(field)")
check("field case: the app's focus difference dropped, others kept",
      SetupFocusLock.appDifferences(["focus", "zoom"], unsupported: true) == ["zoom"])
check("supported camera: app differences untouched",
      SetupFocusLock.appDifferences(["focus", "zoom"], unsupported: false) == ["focus", "zoom"])
let notLocked = SetupFocusLock.judge(expectedLens: 0.8, canLockLens: true, focusLocked: false, lens: 0.8)
check("lockable camera left on auto: still a failure", notLocked == V(failure: "camera: focus auto 0.8", unsupported: false), "\(notLocked)")
let elsewhere = SetupFocusLock.judge(expectedLens: 0.8, canLockLens: true, focusLocked: true, lens: 0.5)
check("lockable camera locked elsewhere: still a failure", elsewhere == V(failure: "camera: focus locked 0.5", unsupported: false), "\(elsewhere)")
let good = SetupFocusLock.judge(expectedLens: 0.8, canLockLens: true, focusLocked: true, lens: 0.81)
check("lockable camera within 0.02: pass", good == V(failure: nil, unsupported: false), "\(good)")
let stillLocked = SetupFocusLock.judge(expectedLens: nil, canLockLens: false, focusLocked: true, lens: 0.3)
check("automatic focus wanted, camera still locked: failure", stillLocked == V(failure: "camera: focus still locked", unsupported: false), "\(stillLocked)")
let autoOK = SetupFocusLock.judge(expectedLens: nil, canLockLens: false, focusLocked: false, lens: 0.3)
check("automatic focus wanted and auto: pass", autoOK == V(failure: nil, unsupported: false), "\(autoOK)")
check("unsupported line", SetupFocusLock.unsupportedLine(name: "Moon", expectedLens: 1)
      == "setups: configuration “Moon”: focus lock 1.000 not taken – this camera can't hold a lens position, focus stays automatic [SETUP_FOCUS_UNSUPPORTED]")

// Source scan.
let args = CommandLine.arguments
if args.count > 1 {
    let dir = URL(fileURLWithPath: args[1])
    let setups = (try? String(contentsOf: dir.appendingPathComponent("Setups.swift"), encoding: .utf8)) ?? ""
    let model = (try? String(contentsOf: dir.appendingPathComponent("CameraModel.swift"), encoding: .utf8)) ?? ""
    let strings = (try? String(contentsOf: dir.appendingPathComponent("Localizable.xcstrings"), encoding: .utf8)) ?? ""
    let checkBody = setups.components(separatedBy: "func checkLoadedConfiguration(").dropFirst().first?
        .components(separatedBy: "private func validNewName").first ?? ""
    check("source: the loaded-configuration check uses SetupFocusLock.judge and appDifferences",
          checkBody.contains("SetupFocusLock.judge(") && checkBody.contains("SetupFocusLock.appDifferences("))
    check("source: no hand-written focus comparison left in the check",
          !checkBody.contains("abs(d.lens - lens)"), "checkLoadedConfiguration still compares the lens itself")
    check("source: unsupported case logged and said",
          checkBody.contains("SetupFocusLock.unsupportedLine(") && checkBody.contains("this camera can't hold a set focus – focus stays automatic"))
    check("source: the camera readback fills canLockLens",
          model.contains("canLockLens: d.isLockingFocusWithCustomLensPositionSupported"))
    check("strings: the new message has Czech",
          strings.contains("\"“%@”: this camera can't hold a set focus – focus stays automatic\"") && strings.contains("tato kamera neudrží nastavené ostření"))
} else {
    check("usage: SetupFocusLockCheck <DigiScope folder>", false, "no folder given")
}
print(failures == 0 ? "SetupFocusLockCheck: all passed" : "SetupFocusLockCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
