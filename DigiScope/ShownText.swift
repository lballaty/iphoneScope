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
        case .low: LocalizedStringResource("Low", comment: "Haze filter level")
        case .high: LocalizedStringResource("High", comment: "Haze filter level")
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
        case .low: LocalizedStringResource("Low", comment: "Motion trigger sensitivity")
        case .medium: LocalizedStringResource("Med", comment: "Motion trigger sensitivity: medium (short, fits a segmented control)")
        case .high: LocalizedStringResource("High", comment: "Motion trigger sensitivity")
        }
    }
}

extension LuckyImaging.Target {
    var shownName: LocalizedStringResource {
        switch self {
        case .moon: LocalizedStringResource("Moon", comment: "Lucky imaging target")
        case .planet: LocalizedStringResource("Planet", comment: "Lucky imaging target")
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
        case .recent: LocalizedStringResource("Recent", comment: "Review: photos from the last 24 hours")
        case .album: LocalizedStringResource("justScope album", comment: "Review: the app's own album in Photos")
        case .library: LocalizedStringResource("All photos", comment: "Review: the whole photo library")
        }
    }
}
