//
// File: DigiScope/SettingsPersistenceTest.swift
// Description: Diagnostics-only device test that the camera phone's settings come back after a
//              relaunch or app update. Run in steps, one launch each:
//                -diagCapture YES -diagSettingsTest setA   (or setB)  sets every setting
//                -diagCapture YES -diagSettingsTest check           compares what came back
//                -diagCapture YES -diagSettingsTest restore         puts the user's settings back
//              setA covers manual focus/exposure/white balance; setB the locks (tap focus,
//              exposure lock, white-balance lock). Every result is a "settings test:" mark.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): Tap setting in both sets and checked
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): recordLocationInPhotos backed up and restored
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): keys the run created removed
//               after the restore (UITestSupport.removeKeysNotFound)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): in Scope the focus expected back is the ScopeFocusRule's (infinity unless the
//               selected configuration chose it), not the lens set before the relaunch
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/noscopequality): No scope's own last settings, picture adjustments and selected configurations backed
//               up and put back too; the picture put back is the current mode's
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb, J16/J17): the mode ("scopeMode") and peaking backed up and put back too
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 regression fixes): the stored video settings backed up and put back exactly (absence kept)
//

import Foundation

/// The operator found the armed trigger was not kept, after being told settings were kept
/// (2026-12-10). This test checks every setting on the phone instead of assuming.
extension CameraModel {
    private static let backupKey = "diagSettingsBackup"
    private static let expectedKey = "diagSettingsExpected"
    private static let includesFrameBurst = "includesFrameBurst"
    private static let frameBurstKeys = [FrameBurstSettings.preCaptureKey, FrameBurstSettings.highSpeedKey]
    /// Everything the camera phone saves (screen options are saved by the views).
    private static let savedKeys = ["cameraSettings", "pictureSettings", "repeatSettings",
                                    // Each mode its own (ScopeModeSettings, 2026-12-30).
                                    "cameraSettings.noScope", "pictureSettings.noScope",
                                    "scopeMode.selected.scope", "scopeMode.selected.noScope",
                                    // The mode itself and peaking (macro.sh switches mode; Macro turns peaking on).
                                    "scopeMode", "focusPeaking", "scopeMode.raw.scope", "scopeMode.raw.noScope",
                                    "stabilizeVideo", "viewEnhanced", "nightMode", "cameraScreenDark", "recordSetupInPhotos",
                                    // "Record location and direction" (CaptureGeo): backed up and put back like the rest.
                                    "recordLocationInPhotos",
                                    // Saved framings and configurations (setups device test).
                                    "setupLibrary"]
    /// The video settings exactly as found (build 13 regression 2026-12-31: putting back "Stabilize video" through its
    /// setter wrote stabilization Standard into a stored videoSettings that had no such key, the mode default). Put back
    /// only from backups that recorded them (an older backup's missing key must not delete the user's settings).
    private static let includesVideoSettings = "includesVideoSettings"
    private static let videoSettingsKeys = [VideoSettings.key]

    private struct Expected: Codable {
        var camera: SavedCameraSettings
        var picture: PictureSettings
        var repeatSettings: RepeatSettings
        var stabilize: Bool
        var viewEnhanced: Bool
        var nightMode: Bool
        var screenDark: Bool
    }

    private static var phase: String? {
        guard CaptureDiagnostics.isEnabled else { return nil }
        return UserDefaults.standard.string(forKey: "diagSettingsTest")
    }

    /// A settings test is running (the motion trigger must not take photos).
    static var settingsTestRunning: Bool { phase != nil }

    /// Main, before the saved settings are restored: the restore step puts the user's back.
    func settingsTestBeforeRestore() {
        guard Self.phase == "restore" else { return }
        let defaults = UserDefaults.standard
        guard let backup = defaults.dictionary(forKey: Self.backupKey) else {
            CaptureDiagnostics.mark("settings test: restore – no backup found, nothing changed")
            return
        }
        // Values loaded at startup were the test's; bring them in line with the restored ones.
        if let data = backup[ScopeModeSettings.pictureKey(scopeMode)] as? Data,
           let p = try? JSONDecoder().decode(PictureSettings.self, from: data) { setPicture(p) } else { setPicture(PictureSettings()) }
        let restoredRepeat = (backup["repeatSettings"] as? Data).flatMap {
            try? JSONDecoder().decode(RepeatSettings.self, from: $0)
        }
        repeatSettings = (restoredRepeat ?? RepeatSettings()).clamped
        setStabilizeVideo(backup["stabilizeVideo"] as? Bool ?? true)
        setViewEnhanced(backup["viewEnhanced"] as? Bool ?? true)
        setNightMode(backup["nightMode"] as? Bool ?? false)
        setScreenDark(backup["cameraScreenDark"] as? Bool ?? false)
        // Setters above can persist effective defaults. Apply the snapshot last to preserve absence.
        // Older backups have no record of the fast-capture settings.
        let keys = Self.savedKeys + (backup[Self.includesFrameBurst] as? Bool == true ? Self.frameBurstKeys : [])
            + (backup[Self.includesVideoSettings] as? Bool == true ? Self.videoSettingsKeys : [])
        for key in keys {
            if let value = backup[key] { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        defaults.removeObject(forKey: Self.backupKey)
        defaults.removeObject(forKey: Self.expectedKey)
        // The in-memory video settings follow the key just put back (or its absence: the mode defaults).
        reloadVideoSettings(reason: "settings test restore")
        refreshFrameSettings()
        setups = SetupLibrary.load()
        // In memory only: an unset key stays unset (on by default).
        recordSetupInPhotos = defaults.object(forKey: SetupRecord.settingKey) as? Bool ?? true
        recordLocation = defaults.object(forKey: CaptureGeo.settingKey) as? Bool ?? false
        captureGeo.setEnabled(recordLocation, ask: false)
        CaptureDiagnostics.mark("settings test: restore – setups: \(setups.configurations.count) configurations, \(setups.framings.count) framings")
        // Keys the run created that the found state did not have (viewBoost, …), after the setters above.
        UITestSupport.removeKeysNotFound(when: "after the settings restore")
        CaptureDiagnostics.mark("settings test: restore – the user's settings are back")
    }

    /// Main, after the saved settings were restored.
    func settingsTestAfterRestore() {
        guard let phase = Self.phase else { return }
        switch phase {
        case "setA", "setB":
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.settingsTestSet(variantB: phase == "setB") }
        case "backup":
            // Before other device tests that change settings (capture mode, RAW): "restore" puts
            // the user's settings back afterwards.
            settingsTestBackup()
        case "check":
            // What the camera itself is set to over the first seconds: the app's copy said
            // manual exposure while the camera had lost it (2026-12-10).
            for t in [0.1, 0.5, 1.0, 2.0, 3.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                    self.deviceReadback { text, _ in CaptureDiagnostics.mark("settings test: +\(t) s \(text)") }
                }
            }
            // The exposure lock is put back 1.5 s after start; give it time.
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.settingsTestCheck() }
        default:
            break
        }
    }

    /// Backs up the user's settings once (a backup already there is the user's, kept).
    private func settingsTestBackup() {
        let defaults = UserDefaults.standard
        guard defaults.dictionary(forKey: Self.backupKey) == nil else {
            CaptureDiagnostics.mark("settings test: backup already there, kept")
            return
        }
        guard let domain = Bundle.main.bundleIdentifier else { return }
        let saved: [String: Any]
        if let encoded = defaults.string(forKey: "diagSettingsFoundState") {
            guard let data = Data(base64Encoded: encoded),
                  let found = try? PropertyListSerialization.propertyList(from: data, format: nil),
                  let preferences = found as? [String: Any] else {
                CaptureDiagnostics.mark("settings test: FAIL – could not read the pre-install settings snapshot", level: .error)
                return
            }
            saved = preferences
        } else {
            saved = defaults.persistentDomain(forName: domain) ?? [:]
        }
        var backup: [String: Any] = [Self.includesFrameBurst: true, Self.includesVideoSettings: true]
        for key in Self.savedKeys + Self.frameBurstKeys + Self.videoSettingsKeys {
            if let value = saved[key] { backup[key] = value }
        }
        defaults.set(backup, forKey: Self.backupKey)
        CaptureDiagnostics.mark("settings test: backed up the user's settings (\(backup.keys.sorted().joined(separator: ", ")))")
    }

    private func settingsTestSet(variantB: Bool) {
        settingsTestBackup()
        let defaults = UserDefaults.standard
        // Everything through handle(), the path the buttons and the remote use.
        if variantB {
            handle(.autoExposure)                // set A leaves manual exposure on
            handle(.setZoom(1.7))
            handle(.focusAndLockCentre)          // tap-style autofocus, then locked?
            handle(.setTapAction(.exposureOnly)) // Tap setting kept over relaunch and update
            handle(.setExposureBias(-0.3))
            handle(.lockWhiteBalance)
            handle(.setCaptureMode(.stack))
            handle(.setMotionTrigger(.low))
            handle(.setArmed(false))
            handle(.setRaw(false))
            handle(.setStabilizeVideo(true))
            handle(.setPicture(PictureSettings(haze: .off, detail: 7, contrast: -2, shadows: 0, highlights: 2)))
            var r = repeatSettings; r.enabled = false; r.interval = 60; r.limitTime = true; r.minutes = 20
            handle(.setRepeat(r))
            handle(.setPreviewEnhanced(true))
            handle(.setNightMode(false))
            handle(.setScreenDark(false))
            // Exposure lock once auto exposure has settled after the bias change.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if !self.isExposureLocked { self.handle(.toggleExposureLock) }
            }
        } else {
            handle(.setZoom(2.5))
            handle(.setLensPosition(0.8))
            handle(.setTapAction(.focusOnly))
            handle(.setManualExposure(duration: 1.0 / 250, iso: 200))
            handle(.setExposureBias(0.7))
            handle(.setWhiteBalance(temperature: 6200, tint: 5))
            handle(.setCaptureMode(.burst))
            handle(.setMotionTrigger(.medium))
            handle(.setArmed(true))
            handle(.setRaw(true))
            handle(.setStabilizeVideo(false))
            handle(.setPicture(PictureSettings(haze: .low, detail: 3, contrast: 2, shadows: 1, highlights: 4)))
            var r = repeatSettings; r.enabled = true; r.interval = 30; r.count = 12; r.batteryStop = 35
            handle(.setRepeat(r))
            handle(.setPreviewEnhanced(false))
            handle(.setNightMode(true))
            handle(.setScreenDark(true))
        }
        // Read back what the phone now reports, once the camera has applied it all. Set B's AF centre
        // can take longer (asked with a zoom and exposure change it hung until the 6 s re-ask, and
        // locked at 9 s: device suite 2026-12-11 23:34): wait for it to settle (≤ 14 s) before
        // taking what is expected, or a lock after the snapshot fails every later check.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if variantB {
                let start = Date()
                while !self.isFocusLocked, Date().timeIntervalSince(start) < 9 {
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
                CaptureDiagnostics.mark(String(format: "settings test: set B – focus %@ %.1f s after the 5 s wait",
                                               self.isFocusLocked ? "locked" : "still not locked", Date().timeIntervalSince(start)))
            }
            let expected = Expected(camera: self.currentSettings(), picture: self.picture,
                                    repeatSettings: self.repeatSettings, stabilize: self.stabilizeVideo,
                                    viewEnhanced: self.viewEnhanced, nightMode: self.nightMode,
                                    screenDark: self.screenDark)
            if let data = try? JSONEncoder().encode(expected) { defaults.set(data, forKey: Self.expectedKey) }
            CaptureDiagnostics.mark("settings test: set \(variantB ? "B" : "A") – phone reports: \(expected.camera.summary)")
            self.deviceReadback { text, _ in CaptureDiagnostics.mark("settings test: set \(variantB ? "B" : "A") – \(text)") }
            if variantB && expected.camera.lockedLensPosition == nil {
                CaptureDiagnostics.mark("settings test: FAIL set B – focus after AF centre is not reported as locked, so it cannot be kept")
            }
            if variantB && expected.camera.exposureLocked != true {
                CaptureDiagnostics.mark("settings test: FAIL set B – exposure lock did not take")
            }
        }
    }

    private func settingsTestCheck() {
        guard let data = UserDefaults.standard.data(forKey: Self.expectedKey),
              let e = try? JSONDecoder().decode(Expected.self, from: data) else {
            CaptureDiagnostics.mark("settings test: check – nothing to compare (run setA or setB first)")
            return
        }
        let now = currentSettings()
        // Scope (2026-12-30): a relaunch puts the focus at infinity unless the selected configuration chose it.
        let eLens = scopeFocusExpectedAtStart(e.camera.lockedLensPosition)
        if eLens != e.camera.lockedLensPosition {
            CaptureDiagnostics.mark("settings test: Scope – focus expected back at \(eLens.map { ScopeFocusLog.lens($0) } ?? "auto") (ScopeFocusRule), not the lens set before the relaunch")
        }
        var results: [(String, Bool, String)] = []
        func near<T: BinaryFloatingPoint>(_ a: T?, _ b: T?, _ tolerance: T) -> Bool {
            switch (a, b) {
            case (nil, nil): return true
            case let (x?, y?): return abs(x - y) <= tolerance
            default: return false
            }
        }
        func add(_ name: String, _ ok: Bool, _ detail: String) { results.append((name, ok, detail)) }
        add("zoom", near(now.zoom, e.camera.zoom, 0.02), "\(now.zoom) vs \(e.camera.zoom)")
        add("focus", near(now.lockedLensPosition, eLens, 0.5 / 255),
            "\(now.lockedLensPosition.map { "\($0)" } ?? "auto") vs \(eLens.map { "\($0)" } ?? "auto")")
        add("manual shutter", near(now.manualDuration, e.camera.manualDuration, (e.camera.manualDuration ?? 0) * 0.03),
            "\(now.manualDuration.map { "\($0)" } ?? "auto") vs \(e.camera.manualDuration.map { "\($0)" } ?? "auto")")
        add("manual ISO", near(now.manualISO, e.camera.manualISO, 2),
            "\(now.manualISO.map { "\($0)" } ?? "auto") vs \(e.camera.manualISO.map { "\($0)" } ?? "auto")")
        add("exposure lock", now.exposureLocked == e.camera.exposureLocked,
            "\(now.exposureLocked == true) vs \(e.camera.exposureLocked == true)")
        add("EV", near(now.exposureBias, e.camera.exposureBias, 0.05), "\(now.exposureBias) vs \(e.camera.exposureBias)")
        add("white balance mode", now.whiteBalance == e.camera.whiteBalance,
            "\(now.whiteBalance.rawValue) vs \(e.camera.whiteBalance.rawValue)")
        if e.camera.whiteBalance != .auto {
            add("white balance K/tint", near(now.temperature, e.camera.temperature, 100) && near(now.tint, e.camera.tint, 3),
                "\(Int(now.temperature))/\(Int(now.tint)) vs \(Int(e.camera.temperature))/\(Int(e.camera.tint))")
        }
        if e.camera.whiteBalance == .locked {
            let a = now.lockedGains ?? [], b = e.camera.lockedGains ?? []
            let same = a.count == 3 && b.count == 3 && zip(a, b).allSatisfy { abs($0 - $1) < 0.01 }
            add("white balance lock exact", same, "\(a) vs \(b)")
        }
        add("RAW", now.raw == e.camera.raw, "\(now.raw) vs \(e.camera.raw)")
        add("mode", now.captureMode == e.camera.captureMode, "\(now.captureMode.rawValue) vs \(e.camera.captureMode.rawValue)")
        add("trigger", now.motionTrigger == e.camera.motionTrigger, "\(now.motionTrigger.rawValue) vs \(e.camera.motionTrigger.rawValue)")
        add("armed", now.armed == e.camera.armed, "\(now.armed == true) vs \(e.camera.armed == true)")
        add("tap setting", now.tapAction == e.camera.tapAction,
            "\(now.tapAction?.rawValue ?? "Focus + exposure") vs \(e.camera.tapAction?.rawValue ?? "Focus + exposure")")
        add("picture adjustments", picture == e.picture, "\(picture) vs \(e.picture)")
        add("Repeat settings", repeatSettings == e.repeatSettings, "\(repeatSettings) vs \(e.repeatSettings)")
        add("stabilize video", stabilizeVideo == e.stabilize, "\(stabilizeVideo) vs \(e.stabilize)")
        add("Enhanced/Original", viewEnhanced == e.viewEnhanced, "\(viewEnhanced) vs \(e.viewEnhanced)")
        add("night mode", nightMode == e.nightMode, "\(nightMode) vs \(e.nightMode)")
        add("camera screen off", screenDark == e.screenDark, "\(screenDark) vs \(e.screenDark)")
        // The app's copy can be right while the camera itself is set otherwise (it was, until
        // settings were restored after capture preparation), so check the camera too.
        deviceReadback { text, d in
            CaptureDiagnostics.mark("settings test: \(text)")
            if let d {
                let c = e.camera
                add("camera: zoom", abs(d.zoom - c.zoom) < 0.02, "\(d.zoom) vs \(c.zoom)")
                if let lens = eLens {
                    // The same lens position exactly (positions are 1/255 apart): 0.02 hid a creep of one
                    // position per launch (2026-12-11 23:34–23:35).
                    add("camera: focus locked", d.focusLocked && abs(d.lens - lens) < 0.5 / 255, "\(d.focusLocked) \(d.lens) vs \(lens)")
                }
                if let dur = c.manualDuration, let iso = c.manualISO {
                    add("camera: manual exposure", d.exposure == "manual" && abs(d.duration - dur) <= dur * 0.03 && abs(d.iso - iso) <= 2,
                        "\(d.exposure) \(d.duration) s ISO \(d.iso) vs \(dur) s ISO \(iso)")
                } else if c.exposureLocked == true {
                    add("camera: exposure locked", d.exposure == "locked", "\(d.exposure) vs locked")
                }
                add("camera: EV", abs(d.bias - c.exposureBias) < 0.05, "\(d.bias) vs \(c.exposureBias)")
                if c.whiteBalance != .auto {
                    add("camera: white balance", d.whiteBalance == "locked" && abs(d.temperature - c.temperature) < 60,
                        "\(d.whiteBalance) \(Int(d.temperature)) K vs \(Int(c.temperature)) K")
                }
            } else {
                add("camera readback", false, "no camera")
            }
            for (name, ok, detail) in results {
                CaptureDiagnostics.mark("settings test: \(ok ? "PASS" : "FAIL") \(name) (now \(detail) expected)")
            }
            let failed = results.filter { !$0.1 }.count
            CaptureDiagnostics.mark("settings test: check done – \(results.count - failed) of \(results.count) passed")
            self.settingsTestTapKeepsManualFocus()
        }
    }

    /// A tap on the picture must not undo manual focus (operator, 2026-12-10).
    private func settingsTestTapKeepsManualFocus() {
        guard isManualFocus else {
            CaptureDiagnostics.mark("settings test: tap test skipped – focus is not manual")
            return
        }
        deviceReadback { _, before in
            guard let before else { return }
            // Same path as a tap on the remote's picture.
            self.handle(.focusAt(x: 0.3, y: 0.3))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.deviceReadback { text, after in
                    guard let after else { return }
                    let kept = after.focusLocked && abs(after.lens - before.lens) < 0.01
                    CaptureDiagnostics.mark("settings test: \(kept ? "PASS" : "FAIL") tap keeps manual focus (lens \(before.lens) -> \(after.lens), \(text))")
                }
            }
        }
    }
}
