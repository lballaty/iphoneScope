//
// File: DigiScope/ScopeMode.swift
// Description: Scope / No scope modes' rules (plan E23, Design/Scope-Modes.md; operator 2026-12-29: "also for proper
//              testing implementing that camera mode vs scope mode would be useful too"). Pure (Foundation only), so
//              Tools/ScopeMode/ScopeModeCheck checks them on the Mac:
//                - ScopeMode: the two values as stored, sent and logged ("scope", "noScope"); unknown ones read as scope;
//                - ScopeAids: what each mode shows (Fit to eyepiece, the scope focus assistant, the ring search, scope
//                  aim, the drift arrow's default, the level line, the lens buttons, the shake scale);
//                - ScopeModeRules: when a switch is refused (mounting, a photo, video, Repeat, a long stack, a timer),
//                  which commands No scope refuses, and the lens lock rule;
//                - ScopeLens: the camera to use per mode, the lens buttons, user zoom <-> the camera's zoom (1x is the
//                  main lens in both modes), the lens a zoom lands on;
//                - ScopeModeMigration: existing configurations and framings marked "scope" once, with counts;
//                - ScopeModePresets: the current mode's names for the quick choice and the shutter hold, the two
//                  headings of All settings…;
//                - ScopeScenes: which ready-made ids belong to which mode;
//                - ScopeModeLog: the always-on log lines, each with a code ("SCOPE_MODE_SWITCH", …).
//              Same names, rules and log lines as Android (ScopeMode.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopemode)
// Created: 2026-12-29
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb):
//               the level line and front/back tilt in Scope too (operator 2026-12-30).
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb, J16): the lens lock also holds while Macro is on
// Earlier: 2026-12-29, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode review fixes): refusals for photos in flight and an armed trigger; RAW per mode; the level
//               line's roll (drawn along the horizon sideways too) with hysteresis and a remote interval
//

import Foundation

// MARK: - The mode

enum ScopeMode: String, CaseIterable, Codable {
    case scope
    case noScope

    /// UserDefaults key of the camera phone's mode (absent: scope, today's behaviour).
    static let key = "scopeMode"

    /// A stored or sent value; nil or an unknown one (a newer phone's) reads as scope.
    static func from(_ raw: String?) -> ScopeMode { raw.flatMap(ScopeMode.init(rawValue:)) ?? .scope }

    /// Whether a stored or sent value is one this build knows.
    static func isKnown(_ raw: String?) -> Bool { raw.flatMap(ScopeMode.init(rawValue:)) != nil }

    var other: ScopeMode { self == .scope ? .noScope : .scope }

    /// English, for the setup record in photos and the session log (not translated: other programs read them).
    var recordName: String { self == .scope ? "Scope" : "No scope" }
}

// MARK: - What each mode shows

struct ScopeAids: Equatable {
    var fitToEyepiece: Bool
    var scopeFocusAssistant: Bool
    /// The eyepiece ring search, ring metering and lining up inside the circle.
    var eyepieceRing: Bool
    var scopeAimCalibration: Bool
    /// The drift arrow's default when the phone has no saved choice for this mode.
    var driftArrowDefault: Bool
    var levelIndicator: Bool
    var lensButtons: Bool
    /// Multiplies the shake dot's rotation limits (a hand or tripod at 1x is not a 40x scope).
    var shakeScale: Double

    static func of(_ mode: ScopeMode) -> ScopeAids {
        switch mode {
        case .scope:
            return ScopeAids(fitToEyepiece: true, scopeFocusAssistant: true, eyepieceRing: true, scopeAimCalibration: true,
                             driftArrowDefault: true, levelIndicator: true, lensButtons: false, shakeScale: 1)
        case .noScope:
            return ScopeAids(fitToEyepiece: false, scopeFocusAssistant: false, eyepieceRing: false, scopeAimCalibration: false,
                             driftArrowDefault: false, levelIndicator: true, lensButtons: true, shakeScale: 3)
        }
    }

    /// The drift arrow's switch key for the mode (each phone its own): Scope keeps the existing key.
    static func driftArrowKey(_ mode: ScopeMode) -> String { mode == .scope ? "driftArrow" : "driftArrow.noScope" }
    /// The level line's switch (each phone its own; both modes since operator 2026-12-30: "I dont see the tilt and horizon
    /// helper in the scope mode" — on a scope it reads the eyepiece's tilt, the scope's own on a straight scope).
    static let levelIndicatorKey = "levelIndicator"
}

// MARK: - When a switch may happen

enum ScopeModeRules {
    /// What the camera phone is doing when a switch is asked for.
    struct Busy: Equatable {
        var mounting = false
        var capturing = false
        var recording = false
        var repeating = false
        var longStacking = false
        var countingDown = false
        /// Photos taken but still being processed and saved (the capture flag clears before that ends).
        var photosInFlight = false
        /// The motion trigger is armed (it may fire at any moment).
        var armed = false
    }

    /// Why a switch is refused now (the log's reason word), or nil when it may go ahead. Mounting first: mounting never
    /// switches mode (standing decision 2026-12-27).
    static func refusal(_ busy: Busy) -> String? {
        if busy.mounting { return "mounting" }
        if busy.recording { return "recording" }
        if busy.repeating { return "repeating" }
        if busy.longStacking { return "long stack" }
        if busy.capturing { return "capturing" }
        if busy.photosInFlight { return "saving" }
        if busy.countingDown { return "timer" }
        if busy.armed { return "armed" }
        return nil
    }

    /// Commands No scope refuses (logged; the panels do not offer them there): the scope's own aids. A scope focus
    /// "off" is always carried out, so a helper left running stops.
    static let refusedInNoScope: Set<String> = ["fitZoomToEyepiece"]

    static func refuses(kind: String, startsScopeFocus: Bool, in mode: ScopeMode) -> Bool {
        guard mode == .noScope else { return false }
        return refusedInNoScope.contains(kind) || (kind == "setScopeFocus" && startsScopeFocus)
    }

    // MARK: RAW per mode (review 2026-12-29: a round trip through No scope must not turn RAW off for good)

    /// UserDefaults key of the person's RAW choice in a mode.
    static func rawKey(_ mode: ScopeMode) -> String { "scopeMode.raw.\(mode.rawValue)" }

    /// RAW on the new camera: the person's choice for that mode (nil: none saved, so the choice in use carries over),
    /// possible only where the camera offers RAW. `notice`: they want RAW and this camera has none (said on screen).
    static func rawAfterSwitch(saved: Bool?, current: Bool, available: Bool) -> (on: Bool, notice: Bool) {
        let wanted = saved ?? current
        return (wanted && available, wanted && !available)
    }

    /// The lens is locked while anything that takes pictures runs, so a run never jumps lens (design §9); automatic
    /// otherwise. Scope has one lens, so nothing to lock. Macro on (J16, Design/Macro.md) holds its lens too.
    static func lensLocked(mode: ScopeMode, running: Bool, macro: Bool = false) -> Bool { mode == .noScope && (running || macro) }
}

// MARK: - Lenses and zoom

enum ScopeLens {
    enum Kind: String, CaseIterable, Codable {
        case ultraWide, wide, telephoto

        /// English, for the setup record in photos.
        var recordName: String {
            switch self {
            case .ultraWide: return "ultra wide"
            case .wide: return "wide"
            case .telephoto: return "telephoto"
            }
        }
    }

    /// The cameras the app asks for, by AVFoundation's device type raw names (kept as strings so this file builds on a
    /// Mac without AVFoundation's iOS types).
    static let wideAngle = "AVCaptureDeviceTypeBuiltInWideAngleCamera"
    static let triple = "AVCaptureDeviceTypeBuiltInTripleCamera"
    static let dualWide = "AVCaptureDeviceTypeBuiltInDualWideCamera"
    static let dual = "AVCaptureDeviceTypeBuiltInDualCamera"

    /// The camera for a mode, from the back cameras the phone has: Scope the main lens alone (never switches); No scope
    /// the virtual camera with the most lenses, or the main lens when the phone has none.
    static func deviceChoice(_ mode: ScopeMode, available: Set<String>) -> String {
        guard mode == .noScope else { return wideAngle }
        return [triple, dualWide, dual].first { available.contains($0) } ?? wideAngle
    }

    /// What the app knows about the camera in use.
    struct Info: Equatable {
        /// The lenses in order of the camera's zoom (ultra wide first when there is one).
        var lenses: [Kind]
        /// The camera's zoom where each next lens takes over (one fewer than lenses).
        var switchOvers: [Double]
        var isVirtual: Bool

        static let mainOnly = Info(lenses: [.wide], switchOvers: [], isVirtual: false)

        /// The camera's zoom at 1x user zoom (the main lens): the first switch-over when the first lens is the ultra wide.
        var wideFactor: Double {
            guard lenses.first == .ultraWide, let first = switchOvers.first, first > 0 else { return 1 }
            return first
        }

        /// The lowest user zoom: 0.5 with an ultra wide in the virtual camera.
        var minUserZoom: Double { 1 / wideFactor }

        /// The lens buttons, as user zooms: the ultra wide, 1x, the telephoto at its own zoom. Empty with one lens.
        var lensButtons: [Double] {
            guard isVirtual, lenses.count > 1 else { return [] }
            var out: [Double] = []
            for (i, lens) in lenses.enumerated() {
                switch lens {
                case .ultraWide: out.append(Self.rounded(1 / wideFactor))
                case .wide: out.append(1)
                case .telephoto:
                    let at = i > 0 && i - 1 < switchOvers.count ? switchOvers[i - 1] : 2 * wideFactor
                    out.append(Self.rounded(at / wideFactor))
                }
            }
            return out
        }

        /// The lens a user zoom lands on (the camera's own choice when automatic; its own switch-overs).
        func lens(atUserZoom user: Double) -> Kind {
            let device = user * wideFactor
            var index = 0
            for (i, at) in switchOvers.enumerated() where device >= at - 0.001 { index = i + 1 }
            return index < lenses.count ? lenses[index] : (lenses.last ?? .wide)
        }

        /// The user zoom of a lens (a ready-made scene's lensChoice): nil when this phone has no such lens.
        func userZoom(of lens: Kind) -> Double? {
            guard let i = lenses.firstIndex(of: lens) else { return nil }
            let buttons = lensButtons
            if buttons.count == lenses.count { return buttons[i] }
            return lens == .wide ? 1 : nil
        }

        /// One decimal for 0.5, whole numbers otherwise (a 2.0 switch-over over a 2.0 wide factor is 1x).
        static func rounded(_ v: Double) -> Double {
            v < 1 ? (v * 10).rounded() / 10 : (v * 2).rounded() / 2
        }
    }

    static func deviceZoom(user: Double, wideFactor: Double) -> Double { user * max(wideFactor, 1) }
    static func userZoom(device: Double, wideFactor: Double) -> Double { device / max(wideFactor, 1) }
}

// MARK: - The level line (No scope, Q4)

enum ScopeLevel {
    /// The line moves in steps this size (degrees), so the screen redraws only on a visible change.
    static let step = 0.5
    /// Hysteresis: a new step is taken only once the reading is this far past the step's half (review 2026-12-29), so a
    /// hand's tremor at a step's edge does not redraw the line back and forth.
    static let band = 0.2
    /// Within this of level the line shows as level (the theme's On colour).
    static let levelWithin = 1.0
    /// The remote gets the angle at most this often (seconds): it is not part of every state packet.
    static let remoteInterval = 0.5

    /// The roll in -180…180 degrees (0: held upright and level; ±90: held sideways).
    static func normalised(_ rollDeg: Double) -> Double {
        guard rollDeg.isFinite else { return 0 }
        var r = rollDeg.truncatingRemainder(dividingBy: 360)
        if r > 180 { r -= 360 } else if r <= -180 { r += 360 }
        return r
    }

    /// The tilt from level whichever way the phone is held (upright or sideways): -45…45 degrees.
    static func tilt(rollDeg: Double) -> Double {
        guard rollDeg.isFinite else { return 0 }
        return rollDeg - (rollDeg / 90).rounded() * 90
    }

    /// The roll in `step`s, as published. The line is drawn turned by minus this, so it lies along the real horizon
    /// both upright and sideways (the app's screen is portrait-only).
    static func shown(rollDeg: Double) -> Double { (normalised(rollDeg) / step).rounded() * step }

    /// The next published roll from the one shown and a new reading: unchanged until the reading leaves the step's
    /// half-width plus `band`.
    static func updated(_ shownRoll: Double?, rollDeg: Double) -> Double {
        let r = normalised(rollDeg)
        guard let s = shownRoll else { return shown(rollDeg: r) }
        let difference = abs(normalised(r - s))
        return difference >= step / 2 + band ? shown(rollDeg: r) : s
    }

    /// Level within `levelWithin`, upright or sideways (the roll's distance from the nearest quarter turn).
    static func isLevel(_ rollDeg: Double) -> Bool { abs(tilt(rollDeg: rollDeg)) < levelWithin }
}

// MARK: - Existing lists get a mode once

enum ScopeModeMigration {
    static let version = 1

    struct Counts: Equatable {
        var configurationsMarked = 0
        var configurationsKept = 0
        var framingsMarked = 0
        var framingsKept = 0
    }

    /// Every configuration and framing without a mode is marked scope (today's behaviour); a mode already set is kept.
    static func migrated(configurationModes: [String?], framingModes: [String?])
        -> (configurations: [String], framings: [String], counts: Counts) {
        var counts = Counts()
        let configurations = configurationModes.map { m -> String in
            if let m { counts.configurationsKept += 1; return m }
            counts.configurationsMarked += 1
            return ScopeMode.scope.rawValue
        }
        let framings = framingModes.map { m -> String in
            if let m { counts.framingsKept += 1; return m }
            counts.framingsMarked += 1
            return ScopeMode.scope.rawValue
        }
        return (configurations, framings, counts)
    }
}

// MARK: - Presets per mode

enum ScopeModePresets {
    /// The names of `mode`'s configurations, in the library's order. A configuration without a mode counts as scope.
    static func names(in mode: ScopeMode, names: [String], modes: [String?]) -> [String] {
        names.indices.filter { i in ScopeMode.from(i < modes.count ? modes[i] : nil) == mode }.map { names[$0] }
    }

    /// All settings…: both modes, the current one first, each under its heading; an empty group is left out.
    static func sections(current: ScopeMode, names: [String], modes: [String?]) -> [(mode: ScopeMode, names: [String])] {
        [current, current.other].compactMap { m in
            let list = Self.names(in: m, names: names, modes: modes)
            return list.isEmpty ? nil : (m, list)
        }
    }
}

// MARK: - Ready-made scenes per mode

enum ScopeScenes {
    static let scope = ["action", "moon", "planets", "stars", "nightScene", "meteors", "aurora", "birds", "landscape"]
    static let noScope = ["nsNight", "nsAction", "nsLandscape", "nsPortrait", "nsMacro", "nsBacklit", "nsMeteors", "nsAurora"]
    /// UserDefaults key: the new scenes (birds, landscape and the No scope ones) were offered once.
    static let offeredKey = "scopeModeScenesOffered"

    static func ids(for mode: ScopeMode) -> [String] { mode == .scope ? scope : noScope }

    /// The mode a ready-made id belongs to (nil: not a ready-made id this build knows).
    static func mode(ofReadyMade id: String) -> ScopeMode? {
        scope.contains(id) ? .scope : noScope.contains(id) ? .noScope : nil
    }
}

// MARK: - Log lines (always on)

enum ScopeModeLog {
    static func launch(_ mode: ScopeMode, saved raw: String?) -> String {
        let savedText = raw.map { ScopeMode.isKnown($0) ? $0 : "'\($0)' (unknown, read as scope)" } ?? "none"
        return "scope mode: at launch [SCOPE_MODE_LAUNCH] mode=\(mode.rawValue) (saved: \(savedText))"
    }
    static func switched(from: ScopeMode, to: ScopeMode, by source: String, lens: ScopeLens.Kind, zoom: Double) -> String {
        String(format: "scope mode: switched [SCOPE_MODE_SWITCH] %@ -> %@ by=%@ lens=%@ zoom=%.2f",
               from.rawValue, to.rawValue, source, lens.rawValue, zoom)
    }
    static func alreadyIn(_ mode: ScopeMode, by source: String) -> String {
        "scope mode: already \(mode.rawValue) [SCOPE_MODE_SWITCH] by=\(source); nothing changes"
    }
    static func refused(to raw: String, by source: String, reason: String) -> String {
        "scope mode: refused [SCOPE_MODE_REFUSED] to=\(raw) by=\(source) reason=\(reason)"
    }
    static func camera(mode: ScopeMode, device: String, info: ScopeLens.Info, raw: Bool, seconds: Double) -> String {
        let buttons = info.lensButtons.map { $0 < 1 ? String(format: "%.1f", $0) : String(format: "%g", $0) }
        return String(format: "scope mode: camera [SCOPE_MODE_CAMERA] mode=%@ device=%@ lenses=[%@] buttons=[%@] wideFactor=%.2f raw=%@ took=%.2fs",
                      mode.rawValue, device, info.lenses.map(\.rawValue).joined(separator: ", "),
                      buttons.joined(separator: ", "), info.wideFactor, raw ? "yes" : "no", seconds)
    }
    static func cameraFailed(mode: ScopeMode, device: String, error: String) -> String {
        "scope mode: camera FAILED [SCOPE_MODE_CAMERA] mode=\(mode.rawValue) device=\(device): \(error); the main lens stays"
    }
    static func lens(from: ScopeLens.Kind?, to: ScopeLens.Kind, zoom: Double, seconds: Double?, mode: ScopeMode) -> String {
        String(format: "scope mode: lens [SCOPE_MODE_LENS] %@ -> %@ zoom=%.2f took=%@ mode=%@",
               from?.rawValue ?? "none", to.rawValue, zoom, seconds.map { String(format: "%.2fs", $0) } ?? "n/a", mode.rawValue)
    }
    static func lensLock(_ locked: Bool, lens: ScopeLens.Kind, mode: ScopeMode, supported: Bool) -> String {
        "scope mode: lens switching [SCOPE_MODE_LENS_LOCK] \(locked ? "locked (run)" : "automatic") lens=\(lens.rawValue) mode=\(mode.rawValue)\(supported ? "" : " (this camera cannot lock its lens: one lens, or switching unsupported)")"
    }
    static func migration(_ c: ScopeModeMigration.Counts) -> String {
        "scope mode: migration [SCOPE_MODE_MIGRATION] v\(ScopeModeMigration.version) – configurations: \(c.configurationsMarked) marked scope, \(c.configurationsKept) kept; framings: \(c.framingsMarked) marked scope, \(c.framingsKept) kept"
    }
    /// `name`: the configuration's name as the log shows it (typed text redacted by the caller).
    static func preset(_ name: String, is mode: ScopeMode, from current: ScopeMode) -> String {
        "scope mode: preset [SCOPE_MODE_PRESET] \(name) is \(mode.rawValue): switching from \(current.rawValue)"
    }
    static func framing(_ name: String, is mode: ScopeMode, from current: ScopeMode) -> String {
        "scope mode: framing [SCOPE_MODE_PRESET] \(name) is \(mode.rawValue): switching from \(current.rawValue)"
    }
    static func presetsAfterMounting(mode: ScopeMode, phone: String, rows: Int) -> String {
        "scope mode: presets after mounting [SCOPE_MODE_PRESETS_AFTER_MOUNTING] mode=\(mode.rawValue) phone=\(phone) rows=\(rows)"
    }
    static func commandRefused(_ kind: String, by source: String) -> String {
        "scope mode: command refused [SCOPE_MODE_REFUSED] \(kind) by=\(source) reason=noScope (a scope aid)"
    }
    /// The self-check after a switch: in No scope Fit to eyepiece and the scope focus assistant are hidden and the ring
    /// search is off; in Scope the camera is the main lens alone.
    static func selfCheck(mode: ScopeMode, fitShown: Bool, focusHelperShown: Bool, ringSearch: Bool, cameraIsMainOnly: Bool)
        -> (line: String, ok: Bool) {
        var problems: [String] = []
        if mode == .noScope {
            if fitShown { problems.append("Fit to eyepiece shown") }
            if focusHelperShown { problems.append("scope focus assistant shown") }
            if ringSearch { problems.append("ring search on") }
        } else if !cameraIsMainOnly {
            problems.append("camera is not the main lens alone")
        }
        let ok = problems.isEmpty
        let state = "mode=\(mode.rawValue) fit=\(fitShown ? "shown" : "hidden") focusHelper=\(focusHelperShown ? "shown" : "hidden") ring=\(ringSearch ? "on" : "off") camera=\(cameraIsMainOnly ? "main" : "virtual")"
        return ("scope mode: SELF-CHECK \(ok ? "PASS" : "FAIL") [SCOPE_MODE_SELF_CHECK] \(state)\(ok ? "" : ": " + problems.joined(separator: "; "))", ok)
    }
}
