//
// File: DigiScope/BatteryPolicy.swift
// Description: The battery package's decisions (operator 2026-12-27, research RESEARCH-camera-link-display-power.md),
//              pure Foundation so the Mac check (Tools/BatteryPolicy/BatteryPolicyCheck) runs them without a phone:
//              - LocationMode / LocationPlan: how "Record location and direction" keeps its position. "When I move"
//                (default): a coarse fix that updates only after ~30 m of movement, made precise for 15 s around each
//                photo; "Once per session": one precise fix (20 m or 60 s), then location stops; "Always precise":
//                the continuous best fix of build 11. Operator, verbatim: "GPS once per session doesn't seem good
//                unless the user chooses that. so would say fine but make it configurable since the user may be
//                walking around".
//              - StreamRate: the live-picture rate the remote asks for (12 a second while it is used, 4 idle, 1 after
//                2 min idle, 0 with its screen off or the app in the background), capped by a light remote (E6) and,
//                on the camera, by heat, camera pressure and the power saver; 0 while a Lucky or Stack run takes its
//                frames. Since feat/focusstreamrate (2026-12-30) "used" also means: peaking, the loupe (and its focus
//                aid) or the focus helper shown, a touch in the last 20 s, or the picture itself changing in the last
//                20 s (PictureActivity), the last only up to 10 min after a touch. See "Focusing by hand" below.
//              - PictureActivity: is the live picture changing (the scope's knob turned, the view moved)? Compares a
//                48 x 64 grey copy of each received picture with the last one that counted as a change: the mean
//                difference (movement, shake) and the edge energy (sharpness, the usual gradient focus measure).
//              - StaticScene: the picture and the phone both still (and nobody touching) for 10 s, so the power saver
//                may take the camera from 15 to 10 frames a second.
//              - HeavyRunCooldown: a pause before the next Lucky or Stack run while the phone is hot.
//              - CameraPressure: AVCaptureDevice.SystemPressureState levels as plain values.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/batterypackage)
// Created: 2026-12-27
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              battery review fixes): Once per session deadline without a fix; seed, shot, stationary and late-fix rules
//              (the same limits as Android's LocationPlan in feat/batterypackageandroid 73da93a)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              geofix): photo accuracy rule (50 m preferred, best up to 100 m at the end of the wait, worse left out:
//              decideShotFix) and fixUsableNow for the status, the same as Android
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/focusstreamrate): StreamRate keeps the full rate while someone focuses the scope by hand (field
//              report 2026-12-29, "impossible to focus the scope"): overlays, a 20 s touch hold, PictureActivity
//

import Foundation

// MARK: - Location

/// How "Record location and direction" keeps its position. Stored on the camera phone by raw value.
enum LocationMode: String, Codable, CaseIterable {
    case whenMoving = "move"
    case oncePerSession = "once"
    case alwaysPrecise = "precise"

    static let settingKey = "locationMode"
    static let standard = LocationMode.whenMoving

    static func from(_ raw: String?) -> LocationMode { raw.flatMap(LocationMode.init(rawValue:)) ?? standard }

    /// For the log (English).
    var logName: String {
        switch self {
        case .whenMoving: return "when I move"
        case .oncePerSession: return "once per session"
        case .alwaysPrecise: return "always precise"
        }
    }
}

/// What Core Location should do now for a mode (main thread decisions, applied by CaptureGeoSource).
struct LocationPlan: Equatable {
    /// Location updates running at all.
    var run: Bool
    /// Desired accuracy in metres (0: the best the phone has).
    var accuracyM: Double
    /// Metres of movement before a new update (0: every update).
    var distanceFilterM: Double

    /// A position at least this good ends "Once per session".
    static let goodEnoughM = 20.0
    /// "Once per session" gives up waiting for a good fix after this long and keeps the best it has.
    static let onceTimeout: TimeInterval = 60
    /// "When I move" between photos: coarse accuracy, updates after this much movement.
    static let movingAccuracyM = 100.0
    static let movingDistanceM = 30.0
    /// Around each photo, "When I move" asks for the best fix for this long.
    static let photoBoost: TimeInterval = 15
    /// "Always precise" (build 11's behaviour).
    static let preciseDistanceM = 5.0

    /// - Parameters:
    ///   - wanted: the setting is on, the camera runs and location is allowed.
    ///   - startedAt: when this location session started (camera start or the setting turned on).
    ///   - bestAccuracyM: the best horizontal accuracy so far in this session (nil: no fix yet).
    ///   - boostUntil: until when a photo asked for the best fix (When I move).
    static func plan(mode: LocationMode, wanted: Bool, now: Date, startedAt: Date, bestAccuracyM: Double?,
                     boostUntil: Date?) -> LocationPlan {
        guard wanted else { return LocationPlan(run: false, accuracyM: 0, distanceFilterM: 0) }
        switch mode {
        case .alwaysPrecise:
            return LocationPlan(run: true, accuracyM: 0, distanceFilterM: preciseDistanceM)
        case .oncePerSession:
            let good = (bestAccuracyM ?? .infinity) <= goodEnoughM
            // A deadline even with no fix at all (review 2026-12-27: indoors or in a canyon GPS ran at best accuracy
            // for ever): after 60 s location stops; photos then carry the best fix if it is usable, else none.
            let timedOut = now.timeIntervalSince(startedAt) >= onceTimeout
            return LocationPlan(run: !(good || timedOut), accuracyM: 0, distanceFilterM: 0)
        case .whenMoving:
            if let boostUntil, now < boostUntil {
                return LocationPlan(run: true, accuracyM: 0, distanceFilterM: 0)
            }
            // No fix yet: get a precise first one, then go coarse.
            if (bestAccuracyM ?? .infinity) > goodEnoughM, now.timeIntervalSince(startedAt) < onceTimeout {
                return LocationPlan(run: true, accuracyM: 0, distanceFilterM: 0)
            }
            return LocationPlan(run: true, accuracyM: movingAccuracyM, distanceFilterM: movingDistanceM)
        }
    }

    // MARK: A fix's place in a session, and a photo's position (independent review 2026-12-27, the same rules as
    // Android's LocationPlan in feat/batterypackageandroid 73da93a)

    /// A fix older than this never counts for "Once per session" or "When I move" (Core Location hands its cached
    /// last-known fix first, possibly hours old and from another place).
    static let seedMaxAge: TimeInterval = 120
    /// A fix is good for a photo as it is when it is at most this old at the press ...
    static let shotFixMaxAge: TimeInterval = 60
    /// ... and at least this accurate.
    static let shotFixMaxAccuracyM = 50.0
    /// Without a good fix at the press, the photo's position waits this long after the press for the precise fix the
    /// press asked for (on the save path, never the shutter, never the main thread).
    static let shotWait: TimeInterval = 1.5

    /// A fix made at `fixTime` belongs to this session (Once per session, When I move): at most `seedMaxAge` old now,
    /// and made after the session started (1 s slack for clock rounding).
    static func fixCountsForSession(fixTime: Date, now: Date, sessionStart: Date) -> Bool {
        now.timeIntervalSince(fixTime) <= seedMaxAge && fixTime >= sessionStart.addingTimeInterval(-1)
    }

    /// A fix `age` seconds old at the press with `accuracyM` is good enough to go into a photo as it is.
    static func shotFixGood(age: TimeInterval?, accuracyM: Double?) -> Bool {
        guard let age, let accuracyM else { return false }
        return age >= -60 && age <= shotFixMaxAge && accuracyM >= 0 && accuracyM <= shotFixMaxAccuracyM
    }

    /// "When I move" also keeps a fix the phone has not moved away from: the movement-filtered updates have run without
    /// a gap since it was made (no update means the phone moved less than the filter), and it is accurate enough. Fixes
    /// the iPhone review's "a valid stationary fix dropped right at the shutter".
    static func stationaryFixGood(fixTime: Date, trackingSince: Date?, accuracyM: Double) -> Bool {
        guard let trackingSince else { return false }
        return fixTime >= trackingSince && accuracyM >= 0 && accuracyM <= shotFixMaxAccuracyM
    }

    /// A fix made at `fixTime` that arrived after a press at `press` may replace the photo's position.
    static func lateFixForShot(press: Date, fixTime: Date, accuracyM: Double) -> Bool {
        lateFixInWindow(press: press, fixTime: fixTime) && accuracyM >= 0 && accuracyM <= shotFixMaxAccuracyM
    }

    /// A fix made at `fixTime` is close enough in time to a press at `press` to be the photo's (any accuracy).
    static func lateFixInWindow(press: Date, fixTime: Date) -> Bool {
        fixTime >= press.addingTimeInterval(-shotFixMaxAge) && fixTime <= press.addingTimeInterval(shotWait)
    }

    // MARK: Photo accuracy rule (lead decision 2026-12-29; Android LocationPlan.decideShotFix, the same rule)
    // Prefer a fix of 50 m or better. When none arrives within the photo's wait (1.5 s after the press), the best fix
    // made within a minute of the press is written if it is 100 m or better, with its accuracy in the photo (EXIF
    // GPSHPositioningError). Worse than 100 m is left out in every mode: a field log showed a ±349 m fix written.

    /// The best fix written when no 50 m one came in time.
    static let shotFallbackMaxAccuracyM = 100.0
    /// No photo or video carries a position worse than this (CaptureGeo.maxHorizontalAccuracyM is the same).
    static let photoMaxAccuracyM = shotFallbackMaxAccuracyM

    /// Where a photo's position comes from, decided when its metadata is written.
    enum ShotSource: Equatable { case late, press, none }

    /// What a photo's position is, and the log line saying exactly that: `log` starts "location recorded" when a
    /// position is written and "location not recorded" when not; `omitted` is the reason kept with the left-out parts.
    struct ShotDecision: Equatable {
        let source: ShotSource
        let accuracyM: Double?
        let log: String
        let omitted: String?
    }

    /// The photo's position at the end of its wait ("When I move"): the press fix (`pressFixStationary`: one the phone
    /// has not moved away from) and `lateFix`, the best fix seen since the press (a different one, any accuracy). Order: a
    /// 50 m fix made in the window, then the press fix if good for a photo, then the better of the two if 100 m or
    /// better, else nothing, with the reason.
    static func decideShotFix(press: Date, pressFix: (time: Date, accuracyM: Double)?, pressFixStationary: Bool,
                              lateFix: (time: Date, accuracyM: Double)?) -> ShotDecision {
        let m: (Double) -> String = { String(format: "%.0f", $0) }
        var late: Double?
        if let l = lateFix, l.accuracyM >= 0, lateFixInWindow(press: press, fixTime: l.time) { late = l.accuracyM }
        let pressAge = pressFix.map { press.timeIntervalSince($0.time) }
        if let late, late <= shotFixMaxAccuracyM {
            return ShotDecision(source: .late, accuracyM: late, log: "location recorded: fresh fix ±\(m(late)) m", omitted: nil)
        }
        let pressGood = shotFixGood(age: pressAge, accuracyM: pressFix?.accuracyM)
        if let p = pressFix, pressGood || pressFixStationary {
            return ShotDecision(source: .press, accuracyM: p.accuracyM,
                                log: "location recorded: press fix ±\(m(p.accuracyM)) m\(pressGood ? "" : " (no movement since it was made)")", omitted: nil)
        }
        var press: Double?
        if let p = pressFix, let age = pressAge, age >= -60, age <= shotFixMaxAge, p.accuracyM >= 0 { press = p.accuracyM }
        // The better of the two (the late one on a tie: it is newer).
        var best: (source: ShotSource, accuracyM: Double)?
        if let late { best = (.late, late) }
        if let press, best.map({ press < $0.accuracyM }) ?? true { best = (.press, press) }
        if let best, best.accuracyM <= shotFallbackMaxAccuracyM {
            return ShotDecision(source: best.source, accuracyM: best.accuracyM,
                                log: "location recorded: best available fix ±\(m(best.accuracyM)) m (\(best.source == .late ? "fresh" : "press") fix; "
                                    + "none within \(m(shotFixMaxAccuracyM)) m in \(String(format: "%.1f", shotWait)) s; accuracy written into the photo)",
                                omitted: nil)
        }
        let why: String
        if let best {
            why = "best fix ±\(m(best.accuracyM)) m worse than the \(m(shotFallbackMaxAccuracyM)) m limit"
        } else if let age = pressAge {
            why = "last fix \(Int(age)) s old, none within \(Int(shotFixMaxAge)) s of the photo"
        } else {
            why = "no fix"
        }
        return ShotDecision(source: .none, accuracyM: nil, log: "location not recorded: \(why)", omitted: "location: \(why)")
    }

    /// The status says "recording" only when a photo taken now would carry the cached fix: at most 100 m, and young
    /// enough for the mode (When I move: a minute, or one the phone has not moved away from; Once per session: the
    /// session's own fix, any other `maxPositionAge`; Always precise: `maxPositionAge`). Found 2026-12-29 on Android: a
    /// two-hour-old cached fix counted as recording while photos left it out.
    static func fixUsableNow(mode: LocationMode, age: TimeInterval?, accuracyM: Double?, stationary: Bool, sessionFix: Bool,
                             maxPositionAge: TimeInterval) -> Bool {
        guard let age, let accuracyM, age >= -60, accuracyM > 0, accuracyM <= photoMaxAccuracyM else { return false }
        switch mode {
        case .whenMoving: return stationary || age <= shotFixMaxAge
        case .oncePerSession: return sessionFix || age <= maxPositionAge
        case .alwaysPrecise: return age <= maxPositionAge
        }
    }

    var logText: String {
        guard run else { return "stopped" }
        let accuracy = accuracyM == 0 ? "best accuracy" : String(format: "±%.0f m accuracy", accuracyM)
        let filter = distanceFilterM == 0 ? "every update" : String(format: "updates after %.0f m", distanceFilterM)
        return "\(accuracy), \(filter)"
    }
}

// MARK: - Live-picture rate

enum StreamRate {
    // Focusing by hand (feat/focusstreamrate, field report 2026-12-29). The battery package asked for 12 a second only
    // within 5 s of a command sent from the remote, so while the operator turned the SCOPE's focus knob and watched the
    // iPad (no touch on the remote at all) the picture fell to 4, then 1 a second, in wind that shook it: "impossible to
    // focus the scope". Judging focus needs a fluid picture; a person adjusting a control by eye relies on continuous
    // visual feedback, and at 1-4 updates a second each turn of the knob overshoots before its result is seen. So
    // "someone is looking" is now read from what is cheap and honest on the remote:
    //   1. A focus overlay shown on this remote (peaking, the loupe with its focus aid, the focus helper running):
    //      always the full rate, however long since a touch.
    //   2. A touch in the last 20 s (was 5 s). In the field log (iPad, 13:47-14:15 UTC) 28 of the 43 returns from 4 to
    //      12 came within 20 s of the previous touch: the person was still there, between two touches.
    //   3. The picture itself changed in the last 20 s (PictureActivity: knob turned, view moved or shaken): the scope's
    //      knob is the only focus control while digiscoping (the lens is locked), and the picture is the only witness
    //      of it the remote has. Counted only up to 10 min after the last touch, so a remote left lying on the table
    //      next to a scope shaking in the wind (the remote keeps its screen on) still falls back to 1 a second.
    // Otherwise as before: 4 a second, 1 after 2 min without a touch or a change, 0 with nothing on screen. The cost of
    // the picture check is one 48 x 64 grey copy per received picture (a fraction of a millisecond, logged), against
    // decoding the picture itself; the camera side needs no change, it honours whatever is asked.
    // The operator's rules on top (2026-12-30: "if peaking is on or if the assistant is on or if the loupe is on this
    // should not trigger, also there should be a way to disable it by the user"): an overlay always wins over every
    // idle step, and the remote's switch "Save battery: slower live picture when idle" (on by default) turned off asks
    // for the full rate always; nothing on screen (background, Review) still asks for none either way. Light remote
    // (E6, an older phone's own switch) still caps the rate at its 4: that is the phone's full rate, not an idle step.

    /// While the remote is used (overlays, touch, a changing picture).
    static let active = 12.0
    /// For this long after a touch.
    static let activeHold: TimeInterval = 20
    /// For this long after the picture last changed (PictureActivity).
    static let pictureHold: TimeInterval = 20
    /// A changing picture counts only this long after the last touch (an unattended remote next to a shaking scope).
    static let pictureWatchLimit: TimeInterval = 600
    /// Nobody touching and the picture still: framing and aiming still work.
    static let idle = 4.0
    /// Nobody has touched the remote, and the picture has not changed, for this long.
    static let longIdleAfter: TimeInterval = 120
    static let longIdle = 1.0

    /// Why a rate was asked for; `text` is the reason in the log line "live picture: asking the camera phone for …".
    enum Why: Equatable {
        case screenOff, overlay, slowdownOff, touched, pictureChanging, idle, longIdle
        var text: String {
            switch self {
            case .screenOff: return "nothing on screen"
            case .overlay: return "focus aid, peaking, loupe or focus helper shown"
            case .slowdownOff: return "slower live picture when idle is off"
            case .touched: return "the remote was used"
            case .pictureChanging: return "the picture is changing: focusing or aiming"
            case .idle: return "idle"
            case .longIdle: return "no touch and a still picture for 2 min"
            }
        }
    }

    struct Decision: Equatable {
        let rate: Double
        let why: Why
    }

    /// The rate the remote asks for (pictures a second; 0 = none), and why.
    /// - Parameters:
    ///   - screenOn: the remote's app is active, its screen is on and the live picture is not covered.
    ///   - inUse: a focus overlay is shown (peaking, the loupe and its focus aid, the focus helper) or a drag goes on.
    ///   - sinceTouch: seconds since the person last touched the remote.
    ///   - sincePictureChange: seconds since the received picture last changed (PictureActivity; infinity: never).
    ///   - slowWhenIdle: the remote's switch "Save battery: slower live picture when idle" (false: always the full rate).
    ///   - light: Light remote (E6) is on: never more than LightRemote's cap (an older phone's "full rate").
    static func decide(screenOn: Bool, inUse: Bool, sinceTouch: TimeInterval, sincePictureChange: TimeInterval = .infinity,
                       slowWhenIdle: Bool = true, light: Bool, lightCap: Double = 4) -> Decision {
        guard screenOn else { return Decision(rate: 0, why: .screenOff) }
        let picture = sinceTouch < pictureWatchLimit ? sincePictureChange : .infinity
        let wanted: Decision
        if inUse { wanted = Decision(rate: active, why: .overlay) }
        else if !slowWhenIdle { wanted = Decision(rate: active, why: .slowdownOff) }
        else if sinceTouch < activeHold { wanted = Decision(rate: active, why: .touched) }
        else if picture < pictureHold { wanted = Decision(rate: active, why: .pictureChanging) }
        else if min(sinceTouch, picture) >= longIdleAfter { wanted = Decision(rate: longIdle, why: .longIdle) }
        else { wanted = Decision(rate: idle, why: .idle) }
        return light ? Decision(rate: min(wanted.rate, lightCap), why: wanted.why) : wanted
    }

    /// The rate alone (see `decide`).
    static func requested(screenOn: Bool, inUse: Bool, sinceTouch: TimeInterval, sincePictureChange: TimeInterval = .infinity,
                          slowWhenIdle: Bool = true, light: Bool, lightCap: Double = 4) -> Double {
        decide(screenOn: screenOn, inUse: inUse, sinceTouch: sinceTouch, sincePictureChange: sincePictureChange,
               slowWhenIdle: slowWhenIdle, light: light, lightCap: lightCap).rate
    }

    /// The rate the camera sends at: the remote's request (nil: an older remote that asks for nothing, so the camera's
    /// own caps apply) under the heat, camera pressure and power-saver caps; nothing while a Lucky or Stack run takes
    /// its frames.
    static func camera(requested: Double?, thermalCap: Double, pressureCap: Double?, saverCap: Double?, heavyRun: Bool) -> Double {
        if heavyRun { return 0 }
        var rate = min(requested ?? thermalCap, thermalCap)
        if let pressureCap { rate = min(rate, pressureCap) }
        if let saverCap { rate = min(rate, saverCap) }
        return max(0, rate)
    }

    /// The camera rate's cap for the camera's own pressure level (nil: none).
    static func pressureCap(_ level: CameraPressure) -> Double? {
        switch level {
        case .nominal: return nil
        case .fair: return 6
        case .serious: return 4
        case .critical: return 2
        case .shutdown: return 0
        }
    }

    /// Requests are sent when the rate changes; the same rate is sent again at most this often (a lost message heals).
    static let resendEvery: TimeInterval = 10

    /// The remote's acknowledgement of a live picture, paced to its asked-for rate so an older camera phone (one that
    /// can't read the request, it only waits for the acknowledgement or 1 s) also sends fewer pictures. Seconds to wait
    /// before acknowledging (0: at once); nil: don't acknowledge (rate 0: the camera falls back to 1 picture a second).
    static func ackDelay(requested: Double, sinceLastAck: TimeInterval) -> TimeInterval? {
        guard requested > 0 else { return nil }
        guard requested < active, sinceLastAck.isFinite, sinceLastAck >= 0 else { return 0 }
        return max(0, 1 / requested - sinceLastAck)
    }
}

// MARK: - Is the live picture changing? (remote side, feat/focusstreamrate)

/// Whether the remote's live picture is changing: the scope's focus knob turned (sharpness), the view moved or shaken
/// (content). Each received picture becomes a 48 x 64 grey copy (box-averaged, so JPEG and sensor noise mostly cancel)
/// and is compared with the last copy that counted as a change, not with the previous picture: a slow turn of the knob
/// adds up until it counts, at 12 or at 1 picture a second alike, while noise around a still picture never does.
/// Two measures, either is enough:
///   - mean absolute difference of the grey levels (0-255): movement, shake, a bird in the view;
///   - relative change of the edge energy (mean |dx| + |dy|, the gradient focus measure of the Tenengrad family,
///     Pertuz et al. 2013, "Analysis of focus measure operators for shape-from-focus"): defocus spreads edges, so it
///     drops; it hardly changes the mean grey level, which is why the first measure alone misses focusing.
/// A change of the picture's size (the stream's quality steps, the loupe) starts afresh without counting as a change.
struct PictureActivity {
    static let width = 48
    static let height = 64
    /// Mean grey-level difference (0-255) that counts as the picture moving.
    static let meanChangeLimit: Float = 2.0
    /// Relative edge-energy change that counts as the sharpness changing (4 %).
    static let sharpnessChangeLimit: Float = 0.04
    /// Edge energy below this is treated as this (a blank sky has almost none; a relative change of nothing is noise).
    static let energyFloor: Float = 1.0

    struct Signature: Equatable {
        let grey: [UInt8]
        let energy: Float
        /// The received picture's size in pixels; a different size starts afresh.
        let sourceWidth: Int
        let sourceHeight: Int
    }

    /// The signature of a `width` x `height` grey copy (nil if the size is wrong).
    static func signature(grey: [UInt8], sourceWidth: Int, sourceHeight: Int) -> Signature? {
        guard grey.count == width * height else { return nil }
        return Signature(grey: grey, energy: edgeEnergy(grey, width: width, height: height),
                         sourceWidth: sourceWidth, sourceHeight: sourceHeight)
    }

    /// Mean of |dx| + |dy| over the grey copy.
    static func edgeEnergy(_ g: [UInt8], width w: Int, height h: Int) -> Float {
        guard w > 1, h > 1, g.count == w * h else { return 0 }
        var sum = 0
        for y in 0..<(h - 1) {
            let row = y * w
            for x in 0..<(w - 1) {
                let p = Int(g[row + x])
                sum += abs(Int(g[row + x + 1]) - p) + abs(Int(g[row + w + x]) - p)
            }
        }
        return Float(sum) / Float((w - 1) * (h - 1))
    }

    /// The two measures between two signatures: mean grey difference and relative edge-energy change.
    static func difference(_ a: Signature, _ b: Signature) -> (mean: Float, sharpness: Float) {
        guard a.grey.count == b.grey.count, !a.grey.isEmpty else { return (0, 0) }
        var sum = 0
        for i in 0..<a.grey.count { sum += abs(Int(a.grey[i]) - Int(b.grey[i])) }
        let mean = Float(sum) / Float(a.grey.count)
        let sharpness = abs(b.energy - a.energy) / max(a.energy, energyFloor)
        return (mean, sharpness)
    }

    private(set) var reference: Signature?
    private(set) var lastChange: Date?
    /// The measures of the last picture against the reference (for the log).
    private(set) var lastDifference: (mean: Float, sharpness: Float) = (0, 0)

    /// One received picture; true when it counts as a change.
    mutating func feed(_ s: Signature, at now: Date) -> Bool {
        guard let ref = reference, ref.sourceWidth == s.sourceWidth, ref.sourceHeight == s.sourceHeight else {
            reference = s
            return false
        }
        let d = Self.difference(ref, s)
        lastDifference = d
        guard d.mean > Self.meanChangeLimit || d.sharpness > Self.sharpnessChangeLimit else { return false }
        reference = s
        lastChange = now
        return true
    }

    /// Seconds since the picture last changed (infinity: not since the start).
    func sinceChange(at now: Date) -> TimeInterval {
        lastChange.map { now.timeIntervalSince($0) } ?? .infinity
    }

    mutating func reset() {
        reference = nil
        lastChange = nil
        lastDifference = (0, 0)
    }
}

// MARK: - Camera pressure

/// AVCaptureDevice.SystemPressureState.Level as a plain value (the Mac check can't import AVFoundation's types).
enum CameraPressure: Int, Comparable {
    case nominal = 0, fair, serious, critical, shutdown

    static func < (a: CameraPressure, b: CameraPressure) -> Bool { a.rawValue < b.rawValue }

    /// From AVFoundation's level name ("nominal", "fair", ...); unknown is nominal.
    static func from(name: String) -> CameraPressure {
        switch name.lowercased() {
        case "fair": return .fair
        case "serious": return .serious
        case "critical": return .critical
        case "shutdown": return .shutdown
        default: return .nominal
        }
    }

    var name: String { ["nominal", "fair", "serious", "critical", "shutdown"][rawValue] }
}

// MARK: - Still scene (power saver idle rate)

/// The picture and the phone both still, and nobody touching, for `after` seconds: the power saver may take the camera
/// down to `stillFPS`. Fed twice a second (the ring check's grey copy).
struct StaticScene {
    static let after: TimeInterval = 10
    /// Share of the 48 × 64 grid's cells that may change between readings and still count as still.
    static let changedLimit: Float = 0.002
    static let stillFPS = 10.0

    private(set) var stillSince: Date?
    private(set) var lastTouch = Date.distantPast

    /// One reading: the changed share against the last grid and whether the phone itself is still.
    mutating func feed(changed: Float, phoneStill: Bool, at now: Date) {
        if changed <= Self.changedLimit, phoneStill {
            if stillSince == nil { stillSince = now }
        } else {
            stillSince = nil
        }
    }

    mutating func touched(at now: Date) {
        lastTouch = now
        stillSince = nil
    }

    func isStatic(at now: Date) -> Bool {
        guard let stillSince else { return false }
        return now.timeIntervalSince(stillSince) >= Self.after && now.timeIntervalSince(lastTouch) >= Self.after
    }
}

// MARK: - Cool-down between heavy runs

enum HeavyRunCooldown {
    /// While the phone is at least this hot, the next Lucky or Stack run waits ...
    static let pause: TimeInterval = 60
    /// ... until this long after the last one ended (never longer than `pause` from the press).

    /// Seconds to wait before starting a Lucky or Stack run (0: start now).
    /// - Parameters:
    ///   - hot: the phone's thermal state is serious or worse, or the camera's pressure is serious or worse.
    ///   - lastEnded: when the previous Lucky or Stack run ended (nil: none this session).
    static func wait(hot: Bool, lastEnded: Date?, now: Date) -> TimeInterval {
        guard hot, let lastEnded else { return 0 }
        let since = now.timeIntervalSince(lastEnded)
        guard since >= 0 else { return pause }
        return max(0, min(pause, pause - since))
    }
}
