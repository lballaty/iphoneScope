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
//              Sky events (build 12, plan E10, operator 2026-12-27): "Meteors" and "Aurora", offered once by their own
//              flag (so phones that already had the four night ones get these two too), with Repeat on, zoom 1x
//              (a wide view of the sky, no scope) and night mode (red):
//                Meteors: Single, manual 1 s ISO 1250 (the longest shutter), a photo every 1 s for 60 minutes, no
//                         timelapse: you look through the photos for the streaks.
//                Aurora:  Single, manual 1/2 s ISO 1600 (short enough to keep the moving curtains sharp), a photo
//                         every 2 s for 30 minutes, made into a 15-photos-a-second timelapse.
//              Logged: each one added, or not added and why. Self-check: each added configuration is read back from
//              the saved Setups and compared with what was built ("night setups SELF-CHECK").
//              Test mode: -diagNightSetupsOffer YES offers them again for this launch (device test; the suite's settings
//              backup puts the user's setups back afterwards).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): added with
//              their ready-made ids (names shown in the phone's language, ReadyMadeConfigurations.swift)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopemode): each offered one gets its mode (ScopeScenes, E23); put-back covers the E23 keys
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopefocusinfinity): every Scope ready-made offered with focus ∞ and tap = exposure only
//

import Foundation

enum NightSetups {
    static let offeredKey = "nightConfigurationsOffered"
    /// Meteors and Aurora: their own flag, so a phone that was offered the four night ones still gets them.
    static let skyEventsOfferedKey = "skyEventConfigurationsOffered"
    /// Keys -diagPutBackSetups may set or remove: the setups lists, their unreadable copy, the "offered" flags.
    static let putBackKeys = ["setupLibrary", "setupLibrary.unreadable", offeredKey, skyEventsOfferedKey,
                              "actionConfigurationOffered", ScopeScenes.offeredKey, ScopeMode.key]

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
    static let skyEventNames = ["Meteors", "Aurora"]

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

    /// Meteors and Aurora, each built from `base` like the night ones, then with zoom 1x and Repeat on.
    static func skyEventConfigurations(from base: CameraConfiguration) -> [NamedConfiguration] {
        func event(shutter: Double, iso: Float, every: Int, minutes: Int, timelapse: Bool) -> CameraConfiguration {
            var c = configurations(from: base)[2].configuration   // Stars' common settings (red, RAW off, auto WB…)
            c.camera.captureMode = .single
            c.camera.stackFrames = nil
            c.camera.luckyTarget = nil
            c.camera.manualDuration = shutter
            c.camera.manualISO = iso
            c.camera.zoom = 1
            var r = base.repeatSettings
            r.enabled = true
            r.interval = every
            r.limitCount = false
            r.limitTime = true
            r.minutes = minutes
            r.timelapse = timelapse
            r.timelapseFPS = 15
            r.trails = false
            if r.batteryStop == 0 { r.batteryStop = 20 }
            c.repeatSettings = r.clamped
            return c
        }
        return [
            NamedConfiguration(name: "Meteors", configuration: event(shutter: 1, iso: 1250, every: 1, minutes: 60, timelapse: false), readyMade: "meteors"),
            NamedConfiguration(name: "Aurora", configuration: event(shutter: 1.0 / 2, iso: 1600, every: 2, minutes: 30, timelapse: true), readyMade: "aurora"),
        ]
    }

    /// Adds the ones whose names are free. Returns the library and one log line per configuration.
    static func offer(into library: SetupLibrary, base: CameraConfiguration,
                      batch: (CameraConfiguration) -> [NamedConfiguration] = configurations(from:))
        -> (SetupLibrary, [String], added: [NamedConfiguration]) {
        var lib = library
        var lines: [String] = [], added: [NamedConfiguration] = []
        for var named in batch(base) {
            // Each ready-made one belongs to its mode (E23, ScopeScenes): listed under it, and loading it switches to it.
            if named.mode == nil {
                named.mode = (named.readyMade.flatMap(ScopeScenes.mode(ofReadyMade:)) ?? .scope).rawValue
            }
            // Every Scope ready-made: focus at infinity, a tap sets exposure only (operator 2026-12-30, ScopeFocusRule).
            if ScopeMode.from(named.mode) == .scope { named.configuration.camera.setScopeFocusDefaults() }
            if lib.configurations.contains(where: { SetupLibrary.sameName($0.name, named.name) }) {
                lines.append("setups: ready-made [\(named.name)] not added – a configuration of that name already exists (kept as it is)")
            } else {
                lib.configurations.append(named)
                added.append(named)
                lines.append("setups: ready-made [\(named.name)] added (offered once, mode \(named.mode ?? "scope")): \(named.configuration.summary)")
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
        // Two batches, each offered once by its own flag: the four night ones, then Meteors and Aurora (build 12).
        let batches: [(key: String, build: (CameraConfiguration) -> [NamedConfiguration])] = [
            (NightSetups.offeredKey, NightSetups.configurations(from:)),
            (NightSetups.skyEventsOfferedKey, NightSetups.skyEventConfigurations(from:)),
        ]
        var lib = setups, added: [NamedConfiguration] = []
        for batch in batches where again || !defaults.bool(forKey: batch.key) {
            // A test offer (-diagNightSetupsOffer) does not set the flag, so the user still gets the real offer later.
            if !again { defaults.set(true, forKey: batch.key) }
            let (next, lines, more) = NightSetups.offer(into: lib, base: currentConfiguration(), batch: batch.build)
            for line in lines { CaptureDiagnostics.mark(line) }
            lib = next
            added += more
        }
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
