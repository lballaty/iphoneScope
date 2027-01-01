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
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate 2 fixes): badgePlace: with the level line on, the "!" goes to the first of top right, top left, middle right clear of it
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

    /// No scope's level line (LevelIndicator, ScopeModeSwitch.swift): 46 + 18 + 10 + 18 + 46 = 138 pt, turned by the
    /// phone's roll about the picture's middle, with the tilt reading ("6.5° down", a chip about 75 pt wide) 18 pt under
    /// it. Whatever the roll and the language, all of it lies within this radius of the picture's middle.
    static let levelClearRadius: CGFloat = 72

    /// The "!" button's 44 pt square around a center.
    static func badgeRect(_ center: CGPoint) -> CGRect { CGRect(x: center.x - 22, y: center.y - 22, width: 44, height: 44) }

    /// Whether a badge square stays clear of the level line's circle around the picture's middle.
    static func clearOfLevel(_ badge: CGRect, picture: CGRect) -> Bool {
        let c = CGPoint(x: picture.midX, y: picture.midY)
        let dx = max(badge.minX - c.x, 0, c.x - badge.maxX)
        let dy = max(badge.minY - c.y, 0, c.y - badge.maxY)
        return dx * dx + dy * dy >= levelClearRadius * levelClearRadius
    }

    /// Where the "!" goes: top right under the histogram; with the level line on, the first of top right, top left and
    /// middle right that is clear of it. Build 13 gate 2027-01-01 (iPhone 12, 320 × 693 pt, exposure warnings on): under a
    /// 71 pt histogram the badge came down to [205,217 44x44] on a 187 × 249 pt picture, over the level line
    /// [91,252 137x11]. The top left is free there (the histogram is on the right); its 44 pt square sits flush with the
    /// picture's left edge, clear of the yellow "AE/AF LOCK" label at the top middle. nil place: nowhere is clear (a
    /// picture too small for both), the top right is used and the caller logs it.
    static func badgePlace(picture: CGRect, histogramHeight: CGFloat, levelShown: Bool) -> (center: CGPoint, place: String?) {
        let topRight = badgeCenter(picture: picture, histogramHeight: histogramHeight)
        guard levelShown else { return (topRight, "top right") }
        let candidates: [(CGPoint, String)] = [
            (topRight, "top right"),
            (CGPoint(x: picture.minX + 22, y: picture.minY + 26), "top left"),
            (CGPoint(x: picture.maxX - 26, y: picture.midY), "middle right"),
        ]
        for (center, name) in candidates where picture.contains(badgeRect(center)) && clearOfLevel(badgeRect(center), picture: picture) {
            return (center, name)
        }
        return (topRight, nil)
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
