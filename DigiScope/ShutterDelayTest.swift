//
// File: DigiScope/ShutterDelayTest.swift
// Description: Device test for the shutter delay (release plan J2/J5, Design/Shutter-Delay.md), run on the camera phone
//              after the start-up restore with -diagShutterDelayTest YES. The same protocol before and after a change:
//              Single, timer off, RAW off, the on-screen shutter's path (handle(.shutter(delay: 0))), one press every
//              ~3 s once the previous photo is in Photos, 5 presses in each group:
//                auto-quality (Fast shutter off), auto-fast (Fast shutter on), manual-quality (manual exposure at the
//                values auto exposure had just chosen, so only the mode differs), locked-quality (auto exposure held
//                by the exposure lock).
//              Each photo writes its own SHUTTER_TIMING line (ShutterDelay.swift); this test only marks the groups:
//              "shutter delay test: group <name> begin|end", and puts every setting back as found (checked and logged).
//              Tools/DeviceTests/shutterdelay.sh runs it, check-shutterdelay-logs.py reads the lines. 20 photos reach
//              Photos on the camera phone; the checker lists them for clean-up.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)
// Created: 2026-12-30
//

import Foundation

extension CameraModel {
    static var shutterDelayTestRequested: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagShutterDelayTest")
    }

    func shutterDelayTestAfterRestore() {
        guard Self.shutterDelayTestRequested else { return }
        Task { @MainActor in
            // Let the camera settle (auto exposure, focus, prepared capture) as a person would before the first press.
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await self.shutterDelayTest()
        }
    }

    @MainActor
    private func shutterDelayTest() async {
        func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        func check(_ ok: Bool, _ what: String) { CaptureDiagnostics.mark("shutter delay test: \(ok ? "PASS" : "FAIL") \(what)") }
        /// Waits until nothing is being taken or saved (at most `limit` s).
        func idle(_ limit: Double = 15) async -> Bool {
            let started = Date()
            while isCapturing || pendingSaves > 0 || countdown != nil {
                if Date().timeIntervalSince(started) > limit { return false }
                await pause(0.05)
            }
            return true
        }

        let found = currentSettings()
        let foundRaw = rawEnabled
        CaptureDiagnostics.mark("shutter delay test: start, found: \(found.summary), RAW \(foundRaw ? "on" : "off")")
        setCaptureMode(.single)
        if rawEnabled { setRaw(false) }
        let presses = 5
        // Exposure: "auto", "manual" (the values auto exposure had just chosen, so only the mode differs) or "locked"
        // (auto exposure held by the exposure lock: whether zero shutter lag survives it, Design/Shutter-Delay.md).
        // "silent": Shutter sound off for that group (ShutterSound, R4; only where iOS allows it, else the group is skipped).
        let groups: [(name: String, fast: Bool, exposure: String, silent: Bool)] = [
            ("auto-quality", false, "auto", false), ("auto-fast", true, "auto", false), ("manual-quality", false, "manual", false),
            ("locked-quality", false, "locked", false), ("auto-fast-silent", true, "auto", true),
        ]
        let defaults = UserDefaults.standard
        let foundSound = defaults.object(forKey: ShutterSound.key)
        for g in groups {
            if g.silent && !shutterSoundSwitchable {
                CaptureDiagnostics.mark("shutter delay test: group \(g.name) skipped: iOS requires the shutter sound on this phone")
                continue
            }
            defaults.set(!g.silent, forKey: ShutterSound.key)
            setFastShutter(g.fast)
            if isManualExposure || isExposureLocked { setAutoExposure() }
            switch g.exposure {
            case "manual":
                await pause(1)
                setManualExposure(duration: exposureDuration, iso: iso)
            case "locked":
                await pause(1)
                handle(.toggleExposureLock)
            default:
                break
            }
            await pause(1.5)
            CaptureDiagnostics.mark(String(format: "shutter delay test: group %@ begin (fast shutter %@, exposure %@, 1/%.0f s, ISO %.0f, shutter sound %@)",
                                           g.name, g.fast ? "on" : "off", exposureKindForTiming, 1 / max(exposureDuration, 1e-6), iso,
                                           g.silent ? "off" : "on"))
            let shotsBefore = shotsTaken
            for i in 1...presses {
                let ready = await idle()
                check(ready, "group \(g.name) press \(i): camera idle before the press")
                await pause(2.5)
                let before = shotsTaken
                handle(.shutter(delay: 0))
                // The shot counts once its capture has ended; then its save (the first run checked "idle" before the
                // shot had begun, so each group's last photo fell after its "end" line).
                let pressed = Date()
                while shotsTaken == before, Date().timeIntervalSince(pressed) < 10 { await pause(0.05) }
                _ = await idle()
            }
            await pause(0.5)
            check(shotsTaken - shotsBefore == presses, "group \(g.name): \(shotsTaken - shotsBefore) of \(presses) photos taken")
            CaptureDiagnostics.mark("shutter delay test: group \(g.name) end")
        }

        // Put back as found (the shutter sound switch too: absent stays absent).
        if let foundSound { defaults.set(foundSound, forKey: ShutterSound.key) } else { defaults.removeObject(forKey: ShutterSound.key) }
        applySavedSettings(found, resetOthers: true)
        if rawEnabled != foundRaw { setRaw(foundRaw) }
        await pause(1.5)
        let back = currentSettings()
        check(back.captureMode == found.captureMode && back.fastShutter == found.fastShutter
              && back.manualDuration.map { d in found.manualDuration.map { abs($0 - d) <= d * 0.05 } ?? false } ?? (found.manualDuration == nil)
              && back.exposureLocked == found.exposureLocked && rawEnabled == foundRaw
              && (defaults.object(forKey: ShutterSound.key) as? Bool) == (foundSound as? Bool),
              "put back: \(back.summary), RAW \(rawEnabled ? "on" : "off"), shutter sound \(defaults.object(forKey: ShutterSound.key).map { "\($0)" } ?? "default (on)")")
        CaptureDiagnostics.mark("shutter delay test: end")
    }
}
