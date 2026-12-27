//
// File: DigiScope/FocusMeter.swift
// Description: Focus aid (build 5): a live sharpness number for the loupe's area, with the best value since the
//              last reset, shown on both phones.
//              - FocusMeter.measure(): the area's sharpness (gradient energy over the squared mean brightness, after
//                a light smoothing and with sensor noise's share taken off: blur never changes the mean, so the number
//                falls steadily with blur in any scene and ignores brightness changes), its mean brightness (so a
//                caller can tell a change of light from a change of focus), and, when the brightest thing in the area is a
//                star, its size: the half-flux diameter (the circle holding half its light; equal to the width at half
//                brightness for a round star, and still right for a defocused 'donut'; pixels of the live frame). Smaller star = better focus; higher number = better focus.
//                (Lucky's per-frame score divides by the object's signal instead: right for ranking frames of one
//                object, but on a daytime texture it rose again at strong blur, seen in the Mac check 2026-12-11.)
//              - FocusTracker: smooths the readings (the air and the noise make single readings jump), remembers the
//                best, and starts again when asked, when the loupe area moves, or when the zoom changes (numbers
//                from different areas or zooms do not compare).
//              Core Image only, so it is checked on a Mac (Tools/AstroMeasurements/FocusAidCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis):
//              star size as the half-flux diameter (research live analysis item 6); the area read back as one float
//              channel (linearLuma, item 8)
//

import CoreImage

/// What both phones show in the loupe.
struct FocusReading: Codable, Equatable {
    /// Sharpness now (smoothed). Higher = sharper.
    var score: Double
    /// Highest smoothed sharpness since the last reset.
    var best: Double
    /// Star size (width at half brightness, live-frame pixels) when the area's brightest thing is a star.
    var starSize: Double?

    /// Within 5% of the best: focus is as good as it has been.
    var atBest: Bool { best > 0 && score >= best * 0.95 }

    /// "Focus 42 · best 45 · star 3.1 px" (one decimal under 10).
    var text: String {
        func n(_ v: Double) -> String { v < 10 ? String(format: "%.1f", v) : String(format: "%.0f", v) }
        var parts = ["Focus \(n(score))", "best \(n(best))"]
        if let starSize { parts.append(String(format: "star %.1f px", starSize)) }
        return parts.joined(separator: " · ")
    }
}

enum FocusMeter {
    /// A star is something whose half-brightness area is no larger than this (pixels).
    static let largestStarArea = 400
    /// The star must stand out from the sky by at least this much (0...1).
    static let minStarContrast: Float = 0.08

    /// One reading: sharpness, star size (live-frame pixels) and mean brightness.
    typealias Sample = (score: Float, starSize: Float?, brightness: Float)

    /// One frame's focus measurement, shared by the loupe's focus aid and the scope focus helper (research 2026-12-27,
    /// item 8). Review 2026-12-27: it is reused only for exactly the same crop of exactly the same frame; a crop even a
    /// pixel off, or a later frame, is measured again (a nearby crop is not the same measurement).
    struct SharedMeasurement {
        private var cached: (frame: Double, rect: CGRect, sample: Sample?)?

        /// The cached sample for this frame and crop, or nil (outer) when it must be measured.
        func reuse(frame: Double, rect: CGRect) -> Sample?? {
            guard let c = cached, c.frame == frame, c.rect == rect else { return nil }
            return .some(c.sample)
        }

        mutating func store(frame: Double, rect: CGRect, sample: Sample?) { cached = (frame, rect, sample) }
    }

    /// Sharpness and star size of an area (any extent; it is measured at its own resolution, at most 512 px).
    static func measure(_ area: CIImage, context: CIContext) -> Sample? {
        let e = area.extent
        guard e.width >= 8, e.height >= 8, e.width.isFinite, e.height.isFinite else { return nil }
        let scale = min(1, 512 / max(e.width, e.height))
        let w = Int(e.width * scale), h = Int(e.height * scale)
        let g = linearLuma(area, rect: e, scale: scale, width: w, height: h, context: context)
        guard let reading = measureGrey(g, width: w, height: h) else { return nil }
        return (reading.score, reading.starSize.map { $0 / Float(scale) }, reading.brightness)
    }

    /// The area's linear-light luminance, top row first (research 2026-12-27, live analysis item 8): the same numbers
    /// as LuckyImaging.grey (0.299 R + 0.587 G + 0.114 B in Core Image's linear working space), but the mix is done on
    /// the GPU and only one float channel is read back (.Rf) instead of four (.RGBAf): a quarter of the read back (up
    /// to 1 MB instead of 4 MB for a 512 × 512 area) and no per-pixel loop on the CPU. The focus number is unchanged
    /// (research item 10: keep the metric), which is why the focus readers do not use the camera's Y plane: its
    /// values are gamma-encoded, and the metric (gradient energy over the squared mean) is defined on linear light.
    static func linearLuma(_ image: CIImage, rect: CGRect, scale: CGFloat, width: Int, height: Int, context: CIContext) -> [Float] {
        let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
        let placed = image.clampedToExtent().cropped(to: rect)
            .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0), "inputGVector": zero, "inputBVector": zero,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1), "inputBiasVector": zero,
            ])
        var out = [Float](repeating: 0, count: width * height)
        context.render(placed, toBitmap: &out, rowBytes: width * 4,
                       bounds: CGRect(x: 0, y: 0, width: width, height: height), format: .Rf, colorSpace: nil)
        return out
    }

    /// The same measurement for already-linear grayscale pixels, including synthetic Mac frames.
    static func measureGrey(_ g: [Float], width w: Int, height h: Int) -> (score: Float, starSize: Float?, brightness: Float)? {
        guard w >= 4, h >= 4, g.count == w * h else { return nil }
        let background = LuckyImaging.percentile(g, 0.2)
        let star = starSize(g, width: w, height: h, background: background)
        return (sharpness(g, width: w, height: h), star, g.reduce(0, +) / Float(g.count))
    }

    /// Mean gradient energy over the squared mean brightness (x1000), after a 3x3 smoothing, with sensor noise's
    /// share taken off. (Gradient over variance was tried on 2026-12-12 and dropped: large-scale shading dominated the
    /// variance, so a daytime texture hardly changed with blur and a star field rose again at strong blur.)
    static func sharpness(_ g: [Float], width w: Int, height h: Int) -> Float {
        guard w >= 4, h >= 4 else { return 0 }
        let s = LuckyImaging.boxSmooth(g, width: w, height: h)
        var gradient: Double = 0, sum: Double = 0, n = 0.0
        // Distance of each pixel to its 3x3 mean, kept per tile of an 8 x 8 grid.
        let tiles = 8
        var residual = [[Float]](repeating: [], count: tiles * tiles)
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                let gx = Double(s[i + 1] - s[i - 1]), gy = Double(s[i + w] - s[i - w])
                gradient += gx * gx + gy * gy
                sum += Double(s[i])
                residual[min(tiles - 1, y * tiles / h) * tiles + min(tiles - 1, x * tiles / w)].append(abs(g[i] - s[i]))
                n += 1
            }
        }
        let mean = sum / n
        guard mean > 1e-4 else { return 0 }
        // Sensor noise adds gradient energy that does not scale with brightness, so in a dark scene a brightness change
        // moved the number (scope focus helper Mac check 2026-12-12: 134% on a star field dimmed to 60%). Its share is
        // estimated from the picture and taken off. Noise level: the median distance to the 3x3 mean (that distance has
        // 8/9 of the noise's variance) in the quietest quarter of the tiles, where there is sky or plain background and
        // no detail to mistake for noise. White noise of variance v gives 24/81 v of gradient energy after the 3x3 mean
        // and the central differences. What is left in a very dark star field still moves with the light (about 20%
        // for 60% brightness), so callers watch `brightness` as well (FocusHelperTracker restarts on a change of light).
        let tileNoise = residual.filter { !$0.isEmpty }.map { Double(LuckyImaging.percentile($0, 0.5)) / 0.6745 }.sorted()
        let mad = tileNoise.isEmpty ? 0 : tileNoise[tileNoise.count / 4]
        let noiseVariance = mad * mad * 9 / 8
        let signal = max(0, gradient / n - 24.0 / 81.0 * noiseVariance)
        return Float(signal / (mean * mean) * 1000)
    }

    /// Width at half brightness of the brightest spot, if it is a star (small, standing out, not cut by the edge).
    static func starSize(_ g: [Float], width w: Int, height h: Int, background: Float) -> Float? {
        // The peak is found on a smoothed copy (a single hot pixel is not a star); the size on the pixels as taken.
        let smooth = LuckyImaging.boxSmooth(g, width: w, height: h)
        guard let peakIndex = smooth.indices.max(by: { smooth[$0] < smooth[$1] }) else { return nil }
        let peak = smooth[peakIndex]
        guard peak - background >= minStarContrast else { return nil }
        let half = background + (peak - background) / 2
        // Flood the half-brightness region from the peak; stop if it grows past a star's size or reaches the edge.
        var seen = Set<Int>([peakIndex]), stack = [peakIndex], count = 0
        while let i = stack.popLast() {
            count += 1
            if count > largestStarArea { return nil }
            let x = i % w, y = i / w
            if x == 0 || y == 0 || x == w - 1 || y == h - 1 { return nil }
            for j in [i - 1, i + 1, i - w, i + w] where !seen.contains(j) && smooth[j] >= half {
                seen.insert(j)
                stack.append(j)
            }
        }
        // The star's light out to 3x its rough radius, above the sky level measured in a ring just outside (signed,
        // so sky noise cancels), divided by its peak. (Mac check 2026-12-11: counting pixels overstated stars under
        // 3 px; a brightness-weighted spread was dominated by sky noise for wider stars.)
        let rough = max(1.5, (Float(count) / .pi).squareRoot())
        let reach = Int((3 * rough).rounded(.up)) + 1, ring = reach + 3
        let px = peakIndex % w, py = peakIndex / w
        guard px - ring >= 0, py - ring >= 0, px + ring < w, py + ring < h else { return nil }
        var sky: [Float] = []
        for y in (py - ring)...(py + ring) { for x in (px - ring)...(px + ring) {
            let d2 = (x - px) * (x - px) + (y - py) * (y - py)
            if d2 > reach * reach, d2 <= ring * ring { sky.append(g[y * w + x]) }
        } }
        sky.sort()
        let level = Double(sky[sky.count / 2])
        var sw: Double = 0
        for y in (py - reach)...(py + reach) { for x in (px - reach)...(px + reach)
            where (x - px) * (x - px) + (y - py) * (y - py) <= reach * reach {
            sw += Double(g[y * w + x]) - level
        } }
        guard sw > 0 else { return nil }
        return halfFluxDiameter(g, width: w, peakX: px, peakY: py, reach: reach, sky: Float(level))
    }

    /// Half-flux diameter (research 2026-12-27, live analysis item 6; Weber & Brady,
    /// https://www.ccdware.com/Files/ITS%20Paper.pdf): the diameter of the circle, around the star's light-weighted
    /// centre, that holds half of the star's light above the sky. For a round (Gaussian) star it equals the width at half
    /// brightness, so the readout keeps its meaning. Unlike the Gaussian width used up to build 11, which assumed a
    /// Gaussian and divided by the peak, it stays right on a defocused "donut" star (hollow centre, light in a ring), so
    /// it falls steadily either side of focus and the helper can follow it. Cost: one pass over the star's patch (at
    /// most about 30 × 30 px) and a sort of those distances, at 5 Hz.
    static func halfFluxDiameter(_ g: [Float], width w: Int, peakX px: Int, peakY py: Int, reach: Int, sky: Float) -> Float? {
        // Light-weighted centre of the patch (positive light only, so sky noise does not drag it).
        var sx = 0.0, sy = 0.0, sp = 0.0
        for y in (py - reach)...(py + reach) { for x in (px - reach)...(px + reach)
            where (x - px) * (x - px) + (y - py) * (y - py) <= reach * reach {
            let f = Double(g[y * w + x] - sky)
            if f > 0 { sx += f * Double(x); sy += f * Double(y); sp += f }
        } }
        guard sp > 0 else { return nil }
        let cx = sx / sp, cy = sy / sp
        // Signed light by distance from that centre (sky noise cancels in the running total). Each pixel is split into
        // 4 × 4 parts, each with a sixteenth of its light at its own distance, so a star of only 2–3 px is measured
        // without the pixel grid's step (Mac check: 2.9 px read for a 2.35 px star with whole pixels).
        var parts: [(d: Double, f: Double)] = []
        parts.reserveCapacity((2 * reach + 1) * (2 * reach + 1) * 16)
        var total = 0.0
        for y in (py - reach)...(py + reach) { for x in (px - reach)...(px + reach)
            where (x - px) * (x - px) + (y - py) * (y - py) <= reach * reach {
            let f = Double(g[y * w + x] - sky) / 16
            for sy in 0..<4 { for sx in 0..<4 {
                let ux = Double(x) - 0.375 + 0.25 * Double(sx), uy = Double(y) - 0.375 + 0.25 * Double(sy)
                parts.append((hypot(ux - cx, uy - cy), f))
            } }
            total += f * 16
        } }
        guard total > 0 else { return nil }
        parts.sort { $0.d < $1.d }
        // The half-way radius, interpolated between the two parts either side of it.
        let half = total / 2
        var running = 0.0, lastD = 0.0
        for item in parts {
            if running + item.f >= half, item.f > 0 {
                let share = (half - running) / item.f
                return Float(2 * (lastD + share * (item.d - lastD)))
            }
            running += item.f
            lastD = item.d
        }
        return nil
    }

    /// The Gaussian width at half brightness used up to build 11 (light ÷ 2π peak, as a σ, × 2.355), on a fixed 12 px
    /// patch around the brightest spot. It is kept only so the Mac check can show where it goes wrong on defocused
    /// stars; the readout uses the half-flux diameter.
    static func gaussianWidthReference(_ g: [Float], width w: Int, height h: Int, background: Float) -> Float? {
        let smooth = LuckyImaging.boxSmooth(g, width: w, height: h)
        guard let peakIndex = smooth.indices.max(by: { smooth[$0] < smooth[$1] }) else { return nil }
        let px = peakIndex % w, py = peakIndex / w
        let reach = 12, ring = 15
        guard px - ring >= 0, py - ring >= 0, px + ring < w, py + ring < h else { return nil }
        var sky: [Float] = []
        for y in (py - ring)...(py + ring) { for x in (px - ring)...(px + ring) {
            let d2 = (x - px) * (x - px) + (y - py) * (y - py)
            if d2 > reach * reach, d2 <= ring * ring { sky.append(g[y * w + x]) }
        } }
        sky.sort()
        let level = Double(sky[sky.count / 2])
        var sw: Double = 0
        for y in (py - reach)...(py + reach) { for x in (px - reach)...(px + reach)
            where (x - px) * (x - px) + (y - py) * (y - py) <= reach * reach { sw += Double(g[y * w + x]) - level } }
        var top: Float = 0
        for y in (py - 1)...(py + 1) { for x in (px - 1)...(px + 1) { top = max(top, g[y * w + x]) } }
        let amplitude = Double(top) - level
        guard sw > 0, amplitude > 0 else { return nil }
        return Float(2.355 * (sw / (2 * .pi * amplitude)).squareRoot())
    }
}

/// Smoothing and best-so-far for the focus aid. Not thread-safe: use from one queue.
struct FocusTracker {
    /// Weight of the newest reading in the smoothed value.
    static let smoothing = 0.4
    private(set) var smoothed: Double?
    private(set) var smoothedStar: Double?
    private(set) var best = 0.0
    private var area: (x: Double, y: Double)?
    private var zoom: Double?

    /// Adds a reading for the given loupe area and zoom. Returns the reading to show and, when the best started
    /// again because the area moved or the zoom changed, the reason (for the log).
    mutating func update(score: Float, starSize: Float?, area newArea: (x: Double, y: Double), zoom newZoom: Double)
        -> (reading: FocusReading, reset: String?) {
        var reason: String?
        if let a = area, abs(a.x - newArea.x) > 0.01 || abs(a.y - newArea.y) > 0.01 {
            reason = "loupe area moved"
        } else if let z = zoom, abs(z - newZoom) > 0.02 {
            reason = "zoom changed"
        }
        if reason != nil { reset() }
        area = newArea
        zoom = newZoom
        let s = Double(score)
        smoothed = smoothed.map { $0 + Self.smoothing * (s - $0) } ?? s
        if let star = starSize.map(Double.init) {
            smoothedStar = smoothedStar.map { $0 + Self.smoothing * (star - $0) } ?? star
        } else {
            smoothedStar = nil
        }
        best = max(best, smoothed ?? 0)
        return (FocusReading(score: smoothed ?? 0, best: best, starSize: smoothedStar), reason)
    }

    /// Forget the best (and the smoothing), e.g. when the user taps the number.
    mutating func reset() {
        smoothed = nil
        smoothedStar = nil
        best = 0
    }
}
