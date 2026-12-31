//
// File: DigiScope/ShownText.swift
// Description: How on-screen text is made translatable (Build 7 step 1: adding a language is a translation in
//              Localizable.xcstrings, with no code change).
//              - A text written in a view as a literal is translatable already (SwiftUI looks it up).
//              - A text built in code is a LocalizedStringResource (or String(localized:)), so Xcode puts it in the
//                catalog. Views show it with Text(resource).
//              - Logs stay in English whatever the phone's language: `english` gives the same text in English.
//              - Settings keep their English raw values (they are stored and sent over the link); the names shown
//                for them are below (`shownName`), so a translation never changes what is saved.
//              - Text that is not translated on purpose (a user's own names, a device's name, numbers formatted by
//                the phone's settings) is shown with Text(verbatim:) or carries the marker comment the check reads.
//              Checked by Tools/Localization/check.sh.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-08)
// Created: 2026-12-15
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, review bar): short
//              review source names "Recent · justScope · All"
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): haze
//              level and motion sensitivity Low/High on their own keys (Czech gender); ready-made configuration names
//              shown in the phone's language (ReadyMade, NamedConfiguration/SetupsState shownName)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30): Lucky
//              targets shown as "Whole picture" / "Small bright object" with a hint each; "mode Lucky (whole picture)"
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/scopemode): the E23 scenes' names; Action shown as Birds in flight in Scope; the mode names (ScopeMode)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/aspectratio): AspectRatio.shownName; "photos 16:9" in a configuration's summary
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): FocusReading.shortText (numbers only)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//
import Foundation

extension LocalizedStringResource {
    /// The text in the phone's language (for code that needs a String, such as a text-fit check).
    var shown: String { String(localized: self) }

    /// The same text in English, for the log.
    var english: String {
        var r = self
        r.locale = Locale(identifier: "en")
        return String(localized: r)
    }
}

/// Formatting for numbers on screen: the phone's settings decide the decimal mark (1.5 or 1,5). No thousands
/// separator, as before (ISO 1600, 5000K).
enum ShownNumber {
    /// A fixed count of decimals.
    static func fixed(_ value: Double, decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)).grouping(.never))
    }

    /// A position as latitude and longitude, 5 decimals. Where the decimal mark is a comma (Czech, German,
    /// Portuguese), a semicolon separates the two: "38,69083, -9,21667" could not be read (review simulator test,
    /// region Czechia, 2026-12-26).
    static func coordinates(_ latitude: Double, _ longitude: Double, locale: Locale = .current) -> String {
        let separator = (locale.decimalSeparator ?? ".") == "," ? "; " : ", "
        func f(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(5)).grouping(.never).locale(locale)) }
        return f(latitude) + separator + f(longitude)
    }

    /// Up to `decimals` decimals, trailing zeros dropped (2 and 2.5).
    static func upTo(_ value: Double, decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(0...decimals)).grouping(.never))
    }

    /// Always with a sign (+0.5, −1.0, +0), as the EV and tint values show.
    static func signed(_ value: Double, decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)).grouping(.never).sign(strategy: .always(includingZero: true)))
    }
}

// The names shown for settings whose raw values are saved and sent (raw values stay English and unchanged).

extension HazeLevel {
    var shownName: LocalizedStringResource {
        switch self {
        case .off: LocalizedStringResource("Off", comment: "Haze filter level: none")
        // Own keys, not the shared "Low"/"High": Czech adjectives agree with the noun, and haze ("opar") is masculine
        // while the motion trigger's sensitivity ("citlivost") is feminine (Design/Czech-Review-Notes.md). English
        // shows "Low"/"High" as before.
        case .low: LocalizedStringResource("haze.level.low", defaultValue: "Low", comment: "Haze filter level (Czech: masculine, agrees with opar)")
        case .high: LocalizedStringResource("haze.level.high", defaultValue: "High", comment: "Haze filter level (Czech: masculine, agrees with opar)")
        }
    }
}

extension WhiteBalanceMode {
    var shownName: LocalizedStringResource {
        switch self {
        case .auto: LocalizedStringResource("Auto", comment: "White balance mode: the camera sets it")
        case .locked: LocalizedStringResource("Lock", comment: "White balance mode: keep the current value (verb, short)")
        case .manual: LocalizedStringResource("Manual", comment: "White balance mode: the user sets it")
        }
    }
}

extension MotionSensitivity {
    var shownName: LocalizedStringResource {
        switch self {
        case .off: LocalizedStringResource("Off", comment: "Motion trigger sensitivity: off")
        // Own keys (see HazeLevel above): sensitivity ("citlivost") is feminine in Czech. English unchanged.
        case .low: LocalizedStringResource("motion.sensitivity.low", defaultValue: "Low", comment: "Motion trigger sensitivity (Czech: feminine, agrees with citlivost)")
        case .medium: LocalizedStringResource("Med", comment: "Motion trigger sensitivity: medium (short, fits a segmented control)")
        case .high: LocalizedStringResource("motion.sensitivity.high", defaultValue: "High", comment: "Motion trigger sensitivity (Czech: feminine, agrees with citlivost)")
        }
    }
}

extension LuckyImaging.Target {
    /// "Whole picture" / "Small bright object" (E30, operator 2026-12-29: was Moon / Planet, which put "Moon" on
    /// photos of other subjects). The stored raw values stay "Moon" and "Planet".
    var shownName: LocalizedStringResource {
        switch self {
        case .moon: LocalizedStringResource("Whole picture", comment: "Lucky imaging target: the subject fills the picture (Moon, landscape, large subjects)")
        case .planet: LocalizedStringResource("Small bright object", comment: "Lucky imaging target: a small bright object on a dark background (planet, distant light)")
        }
    }

    /// What the target is for, under the target choice: "Moon, landscape, large subjects".
    var shownHint: LocalizedStringResource {
        switch self {
        case .moon: LocalizedStringResource("Moon, landscape, large subjects", comment: "Lucky target Whole picture: what it is for")
        case .planet: LocalizedStringResource("Planet, distant light", comment: "Lucky target Small bright object: what it is for")
        }
    }

    /// The target inside a sentence, after "Lucky": "Lucky (whole picture)".
    var shownInline: LocalizedStringResource {
        switch self {
        case .moon: LocalizedStringResource("Lucky (whole picture)", comment: "Lucky mode with its target, inside a configuration summary")
        case .planet: LocalizedStringResource("Lucky (small bright object)", comment: "Lucky mode with its target, inside a configuration summary")
        }
    }
}

extension CaptureMode {
    var shownName: LocalizedStringResource {
        switch self {
        case .single: LocalizedStringResource("Single", comment: "Shooting mode: one photo per press")
        case .burst: LocalizedStringResource("Burst", comment: "Shooting mode: several photos per press")
        case .stack: LocalizedStringResource("Stack", comment: "Shooting mode: photos combined into one")
        case .video: LocalizedStringResource("Video", comment: "Shooting mode")
        case .lucky: LocalizedStringResource("Lucky", comment: "Shooting mode: lucky imaging (keeps the sharpest frames)")
        }
    }
}

extension PhotoDestination {
    var shownName: LocalizedStringResource {
        switch self {
        case .cameraPhone: LocalizedStringResource("Camera phone", comment: "Save photos on: the phone on the telescope")
        case .remote: LocalizedStringResource("Remote", comment: "Save photos on: the phone or iPad that controls the camera phone")
        case .both: LocalizedStringResource("Both", comment: "Save photos on: camera phone and remote")
        }
    }
}

extension ReviewSource {
    var shownName: LocalizedStringResource {
        switch self {
        // Short, so the row fits a 320 pt phone in every language (operator 2026-12-25: the review tabs overlapped).
        case .recent: LocalizedStringResource("Recent", comment: "Review: photos from the last 24 hours")
        case .album: LocalizedStringResource("justScope", comment: "Review tab: the app's own album in Photos (product name)")
        case .library: LocalizedStringResource("All", comment: "Review tab: the whole photo library (short for all photos)")
        }
    }
}

extension TapAction {
    var shownName: LocalizedStringResource {
        switch self {
        case .focusAndExposure: LocalizedStringResource("Focus + exposure", comment: "What a tap on the picture sets")
        case .focusOnly: LocalizedStringResource("Focus only", comment: "What a tap on the picture sets")
        case .exposureOnly: LocalizedStringResource("Exposure only", comment: "What a tap on the picture sets")
        }
    }
}

// Lines built from several settings. The English `summary` beside each stays as it is for the log.

extension SavedCameraSettings {
    /// The camera settings of a configuration, in the phone's language and number format (Setups list).
    var shownSummary: String {
        var parts = [String(localized: "zoom \(ShownNumber.fixed(zoom, decimals: 2))", comment: "Configuration summary")]
        parts.append(lockedLensPosition.map { String(localized: "focus locked \(ShownNumber.fixed(Double($0), decimals: 3))", comment: "Configuration summary") }
                     ?? String(localized: "focus auto", comment: "Configuration summary"))
        if let d = manualDuration, let i = manualISO {
            parts.append(String(localized: "exposure manual 1/\(ShownNumber.fixed(1 / d, decimals: 0)) s ISO \(Int(i.rounded()))", comment: "Configuration summary"))
        } else {
            parts.append(exposureLocked == true ? String(localized: "exposure auto, locked", comment: "Configuration summary")
                                                : String(localized: "exposure auto", comment: "Configuration summary"))
        }
        parts.append(String(localized: "bias \(ShownNumber.fixed(Double(exposureBias), decimals: 1))", comment: "Configuration summary: exposure compensation"))
        parts.append(whiteBalance == .auto ? String(localized: "WB auto", comment: "Configuration summary: white balance")
                     : String(localized: "WB \(whiteBalance.shownName) \(Int(temperature.rounded())) K tint \(Int(tint.rounded()))", comment: "Configuration summary: white balance"))
        parts.append(raw ? String(localized: "RAW on", comment: "Configuration summary") : String(localized: "RAW off", comment: "Configuration summary"))
        // Lucky with its target: "mode Lucky (whole picture)" (E30).
        let modeName = captureMode == .lucky ? (luckyTarget ?? .moon).shownInline : captureMode.shownName
        var mode = String(localized: "mode \(modeName)", comment: "Configuration summary: shooting mode")
        if captureMode == .stack, let frames = stackFrames { mode += " " + String(localized: "\(frames) frames", comment: "Configuration summary: Stack frame count") }
        parts.append(mode)
        parts.append(armed == true ? String(localized: "trigger \(motionTrigger.shownName) armed", comment: "Configuration summary: motion trigger")
                     : String(localized: "trigger \(motionTrigger.shownName)", comment: "Configuration summary: motion trigger"))
        parts.append(String(localized: "tap \((tapAction ?? .focusAndExposure).shownName)", comment: "Configuration summary: what a tap sets"))
        parts.append(burst.keepsAll ? String(localized: "burst \(burst.shots) keep all", comment: "Configuration summary")
                     : String(localized: "burst \(burst.shots) keep \(burst.keep)", comment: "Configuration summary"))
        parts.append(fastShutter == true ? String(localized: "fast shutter on", comment: "Configuration summary")
                     : String(localized: "fast shutter off", comment: "Configuration summary"))
        parts.append(shutterLimit == nil ? String(localized: "shutter limit Any", comment: "Configuration summary: slowest auto shutter, no limit")
                     : String(localized: "shutter limit \(ShutterLimit.label(shutterLimit))", comment: "Configuration summary: slowest auto shutter"))
        if aspectRatio != nil {
            parts.append(String(localized: "photos \(AspectRatio.from(aspectRatio).shownName)", comment: "Configuration summary: photos' aspect ratio, e.g. photos 16:9"))
        }
        return parts.joined(separator: ", ")
    }
}

extension AspectRatio {
    /// On screen: the ratio as numbers ("16:9", the same in every language), or "Eyepiece square" / "Auto" in the
    /// phone's language.
    var shownName: String {
        switch self {
        case .eyepieceSquare: return String(localized: "Eyepiece square", comment: "Photos' aspect ratio: a square around the eyepiece's round picture")
        case .auto: return String(localized: "aspect.auto", defaultValue: "Auto",
                                  comment: "Photos' aspect ratio, Scope's default: Eyepiece square while the eyepiece circle shows, the whole picture when zoomed in (Czech: adverb, as the operator chose)")
        default: return rawValue
        }
    }
}

extension CameraConfiguration {
    /// `summary` on screen, in the camera phone's language (sent to the remote as text, like the English one was).
    var shownSummary: String {
        var parts = [camera.shownSummary]
        parts.append(picture.isNeutral ? String(localized: "picture neutral", comment: "Configuration summary")
                     : String(localized: "picture adjusted", comment: "Configuration summary"))
        parts.append(repeatSettings.enabled ? String(localized: "Repeat every \(repeatSettings.interval) s", comment: "Configuration summary")
                     : String(localized: "Repeat off", comment: "Configuration summary"))
        if camera.captureMode == .video {
            parts.append(stabilizeVideo ? String(localized: "stabilize on", comment: "Configuration summary: video stabilizing")
                         : String(localized: "stabilize off", comment: "Configuration summary: video stabilizing"))
        }
        parts.append(viewEnhanced ? String(localized: "view Enhanced", comment: "Configuration summary: live view")
                     : String(localized: "view Original", comment: "Configuration summary: live view"))
        if nightMode { parts.append(String(localized: "night mode", comment: "Configuration summary")) }
        if let timer {
            let label = timer == CameraModel.steadyDelay ? String(localized: "Steady", comment: "Timer: wait until the phone is steady")
                : timer == 0 ? String(localized: "off", comment: "Timer off") : String(localized: "\(timer) s", comment: "Timer seconds")
            parts.append(String(localized: "timer \(label)", comment: "Configuration summary: shutter timer"))
        }
        return parts.joined(separator: ", ")
    }
}

extension SetupsState {
    /// A setting name from `changedItems` (English, from the camera phone) on screen; an unknown one as it is.
    static func shownItem(_ item: String) -> String {
        switch item {
        case "armed": String(localized: "armed", comment: "Setting changed since the configuration was loaded")
        case "burst": String(localized: "burst", comment: "Setting changed since the configuration was loaded")
        case "Enhanced/Original": String(localized: "Enhanced/Original", comment: "Setting changed since the configuration was loaded")
        case "EV": String(localized: "EV", comment: "Setting changed since the configuration was loaded")
        case "exposure lock": String(localized: "exposure lock", comment: "Setting changed since the configuration was loaded")
        case "exposure": String(localized: "exposure", comment: "Setting changed since the configuration was loaded")
        case "fast shutter": String(localized: "fast shutter", comment: "Setting changed since the configuration was loaded")
        case "focus": String(localized: "focus", comment: "Setting changed since the configuration was loaded")
        case "high-speed burst": String(localized: "high-speed burst", comment: "Setting changed since the configuration was loaded")
        case "Lucky target": String(localized: "Lucky target", comment: "Setting changed since the configuration was loaded")
        case "mode": String(localized: "mode", comment: "Setting changed since the configuration was loaded")
        case "night mode": String(localized: "night mode", comment: "Setting changed since the configuration was loaded")
        case "picture adjustments": String(localized: "picture adjustments", comment: "Setting changed since the configuration was loaded")
        case "pre-capture": String(localized: "pre-capture", comment: "Setting changed since the configuration was loaded")
        case "RAW": String(localized: "RAW", comment: "Setting changed since the configuration was loaded")
        case "Repeat": String(localized: "Repeat", comment: "Setting changed since the configuration was loaded")
        case "shutter limit": String(localized: "shutter limit", comment: "Setting changed since the configuration was loaded")
        case "stabilize video": String(localized: "stabilize video", comment: "Setting changed since the configuration was loaded")
        case "stack frames": String(localized: "stack frames", comment: "Setting changed since the configuration was loaded")
        case "tap": String(localized: "tap", comment: "Setting changed since the configuration was loaded")
        case "timer": String(localized: "timer", comment: "Setting changed since the configuration was loaded")
        case "trigger": String(localized: "trigger", comment: "Setting changed since the configuration was loaded")
        case "white balance": String(localized: "white balance", comment: "Setting changed since the configuration was loaded")
        case "zoom": String(localized: "zoom", comment: "Setting changed since the configuration was loaded")
        default: item
        }
    }
}

extension ReadyMade {
    /// A ready-made configuration's name (ReadyMadeConfigurations.swift); nil for an unknown id (a newer phone's).
    static func localizedName(id: String) -> LocalizedStringResource? {
        switch id {
        // E23: in Scope the existing Action is shown as Birds in flight (design §3); No scope has its own Action.
        case "action": LocalizedStringResource("Birds in flight", comment: "Ready-made configuration name (Scope mode): birds and other fast subjects through the scope (burst, fast shutter)")
        case "moon": LocalizedStringResource("Moon", comment: "Ready-made configuration name: lucky imaging of the Moon")
        case "planets": LocalizedStringResource("Planets", comment: "Ready-made configuration name: lucky imaging of planets")
        case "stars": LocalizedStringResource("Stars", comment: "Ready-made configuration name: long stack of the night sky")
        case "nightScene": LocalizedStringResource("Night scene", comment: "Ready-made configuration name: long stack of a landscape at night")
        case "meteors", "nsMeteors": LocalizedStringResource("Meteors", comment: "Ready-made configuration name: 1 s photos one after another for an hour, to catch meteors (shooting stars)")
        case "aurora", "nsAurora": LocalizedStringResource("Aurora", comment: "Ready-made configuration name: short night photos every 2 s for a timelapse of the northern lights")
        // E23 Scope / No scope scenes (ScopeScenes.swift).
        case "birds": LocalizedStringResource("Birds and wildlife", comment: "Ready-made configuration name (Scope mode): single photos of birds and animals through the scope, Steady timer")
        case "landscape", "nsLandscape": LocalizedStringResource("Landscape", comment: "Ready-made configuration name: distant scenery, focus at infinity")
        case "nsNight": LocalizedStringResource("Night", comment: "Ready-made configuration name (No scope mode): a short-shutter stack for night scenes without a scope")
        case "nsAction": LocalizedStringResource("Action", comment: "Ready-made configuration name: for moving subjects (burst, fast shutter)")
        case "nsPortrait": LocalizedStringResource("Portrait", comment: "Ready-made configuration name (No scope mode): people, on the telephoto lens")
        case "nsMacro": LocalizedStringResource("Close-up", comment: "Ready-made configuration name (No scope mode): small things photographed from close by")
        case "nsBacklit": LocalizedStringResource("Backlit", comment: "Ready-made configuration name (No scope mode): a subject with bright light behind it")
        default: nil
        }
    }

    /// In the phone's language.
    static func shownName(id: String) -> String? { localizedName(id: id)?.shown }

    /// In every language the app has, for recognising a ready-made name typed or sent back by a remote in another
    /// language.
    static func shownNames(id: String) -> [String] {
        guard let r = localizedName(id: id) else { return [] }
        return Bundle.main.localizations.filter { $0 != "Base" }.map { lang in
            var l = r
            l.locale = Locale(identifier: lang)
            return String(localized: l)
        }
    }
}

extension NamedConfiguration {
    /// The name on screen: a ready-made one in the phone's language, the user's own as typed.
    var shownName: String { ReadyMade.shownName(stored: name, readyMade: readyMade, localized: ReadyMade.shownName(id:)) }
}

extension SetupLibrary {
    /// A configuration's name on screen, by its stored name (the stored name itself when not found).
    func shownName(ofConfiguration name: String) -> String {
        configuration(named: name)?.shownName ?? name
    }

    /// Names a new or renamed configuration may not take (`except`: the one being renamed).
    func takenConfigurationNames(except: String?) -> [String] {
        let others = configurations.filter { $0.name != except }
        return ReadyMade.takenNames(stored: others.map(\.name), readyMade: others.map(\.readyMade), shownNames: ReadyMade.shownNames(id:))
    }
}

extension SetupsState.ConfigurationInfo {
    /// The name on screen, in this phone's language (the remote's own, not the camera phone's).
    var shownName: String { ReadyMade.shownName(stored: name, readyMade: readyMade, localized: ReadyMade.shownName(id:)) }
}

extension SetupsState {
    /// A configuration's name on screen by its stored name (as typed when not found: a framing's missing link).
    func shownName(ofConfiguration name: String) -> String {
        configurations.first { $0.name == name }?.shownName ?? name
    }

    /// The list in the order of the names shown (Czech names sort differently from the stored English ones).
    var shownConfigurations: [ConfigurationInfo] { SetupLibrary.sortedByName(configurations, \.shownName) }

    /// The full list in groups (E23): the camera phone's current mode first (always, so "Save current settings as new…"
    /// sits under it), the other mode when it has any; one group without a heading from an older camera phone.
    var shownConfigurationSections: [(mode: ScopeMode?, configs: [ConfigurationInfo])] {
        let all = shownConfigurations
        guard let raw = scopeMode else { return [(nil, all)] }
        let current = ScopeMode.from(raw)
        let mine = all.filter { ScopeMode.from($0.mode) == current }, other = all.filter { ScopeMode.from($0.mode) != current }
        return other.isEmpty ? [(current, mine)] : [(current, mine), (current.other, other)]
    }
}

extension SetupLibrary {
    /// A framing field's label on screen: a default label in the phone's language, a user's own as typed.
    static func shownLabel(_ label: String, index i: Int) -> String {
        guard defaultLabels.indices.contains(i), label == defaultLabels[i] else { return label }
        return shownDefaultLabels[i]
    }

    /// `defaultLabels` in the phone's language (same order).
    static var shownDefaultLabels: [String] {
        [String(localized: "Scope", comment: "Framing field: the telescope or spotting scope"),
         String(localized: "Eyepiece", comment: "Framing field"),
         String(localized: "Magnification", comment: "Framing field"),
         String(localized: "Adapter", comment: "Framing field: the phone adapter on the eyepiece"),
         String(localized: "Notes", comment: "Framing field")]
    }
}

// Screen texts of types whose files the Mac checks compile on their own (Tools/AstroMeasurements): kept here so those
// files need nothing from this one.

extension FocusReading {
    /// `text` on screen, in the phone's language and number format.
    var shownText: LocalizedStringResource {
        func n(_ v: Double) -> String { ShownNumber.fixed(v, decimals: v < 10 ? 1 : 0) }
        if let starSize {
            return "Focus \(n(score)) · best \(n(best)) · star \(ShownNumber.fixed(starSize, decimals: 1)) px"
        }
        return "Focus \(n(score)) · best \(n(best))"
    }

    /// The numbers only ("1124 · 1124"), where the words do not fit beside the loupe's position box (Czech on a 320 pt
    /// phone: "Ostrost 1124 · nejlepší 1124" was 210 pt and lay over the box; build 13 layout matrix, IOS-CAM-STATE-LOUPE).
    var shortText: String {
        func n(_ v: Double) -> String { ShownNumber.fixed(v, decimals: v < 10 ? 1 : 0) }
        return starSize.map { "\(n(score)) · \(n(best)) · \(ShownNumber.fixed($0, decimals: 1)) px" } ?? "\(n(score)) · \(n(best))"
    }
}

extension FocusHint {
    /// The scope focus helper's hint on screen (the raw value stays English: it is logged and sent over the link).
    var shownName: LocalizedStringResource {
        switch self {
        case .starting: LocalizedStringResource("Turn the focus slowly", comment: "Scope focus helper hint: the user turns the scope's focus knob")
        case .sharper: LocalizedStringResource("Sharper – keep turning", comment: "Scope focus helper hint")
        case .worse: LocalizedStringResource("Getting worse – turn the other way", comment: "Scope focus helper hint")
        case .pastBest: LocalizedStringResource("Past best – turn back", comment: "Scope focus helper hint")
        case .atBest: LocalizedStringResource("At best – stop here", comment: "Scope focus helper hint")
        }
    }
}

extension FocusHelperReading {
    /// `numbers` for VoiceOver, in the phone's language and number format.
    var shownNumbers: LocalizedStringResource {
        func n(_ v: Double) -> String { ShownNumber.fixed(v, decimals: v < 10 ? 1 : 0) }
        switch (best > 0, starSize) {
        case (true, let star?): return "Focus \(n(score)) · best \(n(best)) · star \(ShownNumber.fixed(star, decimals: 1)) px"
        case (true, nil): return "Focus \(n(score)) · best \(n(best))"
        case (false, let star?): return "Focus \(n(score)) · star \(ShownNumber.fixed(star, decimals: 1)) px"
        case (false, nil): return "Focus \(n(score))"
        }
    }

}

extension DarkFrameInfo {
    /// The same on screen, in the phone's language and number format (`summary` stays English for the log).
    var shownSummary: LocalizedStringResource {
        let shutter = exposureSeconds >= 1 ? "\(ShownNumber.fixed(exposureSeconds, decimals: 0)) s"
            : "1/\(ShownNumber.fixed(1 / exposureSeconds, decimals: 0)) s"
        return LocalizedStringResource("\(shutter) ISO \(Int(iso.rounded())), \(frames) frames, \(hotPixels) hot pixels",
                                       comment: "Kept dark frames: shutter, ISO, frame count, hot pixel count")
    }

}
