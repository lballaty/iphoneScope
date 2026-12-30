//
// File: DigiScope/LogCoalescer.swift
// Description: Keeps fast-flipping states out of the always-on log without losing what they tell us. A field session
//              on 2026-12-29 (iPhone 13, wind) wrote 5.6 MB an hour, and the 4 MB log held only the last 43 minutes;
//              three motion lines made 76 % of it: "picture second" (once a second), "picture steadiness: …" (every
//              jump, every measurable/not-measurable flip) and "shake A -> B" (every change of the shake dot).
//              LogCoalescer writes a change only once the new state has held `hold` seconds (1 s), counting the
//              brief changes before it on that line, and, when `period` is set, one summary line per period in which
//              the state changed (changes, how many were logged, the time share of each state). Pure Foundation, no
//              UIKit: tested on a Mac (Tools/LogTests/LogVolumeTests.swift). Android has no such lines (PARITY.md).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30
//

import Foundation

/// One fast-flipping state (shake dot, picture measurable or not). Not thread-safe: one queue only.
struct LogCoalescer {
    /// A change that held long enough to be logged.
    struct Held: Equatable {
        /// The last logged state (the starting state before anything was logged).
        let from: String
        let to: String
        /// What the caller said about the change when it happened (who decided it, the readings then).
        let detail: String
        /// Changes since the last logged one that did not hold (not counting this one).
        let brief: Int
    }

    /// The summary of one period in which the state changed.
    struct Summary: Equatable {
        let seconds: Double
        let changes: Int
        let logged: Int
        /// Time share of each state in the period (0...1), in the order the states were first seen.
        let shares: [(state: String, share: Double)]
        let now: String

        static func == (a: Summary, b: Summary) -> Bool {
            a.seconds == b.seconds && a.changes == b.changes && a.logged == b.logged && a.now == b.now
                && a.shares.map(\.state) == b.shares.map(\.state) && a.shares.map(\.share) == b.shares.map(\.share)
        }
    }

    let hold: Double
    let period: Double?

    private(set) var logged: String
    private var state: String
    private var stateSince: Double?
    private var pending: (state: String, since: Double, detail: String)?
    private var briefSinceLogged = 0
    private var windowStart: Double?
    private var changesInWindow = 0
    private var loggedInWindow = 0
    private var timeIn: [(state: String, seconds: Double)] = []

    /// `initial`: the state before any change (not logged). `period` nil: no summary lines.
    init(initial: String, hold: Double = 1, period: Double? = 10) {
        self.hold = hold
        self.period = period
        logged = initial
        state = initial
    }

    /// The state changed at `now` (seconds, any monotonic clock). `detail` is kept for the line if the change holds.
    mutating func change(to new: String, detail: String, now: Double) {
        guard new != state else { return }
        account(until: now)
        state = new
        changesInWindow += 1
        if pending != nil { briefSinceLogged += 1 }
        if new == logged {
            // Back to what the log already says: the excursion was brief.
            pending = nil
        } else {
            pending = (new, now, detail)
        }
    }

    /// Call often (each sample): the change that has now held, if any, and the period's summary when one is due.
    mutating func tick(now: Double) -> (held: Held?, summary: Summary?) {
        var held: Held?
        if let p = pending, now - p.since >= hold {
            held = Held(from: logged, to: p.state, detail: p.detail, brief: briefSinceLogged)
            logged = p.state
            pending = nil
            briefSinceLogged = 0
            loggedInWindow += 1
        }
        guard let period else { return (held, nil) }
        guard let start = windowStart else {
            windowStart = now
            stateSince = now
            return (held, nil)
        }
        guard now - start >= period else { return (held, nil) }
        account(until: now)
        var summary: Summary?
        if changesInWindow > 0 {
            let total = max(timeIn.reduce(0) { $0 + $1.seconds }, 1e-9)
            summary = Summary(seconds: now - start, changes: changesInWindow, logged: loggedInWindow,
                              shares: timeIn.map { ($0.state, $0.seconds / total) }, now: state)
        }
        windowStart = now
        changesInWindow = 0
        loggedInWindow = 0
        timeIn = []
        return (held, summary)
    }

    /// Adds the time since the last account to the current state.
    private mutating func account(until now: Double) {
        guard let since = stateSince else { stateSince = now; return }
        let spent = max(0, now - since)
        if let i = timeIn.firstIndex(where: { $0.state == state }) {
            timeIn[i].seconds += spent
        } else {
            timeIn.append((state, spent))
        }
        stateSince = now
    }

    /// "; held 1 s after 6 brief changes" (nothing when there were none).
    static func heldSuffix(_ h: Held, hold: Double) -> String {
        h.brief == 0 ? "" : String(format: "; held %.0f s, after %d brief change%@", hold, h.brief, h.brief == 1 ? "" : "s")
    }

    /// "shake 10 s: 14 changes (2 logged); still 62%, settling 30%, shaking 8%; now settling".
    static func summaryLine(_ name: String, _ s: Summary) -> String {
        let shares = s.shares.map { String(format: "%@ %.0f%%", $0.state, $0.share * 100) }.joined(separator: ", ")
        return String(format: "%@ %.0f s: %d change%@ (%d logged); %@; now %@", name, s.seconds, s.changes,
                      s.changes == 1 ? "" : "s", s.logged, shares, s.now)
    }
}
