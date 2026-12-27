//
// File: DigiScope/DriftArrow.swift
// Description: The drift arrow's rules (build 5 plan, Design/Night-and-Astro.md section 8): from the picture-movement
//              meter's steady drift (PictureDrift, ImageMotionMeter.swift) it decides whether the arrow shows, which way
//              it points on the upright picture, and the time until the subject leaves the view. At 40-60x without a
//              tracking mount the Moon, a planet or a resting animal slowly crosses the field; the arrow says where to
//              and how soon.
//                - The arrow shows only for a steady drift: at least `minimumSpeed`, and the reading now agrees with the
//                  ones about 5 and 11 s earlier (direction within `maximumTurn`, speed within a factor
//                  `maximumSpeedRatio`). The meter's 5 s windows then do not overlap, so the back-and-forth of a scope
//                  trembling in a breeze (which leaves a few photo px/s of random mean movement) rarely raises an arrow.
//                  The drift must also beat a tremor floor, a share of how much the checks scatter (the stronger the
//                  tremor, the faster a drift must be to show). The arrow appears about 13 s after the measurement starts.
//                - Time to leave: the subject is taken to have been centred when the measurement last (re)started (a bump
//                  from re-aiming, or the camera starting, starts it again), and it moves at the current mean velocity.
//                  The field is the photo's rectangle, cut by the eyepiece's image circle when one is seen. When that time
//                  has run out the badge says to re-centre.
//                - The arrow hides when the subject would take longer than `showWithin` to reach the edge (`hideBeyond`
//                  once shown, so it does not flicker at the limit).
//              Pure (Foundation only), so Tools/AstroMeasurements/DriftArrowCheck checks every rule on the Mac from
//              synthetic drift readings. DriftArrowLog writes the always-on log lines (state changes, a reading every
//              10 s while shown).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker)
// Created: 2026-12-26
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis):
//              the arrow shows only while the least-squares drift is sure (±33 %); the log gives the time to leave with
//              its uncertainty. Review 2026-12-27: each earlier reading keeps its own confidence, only confident ones
//              confirm, and both earlier readings (about 5 and 11 s) are always needed (the one-reading early show is gone).
//

import Foundation

/// What the badge shows: on the wire in RemoteState (raw names: don't rename).
struct DriftArrowReading: Codable, Equatable {
    /// Where the subject is heading on the upright picture, degrees clockwise from "right" (0 right, 90 down, 180 left,
    /// 270 up), in steps of `DriftArrow.degreeStep`.
    var degrees: Int
    /// Seconds until the subject leaves the view, rounded as shown (whole seconds under 2 min, whole minutes above);
    /// 0: the time has run out (the badge says to re-centre).
    var leavesIn: Int
}

enum DriftArrow {
    /// Slower than this (photo px/s) counts as still: no arrow. A trembling scope leaves a few photo px/s of random mean
    /// movement in a 5 s window; at 2 px/s a subject still takes over 12 min to leave a 3024 px wide photo from the
    /// centre, and a planet at 40-60x drifts several times faster.
    static let minimumSpeed: Float = 2.0
    /// The tremor floor: a reading must also be at least this share of its checks' scatter (PictureDrift.Reading.spread).
    /// A tremor of velocity amplitude A at f Hz leaves up to about 0.45 A / (f T) of random mean movement in a T = 5 s
    /// window, against a scatter of 0.7 A: a tenth of the scatter at 1 Hz. 0.2 keeps twice that margin. The noisier the
    /// picture, the faster a drift must be to show; in a calm the floor is minimumSpeed.
    static let spreadShare: Float = 0.2
    /// The earlier readings compared with: about this many seconds before (each at least the meter's 5 s window, so
    /// the windows do not overlap), the nearest within `compareTolerance`. Mac check (DriftArrowCheck), breeze with no
    /// drift: one lag (5 s), 45° and no tremor floor showed an arrow 21 % of the time (a 0.4 Hz sway, whose period
    /// divides 5 s, 33 %); both lags and 30°, 0.9-2.6 %; with the tremor floor as well, never.
    static let compareAfter = [5.0, 11.0]
    static let compareTolerance = 1.5
    /// History kept (seconds).
    static let historySeconds = 14.0
    /// Readings that far apart agree when their directions differ by no more than this (degrees) and their speeds by
    /// no more than this factor.
    static let maximumTurn = 30.0
    static let maximumSpeedRatio: Float = 2.0
    /// Shown while the subject would reach the edge from the centre within this many seconds; once shown, until it
    /// would take longer than `hideBeyond`.
    static let showWithin = 1800.0
    static let hideBeyond = 2400.0
    /// The arrow shows only while the least-squares drift is this sure: its standard error at most this share of the
    /// speed, so the time to leave is good to about ±33 % (research 2026-12-27, live analysis item 7).
    static let maximumRelativeError: Float = 0.33
    /// Disagreeing readings in a row before a shown arrow hides (one odd reading does not hide it).
    static let missesToHide = 2
    /// The arrow turns in these steps (degrees), so the camera phone sends a new state only when what is shown changes.
    static let degreeStep = 5
    /// Under this many seconds the time is shown in seconds, above it in minutes.
    static let secondsShownBelow = 120

    /// The view through the scope, in the upright photo's pixels: the photo's rectangle, cut by the eyepiece's image
    /// circle when one is seen (centre as a fraction of width and height, radius as a fraction of the height, as
    /// EyepieceRing.Ring at the current zoom).
    struct Field: Equatable {
        var width: Double
        var height: Double
        var circle: (centreX: Double, centreY: Double, radius: Double)?

        static func == (a: Field, b: Field) -> Bool {
            a.width == b.width && a.height == b.height && a.circle?.centreX == b.circle?.centreX
                && a.circle?.centreY == b.circle?.centreY && a.circle?.radius == b.circle?.radius
        }
    }

    /// Why the arrow is not shown (the log says which).
    enum Hidden: Equatable {
        /// No drift reading: too little detail in the picture, a bump (re-aiming), a gap in the frames, or under 2 s of checks.
        case notMeasured
        /// Moving, but no reading from about 5 s earlier to confirm the direction yet.
        case confirming(speed: Float)
        /// The reading now and the one 5 s earlier disagree (a trembling scope, a change of direction).
        case unsteady(turn: Int, speedRatio: Float)
        /// Slower than minimumSpeed.
        case still(speed: Float)
        /// Slower than the tremor floor: the scope trembles too much to tell a drift this slow.
        case trembling(speed: Float, floor: Float)
        /// Steady, but the subject would take longer than the limit to reach the edge.
        case slow(seconds: Int)
        /// The least-squares drift is not sure enough (relative error of its speed, 0.5 = ±50 %).
        case uncertain(relative: Float)

        var kind: String {
            switch self {
            case .notMeasured: return "not measured"
            case .confirming: return "confirming"
            case .unsteady: return "unsteady"
            case .still: return "still"
            case .trembling: return "trembling"
            case .slow: return "slow"
            case .uncertain: return "uncertain"
            }
        }

        var logText: String {
            switch self {
            case .notMeasured:
                return "not measured (too little detail, a bump or a gap in the frames, or under 2 s of picture checks)"
            case .confirming(let speed):
                return String(format: "confirming the direction (%.1f photo px/s; needs a reading from 5 s earlier)", speed)
            case let .unsteady(turn, ratio):
                return String(format: "direction not steady (turned %d° or speed x%.1f against 5 and 11 s earlier)", turn, ratio)
            case .still(let speed):
                return String(format: "still (%.1f photo px/s, under %.1f)", speed, DriftArrow.minimumSpeed)
            case let .trembling(speed, floor):
                return String(format: "trembling too much to tell (%.1f photo px/s, under the tremor floor %.1f)", speed, floor)
            case .slow(let seconds):
                return "too slow to show (centre to edge in \(seconds) s, over \(Int(DriftArrow.showWithin)) s)"
            case .uncertain(let relative):
                return String(format: "drift not sure enough (speed ±%.0f %%, needs ±%.0f %% or better)", relative * 100,
                              DriftArrow.maximumRelativeError * 100)
            }
        }
    }

    enum Status: Equatable {
        case shown(DriftArrowReading, speed: Float, fromCentre: Double, elapsed: Double)
        case hidden(Hidden)

        var reading: DriftArrowReading? {
            if case .shown(let r, _, _, _) = self { return r }
            return nil
        }
    }

    /// What the badge's text says.
    enum Label: Equatable {
        case seconds(Int)
        case minutes(Int)
        case recentre
    }

    /// Eight directions, for VoiceOver.
    enum Compass: String, CaseIterable {
        case right, downRight, down, downLeft, left, upLeft, up, upRight
    }

    /// Direction of a velocity on the upright picture (x right, y down): degrees clockwise from right, 0..<360, rounded
    /// to degreeStep.
    static func degrees(x: Float, y: Float) -> Int {
        var d = atan2(Double(y), Double(x)) * 180 / .pi
        if d < 0 { d += 360 }
        let step = Double(degreeStep)
        return Int((d / step).rounded() * step) % 360
    }

    /// The smaller angle between two directions (degrees, 0...180).
    static func turn(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }

    /// Seconds for a point at the photo's centre, moving at (x, y) photo px/s, to leave the field; nil when not moving.
    static func secondsToLeave(x: Float, y: Float, field: Field) -> Double? {
        let reading = PictureDrift.Reading(x: x, y: y, seconds: 0, checks: 0)
        let rect = reading.secondsToEdge(width: Float(field.width), height: Float(field.height))
        guard let c = field.circle else { return rect }
        // The image circle, in photo pixels; the start is the photo's centre.
        let cx = c.centreX * field.width, cy = c.centreY * field.height, r = c.radius * field.height
        let px = field.width / 2 - cx, py = field.height / 2 - cy
        let c0 = px * px + py * py - r * r
        let vx = Double(x), vy = Double(y)
        let a = vx * vx + vy * vy
        // The centre outside the circle (a ring far off-centre), or no movement: the rectangle alone.
        guard c0 < 0, a > 1e-9 else { return rect }
        let b = 2 * (vx * px + vy * py)
        let t = (-b + (b * b - 4 * a * c0).squareRoot()) / (2 * a)
        return min(rect ?? .infinity, t)
    }

    /// Seconds as the badge shows them (see DriftArrowReading.leavesIn).
    static func rounded(leavesIn t: Double) -> Int {
        guard t > 0 else { return 0 }
        if t < Double(secondsShownBelow) { return Int(t.rounded(.up)) }
        return max(secondsShownBelow / 60, Int((t / 60).rounded())) * 60
    }

    /// How far the badge moves up while the loupe is on (points), clear of the loupe's position box (`mapWidth` wide,
    /// 4:3, with its "Loupe 4×" label: about 30 pt over and above the box) at the bottom left and the focus aid badge at
    /// the bottom right (its top about 72 pt above the photo's bottom). On the iPhone 12 the badge sat over the box and its
    /// label (layout matrix screenshot IOS-CAM-STATE-LOUPE, 2026-12-26).
    static func loupeLift(mapWidth: Double) -> Double { max(mapWidth * 4 / 3 + 30, 72) }

    static func label(leavesIn: Int) -> Label {
        if leavesIn <= 0 { return .recentre }
        if leavesIn < secondsShownBelow { return .seconds(leavesIn) }
        return .minutes(leavesIn / 60)
    }

    static func compass(_ degrees: Int) -> Compass {
        let i = Int((Double(((degrees % 360) + 360) % 360) / 45).rounded()) % 8
        return Compass.allCases[i]
    }

    /// Diagnostics only (-diagFakeDrift "x,y", photo px/s): a steady synthetic drift in place of the meter's, so the
    /// layout matrix and the device test see the arrow without a moving subject. Nil when absent or unreadable.
    static func fakeReading(_ text: String?) -> PictureDrift.Reading? {
        guard let parts = text?.split(separator: ","), parts.count == 2,
              let x = Float(parts[0].trimmingCharacters(in: .whitespaces)),
              let y = Float(parts[1].trimmingCharacters(in: .whitespaces)) else { return nil }
        return PictureDrift.Reading(x: x, y: y, seconds: PictureDrift.window, checks: 50)
    }
}

/// Fed one drift reading a second (the camera phone's frame queue), decides what the arrow shows. One instance per
/// camera; used on one queue.
struct DriftArrowTracker {
    private(set) var shown: DriftArrowReading?
    /// Earlier readings, each with whether it passed the speed, tremor-floor and certainty gates itself: only a
    /// confident reading may confirm a later one (review 2026-12-27: a rejected reading could confirm the next).
    private var history: [(time: Double, x: Float, y: Float, confident: Bool)] = []
    /// When the measurement behind the current readings started (the subject is taken to have been centred then).
    private var startedAt: Double?
    private var misses = 0

    /// Forget everything (zoom changed, camera restarted).
    mutating func reset() { self = DriftArrowTracker() }

    mutating func update(_ reading: PictureDrift.Reading?, now: Double, field: DriftArrow.Field) -> DriftArrow.Status {
        guard let r = reading else {
            reset()
            return .hidden(.notMeasured)
        }
        if startedAt == nil { startedAt = now - r.seconds }
        history.removeAll { now - $0.time > DriftArrow.historySeconds }
        let speed = r.speed
        let floor = max(DriftArrow.minimumSpeed, DriftArrow.spreadShare * r.spread)
        let relative = r.relativeError
        // This reading's own confidence, kept with it in the history before any early return.
        let confident = speed >= floor && !(relative.map { $0 > DriftArrow.maximumRelativeError } ?? false)
        history.append((now, r.x, r.y, confident))
        guard speed >= DriftArrow.minimumSpeed else {
            shown = nil
            misses = 0
            return .hidden(.still(speed: speed))
        }
        guard speed >= floor else {
            misses += 1
            if let kept = keptOnce(speed, r, now, field) { return kept }
            shown = nil
            return .hidden(.trembling(speed: speed, floor: floor))
        }
        // The least-squares drift must be sure enough (its standard error a small share of the speed).
        if let relative, relative > DriftArrow.maximumRelativeError {
            misses += 1
            if let kept = keptOnce(speed, r, now, field) { return kept }
            shown = nil
            return .hidden(.uncertain(relative: relative))
        }
        // The readings about 5 and 11 s earlier (windows that do not overlap this one's, at lags with no common sway
        // period). Both must be present and confident (review 2026-12-27: the early path accepted one window while the
        // second was missing, and a rejected reading could confirm a later one).
        var earlier: [(time: Double, x: Float, y: Float, confident: Bool)] = []
        for lag in DriftArrow.compareAfter {
            let e = history.filter { $0.confident && abs(now - $0.time - lag) <= DriftArrow.compareTolerance }
                .min { abs(now - $0.time - lag) < abs(now - $1.time - lag) }
            guard let e else {
                return shown == nil ? .hidden(.confirming(speed: speed)) : keepShown(speed, r, now, field)
            }
            earlier.append(e)
        }
        var turn = 0.0, ratio: Float = 1, slowest = Float.infinity
        for e in earlier {
            let then = (e.x * e.x + e.y * e.y).squareRoot()
            slowest = min(slowest, then)
            turn = max(turn, DriftArrow.turn(atan2(Double(r.y), Double(r.x)) * 180 / .pi, atan2(Double(e.y), Double(e.x)) * 180 / .pi))
            ratio = max(ratio, then > 0 ? max(speed, then) / min(speed, then) : .infinity)
        }
        guard slowest >= DriftArrow.minimumSpeed, turn <= DriftArrow.maximumTurn, ratio <= DriftArrow.maximumSpeedRatio else {
            misses += 1
            if let kept = keptOnce(speed, r, now, field) { return kept }
            shown = nil
            return .hidden(.unsteady(turn: Int(turn.rounded()), speedRatio: ratio.isFinite ? ratio : 99))
        }
        misses = 0
        return keepShown(speed, r, now, field)
    }

    /// One odd reading (under the tremor floor, or disagreeing): a shown arrow keeps what it showed; nil when it hides.
    private func keptOnce(_ speed: Float, _ r: PictureDrift.Reading, _ now: Double, _ field: DriftArrow.Field) -> DriftArrow.Status? {
        guard let s = shown, misses < DriftArrow.missesToHide else { return nil }
        return .shown(s, speed: speed, fromCentre: DriftArrow.secondsToLeave(x: r.x, y: r.y, field: field) ?? .infinity,
                      elapsed: now - (startedAt ?? now))
    }

    private mutating func keepShown(_ speed: Float, _ r: PictureDrift.Reading, _ now: Double,
                                    _ field: DriftArrow.Field) -> DriftArrow.Status {
        let fromCentre = DriftArrow.secondsToLeave(x: r.x, y: r.y, field: field) ?? .infinity
        let limit = shown == nil ? DriftArrow.showWithin : DriftArrow.hideBeyond
        guard fromCentre <= limit else {
            shown = nil
            return .hidden(.slow(seconds: fromCentre.isFinite ? Int(fromCentre.rounded()) : Int.max))
        }
        let elapsed = now - (startedAt ?? now)
        let reading = DriftArrowReading(degrees: DriftArrow.degrees(x: r.x, y: r.y),
                                        leavesIn: DriftArrow.rounded(leavesIn: fromCentre - elapsed))
        shown = reading
        return .shown(reading, speed: speed, fromCentre: fromCentre, elapsed: elapsed)
    }
}

/// The always-on log lines for the arrow on the camera phone (any status, shown or not on its own screen: the remote
/// may show it): one line when it appears, hides or the reason it is hidden changes, and while shown a reading every
/// `interval` seconds. Used on one queue.
struct DriftArrowLog {
    static let interval = 10.0
    private var lastKind = ""
    private var lastReadingAt = -Double.infinity

    /// `drift`: the reading behind the status, for the confidence of the time to leave (least-squares error) and the
    /// old plain-mean velocity beside the fitted one.
    mutating func line(_ status: DriftArrow.Status, now: Double, drift: PictureDrift.Reading? = nil) -> String? {
        switch status {
        case let .shown(r, speed, fromCentre, elapsed):
            let first = lastKind != "shown"
            lastKind = "shown"
            guard first || now - lastReadingAt >= Self.interval else { return nil }
            lastReadingAt = now
            let sure = drift.flatMap { d in d.relativeError.map { rel in
                String(format: ", speed ±%.0f %% (leaves view in %d ±%d s), plain mean %.1f, %.1f photo px/s", rel * 100, r.leavesIn,
                       Int((Double(rel) * Double(r.leavesIn)).rounded()), d.meanX, d.meanY)
            } } ?? ""
            return String(format: "drift arrow: %@ heading %d° (%@), %.1f photo px/s, centre to edge %.0f s, %.0f s since the measurement started, %@%@",
                          first ? "shown," : "reading:", r.degrees, DriftArrow.compass(r.degrees).rawValue, speed,
                          fromCentre, elapsed,
                          r.leavesIn > 0 ? "leaves view in \(r.leavesIn) s" : "time run out: re-centre", sure)
        case .hidden(let why):
            guard why.kind != lastKind else { return nil }
            lastKind = why.kind
            return "drift arrow: hidden – \(why.logText)"
        }
    }
}
