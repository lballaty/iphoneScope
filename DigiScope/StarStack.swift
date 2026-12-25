//
// File: DigiScope/StarStack.swift
// Description: Long astro stacks and star trails (build 5): the parts that work on pictures, Core Image only so they
//              run and are proven on a Mac (Tools/AstroMeasurements/StarStackCheck).
//              - StarField.detect: stars in a frame (local peaks well above the sky's noise; brightness-weighted
//                centres to a fraction of a pixel), brightest first.
//              - StarField.match: lines a frame's stars up with the previous frame's. A shift is chosen by voting
//                (the offset most star pairs agree on), then rotation and shift are fitted to the matched pairs (least
//                squares). Matching frame to previous frame keeps each step small while the sky turns; the steps are
//                chained back to the first frame.
//              - RunningMean: frames averaged as they arrive into one 32-bit buffer (CIImageAccumulator), so a stack of
//                300 frames needs no more memory than one of 3.
//              - RunningMax: the brightest value each pixel has had (lighten), for star trails.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
//

import CoreImage

struct Star: Equatable {
    /// Centre, full-resolution image coordinates (Core Image: origin bottom-left).
    var x: Double
    var y: Double
    /// Light above the sky (arbitrary units; for ranking).
    var flux: Double
}

enum StarField {
    /// Long side of the copy stars are found in (sub-pixel centres keep the full-resolution error small).
    static let detectLongSide: CGFloat = 1600
    /// A star stands this many noise levels above the sky.
    static let sigmas: Float = 6
    /// Stars kept per frame, brightest first.
    static let maxStars = 40
    /// Fewer stars than this in the first frame: align by picture instead (night scene).
    static let minStarsForStarAlignment = 8
    /// Matched pairs needed to trust a frame's alignment.
    static let minMatches = 5

    static func detect(_ image: CIImage, context: CIContext) -> [Star] {
        let e = image.extent
        let scale = min(1, detectLongSide / max(e.width, e.height))
        let w = Int(e.width * scale), h = Int(e.height * scale)
        guard w > 10, h > 10 else { return [] }
        let g = LuckyImaging.grey(image, rect: e, scale: scale, width: w, height: h, context: context)
        let sky = LuckyImaging.percentile(g, 0.5)
        // Noise from the spread below the median (stars only add light above it).
        let low = LuckyImaging.percentile(g, 0.16)
        let noise = max(0.002, sky - low)
        let threshold = sky + sigmas * noise
        var stars: [Star] = []
        let r = 2
        for y in r..<(h - r) {
            for x in r..<(w - r) {
                let v = g[y * w + x]
                guard v > threshold else { continue }
                var peak = true
                for j in -r...r where peak { for i in -r...r where (i != 0 || j != 0) {
                    let u = g[(y + j) * w + x + i]
                    if u > v || (u == v && (j < 0 || (j == 0 && i < 0))) { peak = false; break }
                } }
                guard peak else { continue }
                // A star is compact: 4 pixels out, its light has mostly gone. Lit windows and lamps in a night
                // scene stay bright (Mac check 2026-12-12: 40 of them were taken for stars before this test).
                if x >= 4, y >= 4, x < w - 4, y < h - 4 {
                    let ring = (g[(y - 4) * w + x] + g[(y + 4) * w + x] + g[y * w + x - 4] + g[y * w + x + 4]
                        + g[(y - 3) * w + x - 3] + g[(y - 3) * w + x + 3] + g[(y + 3) * w + x - 3] + g[(y + 3) * w + x + 3]) / 8
                    guard ring - sky < 0.5 * (v - sky) else { continue }
                }
                var sw = 0.0, sx = 0.0, sy = 0.0
                for j in -r...r { for i in -r...r {
                    let wgt = Double(max(0, g[(y + j) * w + x + i] - sky))
                    sw += wgt; sx += wgt * Double(i); sy += wgt * Double(j)
                } }
                guard sw > 0 else { continue }
                // Small-copy pixel centre (x + 0.5, y + 0.5 from the top row) -> full resolution, y up.
                let cx = (Double(x) + 0.5 + sx / sw) / Double(scale)
                let cyTop = (Double(y) + 0.5 + sy / sw) / Double(scale)
                stars.append(Star(x: Double(e.minX) + cx, y: Double(e.maxY) - cyTop, flux: sw))
            }
        }
        return Array(stars.sorted { $0.flux > $1.flux }.prefix(maxStars))
    }

    /// Rotation and shift that take `frame` star positions onto `previous` ones, with the pairs used and the
    /// fit's leftover error (pixels). nil when fewer than `minMatches` stars agree.
    static func match(_ frame: [Star], to previous: [Star], tolerance: Double = 3, maxShift: Double = 400)
        -> (transform: CGAffineTransform, matched: Int, rms: Double)? {
        let a = Array(frame.prefix(25)), b = Array(previous.prefix(25))
        guard a.count >= minMatches, b.count >= minMatches else { return nil }
        // Voting: every pairing proposes a shift; keep the one most stars agree with.
        var best: (dx: Double, dy: Double, votes: Int)?
        for p in a { for q in b {
            let dx = q.x - p.x, dy = q.y - p.y
            guard abs(dx) <= maxShift, abs(dy) <= maxShift else { continue }
            var votes = 0
            for s in a where b.contains(where: { abs($0.x - s.x - dx) <= tolerance && abs($0.y - s.y - dy) <= tolerance }) { votes += 1 }
            if votes > (best?.votes ?? 0) { best = (dx, dy, votes) }
        } }
        guard let shift = best, shift.votes >= minMatches else { return nil }
        // Pairs under that shift (nearest previous star for each frame star).
        var pairs: [(Star, Star)] = []
        for s in frame {
            let cand = previous.min { hypot($0.x - s.x - shift.dx, $0.y - s.y - shift.dy) < hypot($1.x - s.x - shift.dx, $1.y - s.y - shift.dy) }
            if let c = cand, hypot(c.x - s.x - shift.dx, c.y - s.y - shift.dy) <= tolerance { pairs.append((s, c)) }
        }
        guard pairs.count >= minMatches, let t = rigidFit(pairs) else { return nil }
        let rms = (pairs.map { p, q -> Double in
            let m = CGPoint(x: p.x, y: p.y).applying(t)
            return pow(Double(m.x) - q.x, 2) + pow(Double(m.y) - q.y, 2)
        }.reduce(0, +) / Double(pairs.count)).squareRoot()
        return (t, pairs.count, rms)
    }

    /// Night scene without enough stars: the shift that puts `frame` on `reference` by picture, with Lucky's search
    /// (two-level on small copies, then +/-4 px with sub-pixel refinement on a full-resolution centre window).
    /// Not PhotoStacker.alignment: on a Mac (2026-12-12) it corrected a 3.2 px move by 2.94 px at photo size and by
    /// 1.52 px at live-frame size; this search measured 0.01-0.03 px in the Lucky check.
    static func pictureShift(of frame: CIImage, onto reference: CIImage, context: CIContext) -> CGPoint? {
        let e = reference.extent
        guard frame.extent.size == e.size else { return nil }
        let scale = min(1, LuckyImaging.findLongSide / max(e.width, e.height))
        let cw = Int(e.width * scale), ch = Int(e.height * scale)
        let a = LuckyImaging.normalised(LuckyImaging.grey(frame, rect: e, scale: scale, width: cw, height: ch, context: context))
        let b = LuckyImaging.normalised(LuckyImaging.grey(reference, rect: e, scale: scale, width: cw, height: ch, context: context))
        guard let d = LuckyImaging.coarseOffset(frame: a, reference: b, width: cw, height: ch, range: max(8, min(cw, ch) / 6))
        else { return nil }
        let coarse = CGPoint(x: (-d.x / scale).rounded(), y: (d.y / scale).rounded())
        let window = LuckyImaging.windowRect(around: CGPoint(x: e.midX, y: e.midY), in: e, margin: CGFloat(LuckyImaging.fineRange + 1))
        let ws = Int(window.width)
        let r = LuckyImaging.normalised(LuckyImaging.grey(reference, rect: window, scale: 1, width: ws, height: ws, context: context))
        let f = LuckyImaging.normalised(LuckyImaging.grey(frame, rect: window.offsetBy(dx: -coarse.x, dy: -coarse.y), scale: 1,
                                                          width: ws, height: ws, context: context))
        guard let fine = LuckyImaging.bestOffset(frame: f, reference: r, width: ws, height: ws,
                                                 inset: LuckyImaging.fineRange, range: LuckyImaging.fineRange) else { return nil }
        // The match must be a real one: on black, noisy frames the search still finds a "best" place (device slot
        // 2026-12-12 02:17: a shift of (-266, -172) px was accepted). Normalised correlation at that place >= 0.5.
        let ix = Int(fine.x.rounded()), iy = Int(fine.y.rounded())
        let inset = LuckyImaging.fineRange
        var sum = 0.0, n = 0.0
        for y in inset..<(ws - inset) { for x in inset..<(ws - inset) {
            sum += Double(f[(y + iy) * ws + x + ix] * r[y * ws + x]); n += 1
        } }
        guard n > 0, sum / n >= minPictureCorrelation else { return nil }
        return CGPoint(x: coarse.x - fine.x, y: coarse.y + fine.y)
    }

    /// Lowest normalised correlation accepted for a picture alignment.
    static let minPictureCorrelation = 0.5
    /// A frame whose smoothed small copy varies less than this (0...1) has no detail to line up.
    static let minDetail = 0.01

    /// Whether a frame has detail to line frames up on, and how much (spread of a smoothed small copy, 0...1).
    /// Without it (a black or flat frame), long-stack frames are combined as taken, as on a tripod.
    static func detail(_ image: CIImage, context: CIContext) -> Double {
        let e = image.extent
        let scale = min(1, LuckyImaging.findLongSide / max(e.width, e.height))
        let w = Int(e.width * scale), h = Int(e.height * scale)
        let g = LuckyImaging.boxSmooth(LuckyImaging.grey(image, rect: e, scale: scale, width: w, height: h, context: context), width: w, height: h)
        guard !g.isEmpty else { return 0 }
        let mean = g.reduce(0, +) / Float(g.count)
        return Double((g.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(g.count)).squareRoot())
    }

    /// Least-squares rotation + shift taking the first point of each pair onto the second (2D Kabsch).
    static func rigidFit(_ pairs: [(Star, Star)]) -> CGAffineTransform? {
        let n = Double(pairs.count)
        guard n >= 2 else { return nil }
        let ax = pairs.map(\.0.x).reduce(0, +) / n, ay = pairs.map(\.0.y).reduce(0, +) / n
        let bx = pairs.map(\.1.x).reduce(0, +) / n, by = pairs.map(\.1.y).reduce(0, +) / n
        var sxx = 0.0, sxy = 0.0
        for (p, q) in pairs {
            let px = p.x - ax, py = p.y - ay, qx = q.x - bx, qy = q.y - by
            sxx += px * qx + py * qy
            sxy += px * qy - py * qx
        }
        let theta = atan2(sxy, sxx)
        let c = cos(theta), s = sin(theta)
        // q = R p + t, t = b - R a
        let tx = bx - (c * ax - s * ay), ty = by - (s * ax + c * ay)
        return CGAffineTransform(a: c, b: s, c: -s, d: c, tx: tx, ty: ty)
    }
}

/// Frames averaged as they arrive, in one 32-bit buffer. Use from one queue.
final class RunningMean {
    let extent: CGRect
    private(set) var count = 0
    private let accumulator: CIImageAccumulator

    init?(extent: CGRect) {
        // Linear colour, as Core Image works: without a colour space the buffer is taken as gamma-encoded sRGB and
        // every frame is converted again (Mac check 2026-12-11: 0.5 came back as 0.214, the mean 0.3 as 0.073).
        guard let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
              let acc = CIImageAccumulator(extent: extent, format: .RGBAf, colorSpace: space) else { return nil }
        self.extent = extent
        accumulator = acc
    }

    /// Adds a frame (same extent; already aligned). Mean so far = old x (n-1)/n + new x 1/n.
    func add(_ image: CIImage) {
        count += 1
        let frame = image.cropped(to: extent)
        guard count > 1 else {
            accumulator.setImage(frame)
            return
        }
        let n = CGFloat(count)
        let old = Self.weighted(accumulator.image(), (n - 1) / n)
        let new = Self.weighted(frame, 1 / n)
        accumulator.setImage(new.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: old]).cropped(to: extent))
    }

    /// The mean so far (rendered from the buffer).
    var image: CIImage { accumulator.image() }

    /// Colour weighted by w through alpha (see PhotoStacker.average: scaling alpha alone weights the colour once).
    private static func weighted(_ image: CIImage, _ w: CGFloat) -> CIImage {
        image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: w),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0),
        ])
    }
}

/// The brightest value each pixel has had (lighten), for star trails. Use from one queue.
final class RunningMax {
    let extent: CGRect
    private(set) var count = 0
    private let accumulator: CIImageAccumulator

    init?(extent: CGRect) {
        guard let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
              let acc = CIImageAccumulator(extent: extent, format: .RGBAh, colorSpace: space) else { return nil }
        self.extent = extent
        accumulator = acc
    }

    func add(_ image: CIImage) {
        count += 1
        let frame = image.cropped(to: extent)
        guard count > 1 else {
            accumulator.setImage(frame)
            return
        }
        accumulator.setImage(frame.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: accumulator.image()])
            .cropped(to: extent))
    }

    var image: CIImage { accumulator.image() }
}
