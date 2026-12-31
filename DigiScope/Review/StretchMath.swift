//
// File: DigiScope/Review/StretchMath.swift
// Description: Stretch for faint star stacks (E8, Design/Stretch.md): the maths, Foundation only, so it runs on a Mac
//              (Tools/ReviewMeasurements/StretchCheck) and matches android StretchMath.kt number for number.
//              - mtf: the midtones transfer function of astronomy software (PixInsight's screen transfer function,
//                Siril's autostretch): MTF(m, x) = (m - 1) x / ((2m - 1) x - m).
//              - apply: black and white point, then midtones; one curve for R, G and B (colours keep their ratios).
//              - auto: from a 4096-bin luminance histogram: median and MADn (1.4826 x median absolute deviation),
//                black = median - 2.8 MADn, white 1, midtones so the sky lands at 0.25.
//              - backgroundMap: the sky's gradient for flattening: averaged into 64 cells on the long side, a 3 x 3
//                median twice (stars gone), a 5 x 5 box blur twice; sampled bilinearly with cell centres at (i + 0.5).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, E8)
// Created: 2026-12-30
//

import Foundation

/// One stretch. Neutral (black 0, midtones 0.5, white 1, flatten 0) leaves the picture as it is.
struct StretchParams: Codable, Equatable {
    var black = 0.0
    var mid = 0.5
    var white = 1.0
    /// Background flattening, 0 (off) ... 1.
    var flatten = 0.0

    static let neutral = StretchParams()
    static let blackRange = 0.0...0.5
    static let midRange = 0.001...0.999
    static let flattenRange = 0.0...1.0
    /// White stays at least this far above black.
    static let minSpan = 0.01

    var clamped: StretchParams {
        let b = min(max(black, Self.blackRange.lowerBound), Self.blackRange.upperBound)
        let w = min(max(white, b + Self.minSpan), 1)
        return StretchParams(black: b, mid: min(max(mid, Self.midRange.lowerBound), Self.midRange.upperBound),
                             white: w, flatten: min(max(flatten, 0), 1))
    }

    var isNeutral: Bool { clamped == .neutral }

    /// "b 0.031 m 0.087 w 1 flat 0.5": 3 decimals, trailing zeros dropped (the log and the setup record's `stretch`).
    var text: String {
        let c = clamped
        return "b \(Self.short(c.black)) m \(Self.short(c.mid)) w \(Self.short(c.white)) flat \(Self.short(c.flatten))"
    }

    static func short(_ v: Double) -> String {
        var s = String(format: "%.3f", (v * 1000).rounded() / 1000)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s == "-0" ? "0" : s
    }
}

enum StretchMath {
    static let histogramBins = 4096
    static let lutSize = 4096
    /// Auto: the black point sits this many MADn below the median (PixInsight's default shadows clipping).
    static let shadowsClip = 2.8
    /// Auto: the sky's target brightness after the stretch.
    static let targetBackground = 0.25
    static let madToSigma = 1.4826
    /// Background map: cells on the picture's long side.
    static let gridLongSide = 64
    /// The copy the histogram and the background map are made from: at most this long side.
    static let analysisLongSide = 1024.0
    /// Rec. 709 luminance weights.
    static let luma = (r: 0.2126, g: 0.7152, b: 0.0722)

    /// MTF(m, x): 0 -> 0, m -> 0.5, 1 -> 1; m = 0.5 is the identity; a smaller m brightens the faint part.
    static func mtf(_ m: Double, _ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        if x == m { return 0.5 }
        return (m - 1) * x / ((2 * m - 1) * x - m)
    }

    /// One sample (already flattened) through black/white and midtones.
    static func apply(_ x: Double, _ p: StretchParams) -> Double {
        let c = p.clamped
        let n = min(max((x - c.black) / (c.white - c.black), 0), 1)
        return mtf(c.mid, n)
    }

    /// The curve as `size` entries over 0...1 (entry i is the output for i / (size - 1)).
    static func lut(_ p: StretchParams, size: Int = lutSize) -> [Float] {
        (0..<size).map { Float(apply(Double($0) / Double(size - 1), p)) }
    }

    /// Histogram of luminance values in 0...1 (clamped).
    static func histogram(luminance: [Float], bins: Int = histogramBins) -> [Int] {
        var h = [Int](repeating: 0, count: bins)
        for v in luminance {
            let i = Int(min(max(Double(v), 0), 1) * Double(bins))
            h[min(i, bins - 1)] += 1
        }
        return h
    }

    /// The median of a histogram, as the bin centre (bins over 0...1).
    static func median(of h: [Int]) -> Double {
        let total = h.reduce(0, +)
        guard total > 0 else { return 0 }
        let half = (total + 1) / 2
        var run = 0
        for (i, n) in h.enumerated() {
            run += n
            if run >= half { return (Double(i) + 0.5) / Double(h.count) }
        }
        return 1
    }

    /// Auto from the histogram: the parameters, and the median and MADn it measured (for the log).
    static func auto(histogram h: [Int], flatten: Double = 0) -> (params: StretchParams, median: Double, madN: Double) {
        let bins = h.count
        let med = median(of: h)
        // The deviations' histogram, built from the bins (deviation of each bin centre from the median).
        var dev = [Int](repeating: 0, count: bins)
        for (i, n) in h.enumerated() where n > 0 {
            let d = abs((Double(i) + 0.5) / Double(bins) - med)
            dev[min(Int(d * Double(bins)), bins - 1)] += n
        }
        // A deviation below one bin is no spread at all (a flat picture).
        let mad = median(of: dev)
        let madN = mad <= 1.0 / Double(bins) ? 0 : madToSigma * mad
        let black = madN > 0 ? min(max(med - shadowsClip * madN, 0), 0.5) : 0
        let white = 1.0
        let x = (med - black) / (white - black)
        let mid = min(max(mtf(targetBackground, x), StretchParams.midRange.lowerBound), StretchParams.midRange.upperBound)
        return (StretchParams(black: black, mid: mid, white: white, flatten: flatten), med, madN)
    }

    /// Luminance of interleaved RGB samples.
    static func luminance(rgb: [Float]) -> [Float] {
        stride(from: 0, to: rgb.count - 2, by: 3).map {
            Float(luma.r * Double(rgb[$0]) + luma.g * Double(rgb[$0 + 1]) + luma.b * Double(rgb[$0 + 2]))
        }
    }

    // MARK: Background flattening

    struct BackgroundMap: Equatable {
        let width: Int, height: Int
        /// width x height cells, R G B each, rows top first.
        let values: [Float]
        /// Median of each channel over the map: what flattening keeps as the sky's level.
        let median: [Float]

        /// The map at (u, v) in 0...1 of the picture (origin top left), bilinear between cell centres, clamped.
        func sample(u: Double, v: Double) -> [Float] {
            let fx = u * Double(width) - 0.5, fy = v * Double(height) - 0.5
            let x0 = Int(floor(fx)), y0 = Int(floor(fy))
            let tx = Float(fx - Double(x0)), ty = Float(fy - Double(y0))
            func at(_ x: Int, _ y: Int, _ c: Int) -> Float {
                values[(min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)) * 3 + c]
            }
            return (0..<3).map { c in
                let top = at(x0, y0, c) * (1 - tx) + at(x0 + 1, y0, c) * tx
                let bottom = at(x0, y0 + 1, c) * (1 - tx) + at(x0 + 1, y0 + 1, c) * tx
                return top * (1 - ty) + bottom * ty
            }
        }

        /// What flattening subtracts at (u, v), per channel, for `amount`: amount x (map - median).
        func offset(u: Double, v: Double, amount: Double) -> [Float] {
            let s = sample(u: u, v: v)
            return (0..<3).map { Float(amount) * (s[$0] - median[$0]) }
        }
    }

    /// Grid size for a picture: 64 cells on the long side, the short side in proportion (at least 1).
    static func gridSize(width: Int, height: Int) -> (width: Int, height: Int) {
        let long = max(width, height), short = min(width, height)
        let s = max(1, Int((Double(gridLongSide) * Double(short) / Double(max(long, 1))).rounded()))
        return width >= height ? (gridLongSide, s) : (s, gridLongSide)
    }

    /// The background map of an interleaved RGB picture (rows top first; values in the stretch's domain).
    static func backgroundMap(rgb: [Float], width: Int, height: Int) -> BackgroundMap {
        let g = gridSize(width: width, height: height)
        var cells = [Float](repeating: 0, count: g.width * g.height * 3)
        var counts = [Int](repeating: 0, count: g.width * g.height)
        for y in 0..<height {
            let cy = min(g.height - 1, y * g.height / height)
            for x in 0..<width {
                let cx = min(g.width - 1, x * g.width / width)
                let k = cy * g.width + cx, p = (y * width + x) * 3
                cells[k * 3] += rgb[p]; cells[k * 3 + 1] += rgb[p + 1]; cells[k * 3 + 2] += rgb[p + 2]
                counts[k] += 1
            }
        }
        for k in 0..<counts.count where counts[k] > 0 {
            for c in 0..<3 { cells[k * 3 + c] /= Float(counts[k]) }
        }
        var map = cells
        for _ in 0..<2 { map = median3x3(map, width: g.width, height: g.height) }
        for _ in 0..<2 { map = box5x5(map, width: g.width, height: g.height) }
        let medians = (0..<3).map { c -> Float in
            let v = stride(from: c, to: map.count, by: 3).map { map[$0] }.sorted()
            return v.isEmpty ? 0 : v[v.count / 2]
        }
        return BackgroundMap(width: g.width, height: g.height, values: map, median: medians)
    }

    /// 3 x 3 median per channel, edges clamped.
    static func median3x3(_ m: [Float], width: Int, height: Int) -> [Float] {
        var out = m
        var window = [Float](repeating: 0, count: 9)
        for y in 0..<height { for x in 0..<width { for c in 0..<3 {
            var n = 0
            for j in -1...1 { for i in -1...1 {
                let yy = min(max(y + j, 0), height - 1), xx = min(max(x + i, 0), width - 1)
                window[n] = m[(yy * width + xx) * 3 + c]; n += 1
            } }
            window.sort()
            out[(y * width + x) * 3 + c] = window[4]
        } } }
        return out
    }

    /// 5 x 5 box average per channel, edges clamped.
    static func box5x5(_ m: [Float], width: Int, height: Int) -> [Float] {
        var out = m
        for y in 0..<height { for x in 0..<width { for c in 0..<3 {
            var sum: Float = 0
            for j in -2...2 { for i in -2...2 {
                let yy = min(max(y + j, 0), height - 1), xx = min(max(x + i, 0), width - 1)
                sum += m[(yy * width + xx) * 3 + c]
            } }
            out[(y * width + x) * 3 + c] = sum / 25
        } } }
        return out
    }

    /// Flattening and the curve on one interleaved RGB picture (the reference the Core Image pipeline is checked
    /// against, and what Android does).
    static func stretch(rgb: [Float], width: Int, height: Int, params p: StretchParams, map: BackgroundMap?) -> [Float] {
        let c = p.clamped
        var out = rgb
        for y in 0..<height {
            for x in 0..<width {
                let off = (c.flatten > 0 ? map : nil)?.offset(u: (Double(x) + 0.5) / Double(width), v: (Double(y) + 0.5) / Double(height),
                                                              amount: c.flatten)
                for ch in 0..<3 {
                    let k = (y * width + x) * 3 + ch
                    let flat = max(0, Double(rgb[k]) - Double(off?[ch] ?? 0))
                    out[k] = Float(apply(flat, c))
                }
            }
        }
        return out
    }
}
