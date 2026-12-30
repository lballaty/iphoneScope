//
// File: DigiScope/ScopeModeSettings.swift
// Description: Each mode keeps its own last settings, and No scope's photos are taken like the iPhone's own camera
//              (operator 2026-12-30, iPhone 13, build 12: "the image when I use no scope is not good - in fact it is much
//              worse than when I use the standard iphone camera", "I see now it was automatically set to action").
//              Evidence: one shared "last settings" carried Scope's Action settings (Burst 15 keep 3, fast shutter,
//              1/1000 s limit, pre-capture, manual white balance, zoom 2x, shadows 1 / highlights 4) into No scope, so a
//              No scope Single was taken with speed priority at 1/1000 s ISO 7616, 5.56x digital zoom, re-encoded with
//              picture adjustments, plus 9 live-frame "pre-capture" photos.
//              Pure (Foundation only), so Tools/ScopeMode/ScopeModeCheck checks it on the Mac:
//                - ScopeModeSettings: the storage keys per mode (Scope keeps the existing keys), where a mode's settings
//                  come from on entry (its own last ones, else the plain "Photo" default for No scope), the Photo default
//                  itself (as the iPhone's Camera app: auto everything, single, 1x, no shutter cap, no RAW, no
//                  adjustments), the selected configuration per mode;
//                - PhotoQuality: the quality prioritization asked per shot (Apple: .quality lets the system use Deep
//                  Fusion / Smart HDR / Photonic Engine; .speed lowers it), and the per-shot log line;
//                - ScopeModeSettingsLog: the always-on log lines (SCOPE_MODE_SETTINGS, PHOTO_QUALITY).
//              Same names, rules and log lines as Android (ScopeModeSettings.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/noscopequality)
// Created: 2026-12-30
//

import Foundation

// MARK: - Settings per mode

enum ScopeModeSettings {
    /// The last camera settings of each mode. Scope keeps the existing key, so every existing user's settings stay
    /// Scope's; No scope has its own (absent until the first time in No scope with this build).
    static func cameraKey(_ mode: ScopeMode) -> String { mode == .scope ? "cameraSettings" : "cameraSettings.noScope" }
    /// The picture adjustments (Haze, Detail, Contrast, Shadows, Highlights, edge protection) of each mode.
    static func pictureKey(_ mode: ScopeMode) -> String { mode == .scope ? "pictureSettings" : "pictureSettings.noScope" }
    /// The configuration selected in each mode (its name), so the other mode's "Action" is never shown as selected here.
    static func selectedKey(_ mode: ScopeMode) -> String { "scopeMode.selected.\(mode.rawValue)" }

    /// Where a mode's settings come from when the camera starts in it or switches to it.
    enum Source: String {
        /// The mode's own last settings.
        case saved = "its last settings"
        /// No scope without saved settings: the plain Photo default (the iPhone's Camera app).
        case photoDefault = "Photo default"
        /// Scope without saved settings: the app's defaults, as before.
        case appDefault = "defaults"
        /// A configuration loaded right after the switch sets everything itself.
        case configuration = "the configuration being loaded"
    }

    static func source(for mode: ScopeMode, hasSaved: Bool, loadingConfiguration: Bool = false) -> Source {
        if loadingConfiguration { return .configuration }
        if hasSaved { return .saved }
        return mode == .noScope ? .photoDefault : .appDefault
    }

    /// The plain Photo default for No scope, as the iPhone's Camera app takes a photo. Plain values (no app types), so
    /// the Mac check can read them; SavedCameraSettings.photoDefault builds the app's settings from them.
    struct PhotoDefault: Equatable {
        /// User zoom: 1x is the main (wide) lens, its full sensor (no digital crop).
        var zoom: Double = 1
        /// Continuous autofocus (no locked lens).
        var focusLocked = false
        /// Auto exposure, not locked, no manual shutter or ISO.
        var autoExposure = true
        var exposureLocked = false
        var exposureBias: Float = 0
        /// No longest-shutter cap: the camera chooses the shutter (a 1/1000 s cap forced ISO 7616 indoors).
        var shutterLimit: Double? = nil
        var whiteBalanceAuto = true
        /// A tap sets focus and exposure there, as the Camera app.
        var tapSetsFocusAndExposure = true
        /// One photo per press.
        var captureMode = "Single"
        /// Quality, not speed: the system's full processing (Deep Fusion / Smart HDR).
        var fastShutter = false
        /// No live frames saved with a press, no burst from live frames.
        var preCaptureSeconds: Double = 0
        var highSpeedBurst = false
        var raw = false
        var motionTrigger = "Off"
        var armed = false
        /// Haze off, no Detail, Contrast, Shadows, Highlights or edge protection: the photo is saved as the camera made
        /// it (never re-encoded by the app).
        var pictureNeutral = true
    }

    static let photo = PhotoDefault()

    /// What differs from the Photo default, for the log (names as in the app's summary).
    static func differences(fromPhoto s: PhotoDefault) -> [String] {
        let d = photo
        var out: [String] = []
        if abs(s.zoom - d.zoom) > 0.001 { out.append(String(format: "zoom %.2f", s.zoom)) }
        if s.focusLocked != d.focusLocked { out.append("focus locked") }
        if s.autoExposure != d.autoExposure { out.append("manual exposure") }
        if s.exposureLocked != d.exposureLocked { out.append("exposure locked") }
        if s.exposureBias != d.exposureBias { out.append(String(format: "bias %.1f", s.exposureBias)) }
        if s.shutterLimit != d.shutterLimit { out.append("shutter limit") }
        if s.whiteBalanceAuto != d.whiteBalanceAuto { out.append("white balance not auto") }
        if s.tapSetsFocusAndExposure != d.tapSetsFocusAndExposure { out.append("tap") }
        if s.captureMode != d.captureMode { out.append("mode \(s.captureMode)") }
        if s.fastShutter != d.fastShutter { out.append("fast shutter") }
        if s.preCaptureSeconds != d.preCaptureSeconds { out.append("pre-capture") }
        if s.highSpeedBurst != d.highSpeedBurst { out.append("high-speed burst") }
        if s.raw != d.raw { out.append("RAW") }
        if s.motionTrigger != d.motionTrigger { out.append("trigger \(s.motionTrigger)") }
        if s.armed != d.armed { out.append("armed") }
        if s.pictureNeutral != d.pictureNeutral { out.append("picture adjusted") }
        return out
    }

    /// The configuration to show as selected after entering `mode`: the one remembered for that mode if it still exists
    /// and belongs to it, else none (never the other mode's).
    static func selectedOnEntry(remembered: String?, existing: [(name: String, mode: ScopeMode)], mode: ScopeMode) -> String? {
        guard let name = remembered, let found = existing.first(where: { $0.name == name }), found.mode == mode else { return nil }
        return found.name
    }
}

// MARK: - Photo quality per shot

enum PhotoQuality {
    /// What the shot asks the system for (AVCapturePhotoSettings.photoQualityPrioritization).
    enum Prioritization: String {
        /// Full processing: Deep Fusion / Smart HDR / the Photonic Engine where the phone has them.
        case quality
        /// Less processing so the next photo can follow sooner (fast shutter, Burst frames, an overlapped capture).
        case speed
        /// Bayer RAW requested: iOS refuses any prioritization with RAW (so none is set).
        case none = "none (RAW too)"
    }

    /// Per shot: `fast` = the person's Fast shutter (or a Burst frame); `overlapped` = another capture still in flight
    /// (overlapped quality captures were once never delivered, device suite 2026-12-11); `raw` = Bayer RAW too;
    /// `speedDiagnostics` = the -diagSingleSpeed launch switch.
    static func prioritization(fast: Bool, overlapped: Bool, raw: Bool, speedDiagnostics: Bool = false) -> Prioritization {
        if raw { return .none }
        return fast || overlapped || speedDiagnostics ? .speed : .quality
    }

    /// The always-on line per camera photo (PHOTO_QUALITY), so a soft or noisy photo can be traced to what was asked.
    static func line(id: Int64, mode: ScopeMode, kind: String, asked: Prioritization, maxQuality: String, codec: String,
                     width: Int, height: Int, zeroShutterLag: Bool, responsive: Bool, fastPrioritization: Bool,
                     constituentDelivery: Bool, lensSwitching: String, lens: String, zoom: Double, deviceZoom: Double,
                     shutter: Double, iso: Float, pictureNeutral: Bool, why: String) -> String {
        String(format: "photo quality [PHOTO_QUALITY] capture=%lld mode=%@ kind=%@ prioritization=%@ (max %@, %@) codec=%@ size=%dx%d zsl=%@ responsive=%@ fastPrioritization=%@ constituents=%@ lensSwitching=%@ lens=%@ zoom=%.2f deviceZoom=%.2f shutter=1/%.0f ISO=%.0f picture=%@",
               id, mode.rawValue, kind, asked.rawValue, maxQuality, why, codec, width, height,
               zeroShutterLag ? "yes" : "no", responsive ? "yes" : "no", fastPrioritization ? "yes" : "no",
               constituentDelivery ? "yes" : "no", lensSwitching, lens, zoom, deviceZoom, 1 / max(shutter, 1e-6), iso,
               pictureNeutral ? "as the camera made it" : "adjusted by the app")
    }

    /// Why the prioritization is what it is, in words for the log.
    static func why(fast: Bool, overlapped: Bool, raw: Bool, speedDiagnostics: Bool) -> String {
        if raw { return "RAW requested" }
        if speedDiagnostics { return "diagnostics switch" }
        if fast && overlapped { return "fast shutter, another capture in flight" }
        if fast { return "fast shutter or burst frame" }
        if overlapped { return "another capture in flight" }
        return "full processing"
    }
}

// MARK: - Log lines

enum ScopeModeSettingsLog {
    /// The settings a mode starts with (at launch or on a switch), with what differs from the Photo default in No scope.
    static func entered(_ mode: ScopeMode, source: ScopeModeSettings.Source, event: String, summary: String,
                        notPhoto: [String]? = nil) -> String {
        var line = "scope mode: settings [SCOPE_MODE_SETTINGS] mode=\(mode.rawValue) from=\(source.rawValue) at=\(event): \(summary)"
        if mode == .noScope, let notPhoto {
            line += notPhoto.isEmpty ? " (= Photo default)" : " (differs from Photo default: \(notPhoto.joined(separator: ", ")))"
        }
        return line
    }

    /// The settings of the mode being left, kept under its own key.
    static func kept(_ mode: ScopeMode, summary: String) -> String {
        "scope mode: settings kept [SCOPE_MODE_SETTINGS] mode=\(mode.rawValue): \(summary)"
    }

    /// The selected configuration after entering a mode.
    static func selected(_ mode: ScopeMode, name: String?, was: String?) -> String {
        "scope mode: selected configuration [SCOPE_MODE_SETTINGS] mode=\(mode.rawValue) now=\(name ?? "none") was=\(was ?? "none")"
    }
}
