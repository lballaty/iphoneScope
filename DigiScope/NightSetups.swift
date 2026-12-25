//
// File: DigiScope/NightSetups.swift
// Description: Ready-made night configurations (build 5): "Moon", "Planets", "Stars" and "Night scene", added to Setups
//              once per install as starting points the user can adjust and save under their own names. Same format as
//              every configuration (CameraConfiguration), the same way as the build 4 "Action" configuration.
//              Never replaces a configuration the user already has under one of those names, and is not offered again
//              once offered (deleting or renaming one keeps it gone). Each starts from the user's current configuration
//              (zoom and focus stay theirs) and sets:
//                Moon:        Lucky, Moon,   manual 1/250 s ISO 200,  Detail 2 (lucky stacks take sharpening well)
//                Planets:     Lucky, Planet, manual 1/125 s ISO 800,  Detail 2
//                Stars:       long Stack, 100 frames, manual 1 s ISO 1250 (the iPhone's longest shutter), night mode (red)
//                Night scene: long Stack, 50 frames, manual 1/4 s ISO 800, night mode (red)
//              All: RAW off, Repeat off, motion trigger off, exposure compensation 0, auto white balance.
//              Logged: each one added, or not added and why. Self-check: each added configuration is read back from
//              the saved Setups and compared with what was built ("night setups SELF-CHECK").
//              Test mode: -diagNightSetupsOffer YES offers them again for this launch (device test; the suite's settings
//              backup puts the user's setups back afterwards).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): added with
//              their ready-made ids (names shown in the phone's language, ReadyMadeConfigurations.swift)
//

import Foundation

enum NightSetups {
    static let offeredKey = "nightConfigurationsOffered"
    /// Keys -diagPutBackSetups may set or remove: the setups lists, their unreadable copy, the "offered" flags.
    static let putBackKeys = ["setupLibrary", "setupLibrary.unreadable", offeredKey, "actionConfigurationOffered"]

    /// Device tests: -diagPutBackSetups '<JSON {"present": {key: value}, "absent": [key]}>' (data values as
    /// {"data": "<base64>"}) puts the setups keys back as found, before anything reads them. Test mode only; only
    /// `putBackKeys`. Read from the launch arguments, as UITestSupport.putBackKeysIfRequested does (UserDefaults
    /// drops a JSON argument value).
    static func putBackIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard CaptureDiagnostics.isEnabled, let i = args.firstIndex(of: "-diagPutBackSetups") else { return }
        guard i + 1 < args.count, let data = args[i + 1].data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            CaptureDiagnostics.mark("put back setups: FAIL – -diagPutBackSetups has no readable value", level: .error)
            return
        }
        let defaults = UserDefaults.standard
        var done: [String] = []
        for (key, value) in json["present"] as? [String: Any] ?? [:] where putBackKeys.contains(key) {
            if let wrapped = value as? [String: Any], let b64 = wrapped["data"] as? String, let bytes = Data(base64Encoded: b64) {
                defaults.set(bytes, forKey: key)
                done.append("\(key)=<\(bytes.count) bytes>")
            } else {
                defaults.set(value, forKey: key)
                done.append("\(key)=\(value)")
            }
        }
        for key in json["absent"] as? [String] ?? [] where putBackKeys.contains(key) {
            defaults.removeObject(forKey: key)
            done.append("\(key) removed")
        }
        CaptureDiagnostics.mark("put back setups: \(done.sorted().joined(separator: ", "))")
    }
    static let names = ["Moon", "Planets", "Stars", "Night scene"]

    /// The four configurations, each built from `base`.
    static func configurations(from base: CameraConfiguration) -> [NamedConfiguration] {
        func night(_ mode: CaptureMode, shutter: Double, iso: Float, red: Bool, detail: Int?,
                   lucky: LuckyImaging.Target? = nil, frames: Int? = nil) -> CameraConfiguration {
            var c = base
            c.camera.captureMode = mode
            c.camera.luckyTarget = lucky
            c.camera.stackFrames = frames
            c.camera.manualDuration = shutter
            c.camera.manualISO = iso
            c.camera.exposureLocked = nil
            c.camera.exposureBias = 0
            c.camera.whiteBalance = .auto
            c.camera.lockedGains = nil
            c.camera.raw = false
            c.camera.motionTrigger = .off
            c.camera.armed = nil
            c.repeatSettings.enabled = false
            c.nightMode = red
            if let detail { c.picture.detail = detail }
            return c
        }
        // Stored under the English name with the ready-made id, so each phone shows the name in its language.
        return [
            NamedConfiguration(name: "Moon", configuration: night(.lucky, shutter: 1.0 / 250, iso: 200, red: false, detail: 2, lucky: .moon), readyMade: "moon"),
            NamedConfiguration(name: "Planets", configuration: night(.lucky, shutter: 1.0 / 125, iso: 800, red: false, detail: 2, lucky: .planet), readyMade: "planets"),
            NamedConfiguration(name: "Stars", configuration: night(.stack, shutter: 1, iso: 1250, red: true, detail: nil, frames: 100), readyMade: "stars"),
            NamedConfiguration(name: "Night scene", configuration: night(.stack, shutter: 1.0 / 4, iso: 800, red: true, detail: nil, frames: 50), readyMade: "nightScene"),
        ]
    }

    /// Adds the ones whose names are free. Returns the library and one log line per configuration.
    static func offer(into library: SetupLibrary, base: CameraConfiguration) -> (SetupLibrary, [String], added: [NamedConfiguration]) {
        var lib = library
        var lines: [String] = [], added: [NamedConfiguration] = []
        for named in configurations(from: base) {
            if lib.configurations.contains(where: { SetupLibrary.sameName($0.name, named.name) }) {
                lines.append("setups: ready-made [\(named.name)] not added – a configuration of that name already exists (kept as it is)")
            } else {
                lib.configurations.append(named)
                added.append(named)
                lines.append("setups: ready-made [\(named.name)] added (offered once): \(named.configuration.summary)")
            }
        }
        lib.configurations = SetupLibrary.sortedByName(lib.configurations, \.name)
        return (lib, lines, added)
    }
}

extension CameraModel {
    /// Main, once per install (or again with -diagNightSetupsOffer YES in test mode).
    func offerNightConfigurationsOnce() {
        let defaults = UserDefaults.standard
        let testLaunch = CaptureDiagnostics.isEnabled
        let again = testLaunch && defaults.bool(forKey: "diagNightSetupsOffer")
        if testLaunch && !again {
            // Never on a test launch: a device run must not add them to the user's setups (device slot 2026-12-12
            // 02:13: the suite's first launch offered them before its settings backup, and the restore kept them).
            CaptureDiagnostics.mark("setups: ready-made night configurations not offered (test-mode launch; the user's setups stay as they are)")
            return
        }
        guard again || !defaults.bool(forKey: NightSetups.offeredKey) else { return }
        // A test offer (-diagNightSetupsOffer) does not set the flag, so the user still gets the real offer later.
        if !again { defaults.set(true, forKey: NightSetups.offeredKey) }
        let (lib, lines, added) = NightSetups.offer(into: setups, base: currentConfiguration())
        for line in lines { CaptureDiagnostics.mark(line) }
        guard !added.isEmpty else { return }
        setups = lib   // saved by the property's didSet
        // Self-check: what was saved reads back as built.
        let saved = SetupLibrary.load()
        for named in added {
            let back = saved.configuration(named: named.name)
            let differences = back.map { $0.configuration.differences(from: named.configuration) } ?? ["missing"]
            CaptureDiagnostics.mark(differences.isEmpty
                                    ? "night setups SELF-CHECK PASS: \"\(named.name)\" saved and read back the same"
                                    : "night setups SELF-CHECK FAIL: \"\(named.name)\" read back with \(differences.joined(separator: ", ")) different",
                                    level: differences.isEmpty ? .info : .error)
        }
    }
}
