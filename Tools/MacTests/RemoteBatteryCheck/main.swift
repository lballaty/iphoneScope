// File: Tools/MacTests/RemoteBatteryCheck/main.swift
// Description: Mac check of the remote's battery rings (DigiScope/RemoteBattery.swift, compiled as it is, with
//              MacRemoteRules.swift for the Mac's power reading): the scope phone's reading is unavailable when not
//              connected, when the camera phone sends none, and once its state is older than staleAfter (never the
//              last percentage carried forward); the ring's number, fill and colour step; the Mac without a battery
//              shows no Remote ring; captions and VoiceOver texts; the log line with the actual values; and every new
//              text has its reviewed Czech in DigiScope/Localizable.xcstrings under the key the code produces.
//              Run: zsh Tools/run-mac-checks.sh RemoteBatteryCheck (the repo root is found from this file's path).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery, E5)
// Created: 2026-12-27

import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "PASS" : "FAIL", what)
    if !ok { failures += 1 }
}

typealias B = RemoteBattery

// Scope phone: when the reading is unavailable.
check(B.scope(connected: true, percent: 82, ageSeconds: 3) == .percent(82), "connected, fresh state: 82%")
check(B.scope(connected: false, percent: 82, ageSeconds: 3) == .unavailable(.notConnected), "not connected: unavailable, not the last 82%")
check(B.scope(connected: true, percent: 82, ageSeconds: nil) == .unavailable(.notConnected), "no state yet: unavailable")
check(B.scope(connected: true, percent: nil, ageSeconds: 1) == .unavailable(.noReading), "camera sends no reading (older build): unavailable")
check(B.scope(connected: true, percent: -1, ageSeconds: 1) == .unavailable(.noReading), "camera sends -1: unavailable")
check(B.scope(connected: true, percent: 82, ageSeconds: B.staleAfter) == .percent(82), "state exactly staleAfter old: still shown")
check(B.scope(connected: true, percent: 82, ageSeconds: B.staleAfter + 1) == .unavailable(.stale), "state older than staleAfter: unavailable (stale)")
check(B.staleAfter >= 2 * B.keepAliveSeconds, "staleAfter allows two missed keep-alives (\(B.staleAfter) s vs \(B.keepAliveSeconds) s)")
check(B.scope(connected: true, percent: 140, ageSeconds: 1) == .percent(100), "a reading over 100 shows 100")

// The remote's own battery.
check(B.own(level: 0.644) == .percent(64), "UIDevice 0.644: 64%")
check(B.own(level: -1) == .unavailable(.unknown), "UIDevice -1 (unknown): unavailable")
check(B.mac(.init(percent: nil, onBattery: false)) == nil, "Mac without a battery: no Remote ring")
check(B.mac(.init(percent: 77, onBattery: false)) == .percent(77), "Mac with a battery on mains: 77%")

// Ring contents.
check(B.ringText(.percent(82)) == "82", "ring number 82")
check(B.ringText(.unavailable(.stale)) == "–", "unavailable ring shows a dash")
check(B.fraction(.percent(25)) == 0.25, "ring 25% filled")
check(B.fraction(.unavailable(.stale)) == 0, "unavailable ring is empty")
check(B.tone(.percent(9)) == .critical && B.tone(.percent(10)) == .low, "red below 10%")
check(B.tone(.percent(29)) == .low && B.tone(.percent(30)) == .normal, "amber below 30%")
check(B.tone(.unavailable(.noReading)) == .unavailable, "unavailable tone")

// Captions and VoiceOver (English; the Czech is checked in the catalog below).
check(B.caption(.scope) == "Scope phone" && B.caption(.remote) == "Remote", "captions Scope phone / Remote")
check(B.spokenText(.scope, .percent(82)) == "Scope phone battery: 82%", "VoiceOver scope 82%")
check(B.spokenText(.scope, .unavailable(.stale)) == "Scope phone battery: unavailable", "VoiceOver scope unavailable")
check(B.spokenText(.remote, .percent(64)) == "Remote battery: 64%", "VoiceOver remote 64%")
check(B.spokenText(.remote, .unavailable(.unknown)) == "Remote battery: unavailable", "VoiceOver remote unavailable")

// Log line.
check(B.logText(scope: .percent(82), ageSeconds: 3, own: .percent(64)) == "battery rings: scope 82% (state 3 s old), remote 64%", "log line with values")
check(B.logText(scope: .unavailable(.stale), ageSeconds: 80, own: nil)
      == "battery rings: scope unavailable (no update from the scope phone) (state 80 s old), remote none (no battery)", "log line stale, Mac without battery")
check(B.logKey(scope: .percent(82), own: .percent(64)) == B.logKey(scope: .percent(82), own: .percent(64)), "same values: same log key")
check(B.logKey(scope: .percent(82), own: nil) != B.logKey(scope: .unavailable(.stale), own: nil), "going stale changes the log key")

// Czech in the catalog, under the keys the code produces.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
let catalog = root.appendingPathComponent("DigiScope/Localizable.xcstrings")
if let data = try? Data(contentsOf: catalog),
   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
   let strings = json["strings"] as? [String: Any] {
    let expected: [String: String] = [
        "Scope phone": "Kamera",
        "Remote": "Ovladač",
        "Scope phone battery: %lld%%": "Baterie iPhonu s kamerou: %lld %%",
        "Scope phone battery: unavailable": "Baterie iPhonu s kamerou: údaj není k dispozici",
        "Remote battery: %lld%%": "Baterie ovladače: %lld %%",
        "Remote battery: unavailable": "Baterie ovladače: údaj není k dispozici",
    ]
    for (key, czech) in expected.sorted(by: { $0.key < $1.key }) {
        let unit = ((strings[key] as? [String: Any])?["localizations"] as? [String: Any])?["cs"] as? [String: Any]
        let su = unit?["stringUnit"] as? [String: Any]
        check(su?["value"] as? String == czech && su?["state"] as? String == "translated", "Czech for \"\(key)\": \(czech)")
    }
} else {
    check(false, "Localizable.xcstrings readable at \(catalog.path)")
}

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
