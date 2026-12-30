//
// File: DigiScope/ScopeFocusRule.swift
// Description: Scope mode focus at infinity by default (operator 2026-12-30: "focus should be on infinite in scope mode
//              by default unless the user has changed it on purpose in a profile there is no scenario I can think of on
//              scope where we would want to change it except to see it is working"). Pure (Foundation only), so
//              Tools/ScopeMode/ScopeModeCheck checks it on the Mac:
//                - ScopeFocusRule.decide: mode x profile x event => leave / infinity / the profile's manual lens / auto;
//                - atInfinity, tapSetsFocus (in Scope at infinity a tap sets exposure only), focusChosenOnSave;
//                - ScopeFocusRule.chip: what the camera and the remote show (badge "∞", the strip's "Focus manual 0.83");
//                - ScopeFocusMigration: saved Scope focus that only came from defaults becomes infinity, a value the user
//                  saved in their own configuration stays (marked chosen), with counts;
//                - ScopeFocusLog: the always-on log lines, each with a code ("SCOPE_FOCUS_INFINITY", …).
//              Same names, rules and log lines as Android (ScopeFocusRule.kt). Design/Scope-Modes.md section 10.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopefocusinfinity)
// Created: 2026-12-30
//

import Foundation

enum ScopeFocusRule {
    /// The lens counts as at infinity from here (positions are 1/255 apart; 1.0 is the far end).
    static let infinityLens: Float = 0.99
    /// The camera is read back this long after each apply (WARN when the lens has not reached infinity).
    static let checkAfter: TimeInterval = 1

    /// When the rule is applied.
    enum Event: String, CaseIterable {
        case start = "camera start"
        case modeSwitch = "switched to Scope"
        case resume = "resume"
        case restart = "session restart"
        case load = "configuration loaded"
    }

    /// The active configuration (the selected one in Scope, or the one being loaded) as far as focus goes.
    struct Profile: Equatable {
        var name: String
        /// The user saved this configuration's focus on purpose (NamedConfiguration.focusChosen).
        var focusChosen: Bool
        /// Its locked lens; nil = autofocus.
        var lockedLens: Float?
    }

    enum Decision: Equatable {
        /// Not this rule's business (No scope, mounting, the focus assistant holds the lens).
        case leave(String)
        case infinity
        case manual(Float, profile: String)
        case auto(profile: String)
    }

    /// Which configuration counts for an event: the one being loaded, otherwise the selected one when it belongs to Scope.
    static func profile(for event: Event, selected: Profile?, selectedMode: ScopeMode?, loading: Profile?) -> Profile? {
        if event == .load { return loading }
        return selectedMode == .scope ? selected : nil
    }

    static func decide(mode: ScopeMode, mounting: Bool, focusHelper: Bool, profile: Profile?) -> Decision {
        if mode == .noScope { return .leave("no scope") }
        if mounting { return .leave("mounting") }
        if focusHelper { return .leave("focus assistant") }
        guard let p = profile, p.focusChosen else { return .infinity }
        guard let lens = p.lockedLens else { return .auto(profile: p.name) }
        return lens >= infinityLens ? .infinity : .manual(lens, profile: p.name)
    }

    static func atInfinity(locked: Bool, lens: Float) -> Bool { locked && lens >= infinityLens }

    /// In Scope with the focus at infinity a tap sets the exposure only, whatever the tap setting: it never refocuses.
    static func tapSetsFocus(mode: ScopeMode, atInfinity: Bool) -> Bool { !(mode == .scope && atInfinity) }

    /// A deliberate save (Save as new, Update) in Scope records the focus as chosen only when it is not at infinity.
    static func focusChosenOnSave(mode: ScopeMode, atInfinity: Bool) -> Bool { mode == .scope && !atInfinity }

    /// The lens a decision asks for at start (nil: autofocus, or nothing to change for .leave).
    static func lens(for decision: Decision) -> Float?? {
        switch decision {
        case .leave: return .none
        case .infinity: return .some(1)
        case .manual(let lens, _): return .some(lens)
        case .auto: return .some(nil)
        }
    }

    // MARK: What the screens show

    enum Chip: Equatable {
        /// Scope, focus at infinity: the top bar's focus badge reads "∞"; nothing in the strip.
        case infinity
        /// Scope, focus held elsewhere: "Focus manual 0.83" in the strip, a tap goes back to infinity.
        case manual(Float)
        /// Scope, autofocus: "Focus auto" in the strip, a tap goes back to infinity.
        case auto
    }

    /// nil: no Scope focus indicator (No scope, an older camera phone without modes, mounting, the focus assistant).
    static func chip(scopeMode raw: String?, mounting: Bool, focusHelper: Bool, locked: Bool, lens: Float) -> Chip? {
        guard let raw, ScopeMode.from(raw) == .scope, !mounting, !focusHelper else { return nil }
        if atInfinity(locked: locked, lens: lens) { return .infinity }
        return locked ? .manual(lens) : .auto
    }
}

// MARK: - Migration

enum ScopeFocusMigration {
    static let version = 1

    struct Entry: Equatable {
        var mode: String?
        var readyMade: String?
        var lockedLens: Float?
        var focusChosen: Bool?
    }

    enum Outcome: Equatable {
        /// Set to infinity (and, for a ready-made one, tap = exposure only).
        case infinity
        /// The user's own focus, kept and marked chosen.
        case kept
        case unchanged
    }

    struct Counts: Equatable {
        var readyMadeToInfinity = 0
        var ownToInfinity = 0
        var ownKept = 0
        var noScope = 0
        /// The last settings' lens before (nil: the last settings were already at infinity, in No scope, or none).
        var lastSettingsWas: Float?
    }

    static func outcome(_ e: Entry) -> Outcome {
        guard ScopeMode.from(e.mode) == .scope else { return .unchanged }
        if e.readyMade == nil, let lens = e.lockedLens, lens < ScopeFocusRule.infinityLens { return .kept }
        return .infinity
    }

    /// The outcome for each configuration, and the counts for the log.
    static func migrated(_ entries: [Entry], lastSettingsLens: Float??, lastSettingsMode: ScopeMode) -> (outcomes: [Outcome], counts: Counts) {
        var counts = Counts()
        let outcomes = entries.map { e -> Outcome in
            let o = outcome(e)
            switch o {
            case .unchanged: counts.noScope += 1
            case .kept: counts.ownKept += 1
            case .infinity: if e.readyMade != nil { counts.readyMadeToInfinity += 1 } else { counts.ownToInfinity += 1 }
            }
            return o
        }
        // The last settings (not a profile): in Scope, anything but infinity came from use, not a choice.
        if lastSettingsMode == .scope, case .some(let lens) = lastSettingsLens, (lens ?? 0) < ScopeFocusRule.infinityLens {
            counts.lastSettingsWas = lens ?? -1
        }
        return (outcomes, counts)
    }
}

// MARK: - Log lines (always on; Android writes the same words and codes)

enum ScopeFocusLog {
    static func lens(_ v: Float) -> String { String(format: "%.4f", v) }

    static func infinity(_ event: ScopeFocusRule.Event, lensWas: Float) -> String {
        "scope focus: infinity (\(event.rawValue)) [SCOPE_FOCUS_INFINITY] lens was \(lens(lensWas))"
    }

    /// `by`: "user", or the profile's name (written as by profile “Name”).
    static func manual(_ value: Float?, byProfile profile: String?) -> String {
        let who = profile.map { "profile “\($0)”" } ?? "user"
        return value.map { "scope focus: manual \(lens($0)) (by \(who)) [SCOPE_FOCUS_MANUAL]" }
            ?? "scope focus: auto (by \(who)) [SCOPE_FOCUS_MANUAL]"
    }

    static func check(_ event: ScopeFocusRule.Event, lens now: Float, locked: Bool) -> (line: String, ok: Bool) {
        let ok = ScopeFocusRule.atInfinity(locked: locked, lens: now)
        return (ok ? "scope focus: at infinity [SCOPE_FOCUS_CHECK] lens \(lens(now)) after 1 s (\(event.rawValue))"
                   : "scope focus: WARN not at infinity [SCOPE_FOCUS_CHECK] lens \(lens(now)) after 1 s (\(event.rawValue))\(locked ? "" : ", not locked")",
                ok)
    }

    static let tap = "scope focus: tap sets exposure only [SCOPE_FOCUS_TAP] focus stays at infinity"

    static func migration(_ c: ScopeFocusMigration.Counts) -> String {
        let last = c.lastSettingsWas.map { $0 < 0 ? "auto -> infinity" : "\(lens($0)) -> infinity" } ?? "unchanged"
        return "scope focus: migration [SCOPE_FOCUS_MIGRATION] v\(ScopeFocusMigration.version) – configurations: \(c.readyMadeToInfinity) ready-made and \(c.ownToInfinity) own set to infinity, \(c.ownKept) own kept (chosen), \(c.noScope) no scope unchanged; last settings: \(last)"
    }

    /// `wanted`: the decision applied; the camera read back `lens`/`locked`; `tapExposure`: a tap would set exposure only.
    static func selfCheck(mode: ScopeMode, wanted: ScopeFocusRule.Decision, lens now: Float, locked: Bool, tapExposure: Bool)
        -> (line: String, ok: Bool) {
        var problems: [String] = []
        let want: String
        switch wanted {
        case .leave(let why): want = "leave (\(why))"
        case .infinity:
            want = "infinity"
            if !ScopeFocusRule.atInfinity(locked: locked, lens: now) { problems.append("lens not at infinity") }
            if !tapExposure { problems.append("a tap would refocus") }
        case .manual(let l, _):
            want = "manual \(lens(l))"
            if !locked || abs(now - l) > 1.5 / 255 { problems.append("lens not where the profile set it") }
        case .auto:
            want = "auto"
            if locked { problems.append("focus locked, not auto") }
        }
        let ok = problems.isEmpty
        let state = "mode=\(mode.rawValue) want=\(want) lens=\(lens(now)) locked=\(locked ? "yes" : "no") tap=\(tapExposure ? "exposure" : "setting")"
        return ("scope focus: SELF-CHECK \(ok ? "PASS" : "FAIL") [SCOPE_FOCUS_SELF_CHECK] \(state)\(ok ? "" : ": " + problems.joined(separator: "; "))", ok)
    }
}
