//
// File: DigiScope/SetupsDeviceTest.swift
// Description: Diagnostics-only device test of saved framings and configurations. One launch each:
//                camera phone: -diagCapture YES -diagSetupsTest run     save/load/rename/delete/
//                              framing scenario, every load read back from the camera itself
//                camera phone: -diagCapture YES -diagSetupsTest check   the lists came back after
//                              a relaunch or an app update
//                remote phone: -diagCapture YES -diagSetupsTest remote  the same actions sent from
//                              the remote, checked in the state that comes back
//                either (Simulator, layout checks): -diagSetupsTest sample  fills sample lists
//              Run "-diagSettingsTest backup" on the camera phone first and "-diagSettingsTest
//              restore" afterwards: the backup includes the user's lists; "run" refuses without it.
//              Every result is a "setups test:" mark with PASS or FAIL.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-setups)
// Created: 2026-12-10
//

import Foundation

enum SetupsTest {
    static var phase: String? {
        guard CaptureDiagnostics.isEnabled else { return nil }
        return UserDefaults.standard.string(forKey: "diagSetupsTest")
    }
    static let expectedKey = "diagSetupsExpected"

    static func result(_ ok: Bool, _ text: String) {
        CaptureDiagnostics.mark("setups test: \(ok ? "PASS" : "FAIL") \(text)")
    }

    static func wait(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    static let sampleFields = ["Swarovski ATX 95", "25-60x W", "40x", "Phone adapter PA-i13", "Long notes to check that a long value is cut short neatly"]
}

extension CameraModel {
    /// Main, after the saved settings were restored (or at start in the Simulator).
    func setupsTestAfterRestore() {
        switch SetupsTest.phase {
        case "run":
            Task { @MainActor in
                await SetupsTest.wait(3)
                await self.setupsTestRun()
            }
        case "check":
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.setupsTestCheck() }
        case "sample":
            setupsTestSample()
        default:
            break
        }
    }

    /// Diagnostics: sample lists for layout checks (also used by the remote's sample camera).
    func setupsTestSample() {
        let config = currentConfiguration()
        var lib = SetupLibrary()
        lib.configurations = [
            NamedConfiguration(name: "Birds, bright day", configuration: config),
            NamedConfiguration(name: "Moon 1/500 ISO 50 manual focus at infinity", configuration: config),
            NamedConfiguration(name: "Dusk", configuration: config),
        ]
        lib.framings = [
            Framing(name: "ATX 95 + 25-60x, iPhone adapter with a long name", fields: SetupsTest.sampleFields, configuration: "Birds, bright day"),
            Framing(name: "Moon", fields: ["Refractor 80", "", "", "", ""], configuration: "Moon 1/500 ISO 50 manual focus at infinity"),
            Framing(name: "Old setup", fields: ["", "", "", "", ""], configuration: "Deleted one"),
        ]
        lib.selectedFraming = lib.framings[0].name
        lib.selectedConfiguration = "Birds, bright day"
        setups = lib
        setupsNotice = "Configuration “Deleted one” not found – nothing loaded"
        CaptureDiagnostics.mark("setups test: sample lists filled (layout check)")
    }

    @MainActor
    private func setupsTestRun() async {
        let r = SetupsTest.result
        guard UserDefaults.standard.dictionary(forKey: "diagSettingsBackup") != nil else {
            CaptureDiagnostics.mark("setups test: FAIL not run – no backup of the user's settings and lists (run -diagSettingsTest backup first)")
            return
        }
        CaptureDiagnostics.mark("setups test: start (the user's lists are in the settings backup)")
        setups = SetupLibrary()

        // Configuration A: manual everything.
        handle(.setZoom(2.5))
        handle(.setLensPosition(0.8))
        handle(.setManualExposure(duration: 1.0 / 250, iso: 200))
        handle(.setExposureBias(0.7))
        handle(.setWhiteBalance(temperature: 6200, tint: 5))
        handle(.setCaptureMode(.burst))
        handle(.setMotionTrigger(.medium))
        handle(.setRaw(true))
        handle(.setStabilizeVideo(false))
        handle(.setPicture(PictureSettings(haze: .low, detail: 3, contrast: 2, shadows: 1, highlights: 4)))
        var ra = repeatSettings; ra.enabled = true; ra.interval = 30; ra.count = 12
        handle(.setRepeat(ra))
        handle(.setPreviewEnhanced(false))
        await SetupsTest.wait(3)
        handle(.setups(.saveConfigurationAsNew(name: "Test A")))
        let storedA = setups.configuration(named: "Test A")
        r(storedA != nil, "save A: \(storedA?.configuration.summary ?? "missing")")
        r(setups.selectedConfiguration == "Test A", "first configuration saved becomes the selection (\(setups.selectedConfiguration ?? "none"))")

        // Configuration B: the automatic modes with locks.
        handle(.unlock)
        handle(.autoExposure)
        handle(.setZoom(1.5))
        handle(.setExposureBias(-0.3))
        handle(.lockWhiteBalance)
        handle(.setCaptureMode(.single))
        handle(.setMotionTrigger(.low))
        handle(.setRaw(false))
        handle(.setStabilizeVideo(true))
        handle(.setPicture(PictureSettings(haze: .off, detail: 7, contrast: -2, shadows: 0, highlights: 2)))
        var rb = repeatSettings; rb.enabled = false; rb.interval = 60
        handle(.setRepeat(rb))
        handle(.setPreviewEnhanced(true))
        await SetupsTest.wait(2)
        if !isExposureLocked { handle(.toggleExposureLock) }
        await SetupsTest.wait(2)
        handle(.setups(.saveConfigurationAsNew(name: "Test B")))
        let storedB = setups.configuration(named: "Test B")
        r(storedB != nil, "save B: \(storedB?.configuration.summary ?? "missing")")
        r(setups.selectedConfiguration == "Test A", "Save as new leaves the selection on A (\(setups.selectedConfiguration ?? "none"))")
        r(setups.configuration(named: "Test A") == storedA, "Save as new leaves configuration A unchanged")
        r(storedB?.configuration.camera.exposureLocked == true && storedB?.configuration.camera.whiteBalance == .locked,
          "B holds the exposure lock and the white-balance lock")

        // Load each and read the camera back.
        for (name, stored) in [("Test A", storedA), ("Test B", storedB)] {
            guard let stored else { continue }
            handle(.setups(.loadConfiguration(name: name)))
            await SetupsTest.wait(4)
            let failed = await withCheckedContinuation { (c: CheckedContinuation<[String], Never>) in
                checkLoadedConfiguration(named: name, expected: stored.configuration) { c.resume(returning: $0) }
            }
            r(failed.isEmpty, "load \(name): app and camera match it\(failed.isEmpty ? "" : " – \(failed.joined(separator: "; "))")")
            r(setups.selectedConfiguration == name && !setupsState.configurationChanged,
              "load \(name): selected, not marked changed (changed: \(setupsState.changedItems))")
        }

        // A change after loading marks it changed and leaves the configuration alone.
        handle(.setZoom(2.0))
        await SetupsTest.wait(1)
        r(setupsState.configurationChanged && setupsState.changedItems.contains("zoom"),
          "zoom changed after loading B: shown as changed (\(setupsState.changedItems))")
        r(setups.configuration(named: "Test B") == storedB, "changing a setting leaves configuration B unchanged")

        // A framing loads its configuration.
        handle(.setups(.saveFraming(original: nil, framing: Framing(name: "Test framing", fields: SetupsTest.sampleFields, configuration: "Test A"))))
        handle(.setups(.selectFraming(name: "Test framing")))
        await SetupsTest.wait(4)
        if let a = storedA {
            let failed = await withCheckedContinuation { (c: CheckedContinuation<[String], Never>) in
                checkLoadedConfiguration(named: "Test A", expected: a.configuration) { c.resume(returning: $0) }
            }
            r(failed.isEmpty && setups.selectedFraming == "Test framing" && setups.selectedConfiguration == "Test A",
              "selecting the framing loads Test A on the camera\(failed.isEmpty ? "" : " – \(failed.joined(separator: "; "))")")
        }

        // Rename: the framing follows.
        handle(.setups(.renameConfiguration(from: "Test A", to: "Test A2")))
        r(setups.framing(named: "Test framing")?.configuration == "Test A2" && setups.selectedConfiguration == "Test A2",
          "rename A -> A2: framing and selection follow (framing has \(setups.framing(named: "Test framing")?.configuration ?? "none"))")

        // Quick choice (QuickSettings.swift, 2026-12-19): the last loaded leads; a pin goes first and lasts; a rename
        // follows in both lists.
        let quick1 = setupsState.quick ?? []
        r(quick1.first == "Test A2" && quick1.contains("Test B"), "quick choice: the most recently loaded first, renamed name followed (\(quick1))")
        handle(.setups(.pinConfiguration(name: "Test B", pinned: true)))
        let quick2 = setupsState.quick ?? []
        r(quick2.first == "Test B" && setupsState.pinned == ["Test B"], "quick choice: pinned B leads (\(quick2), pinned \(setupsState.pinned ?? []))")
        handle(.setups(.pinConfiguration(name: "No such", pinned: true)))
        r(setupsState.pinned == ["Test B"] && (setupsNotice ?? "").contains("not found"), "quick choice: pinning a missing name is refused (\(setupsNotice ?? "no notice"))")

        // Overwrite (the phones ask first; here the action itself).
        handle(.setZoom(3.0))
        await SetupsTest.wait(0.6)
        handle(.setups(.overwriteConfiguration(name: "Test A2")))
        let zoomA2 = setups.configuration(named: "Test A2")?.configuration.camera.zoom ?? 0
        r(abs(zoomA2 - 3.0) < 0.02 && !setupsState.configurationChanged && setups.configuration(named: "Test B") == storedB,
          "save over A2: it has the current zoom \(zoomA2), B untouched")

        // Duplicate names are refused (case does not matter).
        handle(.setups(.saveConfigurationAsNew(name: "test b")))
        r(setups.configurations.count == 2 && (setupsNotice ?? "").contains("already exists"),
          "duplicate name refused (\(setupsNotice ?? "no notice"))")

        // Delete: the framing keeps the name and shows it missing; selecting loads nothing.
        handle(.setups(.deleteConfiguration(name: "Test A2")))
        r(setups.framing(named: "Test framing")?.configuration == "Test A2" && setups.configuration(named: "Test A2") == nil
          && setups.selectedConfiguration == nil, "delete A2: framing kept with a missing link, selection cleared")
        r(!(setups.recentConfigurations ?? []).contains("Test A2") && setupsState.quick == ["Test B"],
          "delete A2: gone from the quick choice too (\(setupsState.quick ?? []))")
        let zoomBefore = zoom
        handle(.setups(.selectFraming(name: "Test framing")))
        await SetupsTest.wait(1)
        r((setupsNotice ?? "").contains("not found") && setups.selectedConfiguration == nil && abs(zoom - zoomBefore) < 0.01,
          "framing with a missing configuration: says not found, loads nothing (\(setupsNotice ?? "no notice"))")

        // Field labels: renaming keeps every framing's values.
        handle(.setups(.setFieldLabels(["Telescope", "", "Power", "Adapter", "Notes"])))
        r(setups.fieldLabels == ["Telescope", "Eyepiece", "Power", "Adapter", "Notes"]
          && setups.framing(named: "Test framing")?.fields == SetupsTest.sampleFields,
          "field labels renamed (blank back to default), framing values kept: \(setups.fieldLabels)")

        // Kept for the relaunch / update check: B (pinned), the framing, the labels, framing selected.
        if let data = try? JSONEncoder().encode(setups) {
            UserDefaults.standard.set(data, forKey: SetupsTest.expectedKey)
        }
        CaptureDiagnostics.mark("setups test: run done – lists left for the relaunch check: \(setups.configurations.map(\.name)), \(setups.framings.map(\.name)), selected framing \(setups.selectedFraming ?? "none")")
    }

    private func setupsTestCheck() {
        guard let data = UserDefaults.standard.data(forKey: SetupsTest.expectedKey),
              let expected = try? JSONDecoder().decode(SetupLibrary.self, from: data) else {
            CaptureDiagnostics.mark("setups test: check – nothing to compare (run first)")
            return
        }
        SetupsTest.result(SetupLibrary.load() == expected && setups == expected,
                          "lists came back after relaunch/update: \(setups.configurations.map(\.name)), \(setups.framings.map(\.name)), labels \(setups.fieldLabels), selected framing \(setups.selectedFraming ?? "none")")
        SetupsTest.result(snapshot.setups?.selectedFraming == expected.selectedFraming,
                          "the selection is in the state both phones show (\(snapshot.setups?.selectedFraming ?? "none"))")
    }
}

/// Remote phone: the same actions sent over the link, checked in the camera's state.
@MainActor
enum SetupsRemoteTest {
    static func startIfRequested(link: RemoteLink) {
        guard SetupsTest.phase == "remote" else { return }
        Task { @MainActor in await run(link: link) }
    }

    /// Waits up to `timeout` seconds for the camera's state to satisfy `ok`.
    private static func waitFor(_ link: RemoteLink, _ timeout: Double, _ ok: (SetupsState) -> Bool) async -> SetupsState? {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let s = link.remoteState?.setups, ok(s) { return s }
            await SetupsTest.wait(0.25)
        }
        return nil
    }

    private static func run(link: RemoteLink) async {
        let r = SetupsTest.result
        CaptureDiagnostics.mark("setups test: remote – waiting for the camera phone")
        guard await waitFor(link, 90, { _ in link.connectedPeer != nil }) != nil else {
            r(false, "remote: no camera phone with setups within 90 s")
            return
        }
        await SetupsTest.wait(2)
        link.send(.setups(.saveConfigurationAsNew(name: "Remote C")))
        r(await waitFor(link, 6) { $0.hasConfiguration("Remote C") } != nil, "remote: save as new reaches the camera's list")

        link.send(.setups(.loadConfiguration(name: "Remote C")))
        r(await waitFor(link, 6) { $0.selectedConfiguration == "Remote C" } != nil, "remote: load selects it on the camera")
        r(await waitFor(link, 6) { $0.quick?.first == "Remote C" } != nil,
          "remote: the quick choice starts with the configuration just loaded (\(link.remoteState?.setups?.quick ?? []))")
        link.send(.setups(.pinConfiguration(name: "Remote C", pinned: true)))
        r(await waitFor(link, 6) { $0.pinned?.contains("Remote C") == true } != nil, "remote: pin reaches the camera")
        await SetupsTest.wait(4)
        let afterLoad = link.remoteState?.setups
        r(afterLoad?.configurationChanged == false && afterLoad?.notice == nil,
          "remote: after loading, not changed and no problem (changed \(afterLoad?.changedItems ?? []), notice \(afterLoad?.notice ?? "none"))")

        let fields = ["R scope", "R eyepiece", "R mag", "R adapter", "R notes"]
        link.send(.setups(.saveFraming(original: nil, framing: Framing(name: "Remote framing", fields: fields, configuration: "Remote C"))))
        r(await waitFor(link, 6) { s in s.framings.contains { $0.name == "Remote framing" } } != nil, "remote: new framing reaches the camera")
        link.send(.setups(.selectFraming(name: "Remote framing")))
        let selected = await waitFor(link, 6) { $0.selectedFraming == "Remote framing" }
        r(selected?.currentFraming?.fields == fields && selected?.selectedConfiguration == "Remote C",
          "remote: framing selected, its fields and configuration shown here (\(selected?.currentFraming?.fields ?? []))")

        link.send(.setups(.renameConfiguration(from: "Remote C", to: "Remote C2")))
        r(await waitFor(link, 6) { s in s.framings.first { $0.name == "Remote framing" }?.configuration == "Remote C2" } != nil,
          "remote: rename, the framing follows")
        r(await waitFor(link, 6) { $0.pinned?.contains("Remote C2") == true } != nil, "remote: rename, the pin follows")
        link.send(.setups(.deleteConfiguration(name: "Remote C2")))
        let missing = await waitFor(link, 6) { s in !s.hasConfiguration("Remote C2") }
        r(missing?.framings.first { $0.name == "Remote framing" }?.configuration == "Remote C2",
          "remote: delete, the framing shows the configuration as missing")
        r(link.remoteState?.setups?.pinned?.contains("Remote C2") == false, "remote: delete, the pin is gone")
        link.send(.setups(.deleteFraming(name: "Remote framing")))
        r(await waitFor(link, 6) { s in !s.framings.contains { $0.name == "Remote framing" } } != nil, "remote: framing deleted")
        CaptureDiagnostics.mark("setups test: remote done")
    }
}
