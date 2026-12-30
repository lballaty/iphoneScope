//
// File: Tools/PhotoTransfer/TransferReminderRuleCheck/main.swift
// Description: Mac check of when "Photos are saved on: … – right for “…”?" is shown after loading a framing or
//              configuration (DigiScope/TransferReminderRule.swift, operator 2026-12-30): never with no remote and the
//              default Camera phone; with a remote once per session per destination; a changed destination asks again;
//              no remote but photos set to go to one: once. Then a scan of the app's source that FAILS when the service
//              stops asking the rule or stops logging both outcomes, or the reminder goes see-through or stops waiting
//              for Settings and the More… card.
//              Build: xcrun swiftc -o /tmp/TransferReminderRuleCheck Tools/PhotoTransfer/TransferReminderRuleCheck/main.swift \
//                     DigiScope/TransferReminderRule.swift
//              Run:   /tmp/TransferReminderRuleCheck DigiScope   (run by Tools/run-mac-checks.sh). Exit 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopeui)
// Created: 2026-12-30
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

let phone = "Camera phone", remote = "Remote", both = "Both"
func decide(_ connected: Bool, _ destination: String, _ shown: Set<String> = []) -> TransferReminderRule.Decision {
    TransferReminderRule.decide(remoteConnected: connected, destination: destination, defaultDestination: phone, shownThisSession: shown)
}

// The operator's case: iPhone 13 alone, loading Landscape, Birds, … : nothing to choose, so nothing asked.
let alone = decide(false, phone)
check("no remote, Camera phone: not shown", !alone.shows, alone.reason)
check("no remote, Camera phone: says why", alone.reason.contains("no remote connected"), alone.reason)
check("no remote, Camera phone, ever: still not shown", !decide(false, phone, [phone, remote]).shows)

// A remote connected: the first load asks, the next ones do not.
let first = decide(true, phone)
check("remote connected, first load: shown", first.shows && first.reason.contains("first time this session"), first.reason)
let second = decide(true, phone, [phone])
check("remote connected, next load: not shown", !second.shows && second.reason.contains("already asked"), second.reason)
check("destination changed to Both: asked again", decide(true, both, [phone]).shows)
check("Both, already asked: not again", !decide(true, both, [phone, both]).shows)

// No remote, but photos are set to go to one: they wait on this phone; worth saying once.
let waiting = decide(false, remote)
check("no remote, Remote: shown once", waiting.shows && waiting.reason.contains("set to go to Remote"), waiting.reason)
check("no remote, Remote, already asked: not again", !decide(false, remote, [remote]).shows)
check("no remote, Both: shown", decide(false, both).shows)

// Simulated session: ten loads alone, then a remote joins, then five more loads.
var shown: Set<String> = []
var count = 0
for i in 0..<15 {
    let d = decide(i >= 10, phone, shown)
    if d.shows { count += 1; shown.insert(phone) }
}
check("session: 15 loads, shown once (after the remote joined)", count == 1, "\(count)")

// MARK: Source scan
let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
func source(_ file: String) -> String { (try? String(contentsOfFile: "\(dir)/\(file)", encoding: .utf8)) ?? "" }
let service = source("PhotoTransferService.swift"), view = source("PhotoDestinationView.swift")
let camera = source("CameraScreen.swift"), remoteScreen = source("RemoteScreen.swift")
check("scan: files read", !service.isEmpty && !view.isEmpty && !camera.isEmpty && !remoteScreen.isEmpty)
check("scan: the service asks the rule", service.contains("TransferReminderRule.decide("))
check("scan: shown and not shown are both logged with the reason",
      service.contains("reminder not shown after loading") && service.contains("decision.reason"))
if let start = view.range(of: "struct TransferReminder: View"), let end = view.range(of: "struct TransferStripLine") {
    let body = String(view[start.lowerBound..<end.lowerBound])
    check("scan: the reminder is opaque (no chip or opacity background)", body.contains(".background(.themePanel") &&
          !body.contains("themeChip") && !body.contains(".opacity("))
    check("scan: the reminder waits while something is open", body.contains("heldBy"))
} else { check("scan: TransferReminder found", false) }
for (name, text) in [("camera phone", camera), ("remote", remoteScreen)] {
    let lines = text.components(separatedBy: "\n").filter { $0.contains("TransferReminder(") }
    check("scan: \(name) holds the reminder while Settings or More… is open",
          !lines.isEmpty && lines.allSatisfy { $0.contains("heldBy:") }, lines.joined(separator: " | "))
}

print(failures == 0 ? "TransferReminderRuleCheck: all passed" : "TransferReminderRuleCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
