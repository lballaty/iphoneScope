//
// File: DigiScope/SceneMotionDetector.swift
// Description: Scene-motion trigger: detects something moving into or within the picture
//              (a bird landing), as opposed to the phone moving.
//              Each live frame's centre is reduced to a small grey grid, normalised by its mean
//              brightness (so auto-exposure changes cancel out), and compared with a slowly
//              updated background grid. The score is the fraction of grid cells that differ by
//              more than a set amount; the trigger fires when the score is over the sensitivity's
//              threshold on 2 consecutive checks. Comparing with a background (rather than only
//              the previous frame) means an object that arrives and then stays still still counts.
//              The picture is lined up with the background to a fraction of a cell before comparing, and the
//              background follows a steady drift (an untracked scope at high magnification) in whole cells, so
//              drift alone leaves nothing to fire on; only cells inside the eyepiece circle are compared when
//              one is seen (Design/Motion-Trigger.md; 2026-12-27: Armed fired every 6-8 s on a drifting scene).
//              Core Image only, so it can be tested on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis): grid(from: LumaImage), the grid from the shared grey copy
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, motiondrift): drift-compensated comparison (sub-cell shift, background follows the drift), eyepiece circle mask; same as Android MotionTrigger.kt
//

import CoreImage

/// How small a change fires the motion trigger.
enum MotionSensitivity: String, Codable, CaseIterable {
    case off = "Off"
    case low = "Low"
    case medium = "Med"
    case high = "High"

    /// Fraction of cells in a solid changed patch that fires the trigger (nil = off).
    var threshold: Float? {
        switch self {
        case .off: return nil
        // Re-tuned 2026-12-10 for solid-patch scoring, on the operator's 3x scope photo at
        // 1080x1440 with grain: grain, bumps (up to 40 px), wobble (±6 px) and a ±1.5 EV ramp all
        // scored 0; a 150x120 px object 0.007-0.014 appearing (also during wobble) to 0.02 moving;
        // an 80x60 px object 0.0005-0.001 (High only, borderline). One solid cell = ~0.0005.
        case .low: return 0.006
        case .medium: return 0.003
        case .high: return 0.0004
        }
    }
}

struct SceneMotionDetector {
    /// Grid size (portrait: 48 wide, 64 tall), from the centre 70% of the picture.
    static let gridWidth = 48
    static let gridHeight = 64
    static let centreFraction: CGFloat = 0.7
    /// A cell counts as changed when its normalised brightness differs from the background by more than this.
    static let cellThreshold: Float = 0.15
    /// How fast the background follows the picture (per check, ~5 checks a second).
    static let backgroundRate: Float = 0.1

    /// Whole-picture shifts searched, in grid cells (each cell is ~1/48 of the picture's width).
    static let searchRadius = 4
    /// A whole-picture jump of this many cells or more in one check means the phone or scope moved: the trigger
    /// starts afresh instead of comparing (operator, 2026-12-10: a bump fired it). A steady drift is followed instead.
    static let movedShift: Float = 2

    /// Overall brightness change between checks treated as light/exposure, not the scene.
    static let lightChange: Float = 0.03
    /// A changed cell's background is held for at most this many checks (~5 s), after which a
    /// change that never fired (a shadow, a moved branch) becomes part of the scene.
    static let holdLimit = 25
    /// Cells kept clear of the eyepiece circle's edge when comparing (the edge stays put on the phone while the scene
    /// drifts, and the comparison reads the background up to 3 cells around each cell: resampling and neighbours).
    static let circleInsetCells: Float = 3.5
    /// Cells kept clear of the edge when learning the background (the edge itself is not the scene).
    static let circleLearnInsetCells: Float = 0.5
    /// Share of the circle's radius used, as the exposure warnings (EyepieceRing's 97%).
    static let circleRadiusShare: Float = 0.97
    /// Fewer cells than this inside the circle: the circle is ignored (too small to judge, or a wrong reading).
    static let minInsideCells = 100

    /// The eyepiece circle in the upright picture: centre as fractions of its width and height, radius as a fraction of
    /// its height, `aspect` its width / height. Cells outside it (less an inset) are not compared: the black surround and
    /// the circle's edge stay put on the phone while the scene drifts, so they are not the scene.
    struct Circle: Equatable {
        var centreX: Float, centreY: Float, radius: Float, aspect: Float
    }

    private var background: [Float]?
    private var overCount = 0
    private var lastMean: Float?
    /// Checks each background cell has been held (background coordinates).
    private var heldChecks = [Int](repeating: 0, count: gridWidth * gridHeight)
    /// Background cells that hold the scene (background coordinates). A cell whose scene was outside the circle is
    /// unknown, and is taken straight from the picture when the drift brings it inside, as the edge uncovered by a
    /// rebase is: learning it slowly left a band at the circle's leading edge that fired (25 px/s, 2026-12-27).
    private var known = [Bool](repeating: true, count: gridWidth * gridHeight)
    private var maskFor: Circle?
    private var mask: [Bool]?
    private var learnMask: [Bool]?

    /// One check's result. `shift` is the whole-picture shift against the background, in grid cells to a fraction (one
    /// cell is 1/48 of 70% of the picture's width); `score` the share of solid changed cells left once that shift is
    /// taken out; `pictureMoved` means the picture jumped (or the light changed), so nothing was compared;
    /// `insideCells` how many cells were compared for the mean (all, or those inside the circle).
    struct Result {
        var score: Float
        var fire: Bool
        var shift: (dx: Float, dy: Float)
        var pictureMoved: Bool
        var insideCells: Int = 0
        /// Centre of the solid changed cells as fractions of the upright picture (x right, y down), nil when none.
        var change: (x: Float, y: Float)? = nil
    }

    mutating func reset() {
        background = nil
        overCount = 0
        lastMean = nil
        heldChecks = [Int](repeating: 0, count: Self.gridWidth * Self.gridHeight)
        known = [Bool](repeating: true, count: Self.gridWidth * Self.gridHeight)
    }

    private mutating func restart(_ normalised: [Float]) {
        background = normalised
        overCount = 0
        heldChecks = [Int](repeating: 0, count: Self.gridWidth * Self.gridHeight)
        known = learnMask ?? [Bool](repeating: true, count: Self.gridWidth * Self.gridHeight)
    }

    /// Which cells are compared inside `circle` (nil: all), cached while the circle stays the same; also sets the
    /// cells the background learns from.
    private mutating func maskOf(_ circle: Circle?) -> [Bool]? {
        if circle == maskFor { return mask }
        maskFor = circle
        mask = circle.flatMap { Self.insideMask($0) }
        learnMask = mask == nil ? nil : circle.flatMap { Self.insideMask($0, inset: Self.circleLearnInsetCells) }
        return mask
    }

    static func insideMask(_ c: Circle, inset: Float = circleInsetCells) -> [Bool]? {
        let w = gridWidth, h = gridHeight, centre = Float(centreFraction)
        let limit = c.radius * circleRadiusShare - inset * centre / Float(h)
        guard limit > 0 else { return nil }
        var m = [Bool](repeating: false, count: w * h), count = 0
        for i in m.indices {
            let ux = (1 - centre) / 2 + centre * (Float(i % w) + 0.5) / Float(w)
            let uy = (1 - centre) / 2 + centre * (Float(i / w) + 0.5) / Float(h)
            let dx = (ux - c.centreX) * c.aspect, dy = uy - c.centreY
            if dx * dx + dy * dy <= limit * limit { m[i] = true; count += 1 }
        }
        return count < minInsideCells ? nil : m
    }

    /// Feeds one grid (gridWidth x gridHeight brightness values 0...1), with the eyepiece circle when one is seen.
    /// The picture is first lined up with the background to a fraction of a cell (phone/scope movement and a steady
    /// drift move everything together and are cancelled out: research 2026-12-27, Design/Motion-Trigger.md); a cell then
    /// counts as changed only if it differs from the background cell and from all its neighbours, so wobble of under a
    /// cell doesn't score while a new object (a block of changed cells) does.
    mutating func feed(_ grid: [Float], sensitivity: MotionSensitivity, circle: Circle? = nil) -> Result {
        guard let threshold = sensitivity.threshold, !grid.isEmpty else {
            reset()
            return Result(score: 0, fire: false, shift: (0, 0), pictureMoved: false)
        }
        let inside = maskOf(circle)
        var sum: Float = 0, n = 0
        for i in grid.indices where inside?[i] ?? true { sum += grid[i]; n += 1 }
        let mean = sum / Float(max(n, 1))
        let normalised = grid.map { $0 / max(mean, 0.02) }
        // A sudden change in overall brightness is light or exposure (an animal changes it by ~2%):
        // start afresh. Normalising by the mean alone wasn't enough once highlights clip (tested
        // 2026-12-10: a 1.5 EV ramp scored above a real object).
        let previousMean = lastMean
        lastMean = mean
        if let previousMean, previousMean > 0.02, abs(mean / previousMean - 1) > Self.lightChange {
            restart(normalised)
            return Result(score: 0, fire: false, shift: (0, 0), pictureMoved: true, insideCells: n)
        }
        guard var bg = background, bg.count == normalised.count else {
            restart(normalised)
            return Result(score: 0, fire: false, shift: (0, 0), pictureMoved: false, insideCells: n)
        }
        let shift = Self.bestShift(normalised, against: bg, inside: inside)
        if max(abs(shift.dx), abs(shift.dy)) >= Self.movedShift {
            // The whole picture jumped: the phone or scope, not something in the scene.
            restart(normalised)
            return Result(score: 0, fire: false, shift: shift, pictureMoved: true, insideCells: n)
        }
        // The background lined up with this picture to a fraction of a cell, so a steady drift leaves nothing behind.
        let aligned = Self.shifted(bg, by: shift)
        let (measured, changedMask, change) = Self.changedCells(normalised, against: aligned, shift: (0, 0), inside: inside)
        if measured < 0 {
            // Most of the picture changed at once (light, exposure): start afresh, don't fire.
            restart(normalised)
            return Result(score: 0, fire: false, shift: shift, pictureMoved: true, insideCells: n)
        }
        let score = measured
        overCount = score > threshold ? overCount + 1 : 0
        let fire = overCount >= 2
        if fire {
            // Start afresh from the new scene, so the same object doesn't fire again.
            restart(normalised)
        } else {
            let r = Self.backgroundRate, w = Self.gridWidth, h = Self.gridHeight
            // The picture in the background's coordinates; a cell's change is looked up at the nearest picture cell.
            let here = Self.shifted(normalised, by: (-shift.dx, -shift.dy))
            let ix = Int(shift.dx.rounded(.toNearestOrEven)), iy = Int(shift.dy.rounded(.toNearestOrEven))   // as Android
            // Cells that changed keep their background: blending a new object in made it fade out
            // of the comparison within one check (tested 2026-12-10). It is learned only once it
            // has fired, or after holdLimit checks if it never does (then it's part of the scene).
            for i in bg.indices {
                let x = i % w - ix, y = i / w - iy
                let onPicture = x >= 0 && x < w && y >= 0 && y < h
                if let learnMask {
                    // Scene outside the circle now: unknown until the drift brings it back inside.
                    guard onPicture, learnMask[y * w + x] else { known[i] = false; heldChecks[i] = 0; continue }
                    if !known[i] { known[i] = true; heldChecks[i] = 0; bg[i] = here[i]; continue }
                }
                let wasChanged = onPicture && changedMask[y * w + x]
                if wasChanged && heldChecks[i] < Self.holdLimit {
                    heldChecks[i] += 1
                } else {
                    heldChecks[i] = 0
                    bg[i] = bg[i] * (1 - r) + here[i] * r
                }
            }
            // Follow the drift in whole cells (no resampling, so the background never blurs); the uncovered edge takes
            // the picture. The next check then finds only the fraction of a cell that is left.
            if ix != 0 || iy != 0 {
                var moved = [Float](repeating: 0, count: w * h), held = [Int](repeating: 0, count: w * h)
                var movedKnown = [Bool](repeating: true, count: w * h)
                for y in 0..<h {
                    for x in 0..<w {
                        let ox = x + ix, oy = y + iy
                        if ox >= 0, ox < w, oy >= 0, oy < h {
                            moved[y * w + x] = bg[oy * w + ox]; held[y * w + x] = heldChecks[oy * w + ox]
                            movedKnown[y * w + x] = known[oy * w + ox]
                        } else {
                            moved[y * w + x] = normalised[y * w + x]
                            movedKnown[y * w + x] = learnMask?[y * w + x] ?? true
                        }
                    }
                }
                bg = moved
                heldChecks = held
                known = movedKnown
            }
            background = bg
        }
        return Result(score: score, fire: fire, shift: shift, pictureMoved: false, insideCells: n, change: change)
    }

    /// Catmull-Rom weights for the 4 cells around a point `t` (0..<1) past the second of them.
    private static func cubicWeights(_ t: Float) -> [Float] {
        let t2 = t * t, t3 = t2 * t
        return [(-t3 + 2 * t2 - t) / 2, (3 * t3 - 5 * t2 + 2) / 2, (-3 * t3 + 4 * t2 + t) / 2, (t3 - t2) / 2]
    }

    /// `g` read at every cell moved by `by` cells: out(x, y) = g(x + dx, y + dy), clamped at the edges. Catmull-Rom
    /// (bicubic) rather than bilinear: bilinear blurs a crater's sharp edge by up to half a cell when the shift is half
    /// a cell, which left a cell over the threshold on High (MotionTriggerCheck, 2026-12-27).
    static func shifted(_ g: [Float], by s: (dx: Float, dy: Float)) -> [Float] {
        let w = gridWidth, h = gridHeight
        let fx = s.dx.rounded(.down), fy = s.dy.rounded(.down)
        let ix = Int(fx), iy = Int(fy)
        let wx = cubicWeights(s.dx - fx), wy = cubicWeights(s.dy - fy)
        // Along x first, then along y (separable).
        var rows = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                var v: Float = 0
                for k in 0..<4 { v += wx[k] * g[y * w + min(max(x + ix - 1 + k, 0), w - 1)] }
                rows[y * w + x] = v
            }
        }
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                var v: Float = 0
                for k in 0..<4 { v += wy[k] * rows[min(max(y + iy - 1 + k, 0), h - 1) * w + x] }
                out[y * w + x] = v
            }
        }
        return out
    }

    /// The whole-picture shift (cells, to a fraction) that lines `grid` up with `bg`: grid(x) ~ bg(x + shift). Whole
    /// cells by the least mean difference over the inner area (inside the circle when there is one), then the fraction
    /// from a parabola through the squared differences either side of the best whole cell.
    static func bestShift(_ grid: [Float], against bg: [Float], inside: [Bool]? = nil) -> (dx: Float, dy: Float) {
        let w = gridWidth, h = gridHeight, r = searchRadius
        var bx = 0, by = 0, bestError = Float.greatestFiniteMagnitude
        for dy in -r...r {
            for dx in -r...r {
                var error: Float = 0
                for y in r..<(h - r) {
                    for x in r..<(w - r) where inside?[y * w + x] ?? true {
                        error += abs(grid[y * w + x] - bg[(y + dy) * w + (x + dx)])
                    }
                }
                // Prefer no shift when equal, so noise doesn't pick a random small shift.
                if error < bestError - 1e-4 || (abs(error - bestError) <= 1e-4 && abs(dx) + abs(dy) < abs(bx) + abs(by)) {
                    bestError = error
                    bx = dx; by = dy
                }
            }
        }
        func ssd(_ dx: Int, _ dy: Int) -> Float {
            var e: Float = 0
            for y in r..<(h - r) {
                for x in r..<(w - r) where inside?[y * w + x] ?? true {
                    let yy = min(max(y + dy, 0), h - 1), xx = min(max(x + dx, 0), w - 1)
                    let d = grid[y * w + x] - bg[yy * w + xx]
                    e += d * d
                }
            }
            return e
        }
        func vertex(_ minus: Float, _ mid: Float, _ plus: Float) -> Float {
            let den = minus - 2 * mid + plus
            return den > 1e-9 ? min(max((minus - plus) / (2 * den), -0.5), 0.5) : 0
        }
        let e0 = ssd(bx, by)
        return (Float(bx) + vertex(ssd(bx - 1, by), e0, ssd(bx + 1, by)),
                Float(by) + vertex(ssd(bx, by - 1), e0, ssd(bx, by + 1)))
    }

    /// More than this fraction of cells changing at once is light or exposure, not an animal.
    static let globalChange: Float = 0.33

    /// Fraction of inner cells that belong to a solid changed patch. A cell is changed when it
    /// differs by more than cellThreshold from the shifted background cell; it counts only if its
    /// 4 direct neighbours are changed too. Phone/scope wobble changes thin lines along edges,
    /// scattered over the picture (tested 2026-12-10: wobble and bumps scored as high as a real
    /// object when every changed cell counted); an animal changes a solid patch. (An extra
    /// allowance for neighbouring background cells made a low-contrast object fade after one
    /// check, so it was dropped.) Returns -1 when too much of the picture changed (light/exposure).
    static func changedFraction(_ grid: [Float], against bg: [Float], shift: (dx: Int, dy: Int)) -> Float {
        changedCells(grid, against: bg, shift: shift).fraction
    }

    /// As changedFraction, plus which grid cells changed (for the background update). With `inside`, only those cells
    /// are compared (the eyepiece circle); the score stays a share of the whole inner area, so a sensitivity means the
    /// same size of change with or without a circle.
    static func changedCells(_ grid: [Float], against bg: [Float], shift: (dx: Int, dy: Int),
                             inside: [Bool]? = nil) -> (fraction: Float, changed: [Bool], centre: (x: Float, y: Float)?) {
        let w = gridWidth, h = gridHeight, margin = searchRadius + 1
        var changed = [Bool](repeating: false, count: w * h)
        var changedCount = 0, total = 0, compared = 0
        for y in margin..<(h - margin) {
            for x in margin..<(w - margin) {
                total += 1
                if let inside, !inside[y * w + x] { continue }
                compared += 1
                // Allowance for wobble under a cell: changed only if it differs from the shifted
                // background cell and all its neighbours (wobble then scored 0 in tests).
                let value = grid[y * w + x]
                var closest = Float.greatestFiniteMagnitude
                for ny in -1...1 {
                    for nx in -1...1 {
                        closest = min(closest, abs(value - bg[(y + shift.dy + ny) * w + (x + shift.dx + nx)]))
                    }
                }
                if closest > cellThreshold {
                    changed[y * w + x] = true
                    changedCount += 1
                }
            }
        }
        guard total > 0, compared > 0 else { return (0, changed, nil) }
        if Float(changedCount) / Float(compared) > globalChange { return (-1, changed, nil) }
        var solid = 0, sumX: Float = 0, sumY: Float = 0
        for y in (margin + 1)..<(h - margin - 1) {
            for x in (margin + 1)..<(w - margin - 1) {
                let i = y * w + x
                if changed[i] && changed[i - 1] && changed[i + 1] && changed[i - w] && changed[i + w] {
                    solid += 1; sumX += Float(x) + 0.5; sumY += Float(y) + 0.5
                }
            }
        }
        // Where the change is (for the log): the centre of the solid cells on the upright picture.
        let c = Float(centreFraction)
        let centre = solid == 0 ? nil : ((1 - c) / 2 + c * sumX / Float(solid) / Float(w), (1 - c) / 2 + c * sumY / Float(solid) / Float(h))
        return (Float(solid) / Float(total), changed, centre)
    }

    /// Brightness grid of the centre of the frame from its shared upright grey copy (LiveLuma; research 2026-12-27,
    /// live analysis item 3): the same cells as the Core Image version below, area averages of the copy, with no
    /// render of its own.
    static func grid(from luma: LumaImage) -> [Float] {
        LiveLuma.centreGrid(luma, fraction: Double(centreFraction), gridWidth: gridWidth, gridHeight: gridHeight)
    }

    /// Brightness grid of the centre of a (portrait) frame.
    static func grid(from image: CIImage, context: CIContext) -> [Float] {
        let e = image.extent
        let w = e.width * centreFraction, h = e.height * centreFraction
        let centre = image.cropped(to: CGRect(x: e.midX - w / 2, y: e.midY - h / 2, width: w, height: h))
        let small = centre
            .transformed(by: CGAffineTransform(translationX: -centre.extent.minX, y: -centre.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(gridWidth) / w, y: CGFloat(gridHeight) / h))
        var pixels = [UInt8](repeating: 0, count: gridWidth * gridHeight * 4)
        context.render(small, toBitmap: &pixels, rowBytes: gridWidth * 4,
                       bounds: CGRect(x: 0, y: 0, width: gridWidth, height: gridHeight),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        var grid = [Float](repeating: 0, count: gridWidth * gridHeight)
        for i in grid.indices {
            let p = i * 4
            grid[i] = (0.2126 * Float(pixels[p]) + 0.7152 * Float(pixels[p + 1]) + 0.0722 * Float(pixels[p + 2])) / 255
        }
        return grid
    }
}
