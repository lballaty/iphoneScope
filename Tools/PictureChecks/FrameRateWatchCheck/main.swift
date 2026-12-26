//
// File: Tools/PictureChecks/FrameRateWatchCheck/main.swift
// Description: Mac check of FrameRateWatch (DigiScope/PictureChecks.swift): a slow live picture is reported after 2 s
//              below 5 fps, and a camera pause (no frames while the app is in the background) is not reported as slow
//              (iPhone 13 outdoors 2026-12-26: "Live picture slow (0 fps)" at every return to the app).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb)
// Created: 2026-12-26
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

/// Feeds frames at `fps` from `from` for `seconds`; returns every slow-state change.
func feed(_ w: inout FrameRateWatch, fps: Double, from: Double, seconds: Double) -> [Bool] {
    var changes: [Bool] = []
    var t = from
    while t < from + seconds {
        if let r = w.frame(at: t), let c = r.changed { changes.append(c) }
        t += 1 / fps
    }
    return changes
}

var a = FrameRateWatch()
check("30 fps is never slow", feed(&a, fps: 30, from: 0, seconds: 5).isEmpty && !a.isSlow)
check("3 fps for 4 s is slow", feed(&a, fps: 3, from: 5, seconds: 4).contains(true) && a.isSlow, "\(a.isSlow)")
check("back to 30 fps clears it", feed(&a, fps: 30, from: 9, seconds: 2).contains(false) && !a.isSlow)

var b = FrameRateWatch()
_ = feed(&b, fps: 30, from: 0, seconds: 3)
// 20 s in the background (no frames), then 30 fps again: not slow.
let afterPause = feed(&b, fps: 30, from: 23, seconds: 3)
check("a 20 s camera pause then 30 fps is not reported slow", !afterPause.contains(true) && !b.isSlow, "\(afterPause)")

print(failures == 0 ? "FrameRateWatchCheck: all passed" : "FrameRateWatchCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
