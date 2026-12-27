//
// File: DigiScope/Tips.swift
// Description: The "!" tips (plan E16, operator 2026-12-27): when one applies, a small "!" shows on the live picture;
//              a tap shows one short tip. Three tips, the most urgent first:
//                shake:      the picture is shaking (camera phone's shake dot) → use Steady or the remote;
//                highlights: over 2 % of the camera's brightness grid is blown out →
//                            exposure warnings / turn the brightness down;
//                dark:       Single mode in a dark scene (auto exposure at ISO 1600 or more, or a picture darker than
//                            12 % on average) → try Stack.
//              Never in mounting mode, while the screen is dark, while shooting, or in Video. A condition must hold for
//              3 s before the "!" shows (no flicker), and it goes when it no longer applies. Each tip can be turned
//              off from its own card ("Don't show this tip"), and all of them with ⋯ → Screen and power → Tips.
//              Pure (Foundation only), so Tools/Tips/TipsCheck builds and checks it on a Mac. Same rules as Android
//              (Tips.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16)
// Created: 2026-12-27
//

import Foundation

enum Tip: String, CaseIterable, Codable {
    case shake, highlights, dark
}

/// What the tips look at, from whichever phone shows them.
struct TipInputs: Equatable {
    var singleMode: Bool
    var videoMode = false
    var mounting = false
    var screenDark = false
    var busy = false
    var autoExposure = true
    var iso: Float = 100
    /// Mean at the last threshold change, or nil before the first measurement.
    var meanBrightness: Double?
    /// Fraction of clipped samples at the last threshold change.
    var clippedFraction: Double?
    var shaking = false

    var excluded: Bool { mounting || screenDark || busy || videoMode }
}

enum Tips {
    /// Keep the entire 44 pt hit target below the histogram, including its clipping label.
    static func badgeCenter(picture: CGRect, histogramHeight: CGFloat) -> CGPoint {
        let top = histogramHeight > 0 ? max(picture.minY, 8 + histogramHeight) : picture.minY
        return CGPoint(x: picture.maxX - 26, y: top + 26)
    }

    static let enabledKey = "tipsEnabled"
    static let offKey = "tipsTurnedOff"
    /// A condition must hold this long before the "!" shows.
    static let holdSeconds = 3.0
    static let darkISO: Float = 1600
    static let darkMean = 0.12
    static let clippedShare = 0.02

    /// Only the two threshold decisions affect tips. Keep the two measurements together.
    static func lightChanged(from old: PictureChecks.Light?, to new: PictureChecks.Light) -> Bool {
        guard let old else { return true }
        return (old.mean < darkMean) != (new.mean < darkMean)
            || (old.clipped > clippedShare) != (new.clipped > clippedShare)
    }

    /// The tip that applies now, most urgent first, leaving out the ones turned off; nil when none or tips are off.
    static func applicable(_ s: TipInputs, enabled: Bool, off: Set<Tip>) -> Tip? {
        guard enabled, !s.excluded else { return nil }
        var list: [Tip] = []
        if s.shaking { list.append(.shake) }
        if let c = s.clippedFraction, c > clippedShare { list.append(.highlights) }
        if s.singleMode && s.autoExposure && (s.iso >= darkISO || (s.meanBrightness ?? 1) < darkMean) { list.append(.dark) }
        return list.first { !off.contains($0) }
    }

    /// Average brightness from a histogram (bins dark → bright, any scale); nil for an empty one.
    static func meanBrightness(histogram h: [Float]) -> Double? {
        let total = h.reduce(0, +)
        guard total > 0, h.count > 1 else { return nil }
        let sum = h.enumerated().reduce(0.0) { $0 + Double($1.element) * Double($1.offset) / Double(h.count - 1) }
        return sum / Double(total)
    }

    /// The turned-off tips from their stored form ("shake,dark"); unknown names are dropped.
    static func off(from stored: String) -> Set<Tip> {
        Set(stored.split(separator: ",").compactMap { Tip(rawValue: String($0)) })
    }

    static func stored(_ off: Set<Tip>) -> String { off.map(\.rawValue).sorted().joined(separator: ",") }

    /// Debounce: the tip to show given what applies now and since when it has applied. `candidate`/`since` are the
    /// caller's state; returns the tip to show (nil until it has held `holdSeconds`) and the new state.
    static func settle(now: Date, applies: Tip?, candidate: Tip?, since: Date?) -> (shown: Tip?, candidate: Tip?, since: Date?) {
        guard let applies else { return (nil, nil, nil) }
        if applies == candidate, let since {
            return (now.timeIntervalSince(since) >= holdSeconds ? applies : nil, applies, since)
        }
        return (nil, applies, now)
    }
}
