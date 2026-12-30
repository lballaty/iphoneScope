//
// File: DigiScope/MountingSelfTest.swift
// Description: Mounting mode's device self-test (diagnostics launches only: -diagCapture YES -diagMountingTest YES; run by
//              Tools/DeviceTests/mounting.sh, judged by check-mounting-logs.py). On the camera phone, once the camera runs:
//                1. sets test settings (zoom 2×, focus locked at lens 0.40, manual 1/250 s ISO 200) and turns mounting on;
//                2. reads the camera back: zoom 1×, lens at the infinity end;
//                3. tries every capture path: on-screen shutter, side button, remote shutter, timer, Steady, video, Repeat,
//                   Siri/Shortcuts (the real intent action and a command), motion trigger, Burst, Stack, Lucky, long stack,
//                   dark frames; each must add one "capture BLOCKED" line (counted) and start no capture;
//                4. sends commands that would change the camera (zoom, focus, exposure, mode): each refused;
//                5. turns mounting off and checks the test settings came back;
//                6. puts the phone's own saved settings back as they were before the test.
//              Every step: "mounting test: <step> PASS|FAIL – …"; last line "mounting test: DONE, N passed, M failed".
//              Photos: none may be taken (CaptureDiagnostics.capturesStarted and shotsTaken unchanged).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
// Created: 2026-12-26
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/noscopequality): the phone's own settings put back under the current mode's key (ScopeModeSettings)
//

import Foundation

extension CameraModel {
    static var mountingTestRequested: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagMountingTest")
    }

    /// Once per launch, after the saved settings are back (restoreSettings).
    func mountingSelfTestIfRequested() {
        guard Self.mountingTestRequested, !mountingTestStarted else { return }
        mountingTestStarted = true
        CaptureDiagnostics.mark("mounting test: starts in 4 s")
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await self.runMountingSelfTest()
        }
    }

    @MainActor
    private func runMountingSelfTest() async {
        var passed = 0, failed = 0
        func step(_ name: String, _ ok: Bool, _ detail: String) {
            if ok { passed += 1 } else { failed += 1 }
            CaptureDiagnostics.mark("mounting test: \(name) \(ok ? "PASS" : "FAIL") – \(detail)", level: ok ? .info : .error)
        }
        func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }

        let original = savedSettings ?? currentSettings()
        let originalMode = captureMode
        let capturesBefore = CaptureDiagnostics.capturesStarted, shotsBefore = shotsTaken
        CaptureDiagnostics.mark("mounting test: the phone's own settings before the test: \(original.summary)")

        // 1. Test settings, then mounting on (as the Mounting button does).
        handle(.setZoom(2), from: "test")
        handle(.setManualExposure(duration: 1.0 / 250, iso: 200), from: "test")
        handle(.setLensPosition(0.40), from: "test")
        await wait(2.5)
        let testSettings = Self.mountingSettings(of: currentSettings())
        CaptureDiagnostics.mark("mounting test: test settings \(testSettings.summary)")
        handle(.setMounting(true), from: "test")
        step("on", mounting.isOn && mounting.saved == testSettings,
             "mounting \(mounting.isOn ? "on" : "off"), saved \(mounting.saved?.summary ?? "nothing")")
        step("state sent to the remote", snapshot.mounting == true && snapshot.mountingSupported == true, "snapshot.mounting \(String(describing: snapshot.mounting))")

        // 2. The camera as mounting mode set it.
        await wait(2.5)
        let back: (String, DeviceState?) = await withCheckedContinuation { c in deviceReadback { text, state in c.resume(returning: (text, state)) } }
        if let d = back.1 {
            step("camera set", abs(d.zoom - 1) < 0.01 && d.focusLocked && d.lens >= 1 - MountingSettings.lensTolerance && d.exposure.lowercased().contains("auto"),
                 "zoom \(String(format: "%.2f", d.zoom))×, lens \(String(format: "%.3f", d.lens)) \(d.focusLocked ? "locked" : "not locked"), exposure \(d.exposure)")
        } else {
            step("camera set", false, "no camera readback (\(back.0))")
        }

        // 3. Every capture path: one blocked line each, nothing started.
        func path(_ name: String, _ body: () async -> Void) async {
            let blocked = mountingBlockedCount, captures = CaptureDiagnostics.capturesStarted
            await body()
            await wait(0.6)
            let added = mountingBlockedCount - blocked, started = CaptureDiagnostics.capturesStarted - captures
            step("blocked \(name)", added >= 1 && started == 0 && !isRecording && !isRepeating && countdown == nil,
                 "\(added) blocked, \(started) captures started\(isRecording ? ", RECORDING" : "")\(isRepeating ? ", REPEATING" : "")")
        }
        await path("on-screen shutter") { handle(.shutter(delay: 0)) }
        await path("side button") { _ = sideButtonEvent(phase: "ended (test)", ended: true, timerSeconds: 0) }
        await path("remote shutter") { handle(.shutter(delay: 0), from: "remote") }
        await path("timer shutter") { handle(.shutter(delay: 2)) }
        await path("Steady shutter") { handle(.shutter(delay: Self.steadyDelay)) }
        await path("video") { handle(.record(start: true, delay: 0)) }
        await path("Repeat") { handle(.repeatRun(start: true, delay: 0)) }
        await path("Siri/Shortcuts command") { handle(.shutter(delay: 0), from: AssistantText.source) }
        await path("motion trigger") { fireMotionTriggerForMountingTest() }
        for mode in [CaptureMode.burst, .stack, .lucky, .video] {
            setCaptureMode(mode)
            await path("\(mode.rawValue) shutter") { handle(snapshot.shutterCommand(delay: 0)) }
        }
        setCaptureMode(originalMode)
        await path("Lucky run") { await runLucky() }
        await path("long stack") { await runLongStack() }
        await path("dark frames") { await takeDarkFrames() }
        // The real Siri/Shortcuts action: refused with an answer (logged on this phone as a blocked capture).
        do {
            let answer = try await AssistantActions.takePhoto(.now, confirm: { _ in })
            step("blocked Siri/Shortcuts take photo", false, "answered “\(answer)”")
        } catch {
            step("blocked Siri/Shortcuts take photo", "\(error)".contains("mounting mode"), "answered “\(error)”")
        }
        step("no photo taken", CaptureDiagnostics.capturesStarted == capturesBefore && shotsTaken == shotsBefore,
             "captures started \(CaptureDiagnostics.capturesStarted - capturesBefore), shots \(shotsTaken - shotsBefore)")

        // 4. Commands that would change the camera: refused, camera unchanged.
        for command: RemoteCommand in [.setZoom(3), .setLensPosition(0.2), .focusAt(x: 0.3, y: 0.3), .unlock, .setExposureBias(1),
                                       .setManualExposure(duration: 0.01, iso: 800), .setCaptureMode(.burst), .fitZoomToEyepiece] {
            handle(command, from: "remote")
        }
        await wait(1.5)
        let during = Self.mountingSettings(of: currentSettings())
        step("camera changes refused", MountingSettings.differences(saved: .mounted, now: during).isEmpty && captureMode == originalMode,
             "now \(during.summary), mode \(captureMode.rawValue)")

        // 5. Off: the test settings come back.
        handle(.setMounting(false), from: "test")
        await wait(4)
        let restored = Self.mountingSettings(of: currentSettings())
        let diffs = MountingSettings.differences(saved: testSettings, now: restored)
        step("settings restored", !mounting.isOn && diffs.isEmpty, diffs.isEmpty ? restored.summary : diffs.joined(separator: "; "))
        let blocked = mountingBlockedCount
        handle(.setFastShutter(fastShutter), from: "test")
        step("off: commands carried out again", mountingBlockedCount == blocked, "\(mountingBlockedCount - blocked) blocked")

        // 6. The phone's own settings as before the test (the device suite also puts the found state back).
        applySavedSettings(original, resetOthers: true)
        original.save(scopeMode)
        savedSettings = original
        holdSettingsSave()
        CaptureDiagnostics.mark("mounting test: the phone's own settings put back: \(original.summary)")
        CaptureDiagnostics.mark("mounting test: DONE, \(passed) passed, \(failed) failed", level: failed == 0 ? .info : .error)
    }
}
