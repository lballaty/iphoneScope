//
// File: DigiScope/RedrawRateWatch.swift
// Description: Counts how often a sheet is drawn again with nothing it shows changed, per second, and reports once
//              when that stays above a limit. Build 10 regression run 2 (2026-12-27, iPad Air as the remote): the
//              Repeat sheet was drawn again with every live picture (about 7 a second) and every camera state packet,
//              because its parent screen redraws with each one. Its Every menu was rebuilt while open, the app never
//              went idle (every test action waited its full 60 s), the "30 s" choice never landed and Repeat was left
//              on. Pure logic, so the Mac check (Tools/RedrawRate/RedrawRateWatchCheck) runs it without a phone.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 Repeat idle)
// Created: 2026-12-27
//

import Foundation

struct RedrawRateWatch {
    /// More than this many redraws a second with nothing changed counts as an "over" second.
    var limit = 3
    /// This many over seconds in a row are reported (a rotation or a keyboard gives one short burst, not this).
    var seconds = 3

    struct Report: Equatable {
        /// Redraws with nothing changed in the last whole second.
        let perSecond: Int
        /// Whole seconds in a row above the limit.
        let consecutive: Int
    }

    private(set) var total = 0
    private(set) var unchanged = 0
    /// The most redraws with nothing changed in any one whole second.
    private(set) var peak = 0
    private(set) var reported = false
    private var windowStart: Double?
    private var inWindow = 0
    private var overRun = 0

    init(limit: Int = 3, seconds: Int = 3) {
        self.limit = limit
        self.seconds = seconds
    }

    /// One redraw at time `t` (seconds). `changed`: something the sheet shows differs from its last drawing.
    /// Returns a report once, the first time the rate has been above the limit for `seconds` whole seconds in a row.
    mutating func redraw(at t: Double, changed: Bool) -> Report? {
        total += 1
        if windowStart == nil { windowStart = t }
        var lastClosed = 0
        while let start = windowStart, t >= start + 1 {
            lastClosed = inWindow
            peak = max(peak, inWindow)
            overRun = inWindow > limit ? overRun + 1 : 0
            inWindow = 0
            if t - start >= 2 {
                // At least one whole quiet second passed: the run is broken; start the next second here.
                overRun = 0
                windowStart = t
            } else {
                windowStart = start + 1
            }
        }
        if !changed {
            unchanged += 1
            inWindow += 1
        }
        guard !reported, overRun >= seconds else { return nil }
        reported = true
        return Report(perSecond: lastClosed, consecutive: overRun)
    }

    /// The close-of-sheet line's detail: how long it was open, how often drawn, and how often with nothing changed.
    func summary(openSeconds: Double) -> String {
        "open \(Int(openSeconds.rounded())) s, drawn \(total) times, \(unchanged) with nothing changed (most \(max(peak, inWindow)) in one second)"
    }

    /// The self-check verdict for the close-of-sheet line.
    var passed: Bool { !reported }
}
