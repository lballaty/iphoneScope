//
// File: DigiScope/ScopeFocusCamera.swift
// Description: The camera side of Scope mode focus at infinity (ScopeFocusRule.swift; Design/Scope-Modes.md section 10).
//              CameraModel calls these at camera start (restoreSettings), on switching into Scope (switchScopeCamera), on
//              resume (restoreLockedLensAfterPause), after a session restart (configureSession), when a configuration is
//              loaded (Setups.loadConfiguration) or saved, on a tap, and when the user moves the focus. Each apply goes
//              through the one existing lens path (setLensPosition, the Focus tab's ∞), is logged with the lens it found,
//              and is read back a second later: "scope focus: at infinity" or a WARN, plus SCOPE_FOCUS_SELF_CHECK.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopefocusinfinity)
// Created: 2026-12-30
//

import Foundation

extension SavedCameraSettings {
    /// What every Scope ready-made sets (2026-12-30): focus locked at infinity, a tap sets exposure only.
    mutating func setScopeFocusDefaults() {
        lockedLensPosition = 1
        tapAction = .exposureOnly
    }
}

extension CameraModel {
    /// The focus is locked at infinity now (main).
    var scopeFocusAtInfinity: Bool { ScopeFocusRule.atInfinity(locked: isFocusLocked, lens: lensPosition) }

    /// The active configuration as far as focus goes: the selected one, when it belongs to Scope.
    private func scopeFocusProfile() -> ScopeFocusRule.Profile? {
        let named = setups.configuration(named: setups.selectedConfiguration)
        return ScopeFocusRule.profile(for: .start, selected: named.map(Self.scopeFocusProfile), selectedMode: named.map { ScopeMode.from($0.mode) },
                                      loading: nil)
    }

    private static func scopeFocusProfile(_ named: NamedConfiguration) -> ScopeFocusRule.Profile {
        ScopeFocusRule.Profile(name: named.name, focusChosen: named.focusChosen == true,
                               lockedLens: named.configuration.camera.lockedLensPosition)
    }

    private func scopeFocusDecision(profile: ScopeFocusRule.Profile?) -> ScopeFocusRule.Decision {
        ScopeFocusRule.decide(mode: scopeMode, mounting: mounting.isOn, focusHelper: scopeFocus != nil, profile: profile)
    }

    /// Main. Settings about to be put back (camera start, a switch into Scope): their lens per the rule, so the lens moves
    /// once. Returns the decision for scopeFocusApplied, after the settings are applied.
    func scopeFocusAdjust(_ s: inout SavedCameraSettings) -> ScopeFocusRule.Decision {
        let decision = scopeFocusDecision(profile: scopeFocusProfile())
        if case .some(let lens) = ScopeFocusRule.lens(for: decision) { s.lockedLensPosition = lens }
        return decision
    }

    /// Main. Logs what was applied (with the lens found before), turns focus back to auto when a profile chose auto, and
    /// reads the camera back a second later.
    func scopeFocusApplied(_ decision: ScopeFocusRule.Decision, _ event: ScopeFocusRule.Event, lensWas: Float) {
        switch decision {
        case .leave: return
        case .infinity: CaptureDiagnostics.mark(ScopeFocusLog.infinity(event, lensWas: lensWas))
        case .manual(let lens, let profile): CaptureDiagnostics.mark(ScopeFocusLog.manual(lens, byProfile: DiagnosticsText.userText(profile)))
        case .auto(let profile):
            if isFocusLocked || isManualFocus { autoFocusOnly() }
            CaptureDiagnostics.mark(ScopeFocusLog.manual(nil, byProfile: DiagnosticsText.userText(profile)))
        }
        scopeFocusCheckLater(decision, event)
    }

    /// Main. The lens a start would put back for a saved `lens` (the settings test's expectation).
    func scopeFocusExpectedAtStart(_ lens: Float?) -> Float? {
        var s = SavedCameraSettings()
        s.lockedLensPosition = lens
        _ = scopeFocusAdjust(&s)
        return s.lockedLensPosition
    }

    /// Main. Resume, session restart: apply the rule to the camera as it is.
    func applyScopeFocus(_ event: ScopeFocusRule.Event) {
        let decision = scopeFocusDecision(profile: scopeFocusProfile())
        let lensWas = lensPosition
        switch decision {
        case .leave: return
        case .infinity: setLensPosition(1)
        case .manual(let lens, _): setLensPosition(lens)
        case .auto: break   // scopeFocusApplied turns focus back to auto
        }
        scopeFocusApplied(decision, event, lensWas: lensWas)
    }

    /// Main. The lens a configuration loads with: in Scope, infinity unless its focus was chosen on purpose.
    func scopeFocusForLoad(_ named: NamedConfiguration, mode: ScopeMode) -> Float? {
        let stored = named.configuration.camera.lockedLensPosition
        guard mode == .scope else { return stored }
        let decision = ScopeFocusRule.decide(mode: mode, mounting: mounting.isOn, focusHelper: scopeFocus != nil,
                                             profile: ScopeFocusRule.profile(for: .load, selected: nil, selectedMode: nil,
                                                                             loading: Self.scopeFocusProfile(named)))
        let lensWas = lensPosition
        // Logged and checked once the load has moved the lens (applySavedSettings follows this call).
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch decision {
            case .leave: return
            case .infinity: CaptureDiagnostics.mark(ScopeFocusLog.infinity(.load, lensWas: lensWas))
            case .manual(let lens, let profile): CaptureDiagnostics.mark(ScopeFocusLog.manual(lens, byProfile: DiagnosticsText.userText(profile)))
            case .auto(let profile): CaptureDiagnostics.mark(ScopeFocusLog.manual(nil, byProfile: DiagnosticsText.userText(profile)))
            }
            self.scopeFocusCheckLater(decision, .load)
        }
        switch ScopeFocusRule.lens(for: decision) {
        case .some(let lens): return lens
        case .none: return stored
        }
    }

    /// Main. A Save or Update: the focus is recorded as chosen only in Scope away from infinity (nil otherwise).
    func scopeFocusChosenOnSave(_ name: String) -> Bool? {
        let chosen = ScopeFocusRule.focusChosenOnSave(mode: scopeMode, atInfinity: scopeFocusAtInfinity)
        if chosen {
            CaptureDiagnostics.mark("scope focus: configuration \(DiagnosticsText.userText(name)) saved with its focus chosen [SCOPE_FOCUS_MANUAL] "
                                    + (isFocusLocked ? "manual \(ScopeFocusLog.lens(lensPosition))" : "auto"))
        }
        return chosen ? true : nil
    }

    /// Main. In Scope at infinity a tap sets exposure only (whatever the tap setting); true when it did.
    func scopeTapSetsExposureOnly() -> Bool {
        guard scopeFocus == nil, !ScopeFocusRule.tapSetsFocus(mode: scopeMode, atInfinity: scopeFocusAtInfinity) else { return false }
        CaptureDiagnostics.mark(ScopeFocusLog.tap + " (asked by \(commandSource))")
        return true
    }

    private static var lastUserNote: (kind: String, at: Date)?

    /// Main. A focus command from either phone (slider, −/+, ∞, Auto, AF centre); `lens` nil = autofocus. Logged in
    /// Scope, at most once a second while a slider moves, and at once when it goes back to infinity.
    func noteScopeFocusByUser(_ lens: Float?) {
        guard scopeMode == .scope, !mounting.isOn, scopeFocus == nil else { return }
        let now = Date()
        if let lens, lens >= ScopeFocusRule.infinityLens {
            Self.lastUserNote = ("infinity", now)
            CaptureDiagnostics.mark("scope focus: back to infinity (by \(commandSource)) [SCOPE_FOCUS_INFINITY] lens was \(ScopeFocusLog.lens(lensPosition))")
            return
        }
        let kind = lens == nil ? "auto" : "manual"
        if let last = Self.lastUserNote, last.kind == kind, now.timeIntervalSince(last.at) < 1 { return }
        Self.lastUserNote = (kind, now)
        CaptureDiagnostics.mark(ScopeFocusLog.manual(lens, byProfile: nil) + " from the \(commandSource)")
    }

    /// Main: a second after an apply, the camera read back: at infinity or a WARN, and the self-check line.
    private func scopeFocusCheckLater(_ decision: ScopeFocusRule.Decision, _ event: ScopeFocusRule.Event) {
        DispatchQueue.main.asyncAfter(deadline: .now() + ScopeFocusRule.checkAfter) { [weak self] in
            guard let self, self.scopeMode == .scope, !self.mounting.isOn else { return }
            self.deviceReadback { _, d in
                guard let d else {
                    CaptureDiagnostics.mark("scope focus: WARN no camera to read back [SCOPE_FOCUS_CHECK] (\(event.rawValue))", level: .warning)
                    return
                }
                if decision == .infinity {
                    let check = ScopeFocusLog.check(event, lens: d.lens, locked: d.focusLocked)
                    CaptureDiagnostics.mark(check.line, level: check.ok ? .info : .warning)
                }
                let tapExposure = !ScopeFocusRule.tapSetsFocus(mode: self.scopeMode,
                                                               atInfinity: ScopeFocusRule.atInfinity(locked: d.focusLocked, lens: d.lens))
                let selfCheck = ScopeFocusLog.selfCheck(mode: self.scopeMode, wanted: decision, lens: d.lens, locked: d.focusLocked,
                                                        tapExposure: tapExposure)
                CaptureDiagnostics.mark(selfCheck.line, level: selfCheck.ok ? .info : .error)
            }
        }
    }
}
