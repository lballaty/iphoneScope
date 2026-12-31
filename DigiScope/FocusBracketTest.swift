//
// File: DigiScope/FocusBracketTest.swift
// Description: Device test for build 13 E14 and E3 (Design/Focus-Bracketing.md, Design/Merge-Exposures.md), run on the
//              camera phone after the start-up restore with -diagCapture YES -diagFocusBracketTest YES
//              (Tools/DeviceTests/focusbracket.sh):
//                1. Scope: a focus bracket of 3 photos; each photo's lens where it was asked (within 1.5 of 255 stops),
//                   near to far; the main lens must not fall back;
//                2. No scope: a focus bracket of 3 photos; either taken as asked (the virtual camera or its lens
//                   streaming now holds the positions) or the fallback (one photo) with its reason logged: the
//                   iPhone 12/13's virtual camera refused a lens position for the macro worker (2026-12-30);
//                3. Merge bracket: a 3-photo exposure bracket at 1 EV with Merge on: the merged photo saved, its
//                   record MergedBracket with the bracket's id, its time and memory logged; a refusal (too little
//                   detail in a dark room) is said and not failed, the bracket's 3 photos must be saved either way;
//                4. focus put back after each focus bracket as it was found (mode, and a locked lens's position).
//              7 to 10 photos in all (recorded as test photos by id). Settings, Scope mode and mounting mode are put back
//              as found and compared. Every check logs "focus bracket test: PASS|FAIL|SKIP <what>", then
//              "focus bracket test: end".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14)
// Created: 2026-12-31
//

import AVFoundation
import Foundation

extension CameraModel {
    static var focusBracketTestRequested: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagFocusBracketTest")
    }

    func focusBracketTestAfterRestore() {
        guard Self.focusBracketTestRequested else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await self.focusBracketTest()
        }
    }

    /// The focus mode and lens position of the camera now (session queue).
    func readFocus() async -> (mode: String, lens: Double) {
        await withCheckedContinuation { continuation in
            withDevice { d in continuation.resume(returning: (Self.focusModeName(d.focusMode), Double(d.lensPosition))) }
        }
    }

    @MainActor
    private func focusBracketTest() async {
        func check(_ ok: Bool, _ what: String) { CaptureDiagnostics.mark("focus bracket test: \(ok ? "PASS" : "FAIL") \(what)") }
        func note(_ what: String) { CaptureDiagnostics.mark("focus bracket test: \(what)") }
        func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        func shoot(_ label: String, limit: Double = 60) async -> Bool {
            let before = shotsTaken
            let started = Date()
            while isBusy, Date().timeIntervalSince(started) < 10 { await pause(0.1) }
            shutter(delay: 0)
            while (shotsTaken == before || pendingSaves > 0 || isBusy), Date().timeIntervalSince(started) < limit { await pause(0.2) }
            let ok = shotsTaken > before && pendingSaves == 0
            note(String(format: "%@ %@ in %.1f s", label, ok ? "taken and saved" : "NOT finished", Date().timeIntervalSince(started)))
            return ok
        }
        /// One focus bracket of 3 in the mode now, its checks, and the focus put back.
        func focusRun(_ label: String, mustTake: Bool) async {
            let before = await readFocus()
            // The bracket is saved per mode: this mode's is put back before leaving it.
            let modeBracket = bracket
            defer { setBracket(modeBracket, source: "focus bracket test put back (\(label))") }
            note(String(format: "%@: focus before %@, lens %.3f", label, before.mode, before.lens))
            if captureMode != .single { setCaptureMode(.single) }
            setBracket(BracketSettings.off.choosing(menu: -3), source: "focus bracket test")
            await pause(1.5)
            let taken = await shoot("\(label) focus bracket")
            if let why = lastFocusBracketFallback {
                check(!mustTake && taken, "\(label): fallback to one photo (\(why))\(mustTake ? " – the main lens must hold a lens position" : ", logged")")
            } else {
                let verdict = FocusBracket.check(lastFocusBracket)
                let text = lastFocusBracket.map { String(format: "%.3f→%@", $0.asked, $0.reached.map { String(format: "%.3f", $0) } ?? "?") }.joined(separator: ", ")
                check(taken && lastFocusBracket.count == 3 && verdict == nil,
                      "\(label): 3 photos, lens positions near to far as asked (\(text))\(verdict.map { " – \($0)" } ?? "")")
            }
            await pause(1)
            let after = await readFocus()
            let lensBack = before.mode != "locked" || abs(after.lens - before.lens) <= FocusBracket.tolerance
            check(after.mode == before.mode && lensBack,
                  String(format: "%@: focus put back (%@ lens %.3f; found %@ lens %.3f)", label, after.mode, after.lens, before.mode, before.lens))
        }

        // Mounting mode left on (the shared iPhone 12): off for the test, on again at the end.
        let wasMounting = mounting.isOn
        if wasMounting {
            note("mounting mode is on: turned off for the test, back on at the end")
            setMounting(false, source: "focus bracket test")
            await pause(3)
        }
        let foundMode = scopeMode
        let found = currentSettings()
        let foundBracket = bracket
        note("start, found: \(scopeMode.rawValue), \(found.summary)")
        if mounting.isOn {
            check(false, "mounting mode did not turn off: no photos can be taken")
            note("end"); return
        }
        if repeatSettings.enabled {
            check(false, "Repeat is on: the shutter would start a Repeat run (turn it off and run again)")
            note("end"); return
        }
        if isManualExposure { setAutoExposure() }
        if isExposureLocked { toggleExposureLock() }
        handle(.setPreCapture(0))
        if isArmed { setArmed(false) }
        setCaptureMode(.single)

        // The setting itself: one menu, the state the remote sees, the saved settings.
        setBracket(BracketSettings.off.choosing(menu: -5), source: "focus bracket test")
        check(snapshot.bracket?.focusShots == 5 && snapshot.bracket?.shots == 0 && snapshot.bracketExtras == true,
              "focus bracket 5 in the state sent to the remote (shots 0, bracketExtras)")
        check(currentSettings().focusBracketShots == 5 && currentSettings().bracketShots == nil, "focus bracket kept in the saved settings")

        // 1. Scope.
        if scopeMode != .scope { _ = setScopeMode(.scope, source: "focus bracket test"); await pause(4) }
        await focusRun("Scope", mustTake: true)

        // 2. No scope.
        if setScopeMode(.noScope, source: "focus bracket test") {
            await pause(5)
            await focusRun("No scope", mustTake: false)
            _ = setScopeMode(.scope, source: "focus bracket test")
            await pause(4)
        } else {
            note("SKIP No scope: the mode could not be chosen")
        }

        // 3. Merge bracket.
        setBracket(BracketSettings(shots: 3, stepThirds: 3, merge: true), source: "focus bracket test")
        check(snapshot.bracket?.merge == true && currentSettings().bracketMerge == true, "Merge bracket on in the state and the saved settings")
        await pause(2)
        lastBracket = []
        let mergedTaken = await shoot("merge bracket", limit: 120)
        check(mergedTaken && lastBracket.count == 3, "merge bracket: \(lastBracket.count) of 3 bracket photos saved")
        if let o = lastMergedBracket {
            if o.data != nil {
                check(o.width > 0, String(format: "merged photo saved %dx%d in %d ms (plan %d, blend %d), memory +%.0f MB, available %@ MB",
                                          o.width, o.height, o.totalMs, o.planMs, o.renderMs, o.peakMB,
                                          o.availableBeforeMB.map { String(format: "%.0f", $0) } ?? "?"))
            } else if let r = o.refusal {
                note("SKIP merged photo: refused (\(r.code): \(r.logText)) – the scene decides (a dark or plain scene has too little detail to line up)")
            } else {
                check(false, "merged photo: FAILED (\(o.failure ?? "?"))")
            }
        } else {
            check(false, "merged photo: no outcome (the merge did not run)")
        }

        // Put back as found.
        setBracket(foundBracket, source: "focus bracket test put back")
        if scopeMode != foundMode { _ = setScopeMode(foundMode, source: "focus bracket test put back"); await pause(4) }
        applySavedSettings(found, resetOthers: true)
        await pause(2)
        let back = currentSettings()
        check(back.bracket == found.bracket && back.captureMode == found.captureMode && scopeMode == foundMode
              && (back.manualDuration == nil) == (found.manualDuration == nil),
              "put back: \(scopeMode.rawValue), \(back.summary)")
        if wasMounting {
            setMounting(true, source: "focus bracket test put back")
            await pause(2)
            check(mounting.isOn, "put back: mounting mode on again, as found")
        }
        note("end")
    }
}
