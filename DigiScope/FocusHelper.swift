//
// File: DigiScope/FocusHelper.swift
// Description: Scope focus helper (build 4): helps while the user turns the scope's own focus knob by hand. The
//              phone's lens is held; the loupe area's sharpness (FocusMeter, the focus aid's measurement) arrives 5
//              times a second and this turns it into what the user needs:
//              - a steady number: a median of recent readings removes shimmer spikes (one frame the air made
//                sharp or soft), then an average smooths what is left;
//              - a "best" that must hold: a new best counts only once the smoothed value has stayed near it for
//                `holdReadings` readings (about 0.6 s), so a lucky spike never sets a best the knob cannot get back to;
//              - a hint from the trend: "Sharper – keep turning", "Past best – turn back", "Getting worse – turn the
//                other way", "At best – stop here";
//              - a 0...1 level for the bar, the sound's pitch and the haptic (sharpness over the best so far).
//              Brightness-proof: the measurement divides by the picture's mean brightness, and the trend is relative.
//              Core Image free and UI free, so it is proven on a Mac (Tools/AstroMeasurements/FocusHelperCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, focus helper, GO 2026-12-12 09:32)
// Created: 2026-12-12
//

import Foundation

enum ScopeFocusOwner: String, Codable {
    case camera = "camera phone"
    case remote
}

struct ScopeFocusState: Codable, Equatable {
    let owner: ScopeFocusOwner
    var reading: FocusHelperReading?
    var awaitingFrames = false
}

/// What the helper tells the user.
enum FocusHint: String, Codable, Equatable, CaseIterable {
    case starting = "Turn the focus slowly"
    case sharper = "Sharper – keep turning"
    case worse = "Getting worse – turn the other way"
    case pastBest = "Past best – turn back"
    case atBest = "At best – stop here"
}

/// What both phones show (and the phone in hand plays) while the helper is on.
struct FocusHelperReading: Codable, Equatable {
    /// Smoothed sharpness now, and the best that held (0 until one has).
    var score: Double
    var best: Double
    /// Sharpness against the best so far, 0...1 (1 = at the best). Before a best has held: against the highest seen.
    var level: Double
    var hint: FocusHint
    /// A star's size in pixels when the area's brightest thing is a star (smaller is sharper).
    var starSize: Double?

    /// "Focus 42 · best 45 · star 3.1 px"
    var numbers: String {
        func n(_ v: Double) -> String { v < 10 ? String(format: "%.1f", v) : String(format: "%.0f", v) }
        var parts = ["Focus \(n(score))"]
        if best > 0 { parts.append("best \(n(best))") }
        if let starSize { parts.append(String(format: "star %.1f px", starSize)) }
        return parts.joined(separator: " · ")
    }
}

struct FocusHelperTracker {
    /// Readings in the shimmer median, and the weight of the newest median in the smoothed value (the number shown).
    /// (5 and 0.35 lagged 1.5-2 s behind the knob in the Mac check, 2026-12-12: too slow for a hand on a knob.)
    static let medianWindow = 3
    static let smoothing = 0.5
    /// A change of light (cloud, haze) of more than this, relative: the best and the trend start again, so it is not
    /// read as a change of focus.
    static let lightChange = 0.15
    /// A best counts once the smoothed value has stayed within `holdTolerance` of it for this many readings.
    static let holdReadings = 3
    static let holdTolerance = 0.05
    /// "At best": between these fractions of a best that held (above it, the knob is still finding new highs).
    static let atBestLow = 0.94
    static let atBestHigh = 1.06
    /// Once the user returns to a measured peak, allow normal shimmer before replacing the stop hint.
    static let returnLow = 0.90
    static let returnHigh = 1.12
    /// Trend: a straight line through the logs of the last `trendReadings` medians. It counts only when its slope is
    /// clearly larger than the scatter of the readings about it (t above `trendT`) and at least `minSlope` a reading.
    /// (Mac check 2026-12-12: a fixed threshold on the smoothed value read shimmer on a still knob as a trend.)
    static let trendReadings = 8
    static let trendT = 2.5
    static let minSlope = 0.006
    /// The best that held has climbed this far above the first one: a falling trend then means past the best.
    static let climbFraction = 1.15
    /// An initial decline can be clear even when shimmer masks the regression slope.
    static let wrongWayFraction = 0.85

    private var raw: [Double] = []
    private var medians: [Double] = []
    private(set) var smoothed: Double?
    private(set) var best = 0.0
    private var highest = 0.0
    private var firstBest: Double?
    private var candidate: (value: Double, held: Int)?
    private var risingReadings = 0
    private var steadyReadings = 0
    private var approachedBest = false
    private var passedBest = false
    private(set) var hint = FocusHint.starting
    private(set) var readings = 0
    /// The light the current best and trend belong to.
    private var light: Double?
    /// Set when the last reading restarted the helper because the light changed (for the log).
    private(set) var restartedForLight: (from: Double, to: Double)?

    /// Adds one reading (FocusMeter score; star size if any). Returns what to show.
    mutating func add(score: Double, starSize: Double? = nil, brightness: Double? = nil) -> FocusHelperReading {
        restartedForLight = nil
        if let b = brightness, b > 0 {
            if let l = light, abs(b / l - 1) > Self.lightChange {
                let count = readings
                self = FocusHelperTracker()
                readings = count
                restartedForLight = (l, b)
            }
            light = light.map { $0 + 0.2 * (b - $0) } ?? b
        }
        readings += 1
        raw.append(score)
        if raw.count > Self.medianWindow { raw.removeFirst() }
        let median = raw.sorted()[raw.count / 2]
        medians.append(median)
        if medians.count > Self.trendReadings { medians.removeFirst() }
        let s = smoothed.map { $0 + Self.smoothing * (median - $0) } ?? median
        smoothed = s
        highest = max(highest, s)

        // A best must hold: the smoothed value stays near a new high for holdReadings readings.
        if s > best * (1 + Self.holdTolerance) || best == 0 {
            if let c = candidate, s >= c.value * (1 - Self.holdTolerance) {
                candidate = (max(c.value, s), c.held + 1)
            } else {
                candidate = (s, 1)
            }
            if let c = candidate, c.held >= Self.holdReadings {
                best = c.value
                if firstBest == nil { firstBest = best }
                candidate = nil
            }
        } else {
            candidate = nil
        }

        hint = nextHint(s)
        let reference = best > 0 ? best : highest
        let level = reference > 0 ? min(1, max(0, s / reference)) : 0
        return FocusHelperReading(score: s, best: best, level: level, hint: hint, starSize: starSize)
    }

    /// Slope a reading of log(median) and its t value (slope over its standard error); nil until enough readings.
    private func trend() -> (slope: Double, t: Double)? {
        let n = medians.count
        guard n >= Self.trendReadings, medians.allSatisfy({ $0 > 0 }) else { return nil }
        let y = medians.map { log($0) }
        let xs = (0..<n).map(Double.init)
        let mx = xs.reduce(0, +) / Double(n), my = y.reduce(0, +) / Double(n)
        var sxx = 0.0, sxy = 0.0
        for i in 0..<n { sxx += (xs[i] - mx) * (xs[i] - mx); sxy += (xs[i] - mx) * (y[i] - my) }
        let slope = sxy / sxx
        var rss = 0.0
        for i in 0..<n { let r = y[i] - (my + slope * (xs[i] - mx)); rss += r * r }
        let se = (rss / Double(n - 2) / sxx).squareRoot()
        return (slope, se > 0 ? slope / se : (slope == 0 ? 0 : .infinity * (slope > 0 ? 1 : -1)))
    }

    /// A direction hint survives inconclusive frames. Once the sweep passes a measured peak, a return
    /// to that peak takes precedence over small direction changes caused by shimmer.
    private mutating func nextHint(_ s: Double) -> FocusHint {
        let t = trend()
        let rising = t.map { $0.slope > Self.minSlope && $0.t > Self.trendT } ?? false
        let falling = t.map { $0.slope < -Self.minSlope && $0.t < -Self.trendT } ?? false
        risingReadings = rising ? risingReadings + 1 : 0
        steadyReadings = t != nil && !rising && !falling ? steadyReadings + 1 : 0
        if risingReadings >= 3, best >= (firstBest ?? best) * Self.climbFraction {
            approachedBest = true
        }
        if passedBest, best > 0, s >= best * Self.returnLow, s <= best * Self.returnHigh,
           hint == .atBest || rising {
            return .atBest
        }
        if rising { return .sharper }
        let belowInitialBest = !approachedBest && best > 0 && medians.count == Self.trendReadings
            && medians.suffix(2).allSatisfy { $0 < best * Self.wrongWayFraction }
        if falling || belowInitialBest {
            if approachedBest { passedBest = true }
            return passedBest ? .pastBest : .worse
        }
        if best > 0, s >= best * Self.atBestLow, s <= best * Self.atBestHigh, steadyReadings >= Self.trendReadings {
            return .atBest
        }
        return hint
    }

    /// Start again (the user asked, or the loupe area or zoom changed).
    mutating func reset() {
        self = FocusHelperTracker()
    }
}
