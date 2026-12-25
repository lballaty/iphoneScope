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
//

import CoreGraphics
import Foundation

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

    static func zoom(start: Double, scale: Double, maxZoom: Double) -> Double {
        guard scale > 0, scale.isFinite else { return start }
        return min(max(start * scale, 1), max(maxZoom, 1))
    }

    static func lens(start: Double, scale: Double) -> Double {
        guard scale > 0, scale.isFinite else { return start }
        return min(max(start + log2(scale) * lensPerDoubling, 0), 1)
    }
}
