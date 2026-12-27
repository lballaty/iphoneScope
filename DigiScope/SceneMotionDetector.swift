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
//              Core Image only, so it can be tested on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis): grid(from: LumaImage), the grid from the shared grey copy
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
    /// A whole-picture shift of this many cells or more means the phone or scope moved: the
    /// trigger starts afresh instead of comparing (operator, 2026-12-10: a bump fired it).
    static let movedShift = 2

    /// Overall brightness change between checks treated as light/exposure, not the scene.
    static let lightChange: Float = 0.03
    /// A changed cell's background is held for at most this many checks (~5 s), after which a
    /// change that never fired (a shadow, a moved branch) becomes part of the scene.
    static let holdLimit = 25

    private var background: [Float]?
    private var overCount = 0
    private var lastMean: Float?
    private var heldChecks = [Int](repeating: 0, count: gridWidth * gridHeight)

    /// One check's result. `shift` is the whole-picture shift found (cells); `pictureMoved` means
    /// the shift was too large, so nothing was compared.
    struct Result {
        var score: Float
        var fire: Bool
        var shift: (dx: Int, dy: Int)
        var pictureMoved: Bool
    }

    mutating func reset() {
        background = nil
        overCount = 0
        lastMean = nil
        heldChecks = [Int](repeating: 0, count: Self.gridWidth * Self.gridHeight)
    }

    /// Feeds one grid (gridWidth x gridHeight brightness values 0...1).
    /// The picture is first lined up with the background (phone/scope movement moves everything
    /// together and is cancelled out); a cell then counts as changed only if it differs from the
    /// background cell and from all its neighbours, so wobble of under a cell doesn't score while
    /// a new object (a block of changed cells) does.
    mutating func feed(_ grid: [Float], sensitivity: MotionSensitivity) -> Result {
        guard let threshold = sensitivity.threshold, !grid.isEmpty else {
            reset()
            return Result(score: 0, fire: false, shift: (0, 0), pictureMoved: false)
        }
        let mean = grid.reduce(0, +) / Float(grid.count)
        let normalised = grid.map { $0 / max(mean, 0.02) }
        // A sudden change in overall brightness is light or exposure (an animal changes it by ~2%):
        // start afresh. Normalising by the mean alone wasn't enough once highlights clip (tested
        // 2026-12-10: a 1.5 EV ramp scored above a real object).
        let previousMean = lastMean
        lastMean = mean
        if let previousMean, previousMean > 0.02, abs(mean / previousMean - 1) > Self.lightChange {
            background = normalised
            overCount = 0
            return Result(score: 0, fire: false, shift: (0, 0), pictureMoved: true)
        }
        guard var bg = background, bg.count == normalised.count else {
            background = normalised
            return Result(score: 0, fire: false, shift: (0, 0), pictureMoved: false)
        }
        let shift = Self.bestShift(normalised, against: bg)
        if max(abs(shift.dx), abs(shift.dy)) >= Self.movedShift {
            // The whole picture moved: the phone or scope, not something in the scene.
            background = normalised
            overCount = 0
            return Result(score: 0, fire: false, shift: shift, pictureMoved: true)
        }
        let (measured, changedMask) = Self.changedCells(normalised, against: bg, shift: shift)
        if measured < 0 {
            // Most of the picture changed at once (light, exposure): start afresh, don't fire.
            background = normalised
            overCount = 0
            return Result(score: 0, fire: false, shift: shift, pictureMoved: true)
        }
        let score = measured
        overCount = score > threshold ? overCount + 1 : 0
        let fire = overCount >= 2
        if fire {
            overCount = 0
            // Start afresh from the new scene, so the same object doesn't fire again.
            background = normalised
        } else {
            let r = Self.backgroundRate
            // Cells that changed keep their background: blending a new object in made it fade out
            // of the comparison within one check (tested 2026-12-10). It is learned only once it
            // has fired, or after holdLimit checks if it never does (then it's part of the scene).
            for i in bg.indices {
                if changedMask[i] && heldChecks[i] < Self.holdLimit {
                    heldChecks[i] += 1
                } else {
                    heldChecks[i] = 0
                    bg[i] = bg[i] * (1 - r) + normalised[i] * r
                }
            }
            background = bg
        }
        return Result(score: score, fire: fire, shift: shift, pictureMoved: false)
    }

    /// The whole-picture shift (cells) that best lines `grid` up with `bg`: least mean difference
    /// over the inner area, which stays inside the grid for every shift searched.
    static func bestShift(_ grid: [Float], against bg: [Float]) -> (dx: Int, dy: Int) {
        let w = gridWidth, h = gridHeight, r = searchRadius
        var best = (dx: 0, dy: 0), bestError = Float.greatestFiniteMagnitude
        for dy in -r...r {
            for dx in -r...r {
                var error: Float = 0
                for y in r..<(h - r) {
                    for x in r..<(w - r) {
                        error += abs(grid[y * w + x] - bg[(y + dy) * w + (x + dx)])
                    }
                }
                // Prefer no shift when equal, so noise doesn't pick a random small shift.
                if error < bestError - 1e-4 || (abs(error - bestError) <= 1e-4 && abs(dx) + abs(dy) < abs(best.dx) + abs(best.dy)) {
                    bestError = error
                    best = (dx, dy)
                }
            }
        }
        return best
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

    /// As changedFraction, plus which grid cells changed (for the background update).
    static func changedCells(_ grid: [Float], against bg: [Float], shift: (dx: Int, dy: Int)) -> (fraction: Float, changed: [Bool]) {
        let w = gridWidth, h = gridHeight, margin = searchRadius + 1
        var changed = [Bool](repeating: false, count: w * h)
        var changedCount = 0, total = 0
        for y in margin..<(h - margin) {
            for x in margin..<(w - margin) {
                total += 1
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
        guard total > 0 else { return (0, changed) }
        if Float(changedCount) / Float(total) > globalChange { return (-1, changed) }
        var solid = 0
        for y in (margin + 1)..<(h - margin - 1) {
            for x in (margin + 1)..<(w - margin - 1) {
                let i = y * w + x
                if changed[i] && changed[i - 1] && changed[i + 1] && changed[i - w] && changed[i + w] {
                    solid += 1
                }
            }
        }
        return (Float(solid) / Float(total), changed)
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
