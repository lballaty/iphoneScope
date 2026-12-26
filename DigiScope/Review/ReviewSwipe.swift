//
// File: DigiScope/Review/ReviewSwipe.swift
// Description: When a swipe on the fitted photo in Review moves to the next or previous photo, and how far the photo
//              follows the finger (operator 2026-12-26: "doesn't allow scrolling through photos in full size screen by
//              swiping left or right"). Pure CoreGraphics, tested on a Mac (Tools/ReviewMeasurements/ReviewSwipeCheck);
//              ReviewPhotoView.swift reads the finger.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, review-swipe)
// Created: 2026-12-26
//

import CoreGraphics

/// Swiping between photos in the fitted view: a mostly sideways swipe of at least `distance` (or a quick flick that
/// would carry that far) moves one photo, left for the next, right for the previous.
enum ReviewSwipe {
    static let distance: CGFloat = 50
    static let flickDistance: CGFloat = 120

    /// −1 previous, +1 next, 0 no move.
    static func step(translation t: CGSize, predicted p: CGSize) -> Int {
        guard abs(t.width) > abs(t.height) * 1.5 else { return 0 }
        let reach = abs(t.width) >= distance ? t.width : (abs(p.width) >= flickDistance && p.width * t.width > 0 ? p.width : 0)
        return reach < 0 ? 1 : (reach > 0 ? -1 : 0)
    }

    /// How far the photo follows the finger: only for a sideways drag, and held back at the first or last photo.
    static func follow(_ t: CGSize, atFirst: Bool, atLast: Bool) -> CGFloat {
        guard abs(t.width) > abs(t.height) else { return 0 }
        let blocked = (t.width > 0 && atFirst) || (t.width < 0 && atLast)
        return blocked ? t.width * 0.25 : t.width
    }
}
