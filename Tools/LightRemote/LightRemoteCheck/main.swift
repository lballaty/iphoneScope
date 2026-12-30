//
// File: Tools/LightRemote/LightRemoteCheck/main.swift
// Description: Mac check of Light remote (DigiScope/LightRemote.swift, plan E6): on by default below 3.5 GB of memory
//              (iPhone XR, XS, SE 2 have 3 GB), acknowledgements paced to at most 4 live pictures a second (a simulated
//              camera that waits for each acknowledgement gets 4 a second, not 12), exposure warnings once a second,
//              and nothing changed when it is off.
//              Build and run: swiftc -o /tmp/lr-check Tools/LightRemote/LightRemoteCheck/main.swift DigiScope/LightRemote.swift
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, lightremote)
// Created: 2026-12-27
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/lightremotehint): the focusing hint's show rule (LightRemoteHint)
//

import Foundation

/// The app's log is not part of this check.
enum DiagLevel { case info, warning, error }
enum CaptureDiagnostics { static func mark(_ event: String, level: DiagLevel? = nil) {} }

var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

print("== Light remote")
gate(LightRemote.defaultOn(physicalMemory: 3_000_000_000), "on by default with 3 GB (iPhone XR, XS, SE 2)")
gate(!LightRemote.defaultOn(physicalMemory: 4_000_000_000) && !LightRemote.defaultOn(physicalMemory: 6_000_000_000),
     "off by default with 4 GB or more")
gate(LightRemote.ackDelay(light: false, sinceLastAck: 0.01) == 0, "off: acknowledged at once")
gate(abs(LightRemote.ackDelay(light: true, sinceLastAck: 0.05) - 0.2) < 1e-9, "on: a picture 0.05 s after the last waits 0.2 s")
gate(LightRemote.ackDelay(light: true, sinceLastAck: 0.4) == 0, "on: a picture 0.4 s after the last is acknowledged at once")
gate(LightRemote.ackDelay(light: true, sinceLastAck: .infinity) == 0 && LightRemote.ackDelay(light: true, sinceLastAck: -1) == 0,
     "on: the first picture (no acknowledgement yet) is acknowledged at once")

/// A camera that sends the next picture when acknowledged (and at most 12 a second, as CameraModel), for 10 s.
func simulate(light: Bool) -> Double {
    var t = 0.0, lastAck = -Double.infinity, sent = 0, nextAllowed = 0.0
    while t < 10 {
        t = max(t, nextAllowed)
        sent += 1
        let arrive = t + 0.01
        let delay = LightRemote.ackDelay(light: light, sinceLastAck: arrive - lastAck)
        let ack = arrive + delay
        lastAck = ack
        nextAllowed = max(ack + 0.01, t + 1 / 12)
        t = nextAllowed
    }
    return Double(sent) / 10
}
let normal = simulate(light: false), light = simulate(light: true)
gate(normal > 10, String(format: "off: about 12 pictures a second (%.1f)", normal))
gate(light <= 4.15 && light > 3.5, String(format: "on: at most 4 pictures a second, the first at once (%.1f)", light))
gate(LightRemote.analysisInterval(light: true) == 1 && LightRemote.analysisInterval(light: false) == 0.2,
     "exposure warnings once a second when on, five times when off")

print("== Light remote focusing hint (feat/lightremotehint)")
func hint(light: Bool = true, connected: Bool = true, peaking: Bool = false, loupe: Bool = false, helper: Bool = false,
          shown: Bool = false) -> Bool {
    LightRemoteHint.shouldShow(light: light, connected: connected, peaking: peaking, loupe: loupe, focusHelper: helper,
                               shownThisSession: shown)
}
gate(hint(peaking: true) && hint(loupe: true) && hint(helper: true), "Light remote with peaking, the loupe or the focus helper: shown")
gate(!hint(), "Light remote with no aid on: not shown")
gate(!hint(light: false, peaking: true, loupe: true, helper: true), "Light remote off: never shown")
gate(!hint(connected: false, loupe: true), "no camera phone connected: not shown")
gate(!hint(peaking: true, shown: true), "already shown in this session: not again")
gate(LightRemoteHint.aidsText(peaking: true, loupe: false, focusHelper: true) == "peaking, focus helper", "the log names the aids on")
gate(LightRemoteHint.showSeconds == 20, "goes by itself after 20 s")

print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
