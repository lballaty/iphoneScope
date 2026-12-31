//
// File: DigiScope/Review/ExposureFusion.swift
// Description: Merge exposures, the blend (Mertens, Kautz and Van Reeth, "Exposure Fusion", 2007): each aligned
//              photo gets a per-pixel weight from local contrast, colour saturation and well-exposedness (how
//              close each channel is to mid-grey), and the photos are blended in a Laplacian pyramid weighted by
//              the Gaussian pyramid of those weights, so fine detail comes from the photo that shows it best and
//              there are no seams. One photo is resident at a time: its weighted Laplacian pyramid is added to
//              running sums and it is dropped, and each Laplacian level is added as it is made: the blend of 12 MP photos
//              adds about 320 MB whatever their number (Mac check, 2026-12-26). A motion
//              mask (ExposureMerge.MotionMask) can lower a photo's weight where it disagrees with the reference,
//              so moving areas come from the reference alone (no ghosts). Works on the photos' encoded (gamma)
//              values, 8 bits in, 8 bits out (SDR). Plain Swift, rows in parallel; no UIKit, so it is tested on a
//              Mac (Tools/MergeExposures/MergeExposuresCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures)
// Created: 2026-12-26
//

import Foundation

enum ExposureFusion {
    /// One channel of floats, row 0 at the top.
    struct Plane {
        let width: Int, height: Int
        var p: [Float]
        init(_ width: Int, _ height: Int, value: Float = 0) {
            self.width = width; self.height = height
            p = [Float](repeating: value, count: width * height)
        }
    }

    /// Weight exponents and the small constants that keep flat or grey areas from having zero weight (Mertens'
    /// product of contrast and saturation is 0 in a flat grey sky, which would let a clipped photo in there).
    struct Weights {
        var contrastFloor: Float = 0.05
        var saturationFloor: Float = 0.05
        /// Well-exposedness: Gaussian around 0.5 with this width, per channel (the paper's 0.2).
        var sigma: Float = 0.2
    }

    /// Running sums: the weighted Laplacian pyramid of each channel and the pyramid of the weights.
    final class Accumulator {
        let width: Int, height: Int, levels: Int
        private(set) var sums: [[Plane]]   // [channel][level]
        private(set) var weightSums: [Plane]
        private(set) var frames = 0
        let weights: Weights

        init(width: Int, height: Int, weights: Weights = Weights()) {
            self.width = width; self.height = height; self.weights = weights
            levels = ExposureFusion.levelCount(width: width, height: height)
            var sizes: [(Int, Int)] = []
            var w = width, h = height
            for _ in 0..<levels { sizes.append((w, h)); w = (w + 1) / 2; h = (h + 1) / 2 }
            sums = (0..<3).map { _ in sizes.map { Plane($0.0, $0.1) } }
            weightSums = sizes.map { Plane($0.0, $0.1) }
        }

        /// Adds one photo (RGBA8, width x height, row 0 at the top). `keep(x, y)` (0...1, top-left pixel
        /// coordinates) scales the photo's weight, e.g. 0 where it moved against the reference.
        func add(rgba: UnsafeBufferPointer<UInt8>, keep: ((Int, Int) -> Float)? = nil) {
            precondition(rgba.count >= width * height * 4)
            let weight = ExposureFusion.weightPlane(rgba: rgba, width: width, height: height, weights: weights, keep: keep)
            let gw = ExposureFusion.gaussianPyramid(weight, levels: levels)
            for l in 0..<levels { ExposureFusion.add(gw[l], into: &weightSums[l]) }
            for c in 0..<3 {
                var current = Plane(width, height)
                current.p.withUnsafeMutableBufferPointer { out in
                    ExposureFusion.rows(height) { y in
                        let row = y * width
                        for x in 0..<width { out[row + x] = Float(rgba[(row + x) * 4 + c]) / 255 }
                    }
                }
                // Laplacian level by level, each added at once: only two levels are held, not the whole pyramid
                // (about 120 MB less at 12 MP).
                for l in 0..<levels {
                    if l == levels - 1 { ExposureFusion.addProduct(current, gw[l], into: &sums[c][l]); break }
                    let next = ExposureFusion.down(current)
                    let up = ExposureFusion.up(next, width: current.width, height: current.height)
                    ExposureFusion.addDifferenceProduct(current, up, gw[l], into: &sums[c][l])
                    current = next
                }
            }
            frames += 1
        }

        /// The blended picture, RGBA8 (alpha 255), values clamped to 0...1. Normalises the sums in place, so call
        /// it once, after the last add.
        func result() -> [UInt8] {
            var out = [UInt8](repeating: 255, count: width * height * 4)
            for c in 0..<3 {
                for l in 0..<levels {
                    let ws = weightSums[l]
                    sums[c][l].p.withUnsafeMutableBufferPointer { s in
                        ws.p.withUnsafeBufferPointer { w in
                            for i in 0..<s.count { s[i] /= max(w[i], 1e-12) }
                        }
                    }
                }
                let plane = ExposureFusion.collapse(sums[c])
                sums[c] = []
                out.withUnsafeMutableBufferPointer { o in
                    plane.p.withUnsafeBufferPointer { v in
                        ExposureFusion.rows(height) { y in
                            let row = y * width
                            for x in 0..<width {
                                let f = min(max(v[row + x], 0), 1)
                                o[(row + x) * 4 + c] = UInt8(f * 255 + 0.5)
                            }
                        }
                    }
                }
            }
            return out
        }
    }

    /// Pyramid depth: halve until the shorter side is below 16 pixels (about 8 levels for a 12 MP photo).
    static func levelCount(width: Int, height: Int) -> Int {
        var n = 1, s = min(width, height)
        while s >= 32 { s = (s + 1) / 2; n += 1 }
        return n
    }

    /// Mertens weight of each pixel: (contrast + floor) x (saturation + floor) x well-exposedness, times keep.
    static func weightPlane(rgba: UnsafeBufferPointer<UInt8>, width: Int, height: Int, weights: Weights,
                            keep: ((Int, Int) -> Float)?) -> Plane {
        var out = Plane(width, height)
        let inv2s2 = 1 / (2 * weights.sigma * weights.sigma)
        // Well-exposedness of one 8-bit value, as a table.
        let wellTable = (0..<256).map { v -> Float in let d = Float(v) / 255 - 0.5; return exp(-d * d * inv2s2) }
        out.p.withUnsafeMutableBufferPointer { o in
            wellTable.withUnsafeBufferPointer { well in
                rows(height) { y in
                    let ym = max(y - 1, 0), yp = min(y + 1, height - 1)
                    func grey(_ x: Int, _ yy: Int) -> Float {
                        let i = (yy * width + x) * 4
                        return (0.2126 * Float(rgba[i]) + 0.7152 * Float(rgba[i + 1]) + 0.0722 * Float(rgba[i + 2])) / 255
                    }
                    for x in 0..<width {
                        let i = (y * width + x) * 4
                        let r = Float(rgba[i]) / 255, g = Float(rgba[i + 1]) / 255, b = Float(rgba[i + 2]) / 255
                        let centre = 0.2126 * r + 0.7152 * g + 0.0722 * b
                        let lap = 4 * centre - grey(max(x - 1, 0), y) - grey(min(x + 1, width - 1), y) - grey(x, ym) - grey(x, yp)
                        let mean = (r + g + b) / 3
                        let sat = sqrt(((r - mean) * (r - mean) + (g - mean) * (g - mean) + (b - mean) * (b - mean)) / 3)
                        let wellExposed = well[Int(rgba[i])] * well[Int(rgba[i + 1])] * well[Int(rgba[i + 2])]
                        var w = (abs(lap) + weights.contrastFloor) * (sat + weights.saturationFloor) * wellExposed + 1e-9
                        if let keep { w *= keep(x, y) }
                        o[y * width + x] = max(w, 1e-12)
                    }
                }
            }
        }
        return out
    }

    // MARK: Pyramids (binomial 1-4-6-4-1 kernel, edges clamped)

    static func gaussianPyramid(_ base: Plane, levels: Int) -> [Plane] {
        var out = [base]
        for _ in 1..<max(levels, 1) { out.append(down(out[out.count - 1])) }
        return out
    }

    static func collapse(_ pyramid: [Plane]) -> Plane {
        var current = pyramid[pyramid.count - 1]
        for l in stride(from: pyramid.count - 2, through: 0, by: -1) {
            var next = up(current, width: pyramid[l].width, height: pyramid[l].height)
            next.p.withUnsafeMutableBufferPointer { n in pyramid[l].p.withUnsafeBufferPointer { a in
                for i in 0..<n.count { n[i] += a[i] }
            } }
            current = next
        }
        return current
    }

    /// Blur with 1-4-6-4-1 / 16 and keep every other pixel: ((w + 1) / 2) x ((h + 1) / 2).
    static func down(_ src: Plane) -> Plane {
        let w = src.width, h = src.height, w2 = (w + 1) / 2, h2 = (h + 1) / 2
        var mid = Plane(w2, h)
        src.p.withUnsafeBufferPointer { s in mid.p.withUnsafeMutableBufferPointer { m in
            rows(h) { y in
                let r = y * w
                for i in 0..<w2 {
                    let x = 2 * i
                    let a = s[r + max(x - 2, 0)], b = s[r + max(x - 1, 0)], c = s[r + x]
                    let d = s[r + min(x + 1, w - 1)], e = s[r + min(x + 2, w - 1)]
                    m[y * w2 + i] = (a + 4 * b + 6 * c + 4 * d + e) / 16
                }
            }
        } }
        var out = Plane(w2, h2)
        mid.p.withUnsafeBufferPointer { m in out.p.withUnsafeMutableBufferPointer { o in
            rows(h2) { j in
                let y = 2 * j
                let ra = max(y - 2, 0) * w2, rb = max(y - 1, 0) * w2, rc = y * w2
                let rd = min(y + 1, h - 1) * w2, re = min(y + 2, h - 1) * w2
                for i in 0..<w2 {
                    o[j * w2 + i] = (m[ra + i] + 4 * m[rb + i] + 6 * m[rc + i] + 4 * m[rd + i] + m[re + i]) / 16
                }
            }
        } }
        return out
    }

    /// The inverse step: zeros between the pixels, blurred with 4 x the kernel, to width x height.
    static func up(_ src: Plane, width w: Int, height h: Int) -> Plane {
        let sw = src.width, sh = src.height
        var mid = Plane(w, sh)
        src.p.withUnsafeBufferPointer { s in mid.p.withUnsafeMutableBufferPointer { m in
            rows(sh) { y in
                let r = y * sw
                for x in 0..<w {
                    let i = x / 2
                    if x % 2 == 0 {
                        m[y * w + x] = (s[r + max(i - 1, 0)] + 6 * s[r + i] + s[r + min(i + 1, sw - 1)]) / 8
                    } else {
                        m[y * w + x] = (s[r + i] + s[r + min(i + 1, sw - 1)]) / 2
                    }
                }
            }
        } }
        var out = Plane(w, h)
        mid.p.withUnsafeBufferPointer { m in out.p.withUnsafeMutableBufferPointer { o in
            rows(h) { y in
                let j = y / 2
                if y % 2 == 0 {
                    let ra = max(j - 1, 0) * w, rb = j * w, rc = min(j + 1, sh - 1) * w
                    for x in 0..<w { o[y * w + x] = (m[ra + x] + 6 * m[rb + x] + m[rc + x]) / 8 }
                } else {
                    let ra = j * w, rb = min(j + 1, sh - 1) * w
                    for x in 0..<w { o[y * w + x] = (m[ra + x] + m[rb + x]) / 2 }
                }
            }
        } }
        return out
    }

    static func add(_ a: Plane, into sum: inout Plane) {
        sum.p.withUnsafeMutableBufferPointer { s in a.p.withUnsafeBufferPointer { v in
            for i in 0..<s.count { s[i] += v[i] }
        } }
    }

    static func addProduct(_ a: Plane, _ b: Plane, into sum: inout Plane) {
        sum.p.withUnsafeMutableBufferPointer { s in a.p.withUnsafeBufferPointer { x in b.p.withUnsafeBufferPointer { y in
            for i in 0..<s.count { s[i] += x[i] * y[i] }
        } } }
    }

    /// sum += (a - b) * w: one Laplacian level, weighted, without making the level.
    static func addDifferenceProduct(_ a: Plane, _ b: Plane, _ w: Plane, into sum: inout Plane) {
        sum.p.withUnsafeMutableBufferPointer { s in a.p.withUnsafeBufferPointer { x in b.p.withUnsafeBufferPointer { y in
            w.p.withUnsafeBufferPointer { k in
                for i in 0..<s.count { s[i] += (x[i] - y[i]) * k[i] }
            }
        } } }
    }

    /// Runs `body(y)` for every row, in bands across the cores.
    static func rows(_ height: Int, _ body: (Int) -> Void) {
        let bands = min(height, max(1, ProcessInfo.processInfo.activeProcessorCount * 2))
        guard bands > 1, height >= 64 else { for y in 0..<height { body(y) }; return }
        DispatchQueue.concurrentPerform(iterations: bands) { b in
            let start = height * b / bands, end = height * (b + 1) / bands
            for y in start..<end { body(y) }
        }
    }
}
