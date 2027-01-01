//
// File: DigiScope/PressAndHold.swift
// Description: The pure rules of the press-and-hold shortcuts (Design/Press-And-Hold.md, the same as Android's):
//              the holds and their log names (`hold.<name>`), the 0.5 s duration, the tap that follows a hold is
//              swallowed (HoldTapGate), each hold's one-time hint (HoldHints: once per hold, remembered), and what a
//              hold resets (HoldReset: a tab to automatic, a slider to its default). Foundation only, so
//              Tools/PinchControls/HoldRulesCheck builds and checks it on a Mac. The views and haptics are in
//              PressAndHoldViews.swift.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-25
// Last Updated By: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes):
//               part 2 rules: what the live-picture hold locks (HoldAEAF), the last-photo menu's target and delete rule,
//               the quick-choice pin/unpin
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter's hold opens the presets (HoldAction.presets) and its release never takes a
//               photo (ShutterHold)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate4): LateHoldRule, a tap delivered late by a busy main thread is not a hold
//

import Foundation

/// A hold is judged by when the finger really came down and went up (the touches' own timestamps), not by when the
/// busy main thread got to them. Build 13 gate round 4 (2027-01-01 17:47:50–53, iPhone 12, thermal serious): the main
/// thread was blocked about 1.1 s during a photo ([MAIN_STALL] 1113 ms); the second tap of a double tap on the
/// shutter, 58 ms long by its timestamps, was handled 2.8 s after it came down, SwiftUI's 0.5 s hold fired at once
/// ("hold.presets: triggered by hold" before "touch trace: tap … 58 ms"), the preset list opened over the panel and
/// the next steps' tab taps fell on it.
enum LateHoldRule {
    /// A touch handed to the app more than this after it came down was delivered late (main thread busy).
    static let lateDelivery: TimeInterval = 0.25
    /// How long to wait for the release that is already queued behind a late touch.
    static let waitForRelease: TimeInterval = 0.3

    enum Verdict: Equatable { case hold, tap, undecided }

    /// `down`/`up`: the touch's timestamps (up nil: not released yet); `delivered`: when the app got the touch-down;
    /// `now`: when the hold was recognised. All on one clock (seconds since boot).
    static func judge(down: TimeInterval, delivered: TimeInterval, up: TimeInterval?, now: TimeInterval) -> Verdict {
        if let up { return up - down >= HoldTiming.minimumDuration ? .hold : .tap }
        guard delivered - down > lateDelivery else { return .hold }
        return now - delivered < waitForRelease ? .undecided : .hold
    }
}

/// Every hold of the design. The shutter's only hold is `presets`, which opens a list and never takes a photo.
enum HoldAction: String, CaseIterable, Codable {
    /// Review grid: a hold on a thumbnail starts select mode (Design/Review-Select-And-Filter.md).
    case reviewSelect
    /// Review single photo: setup details while held.
    case reviewDetails
    /// Live picture: AE/AF lock at that point.
    case livePicture
    /// Last-photo thumbnail: Delete / Flag / Reject / Share menu.
    case lastPhoto
    /// A panel tab (Focus, Exposure, Colour): that tab back to automatic.
    case tab
    /// A slider or EV: back to its default.
    case slider
    /// The 1× zoom button: Fit to eyepiece.
    case zoomOne
    /// The Settings button: the full Settings list.
    case settings
    /// An item of the Settings quick choice: pin / unpin.
    case quickPin
    /// The ⋯ button: Night mode on/off.
    case more
    /// The shutter: the preset list (pinned, ready-made, recent configurations; operator 2026-12-26). Never a photo.
    case presets

    /// The log name: `hold.<name>`.
    var logName: String { "hold.\(rawValue)" }
}

enum HoldTiming {
    /// A hold triggers after this long (design: 0.5 s).
    static let minimumDuration: TimeInterval = 0.5
    /// A tap ending within this time after a hold fired belongs to the hold (the finger lifting) and is swallowed.
    static let swallowAfter: TimeInterval = 1.0
}

/// The tap that ends a hold must not also do the tap's action (a Button fires on release even after a hold).
struct HoldTapGate {
    private var firedAt: [String: Date] = [:]

    mutating func fired(_ key: String, at now: Date) { firedAt[key] = now }

    /// True when a tap on `key` should act; false (and forgets the hold) when it is the hold's own release.
    mutating func tapAllowed(_ key: String, at now: Date) -> Bool {
        guard let t = firedAt[key] else { return true }
        firedAt[key] = nil
        return now.timeIntervalSince(t) > HoldTiming.swallowAfter
    }
}

/// One-time hints: "Tip: hold … to …", shown the first time each hold is possible, once, dismissable.
struct HoldHints: Equatable {
    static let storageKey = "holdHintsShown.v1"
    private(set) var shown: Set<String> = []

    init(stored: String? = nil) {
        shown = Set((stored ?? "").split(separator: ",").map(String.init).filter { HoldAction(rawValue: $0) != nil })
    }

    /// The text to store.
    var stored: String { shown.sorted().joined(separator: ",") }

    func shouldShow(_ a: HoldAction) -> Bool { !shown.contains(a.rawValue) }

    /// Marks it shown (on display or on dismiss); returns false if it was already.
    @discardableResult mutating func markShown(_ a: HoldAction) -> Bool { shown.insert(a.rawValue).inserted }

    /// The first hint still to show among the holds possible on the screen now (one at a time, in this order).
    func next(among possible: [HoldAction]) -> HoldAction? { possible.first(where: shouldShow) }
}

/// One step of a reset (the panel turns each into the camera command; the same commands go over the remote link).
enum HoldResetStep: Equatable {
    /// Focus back to continuous AF.
    case autoFocus
    case scopeFocusOff
    /// Unlock AE (only sent when it is locked: the command toggles).
    case unlockExposure
    case autoExposure
    case exposureBiasZero
    /// "Slowest" back to Any.
    case shutterLimitAny
    case autoWhiteBalance
    /// Every picture adjustment back to its default.
    case pictureDefaults
    /// One picture adjustment (its English slider name) back to its default.
    case pictureField(String)
}

/// What a hold on a tab or a slider resets (Design/Press-And-Hold.md, the first four).
enum HoldReset {
    /// The panel's tabs by their saved raw values (ControlPanel.Tab).
    static func steps(tab: String, exposureLocked: Bool, scopeFocusOn: Bool) -> [HoldResetStep]? {
        switch tab {
        case "Focus":
            return [.autoFocus] + (scopeFocusOn ? [.scopeFocusOff] : [])
        case "Expo":
            // Unlock first: Auto exposure after it, so the toggle cannot lock it again.
            return (exposureLocked ? [.unlockExposure] : []) + [.autoExposure, .exposureBiasZero, .shutterLimitAny]
        case "Colour":
            return [.autoWhiteBalance, .pictureDefaults]
        default:
            // Zoom and Shoot: no hold.
            return nil
        }
    }

    /// The default a hold on a slider (by its English title) returns to; nil: that slider has no hold.
    static func sliderDefault(_ title: String) -> HoldResetStep? {
        switch title {
        case "Focus": return .autoFocus
        case "Shutter", "ISO": return .autoExposure
        case "EV": return .exposureBiasZero
        case "Temp", "Tint": return .autoWhiteBalance
        case "Detail", "Contrast", "Shadows", "Highlights", "Edge protection": return .pictureField(title)
        default: return nil
        }
    }

    /// The message after a tab hold ("Focus set to automatic").
    static func tabMessageKey(_ tab: String) -> String { "\(tab) set to automatic" }
}

// MARK: - Part 2: live picture, last photo, quick choice (2026-12-25, iphone-holds-themes)

/// What a hold on the live picture locks (AE/AF lock at that point, as Apple's Camera app). In manual focus or manual
/// exposure only the automatic one is locked, and the message says so; the scope focus helper holds the lens itself.
enum HoldLockPlan: String, Codable, Equatable {
    case both
    /// Exposure is manual: focus only.
    case focusOnly
    /// Focus is manual (or held by the focus helper): exposure only.
    case exposureOnly
    /// Both are set by hand: nothing to lock.
    case none

    /// The yellow label over the picture while the lock holds (nil: none).
    var label: String? {
        switch self {
        case .both: return "AE/AF LOCK"
        case .focusOnly: return "AF LOCK"
        case .exposureOnly: return "AE LOCK"
        case .none: return nil
        }
    }
}

enum HoldAEAF {
    static func plan(manualFocus: Bool, manualExposure: Bool, focusHelper: Bool) -> HoldLockPlan {
        let focusAuto = !manualFocus && !focusHelper
        switch (focusAuto, !manualExposure) {
        case (true, true): return .both
        case (true, false): return .focusOnly
        case (false, true): return .exposureOnly
        case (false, false): return .none
        }
    }
}

/// The last-photo hold's menu (Design/Press-And-Hold.md; controller conditions 2026-12-25: justScope photos only,
/// a confirmation, deleted photos go to Recently Deleted, device tests delete only their own captures).
enum LastPhotoAction: String, Codable, CaseIterable, Equatable {
    case delete, flag, reject, share
}

enum LastPhotoRules {
    /// Whether the newest photo may be deleted from the hold's menu: only a justScope photo; in test mode only one the
    /// test itself took (its id on the test-photo record).
    static func deleteAllowed(isAppPhoto: Bool, testMode: Bool, recordedByTest: Bool) -> Bool {
        isAppPhoto && (!testMode || recordedByTest)
    }

    /// The photo the menu acts on: the newest of justScope's own (ids newest first, filtered to the app's albums).
    static func target(newestFirst ids: [String], appIDs: Set<String>) -> String? {
        ids.first(where: appIDs.contains)
    }

    /// Where the remote's hold menu acts: on the camera phone's newest photo while the camera keeps its photos (Save
    /// photos on: Camera phone or Both), on this device's own copy when it keeps none (Remote). Mac remote device run
    /// 2026-12-26 08:13: with Remote, Flag went to the iPhone 12's newest photo, an older one than the slot showed
    /// (the shown photo was saved on the Mac only and deleted on the camera after the hashes matched), so Delete…
    /// would have deleted a different photo.
    static func remoteActsHere(cameraKeepsPhotos: Bool) -> Bool { !cameraKeepsPhotos }
}

/// A hold on an item of the Settings quick choice: pin or unpin it (five at most, as the Settings screen's pins).
enum HoldQuickPin {
    /// (pin: true to pin), or nil when it cannot be pinned (five are pinned already).
    static func change(_ name: String, pinned: [String], max: Int = 5) -> Bool? {
        if pinned.contains(name) { return false }
        return pinned.count < max ? true : nil
    }
}

// MARK: - The shutter's hold: presets (2026-12-26, presethold)

/// The shutter's hold opens the preset list; the press that opened it must never also take a photo, even when the
/// finger stays down longer than HoldTapGate's window (the shutter is the one control where a stray tap costs a shot).
enum ShutterHold {
    /// Whether a shutter tap takes a photo: not when a hold fired during this press, and not while the list is open.
    static func tapTakesPhoto(holdFiredThisPress: Bool, listOpen: Bool) -> Bool { !holdFiredThisPress && !listOpen }

    /// Whether the hold is offered: a camera phone that has saved settings, not in mounting mode (the shutter is off).
    static func offered(hasSetups: Bool, mounting: Bool) -> Bool { hasSetups && !mounting }
}
