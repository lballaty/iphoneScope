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
// Last Updated By: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
//

import Foundation

/// Every hold of the design. Never the shutter.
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
