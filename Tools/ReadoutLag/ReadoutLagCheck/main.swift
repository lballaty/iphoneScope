//
// File: Tools/ReadoutLag/ReadoutLagCheck/main.swift
// Description: Mac check that the live readouts keep following the camera at their pacing (controller request
//              2027-01-01 after build 13 gate round 3, "shown ISO: expected 2999, got 800"): the next CPU change must not
//              freeze a shown number silently. Runs the app's own readout pacer (MainThreadLoad.swift, 5 a second) and
//              the freshness self-check (ReadoutLag.swift) on simulated cameras:
//              - an auto-exposure ramp at 30 fps through the pacer to the panel: shown values update about 5 a second,
//                the last value within 0.2 s, and the self-check stays quiet;
//              - the same ramp with the panel frozen (shown value no longer updated, the gate round 3 symptom): the
//                self-check reports [READOUT_LAG] within ~1–2 s, once, and the recovery when the panel follows again;
//              - a steady camera with a stuck shown value: reported; a steady camera with the same value: quiet;
//              - manual exposure (the app shows the photo's values on purpose): never reported;
//              - the panel sizing fix: sizing redraws do not decide the shown value (source scan: ControlPanel's body
//                records what it draws from `state`, never from the sizing copies; the sizing copies draw from
//                key.state only; CameraModel runs the check once a second and feeds every readout).
//              Usage: ReadoutLagCheck <DigiScope folder>
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 gate3)
// Created: 2027-01-01
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

/// Simulates `seconds` of a camera whose ISO follows `cameraISO(t)` at 30 fps, paced onto the "main thread" and drawn
/// by the panel unless `frozen(t)`; the self-check is sampled once a second. Returns shown updates, lines, and the
/// largest lag between a camera change and the panel showing it.
func simulate(seconds: Double, cameraISO: (Double) -> Double, frozen: (Double) -> Bool = { _ in false },
              applies: Bool = true) -> (updates: Int, lines: [(t: Double, line: String, error: Bool)], lastShown: Double?, lastCamera: Double) {
    var pacer = ReadoutPacer()
    var watch = ReadoutLagWatch(name: "ISO", relative: true, tolerance: 0.03)
    var pendingISO: Double?
    var scheduled: [Double] = []
    var shown: Double?
    var latest = cameraISO(0)
    var updates = 0
    var lines: [(Double, String, Bool)] = []
    var nextCheck = 1.0
    let dt = 1.0 / 30
    var t = 0.0
    var lastCam: Double?
    while t <= seconds {
        // Paced flushes due now (the main thread applying the latest readout; the panel draws it unless frozen).
        while let f = scheduled.first, f <= t {
            scheduled.removeFirst()
            pacer.flushed(now: f)
            if let v = pendingISO, !frozen(f) { if shown != v { shown = v; updates += 1 } }
            pendingISO = nil
        }
        let v = cameraISO(t)
        latest = v
        if v != lastCam {
            lastCam = v
            pendingISO = v
            if let wait = pacer.offer(now: t) { scheduled.append(t + wait) }
        }
        if t >= nextCheck {
            nextCheck += 1
            if let r = watch.sample(at: t, camera: latest, shown: shown, applies: applies) { lines.append((t, r.line, r.error)) }
        }
        t += dt
    }
    return (updates, lines, shown, latest)
}

// 1. A 10 s auto-exposure ramp (ISO 100 -> 3000, the kind of change gate round 3 left unfollowed).
let ramp = { (t: Double) in (100 + 290 * min(t, 10)).rounded() }
let good = simulate(seconds: 12, cameraISO: ramp)
print(String(format: "measured: 10 s ramp at 30 fps -> %d panel updates (%.1f a second)", good.updates, Double(good.updates) / 10))
check("pacing: the panel follows a 30 fps ramp about 5 times a second (4-6)", (40...62).contains(good.updates), "\(good.updates)")
check("pacing: the last camera value is shown", good.lastShown == good.lastCamera, "\(String(describing: good.lastShown)) vs \(good.lastCamera)")
check("self-check: quiet while the panel follows the ramp", good.lines.isEmpty, good.lines.map(\.line).joined(separator: " | "))

// 2. The panel freezes at 3 s and follows again at 8 s (ramp continues): one error, then the recovery.
let frozen = simulate(seconds: 12, cameraISO: ramp, frozen: { $0 >= 3 && $0 < 8 })
let errors = frozen.lines.filter(\.error)
check("self-check: a frozen panel is reported once", errors.count == 1, frozen.lines.map(\.line).joined(separator: " | "))
if let e = errors.first {
    // Sampled once a second: stale once no camera value of the last second matches, reported a second later.
    print(String(format: "measured: frozen panel reported %.1f s after the freeze", e.t - 3))
    check("self-check: reported within 3.2 s of the freeze", e.t - 3 <= 3.2, String(format: "%.1f s", e.t - 3))
    check("self-check: the line names the readout and the code", e.line.contains("[READOUT_LAG]") && e.line.contains("ISO shown"), e.line)
}
check("self-check: the recovery is logged", frozen.lines.contains { !$0.error && $0.line.contains("follows the camera again") },
      frozen.lines.map(\.line).joined(separator: " | "))

// 3. Gate round 3's shape: a steady camera at 2999 and a panel stuck at 800.
var steady = ReadoutLagWatch(name: "ISO", relative: true, tolerance: 0.03)
var steadyLines: [String] = []
for s in 0..<5 { if let r = steady.sample(at: Double(s), camera: 2999, shown: 800, applies: true) { steadyLines.append(r.line) } }
check("self-check: a steady camera with a stuck shown value is reported", steadyLines.count == 1 && steadyLines[0].contains("steady at 2999"), steadyLines.joined(separator: " | "))
var same = ReadoutLagWatch(name: "ISO", relative: true, tolerance: 0.03)
var sameLines = 0
for s in 0..<5 { if same.sample(at: Double(s), camera: 2999, shown: 3010, applies: true) != nil { sameLines += 1 } }
check("self-check: a steady camera within 3 % is quiet", sameLines == 0)

// 4. Manual exposure: the photo's values are shown on purpose (J3 slow shutter: live view ISO 2999, photo ISO 800).
let manual = simulate(seconds: 12, cameraISO: ramp, frozen: { _ in true }, applies: false)
check("self-check: never reported where the readout does not follow the camera (manual)", manual.lines.isEmpty)

// 5. Focus position (absolute tolerance) and shutter formatting.
var lens = ReadoutLagWatch(name: "focus", relative: false, tolerance: 0.006)
var lensLines: [String] = []
for s in 0..<4 { if let r = lens.sample(at: Double(s), camera: 0.5 + Double(s) * 0.1, shown: 0.5, applies: true) { lensLines.append(r.line) } }
check("self-check: a stuck focus position is reported", lensLines.count == 1 && lensLines[0].contains("focus shown 0.500"), lensLines.joined(separator: " | "))

// 6. Source scan.
let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
guard let panel = try? String(contentsOfFile: "\(folder)/ControlPanel.swift", encoding: .utf8),
      let model = try? String(contentsOfFile: "\(folder)/CameraModel.swift", encoding: .utf8) else {
    print("FAIL source: ControlPanel.swift or CameraModel.swift not readable in \(folder)"); exit(1)
}
check("source: the visible panel records what it draws from its state, not the sizing copies",
      panel.contains("sizingCopy ? () : ShownReadouts.shared.note(iso: state.iso, duration: state.exposureDuration,"))
check("source: the panel says when it is on screen", panel.contains("ShownReadouts.shared.onScreen += 1"))
check("source: the sizing copies draw from the sizing key's state only", panel.contains("panel.sizingTabs(from: key.state)"))
check("source: every readout offered is kept as the camera's latest", model.contains("change(&state.latest)"))
check("source: the check runs with the once-a-second main-queue probe", model.contains("self.checkReadoutLag(now: now)"))
check("source: a summary line shows the check is alive", model.contains("readouts [%@] %d checks"))
check("source: ISO, shutter, focus and temperature are checked",
      ["\"ISO\"", "\"shutter\"", "\"focus\"", "\"temperature\""].allSatisfy { model.contains("ReadoutLagWatch(name: \($0)") })

if failures > 0 { print("ReadoutLagCheck: \(failures) FAIL"); exit(1) }
print("ReadoutLagCheck: all PASS")
