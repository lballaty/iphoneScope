//
// File: Tools/WhiteBalance/WhiteBalanceGainCheck/main.swift
// Description: Checks DigiScope/WhiteBalanceGainLimits.swift on a Mac: gains the camera reports outside 1 ... max (the
//              iPhone 13 crash of build 1.1.0 (8), 2026-12-25) come back inside the range and are flagged; gains already
//              inside are untouched and not flagged; NaN and infinity never get through. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/WhiteBalanceGainCheck Tools/WhiteBalance/WhiteBalanceGainCheck/main.swift \
//                     DigiScope/WhiteBalanceGainLimits.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iPhone 13 crash)
// Created: 2026-12-25
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func inRange(_ r: WhiteBalanceGainLimits.Result, _ m: Float) -> Bool {
    [r.red, r.green, r.blue].allSatisfy { $0 >= 1 && $0 <= m && $0.isFinite }
}

let m: Float = 4.0
let ok = WhiteBalanceGainLimits.clamp(red: 2.1, green: 1.0, blue: 1.8, maxGain: m)
check("gains inside the range are unchanged", ok == .init(red: 2.1, green: 1.0, blue: 1.8, adjusted: false), "\(ok)")

let low = WhiteBalanceGainLimits.clamp(red: 1.9, green: 0.998, blue: 1.6, maxGain: m)
check("a gain just under 1 is raised to 1", low.green == 1 && low.adjusted, "\(low)")

let high = WhiteBalanceGainLimits.clamp(red: 4.02, green: 1, blue: 1.2, maxGain: m)
check("a gain over the maximum is lowered to it", high.red == m && high.adjusted, "\(high)")

let nan = WhiteBalanceGainLimits.clamp(red: .nan, green: .infinity, blue: -.infinity, maxGain: m)
check("NaN and infinity end inside the range", inRange(nan, m) && nan.adjusted, "\(nan)")

let badMax = WhiteBalanceGainLimits.clamp(red: 2, green: 2, blue: 2, maxGain: .nan)
check("a maximum that is not a number gives 1", badMax.red == 1 && badMax.adjusted, "\(badMax)")

let zeroMax = WhiteBalanceGainLimits.clamp(red: 0.5, green: 3, blue: 1, maxGain: 0.5)
check("a maximum below 1 still gives gains of exactly 1", inRange(zeroMax, 1), "\(zeroMax)")

// Sweep: whatever goes in, what comes out is always accepted by the camera.
var sweepOK = true
for r in stride(from: Float(-1), through: 6, by: 0.37) {
    for b in stride(from: Float(0), through: 6, by: 0.41) {
        if !inRange(WhiteBalanceGainLimits.clamp(red: r, green: 0.9, blue: b, maxGain: m), m) { sweepOK = false }
    }
}
check("every swept input comes out inside 1 ... max", sweepOK)

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
