// File: Tools/MacTests/MacRemoteCheck/main.swift
// Description: Mac check of the Mac remote's rules (DigiScope/MacRemoteRules.swift, compiled as it is): the mode the
//              Mac opens in (stored choice, test override, first launch asks), the Mac's link name from hw.model
//              (this Mac's own identifier included), link names a test may choose (only those in the app's
//              NSBonjourServices, read from DigiScope-Info.plist), no battery warning on mains power or without a
//              battery, Remote menu keys without clashes, and the arrow keys' fine-focus step.
//              Run: zsh Tools/run-mac-checks.sh MacRemoteCheck (the repo root is found from this file's path).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote)
// Created: 2026-12-25
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 regression fixes): the remote's layout line and that the keyboard does not resize RemoteScreen

import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "PASS" : "FAIL", what)
    if !ok { failures += 1 }
}

// Mode: stored choice, overrides, first launch.
check(MacAppMode.resolve(stored: nil, override: nil) == nil, "first launch (nothing stored) asks")
check(MacAppMode.resolve(stored: "remote", override: nil) == .remote, "stored remote opens the remote")
check(MacAppMode.resolve(stored: "review", override: nil) == .review, "stored review opens review")
check(MacAppMode.resolve(stored: "garbage", override: nil) == nil, "an unreadable stored value asks again")
check(MacAppMode.resolve(stored: "review", override: "remote") == .remote, "-diagMacMode remote wins over the stored review")
check(MacAppMode.resolve(stored: "remote", override: "ask") == nil, "-diagMacMode ask shows the start screen")
check(MacAppMode.resolve(stored: "remote", override: "nonsense") == .remote, "an unknown override is ignored")
check(MacAppMode.remote.logText(how: "menu") == "Mac mode: remote (menu)", "mode log line")

// Model names.
check(MacModelName.name(for: "Mac16,5") == "MacBook Pro 16-inch", "Mac16,5 is a MacBook Pro 16-inch")
check(MacModelName.name(for: "MacBookAir10,1") == "MacBook Air", "MacBookAir10,1 is a MacBook Air")
check(MacModelName.name(for: "MacBookPro99,9") == "MacBook Pro", "an unknown MacBookPro is named by family")
check(MacModelName.name(for: "Mac99,1") == "Mac", "an unknown Mac is \"Mac\"")
check(MacModelName.name(for: "") == "Mac", "an empty identifier is \"Mac\"")
let here = MacModelName.identifier()
check(!here.isEmpty && here.hasPrefix("Mac") || here.hasPrefix("iMac"), "this Mac's hw.model reads (\(here) → \(MacModelName.name(for: here)))")
for name in MacModelName.known.values { check(name.utf8.count <= 63, "\(name) fits the 63-byte peer name") }

// Link names against the real Info.plist.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
let plistURL = root.appendingPathComponent("DigiScope-Info.plist")
let plist = (try? PropertyListSerialization.propertyList(from: Data(contentsOf: plistURL), format: nil)) as? [String: Any]
let listed = plist?["NSBonjourServices"] as? [String] ?? []
check(!listed.isEmpty, "NSBonjourServices read from \(plistURL.path)")
check(LinkNameRule.choose(wish: nil, listed: listed) == ("digiscope", nil), "no wish: the default link name")
let test = LinkNameRule.choose(wish: "digiscope-t", listed: listed)
check(test.name == "digiscope-t" && test.refused == nil, "the test link name digiscope-t is listed and allowed")
let unlisted = LinkNameRule.choose(wish: "digiscope-zz", listed: listed)
check(unlisted.name == "digiscope" && unlisted.refused != nil, "an unlisted link name is refused: \(unlisted.refused ?? "")")
check(LinkNameRule.choose(wish: "Bad Name", listed: listed).name == "digiscope", "a malformed link name is refused")
check(listed.contains("_digiscope._tcp") && listed.contains("_digiscope._udp"), "the real link name stays listed")

// Battery.
check(MacPowerRule.warningInput(.init(percent: nil, onBattery: false)) == nil, "no battery: no warning input")
let mains = MacPowerRule.warningInput(.init(percent: 5, onBattery: false))
check(mains?.charging == true, "mains power at 5%: counts as charging (no warning)")
let low = MacPowerRule.warningInput(.init(percent: 8, onBattery: true))
check(low?.charging == false && abs((low?.level ?? 0) - 0.08) < 0.001, "on battery at 8%: level 0.08, not charging")
check(MacPowerRule.logText(.init(percent: 77, onBattery: false)) == "Mac power: battery 77%, on mains power", "power log line")

// Keys.
check(MacRemoteKeys.clashes.isEmpty, "Remote menu keys: no clashes \(MacRemoteKeys.clashes)")
check(MacRemoteKeys.all.contains { $0.action == "Take Photo" && $0.key == "space" && $0.modifiers.isEmpty }, "Space is the shutter")

// Fine focus (same numbers as the control panel's measured rule: 0.500 → position 128 → ask 0.5010).
let up = FocusNudge.step(lens: 0.5, steps: 1)
check(up.current == 128 && up.target == 129 && abs(up.asked - (128.75 / 255)) < 0.0001, "→ from 0.500: position 128 → 129")
let down = FocusNudge.step(lens: 0, steps: -1)
check(down.target == 0 && down.asked == 0, "← at the closest stays at 0")
let top = FocusNudge.step(lens: 1, steps: 1)
check(top.target == 255, "→ at infinity stays at 255")

// The remote's layout must not follow the keyboard (build 10 regression, iPad Air upright 2026-12-27: a keyboard squeezed
// the screen to 954x25 pt, the layout flipped to wide, the More… card closed and UR26 found no Temperature slider).
let upright = RemoteLayoutLog.flip(wide: false, width: 954, height: 1348)
let squeezed = RemoteLayoutLog.flip(wide: true, width: 954, height: 25)
check(upright.ok && upright.text == "remote layout: upright (picture above controls), screen 954x1348 pt", "layout line on a full screen: \(upright.text)")
check(!squeezed.ok && squeezed.text.contains("[REMOTE_LAYOUT_SQUEEZED]"), "layout flip on a squeezed screen is an error: \(squeezed.text)")
let remoteScreen = (try? String(contentsOf: root.appendingPathComponent("DigiScope/RemoteScreen.swift"), encoding: .utf8)) ?? ""
check(remoteScreen.contains(".ignoresSafeArea(.keyboard)"), "RemoteScreen: the keyboard does not resize the screen (.ignoresSafeArea(.keyboard))")
check(remoteScreen.contains("RemoteLayoutLog.flip("), "RemoteScreen logs its layout through RemoteLayoutLog")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
