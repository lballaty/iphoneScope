//
// File: DigiScope/SmartSuggestionsCamera.swift
// Description: Smart suggestions on the camera phone (plan E29; rules in SmartSuggestions.swift, design in
//              Design/Smart-Suggestions.md): runs the rules twice a second from the motion handler, publishes the chip
//              (shown on this phone and, through the state, on the remote), logs every chip, answer and suppressed rule
//              with the measured values, and carries out an accepted action through the ordinary commands (source
//              "suggestion"), so nothing changes without a tap. Test only (-diagCapture): -diagFakeSuggestion <kind>
//              feeds the real rules fixed measurements for that kind; -diagSuggestionAnswer accept|dismiss|neverAgain
//              answers the chip 2 s after it appears, through the same path as a tap.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
// Created: 2026-12-31
//

import Foundation

extension CameraModel {
    /// The master switch on this (camera) phone; on by default.
    static var suggestionsEnabled: Bool {
        UserDefaults.standard.object(forKey: SmartSuggestions.enabledKey) as? Bool ?? true
    }

    /// -diagFakeSuggestion <kind> (diagnostics only): the kind whose rule gets fixed measurements.
    static var fakeSuggestion: Suggestion? {
        guard CaptureDiagnostics.isEnabled, let raw = UserDefaults.standard.string(forKey: "diagFakeSuggestion") else { return nil }
        return Suggestion(rawValue: raw)
    }

    /// Fixed measurements that make `kind`'s rule apply (and no rule before it), keeping this phone's exclusions.
    static func fakeInputs(_ kind: Suggestion, real: SuggestionInputs) -> SuggestionInputs {
        var s = SuggestionInputs(mode: .single, exposure: 1.0 / 250, iso: 100, maxISO: real.maxISO, mean: 0.45, clipped: 0,
                                 zoom: 1, sensorStill: true, pictureSpeed: 20, shimmer: 0.1, batteryUnplugged: 80)
        s.mounting = real.mounting
        s.busy = real.busy
        s.unseen = real.unseen
        switch kind {
        case .power: s.mode = .stack; s.batteryUnplugged = 15
        case .handheldShake: s.mode = .lucky; s.sensorStill = false
        case .lowLightHandheld: s.sensorStill = false; s.iso = 2000; s.exposure = 1.0 / 15; s.mean = 0.08; s.pictureSpeed = 100
        case .lowLightMounted: s.iso = 2000; s.exposure = 1.0 / 15; s.mean = 0.08
        case .shimmer: s.zoom = 4; s.shimmer = 0.7
        case .backlit: s.sensorStill = false; s.clipped = 0.05; s.mean = 0.25; s.pictureSpeed = 5
        }
        return s
    }

    /// One evaluation (main, twice a second from handleMotion).
    func tickSuggestions(_ now: Date, inputs real: SuggestionInputs) {
        let t = now.timeIntervalSinceReferenceDate
        if suggestionEngine.startedAt == nil { suggestionEngine.startedAt = t }
        var inputs = real
        if let fake = Self.fakeSuggestion {
            inputs = Self.fakeInputs(fake, real: real)
            if suggestionEngine.motion.isEmpty {
                CaptureDiagnostics.mark("SUGGEST_FORCED kind=\(fake.rawValue) (-diagFakeSuggestion): the rules get fixed measurements for this kind")
            }
        }
        let off = SmartSuggestions.off(from: UserDefaults.standard.string(forKey: SmartSuggestions.offKey) ?? "")
        let events = suggestionEngine.step(now: t, inputs, enabled: Self.suggestionsEnabled, off: off)
        for event in events { logSuggestion(event) }
        let shown = suggestionEngine.shown
        if suggestion != shown {
            suggestion = shown
            if let chip = shown, let answer = Self.testAnswer {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    guard let self, self.suggestion?.at == chip.at else { return }
                    CaptureDiagnostics.mark("SUGGEST_TEST answering \(answer.rawValue) (-diagSuggestionAnswer)")
                    self.handle(.suggestion(kind: chip.kind.rawValue, answer: answer.rawValue), from: "camera phone")
                }
            }
        }
    }

    /// -diagSuggestionAnswer accept|dismiss|neverAgain (diagnostics only).
    private static var testAnswer: SuggestionAnswer? {
        guard CaptureDiagnostics.isEnabled, let raw = UserDefaults.standard.string(forKey: "diagSuggestionAnswer") else { return nil }
        return SuggestionAnswer(rawValue: raw)
    }

    private func logSuggestion(_ event: SuggestionEngine.Event) {
        switch event {
        case .shown(let chip):
            CaptureDiagnostics.mark("SUGGEST_SHOWN kind=\(chip.kind.rawValue) action=\(chip.action.rawValue)"
                                    + (chip.shutter.map { " shutter=\(SmartSuggestions.shutterText($0))" } ?? "")
                                    + " (camera phone\(hasRemoteForSuggestions ? " and remote" : "")); \(chip.detail)")
        case .ended(let chip, let answer, let after):
            CaptureDiagnostics.mark(String(format: "SUGGEST_ANSWER kind=%@ answer=%@ after %.1f s (rules)", chip.kind.rawValue, answer.rawValue, after))
        case .suppressed(let kind, let reason, let detail):
            CaptureDiagnostics.mark("SUGGEST_SUPPRESSED kind=\(kind?.rawValue ?? "any") reason=\(reason); \(detail)")
        }
    }

    /// A remote is connected and shows the picture (the chip is in its state too).
    private var hasRemoteForSuggestions: Bool { snapshotHasRemote }

    /// The chip was answered on this phone or the remote (`source` says which). Accept carries out the action through
    /// the ordinary commands; neverAgain turns the kind off on this phone. A late answer (no such chip) is logged only.
    func answerSuggestion(kind raw: String, answer rawAnswer: String, source: String) {
        guard let kind = Suggestion(rawValue: raw), let answer = SuggestionAnswer(rawValue: rawAnswer),
              [.accept, .dismiss, .neverAgain].contains(answer) else {
            CaptureDiagnostics.mark("SUGGEST_ANSWER ignored: unknown kind \(raw) or answer \(rawAnswer) (from the \(source))", level: .warning)
            return
        }
        let now = Date().timeIntervalSinceReferenceDate
        guard case .ended(let chip, _, let after)? = suggestionEngine.answer(answer, kind: kind, now: now) else {
            CaptureDiagnostics.mark("SUGGEST_ANSWER kind=\(raw) answer=\(rawAnswer) from the \(source): no such chip on screen now (late), nothing done")
            return
        }
        suggestion = nil
        CaptureDiagnostics.mark(String(format: "SUGGEST_ANSWER kind=%@ answer=%@ after %.1f s (from the %@)", raw, rawAnswer, after, source))
        switch answer {
        case .neverAgain:
            var off = SmartSuggestions.off(from: UserDefaults.standard.string(forKey: SmartSuggestions.offKey) ?? "")
            off.insert(kind)
            let stored = SmartSuggestions.stored(off)
            UserDefaults.standard.set(stored, forKey: SmartSuggestions.offKey)
            CaptureDiagnostics.mark("suggestion turned off: \(raw) (from the \(source)); off now: \(stored)")
        case .accept:
            perform(chip)
        default:
            break
        }
    }

    /// Carries out the chip's action as the Shoot / Exposure tab would (source "suggestion"; refused while mounting or
    /// shooting like any command).
    private func perform(_ chip: ShownSuggestion) {
        let from = "suggestion"
        CaptureDiagnostics.mark("SUGGEST_ACTION \(chip.action.rawValue) for \(chip.kind.rawValue)")
        switch chip.action {
        case .powerSaver: handle(.setFieldPowerSaver(true), from: from)
        case .burst: handle(.setCaptureMode(.burst), from: from)
        case .stack: handle(.setCaptureMode(.stack), from: from)
        case .longStack:
            if captureMode != .stack { handle(.setCaptureMode(.stack), from: from) }
            handle(.setStackFrames(SmartSuggestions.longStackFrames), from: from)
        case .lucky: handle(.setCaptureMode(.lucky), from: from)
        case .isoAuto:
            let shutter = chip.shutter ?? SmartSuggestions.defaultHandheld
            handle(.setManualExposure(duration: shutter, iso: iso), from: from)
            handle(.setISOAuto(true), from: from)
        case .protectHighlights: handle(.setMetering(MeteringMode.highlights.rawValue), from: from)
        case .bracket: handle(.setBracket(BracketSettings(shots: 3, stepThirds: 3)), from: from)
        }
    }

    /// The master switch changed on this phone: logged; switching on brings back every turned-off kind.
    static func suggestionsSwitched(_ on: Bool, phone: String) {
        if on, let stored = UserDefaults.standard.string(forKey: SmartSuggestions.offKey), !stored.isEmpty {
            UserDefaults.standard.set("", forKey: SmartSuggestions.offKey)
            CaptureDiagnostics.mark("smart suggestions switched on (\(phone)); turned-off kinds back: \(stored)")
        } else {
            CaptureDiagnostics.mark("smart suggestions switched \(on ? "on" : "off") (\(phone))")
        }
    }
}
