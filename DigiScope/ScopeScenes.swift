//
// File: DigiScope/ScopeScenes.swift
// Description: The ready-made scenes E23 adds (Design/Scope-Modes.md §3; design E23 §3), offered once per install by
//              their own flag (ScopeScenes.offeredKey), the same way as Action and the night ones (NightSetups.offer: a
//              name the user already has is never replaced; each one logged; a read-back self-check). Each starts from
//              the user's current configuration and sets:
//                Scope:    Birds and wildlife: Single, Steady timer, Haze low, focus ∞, tap = exposure only, auto exposure
//                          Landscape:          Single, Haze low, focus at the far end (∞), tap = exposure only, auto exposure
//                          (every Scope ready-made is focus ∞ + tap = exposure only: NightSetups.offer, 2026-12-30)
//                No scope: Night:     Stack 12, auto exposure (stacking is the noise reduction), Haze off
//                          Action:    Burst 15 keep 3, fast shutter, no slower than 1/1000 s, pre-capture, telephoto
//                          Landscape: Single, ultra wide, focus ∞, Haze off
//                          Portrait:  Single, telephoto, tap = focus + exposure, Detail lighter (1); no fake background
//                                     blur (E23 Q5: apps get no Portrait blur without depth data)
//                          Close-up:  Single, 1x and autofocus: the phone's own lens switching picks the ultra wide's
//                                     close focus where it has one (iPhone 13 Pro and later)
//                          Backlit:   Single, EV +0.7, Shadows 4, Highlights 4 (held), auto exposure
//                          Meteors, Aurora: as the Scope ones (NightSetups), on the ultra wide
//              All: RAW off, motion trigger off, Repeat off (except Meteors/Aurora), auto white balance. No scope ones
//              name a lens (SavedCameraSettings.lensChoice), not a zoom, so each phone uses its own lens.
//              Test mode: never offered on a test launch, unless -diagScopeScenesOffer YES (as -diagNightSetupsOffer).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopemode)
// Created: 2026-12-29
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): Birds and wildlife focus ∞ + tap = exposure only (was tap = focus + exposure);
//               Landscape tap = exposure only (operator 2026-12-30: Scope focus stays at infinity)
//

import Foundation

extension ScopeScenes {
    /// The new scenes, each built from `base`, with their ids and modes.
    static func configurations(from base: CameraConfiguration) -> [NamedConfiguration] {
        func plain(_ change: (inout CameraConfiguration) -> Void) -> CameraConfiguration {
            var c = base
            c.camera.lockedLensPosition = nil
            c.camera.manualDuration = nil
            c.camera.manualISO = nil
            c.camera.exposureLocked = nil
            c.camera.exposureBias = 0
            c.camera.whiteBalance = .auto
            c.camera.lockedGains = nil
            c.camera.raw = false
            c.camera.captureMode = .single
            c.camera.luckyTarget = nil
            c.camera.stackFrames = nil
            c.camera.motionTrigger = .off
            c.camera.armed = nil
            c.camera.tapAction = .focusAndExposure
            c.camera.fastShutter = nil
            c.camera.shutterLimit = nil
            c.camera.preCaptureSeconds = nil
            c.camera.highSpeedBurst = nil
            c.camera.lensChoice = nil
            c.repeatSettings.enabled = false
            c.nightMode = false
            c.picture.haze = .off
            change(&c)
            return c
        }
        let scope = ScopeMode.scope.rawValue, noScope = ScopeMode.noScope.rawValue
        // Meteors and Aurora as in Scope, on the ultra wide (a wider sky).
        let sky = NightSetups.skyEventConfigurations(from: base).map { named -> CameraConfiguration in
            var c = named.configuration
            c.camera.lensChoice = ScopeLens.Kind.ultraWide.rawValue
            return c
        }
        return [
            NamedConfiguration(name: "Birds and wildlife", configuration: plain {
                $0.picture.haze = .low
                $0.timer = CameraModel.steadyDelay
                $0.camera.setScopeFocusDefaults()
            }, readyMade: "birds", mode: scope),
            NamedConfiguration(name: "Landscape", configuration: plain {
                $0.picture.haze = .low
                $0.camera.setScopeFocusDefaults()
            }, readyMade: "landscape", mode: scope),
            NamedConfiguration(name: "Night (no scope)", configuration: plain {
                $0.camera.captureMode = .stack
            }, readyMade: "nsNight", mode: noScope),
            NamedConfiguration(name: "Action (no scope)", configuration: plain {
                $0.camera = CameraModel.actionConfiguration(from: $0).camera
                $0.camera.lensChoice = ScopeLens.Kind.telephoto.rawValue
                $0.timer = 0
            }, readyMade: "nsAction", mode: noScope),
            NamedConfiguration(name: "Landscape (no scope)", configuration: plain {
                $0.camera.lockedLensPosition = 1
                $0.camera.lensChoice = ScopeLens.Kind.ultraWide.rawValue
            }, readyMade: "nsLandscape", mode: noScope),
            NamedConfiguration(name: "Portrait", configuration: plain {
                $0.camera.lensChoice = ScopeLens.Kind.telephoto.rawValue
                $0.picture.detail = 1
            }, readyMade: "nsPortrait", mode: noScope),
            NamedConfiguration(name: "Close-up", configuration: plain {
                $0.camera.lensChoice = ScopeLens.Kind.wide.rawValue
            }, readyMade: "nsMacro", mode: noScope),
            NamedConfiguration(name: "Backlit", configuration: plain {
                $0.camera.exposureBias = 0.7
                $0.picture.shadows = 4
                $0.picture.highlights = 4
            }, readyMade: "nsBacklit", mode: noScope),
            NamedConfiguration(name: "Meteors (no scope)", configuration: sky[0], readyMade: "nsMeteors", mode: noScope),
            NamedConfiguration(name: "Aurora (no scope)", configuration: sky[1], readyMade: "nsAurora", mode: noScope),
        ]
    }
}

extension CameraModel {
    /// Main, once per install (or again with -diagScopeScenesOffer YES in test mode): the new scenes added to Setups.
    func offerScopeModeScenesOnce() {
        let defaults = UserDefaults.standard
        let testLaunch = CaptureDiagnostics.isEnabled
        let again = testLaunch && defaults.bool(forKey: "diagScopeScenesOffer")
        if testLaunch && !again {
            if !defaults.bool(forKey: ScopeScenes.offeredKey) {
                CaptureDiagnostics.mark("setups: ready-made scope mode scenes not offered (test-mode launch; the user's setups stay as they are)")
            }
            return
        }
        guard again || !defaults.bool(forKey: ScopeScenes.offeredKey) else { return }
        if !again { defaults.set(true, forKey: ScopeScenes.offeredKey) }
        let (next, lines, added) = NightSetups.offer(into: setups, base: currentConfiguration(), batch: ScopeScenes.configurations(from:))
        for line in lines { CaptureDiagnostics.mark(line) }
        guard !added.isEmpty else { return }
        setups = next   // saved by the property's didSet
        let saved = SetupLibrary.load()
        for named in added {
            let back = saved.configuration(named: named.name)
            let differences = back.map { $0.configuration.differences(from: named.configuration) + ($0.mode == named.mode ? [] : ["mode"]) } ?? ["missing"]
            CaptureDiagnostics.mark(differences.isEmpty
                                    ? "scope mode scenes SELF-CHECK PASS: \"\(named.name)\" saved and read back the same (\(named.mode ?? "scope"))"
                                    : "scope mode scenes SELF-CHECK FAIL: \"\(named.name)\" read back with \(differences.joined(separator: ", ")) different",
                                    level: differences.isEmpty ? .info : .error)
        }
    }
}
