//
// File: Tools/RedrawRate/RedrawRateWatchCheck/main.swift
// Description: Mac check of RedrawRateWatch (DigiScope/RedrawRateWatch.swift) and of the Repeat sheet's redraw guard in
//              DigiScope/ControlPanel.swift. Build 10 regression run 2 (2026-12-27, iPad Air remote): the Repeat sheet
//              was drawn again with every live picture and state packet, its Every menu was rebuilt while open, the
//              app never went idle and the Repeat choices landed a step late. Checks: redraws with nothing changed at
//              the live-picture rate are reported once; a held stepper (every redraw a change), a short burst and a
//              slow trickle are not; the sheet is Equatable and presented with .equatable().
//              Also (batch fixes): every menu in the control panel sits in a StableMenu; the Settings and Appearance
//              sheets are Equatable, presented with .equatable() on both screens, and run the redraw self-check.
//              Usage: RedrawRateWatchCheck <DigiScope folder>
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 Repeat idle)
// Created: 2026-12-27
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 run 4b Every menu): Repeat, Settings and Appearance sheets presented through QuietSheet
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): panel menus in StableMenu; Settings and Appearance sheets stable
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
    // The panel's own menus: the panel is drawn again with every live picture on the remote, so each menu sits in a
    // StableMenu (key: what it shows) and is not rebuilt while open (batch fixes 2026-12-27).
    for (what, marker) in [("Stack frames", "Picker(\"Stack frames\""), ("Dark frames", "Button(\"Take dark frames"),
                           ("Burst Keep", "Picker(\"Keep\""), ("Pre-capture", "Picker(\"Pre-capture\"")] {
        guard let i = lines.firstIndex(where: { $0.contains(marker) }) else {
            check("\(what) menu found", false, marker); continue
        }
        let before = lines[max(0, i - 3)..<i]
        check("\(what) menu inside a StableMenu", before.contains { $0.contains("StableMenu(key:") }, "no StableMenu(key: in the 3 lines before \(marker)")
    }
    let menus = lines.indices.filter { lines[$0].contains(".pickerStyle(.menu)") || lines[$0].trimmingCharacters(in: .whitespaces) == "Menu {" }
    for i in menus {
        let before = lines[max(0, i - 12)..<i]
        check("ControlPanel.swift:\(i + 1) menu inside a StableMenu", before.contains { $0.contains("StableMenu(key:") },
              "a menu in the panel without StableMenu is rebuilt with every live picture: \(lines[i].trimmingCharacters(in: .whitespaces))")
    }
} else {
    check("ControlPanel.swift readable", false, folder + "/ControlPanel.swift")
}

// The Settings and Appearance sheets (they hold a closure, so the screens' per-picture redraws drew them again and
// rebuilt their open menus): Equatable, presented with .equatable() at every call site, with the redraw self-check.
for (sheet, file, code) in [("SetupsSheet", "SetupsView.swift", "SETTINGS_SHEET_REDRAWS"), ("AppearanceSheet", "AppearanceView.swift", "APPEARANCE_SHEET_REDRAWS")] {
    guard let source = try? String(contentsOfFile: folder + "/" + file, encoding: .utf8) else {
        check("\(file) readable", false, folder + "/" + file); continue
    }
    check("\(sheet) is Equatable", source.contains("struct \(sheet): View, Equatable"))
    check("\(sheet) runs the redraw self-check", source.contains("SheetRedrawMeter(") && source.contains(code)
          && source.contains("redraws.note(") && source.contains("redraws.closed()"))
    var sites = 0
    for screen in ["RemoteScreen.swift", "CameraScreen.swift"] {
        guard let s = try? String(contentsOfFile: folder + "/" + screen, encoding: .utf8) else { continue }
        let l = s.components(separatedBy: "\n")
        for i in l.indices where l[i].contains("\(sheet)(") {
            sites += 1
            // The first modifier after the call (a trailing closure may take a few lines) must be .equatable().
            let next = l[(i + 1)..<min(l.count, i + 6)].map { $0.trimmingCharacters(in: .whitespaces) }.first { $0.hasPrefix(".") }
            check("\(screen):\(i + 1) \(sheet) presented with .equatable()", next?.hasPrefix(".equatable()") == true, "first modifier: \(next ?? "none")")
        }
    }
    check("\(sheet) presented on both screens", sites >= 2, "\(sites) call sites")
}

// E21 (battery package review 2026-12-27): nothing that changes with every live picture may be observed by the whole
// remote screen. Remote focus peaking's marks were an @Published value on a @StateObject of RemoteScreen, which rebuilt
// the screen per frame with peaking on; they now go into LiveFrameStore, read only by the picture's LiveFrameReader.
if let peaking = try? String(contentsOfFile: folder + "/PeakingOverlay.swift", encoding: .utf8),
   let screen = try? String(contentsOfFile: folder + "/RemoteScreen.swift", encoding: .utf8),
   let store = try? String(contentsOfFile: folder + "/LiveFrameStore.swift", encoding: .utf8) {
    let remoteClass = peaking.components(separatedBy: "final class RemotePeaking").dropFirst().first?
        .components(separatedBy: "\n}\n").first ?? ""
    check("RemotePeaking publishes nothing (not an ObservableObject, no @Published)",
          !remoteClass.isEmpty && !remoteClass.contains("@Published") && !peaking.contains("final class RemotePeaking: ObservableObject"))
    check("RemoteScreen does not observe RemotePeaking", !screen.contains("@StateObject private var remotePeaking")
          && !screen.contains("@ObservedObject private var remotePeaking"))
    check("peaking marks live in LiveFrameStore and reach the picture from it",
          store.contains("@Published private(set) var peakMarks") && screen.contains("peakMarks: peaking ? link.live.peakMarks : nil"))
    check("RemoteScreen observes no other per-picture object", !screen.contains("@StateObject private var live")
          && !screen.contains("@ObservedObject var live"))
} else {
    check("PeakingOverlay.swift, RemoteScreen.swift and LiveFrameStore.swift readable", false, folder)
}

// The presentations (build 10 run 4b, 62c4bd6): an Equatable sheet body was not enough. A .sheet on a view drawn again
// with every live picture still handed the open sheet a new view each time, and with its Every menu open the iPad
// remote never went idle. These sheets are presented through QuietSheet (StableMenu.swift), with its own self-check.
for (file, flag, code) in [("ControlPanel.swift", "showRepeat", "REPEAT_SHEET_UPDATES"),
                           ("RemoteScreen.swift", "showSetups", "SETTINGS_SHEET_UPDATES"),
                           ("RemoteScreen.swift", "showAppearance", "APPEARANCE_SHEET_UPDATES")] {
    guard let source = try? String(contentsOfFile: folder + "/" + file, encoding: .utf8) else {
        check("\(file) readable", false, folder + "/" + file); continue
    }
    check("\(file) \(flag): not a plain .sheet on the redrawing screen", !source.contains(".sheet(isPresented: $\(flag))"))
    check("\(file) \(flag): presented through QuietSheet with its self-check",
          source.contains("QuietSheet(isPresented: $\(flag),") && source.contains("code: \"\(code)\""))
}
if let menu = try? String(contentsOfFile: folder + "/StableMenu.swift", encoding: .utf8) {
    check("QuietSheet compares before drawing (Equatable, used as an EquatableView)",
          menu.contains("struct QuietSheet<Key: Equatable, Content: View>: View, Equatable") && menu.contains("func quiet() -> EquatableView<Self>"))
    check("QuietSheet counts its presentation updates", menu.contains("let _ = noteUpdate()") && menu.contains("box.meter?.closed()"))
} else {
    check("StableMenu.swift readable", false, folder + "/StableMenu.swift")
}
let quietUses = ["ControlPanel.swift", "RemoteScreen.swift"].compactMap { try? String(contentsOfFile: folder + "/" + $0, encoding: .utf8) }
    .map { $0.components(separatedBy: "QuietSheet(isPresented:").count - 1 }.reduce(0, +)
let quietCalls = ["ControlPanel.swift", "RemoteScreen.swift"].compactMap { try? String(contentsOfFile: folder + "/" + $0, encoding: .utf8) }
    .map { $0.components(separatedBy: "}.quiet())").count - 1 }.reduce(0, +)
check("every QuietSheet is used with .quiet() (otherwise it is redrawn with the screen)", quietUses == quietCalls && quietUses >= 3,
      "\(quietUses) QuietSheet, \(quietCalls) .quiet()")

print(failures == 0 ? "RedrawRateWatchCheck: all passed" : "RedrawRateWatchCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
