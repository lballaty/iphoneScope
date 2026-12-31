//
// File: DigiScope/FocusBracket.swift
// Description: Focus bracketing (build 13 E14; Design/Focus-Bracketing.md): Single's Bracket menu offers 3, 5 or 9
//              photos taken from near to far around the focus now, each saved on its own with a shared bracket id and
//              its lens position in the setup record. This file is the pure part (Foundation only, checked on a Mac:
//              Tools/FocusBracket/FocusBracketCheck): the lens positions, the step per mode, the check of where the
//              lens went, and the log lines. Positions are in lens travel 0...1, 0 nearest and 1 farthest (iOS
//              lensPosition as it is; Android maps it to LENS_FOCUS_DISTANCE, FocusBracket.kt). No focus stacking
//              merge yet (recorded as later in the design note).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E14)
// Created: 2026-12-31
//

import Foundation

enum FocusBracket {
    /// The iPhone's lens stops at positions 1/255 apart (CameraModel.setLensPosition).
    static let lensPositions = 255.0
    /// Step between photos, in lens positions: Scope small (the scope's own depth of field is shallow and the phone
    /// focuses on the eyepiece's image near infinity, where a few positions already move the sharp plane a long way),
    /// No scope wider (the phone's own lens over a real scene).
    static func stepPositions(scope: Bool) -> Double { scope ? 3 : 10 }
    static func step(scope: Bool) -> Double { stepPositions(scope: scope) / lensPositions }
    /// A lens counts as at the asked position within this much (1.5 positions, as the focus lock's own check).
    static let tolerance = 1.5 / 255

    /// The lens positions, near to far (ascending), centred on `current`; a window that would leave 0...1 slides back
    /// inside with the same step; when N steps do not fit at all, spread evenly over 0...1.
    /// `grid`: the lens's own stops per travel (iPhone 255): positions are put on them, so each is reached exactly
    /// (CameraModel sends a quarter-stop below, as setLensPosition does); nil = continuous (Android's diopters).
    static func plan(shots: Int, current: Double, step: Double, grid: Double? = lensPositions) -> [Double] {
        let n = max(1, shots)
        let c = min(max(current, 0), 1)
        guard n > 1 else { return [grid.map { ($0 * c).rounded() / $0 } ?? c] }
        let span = step * Double(n - 1)
        if span >= 1 { return (0..<n).map { i in let t = Double(i) / Double(n - 1); return grid.map { ($0 * t).rounded() / $0 } ?? round3(t) } }
        if let g = grid {
            let k = (step * g).rounded(), kSpan = k * Double(n - 1)
            let low = min(max((c * g).rounded() - (kSpan / 2).rounded(.down), 0), g - kSpan)
            return (0..<n).map { (low + Double($0) * k) / g }
        }
        let low = min(max(c - span / 2, 0), 1 - span)
        return (0..<n).map { round3(low + Double($0) * step) }
    }

    static func round3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }

    /// A short id shared by the photos of one focus bracket ("F" and 8 hex digits; exposure brackets use "B").
    static func newId() -> String { "F" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8)) }

    /// One photo as taken: asked and reached lens position (nil when the camera never said).
    struct Taken: Equatable {
        var index: Int
        var asked: Double
        var reached: Double?
        var reachedOK: Bool { reached.map { abs($0 - asked) <= FocusBracket.tolerance } ?? false }
    }

    /// nil when every photo's lens is where it was asked and they go near to far; else why not.
    static func check(_ taken: [Taken]) -> String? {
        guard !taken.isEmpty else { return "no photo taken" }
        for t in taken where !t.reachedOK {
            return String(format: "photo %d: asked lens %.3f, reached %@", t.index, t.asked, t.reached.map { String(format: "%.3f", $0) } ?? "unknown")
        }
        let reached = taken.compactMap(\.reached)
        for i in 1..<max(reached.count, 1) where reached[i] + 1e-9 < reached[i - 1] {
            return String(format: "photo %d's lens %.3f is nearer than photo %d's %.3f", i + 1, reached[i], i, reached[i - 1])
        }
        return nil
    }

    /// The plan line (always on).
    static func planLine(id: String, current: Double, step: Double, positions: [Double], camera: String, scope: Bool) -> String {
        String(format: "focus bracket %@ start: %d photos, lens now %.3f, step %.4f (%.0f of 255, %@), positions %@, camera %@ [FOCUS_BRACKET]",
               id, positions.count, current, step, step * lensPositions, scope ? "Scope" : "No scope",
               positions.map { String(format: "%.3f", $0) }.joined(separator: " "), camera)
    }

    /// One photo's line (always on).
    static func shotLine(id: String, _ t: Taken, of count: Int, settleMs: Int) -> String {
        String(format: "focus bracket %@: photo %d of %d, lens asked %.3f, reached %@ (%@) after %d ms [FOCUS_BRACKET]",
               id, t.index, count, t.asked, t.reached.map { String(format: "%.3f", $0) } ?? "unknown",
               t.reachedOK ? "ok" : "NOT reached", settleMs)
    }
}
