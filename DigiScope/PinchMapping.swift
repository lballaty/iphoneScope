//
// File: DigiScope/PinchMapping.swift
// Description: What a pinch on the live picture does (operator 2026-12-18: "zoom should work with pinch and unpinch
//              of two fingers and focus should work with a pinch and unpinch of three fingers"). Two fingers: the zoom
//              follows the spread of the fingers, as in the Camera app (spread twice as wide = twice the zoom), between
//              1x and the camera's maximum. Three fingers: the lens moves by a fixed share of its range per doubling of
//              the spread, spreading = focusing farther (towards infinity), pinching = nearer, in fine steps for a
//              scope. Pure Foundation, tested on a Mac (Tools/PinchControls/PinchMappingCheck); PinchGestures.swift
//              reads the fingers and sends the results as the same commands the sliders send.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-18)
// Created: 2026-12-18
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb):
//               PinchTapGuard: a tap from fingers lifting at the end of a pinch is ignored
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): zoom down to minZoom (0.5× in No scope, E23)
//

import CoreGraphics
import Foundation
import QuartzCore
import os

enum PinchMapping {
    /// Lens travel (of its 0...1 range) per doubling (or halving) of the fingers' spread. 0.08 moved too little to see
    /// (iPhone 13, 2026-12-18 14:15: a full spread moved the lens 0.000 → 0.098 and the operator saw no change).
    static let lensPerDoubling = 0.25
    /// The fingers must spread or close by this share before a pinch counts (a resting hand does nothing).
    static let startThreshold = 0.06

    enum Kind: String { case zoom, focus }

    /// Two fingers zoom; three (or more) focus.
    static func kind(fingers: Int) -> Kind? {
        switch fingers {
        case 2: return .zoom
        case 3...: return .focus
        default: return nil
        }
    }

    /// How far the fingers are spread: their mean distance from their centre (points).
    static func spread(_ points: [CGPoint]) -> CGFloat {
        guard points.count >= 2 else { return 0 }
        let cx = points.map(\.x).reduce(0, +) / CGFloat(points.count)
        let cy = points.map(\.y).reduce(0, +) / CGFloat(points.count)
        return points.map { hypot($0.x - cx, $0.y - cy) }.reduce(0, +) / CGFloat(points.count)
    }

    /// The pinch has started once the spread changed by more than the threshold either way.
    static func started(scale: Double) -> Bool { abs(scale - 1) > startThreshold }

    /// `minZoom`: 0.5 in No scope with an ultra wide (E23), else 1.
    static func zoom(start: Double, scale: Double, maxZoom: Double, minZoom: Double = 1) -> Double {
        guard scale > 0, scale.isFinite else { return start }
        let low = min(max(minZoom, 0.1), 1)
        return min(max(start * scale, low), max(maxZoom, 1))
    }

    static func lens(start: Double, scale: Double) -> Double {
        guard scale > 0, scale.isFinite else { return start }
        return min(max(start + log2(scale) * lensPerDoubling, 0), 1)
    }
}

/// A tap on the picture that comes from fingers lifting at the end of a pinch is not a tap: it focused at the lifted
/// finger's spot (iPhone 13 outdoors 2026-12-26 16:16:34: a pinch zoom 1.89 → 8.04 ended, 0.12 s later "tap 211,665,
/// 2 fingers" autofocused at the photo's bottom edge and locked the lens at 0.204, and every later photo used that
/// focus). The window's pinch recognizer notes every moment two or more fingers are down; a tap within `window` of
/// that is ignored and logged.
enum PinchTapGuard {
    static let window: TimeInterval = 0.5
    private static let last = OSAllocatedUnfairLock<TimeInterval>(initialState: -.infinity)
    private static var lastMultiTouch: TimeInterval {
        get { last.withLock { $0 } }
        set { last.withLock { $0 = newValue } }
    }

    static func noteMultiTouch(at now: TimeInterval = CACurrentMediaTime()) { lastMultiTouch = now }

    /// Why this tap is ignored (nil: it is a real tap).
    static func ignoreReason(at now: TimeInterval = CACurrentMediaTime()) -> String? {
        let since = now - lastMultiTouch
        guard since >= 0, since < window else { return nil }
        return String(format: "two or more fingers were on the screen %.2f s before (the end of a pinch)", since)
    }

    /// Test seam: forget the last multi-finger touch.
    static func reset() { lastMultiTouch = -.infinity }
}
