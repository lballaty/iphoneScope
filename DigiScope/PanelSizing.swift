//
// File: DigiScope/PanelSizing.swift
// Description: Pure logic for the control panel's hidden sizing copies (ControlPanel.tallestTab, ControlPanel.swift)
//              and FitSegments' floor widths. Build 13 gate part 2 (2027-01-01, iPhone 12, fast-shutter test): iOS wrote
//              a CPU use report, 90 s of CPU over 164 s (55 %, limit 50 % over 180 s), 11:01:28-11:04:13 UTC. 8 of its
//              19 samples were the main thread in SwiftUI's update cycle; the app frames symbolicated inside it were
//              ControlPanel.tallestTab -> colourPanel / shootPanel -> repeatRow, and FitSegments.segmentButton ->
//              FitSegmentCheck.floorWidth. The app's own [MAIN_THREAD] lines over the same minutes: the main thread at
//              36-92 % of a core with only 2-5 screen updates asked a second, so each update was expensive. Cause:
//              every rebuild of the panel (every published change of the camera model) also rebuilt its ~20 hidden
//              tab copies (every tab in every state, each capture mode), and each FitSegments row in them measured its
//              labels' longest words with UIKit again. Fix: the copies are drawn from a sizing key (the state with its
//              live readings held still) and drawn again only when that key changes (PanelSizingTabs, an Equatable
//              view), and label widths are measured once per text and size (LabelWidthCache).
//              Here: the width cache, the rebuild meter (its log lines and the self-check) and the field diff that
//              names what changed. The Mac check Tools/PanelSizing/PanelSizingCheck runs it without a phone.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 gate2 cpu)
// Created: 2027-01-01
//

import Foundation

/// Label widths measured once per (text, font size): FitSegments' floor width used to measure every label with
/// UIKit on every drawing of every row. Cleared when full (a language or text size change adds new keys).
struct LabelWidthCache {
    private var widths: [String: Double] = [:]
    private(set) var hits = 0
    private(set) var misses = 0
    let capacity: Int

    init(capacity: Int = 512) {
        self.capacity = capacity
    }

    mutating func width(of text: String, size: Double, measure: (String) -> Double) -> Double {
        let key = "\(size)|\(text)"
        if let w = widths[key] {
            hits += 1
            return w
        }
        misses += 1
        if widths.count >= capacity { widths.removeAll(keepingCapacity: true) }
        let w = measure(text)
        widths[key] = w
        return w
    }

    /// Counts since the last call, for the rebuild line.
    mutating func takeCounts() -> (measured: Int, reused: Int) {
        defer { hits = 0; misses = 0 }
        return (misses, hits)
    }
}

/// Counts the hidden sizing copies' rebuilds. They should happen only when the panel's rows can change (capture
/// mode, manual/auto, a setting that adds a row), a handful per minute at most. Each rebuild is logged with what
/// changed (the first `loggedRebuilds`, then every `laterEvery`th), and a self-check error when they come more than
/// 3 times a second for 3 s in a row (a live reading has reached the sizing key: the build 13 gate CPU report).
struct PanelSizingMeter {
    static let code = "PANEL_SIZING"
    var loggedRebuilds = 30
    var laterEvery = 100
    private(set) var rebuilds = 0
    private var watch = RedrawRateWatch(limit: 3, seconds: 3)

    struct Lines: Equatable {
        /// The info line for this rebuild, or nil when it is not logged (after the first ones).
        var info: String?
        /// The self-check error line, once.
        var error: String?
    }

    /// One rebuild at time `t` (seconds) with the names of the sizing-key fields that changed (empty: first drawing
    /// or an outside cause such as text size), and the label widths measured/reused since the last rebuild.
    mutating func rebuilt(at t: Double, changed: [String], measured: Int, reused: Int) -> Lines {
        rebuilds += 1
        let what = changed.isEmpty ? "nothing in the key (first drawing, or text size or language)" : changed.joined(separator: ", ")
        var lines = Lines()
        if rebuilds <= loggedRebuilds || rebuilds % laterEvery == 0 {
            lines.info = "panel sizing [\(Self.code)]: hidden tab copies drawn again (\(rebuilds) since launch), changed: \(what); label widths measured \(measured), reused \(reused)"
        }
        // Every rebuild counts: with the key holding live readings still, they should be rare whatever changed.
        if let r = watch.redraw(at: t, changed: false) {
            lines.error = "panel sizing SELF-CHECK FAIL [\(Self.code)]: hidden tab copies drawn again \(r.perSecond) times a second, \(r.consecutive) s in a row (last change: \(what)); a live value reaches the sizing key (ControlPanel.sizingKey) and costs main-thread CPU"
        }
        return lines
    }
}

enum PanelSizingDiff {
    /// The names of the stored properties whose values differ between two values of the same type (one level deep).
    /// Used only when the sizing copies are drawn again, to name why.
    static func changedFields<T>(_ old: T?, _ new: T) -> [String] {
        guard let old else { return [] }
        let a = Mirror(reflecting: old).children, b = Mirror(reflecting: new).children
        var out: [String] = []
        for (x, y) in zip(a, b) where String(describing: x.value) != String(describing: y.value) {
            out.append(x.label ?? "?")
        }
        return out
    }
}
