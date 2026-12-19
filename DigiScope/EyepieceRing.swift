//
// File: DigiScope/EyepieceRing.swift
// Description: Finds the eyepiece's image circle in a live frame (operator 2026-12-19: zoom so the round black ring is
//              not visible; "the phone should not use the black on the edges"; "it may not be exactly on center so we
//              should not have that be a criteria"). Works on a small greyscale copy of the frame:
//                1. dark and bright are split by the frame's own histogram (Otsu), never a fixed level;
//                2. the rays start from the middle of the bright area, wherever it is, not from the frame's centre;
//                3. along each of 72 rays the edge is where the picture turns dark for good; a circle is fitted to the
//                   edges (least squares, outliers dropped, refitted);
//                4. a ring counts only when the corners are dark, enough rays found an edge and the edges lie on a
//                   circle; a dark subject or a picture with no ring gives "none".
//              From the circle: the zoom factor that just crops the ring away (digital zoom crops around the frame's
//              centre, so an off-centre circle needs more, and the offset is reported so the adapter can be nudged),
//              and the mean brightness inside the circle only, for metering on the image alone.
//              Pure (no camera), checked on a Mac: Tools/EyepieceRing/EyepieceRingCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
//

import Foundation

enum EyepieceRing {
    struct Ring: Equatable {
        /// Circle centre as a fraction of the frame (0...1, x right, y down).
        var centreX: Double
        var centreY: Double
        /// Radius as a fraction of the frame's height.
        var radius: Double
        /// How much more zoom just crops the ring away (1 = none needed).
        var fitFactor: Double
        /// Mean brightness inside the circle (0...255), for metering on the image only.
        var insideMean: Double
        /// Mean brightness of the whole frame (0...255), what the phone's own metering mostly sees.
        var frameMean: Double
        /// Share of the frame outside the circle (0...1).
        var darkShare: Double
        /// Circle centre's offset from the frame's centre, as a fraction of the frame's height (x right, y down).
        var offsetX: Double { (centreX - 0.5) * aspect }
        var offsetY: Double { centreY - 0.5 }
        var aspect: Double
    }

    enum Result: Equatable {
        case ring(Ring)
        case none(String)
    }

    /// Margin kept inside the circle when fitting the zoom (its edge is soft).
    static let edgeMargin = 0.04
    /// The smallest image circle taken for an eyepiece's (fraction of the frame's height), and the most zoom a fit may ask.
    static let minRadius = 0.2
    static let maxFit = 8.0

    /// `luma`: width × height, rows top first, 0...255.
    static func find(luma: [UInt8], width w: Int, height h: Int) -> Result {
        guard w >= 16, h >= 16, luma.count >= w * h else { return .none("frame too small") }
        // 1. Dark / bright split from the frame's own histogram (Otsu).
        var hist = [Int](repeating: 0, count: 256)
        var sum = 0
        for v in luma.prefix(w * h) { hist[Int(v)] += 1; sum += Int(v) }
        let total = w * h
        let frameMean = Double(sum) / Double(total)
        var bestT = 0, bestVar = -1.0, wB = 0, sumB = 0
        for t in 0..<256 {
            wB += hist[t]; sumB += t * hist[t]
            let wF = total - wB
            if wB == 0 || wF == 0 { continue }
            let mB = Double(sumB) / Double(wB), mF = Double(sum - sumB) / Double(wF)
            let v = Double(wB) * Double(wF) * (mB - mF) * (mB - mF)
            if v > bestVar { bestVar = v; bestT = t }
        }
        // Too little contrast between dark and bright: no ring to find (a plain picture, or too dark to tell).
        var darkMean = 0.0, brightMean = 0.0, nD = 0, nB = 0
        for t in 0..<256 where hist[t] > 0 {
            if t <= bestT { darkMean += Double(t * hist[t]); nD += hist[t] } else { brightMean += Double(t * hist[t]); nB += hist[t] }
        }
        guard nD > 0, nB > 0 else { return .none("one brightness only") }
        darkMean /= Double(nD); brightMean /= Double(nB)
        guard brightMean >= 20, brightMean - darkMean >= 15, darkMean < 0.5 * brightMean else {
            return .none(String(format: "no dark edge (dark %.0f, bright %.0f)", darkMean, brightMean))
        }
        let threshold = (darkMean + brightMean) / 2
        func at(_ x: Int, _ y: Int) -> Double { Double(luma[y * w + x]) }

        // 2. Start from the middle of the bright area.
        var cx = 0.0, cy = 0.0, n = 0.0
        for y in 0..<h { for x in 0..<w where at(x, y) > threshold { cx += Double(x); cy += Double(y); n += 1 } }
        // A circle of the smallest accepted radius (a fifth of the height) covers about 9% of a 4:3 frame.
        guard n > Double(total) * 0.07 else { return .none("bright area too small") }
        cx /= n; cy /= n

        // 3. Rays: the edge is where the picture turns dark and stays dark for 3 px.
        var edges: [(Double, Double)] = []
        var open = 0
        let rays = 72
        for k in 0..<rays {
            let a = Double(k) * 2 * .pi / Double(rays)
            let dx = cos(a), dy = sin(a)
            var r = 1.0, edge: (Double, Double)?
            var darkRun = 0
            while true {
                let x = Int((cx + dx * r).rounded()), y = Int((cy + dy * r).rounded())
                if x < 0 || y < 0 || x >= w || y >= h { break }
                if at(x, y) <= threshold {
                    darkRun += 1
                    if darkRun == 3 { edge = (cx + dx * (r - 2.5), cy + dy * (r - 2.5)); break }
                } else { darkRun = 0 }
                r += 1
            }
            if let edge { edges.append(edge) } else { open += 1 }
        }
        guard edges.count >= 12 else { return .none("edge found on \(edges.count) of \(rays) rays") }

        // Circle fit (Kåsa least squares), outliers dropped, refitted.
        func fit(_ p: [(Double, Double)]) -> (Double, Double, Double)? {
            var sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0, sxz = 0.0, syz = 0.0, sz = 0.0
            let m = Double(p.count)
            for (x, y) in p {
                let z = x * x + y * y
                sx += x; sy += y; sxx += x * x; syy += y * y; sxy += x * y; sxz += x * z; syz += y * z; sz += z
            }
            // Solve [sxx sxy sx; sxy syy sy; sx sy m] [A B C] = [sxz syz sz]; centre (A/2, B/2).
            let a = [[sxx, sxy, sx], [sxy, syy, sy], [sx, sy, m]], b = [sxz, syz, sz]
            func det(_ q: [[Double]]) -> Double {
                q[0][0] * (q[1][1] * q[2][2] - q[1][2] * q[2][1]) - q[0][1] * (q[1][0] * q[2][2] - q[1][2] * q[2][0])
                    + q[0][2] * (q[1][0] * q[2][1] - q[1][1] * q[2][0])
            }
            let d = det(a)
            guard abs(d) > 1e-9 else { return nil }
            var sol = [0.0, 0.0, 0.0]
            for i in 0..<3 {
                var q = a
                for r in 0..<3 { q[r][i] = b[r] }
                sol[i] = det(q) / d
            }
            let ccx = sol[0] / 2, ccy = sol[1] / 2
            let rr = sol[2] + ccx * ccx + ccy * ccy
            guard rr > 0 else { return nil }
            return (ccx, ccy, rr.squareRoot())
        }
        guard var c = fit(edges) else { return .none("no circle fits the edges") }
        let kept = edges.filter { abs(hypot($0.0 - c.0, $0.1 - c.1) - c.2) < max(2, c.2 * 0.06) }
        guard kept.count >= 12, let refit = fit(kept) else { return .none("edges do not lie on a circle") }
        c = refit
        let spread = kept.map { abs(hypot($0.0 - c.0, $0.1 - c.1) - c.2) }.reduce(0, +) / Double(kept.count)
        guard spread < max(1.5, c.2 * 0.04) else { return .none(String(format: "edges spread %.1f px from a circle", spread)) }

        // A real eyepiece circle is large, holds most of the bright area, and can be cropped by a sensible zoom: indoors
        // without a scope (iPhone 12, 2026-12-19) a dark room gave "circles" of 1% of the frame height, fit ×64.
        let radiusShare = c.2 / Double(h)
        guard radiusShare >= minRadius else { return .none(String(format: "circle too small (%.2f of the height)", radiusShare)) }
        let circlePixels = Double.pi * c.2 * c.2
        guard n >= 0.5 * min(circlePixels, Double(total)), n <= 1.6 * circlePixels else {
            return .none(String(format: "bright area (%.0f px) is not the circle (%.0f px)", n, circlePixels))
        }

        // 4. The corners must be dark (outside the circle and below the threshold).
        let patch = max(2, min(w, h) / 12)
        var cornersDark = 0
        for (x0, y0) in [(0, 0), (w - patch, 0), (0, h - patch), (w - patch, h - patch)] {
            var s = 0.0
            for y in y0..<(y0 + patch) { for x in x0..<(x0 + patch) { s += at(x, y) } }
            if s / Double(patch * patch) <= threshold { cornersDark += 1 }
        }
        guard cornersDark >= 2 else { return .none("corners not dark (\(cornersDark) of 4)") }

        // Brightness inside the circle only, and the share outside it.
        var inSum = 0.0, inN = 0.0
        let r2 = (c.2 * 0.95) * (c.2 * 0.95)
        for y in 0..<h {
            let ddy = Double(y) - c.1
            for x in 0..<w {
                let ddx = Double(x) - c.0
                if ddx * ddx + ddy * ddy <= r2 { inSum += at(x, y); inN += 1 }
            }
        }
        let insideMean = inN > 0 ? inSum / inN : frameMean
        let circleArea = Double.pi * c.2 * c.2
        let darkShare = max(0, min(1, 1 - min(circleArea, Double(total)) / Double(total)))
        let factor = fitFactor(centreX: c.0, centreY: c.1, radius: c.2, width: Double(w), height: Double(h))
        guard factor <= maxFit else { return .none(String(format: "no sensible zoom crops it (×%.1f)", factor)) }
        return .ring(Ring(centreX: c.0 / Double(w), centreY: c.1 / Double(h), radius: c.2 / Double(h),
                          fitFactor: factor, insideMean: insideMean, frameMean: frameMean, darkShare: darkShare,
                          aspect: Double(w) / Double(h)))
    }

    /// The smallest zoom factor ≥ 1 after which the frame (cropped around its centre) lies inside the circle, less a
    /// margin. Pixels; the frame's centre is (width/2, height/2).
    static func fitFactor(centreX: Double, centreY: Double, radius: Double, width: Double, height: Double) -> Double {
        let r = radius * (1 - edgeMargin)
        func fits(_ z: Double) -> Bool {
            let hw = width / (2 * z), hh = height / (2 * z)
            for sx in [-1.0, 1.0] { for sy in [-1.0, 1.0] {
                if hypot(width / 2 + sx * hw - centreX, height / 2 + sy * hh - centreY) > r { return false }
            } }
            return true
        }
        if fits(1) { return 1 }
        var lo = 1.0, hi = 64.0
        guard fits(hi) else { return hi }   // the frame's centre lies outside the circle: no zoom helps
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if fits(mid) { hi = mid } else { lo = mid }
        }
        return hi
    }

    /// The exposure correction (EV) that brings the image inside the circle to what the phone's metering aims for on
    /// the whole frame: the black edge made it brighten everything. Negative = darker. Clamped to -3...+1.
    static func meteringCorrection(insideMean: Double, frameMean: Double) -> Double {
        guard insideMean > 1, frameMean > 1 else { return 0 }
        return max(-3, min(1, log2(frameMean / insideMean)))
    }
}
