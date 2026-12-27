//
// File: Tools/RedrawRate/RedrawRateWatchCheck/main.swift
// Description: Mac check of RedrawRateWatch (DigiScope/RedrawRateWatch.swift) and of the Repeat sheet's redraw guard in
//              DigiScope/ControlPanel.swift. Build 10 regression run 2 (2026-12-27, iPad Air remote): the Repeat sheet
//              was drawn again with every live picture and state packet, its Every menu was rebuilt while open, the
//              app never went idle and the Repeat choices landed a step late. Checks: redraws with nothing changed at
//              the live-picture rate are reported once; a held stepper (every redraw a change), a short burst and a
//              slow trickle are not; the sheet is Equatable and presented with .equatable().
//              Usage: RedrawRateWatchCheck <DigiScope folder>
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 Repeat idle)
// Created: 2026-12-27
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

/// Redraws at `rate` a second from `from` for `seconds`; returns every report.
func feed(_ w: inout RedrawRateWatch, rate: Double, from: Double, seconds: Double, changed: Bool) -> [RedrawRateWatch.Report] {
    var reports: [RedrawRateWatch.Report] = []
    // Whole-number steps, so the count is exact (no floating-point drift past the end).
    for i in 0..<Int((rate * seconds).rounded()) {
        if let r = w.redraw(at: from + Double(i) / rate, changed: changed) { reports.append(r) }
    }
    return reports
}

// The build 10 case: the live picture (about 7.5 a second) plus state packets, nothing in the sheet changing.
var a = RedrawRateWatch()
let aReports = feed(&a, rate: 10, from: 0, seconds: 10, changed: false)
check("10 redraws a second with nothing changed is reported", aReports.count == 1, "\(aReports)")
check("reported after 3 whole seconds, with the rate", aReports.first?.consecutive == 3 && (aReports.first?.perSecond ?? 0) >= 9,
      "\(String(describing: aReports.first))")
check("self-check verdict FAIL", !a.passed)
check("summary names the redraws", a.summary(openSeconds: 10).contains("drawn 100 times, 100 with nothing changed"), a.summary(openSeconds: 10))

// After the fix: drawn only on changes. A held stepper changes the value on every redraw: never reported.
var b = RedrawRateWatch()
check("a held stepper (12 changes a second for 6 s) is not reported", feed(&b, rate: 12, from: 0, seconds: 6, changed: true).isEmpty && b.passed)

// A rotation or keyboard: one burst of 20 unchanged redraws in half a second, then quiet.
var c = RedrawRateWatch()
let burst = feed(&c, rate: 40, from: 0, seconds: 0.5, changed: false) + feed(&c, rate: 0.5, from: 1, seconds: 10, changed: false)
check("one short burst then quiet is not reported", burst.isEmpty && c.passed, "\(burst)")

// A slow trickle (2 a second, e.g. layout passes) stays under the limit.
var d = RedrawRateWatch()
check("2 unchanged redraws a second is not reported", feed(&d, rate: 2, from: 0, seconds: 20, changed: false).isEmpty)

// Over the limit for 2 s, quiet for 3 s, over for 2 s: never 3 in a row.
var e = RedrawRateWatch()
var eReports = feed(&e, rate: 10, from: 0, seconds: 2, changed: false)
eReports += feed(&e, rate: 10, from: 5, seconds: 2, changed: false)
check("over the limit 2 s, a quiet gap, 2 s again is not reported", eReports.isEmpty, "\(eReports)")

// Source guard: the Repeat sheet is Equatable and presented with .equatable().
let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
if let source = try? String(contentsOfFile: folder + "/ControlPanel.swift", encoding: .utf8) {
    check("RepeatPanel is Equatable", source.contains("struct RepeatPanel: View, Equatable"))
    let lines = source.components(separatedBy: "\n")
    if let i = lines.firstIndex(where: { $0.contains("RepeatPanel(settings:") }), i + 1 < lines.count {
        check("the Repeat sheet is presented with .equatable()", lines[i + 1].trimmingCharacters(in: .whitespaces).hasPrefix(".equatable()"),
              "next line: \(lines[i + 1])")
    } else {
        check("the Repeat sheet is presented", false, "RepeatPanel(settings: not found")
    }
    check("RepeatPanel runs the redraw self-check", source.contains("redraws.note(") && source.contains("redraws.closed()"))
} else {
    check("ControlPanel.swift readable", false, folder + "/ControlPanel.swift")
}

print(failures == 0 ? "RedrawRateWatchCheck: all passed" : "RedrawRateWatchCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
