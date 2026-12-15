//
// File: DigiScope/FastShootTest.swift
// Description: Device test for build 4 fast shooting, run on the camera phone after the start-up
//              restore. -diagFastShootTest sweep: every burst size and keep limit, Fast shutter, each
//              shutter limit (read back from the camera), the "Action" configuration (added once,
//              never over a user's), then everything put back as found. -diagFastShootTest count
//              also takes photos: one burst 5 keep 2 and 4 fast Single presses as fast as allowed,
//              counting pictures taken against presses (6 photos reach Photos: 2 kept from the burst, 4 singles). Every check logs
//              "fastshoot test: PASS|FAIL <what>"; Tools/DeviceTests/check-fastshoot-logs.py reads them.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): "Action" checked as offered
//               when Setups has none (never offered on a test launch now)
//

import Foundation

extension CameraModel {
    /// "sweep", "count" or nil (diagnostics only).
    static var fastShootTestPhase: String? {
        CaptureDiagnostics.isEnabled ? UserDefaults.standard.string(forKey: "diagFastShootTest") : nil
    }

    func fastShootTestAfterRestore() {
        guard let phase = Self.fastShootTestPhase else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await self.fastShootTest(count: phase == "count")
        }
    }

    @MainActor
    private func fastShootTest(count: Bool) async {
        func check(_ ok: Bool, _ what: String) {
            CaptureDiagnostics.mark("fastshoot test: \(ok ? "PASS" : "FAIL") \(what)")
        }
        func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }

        let found = currentSettings()
        let foundLimit = await readShutterLimit()
        CaptureDiagnostics.mark("fastshoot test: start (\(count ? "sweep + count" : "sweep")), found: \(found.summary), camera slowest auto shutter \(foundLimit) s")

        // Burst: in range, clamped out of range, keep all.
        let bursts: [(asked: BurstSettings, expected: BurstSettings)] = [
            (BurstSettings(shots: 5, keep: 1), BurstSettings(shots: 5, keep: 1)),
            (BurstSettings(shots: 30, keep: 10), BurstSettings(shots: 30, keep: 10)),
            (BurstSettings(shots: 15, keep: BurstSettings.keepAll), BurstSettings(shots: 15, keep: BurstSettings.keepAll)),
            (BurstSettings(shots: 2, keep: 3), BurstSettings(shots: 5, keep: 3)),
            (BurstSettings(shots: 40, keep: 12), BurstSettings(shots: 30, keep: 10)),
            (BurstSettings(shots: 6, keep: 9), BurstSettings(shots: 6, keep: 6)),
        ]
        for b in bursts {
            setBurst(b.asked)
            check(burst == b.expected, "burst asked \(b.asked.summary) -> \(burst.summary) (expected \(b.expected.summary))")
            check(snapshot.fastShooting?.burst == b.expected, "burst \(b.expected.summary) in the state sent to the remote")
        }

        for on in [true, false] {
            setFastShutter(on)
            check(fastShutter == on && snapshot.fastShooting?.fastShutter == on, "fast shutter \(on ? "on" : "off")")
        }

        for limit in ShutterLimit.choices {
            setShutterLimit(limit)
            await pause(0.5)
            let took = await readShutterLimit()
            if let limit {
                check(abs(took - limit) <= limit * 0.05, "shutter limit \(ShutterLimit.label(limit)): camera took \(took) s")
            } else {
                check(abs(took - foundLimit) <= max(foundLimit, 0.001) * 0.05 || foundLimit <= 0,
                      "shutter limit Any: camera back to its own \(took) s (found \(foundLimit) s)")
            }
        }

        // Saved settings carry the new fields; a configuration with them compares as changed.
        setBurst(BurstSettings(shots: 15, keep: 3))
        setFastShutter(true)
        setShutterLimit(ShutterLimit.action)
        let s = currentSettings()
        check(s.burstShots == 15 && s.burstKeep == 3 && s.fastShutter == true && s.shutterLimit == ShutterLimit.action,
              "settings carry burst, fast shutter, limit: \(s.summary)")
        var older = s
        older.burstShots = nil; older.burstKeep = nil; older.fastShutter = nil; older.shutterLimit = nil
        check(older.burst == .standard, "an older save without the new fields loads as \(older.burst.summary)")
        let config = currentConfiguration()
        var plain = config
        plain.camera = older
        let diff = config.differences(from: plain)
        check(diff.contains("burst") && diff.contains("fast shutter") && diff.contains("shutter limit"),
              "configuration differences name the new settings: \(diff)")
        // Regression (2026-12-11): a changed Tap setting was missing from "changed".
        var tapChanged = config
        tapChanged.camera.tapAction = config.camera.tapAction == .focusOnly ? .exposureOnly : .focusOnly
        check(tapChanged.differences(from: config) == ["tap"], "configuration differences name a changed Tap setting: \(tapChanged.differences(from: config))")

        // Action: the user's copy if Setups has one, else the ready-made one as it would be offered (it is never
        // offered on a test launch since build 5, so a device run leaves the user's setups as they are).
        let stored = setups.configuration(named: Self.actionConfigurationName)?.configuration
        let action = stored ?? Self.actionConfiguration(from: currentConfiguration())
        let camera = action.camera
        check(camera.captureMode == .burst && camera.burst == BurstSettings(shots: 15, keep: 3)
              && camera.fastShutter == true && camera.shutterLimit == ShutterLimit.action
              && camera.lockedLensPosition == nil && camera.manualDuration == nil && camera.tapAction == .focusOnly,
              "\"Action\" configuration (\(stored != nil ? "in Setups" : "as offered; not offered on a test launch")): \(camera.summary)")
        check(action.timer == 0, "\"Action\" carries timer off (timer \(action.timer.map(CameraConfiguration.timerLabel) ?? "none"))")
        await fastShootTimerCheck(check: check, pause: pause)

        handle(.setPreCapture(1.7))
        handle(.setHighSpeedBurst(true))
        let frameConfig = currentConfiguration()
        check(frameConfig.camera.preCaptureSeconds == 1.5 && frameConfig.camera.highSpeedBurst == true
              && snapshot.fastShooting?.preCaptureSeconds == 1.5 && snapshot.fastShooting?.highSpeedBurst == true,
              "frame settings saved in the configuration and reflected to the remote")
        var oldFrameConfig = frameConfig
        oldFrameConfig.camera.preCaptureSeconds = nil
        oldFrameConfig.camera.highSpeedBurst = nil
        check(Set(frameConfig.differences(from: oldFrameConfig)) == ["pre-capture", "high-speed burst"],
              "pre-capture and high-speed burst appear in the configuration change list")
        let actionPreset = Self.actionConfiguration(from: oldFrameConfig)
        check(actionPreset.camera.preCaptureSeconds == 1 && actionPreset.camera.highSpeedBurst == true,
              "new Action presets include high-speed burst and a one-second pre-capture buffer")
        handle(.setPreCapture(0))
        handle(.setHighSpeedBurst(false))

        if count { await fastShootCount(check: check, pause: pause) }

        // Put back as found.
        applySavedSettings(found, resetOthers: true)
        await pause(1)
        let back = currentSettings()
        let limitBack = await readShutterLimit()
        check(back.burst == found.burst && back.fastShutter == found.fastShutter && back.shutterLimit == found.shutterLimit
              && back.captureMode == found.captureMode && back.preCaptureSeconds == found.preCaptureSeconds
              && back.highSpeedBurst == found.highSpeedBurst,
              "put back: \(back.summary); camera slowest auto shutter \(limitBack) s")
        CaptureDiagnostics.mark("fastshoot test: end")
    }

    /// Configurations carry the timer (camera-phone side): save with 5 s, load with the timer at
    /// 2 s sets it to 5 s; "changed" names the timer when it differs; an older configuration
    /// (no timer) leaves the timer alone. The lists and the timer are put back as found.
    /// The remote side (timerLoad applied once per id) is not driven from here: it would change
    /// the real remote's timer.
    @MainActor
    private func fastShootTimerCheck(check: (Bool, String) -> Void, pause: (Double) async -> Void) async {
        let defaults = UserDefaults.standard
        let foundLib = setups
        let foundTimer = defaults.object(forKey: Self.cameraTimerKey)
        let name = "fastshoot test timer"
        let old = "fastshoot test no timer"

        handle(.setups(.saveConfigurationAsNew(name: name, timer: 5)))
        handle(.setups(.saveConfigurationAsNew(name: old)))
        check(setups.configuration(named: name)?.configuration.timer == 5, "timer: saved with the configuration (5 s)")
        check(setups.configuration(named: old)?.configuration.timer == nil, "timer: none saved when the phone sends none")

        defaults.set(2, forKey: Self.cameraTimerKey)
        handle(.setups(.loadConfiguration(name: name)))
        await pause(0.3)
        check(defaults.integer(forKey: Self.cameraTimerKey) == 5, "timer: loading sets the camera phone's timer to 5 s (now \(defaults.integer(forKey: Self.cameraTimerKey)))")
        let state = setupsState
        check(state.configurationTimer == 5 && !state.changedItems(timer: 5).contains("timer"), "timer: not changed while the phone's timer matches")
        check(state.changedItems(timer: 2).contains("timer"), "timer: \"changed\" names the timer when it differs (\(state.changedItems(timer: 2)))")

        defaults.set(2, forKey: Self.cameraTimerKey)
        await pause(3.5)   // let the first load's camera check (3.2 s) finish before the next load
        handle(.setups(.loadConfiguration(name: old)))
        await pause(0.3)
        check(defaults.integer(forKey: Self.cameraTimerKey) == 2, "timer: an older configuration leaves the timer alone (now \(defaults.integer(forKey: Self.cameraTimerKey)))")

        await pause(3.5)
        setups = foundLib
        if let foundTimer { defaults.set(foundTimer, forKey: Self.cameraTimerKey) } else { defaults.removeObject(forKey: Self.cameraTimerKey) }
        check(setups == foundLib, "timer: lists put back as found")
    }

    /// One burst 5 keep 2, then 4 fast Single presses as soon as the shutter is free.
    @MainActor
    private func fastShootCount(check: (Bool, String) -> Void, pause: (Double) async -> Void) async {
        let startShots = shotsTaken
        setCaptureMode(.burst)
        setBurst(BurstSettings(shots: 5, keep: 2))
        await pause(0.5)
        let burstStart = Date()
        shutter(delay: 0)
        while shotsTaken == startShots, Date().timeIntervalSince(burstStart) < 15 { await pause(0.05) }
        check(shotsTaken == startShots + 1, String(format: "count: burst 5 taken in %.2f s", Date().timeIntervalSince(burstStart)))

        setCaptureMode(.single)
        setFastShutter(true)
        await pause(0.5)
        let presses = 4
        let before = shotsTaken
        let started = Date()
        var pressed = 0
        while pressed < presses, Date().timeIntervalSince(started) < 20 {
            if !isBusy {
                shutter(delay: 0)
                pressed += 1
                CaptureDiagnostics.mark(String(format: "fastshoot test: press %d at %.2f s", pressed, Date().timeIntervalSince(started)))
            }
            await pause(0.02)
        }
        while shotsTaken < before + presses, Date().timeIntervalSince(started) < 25 { await pause(0.05) }
        let taken = shotsTaken - before
        check(taken == presses, String(format: "count: %d fast Single presses, %d taken in %.2f s", presses, taken, Date().timeIntervalSince(started)))

        let waitStart = Date()
        while pendingSaves > 0, Date().timeIntervalSince(waitStart) < 40 { await pause(0.1) }
        check(pendingSaves == 0, String(format: "count: save queue empty after %.1f s (expect 2 burst + %d single photos in Photos; see \"save done\" lines)",
                                        Date().timeIntervalSince(waitStart), presses))
    }
}
