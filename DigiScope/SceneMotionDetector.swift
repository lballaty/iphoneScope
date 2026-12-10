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
//

import CoreImage

/// How small a change fires the motion trigger.
enum MotionSensitivity: String, Codable, CaseIterable {
    case off = "Off"
    case low = "Low"
    case medium = "Med"
    case high = "High"

    /// Fraction of grid cells that must change (nil = off).
    var threshold: Float? {
        switch self {
        case .off: return nil
        // Tuned on a real 3x scope photo at 1080x1440 with added grain (2026-12-10): noise and
        // +/-1.5 EV brightness ramps scored <= 0.0023; a 150x120 px object 0.024 (still) to
        // 0.03-0.05 (moving); an 80x60 px object 0.0078.
        case .low: return 0.03
        case .medium: return 0.015
        case .high: return 0.006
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

    private var background: [Float]?
    private var overCount = 0

    mutating func reset() {
        background = nil
        overCount = 0
    }

    /// Feeds one grid (gridWidth x gridHeight brightness values 0...1).
    /// Returns the score (fraction of changed cells) and whether the trigger fires.
    mutating func feed(_ grid: [Float], sensitivity: MotionSensitivity) -> (score: Float, fire: Bool) {
        guard let threshold = sensitivity.threshold, !grid.isEmpty else {
            reset()
            return (0, false)
        }
        let mean = grid.reduce(0, +) / Float(grid.count)
        let normalised = grid.map { $0 / max(mean, 0.02) }
        guard var bg = background, bg.count == normalised.count else {
            background = normalised
            return (0, false)
        }
        var changed = 0
        for i in normalised.indices where abs(normalised[i] - bg[i]) > Self.cellThreshold {
            changed += 1
        }
        let score = Float(changed) / Float(normalised.count)
        overCount = score > threshold ? overCount + 1 : 0
        let fire = overCount >= 2
        if fire {
            overCount = 0
            // Start afresh from the new scene, so the same object doesn't fire again.
            background = normalised
        } else {
            let r = Self.backgroundRate
            for i in bg.indices { bg[i] = bg[i] * (1 - r) + normalised[i] * r }
            background = bg
        }
        return (score, fire)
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
