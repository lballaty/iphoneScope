//
// File: DigiScope/FrameAlignment.swift
// Description: Lines frames up for Lucky and Stack (plan B6, reworked after the research review
//              ~/Downloads/justScope-release-plan/research/RESEARCH-alignment-lucky-stacking.md, operator rule 2026-12-27:
//              research-backed, best-suited and battery-economical methods). One way for both modes:
//                1. Only the picture inside the eyepiece circle counts (EyepieceRing finds it; its edge is tapered to
//                   zero). The black ring stays fixed while the subject drifts, so matching the whole frame pulled the
//                   answer towards "no shift" (the likely cause of Lucky's "best 2 of 200", iPhone 13 2026-12-26).
//                2. Coarse: windowed phase correlation (vDSP FFT) on a small copy of that region. It finds a shift of up
//                   to about a third of the region in one step, does not care about brightness changes, and its
//                   peak-to-sidelobe ratio (PSR) says how much to trust it (Foroosh et al. 2002; Guizar-Sicairos et al.
//                   2008; the same family as OpenCV's phaseCorrelate and Google's HDR+ coarse step).
//                3. Fine: phase correlation again on a full-resolution window, then a ±2 px search with a sub-pixel
//                   fit, and the match is accepted only when the normalised correlation there is at least 0.5 (the
//                   gate StarStack.pictureShift already used). A best match on the edge of a search is "not lined up",
//                   never a guess, and there is no silent zero-shift fallback.
//                4. A drift line (shift = a + v·t, fitted robustly over the accepted frames' times): on an untracked
//                   mount the sky drifts almost linearly in time, which no motion sensor sees. It rejects matches far
//                   off the line and says where to look for frames that failed.
//              Cost (Mac check, 1504 × 1128 frames): see Tools/AstroMeasurements/LuckyImagingCheck "cost" lines. Two
//              256² FFTs per frame plus one 256² inverse, instead of the old two-level block search; everything runs
//              on small luminance buffers inside the circle.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, B6 rework)
// Created: 2026-12-27
//

import Accelerate
import CoreImage

enum FrameAlignment {
    /// Phase-correlation matches weaker than this (peak-to-sidelobe ratio) are not trusted. Measured in the Mac check:
    /// true matches on Moon, planet and terrestrial frames sit well above 10; noise-only pairs stay below 6.
    static let minPSR: Float = 7
    /// The normalised correlation at the chosen shift must reach this (StarStack.pictureShift's gate).
    static let minNCC: Float = 0.5
    /// Phase correlation is trusted up to this fraction of its window each way (beyond it the peak wraps).
    static let reliableFraction = 0.35
    /// The circle's edge is tapered to zero over this share of its radius, inside a margin (its edge is soft).
    static let circleTaper = 0.10
    static let circleMargin = 0.04

    // MARK: - Where to look: the eyepiece circle

    /// The eyepiece circle in full-resolution Core Image coordinates (y up), or nil.
    struct Circle: Equatable {
        var centre: CGPoint
        var radius: CGFloat
    }

    /// The circle in `image` (EyepieceRing on a small copy); nil when there is no ring (the picture fills the frame).
    static func circle(in image: CIImage, context: CIContext) -> Circle? {
        let e = image.extent
        let scale = min(1, LuckyImaging.findLongSide / max(e.width, e.height))
        let w = max(1, Int(e.width * scale)), h = max(1, Int(e.height * scale))
        let g = LuckyImaging.grey(image, rect: e, scale: scale, width: w, height: h, context: context)
        let luma = g.map { UInt8(max(0, min(255, ($0 * 255).rounded()))) }
        guard case .ring(let r) = EyepieceRing.find(luma: luma, width: w, height: h) else { return nil }
        return Circle(centre: CGPoint(x: e.minX + CGFloat(r.centreX) * e.width, y: e.maxY - CGFloat(r.centreY) * e.height),
                      radius: CGFloat(r.radius) * e.height)
    }

    /// The square region the coarse match uses: around the circle (inside the frame), or the frame's middle square.
    static func region(_ extent: CGRect, circle: Circle?) -> CGRect {
        let side = floor(min(extent.width, extent.height, circle.map { 2 * $0.radius } ?? .infinity))
        let c = circle?.centre ?? CGPoint(x: extent.midX, y: extent.midY)
        let x = min(max(extent.minX, (c.x - side / 2).rounded()), extent.maxX - side)
        let y = min(max(extent.minY, (c.y - side / 2).rounded()), extent.maxY - side)
        return CGRect(x: x, y: y, width: side, height: side)
    }

    /// Weights for an n × n buffer (top row first) covering `rect` (full-res, y up): a Tukey window (flat middle,
    /// cosine edges) times the circle, tapered to zero at its edge. Without a circle, the Tukey window alone.
    static func weights(n: Int, covering rect: CGRect, circle: Circle?) -> [Float] {
        let alpha = 0.25
        func tukey(_ i: Int) -> Double {
            let u = (Double(i) + 0.5) / Double(n)
            if u < alpha / 2 { return 0.5 - 0.5 * cos(2 * .pi * u / alpha) }
            if u > 1 - alpha / 2 { return 0.5 - 0.5 * cos(2 * .pi * (1 - u) / alpha) }
            return 1
        }
        let t = (0..<n).map(tukey)
        var w = [Float](repeating: 0, count: n * n)
        let step = rect.width / CGFloat(n)
        let inner = circle.map { Double($0.radius) * (1 - circleMargin - circleTaper) } ?? 0
        let outer = circle.map { Double($0.radius) * (1 - circleMargin) } ?? 0
        for y in 0..<n {
            let py = Double(rect.maxY - (CGFloat(y) + 0.5) * step)
            for x in 0..<n {
                var v = t[x] * t[y]
                if let c = circle {
                    let px = Double(rect.minX + (CGFloat(x) + 0.5) * step)
                    let r = hypot(px - Double(c.centre.x), py - Double(c.centre.y))
                    if r >= outer { v = 0 } else if r > inner { v *= 0.5 + 0.5 * cos(.pi * (r - inner) / (outer - inner)) }
                }
                w[y * n + x] = Float(v)
            }
        }
        return w
    }

    // MARK: - Phase correlation

    struct Peak: Equatable {
        /// Offset d (buffer pixels, top row first, sub-pixel) such that frame(x + d) matches reference(x).
        var d: CGPoint
        /// Peak-to-sidelobe ratio: how far the peak stands above the rest of the surface (higher = surer).
        var psr: Float
        /// The peak is further out than phase correlation can be trusted (it may have wrapped).
        var beyondRange: Bool
    }

    /// Phase correlation of n × n buffers (n a power of two). The reference spectrum is made once per run.
    final class Correlator {
        let n: Int
        private let log2n: vDSP_Length
        private let setup: FFTSetup

        init?(n: Int) {
            guard n >= 16, n & (n - 1) == 0, let s = vDSP_create_fftsetup(vDSP_Length(n.trailingZeroBitCount), FFTRadix(kFFTRadix2))
            else { return nil }
            self.n = n
            log2n = vDSP_Length(n.trailingZeroBitCount)
            setup = s
        }

        deinit { vDSP_destroy_fftsetup(setup) }

        struct Spectrum { var re: [Float]; var im: [Float] }

        /// The spectrum of a buffer after removing its weighted mean and applying the weights.
        func spectrum(_ g: [Float], weights w: [Float]) -> Spectrum? {
            let count = n * n
            guard g.count == count, w.count == count else { return nil }
            var sw: Float = 0, swg: Float = 0
            vDSP_sve(w, 1, &sw, vDSP_Length(count))
            vDSP_dotpr(w, 1, g, 1, &swg, vDSP_Length(count))
            guard sw > 0 else { return nil }
            var negMean = -swg / sw
            var re = [Float](repeating: 0, count: count), im = [Float](repeating: 0, count: count)
            vDSP_vsadd(g, 1, &negMean, &re, 1, vDSP_Length(count))
            vDSP_vmul(re, 1, w, 1, &re, 1, vDSP_Length(count))
            re.withUnsafeMutableBufferPointer { r in
                im.withUnsafeMutableBufferPointer { i in
                    var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                    vDSP_fft2d_zip(setup, &split, 1, 0, log2n, log2n, FFTDirection(kFFTDirection_Forward))
                }
            }
            return Spectrum(re: re, im: im)
        }

        /// Offset of `frame` against `reference`, with its confidence.
        func correlate(_ frame: Spectrum, _ reference: Spectrum) -> Peak? {
            let count = n * n
            var re = [Float](repeating: 0, count: count), im = [Float](repeating: 0, count: count)
            var mag = [Float](repeating: 0, count: count)
            var fr = frame.re, fi = frame.im, rr = reference.re, ri = reference.im
            fr.withUnsafeMutableBufferPointer { frp in fi.withUnsafeMutableBufferPointer { fip in
            rr.withUnsafeMutableBufferPointer { rrp in ri.withUnsafeMutableBufferPointer { rip in
            re.withUnsafeMutableBufferPointer { rep in im.withUnsafeMutableBufferPointer { imp in
                var a = DSPSplitComplex(realp: frp.baseAddress!, imagp: fip.baseAddress!)
                var b = DSPSplitComplex(realp: rrp.baseAddress!, imagp: rip.baseAddress!)
                var c = DSPSplitComplex(realp: rep.baseAddress!, imagp: imp.baseAddress!)
                // c = conj(b) · a: the cross-power spectrum (frame · conj(reference)).
                vDSP_zvcmul(&b, 1, &a, 1, &c, 1, vDSP_Length(count))
                vDSP_zvabs(&c, 1, &mag, 1, vDSP_Length(count))
                var eps: Float = 1e-12
                vDSP_vsadd(mag, 1, &eps, &mag, 1, vDSP_Length(count))
                vDSP_vdiv(mag, 1, rep.baseAddress!, 1, rep.baseAddress!, 1, vDSP_Length(count))
                vDSP_vdiv(mag, 1, imp.baseAddress!, 1, imp.baseAddress!, 1, vDSP_Length(count))
                vDSP_fft2d_zip(setup, &c, 1, 0, log2n, log2n, FFTDirection(kFFTDirection_Inverse))
            } } } } } }
            var peak: Float = 0
            var at: vDSP_Length = 0
            vDSP_maxvi(re, 1, &peak, &at, vDSP_Length(count))
            let px = Int(at) % n, py = Int(at) / n
            func value(_ x: Int, _ y: Int) -> Float { re[((y + n) % n) * n + ((x + n) % n)] }
            func vertex(_ a: Float, _ b: Float, _ c: Float) -> CGFloat {
                let den = a - 2 * b + c
                return den < 0 ? CGFloat(0.5 * (a - c) / den) : 0
            }
            let sx = vertex(value(px - 1, py), peak, value(px + 1, py))
            let sy = vertex(value(px, py - 1), peak, value(px, py + 1))
            let dx = px > n / 2 ? px - n : px, dy = py > n / 2 ? py - n : py
            // Peak-to-sidelobe ratio: the surface outside an 11 × 11 box around the peak.
            var total: Float = 0, totalSq: Float = 0
            vDSP_sve(re, 1, &total, vDSP_Length(count))
            vDSP_svesq(re, 1, &totalSq, vDSP_Length(count))
            var boxSum: Float = 0, boxSq: Float = 0, boxN = 0
            for j in -5...5 { for i in -5...5 { let v = value(px + i, py + j); boxSum += v; boxSq += v * v; boxN += 1 } }
            let rest = Float(count - boxN)
            let mean = (total - boxSum) / rest
            let variance = max(1e-20, (totalSq - boxSq) / rest - mean * mean)
            let psr = (peak - mean) / variance.squareRoot()
            let limit = Double(n) * reliableFraction
            let d = CGPoint(x: CGFloat(dx) + sx, y: CGFloat(dy) + sy)
            return Peak(d: d, psr: psr.isFinite ? psr : 0, beyondRange: abs(Double(d.x)) > limit || abs(Double(d.y)) > limit)
        }
    }

    // MARK: - Correlation at a shift

    /// Normalised correlation of frame(x + d) with reference(x) over the buffer minus `inset`, counting only pixels
    /// whose weight is at least 0.5 (all, without weights). Both buffers w × h, top row first.
    static func ncc(frame f: [Float], reference r: [Float], width w: Int, height h: Int, inset: Int,
                    d: (x: Int, y: Int), weights: [Float]? = nil) -> Float {
        var n = 0.0, sf = 0.0, sr = 0.0, sff = 0.0, srr = 0.0, sfr = 0.0
        for y in inset..<(h - inset) {
            let fy = y + d.y
            guard fy >= 0, fy < h else { continue }
            for x in inset..<(w - inset) {
                let fx = x + d.x
                guard fx >= 0, fx < w else { continue }
                if let weights, weights[y * w + x] < 0.5 { continue }
                let a = Double(f[fy * w + fx]), b = Double(r[y * w + x])
                n += 1; sf += a; sr += b; sff += a * a; srr += b * b; sfr += a * b
            }
        }
        guard n > 16 else { return 0 }
        let cov = sfr - sf * sr / n, vf = sff - sf * sf / n, vr = srr - sr * sr / n
        guard vf > 0, vr > 0 else { return 0 }
        return Float(cov / (vf * vr).squareRoot())
    }

    // MARK: - The drift line

    /// shift ≈ a + v·t over the accepted frames (Theil–Sen: the median of pairwise slopes, then the median intercept),
    /// so one wrong match does not tilt it. t in seconds (or frame numbers when times are unknown).
    struct DriftLine: Equatable {
        var a: CGPoint
        var v: CGPoint
        /// Median distance of the frames used from the line (pixels).
        var spread: Double
        var samples: Int

        static let minimumSamples = 4
        /// A match further than max(this, 4 × the line's spread) from it is a wrong match.
        static let minTolerance: Double = 8

        func predict(_ t: Double) -> CGPoint { CGPoint(x: a.x + v.x * t, y: a.y + v.y * t) }
        var tolerance: Double { max(Self.minTolerance, 4 * 1.4826 * spread) }
        func fits(_ t: Double, _ s: CGPoint) -> Bool {
            let p = predict(t)
            return hypot(Double(p.x - s.x), Double(p.y - s.y)) <= tolerance
        }

        static func fit(_ points: [(t: Double, shift: CGPoint)]) -> DriftLine? {
            guard points.count >= minimumSamples else { return nil }
            let ts = points.map(\.t)
            guard let lo = ts.min(), let hi = ts.max(), hi - lo > 0 else { return nil }
            func median(_ v: [Double]) -> Double {
                let s = v.sorted()
                return s.isEmpty ? 0 : (s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2)
            }
            func axis(_ get: (CGPoint) -> CGFloat) -> (a: Double, v: Double) {
                var slopes: [Double] = []
                for i in points.indices { for j in points.indices where j > i && points[j].t != points[i].t {
                    slopes.append(Double(get(points[j].shift) - get(points[i].shift)) / (points[j].t - points[i].t))
                } }
                let v = median(slopes)
                let a = median(points.map { Double(get($0.shift)) - v * $0.t })
                return (a, v)
            }
            let x = axis { $0.x }, y = axis { $0.y }
            var line = DriftLine(a: CGPoint(x: x.a, y: y.a), v: CGPoint(x: x.v, y: y.v), spread: 0, samples: points.count)
            line.spread = median(points.map { p in
                let q = line.predict(p.t)
                return hypot(Double(q.x - p.shift.x), Double(q.y - p.shift.y))
            })
            return line
        }
    }

    // MARK: - One frame's record (logged, and plotted by Tools/AstroMeasurements/plot-alignment-log.py)

    struct Record: Equatable {
        var frame: Int
        var time: Double
        /// Translation onto the reference (pixels, Core Image coordinates) when lined up.
        var shift: CGPoint?
        var ncc: Float = 0
        var psr: Float = 0
        /// The best match was on the edge of a search (not lined up).
        var edge = false
        /// How it was lined up ("picture", "drift", "sensor", "spare") or why not.
        var how: String
        /// The drift line's and the motion sensor's predictions, when there were any.
        var drift: CGPoint?
        var gyro: CGPoint?

        /// One compact line: "frame 12 t 0.433 ok picture dx 3.10 dy -2.00 ncc 0.91 psr 24.1 edge 0 drift 3.0,-2.1 gyro -"
        var line: String {
            func pair(_ p: CGPoint?) -> String { p.map { String(format: "%.1f,%.1f", $0.x, $0.y) } ?? "-" }
            return String(format: "frame %d t %.3f %@ %@ dx %@ dy %@ ncc %.2f psr %.1f edge %d drift %@ gyro %@",
                          frame, time, shift == nil ? "no" : "ok", how,
                          shift.map { String(format: "%.2f", $0.x) } ?? "-", shift.map { String(format: "%.2f", $0.y) } ?? "-",
                          ncc, psr, edge ? 1 : 0, pair(drift), pair(gyro))
        }
    }

    // MARK: - Lining frames up to one reference

    /// Holds what every frame is compared with: the reference's coarse region and fine window, their spectra and the
    /// circle. align() is the whole method for one frame.
    final class Aligner {
        let extent: CGRect
        let circle: Circle?
        let region: CGRect
        /// The full-resolution window used for the fine step (Core Image coordinates).
        let window: CGRect
        private let context: CIContext
        private let coarse: Correlator
        private let fine: Correlator
        private let coarseWeights: [Float]
        private let fineWeights: [Float]
        private let refCoarse: Correlator.Spectrum
        private let refFine: Correlator.Spectrum
        private let refWindow: [Float]
        /// Full-resolution pixels per coarse-buffer pixel.
        private let coarseStep: CGFloat

        /// reference: upright frame (origin 0,0). windowCentre: where the fine window goes (the object, or the circle's
        /// centre). windowSide: power of two (256 for Lucky's live frames, 512 for Stack's photos). circle: nil = find it.
        init?(reference: CIImage, context: CIContext, windowCentre: CGPoint? = nil, windowSide: Int = 256,
              coarseSide: Int? = nil, circle: Circle?? = nil) {
            let e = reference.extent
            self.extent = e
            self.context = context
            let found = circle ?? FrameAlignment.circle(in: reference, context: context)
            self.circle = found
            let region = FrameAlignment.region(e, circle: found)
            self.region = region
            let cn = coarseSide ?? (region.width > 1600 ? 512 : 256)
            let fn = min(windowSide, Int(min(e.width, e.height)).prevPowerOfTwo)
            guard region.width >= 32, let coarse = Correlator(n: cn), let fine = Correlator(n: fn) else { return nil }
            self.coarse = coarse
            self.fine = fine
            coarseStep = region.width / CGFloat(cn)
            let centre = windowCentre ?? found?.centre ?? CGPoint(x: e.midX, y: e.midY)
            let side = CGFloat(fn)
            let wx = min(max(e.minX, (centre.x - side / 2).rounded()), e.maxX - side)
            let wy = min(max(e.minY, (centre.y - side / 2).rounded()), e.maxY - side)
            window = CGRect(x: wx, y: wy, width: side, height: side)
            coarseWeights = FrameAlignment.weights(n: cn, covering: region, circle: found)
            fineWeights = FrameAlignment.weights(n: fn, covering: window, circle: found)
            let rc = LuckyImaging.grey(reference, rect: region, scale: CGFloat(cn) / region.width, width: cn, height: cn, context: context)
            let rw = LuckyImaging.grey(reference, rect: window, scale: 1, width: fn, height: fn, context: context)
            guard let sc = coarse.spectrum(rc, weights: coarseWeights), let sf = fine.spectrum(rw, weights: fineWeights) else { return nil }
            refCoarse = sc
            refFine = sf
            refWindow = LuckyImaging.normalised(rw)
        }

        enum Outcome {
            case lined(shift: CGPoint, ncc: Float, psr: Float)
            case failed(why: String, ncc: Float, psr: Float, edge: Bool)
        }

        /// The coarse step alone: translation onto the reference (Core Image coordinates) and its confidence.
        func coarseShift(_ frame: CIImage) -> (shift: CGPoint, psr: Float, beyondRange: Bool)? {
            let cn = coarse.n
            let g = LuckyImaging.grey(frame, rect: region, scale: CGFloat(cn) / region.width, width: cn, height: cn, context: context)
            guard let s = coarse.spectrum(g, weights: coarseWeights), let p = coarse.correlate(s, refCoarse) else { return nil }
            return (CGPoint(x: -p.d.x * coarseStep, y: p.d.y * coarseStep), p.psr, p.beyondRange)
        }

        /// Lines `frame` up: from `hint` (a translation onto the reference, e.g. the object centroids' difference or the
        /// drift line's prediction) when given, otherwise from the coarse phase correlation.
        func align(_ frame: CIImage, hint: CGPoint? = nil) -> Outcome {
            guard frame.extent.size == extent.size else { return .failed(why: "size differs", ncc: 0, psr: 0, edge: false) }
            var start: CGPoint
            if let hint {
                start = hint
            } else {
                guard let c = coarseShift(frame) else { return .failed(why: "coarse unreadable", ncc: 0, psr: 0, edge: false) }
                if c.beyondRange { return .failed(why: "moved beyond the coarse range", ncc: 0, psr: c.psr, edge: true) }
                if c.psr < minPSR { return .failed(why: "coarse match weak", ncc: 0, psr: c.psr, edge: false) }
                start = c.shift
            }
            return refine(frame, from: start)
        }

        /// The fine step from a starting translation: phase correlation on the full-resolution window, then ±2 px with
        /// a sub-pixel fit, accepted only above the correlation gate.
        func refine(_ frame: CIImage, from start: CGPoint) -> Outcome {
            let n = fine.n
            let c = CGPoint(x: start.x.rounded(), y: start.y.rounded())
            guard abs(c.x) < extent.width / 2, abs(c.y) < extent.height / 2 else {
                return .failed(why: "start outside the frame", ncc: 0, psr: 0, edge: true)
            }
            let source = window.offsetBy(dx: -c.x, dy: -c.y)
            let g = LuckyImaging.grey(frame, rect: source, scale: 1, width: n, height: n, context: context)
            guard let s = fine.spectrum(g, weights: fineWeights), let p = fine.correlate(s, refFine) else {
                return .failed(why: "fine unreadable", ncc: 0, psr: 0, edge: false)
            }
            if p.beyondRange { return .failed(why: "fine match beyond range", ncc: 0, psr: p.psr, edge: true) }
            if p.psr < minPSR { return .failed(why: "fine match weak", ncc: 0, psr: p.psr, edge: false) }
            let cx = Int(p.d.x.rounded()), cy = Int(p.d.y.rounded())
            let frameWindow = LuckyImaging.normalised(g)
            let inset = max(abs(cx), abs(cy)) + 3
            guard let d = LuckyImaging.bestOffset(frame: frameWindow, reference: refWindow, width: n, height: n,
                                                  inset: inset, range: 2, centre: (cx, cy)) else {
                return .failed(why: "best match on the edge of the ±2 px search", ncc: 0, psr: p.psr, edge: true)
            }
            let score = ncc(frame: frameWindow, reference: refWindow, width: n, height: n, inset: inset,
                            d: (Int(d.x.rounded()), Int(d.y.rounded())), weights: fineWeights)
            if score < minNCC { return .failed(why: "poor correlation", ncc: score, psr: p.psr, edge: false) }
            let shift = CGPoint(x: c.x - d.x, y: c.y + d.y)
            return .lined(shift: shift, ncc: score, psr: p.psr)
        }
    }

    // MARK: - Sharpness for Stack (the Lucky measure)

    /// Higher = sharper: LuckyImaging's brightness-normalised gradient energy, on a copy at most `longSide` px long,
    /// counting only the picture inside the eyepiece circle. Replaces Stack's whole-centre edge average (not normalised
    /// for brightness, and it counted the ring).
    static func sharpness(_ image: CIImage, context: CIContext, circle: Circle?? = nil, longSide: CGFloat = 1024) -> Float {
        let e = image.extent
        let found = circle ?? FrameAlignment.circle(in: image, context: context)
        let r = region(e, circle: found)
        let scale = min(1, longSide / r.width)
        let n = max(8, Int(r.width * scale))
        let g = LuckyImaging.grey(image, rect: r, scale: scale, width: n, height: n, context: context)
        guard found != nil else {
            return LuckyImaging.sharpness(g, width: n, height: n, background: LuckyImaging.percentile(g, 0.2))
        }
        // Only pixels well inside the circle (weight 0.9 or more: away from its tapered edge) count.
        let w = weights(n: n, covering: r, circle: found)
        let inside = zip(g, w).filter { $0.1 >= 0.9 }.map(\.0)
        guard inside.count > 64 else { return 0 }
        let background = LuckyImaging.percentile(inside, 0.2)
        let s = LuckyImaging.boxSmooth(g, width: n, height: n)
        var gradient: Double = 0, signal: Double = 0
        for y in 1..<(n - 1) {
            for x in 1..<(n - 1) {
                let i = y * n + x
                guard w[i] >= 0.9, w[i - 1] >= 0.9, w[i + 1] >= 0.9, w[i - n] >= 0.9, w[i + n] >= 0.9 else { continue }
                let gx = Double(s[i + 1] - s[i - 1]), gy = Double(s[i + n] - s[i - n])
                gradient += gx * gx + gy * gy
                let v = Double(max(0, s[i] - background))
                signal += v * v
            }
        }
        return signal > 0 ? Float(gradient / signal * 1000) : 0
    }
}

private extension Int {
    /// The largest power of two not above self (at least 16).
    var prevPowerOfTwo: Int {
        guard self > 16 else { return 16 }
        return 1 << (Int.bitWidth - 1 - self.leadingZeroBitCount)
    }
}
