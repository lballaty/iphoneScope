//
// File: DigiScope/Metering.swift
// Description: The metering choice (release plan J12, research R1; Design/Metering.md): Whole picture, Centre-weighted,
//              Spot and Protect highlights, built on the eyepiece-ring metering (EyepieceRing.swift RingWatch).
//              The phone's own auto exposure meters the whole frame (the assumption the ring metering already rests on
//              and was field-tested with, 2026-12-19). Every app-side mode therefore works the same way: measure the
//              chosen area's mean brightness in the twice-a-second grey copy the ring check already makes (LiveLuma),
//              and tell the camera the difference as an exposure bias, log2(frame mean / area mean).
//                - Whole picture: the image only. In Scope the inside of the eyepiece circle (the ring correction, as
//                  before: the default); in No scope the phone's own metering (no correction).
//                - Centre-weighted: a Gaussian weight around the picture's centre (the circle's centre in Scope), sigma
//                  0.4 of the picture's radius, so about two thirds of the weight lies in the middle 60 % (classic
//                  centre-weighted metering puts 60–80 % there). Pixels outside the circle are not counted.
//                - Spot: the camera's own metering at a point (iPhone exposurePointOfInterest, Android CONTROL_AE_REGIONS
//                  with weight 1000), at the focus/tap point, centre until a tap. The app only measures the spot (a disc
//                  of 0.08 of the frame height, about 2.7 % of the picture, as a camera's spot) for the log.
//                - Protect highlights: the Whole picture correction, then exposure biased down in 1/3 EV steps while the
//                  blown share (ExposureAnalysis.clippedFraction, the existing blown-pixel measure) is over 0.5 %, and
//                  back up only after it has stayed under 0.1 % for 3 s (twice as long after a step up was undone, up to
//                  24 s), so a white bird does not make the exposure pump. At most −3 EV.
//              Cost: one pass over the 120 × 160 grey copy, twice a second, for Centre-weighted and Spot only (about 19 000
//              multiply-adds, well under 0.1 ms on an iPhone 12); Protect highlights reuses the exposure-warnings
//              analysis at its own rate (5 a second, 240 px wide). Nothing per frame.
//              Pure (Foundation only), checked on a Mac: Tools/Metering/MeteringCheck. Same rules and log lines as
//              Android (Metering.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30
//

import Foundation

/// The metering choice. Raw values are stored (saved settings, configurations) and sent between phones.
enum MeteringMode: String, CaseIterable, Codable {
    case whole
    case centre
    case spot
    case highlights

    /// Stored values that are unknown (a newer build's choice) read as Whole picture, the default.
    static func from(_ raw: String?) -> MeteringMode { raw.flatMap(MeteringMode.init(rawValue:)) ?? .whole }

    /// Stored only when not the default, so older saves and configurations compare equal.
    var storedValue: String? { self == .whole ? nil : rawValue }

    /// English, for the log and the setup record (the screen shows the localised text).
    var recordName: String {
        switch self {
        case .whole: return "Whole picture"
        case .centre: return "Centre-weighted"
        case .spot: return "Spot"
        case .highlights: return "Protect highlights"
        }
    }

    /// SF Symbol for the compact menu button (Apple's own metering symbols).
    var symbol: String {
        switch self {
        case .whole: return "camera.metering.matrix"
        case .centre: return "camera.metering.center.weighted"
        case .spot: return "camera.metering.spot"
        case .highlights: return "camera.metering.partial"
        }
    }

    /// The camera meters the spot itself (exposure point of interest / AE region); the app adds no correction.
    var usesCameraPoint: Bool { self == .spot }
    /// Needs the blown share each reading (the exposure-warnings analysis runs for it even with the warnings off).
    var needsBlownShare: Bool { self == .highlights }
    /// Needs the app's own area measurement (the grey copy pass).
    var needsAreaMeasure: Bool { self == .centre || self == .spot }
}

enum Metering {
    /// The picture's area: the eyepiece circle in Scope when one is seen (centre as fractions of the frame, radius as a
    /// fraction of its height), else the whole frame.
    struct Circle: Equatable { var centreX: Double, centreY: Double, radius: Double }

    /// Centre-weighted: sigma of the Gaussian weight, as a share of the picture's radius.
    static let centreSigma = 0.4
    /// Spot: the disc's radius, as a share of the frame's height (about 2.7 % of a 3:4 picture).
    static let spotRadius = 0.08
    /// The app's correction is kept within this (EV). The ring correction alone was −3…+1; Centre may need to brighten.
    static let minCorrection = -3.0
    static let maxCorrection = 2.0

    struct Reading: Equatable {
        /// Mean brightness of the whole frame (0...255): what the phone's own metering mostly sees.
        var frameMean: Double
        /// Mean brightness of the chosen area, weighted (0...255).
        var areaMean: Double
        /// Pixels counted (weight > 0), for the log.
        var counted: Int
    }

    /// Share of the weight a Gaussian of `sigma` (as a share of the radius) puts inside `r` (as a share of the radius),
    /// ignoring the frame's edges: 1 − exp(−r² / 2σ²). 0.6 → 0.675 with sigma 0.4.
    static func gaussianShare(within r: Double, sigma: Double = centreSigma) -> Double { 1 - exp(-(r * r) / (2 * sigma * sigma)) }

    /// The chosen area's brightness in a grey copy (`luma`: width × height, rows top first, 0...255, upright).
    /// `circle`: the eyepiece circle in this frame (Scope), nil = the whole frame; `spot`: the spot's centre as fractions
    /// of the upright frame (x right, y down). Whole picture and Protect highlights measure inside the circle.
    static func measure(_ mode: MeteringMode, luma: [UInt8], width w: Int, height h: Int, circle: Circle?,
                        spot: (x: Double, y: Double) = (0.5, 0.5)) -> Reading? {
        guard w > 0, h > 0, luma.count >= w * h else { return nil }
        let cx = (circle?.centreX ?? 0.5) * Double(w), cy = (circle?.centreY ?? 0.5) * Double(h)
        // The picture's radius: the circle's, else half the frame's short side.
        let radius = circle.map { $0.radius * Double(h) } ?? Double(min(w, h)) / 2
        let inside2 = circle.map { pow($0.radius * Double(h) * 0.95, 2) }
        let sigma2 = pow(centreSigma * radius, 2)
        let sx = spot.x * Double(w), sy = spot.y * Double(h), sr2 = pow(spotRadius * Double(h), 2)
        var all = 0.0, sum = 0.0, weights = 0.0
        var counted = 0
        for y in 0..<h {
            let dy = Double(y) + 0.5 - cy, sdy = Double(y) + 0.5 - sy
            for x in 0..<w {
                let v = Double(luma[y * w + x])
                all += v
                let dx = Double(x) + 0.5 - cx
                let d2 = dx * dx + dy * dy
                let weight: Double
                switch mode {
                case .whole, .highlights:
                    weight = inside2.map { d2 <= $0 ? 1 : 0 } ?? 1
                case .centre:
                    if let inside2, d2 > inside2 { weight = 0 } else { weight = exp(-d2 / (2 * sigma2)) }
                case .spot:
                    let sdx = Double(x) + 0.5 - sx
                    weight = sdx * sdx + sdy * sdy <= sr2 ? 1 : 0
                }
                if weight > 0 { sum += v * weight; weights += weight; counted += 1 }
            }
        }
        let frameMean = all / Double(w * h)
        return Reading(frameMean: frameMean, areaMean: weights > 0 ? sum / weights : frameMean, counted: counted)
    }

    /// The bias that brings the area to what the phone's metering aims for on the whole frame (EV; negative = darker),
    /// within minCorrection...maxCorrection. The same formula as EyepieceRing.meteringCorrection, wider range.
    static func correction(_ r: Reading) -> Double {
        guard r.areaMean > 1, r.frameMean > 1 else { return 0 }
        return max(minCorrection, min(maxCorrection, log2(r.frameMean / r.areaMean)))
    }

    /// The upright picture's point (x right, y down, fractions) as the camera's point of interest (iPhone: the sensor's
    /// landscape frame, (0,0) top left with the home button on the right): the inverse of the turn LiveLuma makes.
    static func devicePoint(uprightX x: Double, uprightY y: Double) -> (x: Double, y: Double) { (y, 1 - x) }
    /// The camera's point of interest as the upright picture's point.
    static func uprightPoint(deviceX x: Double, deviceY y: Double) -> (x: Double, y: Double) { (1 - y, x) }
}

/// Protect highlights' loop (Metering.swift header): steps of 1/3 EV down while the blown share is over `high`, up only
/// after it has stayed under `low` for `raiseAfter` seconds; a step up undone within `undoWindow` doubles that wait (up
/// to `maxRaiseAfter`). One step per `settle` seconds at most, so each step is judged on frames taken after it.
struct HighlightGuard: Equatable {
    static let high = 0.005
    static let low = 0.001
    static let step = 1.0 / 3.0
    static let floor = -3.0
    static let settle = 1.0
    static let baseRaiseAfter = 3.0
    static let maxRaiseAfter = 24.0
    static let undoWindow = 2.0

    /// The bias it adds (≤ 0, in thirds of an EV).
    private(set) var bias = 0.0
    private(set) var raiseAfter = HighlightGuard.baseRaiseAfter
    private var lastStep = -Double.infinity
    private var lastRaise = -Double.infinity
    private var calmSince: Double?

    enum Step: Equatable { case none, down, up }

    /// One reading: `blown` share (0...1) at `now` (seconds, any steady clock). Returns the step taken.
    mutating func next(blown: Double, now: Double) -> Step {
        if blown < Self.low { if calmSince == nil { calmSince = now } } else { calmSince = nil }
        guard now - lastStep >= Self.settle else { return .none }
        if blown > Self.high, bias > Self.floor + 1e-9 {
            // A step up undone soon after: wait longer before the next one.
            if now - lastRaise <= Self.undoWindow { raiseAfter = min(Self.maxRaiseAfter, raiseAfter * 2) }
            bias = max(Self.floor, bias - Self.step)
            lastStep = now
            calmSince = nil
            return .down
        }
        if bias < -1e-9, let since = calmSince, now - since >= raiseAfter {
            bias = min(0, bias + Self.step)
            if abs(bias) < 1e-9 { bias = 0 }
            lastStep = now
            lastRaise = now
            calmSince = now
            return .up
        }
        return .none
    }

    /// Back to no bias (another mode chosen, manual or locked exposure, No scope ↔ Scope).
    mutating func reset() { self = HighlightGuard() }
}

/// What the app adds to the person's EV for the chosen mode (main queue): the ring correction (Whole picture, Protect
/// highlights), the area correction (Centre-weighted), nothing (Spot: the camera meters the point), plus Protect
/// highlights' guard. Applied only with auto exposure, not locked; changed only by ≥ 0.15 EV (or back to 0), as
/// RingWatch. Logs each change with its parts. Android: MeteringWatch.
struct MeteringWatch {
    private(set) var mode = MeteringMode.whole
    /// The bias in use (EV).
    private(set) var bias = 0.0
    private(set) var guardian = HighlightGuard()
    /// The last area correction measured (Centre-weighted), and the spot's last reading (for the log).
    private(set) var areaCorrection = 0.0
    private var lastSpotLog = -Double.infinity

    struct Outcome: Equatable { var biasChanged: Bool; var lines: [String] }

    /// The mode chosen (a change resets the guard and the area correction).
    mutating func setMode(_ m: MeteringMode) {
        guard m != mode else { return }
        mode = m
        guardian.reset()
        areaCorrection = 0
    }

    /// One reading. `ringBias`: RingWatch's correction now (0 without a ring or in No scope); `area`: the area reading
    /// (Centre-weighted, Spot), nil when not measured; `blown`: the blown share (Protect highlights), nil when not
    /// measured; `autoExposure`: auto exposure, not locked; `now`: seconds on a steady clock.
    mutating func update(ringBias: Double, area: Metering.Reading?, blown: Double?, autoExposure: Bool, now: Double) -> Outcome {
        var lines: [String] = []
        if !autoExposure {
            guardian.reset()
        } else {
            switch mode {
            case .centre:
                if let area { areaCorrection = EyepieceRing.tenth(Metering.correction(area)) }
            case .highlights:
                if let blown {
                    let step = guardian.next(blown: blown, now: now)
                    if step != .none {
                        lines.append(String(format: "metering: protect highlights %@ to %+.2f EV (blown %.2f%% of the picture; down over %.1f%%, up after %.0f s under %.1f%%) [METERING]",
                                            step == .down ? "down" : "up", guardian.bias, blown * 100, HighlightGuard.high * 100,
                                            guardian.raiseAfter, HighlightGuard.low * 100))
                    }
                }
            case .spot:
                if let area, now - lastSpotLog >= 10 {
                    lastSpotLog = now
                    lines.append(String(format: "metering: spot %.0f of 255, whole frame %.0f (camera meters the point; app adds nothing) [METERING]",
                                        area.areaMean, area.frameMean))
                }
            case .whole:
                break
            }
        }
        let wanted = autoExposure ? Self.wanted(mode: mode, ringBias: ringBias, areaCorrection: areaCorrection, guardBias: guardian.bias) : 0
        var changed = false
        if abs(wanted - bias) >= 0.15 || (wanted == 0 && bias != 0) {
            let was = bias
            bias = wanted
            changed = true
            lines.append(String(format: "metering: %@ correction %+.2f EV (was %+.2f; ring %+.1f, area %+.1f, highlights %+.2f) [METERING]",
                                mode.recordName, wanted, was, ringBias, areaCorrection, guardian.bias))
        }
        return Outcome(biasChanged: changed, lines: lines)
    }

    /// The bias for a mode from its parts (EV).
    static func wanted(mode: MeteringMode, ringBias: Double, areaCorrection: Double, guardBias: Double) -> Double {
        switch mode {
        case .whole: return ringBias
        case .centre: return areaCorrection
        case .spot: return 0
        case .highlights: return max(Metering.minCorrection, ringBias + guardBias)
        }
    }
}

/// The always-on log line of a metering change (METERING), the same words on Android.
enum MeteringLog {
    static func changed(from old: MeteringMode, to new: MeteringMode, scopeMode: String, source: String, note: String) -> String {
        "metering: \(old.recordName) → \(new.recordName) in \(scopeMode) (asked by \(source))\(note.isEmpty ? "" : "; \(note)") [METERING]"
    }
}
