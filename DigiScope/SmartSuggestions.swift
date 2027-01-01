//
// File: DigiScope/SmartSuggestions.swift
// Description: Smart suggestions (plan E29, build 13 first rules; Design/Smart-Suggestions.md): the rules that decide when
//              a small one-tap suggestion chip offers a better way to take the picture under adverse conditions. Never
//              acts by itself: the chip only appears, and nothing changes until the person taps its action. Six kinds:
//                power:            battery ≤ 20 % unplugged, Low Power Mode or a hot phone during a heavy mode → power saver;
//                handheldShake:    hand-held with Lucky, a Stack that will blur, or a slow single shutter → Burst;
//                lowLightHandheld: dim and hand-held at a shutter slower than one that stays sharp → ISO Auto at that shutter;
//                lowLightMounted:  dim on a still mount in Single/Burst → Stack (very dark in Stack 12 → a 50-frame stack);
//                shimmer:          heat shimmer at high zoom on a still mount → Lucky;
//                backlit:          blown highlights with a dark subject → Protect highlights (a bracket on a still mount);
//                noTelescope:      Scope mode ~20 s in daylight with no eyepiece circle ever seen → No scope (NoTelescopeWatch).
//              Only values the app already measures (motion sensors, picture movement and shimmer, exposure, the 16 × 12
//              brightness grid, battery, heat); evaluated twice a second on the main thread, no per-frame work. A rule
//              must hold 3 s; at most one chip every 3 minutes, each kind at most every 10 minutes, a dismissed kind
//              stays quiet for the session in that mode; never while shooting, mounting, very shaky or in the first 5 s.
//              Pure (Foundation only), so Tools/SmartSuggestions/SmartSuggestionsCheck builds and checks it on a Mac.
//              Same rules as Android (SmartSuggestions.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
// Created: 2026-12-31
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 fixes 2): fakeInputs moved here (pure, Mac-checked) with lowLightHandheld at 1/30 s; fakePicks
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940, focus warning): noTelescope kind (No scope action), NoTelescopeWatch;
//               noTelescope is judged before the very-shaky guard
//

import Foundation

/// A kind of suggestion; its raw value is the id in the log, the stored "don't suggest again" list and the remote state.
/// noTelescope (operator 2027-01-01): Scope mode, daylight, no eyepiece circle in the picture → No scope.
enum Suggestion: String, CaseIterable, Codable {
    case power, handheldShake, lowLightHandheld, lowLightMounted, shimmer, backlit, noTelescope
}

/// What the chip's one tap does (carried out by the camera phone through its ordinary commands).
enum SuggestionAction: String, CaseIterable, Codable {
    case powerSaver, burst, isoAuto, stack, longStack, lucky, protectHighlights, bracket, noScope
}

/// What the person did with a chip, or why it went without an answer.
enum SuggestionAnswer: String, CaseIterable, Codable {
    /// Tapped the action.
    case accept
    /// Tapped × ("not now"): this kind stays quiet for the session in this mode.
    case dismiss
    /// "Don't suggest this again" from the chip's card.
    case neverAgain
    /// Went by itself after SmartSuggestions.showFor seconds.
    case timeout
    /// The situation ended.
    case gone
    /// A shot, recording or Repeat started (never during capture).
    case shooting
    /// Mounting, the screen unseen, suggestions switched off, or this kind turned off.
    case excluded
}

/// What the rules look at, read from values the camera phone already keeps.
struct SuggestionInputs: Equatable {
    enum Mode: String { case single, burst, stack, lucky, video }
    var mode: Mode
    /// Stack's frames (12 = Stack; 50…300 = a long stack).
    var stackFrames = 12
    /// Lucky is available on this phone (offered in the Shoot tab).
    var luckyOffered = true
    var autoExposure = true
    var isoAuto = false
    /// The photo's shutter, seconds.
    var exposure: Double = 1.0 / 60
    /// The camera's own longest shutter; a slower manual shutter is a Long exposure.
    var deviceMaxExposure: Double = 1
    var iso: Double = 100
    var maxISO: Double = 3000
    /// The 16 × 12 brightness grid (E16): average 0…1 and the share of samples at 250/255 or more; nil before a reading.
    var mean: Double?
    var clipped: Double?
    /// Metering is already Protect highlights.
    var meteringHighlights = false
    var bracketOn = false
    var zoom: Double = 1
    /// Scope mode (E23); false = No scope.
    var scope = true
    /// The eyepiece ring is found in the picture now.
    var ringFound = false
    /// This sample: the motion sensors read still (0.3 s peak under the still limit).
    var sensorStill = true
    /// The shake dot reads shaking (moving or repositioning): no suggestion at all.
    var veryShaky = false
    /// The picture's confirmed peak speed over 0.3 s, photo px/s; nil when the picture has too little detail.
    var pictureSpeed: Double?
    /// The latest picture check's shimmer (tile disagreement), photo px; nil when not measurable.
    var shimmer: Double?
    /// The last shutter press (within 10 s) came from a remote, Siri, a Shortcut or the motion trigger: not held.
    var remotePressRecent = false
    /// Battery percent on battery; nil while charging or unknown.
    var batteryUnplugged: Int?
    var lowPowerMode = false
    /// Thermal state or camera pressure serious or worse.
    var hot = false
    var powerSaverOn = false
    var mounting = false
    /// A shot, recording, Repeat, countdown or Steady wait is running.
    var busy = false
    /// Nobody sees a chip (the camera phone's screen is off and no remote shows it).
    var unseen = false
    /// No telescope (NoTelescopeWatch.step): seconds the "Scope mode, no eyepiece circle, daylight" conditions have held,
    /// 0 when they do not; and the share of the finder's readings over that time that said "no dark surround".
    var noTelescopeFor: Double = 0
    var noTelescopeShare: Double?
}

/// A chip on screen: which kind, its action, when it appeared, and the values its text names.
struct ShownSuggestion: Codable, Equatable {
    var kind: Suggestion
    var action: SuggestionAction
    /// SuggestionInputs.Mode raw value when it appeared (a dismissal keeps this kind quiet in this mode).
    var mode: String
    /// Seconds (any clock the caller uses consistently) when it appeared.
    var at: Double
    var zoom: Double
    var battery: Int?
    var lowPowerMode: Bool
    var hot: Bool
    /// lowLightHandheld: the suggested shutter (s) and ISO Auto's ceiling (nil = the camera's highest).
    var shutter: Double?
    var ceiling: Double?
    /// The measured values that triggered it, for the log.
    var detail: String
}

enum SmartSuggestions {
    static let enabledKey = "suggestionsEnabled"
    static let offKey = "suggestionsTurnedOff"

    // MARK: Timing (Design/Smart-Suggestions.md "Rate limits")
    /// How often the rules are evaluated (s).
    static let tick = 0.5
    /// A rule must hold this long before its chip appears (E16's 3 s, Tips.holdSeconds).
    static let hold = 3.0
    /// Hand-held / mounted is judged over this window (E29 §4).
    static let window = 5.0
    /// At most one chip (any kind) this often.
    static let gap = 180.0
    /// Each kind at most this often.
    static let perKind = 600.0
    /// A chip goes by itself after this long.
    static let showFor = 12.0
    /// Nothing in the first seconds after the camera starts.
    static let startQuiet = 5.0

    // MARK: Thresholds (source in Design/Smart-Suggestions.md)
    /// Hand-held: sensors not still in at least this share of the window (E29 §4).
    static let handheldShare = 0.6
    /// Mounted: sensors still in at least this share of the window (E29 §4).
    static let mountedShare = 0.8
    /// At least this many samples in the window before hand-held or mounted is decided (8 of the 10 at 2 a second).
    static let minSamples = 8
    /// Dim: auto ISO at or above E16's dark ISO (Tips.darkISO), or this share of the camera's highest ISO.
    static let darkISO = 1600.0
    static let darkISOShare = 0.8
    /// Dim: a picture darker than E16's dark mean (Tips.darkMean).
    static let darkMean = 0.12
    /// Dim: auto exposure at the live view's slowest shutter (SlowShutterRules.liveSlowest, 1/15 s) or slower.
    static let slowShutter = 1.0 / 15
    /// Very dark (a long stack instead of Stack 12): mean under this, or ISO at this share of the highest.
    static let veryDarkMean = 0.06
    static let veryDarkISOShare = 0.95
    /// Blur per frame at the current shutter: PictureSteadiness' settling limit (1.5 px) = will blur.
    static let blurLimit = 1.5
    /// The hand-held shutter keeps the measured blur under PictureSteadiness' still limit (0.5 px) …
    static let sharpBlur = 0.5
    /// … within these bounds; 1/60 s when the picture can't be measured (twice the "1/focal length" rule at 26 mm).
    static let fastestHandheld = 1.0 / 500
    static let slowestHandheld = 1.0 / 30
    static let defaultHandheld = 1.0 / 60
    /// High magnification: zoom at or above this, or the eyepiece ring found in Scope (E29 §4).
    static let magnifiedZoom = 3.0
    /// Shimmer: median tile disagreement over the window at or above this (Design/Stabilize-Tremor-and-Shimmer.md's
    /// "well above ~0.5 photo px" reopen line; measured baseline 0.12 px).
    static let shimmerPx = 0.5
    /// Backlit: over E16's blown share (Tips.clippedShare, 2 % of the grid) with the picture's average under this.
    static let clippedShare = 0.02
    static let backlitMean = 0.35
    /// Low battery: unplugged at or below this percent.
    static let lowBattery = 20
    /// Stack frames suggested for a very dark still scene.
    static let longStackFrames = 50
    /// No telescope (field session 2027-01-01: 64 min in Scope without a telescope, every photo blurred, nothing said):
    /// the conditions must hold this long before the rule applies; with the 3 s hold the chip appears after about 20 s.
    static let noTelescopeHold = 17.0
    /// … at a zoom where a real eyepiece circle is found whole: the largest measured on the scope (radius 0.42 of the
    /// height at 1×, 60×) is 0.50 at 1.2× and found; past about 0.55 only an arc is in view, and a circle filling the
    /// frame reads "no dark edge" like daylight (EyepieceRingCheck).
    static let noTelescopeMaxZoom = 1.2
    /// … with at least this share of the finder's readings saying "no dark surround" (EyepieceRing.NoRing.Kind
    /// .saysNoTelescope), from at least this many readings (2 a second).
    static let noTelescopeShareNeeded = 0.8
    static let noTelescopeMinReadings = 20

    // MARK: Derived situations

    static func longExposure(_ s: SuggestionInputs) -> Bool { !s.autoExposure && s.exposure > s.deviceMaxExposure * 1.001 }

    static func dim(_ s: SuggestionInputs) -> Bool {
        let isoHigh = s.iso >= darkISO || (s.maxISO > 0 && s.iso >= s.maxISO * darkISOShare)
        let autoish = s.autoExposure || s.isoAuto
        return (autoish && isoHigh) || (s.mean ?? 1) < darkMean || (s.autoExposure && s.exposure >= slowShutter * 0.999)
    }

    static func veryDim(_ s: SuggestionInputs) -> Bool {
        (s.mean ?? 1) < veryDarkMean || (s.maxISO > 0 && s.iso >= s.maxISO * veryDarkISOShare)
    }

    static func magnified(_ s: SuggestionInputs) -> Bool { s.zoom >= magnifiedZoom - 0.001 || (s.scope && s.ringFound) }

    /// Expected blur in one exposure at the current shutter (photo px); nil when the picture can't be measured.
    static func blur(_ s: SuggestionInputs) -> Double? { s.pictureSpeed.map { $0 * s.exposure } }

    /// Will a frame at the current shutter blur? Measured when possible; otherwise a slow shutter or high magnification.
    static func blurBad(_ s: SuggestionInputs) -> Bool {
        if let b = blur(s) { return b >= blurLimit }
        return s.exposure >= slowShutter * 0.999 || magnified(s)
    }

    /// The shutter that keeps the measured picture movement under 0.5 px (motion metering, as Night Sight does),
    /// rounded to a familiar 1/n, within 1/500…1/30 s; 1/60 s when the picture can't be measured.
    static func handheldShutter(pictureSpeed: Double?) -> Double {
        guard let v = pictureSpeed, v > 0 else { return defaultHandheld }
        let t = min(max(sharpBlur / v, fastestHandheld), slowestHandheld)
        let stops: [Double] = [30, 60, 125, 250, 500]
        let n = stops.first { 1 / $0 <= t } ?? 500
        return 1 / n
    }

    /// Share of samples in the window that read not still; nil until minSamples are there.
    static func notStillShare(_ samples: [(time: Double, notStill: Bool)]) -> Double? {
        guard samples.count >= minSamples else { return nil }
        return Double(samples.filter(\.notStill).count) / Double(samples.count)
    }

    static func handheld(share: Double?, remotePressRecent: Bool) -> Bool {
        guard let share, !remotePressRecent else { return false }
        return share >= handheldShare
    }

    static func mounted(share: Double?, remotePressRecent: Bool) -> Bool {
        if remotePressRecent { return true }
        guard let share else { return false }
        return 1 - share >= mountedShare
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let v = values.sorted()
        return v.count % 2 == 1 ? v[v.count / 2] : (v[v.count / 2 - 1] + v[v.count / 2]) / 2
    }

    static func heavy(_ s: SuggestionInputs) -> Bool {
        s.mode == .stack || s.mode == .lucky || s.mode == .video || longExposure(s) || s.bracketOn
    }

    /// The suggestion that applies now, most important first (very shaky suppresses all), leaving out the turned-off
    /// kinds; nil when none. `share` is the not-still share over the window, `shimmer` the window's median shimmer.
    static func applicable(_ s: SuggestionInputs, share: Double?, shimmer: Double?, off: Set<Suggestion>) -> (Suggestion, SuggestionAction)? {
        let noTelescope = s.scope && s.noTelescopeFor >= noTelescopeHold
        // Very shaky suppresses every kind but No telescope: a phone held by hand in Scope mode is what the field session
        // looked like (the shake dot read "shaking" most of the hour), and the fix is the same however it is held.
        if s.veryShaky { return noTelescope && !off.contains(.noTelescope) ? (.noTelescope, .noScope) : nil }
        var list: [(Suggestion, SuggestionAction)] = []
        if !s.powerSaverOn && heavy(s) && ((s.batteryUnplugged ?? 100) <= lowBattery || s.lowPowerMode || s.hot) {
            list.append((.power, .powerSaver))
        }
        // No telescope next after power.
        if noTelescope { list.append((.noTelescope, .noScope)) }
        let held = handheld(share: share, remotePressRecent: s.remotePressRecent)
        let still = mounted(share: share, remotePressRecent: s.remotePressRecent)
        let photo = s.mode != .video
        if held && photo {
            let slowSingle = s.mode == .single && (s.exposure >= slowShutter * 0.999 || longExposure(s)) && blurBad(s)
            if s.mode == .lucky || (s.mode == .stack && (blurBad(s) || magnified(s))) || slowSingle {
                list.append((.handheldShake, .burst))
            }
        }
        if held && dim(s) && !s.isoAuto && (s.mode == .single || s.mode == .burst)
            && s.exposure > handheldShutter(pictureSpeed: s.pictureSpeed) * 1.01 {
            list.append((.lowLightHandheld, .isoAuto))
        }
        if still && !longExposure(s) {
            if dim(s) && (s.mode == .single || s.mode == .burst) {
                list.append((.lowLightMounted, .stack))
            } else if veryDim(s) && s.mode == .stack && s.stackFrames <= 12 {
                list.append((.lowLightMounted, .longStack))
            }
        }
        if still && magnified(s) && (shimmer ?? 0) >= shimmerPx && s.luckyOffered && !dim(s)
            && (s.mode == .single || s.mode == .burst || s.mode == .stack) {
            list.append((.shimmer, .lucky))
        }
        if s.autoExposure && !s.meteringHighlights && !s.bracketOn && (s.clipped ?? 0) > clippedShare
            && (s.mean ?? 1) < backlitMean && (s.mode == .single || s.mode == .burst || s.mode == .stack) {
            list.append((.backlit, still && s.mode == .single ? .bracket : .protectHighlights))
        }
        return list.first { !off.contains($0.0) }
    }

    /// The measured values behind a decision, for the always-on log (no personal data).
    static func detail(_ s: SuggestionInputs, share: Double?, shimmer: Double?) -> String {
        func f(_ v: Double?, _ fmt: String) -> String { v.map { String(format: fmt, $0) } ?? "n/a" }
        let shutter = s.exposure >= 1 ? String(format: "%.1f s", s.exposure) : String(format: "1/%.0f s", 1 / max(s.exposure, 1e-6))
        return "mode \(s.mode.rawValue)\(s.mode == .stack ? " \(s.stackFrames)" : ""), "
            + "hand-held \(share.map { String(format: "%.0f %%", $0 * 100) } ?? "n/a") not still of \(Int(window)) s"
            + "\(s.remotePressRecent ? " (remote press)" : ""), "
            + "shutter \(shutter) \(s.autoExposure ? "auto" : s.isoAuto ? "manual, ISO Auto" : "manual"), "
            + "ISO \(Int(s.iso)) of \(Int(s.maxISO)), mean \(f(s.mean, "%.3f")), clipped \(f(s.clipped, "%.3f")), "
            + "zoom \(String(format: "%.1f", s.zoom))x\(s.ringFound ? " ring" : ""), "
            + "picture \(f(s.pictureSpeed, "%.0f")) px/s blur \(f(blur(s), "%.2f")) px, shimmer \(f(shimmer, "%.2f")) px, "
            + "battery \(s.batteryUnplugged.map { "\($0) %" } ?? "charging"), lowPower \(s.lowPowerMode ? "yes" : "no"), "
            + "hot \(s.hot ? "yes" : "no"), saver \(s.powerSaverOn ? "on" : "off"), metering \(s.meteringHighlights ? "highlights" : "other"), "
            + "bracket \(s.bracketOn ? "on" : "off")"
            + (s.scope ? String(format: ", no telescope %.0f s", s.noTelescopeFor)
                + " (finder \(s.noTelescopeShare.map { String(format: "%.0f %%", $0 * 100) } ?? "n/a") no dark surround)" : "")
    }

    /// The turned-off kinds from their stored form ("backlit,power"); unknown names are dropped.
    static func off(from stored: String) -> Set<Suggestion> {
        Set(stored.split(separator: ",").compactMap { Suggestion(rawValue: String($0)) })
    }

    static func stored(_ off: Set<Suggestion>) -> String { off.map(\.rawValue).sorted().joined(separator: ",") }

    /// A suggested shutter as shown ("1/60 s").
    static func shutterText(_ t: Double) -> String { String(format: "1/%.0f s", 1 / max(t, 1e-6)) }

    // MARK: Device test (-diagFakeSuggestion)

    /// Fixed measurements that make `kind`'s rule apply and no rule before it, keeping this phone's exclusions (mounting,
    /// busy, unseen) and its highest ISO. Same values as Android's SmartSuggestions.fakeInputs. lowLightHandheld is at
    /// 1/30 s, not 1/15 s: a hand-held Single at 1/15 s whose frames blur is handheldShake's (listed first), so the old
    /// 1/15 s at 100 px/s (6.7 px blur) always showed the Burst chip instead (build 13 iPhone 12 run 2026-12-31 03:42).
    static func fakeInputs(_ kind: Suggestion, real: SuggestionInputs) -> SuggestionInputs {
        var s = SuggestionInputs(mode: .single, exposure: 1.0 / 250, iso: 100, maxISO: real.maxISO, mean: 0.45, clipped: 0,
                                 zoom: 1, sensorStill: true, pictureSpeed: 20, shimmer: 0.1, batteryUnplugged: 80)
        s.mounting = real.mounting
        s.busy = real.busy
        s.unseen = real.unseen
        switch kind {
        case .power: s.mode = .stack; s.batteryUnplugged = 15
        case .handheldShake: s.mode = .lucky; s.sensorStill = false
        case .lowLightHandheld: s.sensorStill = false; s.iso = 2000; s.exposure = 1.0 / 30; s.mean = 0.08; s.pictureSpeed = 100
        case .lowLightMounted: s.iso = 2000; s.exposure = 1.0 / 15; s.mean = 0.08
        case .shimmer: s.zoom = 4; s.shimmer = 0.7
        case .backlit: s.sensorStill = false; s.clipped = 0.05; s.mean = 0.25; s.pictureSpeed = 5
        case .noTelescope: s.scope = true; s.zoom = 1; s.noTelescopeFor = 30; s.noTelescopeShare = 1
        }
        return s
    }

    /// The kind the rules pick from `kind`'s fake values once the 5 s window is full (all samples alike); nil = none.
    static func fakePicks(_ kind: Suggestion, real: SuggestionInputs) -> Suggestion? {
        let s = fakeInputs(kind, real: real)
        return applicable(s, share: s.sensorStill ? 0 : 1, shimmer: s.shimmer, off: [])?.0
    }
}

/// How long Scope mode has looked like "no telescope" (operator 2027-01-01; SmartSuggestions.noTelescope*), stepped with
/// the rules twice a second from values the app already has: the mode, the published eyepiece ring (seen or kept), the
/// zoom, the 16 × 12 grid's mean brightness and the ring finder's latest typed reason. Counting needs, all the time:
/// Scope mode; no ring seen or kept since Scope was entered (a ring seen once means a telescope, and the count stops
/// for the rest of that stay in Scope); zoom at most noTelescopeMaxZoom (a real circle would be in view); the picture
/// brighter than SmartSuggestions.darkMean (a night sky never counts). Over the time counted, at least
/// noTelescopeShareNeeded of the finder's readings must say "no dark surround" (daylight reasons only; "only N° of the
/// circle's edge seen" is a telescope zoomed in and counts against). Pure; SmartSuggestionsCheck has its truth table.
struct NoTelescopeWatch {
    /// `ringFound` is passed as "the finder found a circle in this many of its last 10 readings" (the camera side counts).
    static let ringHitsNeeded = 3
    private(set) var inScope = false
    private(set) var ringSeenInScope = false
    /// When the conditions last started to hold; nil when they do not.
    private(set) var since: Double?
    private var readings: [Bool] = []
    /// Why it is not counting now ("" when counting), for the log when it changes.
    private(set) var why = "not in Scope"

    struct Reading: Equatable { var seconds: Double; var share: Double? }

    /// `finderSaysNoTelescope`: the finder's latest reading (nil = none fresh: the ring search is off or was skipped).
    mutating func step(now: Double, scope: Bool, ringFound: Bool, zoom: Double, mean: Double?, finderSaysNoTelescope: Bool?) -> Reading {
        if scope && !inScope { ringSeenInScope = false }
        inScope = scope
        if scope && ringFound { ringSeenInScope = true }
        let reason: String
        if !scope { reason = "not in Scope" }
        else if ringSeenInScope { reason = "an eyepiece circle was seen in this stay in Scope" }
        else if zoom > SmartSuggestions.noTelescopeMaxZoom + 1e-6 { reason = String(format: "zoom over %.1f×", SmartSuggestions.noTelescopeMaxZoom) }
        else if let m = mean, m > SmartSuggestions.darkMean { reason = "" }
        else { reason = mean == nil ? "no brightness reading" : String(format: "dark (mean at most %.2f)", SmartSuggestions.darkMean) }
        why = reason
        guard reason.isEmpty else {
            since = nil
            readings.removeAll()
            return Reading(seconds: 0, share: nil)
        }
        if since == nil { since = now }
        if let f = finderSaysNoTelescope {
            readings.append(f)
            // The last 20 s (2 readings a second), so an hour in Scope keeps a small window.
            if readings.count > 40 { readings.removeFirst(readings.count - 40) }
        }
        guard readings.count >= SmartSuggestions.noTelescopeMinReadings else {
            return Reading(seconds: 0, share: readings.isEmpty ? nil : share)
        }
        let s = share
        return Reading(seconds: s >= SmartSuggestions.noTelescopeShareNeeded ? now - (since ?? now) : 0, share: s)
    }

    private var share: Double { readings.isEmpty ? 0 : Double(readings.filter { $0 }.count) / Double(readings.count) }
}

/// The rules' memory between evaluations: the motion window, the hold, the chip on screen and the rate limits.
/// Driven by `step` twice a second and by `answer` when the person taps; returns events for the caller to log.
struct SuggestionEngine {
    enum Event: Equatable {
        case shown(ShownSuggestion)
        case ended(ShownSuggestion, SuggestionAnswer, after: Double)
        /// A rule held but no chip appeared, and why (logged once per kind and reason per session).
        case suppressed(Suggestion?, reason: String, detail: String)
    }

    private(set) var motion: [(time: Double, notStill: Bool)] = []
    private(set) var shimmers: [(time: Double, value: Double)] = []
    private(set) var candidate: (Suggestion, SuggestionAction)?
    private(set) var since: Double?
    private(set) var shown: ShownSuggestion?
    private(set) var lastShownAt: Double?
    private(set) var lastByKind: [Suggestion: Double] = [:]
    /// "kind|mode" pairs dismissed this session.
    private(set) var quiet: Set<String> = []
    private var suppressedLogged: Set<String> = []
    /// When the camera (re)started; nothing for startQuiet seconds after.
    var startedAt: Double?

    /// One evaluation. `enabled` is the master switch, `off` the turned-off kinds.
    mutating func step(now: Double, _ s: SuggestionInputs, enabled: Bool, off: Set<Suggestion>) -> [Event] {
        let w = SmartSuggestions.window
        motion.append((now, !s.sensorStill))
        motion.removeAll { now - $0.time > w }
        if let v = s.shimmer { shimmers.append((now, v)) }
        shimmers.removeAll { now - $0.time > w }
        let share = SmartSuggestions.notStillShare(motion)
        let shimmer = SmartSuggestions.median(shimmers.map(\.value))
        var events: [Event] = []

        // A chip on screen goes when a shot starts, the screen can't be seen, the switch is off, it times out, or
        // its situation ends.
        if let current = shown {
            var end: SuggestionAnswer?
            if s.busy { end = .shooting }
            else if s.mounting || s.unseen || !enabled || off.contains(current.kind) { end = .excluded }
            else if now - current.at >= SmartSuggestions.showFor { end = .timeout }
            else if SmartSuggestions.applicable(s, share: share, shimmer: shimmer, off: off)?.0 != current.kind { end = .gone }
            if let end {
                events.append(.ended(current, end, after: now - current.at))
                shown = nil
                candidate = nil
                since = nil
            } else {
                return events
            }
        }

        let starting = startedAt.map { now - $0 < SmartSuggestions.startQuiet } ?? false
        guard enabled, !s.mounting, !s.busy, !s.unseen, !starting,
              let applies = SmartSuggestions.applicable(s, share: share, shimmer: shimmer, off: off) else {
            candidate = nil
            since = nil
            if enabled, s.veryShaky, !s.mounting, !s.busy {
                // Which rule would apply without the shaking is not worked out: a shaking phone suggests nothing.
                logOnce(&events, kind: nil, reason: "veryShaky", detail: SmartSuggestions.detail(s, share: share, shimmer: shimmer))
            }
            return events
        }
        if candidate?.0 != applies.0 || candidate?.1 != applies.1 || since == nil {
            candidate = applies
            since = now
            return events
        }
        guard let since, now - since >= SmartSuggestions.hold - 1e-9 else { return events }
        let key = "\(applies.0.rawValue)|\(s.mode.rawValue)"
        let detail = SmartSuggestions.detail(s, share: share, shimmer: shimmer)
        if quiet.contains(key) {
            logOnce(&events, kind: applies.0, reason: "dismissedThisSession", detail: detail)
            return events
        }
        if let last = lastByKind[applies.0], now - last < SmartSuggestions.perKind {
            logOnce(&events, kind: applies.0, reason: "sameKindWithin10min", detail: detail)
            return events
        }
        if let last = lastShownAt, now - last < SmartSuggestions.gap {
            logOnce(&events, kind: applies.0, reason: "anotherWithin3min", detail: detail)
            return events
        }
        let chip = ShownSuggestion(kind: applies.0, action: applies.1, mode: s.mode.rawValue, at: now, zoom: s.zoom,
                                   battery: s.batteryUnplugged, lowPowerMode: s.lowPowerMode, hot: s.hot,
                                   shutter: applies.1 == .isoAuto ? SmartSuggestions.handheldShutter(pictureSpeed: s.pictureSpeed) : nil,
                                   ceiling: nil, detail: detail)
        shown = chip
        lastShownAt = now
        lastByKind[applies.0] = now
        events.append(.shown(chip))
        return events
    }

    /// The person answered the chip on screen (accept, dismiss or neverAgain). Returns the ended event, or nil when
    /// no chip of that kind is showing (a late tap from a remote).
    mutating func answer(_ a: SuggestionAnswer, kind: Suggestion, now: Double) -> Event? {
        guard let current = shown, current.kind == kind else { return nil }
        if a == .dismiss { quiet.insert("\(current.kind.rawValue)|\(current.mode)") }
        shown = nil
        candidate = nil
        since = nil
        return .ended(current, a, after: now - current.at)
    }

    /// A forced chip for the device test (-diagFakeSuggestion): shown at once, still logged and rate-limited after.
    mutating func force(_ chip: ShownSuggestion) -> Event {
        shown = chip
        lastShownAt = chip.at
        lastByKind[chip.kind] = chip.at
        return .shown(chip)
    }

    private mutating func logOnce(_ events: inout [Event], kind: Suggestion?, reason: String, detail: String) {
        let key = "\(kind?.rawValue ?? "any")|\(reason)"
        guard !suppressedLogged.contains(key) else { return }
        suppressedLogged.insert(key)
        events.append(.suppressed(kind, reason: reason, detail: detail))
    }
}
