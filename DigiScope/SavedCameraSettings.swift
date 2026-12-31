//
// File: DigiScope/SavedCameraSettings.swift
// Description: The camera settings kept between launches and app updates (zoom, focus, exposure,
//              white balance, RAW, capture mode, motion-trigger sensitivity). CameraModel saves
//              them when they change and restores them when the camera starts. Picture
//              adjustments, Repeat and Stabilize have their own saved values; screen options
//              (grid, timer, night mode, Enhanced view, open tab) are saved by their views.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): lensChoice for the ready-made No scope scenes (E23); zoom is a user zoom (1x = main lens)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/noscopequality): saved per mode (ScopeModeSettings.cameraKey; Scope keeps "cameraSettings"), No scope's
//               Photo default
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): aspectRatio (photos' aspect ratio; nil = 4:3)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): metering (nil = Whole picture) and the bracket (nil = off)
//               worktree-agent-a6f9e1a7a0e84436a, J14): isoAuto and isoCeiling; the summary shows shutters slower than 1 s
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb, J16/J17): macro and focusRange (No scope; saved per mode and in configurations)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import Foundation

/// Operator request 2026-12-10: "the settings should be persistent so last settings should be
/// recalled when the app is reopened or updated".
///
/// Not kept: a running Repeat or recording (actions, not settings). The armed motion trigger IS
/// kept (operator, 2026-12-10: it must persist), so an armed phone starts watching on reopening.
/// Values that follow the camera automatically are stored only while set by hand, so continuous
/// autofocus and auto exposure do not cause a save every frame.
struct SavedCameraSettings: Codable, Equatable {
    var zoom: Double = 1
    /// Lens position while focus is locked; nil = continuous autofocus.
    var lockedLensPosition: Float?
    /// Manual shutter (seconds) and ISO; nil = auto exposure.
    var manualDuration: Double?
    var manualISO: Float?
    var exposureBias: Float = 0
    var whiteBalance: WhiteBalanceMode = .auto
    /// Temperature and tint for a locked or manual white balance.
    var temperature: Float = 5500
    var tint: Float = 0
    var raw = false
    var captureMode: CaptureMode = .single
    var motionTrigger: MotionSensitivity = .off
    /// Auto exposure was locked. Restored by locking again once the camera has settled, so it
    /// holds today's light, not yesterday's. Fields added later must be optional, so settings
    /// saved by an older version still load after an update.
    var exposureLocked: Bool?
    /// The motion trigger was armed.
    var armed: Bool?
    /// A locked white balance as the camera's own red, green and blue gains (exact on restore).
    var lockedGains: [Float]?
    /// What a tap on the picture sets; nil = focus and exposure (the default, and older saves).
    var tapAction: TapAction?
    /// Burst shots taken and sharpest kept (BurstSettings.keepAll = all); nil = 10 and 3 (older saves).
    var burstShots: Int?
    var burstKeep: Int?
    /// Single photos favour speed over quality; nil = off.
    var fastShutter: Bool?
    /// Longest shutter time auto exposure may use, in seconds; nil = the camera's own choice.
    var shutterLimit: Double?
    /// Duration of the live-frame buffer; nil = off (including older configurations).
    var preCaptureSeconds: Double?
    /// Save a burst from live frames instead of full-resolution captures; nil = off.
    var highSpeedBurst: Bool?

    var burst: BurstSettings {
        BurstSettings(shots: burstShots ?? BurstSettings.standard.shots, keep: burstKeep ?? BurstSettings.standard.keep).clamped
    }
    /// Lucky mode's target; nil = Moon (the default, and older saves).
    var luckyTarget: LuckyImaging.Target?
    /// Stack frames; nil = 12 (today's Stack, and older saves). More = a long astro stack.
    var stackFrames: Int?
    /// Ready-made No scope scenes only (E23, Design/Scope-Modes.md): the lens to use on whichever phone loads it
    /// ("ultraWide", "wide", "telephoto"); loading sets the zoom of that lens there (1x without it). nil: the saved zoom.
    var lensChoice: String?
    /// Photos' aspect ratio (AspectRatio raw value); nil = the mode's default (Auto in Scope from build 13, 4:3 in No
    /// scope; older saves too). Saved per mode with the rest, so Scope and No scope each keep their own, and in
    /// configurations.
    var aspectRatio: String?
    /// Metering (MeteringMode raw value); nil = Whole picture (the default: the eyepiece metering in Scope, the phone's own
    /// in No scope). Saved per mode, so each mode remembers its own, and in configurations.
    var metering: String?
    /// Exposure bracketing in Single: photos per press and step in thirds of an EV; nil = off (older saves too).
    var bracketShots: Int?
    var bracketStepThirds: Int?
    /// Merge bracket (E3, Design/Merge-Exposures.md) and the focus bracket's photos per press (E14,
    /// Design/Focus-Bracketing.md); nil = off (older saves too), so a save without them compares equal.
    var bracketMerge: Bool?
    var focusBracketShots: Int?

    var bracket: BracketSettings {
        guard bracketShots != nil || bracketMerge != nil || focusBracketShots != nil else { return .off }
        return BracketSettings(shots: bracketShots ?? 0, stepThirds: bracketStepThirds ?? 3, merge: bracketMerge,
                               focusShots: focusBracketShots).clamped
    }
    /// Manual exposure with ISO chosen from the light (J14, Design/Shutter-Priority.md); nil = off.
    var isoAuto: Bool?
    /// ISO Auto's ceiling; nil = 1600 (the default), 0 = Max.
    var isoCeiling: Double?
    /// Macro on (J16, Design/Macro.md; No scope only, Scope never applies it); nil = off.
    var macro: Bool?
    /// Autofocus range limit (J17, Design/Focus-Range-Limit.md): FocusRange raw value; nil = full (no limit).
    var focusRange: String?

    /// Scope's key (and every existing user's settings); No scope has its own (ScopeModeSettings.cameraKey).
    static let key = ScopeModeSettings.cameraKey(.scope)

    /// The mode's own last settings (operator 2026-12-30: one shared set carried Scope's Action into No scope).
    static func load(_ mode: ScopeMode) -> SavedCameraSettings? {
        guard let data = UserDefaults.standard.data(forKey: ScopeModeSettings.cameraKey(mode)) else { return nil }
        return try? JSONDecoder().decode(SavedCameraSettings.self, from: data)
    }

    func save(_ mode: ScopeMode) {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: ScopeModeSettings.cameraKey(mode))
        }
    }

    /// No scope's plain Photo default, as the iPhone's Camera app (ScopeModeSettings.PhotoDefault): 1x, continuous
    /// autofocus, auto exposure without a shutter cap, auto white balance, tap = focus + exposure, Single with quality
    /// priority, no pre-capture, no high-speed burst, no RAW, no motion trigger.
    static var photoDefault: SavedCameraSettings {
        let p = ScopeModeSettings.photo
        var s = SavedCameraSettings()
        s.zoom = p.zoom
        s.lockedLensPosition = nil
        s.manualDuration = nil
        s.manualISO = nil
        s.exposureLocked = nil
        s.exposureBias = p.exposureBias
        s.whiteBalance = .auto
        s.raw = p.raw
        s.captureMode = CaptureMode(rawValue: p.captureMode) ?? .single
        s.motionTrigger = MotionSensitivity(rawValue: p.motionTrigger) ?? .off
        s.armed = nil
        s.tapAction = nil
        s.fastShutter = nil
        s.shutterLimit = p.shutterLimit
        s.preCaptureSeconds = nil
        s.highSpeedBurst = nil
        s.aspectRatio = nil   // 4:3, the whole sensor, as the Camera app's Photo
        s.metering = nil      // the phone's own metering, as the Camera app
        s.bracketShots = nil  // one photo per press
        s.bracketStepThirds = nil
        s.bracketMerge = nil
        s.focusBracketShots = nil
        return s
    }

    /// These settings in the plain terms of the Photo default, to log what differs from it.
    var asPhotoTerms: ScopeModeSettings.PhotoDefault {
        var p = ScopeModeSettings.PhotoDefault()
        p.zoom = zoom
        p.focusLocked = lockedLensPosition != nil
        p.autoExposure = manualDuration == nil
        p.exposureLocked = exposureLocked == true
        p.exposureBias = exposureBias
        p.shutterLimit = shutterLimit
        p.whiteBalanceAuto = whiteBalance == .auto
        p.tapSetsFocusAndExposure = (tapAction ?? .focusAndExposure) == .focusAndExposure
        p.captureMode = captureMode.rawValue
        p.fastShutter = fastShutter == true
        p.preCaptureSeconds = preCaptureSeconds ?? 0
        p.highSpeedBurst = highSpeedBurst == true
        p.raw = raw
        p.motionTrigger = motionTrigger.rawValue
        p.armed = armed == true
        return p
    }

    /// One line for the diagnostics log.
    var summary: String {
        var parts = [lensChoice.map { "lens \($0)" } ?? String(format: "zoom %.2f", zoom)]
        parts.append(lockedLensPosition.map { String(format: "focus locked %.3f", $0) } ?? "focus auto")
        if let d = manualDuration, let i = manualISO {
            parts.append(String(format: "exposure manual %@ s ISO %.0f", SlowShutterRules.secondsText(d), i))
            if isoAuto == true { parts.append("ISO Auto, ceiling \(SlowShutterRules.ceilingText(isoCeiling.map { $0 > 0 ? $0 : nil } ?? SlowShutterRules.defaultCeiling))") }
        } else {
            parts.append(exposureLocked == true ? "exposure auto, locked" : "exposure auto")
        }
        parts.append(String(format: "bias %.1f", exposureBias))
        parts.append(whiteBalance == .auto ? "WB auto" : String(format: "WB %@ %.0f K tint %.0f", whiteBalance.rawValue, temperature, tint))
        parts.append("RAW \(raw ? "on" : "off")")
        parts.append("mode \(captureMode.rawValue)\(captureMode == .lucky ? " \((luckyTarget ?? .moon).rawValue)" : "")\(captureMode == .stack && stackFrames != nil ? " \(stackFrames!) frames" : "")")
        parts.append("trigger \(motionTrigger.rawValue)\(armed == true ? " armed" : "")")
        parts.append("tap \((tapAction ?? .focusAndExposure).rawValue)")
        parts.append(burst.summary)
        parts.append("fast shutter \(fastShutter == true ? "on" : "off")")
        parts.append("shutter limit \(ShutterLimit.label(shutterLimit))")
        // Nil is the mode's default (Auto in Scope, 4:3 in No scope; Design/Phone-Hold.md).
        parts.append("aspect \(aspectRatio.map { AspectRatio.from($0).recordName } ?? "mode default")")
        parts.append("metering \(MeteringMode.from(metering).recordName)")
        parts.append("bracket \(bracket.summary)")
        if macro == true { parts.append("macro on") }
        if FocusRange.from(focusRange) != .full { parts.append("focus range \(FocusRange.from(focusRange).rawValue)") }
        return parts.joined(separator: ", ")
    }
}

/// What a tap on the live picture (or in the loupe) sets at that spot, on either phone
/// (operator, 2026-12-11: "focus only or focus and exposure or exposure only should be the
/// options and be configurable for taps"). Held by the camera phone; part of configurations.
enum TapAction: String, Codable, CaseIterable {
    case focusAndExposure = "Focus + exposure"
    case focusOnly = "Focus only"
    case exposureOnly = "Exposure only"
}
