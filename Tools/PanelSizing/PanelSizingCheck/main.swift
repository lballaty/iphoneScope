//
// File: Tools/PanelSizing/PanelSizingCheck/main.swift
// Description: Mac check of the control panel sizing fix (DigiScope/PanelSizing.swift). Build 13 gate part 2
//              (2027-01-01, iPhone 12, fast-shutter test): iOS CPU use report, 55 % over 164 s; the main thread's
//              samples were in ControlPanel.tallestTab (~20 hidden tab copies rebuilt with every camera update) and
//              FitSegmentCheck.floorWidth (labels measured with UIKit on every drawing). Checks: the label width cache
//              measures a text once per size and again for a new size or text; the rebuild meter logs the first
//              rebuilds with what changed, goes quiet after, and reports the self-check error once when rebuilds come
//              more than 3 a second for 3 s (the build 13 pattern: 5 updates a second for 164 s), not for a handful a
//              minute; the field diff names the fields that changed; and a source scan that the panel draws its sizing
//              copies through PanelSizingTabs(...).equatable() from ControlPanel.sizingKey, that sizingState holds the
//              live readouts still, and that floorWidth uses the cache.
//              Usage: PanelSizingCheck <DigiScope folder>
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 gate2 cpu)
// Created: 2027-01-01
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: - Label width cache

var cache = LabelWidthCache(capacity: 4)
var measures = 0
let measure: (String) -> Double = { measures += 1; return Double($0.count) * 7 }
for _ in 0..<100 { _ = cache.width(of: "Focus + expo", size: 9.75, measure: measure) }
check("cache: one measurement for 100 drawings of the same label", measures == 1, "\(measures) measurements")
let counts = cache.takeCounts()
check("cache: counts 1 measured, 99 reused", counts.measured == 1 && counts.reused == 99, "\(counts)")
_ = cache.width(of: "Focus + expo", size: 12.0, measure: measure)
check("cache: a new text size is measured again", measures == 2, "\(measures)")
_ = cache.width(of: "Zaostření", size: 9.75, measure: measure)
check("cache: a new text (language) is measured again", measures == 3, "\(measures)")
check("cache: the cached value is the measured one", cache.width(of: "Zaostření", size: 9.75, measure: measure) == Double("Zaostření".count) * 7)
for i in 0..<10 { _ = cache.width(of: "label \(i)", size: 9.75, measure: measure) }
check("cache: full, it starts again instead of growing (13 texts, capacity 4)", measures == 13, "\(measures)")

// Measured cost: 20 hidden copies x ~12 rows x 3 labels a drawing, 5 drawings a second for 164 s (the report's window).
var timed = LabelWidthCache()
let labels = (0..<36).map { "label \($0)" }
let start = Date()
var sink = 0.0
for _ in 0..<(164 * 5 * 20) { for l in labels { sink += timed.width(of: l, size: 9.75) { Double($0.count) } } }
let perLookup = Date().timeIntervalSince(start) / Double(164 * 5 * 20 * labels.count) * 1e9
print(String(format: "measured: a cached width costs %.0f ns (%d lookups)", perLookup, 164 * 5 * 20 * labels.count))
check("cache: a cached width costs under 2 µs", perLookup < 2000 && sink > 0, String(format: "%.0f ns", perLookup))

// MARK: - Rebuild meter

var meter = PanelSizingMeter()
var infos = 0, errors = 0
// The fixed panel: a mode change a few times a minute for 10 minutes.
for i in 0..<30 {
    let l = meter.rebuilt(at: Double(i) * 20, changed: ["captureMode"], measured: 3, reused: 30)
    if l.info != nil { infos += 1 }
    if l.error != nil { errors += 1 }
}
check("meter: 30 rebuilds 20 s apart are all logged", infos == 30, "\(infos)")
check("meter: 30 rebuilds 20 s apart are no self-check error", errors == 0, "\(errors)")
var first = PanelSizingMeter()
let line = first.rebuilt(at: 0, changed: ["captureMode", "isManualExposure"], measured: 36, reused: 0).info ?? ""
check("meter: the line names what changed and the widths", line.contains("[PANEL_SIZING]") && line.contains("changed: captureMode, isManualExposure")
      && line.contains("measured 36, reused 0"), line)
var fresh = PanelSizingMeter()
let firstDrawing = fresh.rebuilt(at: 0, changed: [], measured: 0, reused: 0).info ?? ""
check("meter: a first drawing says nothing in the key changed", firstDrawing.contains("nothing in the key"), firstDrawing)

// The build 13 pattern: every camera update (5 a second) rebuilt the copies, for 164 s.
var hot = PanelSizingMeter()
infos = 0; errors = 0
var errorLine = ""
for i in 0..<(164 * 5) {
    let l = hot.rebuilt(at: Double(i) * 0.2, changed: ["iso", "exposureDuration"], measured: 0, reused: 36)
    if l.info != nil { infos += 1 }
    if let e = l.error { errors += 1; errorLine = e }
}
check("meter: 5 rebuilds a second for 164 s give the self-check error once", errors == 1, "\(errors)")
check("meter: the error names the field that reached the key", errorLine.contains("SELF-CHECK FAIL [PANEL_SIZING]") && errorLine.contains("iso, exposureDuration"), errorLine)
check("meter: the info lines stop after the first 30 (then every 100th)", infos == 30 + 820 / 100 - 0, "\(infos)")

// MARK: - Field diff

struct Sample { var iso: Float; var mode: String; var zoom: Double }
let a = Sample(iso: 100, mode: "single", zoom: 1), b = Sample(iso: 200, mode: "single", zoom: 2)
check("diff: names the changed fields", PanelSizingDiff.changedFields(a, b) == ["iso", "zoom"], "\(PanelSizingDiff.changedFields(a, b))")
check("diff: no old value, nothing named", PanelSizingDiff.changedFields(nil as Sample?, b).isEmpty)
check("diff: equal values, nothing named", PanelSizingDiff.changedFields(a, a).isEmpty)

// MARK: - Source scan

let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
guard let panel = try? String(contentsOfFile: "\(folder)/ControlPanel.swift", encoding: .utf8),
      let segments = try? String(contentsOfFile: "\(folder)/FitSegments.swift", encoding: .utf8) else {
    print("FAIL source: ControlPanel.swift or FitSegments.swift not readable in \(folder)"); exit(1)
}
check("source: the panel draws its sizing copies through PanelSizingTabs(...).equatable()",
      panel.contains("PanelSizingTabs(panel: self, key: sizingKey)\n                    .equatable()"))
let bodyStart = panel.range(of: "var body: some View {")
let bodyText = bodyStart.map { String(panel[$0.upperBound...].prefix(4000)) } ?? ""
check("source: the panel's body no longer draws tallestTab directly", !bodyText.contains("\n                tallestTab\n"))
check("source: PanelSizingTabs compares only the sizing key", panel.contains("a.key == b.key"))
if let r = panel.range(of: "static func sizingState(_ s: RemoteState) -> RemoteState {"),
   let end = panel[r.upperBound...].range(of: "return k") {
    let body = String(panel[r.upperBound..<end.lowerBound])
    for field in ["lensPosition", "exposureDuration", "iso", "exposureBias", "temperature", "tint", "zoom", "countdown",
                  "burstProgress", "pendingSaves", "shotsTaken", "focusReading", "scopeFocus?.reading", "levelTilt", "audioLevel",
                  // The first device run's [PANEL_SIZING] lines: "changed: slowShutter" once a second in a Long exposure.
                  "slowShutter?.liveDuration", "slowShutter?.liveISO", "slowShutter?.exposingSeconds", "slowShutter?.longExposureFrames",
                  // Gate round 4 rerun: "[PANEL_SIZING] … 4 times a second … last change: shake".
                  "shake", "triggerStatus"] {
        check("source: sizingState holds \(field) still", body.contains("k.\(field) ="))
    }
} else {
    check("source: sizingState found", false, "static func sizingState not found in ControlPanel.swift")
}
check("source: floorWidth uses the width cache", segments.contains("widthCache.width(of: segment.label.shown"))

if failures > 0 { print("PanelSizingCheck: \(failures) FAIL"); exit(1) }
print("PanelSizingCheck: all PASS")
