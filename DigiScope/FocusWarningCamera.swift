//
// File: DigiScope/FocusWarningCamera.swift
// Description: The out-of-focus warning on the camera phone (operator 2027-01-01; rules and measure in FocusWarning.swift,
//              design in Design/Focus-Warning.md): stepped twice a second with the smart suggestions, it tells the frame
//              queue when to measure (only while the focus is fixed), publishes the warning (this phone and, through the
//              state, the remote), and logs with values: [FOCUS_WARNING] shown / cleared / tapped away, a [FOCUS_CHECK]
//              reading every 10 s while the focus is fixed, the measure's self-check on synthetic edges once per launch
//              ([FOCUS_CHECK] self-check PASS/FAIL), and a self-check ERROR when the warning stays unseen on a lit screen.
//              Also the no-telescope save note's rule (noTelescopeSaveNote) and the photo record's focus check.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940)
// Created: 2027-01-01
//

import Foundation

extension CameraModel {
    /// One step (main, twice a second from handleMotion, after the suggestions). `inputs`: the suggestions' inputs,
    /// for the picture movement and mounting.
    func tickFocusWarning(_ now: Date, inputs: SuggestionInputs) {
        let t = now.timeIntervalSinceReferenceDate
        let fixed = isFocusLocked
        // -diagFocusCheckAlways YES (device test only): also measured with autofocus, for a sharp baseline in the log; the
        // warning itself still needs a fixed focus.
        let wanted = (fixed || Self.focusCheckAlways) && !inputs.mounting
        if focusBlurWanted.withLock({ $0 }) != wanted {
            focusBlurWanted.withLock { $0 = wanted }
            let on = !fixed ? "on (autofocus: test baseline only, -diagFocusCheckAlways)"
                : "on (focus fixed: \(scopeMode == .scope ? "Scope, infinity" : String(format: "locked at %.2f", lensPosition)))"
            CaptureDiagnostics.mark("focus check [FOCUS_CHECK]: \(wanted ? on : "off (\(fixed ? "mounting" : "autofocus"))")")
            if wanted { runFocusSelfCheckOnce() }
        }
        let reading = focusBlurReading.withLock { $0 }
        let events = focusWarningWatch.step(now: t, .init(reading: reading, focusFixed: fixed, scope: scopeMode == .scope,
                                                          mounting: inputs.mounting, motionBlurPx: SmartSuggestions.blur(inputs)))
        for event in events {
            switch event {
            case .shown(_, let detail):
                focusWarningDrawn = nil
                CaptureDiagnostics.mark("out-of-focus warning shown [FOCUS_WARNING] (camera phone\(snapshotHasRemote ? " and remote" : "")): \(detail)", level: .warning)
            case .cleared(let after, let why):
                CaptureDiagnostics.mark(String(format: "out-of-focus warning cleared [FOCUS_WARNING] after %.1f s: %@", after, why))
            }
        }
        var visible = focusWarningWatch.visible
        // Layout matrix only (-diagCapture YES -diagFakeFocusWarning YES): the warning shown with fixed values, so its
        // layout is checked at 320 pt in each language without a blurred scene; a tap still hides it.
        if Self.fakeFocusWarning {
            if fakeFocusWarningSince == nil {
                fakeFocusWarningSince = t
                CaptureDiagnostics.mark("out-of-focus warning FAKE shown [FOCUS_WARNING] (-diagFakeFocusWarning): edge width 12.0 px, layout check")
            }
            visible = focusWarningWatch.dismissed || fakeFocusWarningTapped ? nil
                : FocusWarningInfo(width: 12, scope: scopeMode == .scope, since: fakeFocusWarningSince ?? t)
        }
        if focusWarning != visible { focusWarning = visible }
        // A reading line every 10 s while the check runs: the value behind the warning, whatever it decides.
        if wanted, let r = reading, t - lastFocusCheckLine >= 10 {
            lastFocusCheckLine = t
            CaptureDiagnostics.mark(String(format: "focus check [FOCUS_CHECK]: edge width %@ (p10 %@, p50 %@; %d edges, contrast %.0f), zoom %.1f×, %@, warning %@; measure %.2f ms",
                                           r.width.map { String(format: "%.0f samples (step %d)", $0, FocusBlur.step(zoom: r.zoom)) } ?? "not judged",
                                           r.p10.map { String(format: "%.0f", $0) } ?? "-", r.p50.map { String(format: "%.0f", $0) } ?? "-",
                                           r.edges, r.contrast, r.zoom,
                                           focusWarningWatch.judgedBlurred ? "blurred" : "sharp",
                                           focusWarningWatch.shown == nil ? "off" : focusWarningWatch.dismissed ? "tapped away" : "on", r.ms))
        }
        // Self-check: a warning on for 3 s with this phone's screen lit must have been drawn.
        if let on = visible, !screenDark, t - on.since > 3, focusWarningDrawn == nil, !focusWarningSelfChecked {
            focusWarningSelfChecked = true
            CaptureDiagnostics.mark("log self-check: out-of-focus warning on for 3 s but not drawn on the camera phone [FOCUS_WARNING]", level: .error)
        }
    }

    /// The warning view was drawn (camera phone) for the episode that began at `since`.
    func focusWarningWasDrawn(since: Double) {
        guard focusWarning?.since == since, focusWarningDrawn != since else { return }
        focusWarningDrawn = since
    }

    /// -diagFocusCheckAlways YES (diagnostics only): measure with autofocus too (focuswarning.sh's sharp baseline).
    static var focusCheckAlways: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagFocusCheckAlways")
    }

    /// -diagFakeFocusWarning YES (diagnostics only): the layout matrix's fixed warning.
    static var fakeFocusWarning: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagFakeFocusWarning")
    }

    /// A tap on the warning (this phone or the remote): hidden until it clears.
    func dismissFocusWarning(source: String) {
        if Self.fakeFocusWarning, focusWarning != nil, !fakeFocusWarningTapped {
            fakeFocusWarningTapped = true
            focusWarning = nil
            CaptureDiagnostics.mark("out-of-focus warning tapped away [FOCUS_WARNING] (from the \(source); the fake warning)")
            return
        }
        guard focusWarningWatch.dismiss() else {
            CaptureDiagnostics.mark("out-of-focus warning tap from the \(source): none shown now, nothing done")
            return
        }
        CaptureDiagnostics.mark("out-of-focus warning tapped away [FOCUS_WARNING] (from the \(source)); back when the picture is sharp and blurs again")
        focusWarning = focusWarningWatch.visible
    }

    /// The measure on two synthetic 160 × 160 pictures (32 px squares, sharp and box-blurred), once per launch when the
    /// check first runs: the measure as compiled for this phone must call the sharp one sharp and the blurred one blurred.
    private func runFocusSelfCheckOnce() {
        guard !focusSelfCheckDone else { return }
        focusSelfCheckDone = true
        let n = FocusBlur.side
        var sharp = [UInt8](repeating: 0, count: n * n)
        // 32 px squares, blurred by a 13 px box across and down (Mac: 5 px sharp, 17 px blurred). Smaller squares under a
        // wider blur become one even slope, which the measure rightly does not take for edges.
        for y in 0..<n { for x in 0..<n { sharp[y * n + x] = ((x / 32 + y / 32) % 2 == 0) ? 60 : 190 } }
        var blurred = sharp
        let k = 6
        for y in 0..<n { for x in 0..<n {
            var s = 0, c = 0
            for d in -k...k { let xx = x + d; if xx >= 0 && xx < n { s += Int(sharp[y * n + xx]); c += 1 } }
            blurred[y * n + x] = UInt8(s / c)
        } }
        var both = blurred
        for x in 0..<n { for y in 0..<n {
            var s = 0, c = 0
            for d in -k...k { let yy = y + d; if yy >= 0 && yy < n { s += Int(blurred[yy * n + x]); c += 1 } }
            both[y * n + x] = UInt8(s / c)
        } }
        let a = FocusBlur.measure(sharp, width: n, height: n).width ?? -1
        let b = FocusBlur.measure(both, width: n, height: n).width ?? -1
        let ok = a >= 0 && a < FocusWarningWatch.hideAt && b >= FocusWarningWatch.showAt
        CaptureDiagnostics.mark(String(format: "focus check [FOCUS_CHECK] self-check %@: synthetic squares sharp %.0f (under %.0f), blurred %.0f (at least %.0f)",
                                       ok ? "PASS" : "FAIL", a, FocusWarningWatch.hideAt, b, FocusWarningWatch.showAt), level: ok ? .info : .error)
    }

    /// The save note's rule (operator 2027-01-01): Scope mode, the run lined up over the whole frame (no eyepiece circle
    /// in its frames), and no circle seen or kept live since launch.
    func noTelescopeSaveNote(wholeFrame: Bool) -> Bool {
        scopeMode == .scope && wholeFrame && !ringSeenThisSession
    }

    /// The photo record's focus check (SetupRecord.focusCheck / focusEdgeWidth): "Out of focus" while the latest
    /// reading is judged blurred; the width whenever the check runs.
    func recordFocusCheck(_ r: inout SetupRecord) {
        guard isFocusLocked, let width = focusWarningWatch.latestWidth else { return }
        r.focusEdgeWidth = (width * 10).rounded() / 10
        if focusWarningWatch.judgedBlurred { r.focusCheck = SetupRecord.outOfFocus }
        CaptureDiagnostics.mark(String(format: "focus check in the photo's record [FOCUS_RECORD]: %@, edge width %.1f",
                                       r.focusCheck ?? "sharp", width))
    }
}
