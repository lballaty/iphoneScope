//
// File: DigiScope/FastShooting.swift
// Description: Build 4 "fast shooting" settings (Design/Development-Plan.md, "Fast shooting"):
//              configurable burst (shots taken, sharpest kept or all), the Fast shutter switch for
//              Single photos (speed instead of quality prioritization), the auto-exposure shutter
//              limit (auto exposure keeps the shutter at or faster than a chosen time and raises
//              ISO instead), and the ready-made "Action" configuration offered once in Setups.
//              All are held by the camera phone, kept between launches and part of configurations.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): the "Action" offer never
//               runs on a test launch (as the night setups); -diagActionOffer YES offers it without setting the flag
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): "Action" added in Scope mode (E23)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): "Action"
//               added with its ready-made id (name shown in the phone's language)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): the Scope "Action" offered with focus ∞ and tap = exposure only
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and sharpest from before the press (J11, PreRoll.swift)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J14): Slowest offers 1/15 … 1/2000 (ShutterLimit.choices, choiceIndex)
//

import AVFoundation
import Foundation

/// Burst: shots taken and how many of the sharpest are kept (operator 2026-12-11: "more photos in
/// a burst, configurable").
struct BurstSettings: Codable, Equatable {
    static let shotRange = 5...30
    static let keepRange = 1...10
    /// keep value meaning "keep every shot".
    static let keepAll = 0
    static let standard = BurstSettings(shots: 10, keep: 3)

    var shots: Int
    /// Sharpest kept, or keepAll.
    var keep: Int

    /// Within range; a keep larger than the shots keeps them all.
    var clamped: BurstSettings {
        let s = min(Self.shotRange.upperBound, max(Self.shotRange.lowerBound, shots))
        if keep == Self.keepAll { return BurstSettings(shots: s, keep: Self.keepAll) }
        return BurstSettings(shots: s, keep: min(s, min(Self.keepRange.upperBound, max(Self.keepRange.lowerBound, keep))))
    }

    var keepsAll: Bool { keep == Self.keepAll || keep >= shots }
    /// Photos saved per burst.
    var saved: Int { keepsAll ? shots : keep }
    var summary: String { keepsAll ? "burst \(shots) keep all" : "burst \(shots) keep \(keep)" }
}

/// What the remote shows and changes (RemoteState.fastShooting).
struct FastShootingState: Codable, Equatable {
    var burst: BurstSettings
    var fastShutter: Bool
    /// Seconds; nil = no limit.
    var shutterLimit: Double?
    /// Nil from older camera builds, which did not expose these controls.
    var preCaptureSeconds: Double? = nil
    var highSpeedBurst: Bool? = nil
    /// Video pre-roll (PreRoll.swift, J11): length in seconds (0 = off) and whether it is armed now. Nil from older builds.
    var preRollSeconds: Int? = nil
    var preRollArmed: Bool? = nil
    /// "Sharpest from before the press" (J11). Nil from older builds.
    var preCaptureBest: Bool? = nil
}

/// The longest shutter time auto exposure may use. Faster shutters freeze movement; auto
/// exposure then raises ISO (more grain) instead of lengthening the shutter.
enum ShutterLimit {
    /// Offered choices in seconds (nil = no limit, the camera's own choice): 1/15 … 1/2000 since J14 (research R3; was
    /// 1/250, 1/500, 1/1000). One list for both apps (SlowShutterRules.slowestChoices).
    static let choices: [Double?] = SlowShutterRules.slowestChoices
    static let action = 1.0 / 1000

    /// The choice shown for a limit: its own, else the nearest in stops (a limit an older build saved), Any for none.
    static func choiceIndex(_ limit: Double?) -> Int {
        guard let limit, limit > 0 else { return 0 }
        if let i = choices.firstIndex(where: { $0.map { abs($0 - limit) <= $0 * 0.01 } ?? false }) { return i }
        return choices.indices.dropFirst().min { abs(log2(choices[$0]! / limit)) < abs(log2(choices[$1]! / limit)) } ?? 0
    }

    static func label(_ limit: Double?) -> String {
        guard let limit else { return "Any" }
        return "1/\(Int((1 / limit).rounded()))"
    }
}

extension CameraModel {
    // MARK: - Settings (main)

    func setBurst(_ asked: BurstSettings) {
        let applied = asked.clamped
        CaptureDiagnostics.mark("burst setting: asked \(asked.summary), applied \(applied.summary) (from the \(commandSource))")
        guard applied != burst else { return }
        burst = applied
    }

    func setFastShutter(_ on: Bool) {
        CaptureDiagnostics.mark("fast shutter: asked \(on ? "on" : "off"), was \(fastShutter ? "on" : "off") (from the \(commandSource))")
        guard on != fastShutter else { return }
        fastShutter = on
    }

    /// Sets the auto-exposure shutter limit and reads the camera back into the log.
    func setShutterLimit(_ asked: Double?) {
        let limit = asked.map { max(minDuration, min(maxDuration, $0)) }
        shutterLimit = limit
        CaptureDiagnostics.mark("shutter limit: asked \(ShutterLimit.label(asked)), applying \(ShutterLimit.label(limit)) (from the \(commandSource))")
        applyShutterLimit(reason: "set")
    }

    /// Applies shutterLimit to the camera (also after the camera starts: the limit returns to the
    /// camera's own default whenever the format or preset changes). Logs what the camera took.
    func applyShutterLimit(reason: String) {
        let limit = shutterLimit
        withDevice { d in
            let format = d.activeFormat
            let wanted: CMTime
            if let limit {
                let lo = format.minExposureDuration.seconds, hi = format.maxExposureDuration.seconds
                wanted = CMTime(seconds: max(lo, min(hi, limit)), preferredTimescale: 1_000_000)
            } else {
                wanted = .invalid   // back to the camera's own default
            }
            d.activeMaxExposureDuration = wanted
            let took = d.activeMaxExposureDuration.seconds
            let mode = d.exposureMode == .custom ? "manual (the limit applies once auto exposure is back)"
                : d.exposureMode == .locked ? "locked" : "auto"
            CaptureDiagnostics.mark(String(format: "shutter limit %@: camera longest auto shutter now 1/%.0f s (%.5f s), exposure %@, ISO %.0f",
                                           reason, 1 / max(took, 0.000_001), took, mode, d.iso))
        }
    }

    /// The camera's longest auto-exposure shutter time now, in seconds (main, async).
    func readShutterLimit() async -> Double {
        await withCheckedContinuation { continuation in
            withDevice { d in continuation.resume(returning: d.activeMaxExposureDuration.seconds) }
        }
    }

    // MARK: - Ready-made "Action" configuration

    static let actionConfigurationName = "Action"
    static let actionOfferedKey = "actionConfigurationOffered"

    /// For moving subjects: fast shutter, burst 15 keep 3, auto exposure no slower than 1/1000 s
    /// (ISO rises instead), continuous focus, tap sets focus only, timer off. Everything else from `base`.
    static func actionConfiguration(from base: CameraConfiguration) -> CameraConfiguration {
        var c = base
        c.camera.lockedLensPosition = nil
        c.camera.manualDuration = nil
        c.camera.manualISO = nil
        c.camera.exposureLocked = nil
        c.camera.exposureBias = 0
        c.camera.raw = false
        c.camera.captureMode = .burst
        c.camera.armed = nil
        c.camera.tapAction = .focusOnly
        c.camera.burstShots = 15
        c.camera.burstKeep = 3
        c.camera.fastShutter = true
        c.camera.shutterLimit = ShutterLimit.action
        c.camera.highSpeedBurst = true
        c.camera.preCaptureSeconds = 1
        c.repeatSettings.enabled = false
        c.timer = 0   // Steady and countdowns off (lead decision 2026-12-11 21:58)
        return c
    }

    /// Main, once per install: adds the ready-made "Action" configuration to Setups as a starting
    /// point. Never replaces a configuration the user already has under that name, and is not
    /// offered again once the user has deleted or renamed it.
    func offerActionConfigurationOnce() {
        let defaults = UserDefaults.standard
        let testLaunch = CaptureDiagnostics.isEnabled
        let again = testLaunch && defaults.bool(forKey: "diagActionOffer")
        if testLaunch && !again {
            // Never on a test launch, as the night setups (NightSetups.swift): a device run must not add it to the
            // user's setups, and a test that loads a configuration must not find it there (Astro device run
            // 2026-12-14: the controls test loaded "Action" and the shutter test inherited its pre-capture).
            if !defaults.bool(forKey: Self.actionOfferedKey) {
                CaptureDiagnostics.mark("setups: ready-made [\(Self.actionConfigurationName)] not offered (test-mode launch; the user's setups stay as they are)")
            }
            return
        }
        guard again || !defaults.bool(forKey: Self.actionOfferedKey) else { return }
        // A test offer (-diagActionOffer YES) does not set the flag, so the user still gets the real offer later.
        if !again { defaults.set(true, forKey: Self.actionOfferedKey) }
        let name = Self.actionConfigurationName
        if setups.configurations.contains(where: { SetupLibrary.sameName($0.name, name) }) {
            CaptureDiagnostics.mark("setups: ready-made [\(name)] not added – a configuration of that name already exists (kept as it is)")
            return
        }
        var config = Self.actionConfiguration(from: currentConfiguration())
        // Scope's Action (birds in flight): focus at infinity, a tap sets exposure only (operator 2026-12-30, ScopeFocusRule).
        config.camera.setScopeFocusDefaults()
        setups.configurations = SetupLibrary.sortedByName(setups.configurations + [NamedConfiguration(name: name, configuration: config, readyMade: "action", mode: ScopeMode.scope.rawValue)], \.name)
        CaptureDiagnostics.mark("setups: ready-made [\(name)] added (offered once): \(config.summary)")
    }
}
