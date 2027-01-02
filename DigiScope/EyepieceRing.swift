//
// File: DigiScope/EyepieceRing.swift
// Description: Finds the eyepiece's image circle in a live frame (operator 2026-12-19: zoom so the round black ring is
//              not visible; "the phone should not use the black on the edges"; "it may not be exactly on center so we
//              should not have that be a criteria"). Works on a small greyscale copy of the frame:
//                1. dark and bright are split by the frame's own histogram (Otsu), never a fixed level;
//                2. the rays start from the middle of the bright area, wherever it is, not from the frame's centre;
//                3. along each of 72 rays the edge is where the picture turns dark for good (dark from there to the
//                   frame's edge); the circle is chosen by consensus (the circle through three edges that most edges
//                   agree with) and fitted to the edges on it (Taubin's algebraic fit);
//                4. a ring counts only when the corners are dark, enough rays found an edge, the edges lie on a
//                   circle whose centre is in the frame and they cover at least 150° of it (a circle cut by the
//                   frame's edges is found from its visible arcs); a dark subject or a picture with no ring gives "none".
//              From the circle: the zoom factor that just crops the ring away (digital zoom crops around the frame's
//              centre, so an off-centre circle needs more, and the offset is reported so the adapter can be nudged),
//              and the mean brightness inside the circle only, for metering on the image alone.
//              Zoom (on-scope test 2026-12-25, the same rules as Android's EyepieceRing.kt): rings are kept in zoom-1
//              terms, so Fit sets the same zoom from any zoom; RingKeeper keeps a ring seen at a lower zoom while
//              zooming in shows too little of it; RingWatch decides what is published, the metering correction and the
//              log lines (CameraModel.ringMeasured).
//              Pure (no camera), checked on a Mac: Tools/EyepieceRing/EyepieceRingCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes):
//              partial circles, ring kept while zoomed in, each frame read with its own zoom
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis):
//              Taubin circle fit in place of Kåsa (less pull towards small circles on partial rings)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              build13 ring flapping): a kept ring that should be wholly in view is let go only after 3 s unseen, not on
//              one missed frame (the metering correction flapped -0.8 / 0 EV); [RING_BRIDGED] counts the frames bridged
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a08f7c27d5a372940): "none" carries a typed reason (NoRing.Kind; saysNoTelescope for the
//              No telescope seen suggestion), not text only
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
        /// How much of the circle's edge was seen (degrees, 10° steps): under 360 when the frame cuts the circle.
        var arcDegrees: Int = 360
    }

    enum Result: Equatable {
        case ring(Ring)
        case none(NoRing)
    }

    /// Why the finder found no ring, as a typed reason (the smart suggestion "No telescope seen" reads the kind, never
    /// the text; operator 2027-01-01) and the text for the log. A plain string literal is an `.other` reason.
    struct NoRing: Equatable, CustomStringConvertible, ExpressibleByStringLiteral {
        enum Kind: String, CaseIterable {
            case frameTooSmall, oneBrightness, noDarkEdge, brightAreaTooSmall, fewEdges, noCircle, notOnCircle, edgesSpread,
                 centreOutside, partialArc, circleTooSmall, brightNotCircle, cornersNotDark, zoomTooBig, noFrame, other

            /// The brief's two daylight reasons: "no dark edge" (dark and bright too close) and "corners not dark".
            var daylight: Bool { self == .noDarkEdge || self == .cornersNotDark }
            /// Reasons that say the finder saw the picture and found no circle in it. On the iPhone 12 on a desk with no
            /// telescope (2027-01-01 21:5x) the finder said notOnCircle 53 of 58 times at 1× (noDarkEdge once), and
            /// partialArc 56 of 58 at 2.1×; so the daylight reasons alone never fire in a room. Left out: a dark or plain
            /// picture (brightAreaTooSmall, oneBrightness, frameTooSmall, noFrame, other) and partialArc (handled by
            /// NoRing.saysNoTelescope: only with a dark side that is not black).
            var noCircleFound: Bool {
                switch self {
                case .noDarkEdge, .cornersNotDark, .fewEdges, .noCircle, .notOnCircle, .edgesSpread, .centreOutside,
                     .circleTooSmall, .brightNotCircle, .zoomTooBig: return true
                default: return false
                }
            }
        }

        /// An eyepiece's surround is near black (synthetic 6 of 255; the metering brightens the image, not the black),
        /// so an arc whose dark side is at least this bright is a room's darker part, not an eyepiece (desk 2027-01-01:
        /// partialArc with the dark side at 50–69).
        static let blackSurround = 25.0

        /// This reading says "no telescope" for the No telescope seen suggestion (which also needs zoom ≤ 1.2×, where a
        /// real circle is found whole, and no circle found in 3 of the last 10 readings): a reason that found no circle,
        /// or an arc whose dark side is not black. An arc with a black surround (a telescope zoomed in) never counts.
        var saysNoTelescope: Bool {
            if kind == .partialArc { return (dark ?? 0) >= Self.blackSurround }
            return kind.noCircleFound
        }
        var kind: Kind
        var text: String
        /// The dark side's mean brightness (0–255) when the finder got that far: an eyepiece's surround is near black, a
        /// scene's darker parts are not ([RING_REASONS] buckets partialArc by it).
        var dark: Double?
        init(_ kind: Kind, _ text: String, dark: Double? = nil) { self.kind = kind; self.text = text; self.dark = dark }
        init(stringLiteral text: String) { self.init(.other, text) }
        var description: String { text }
    }

    /// Margin kept inside the circle when fitting the zoom (its edge is soft).
    static let edgeMargin = 0.04
    /// The smallest image circle taken for an eyepiece's (fraction of the frame's height), and the most zoom a fit may ask.
    static let minRadius = 0.2
    static let maxFit = 8.0

    /// Taubin's algebraic circle fit (research 2026-12-27, live analysis item 9; Al-Sharadqah & Chernov,
    /// https://arxiv.org/abs/0907.0421, after Chernov's CircleFitByTaubin): the same cost as the Kåsa fit used up to
    /// build 11, but without Kåsa's pull towards smaller circles on short arcs. A radius read too small made Fit
    /// under-zoom and leave black corners on a partial ring. Non-iterative apart from a few Newton steps on a cubic;
    /// about 72 points at 2 Hz, so its cost is negligible (well under 0.01 ms). Returns centre x, y and radius.
    static func taubinFit(_ p: [(Double, Double)]) -> (Double, Double, Double)? {
        guard p.count >= 3 else { return nil }
        let n = Double(p.count)
        var mx = 0.0, my = 0.0
        for (x, y) in p { mx += x; my += y }
        mx /= n; my /= n
        var mxx = 0.0, myy = 0.0, mxy = 0.0, mxz = 0.0, myz = 0.0, mzz = 0.0
        for (x0, y0) in p {
            let x = x0 - mx, y = y0 - my, z = x * x + y * y
            mxx += x * x; myy += y * y; mxy += x * y; mxz += x * z; myz += y * z; mzz += z * z
        }
        mxx /= n; myy /= n; mxy /= n; mxz /= n; myz /= n; mzz /= n
        let mz = mxx + myy
        let covXY = mxx * myy - mxy * mxy
        let varZ = mzz - mz * mz
        let a3 = 4 * mz
        let a2 = -3 * mz * mz - mzz
        let a1 = varZ * mz + 4 * covXY * mz - mxz * mxz - myz * myz
        let a0 = mxz * (mxz * myy - myz * mxy) + myz * (myz * mxx - mxz * mxy) - varZ * covXY
        let a22 = a2 + a2, a33 = 3 * a3
        var x = 0.0, y = a0
        for _ in 0..<99 {
            let dy = a1 + x * (a22 + a33 * x)
            guard dy != 0 else { break }
            let xNew = x - y / dy
            if xNew == x || !xNew.isFinite { break }
            let yNew = a0 + xNew * (a1 + xNew * (a2 + xNew * a3))
            if abs(yNew) >= abs(y) { break }
            x = xNew; y = yNew
        }
        let det = x * x - x * mz + covXY
        guard abs(det) > 1e-12 else { return nil }
        let cx = (mxz * (myy - x) - myz * mxy) / det / 2
        let cy = (myz * (mxx - x) - mxz * mxy) / det / 2
        let r2 = cx * cx + cy * cy + mz
        guard r2 > 0, cx.isFinite, cy.isFinite else { return nil }
        return (cx + mx, cy + my, r2.squareRoot())
    }

    /// The Kåsa least-squares circle fit used up to build 11. It is kept so the Mac check can show the Taubin fit's
    /// smaller bias on partial arcs; the finder no longer uses it.
    static func kasaFit(_ p: [(Double, Double)]) -> (Double, Double, Double)? {
        var sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0, sxz = 0.0, syz = 0.0, sz = 0.0
        let m = Double(p.count)
        for (x, y) in p {
            let z = x * x + y * y
            sx += x; sy += y; sxx += x * x; syy += y * y; sxy += x * y; sxz += x * z; syz += y * z; sz += z
        }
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

    /// `luma`: width × height, rows top first, 0...255.
    static func find(luma: [UInt8], width w: Int, height h: Int) -> Result {
        guard w >= 16, h >= 16, luma.count >= w * h else { return .none(NoRing(.frameTooSmall, "frame too small")) }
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
        guard nD > 0, nB > 0 else { return .none(NoRing(.oneBrightness, "one brightness only")) }
        darkMean /= Double(nD); brightMean /= Double(nB)
        guard brightMean >= 20, brightMean - darkMean >= 15, darkMean < 0.5 * brightMean else {
            return .none(NoRing(.noDarkEdge, String(format: "no dark edge (dark %.0f, bright %.0f)", darkMean, brightMean)))
        }
        let threshold = (darkMean + brightMean) / 2
        func at(_ x: Int, _ y: Int) -> Double { Double(luma[y * w + x]) }

        // 2. Start from the middle of the bright area.
        var cx = 0.0, cy = 0.0, n = 0.0
        for y in 0..<h { for x in 0..<w where at(x, y) > threshold { cx += Double(x); cy += Double(y); n += 1 } }
        // A circle of the smallest accepted radius (a fifth of the height) covers about 9% of a 4:3 frame.
        guard n > Double(total) * 0.07 else { return .none(NoRing(.brightAreaTooSmall, "bright area too small")) }
        cx /= n; cy /= n

        // 3. Rays: the edge is where the picture turns dark for good, dark from there to the frame's edge (3 px at
        //    least). A ray still bright at the frame's edge has none (the frame cuts the circle there). A dark subject
        //    inside the circle (a branch) is crossed, not taken for the edge (2026-12-25: it was, up to 2026-12-24).
        var edges: [(Double, Double)] = []
        let rays = 72
        for k in 0..<rays {
            let a = Double(k) * 2 * .pi / Double(rays)
            let dx = cos(a), dy = sin(a)
            var r = 1.0
            var lastBright: Double?
            var darkRun = 0
            while true {
                let x = Int((cx + dx * r).rounded()), y = Int((cy + dy * r).rounded())
                if x < 0 || y < 0 || x >= w || y >= h { break }
                if at(x, y) <= threshold { darkRun += 1 } else { darkRun = 0; lastBright = r }
                r += 1
            }
            if let lastBright, darkRun >= 3 { edges.append((cx + dx * (lastBright + 0.5), cy + dy * (lastBright + 0.5))) }
        }
        guard edges.count >= 12 else { return .none(NoRing(.fewEdges, "edge found on \(edges.count) of \(rays) rays")) }

        // Circle fit (Taubin, EyepieceRing.taubinFit), outliers dropped, refitted.
        func fit(_ p: [(Double, Double)]) -> (Double, Double, Double)? { EyepieceRing.taubinFit(p) }
        // Which edges lie on a circle: within 6% of its radius (2 px at least).
        func onCircle(_ c: (Double, Double, Double)) -> [(Double, Double)] {
            edges.filter { abs(hypot($0.0 - c.0, $0.1 - c.1) - c.2) < max(2, c.2 * 0.06) }
        }
        // Partial circles (on-scope test 2026-12-25, 60×: the frame's edges cut the circle, and one least-squares fit
        // over every edge, stray ones included, gave "edges do not lie on a circle"): the circle is first chosen by
        // consensus, the circle through three edges a third (then a quarter) of the edges apart that most edges agree
        // with, then fitted by least squares to the edges on it, twice.
        guard let first = consensus(edges, limit: 4 * Double(max(w, h)), agree: { onCircle($0).count }) else {
            return .none(NoRing(.noCircle, "no circle fits the edges"))
        }
        var c = first
        var kept = onCircle(c)
        for _ in 0..<2 {
            guard kept.count >= 12, let refit = fit(kept) else { break }
            c = refit
            kept = onCircle(c)
        }
        guard kept.count >= 12 else { return .none(NoRing(.notOnCircle, "edges do not lie on a circle")) }
        let spread = kept.map { abs(hypot($0.0 - c.0, $0.1 - c.1) - c.2) }.reduce(0, +) / Double(kept.count)
        guard spread < max(1.5, c.2 * 0.04) else { return .none(NoRing(.edgesSpread, String(format: "edges spread %.1f px from a circle", spread))) }
        // The circle's centre must be in the frame, and its edge seen over at least minArcDegrees (150°). On an arc of
        // θ an edge error of 1 px moves the radius by about 1 / (1 − cos(θ/2)) px: 1 px at 180°, 1.35 at 150°, 2 at
        // 120°, 3.4 at 90°. At 150° that is 2% of a 60× circle's radius (67 px of 160), half the 4% margin Fit keeps,
        // so Fit still crops the ring; a shorter arc could leave black corners. Measured in 10° steps of the edges
        // found, which read 20°–30° under the true arc where the frame cuts it (the 60× circle: 200° of 219°).
        guard c.0 >= 0, c.0 <= Double(w), c.1 >= 0, c.1 <= Double(h) else {
            return .none(NoRing(.centreOutside, String(format: "circle centre outside the frame (%.2f,%.2f)", c.0 / Double(w), c.1 / Double(h))))
        }
        let arc = arcSeen(kept, centreX: c.0, centreY: c.1)
        guard arc >= minArcDegrees else { return .none(NoRing(.partialArc, "only \(arc)° of the circle's edge seen (needs \(minArcDegrees)°)", dark: darkMean)) }

        // A real eyepiece circle is large, holds most of the bright area, and can be cropped by a sensible zoom: indoors
        // without a scope (iPhone 12, 2026-12-19) a dark room gave "circles" of 1% of the frame height, fit ×64.
        let radiusShare = c.2 / Double(h)
        guard radiusShare >= minRadius else { return .none(NoRing(.circleTooSmall, String(format: "circle too small (%.2f of the height)", radiusShare))) }
        // The circle's area inside the frame (a circle cut by the frame's edges has less there than π r²).
        var circlePixels = 0.0
        for y in 0..<h {
            let ddy = Double(y) - c.1
            for x in 0..<w { let ddx = Double(x) - c.0; if ddx * ddx + ddy * ddy <= c.2 * c.2 { circlePixels += 1 } }
        }
        guard n >= 0.5 * circlePixels, n <= 1.6 * circlePixels else {
            return .none(NoRing(.brightNotCircle, String(format: "bright area (%.0f px) is not the circle (%.0f px)", n, circlePixels)))
        }

        // 4. The corners must be dark (outside the circle and below the threshold).
        let patch = max(2, min(w, h) / 12)
        var cornersDark = 0
        for (x0, y0) in [(0, 0), (w - patch, 0), (0, h - patch), (w - patch, h - patch)] {
            var s = 0.0
            for y in y0..<(y0 + patch) { for x in x0..<(x0 + patch) { s += at(x, y) } }
            if s / Double(patch * patch) <= threshold { cornersDark += 1 }
        }
        guard cornersDark >= 2 else { return .none(NoRing(.cornersNotDark, "corners not dark (\(cornersDark) of 4)")) }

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
        let darkShare = max(0, min(1, 1 - circlePixels / Double(total)))
        let factor = fitFactor(centreX: c.0, centreY: c.1, radius: c.2, width: Double(w), height: Double(h))
        guard factor <= maxFit else { return .none(NoRing(.zoomTooBig, String(format: "no sensible zoom crops it (×%.1f)", factor))) }
        return .ring(Ring(centreX: c.0 / Double(w), centreY: c.1 / Double(h), radius: c.2 / Double(h),
                          fitFactor: factor, insideMean: insideMean, frameMean: frameMean, darkShare: darkShare,
                          aspect: Double(w) / Double(h), arcDegrees: arc))
    }

    /// The least edge arc a circle is taken from (degrees, see find).
    static let minArcDegrees = 150

    /// The circle most edges agree with, among those through three edges a third and then a quarter of the edges apart
    /// (deterministic, the same on Android): centre x, y and radius in px. Circles larger than `limit` are skipped; on a
    /// tie the first wins.
    static func consensus(_ p: [(Double, Double)], limit: Double,
                          agree: ((Double, Double, Double)) -> Int) -> (Double, Double, Double)? {
        let n = p.count
        var best: (Double, Double, Double)?
        var bestCount = 0
        for step in [n / 3, n / 4] where step >= 1 {
            for i in 0..<n {
                guard let c = through(p[i], p[(i + step) % n], p[(i + 2 * step) % n]), c.2 <= limit else { continue }
                let count = agree(c)
                if count > bestCount { bestCount = count; best = c }
            }
        }
        return best
    }

    /// The circle through three points, or nil when they (nearly) lie on a line.
    static func through(_ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double)) -> (Double, Double, Double)? {
        let d = 2 * (a.0 * (b.1 - c.1) + b.0 * (c.1 - a.1) + c.0 * (a.1 - b.1))
        guard abs(d) > 1e-6 else { return nil }
        let a2 = a.0 * a.0 + a.1 * a.1, b2 = b.0 * b.0 + b.1 * b.1, c2 = c.0 * c.0 + c.1 * c.1
        let x = (a2 * (b.1 - c.1) + b2 * (c.1 - a.1) + c2 * (a.1 - b.1)) / d
        let y = (a2 * (c.0 - b.0) + b2 * (a.0 - c.0) + c2 * (b.0 - a.0)) / d
        return (x, y, hypot(a.0 - x, a.1 - y))
    }

    /// How much of the circle's edge the points cover, in degrees, in 10° steps around the centre.
    static func arcSeen(_ p: [(Double, Double)], centreX: Double, centreY: Double) -> Int {
        var bins = Set<Int>()
        for (x, y) in p {
            var deg = atan2(y - centreY, x - centreX) * 180 / .pi
            if deg < 0 { deg += 360 }
            bins.insert(min(35, Int(deg / 10)))
        }
        return bins.count * 10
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

    // MARK: Zoom (on-scope test 2026-12-25: ring lost past about 2×, and a stale frame read with the new zoom)
    //
    // The phone's zoom crops about the frame's centre, so a circle seen in a frame taken at zoom z is the zoom-1 circle
    // scaled by z about the centre. Rings are kept in zoom-1 terms ("normalised"): their fit factor is then the zoom Fit
    // to eyepiece sets, from any zoom, and they stay valid while the zoom changes. Same as Android (EyepieceRing.kt).

    /// A ring seen in a frame taken at `frameZoom`, in zoom-1 terms.
    static func normalize(_ r: Ring, frameZoom: Double) -> Ring { atZoom(r, 1 / frameZoom) }

    /// A zoom-1 ring as it lies in a frame taken at `zoom`. Its fit factor is the further zoom from there (≥ 1).
    static func mapToZoom(_ r1: Ring, zoom: Double) -> Ring { atZoom(r1, zoom) }

    private static func atZoom(_ r: Ring, _ k: Double) -> Ring {
        if k == 1 { return r }
        var o = r
        o.centreX = 0.5 + (r.centreX - 0.5) * k
        o.centreY = 0.5 + (r.centreY - 0.5) * k
        o.radius = r.radius * k
        o.fitFactor = fitFactor(centreX: o.centreX * r.aspect, centreY: o.centreY, radius: o.radius, width: r.aspect, height: 1)
        let area = Double.pi * o.radius * o.radius / r.aspect   // the frame is aspect × 1 in these units
        o.darkShare = max(0, min(1, 1 - min(area, 1)))
        return o
    }

    /// The zoom Fit to eyepiece sets for a zoom-1 ring, within the camera's maximum.
    static func fitZoom(_ r1: Ring, maxZoom: Double) -> Double { min(maxZoom, r1.fitFactor) }

    /// True when the whole circle lies inside the frame (so a frame showing it should have found it).
    static func wholeInView(_ r: Ring) -> Bool {
        let x = r.centreX * r.aspect
        return x - r.radius >= 0 && x + r.radius <= r.aspect && r.centreY - r.radius >= 0 && r.centreY + r.radius <= 1
    }

    /// Frames taken this soon after a zoom change are not read (the change reaches the picture 1–3 frames later).
    static let zoomSettleSeconds = 0.15

    /// iPhone: a frame can be read with the device's current zoom when the zoom is not moving and the frame was taken
    /// (`frameTime`) at least zoomSettleSeconds after the zoom last changed (`changedAt`, same clock).
    static func zoomSettled(frameTime: Double, changedAt: Double, ramping: Bool) -> Bool {
        !ramping && frameTime - changedAt >= zoomSettleSeconds
    }

    /// A frame's zoom matches the zoom asked for (1% for rounding and the camera's own steps).
    static func sameZoom(_ frameZoom: Double, _ requested: Double) -> Bool { abs(frameZoom / requested - 1) <= 0.01 }

    /// Brightness inside `r` (0.95 of its radius, pixels in the frame only) and of the whole frame, and the share of the
    /// frame outside the circle: the metering inputs for a kept ring in the current frame.
    static func measure(luma: [UInt8], width w: Int, height h: Int, ring r: Ring) -> Ring {
        let cx = r.centreX * Double(w), cy = r.centreY * Double(h), rad = r.radius * Double(h)
        let r2 = (rad * 0.95) * (rad * 0.95), full2 = rad * rad
        var all = 0.0, inSum = 0.0, inN = 0, outside = 0
        for y in 0..<h {
            let dy = Double(y) - cy
            for x in 0..<w {
                let v = Double(luma[y * w + x])
                all += v
                let dx = Double(x) - cx, d2 = dx * dx + dy * dy
                if d2 <= r2 { inSum += v; inN += 1 }
                if d2 > full2 { outside += 1 }
            }
        }
        var o = r
        o.frameMean = all / Double(w * h)
        o.insideMean = inN > 0 ? inSum / Double(inN) : o.frameMean
        o.darkShare = Double(outside) / Double(w * h)
        return o
    }

    /// Longest a kept ring is used without being seen again (s), and the phone movement that ends it (rad/s; slow
    /// scope pans stay well below, re-seating the phone in the adapter goes above). Android: MAX_KEEP_MS, MOVE_LIMIT.
    static let maxKeepSeconds = 600.0
    static let moveLimit = 1.5
    /// A kept ring is dropped when the finder sees nothing this long at one zoom while enough of the circle should be
    /// in view (s), or when it is found again at the zoom it was seen at with its centre moved more than keptMoveLimit
    /// (fraction of the frame's height). Follow-up A (on-scope 2026-12-25 10:29). Android: LOST_AFTER_MS, KEPT_MOVE_LIMIT.
    static let lostAfterSeconds = 3.0
    static let keptMoveLimit = 0.05

    /// How much of a circle's edge lies inside the frame (degrees, 10° steps): what the finder could see of it.
    static func arcInView(_ r: Ring) -> Int {
        var bins = Set<Int>()
        let cx = r.centreX * r.aspect
        for k in 0..<72 {
            let a = Double(k) * 5 * .pi / 180
            let x = cx + r.radius * cos(a), y = r.centreY + r.radius * sin(a)
            if x >= 0 && x <= r.aspect && y >= 0 && y <= 1 { bins.insert(k / 2) }
        }
        return bins.count * 10
    }

    // MARK: Hint (follow-up B, operator's adapter, step 2.4 measured 2026-12-25: turning the phone clockwise, as seen
    // looking at the screen, moved the round image right on the screen). Upright-screen directions.

    /// Where the black shows on the upright screen when the circle sits off-centre enough to cost zoom (over 0.05).
    enum Side: String { case blackLeft, blackRight, blackTop, blackBottom }

    /// `offsetX`, `offsetY`: the circle's offset on the upright screen (x right, y down), fraction of the short side
    /// (iPhone: of the portrait picture's height, which the finder reads upright).
    static func side(offsetX x: Double, offsetY y: Double) -> Side? {
        guard max(abs(x), abs(y)) > 0.05 else { return nil }
        if abs(x) >= abs(y) { return x > 0 ? .blackLeft : .blackRight }   // circle right of centre: black on the left
        return y > 0 ? .blackTop : .blackBottom                              // circle low: black at the top
    }

    /// The hint in English, for the log (the screen shows the localised text). Same words as Android.
    static func hintEnglish(_ s: Side) -> String {
        switch s {
        case .blackLeft: return "Black on the left: turn the phone a little anticlockwise"
        case .blackRight: return "Black on the right: turn the phone a little clockwise"
        case .blackTop: return "Black at the top: slide the phone in the adapter"
        case .blackBottom: return "Black at the bottom: slide the phone in the adapter"
        }
    }

    /// `(x * 10).rounded() / 10`.
    static func tenth(_ v: Double) -> Double { (v * 10).rounded() / 10 }
}

/// CameraModel.ringMeasured without the camera (Android: RingWatch): given each reading, decides what is published
/// (only on a real change), the metering correction (auto exposure, not locked, ring seen; changed only by ≥ 0.15 EV,
/// or back to 0) and which log lines to write (the ring when it appears, goes or its fit changes; the correction when
/// it changes). Used on one queue (main).
struct RingWatch {
    /// The ring as published (screen, remote, Fit), in zoom-1 terms, or nil.
    private(set) var published: EyepieceRing.Ring?
    /// The metering correction in use (EV, 0 = none).
    private(set) var bias: Double = 0
    private var lastLog = ""

    struct Outcome { var publishedChanged: Bool; var biasChanged: Bool; var lines: [String] }

    /// `result`: the reading in zoom-1 terms (RingKeeper.Reading.result), so zoom changes alone are not a change; its
    /// means are the current frame's. `frame`: the same ring in the analysed frame, for the log line; `frameZoom`: the
    /// zoom that frame was taken at. `autoExposure`: auto exposure and not locked (the only case the correction applies).
    mutating func measured(_ result: EyepieceRing.Result, frame: EyepieceRing.Ring?, frameZoom: Double, maxZoom: Double,
                           autoExposure: Bool) -> Outcome {
        var ring: EyepieceRing.Ring?
        var why = ""
        switch result {
        case .ring(let r): ring = r
        case .none(let w): why = w.text
        }
        var lines: [String] = []
        let changed: Bool
        switch (published, ring) {
        case (nil, nil): changed = false
        case let (a?, b?): changed = abs(a.fitFactor - b.fitFactor) > 0.04 * a.fitFactor || abs(a.centreX - b.centreX) > 0.02
            || abs(a.centreY - b.centreY) > 0.02
        default: changed = true
        }
        if changed { published = ring }
        var wanted = 0.0
        if let r = ring, autoExposure { wanted = EyepieceRing.tenth(EyepieceRing.meteringCorrection(insideMean: r.insideMean, frameMean: r.frameMean)) }
        var biasChanged = false
        if abs(wanted - bias) >= 0.15 || (wanted == 0 && bias != 0) {
            let was = bias
            bias = wanted
            biasChanged = true
            lines.append(String(format: "eyepiece ring: metering on the image only, correction %+.1f EV (was %+.1f)%@", wanted, was,
                                ring.map { String(format: "; image %.0f, whole frame %.0f of 255", $0.insideMean, $0.frameMean) } ?? "; no ring"))
        }
        // The ring as it lies in the analysed frame; the zoom it crops at is the absolute one.
        let text: String
        if let r = ring {
            let f = frame ?? EyepieceRing.mapToZoom(r, zoom: frameZoom)
            let target = EyepieceRing.fitZoom(r, maxZoom: maxZoom)
            text = String(format: "seen: circle centre %.2f,%.2f, radius %.2f of the frame height, off-centre %+.2f,%+.2f; zoom ×%.2f crops it (%.1f → %.1f); %.0f%% of the frame dark",
                          f.centreX, f.centreY, f.radius, f.offsetX, f.offsetY, target / frameZoom, frameZoom, target, f.darkShare * 100)
                + (f.arcDegrees < 360 ? "; frame cuts the circle, edge seen over \(f.arcDegrees)°" : "")
        } else { text = "none (\(why))" }
        let key = ring.map { String(format: "%.1f %.2f %.2f", $0.fitFactor, $0.centreX, $0.centreY) } ?? "none"
        if key != lastLog, ring != nil || lastLog != "none" {
            lastLog = key
            lines.append("eyepiece ring: \(text)")
        }
        return Outcome(publishedChanged: changed, biasChanged: biasChanged, lines: lines)
    }
}

/// Keeps a ring seen valid while the zoom goes up (on-scope test 2026-12-25: past about 2× too little of the circle is
/// in view, the finder says "none", the metering correction fell back to 0 and Fit had nothing to fit). Every ring
/// found is stored in zoom-1 terms; when a later frame finds none, the kept ring is mapped to that frame's zoom and
/// used, with its brightness measured in that frame, as long as:
///  - the mapped circle is not wholly in view (if it were, the finder would have seen it: the ring is gone or moved);
///  - the phone has not been handled (rotation over `moveLimit` rad/s, e.g. re-seating it in the adapter);
///  - it was last seen less than `maxAge` seconds ago.
/// A ring found again replaces it. Every drop and the first use at each zoom are logged. Android: RingKeeper.
/// Used on one queue (the frame queue).
struct RingKeeper {
    struct Kept { var ring1: EyepieceRing.Ring; var zoomSeen: Double; var seenAt: Double }
    /// `result` in zoom-1 terms (for RingWatch); `frame`: the same ring in the analysed frame (exposure warnings).
    struct Reading { var result: EyepieceRing.Result; var frame: EyepieceRing.Ring?; var usedKept: Bool; var lines: [String] }

    var maxAge = EyepieceRing.maxKeepSeconds
    var moveLimit = EyepieceRing.moveLimit
    var lostAfter = EyepieceRing.lostAfterSeconds
    private(set) var kept: Kept?
    private var lastKeptLogZoom = 0.0
    /// Since when (and at which zoom) the finder has seen nothing while enough of the kept circle should be in view
    /// for it to find one (follow-up A, 2026-12-25).
    private var missSince: Double?
    private var missZoom = 0.0
    /// Frames the kept ring was used through while it should have been found, and when that was last logged (at most
    /// one [RING_BRIDGED] line every 10 s).
    private var bridgedMisses = 0
    private var lastBridgeLog = -Double.infinity

    /// `now`: seconds on any steady clock; `rotation`: the phone's largest rotation (rad/s) since the last reading.
    mutating func next(_ found: EyepieceRing.Result, frameZoom: Double, now: Double, rotation: Double,
                       luma: [UInt8], width w: Int, height h: Int) -> Reading {
        var lines: [String] = []
        func drop(_ why: String) {
            kept = nil; lastKeptLogZoom = 0; missSince = nil
            lines.append("eyepiece ring: kept ring dropped (\(why))")
        }
        if kept != nil && rotation > moveLimit { drop(String(format: "phone moved, %.1f rad/s", rotation)) }
        if case .ring(let r) = found {
            let r1 = EyepieceRing.normalize(r, frameZoom: frameZoom)
            // Seen at this same zoom before and now somewhere else (the phone turned in the adapter): said in the log,
            // and the new circle replaces it.
            if let k = kept, EyepieceRing.sameZoom(k.zoomSeen, frameZoom) {
                let moved = hypot((r1.centreX - k.ring1.centreX) * r1.aspect, r1.centreY - k.ring1.centreY)
                if moved > EyepieceRing.keptMoveLimit {
                    drop(String(format: "circle moved %.2f at zoom %.1f: centre %.2f,%.2f → %.2f,%.2f", moved, frameZoom,
                                k.ring1.centreX, k.ring1.centreY, r1.centreX, r1.centreY))
                }
            }
            kept = Kept(ring1: r1, zoomSeen: frameZoom, seenAt: now); lastKeptLogZoom = 0; missSince = nil
            return Reading(result: .ring(r1), frame: r, usedKept: false, lines: lines)
        }
        guard let k = kept else { return Reading(result: found, frame: nil, usedKept: false, lines: lines) }
        if now - k.seenAt > maxAge {
            drop("not seen whole for \(Int(maxAge)) s")
            return Reading(result: found, frame: nil, usedKept: false, lines: lines)
        }
        let mapped = EyepieceRing.mapToZoom(k.ring1, zoom: frameZoom)
        // Enough of the kept circle should be in view for the finder (whole, or a partial circle) but it finds none:
        // after lostAfter seconds at the same zoom the ring has moved or gone (on-scope 10:29:03: the phone turned
        // slowly in the adapter and the old ring was kept). At the fit zoom too little is in view, so it is kept.
        // The whole-circle case waits too: dropped on one missed frame, a circle found in every other frame (edge seen
        // over about 150°, then 130°) switched the metering correction between -0.8 and 0 EV twice a second (build 13
        // iPhone 12 run 19:51: "exposure response: 12 commands (compensation) over 5829 ms", the screen's EV off the
        // camera's in UC26/UC32/UC34). A phone taken off the scope is still dropped at once by the rotation check.
        let whole = EyepieceRing.wholeInView(mapped)
        if whole || EyepieceRing.arcInView(mapped) >= EyepieceRing.minArcDegrees {
            if let since = missSince, EyepieceRing.sameZoom(missZoom, frameZoom) {
                if now - since >= lostAfter {
                    if whole {
                        var why = ""
                        if case .none(let w) = found { why = w.text }
                        drop(String(format: "the whole circle would be in view at zoom %.1f but none is seen for %.0f s: %@", frameZoom, lostAfter, why))
                    } else {
                        drop(String(format: "not seen again for %.0f s at zoom %.1f", lostAfter, frameZoom))
                    }
                    return Reading(result: found, frame: nil, usedKept: false, lines: lines)
                }
            } else {
                missSince = now; missZoom = frameZoom
            }
            bridgedMisses += 1
            if now - lastBridgeLog >= 10 {
                lastBridgeLog = now
                lines.append("eyepiece ring: kept through \(bridgedMisses) missed frame(s) at zoom \(String(format: "%.1f", frameZoom)) (let go after \(Int(lostAfter)) s unseen) [RING_BRIDGED]")
                bridgedMisses = 0
            }
        } else {
            missSince = nil
        }
        let inFrame = EyepieceRing.measure(luma: luma, width: w, height: h, ring: mapped)
        if abs(frameZoom - lastKeptLogZoom) > 0.05 {
            lastKeptLogZoom = frameZoom
            lines.append(String(format: "eyepiece ring: kept from zoom %.1f, mapped to %.1f", k.zoomSeen, frameZoom))
        }
        var r1 = k.ring1
        r1.insideMean = inFrame.insideMean
        r1.frameMean = inFrame.frameMean
        return Reading(result: .ring(r1), frame: inFrame, usedKept: true, lines: lines)
    }
}
