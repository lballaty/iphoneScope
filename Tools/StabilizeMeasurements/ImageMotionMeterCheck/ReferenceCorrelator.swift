//
// File: Tools/StabilizeMeasurements/ImageMotionMeterCheck/ReferenceCorrelator.swift
// Description: The tile correlator exactly as it was before the build 4 CPU work (feat/stabilize cb8ccca:
//              one complex FFT per tile, a scalar cross-power loop, new arrays per call), kept only as
//              the reference the Mac check compares the app's faster TileCorrelator against. Not in the app.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-12
//

import Accelerate

/// Reference phase correlation (pre-build-4 TileCorrelator).
final class ReferenceCorrelator {
    /// A tile's windowed, mean-removed spectrum.
    struct Spectrum {
        var re: [Float]
        var im: [Float]
    }

    let side: Int
    /// Gaussian width of the correlation peak (pixels): suppresses grain (the highest frequencies)
    /// and makes the peak a Gaussian, whose centre a 3-point fit finds.
    static let peakWidth: Float = 1.0

    private let log2Side: vDSP_Length
    private let setup: FFTSetup
    private let window: [Float]
    private let lowPass: [Float]
    private let lowPassSum: Float

    /// side: a power of two (64 in the app).
    init(side: Int) {
        self.side = side
        log2Side = vDSP_Length(Int(log2(Double(side))))
        setup = vDSP_create_fftsetup(log2Side, FFTRadix(kFFTRadix2))!
        // 2-D Hann window, so tile edges don't dominate the correlation.
        let n = side
        let hann = (0..<n).map { 0.5 - 0.5 * cos(2 * Float.pi * Float($0) / Float(n)) }
        var w = [Float](repeating: 0, count: n * n)
        for y in 0..<n { for x in 0..<n { w[y * n + x] = hann[x] * hann[y] } }
        window = w
        // Frequency of bin k is k/n cycles per pixel (wrapping above n/2); a spatial Gaussian of
        // width s has a spectral one of width 1/(2πs).
        let sigma = 1 / (2 * Float.pi * Self.peakWidth)
        var g = [Float](repeating: 0, count: n * n)
        for y in 0..<n {
            let fy = Float(y <= n / 2 ? y : y - n) / Float(n)
            for x in 0..<n {
                let fx = Float(x <= n / 2 ? x : x - n) / Float(n)
                g[y * n + x] = exp(-(fx * fx + fy * fy) / (2 * sigma * sigma))
            }
        }
        lowPass = g
        lowPassSum = g.reduce(0, +)
    }

    deinit { vDSP_destroy_fftsetup(setup) }

    /// Spectrum of the side x side tile at (x0, y0) of a grey image `width` pixels wide (row-major).
    func spectrum(_ grey: UnsafeBufferPointer<Float>, width: Int, x0: Int, y0: Int) -> Spectrum {
        let n = side
        var tile = [Float](repeating: 0, count: n * n)
        for y in 0..<n {
            let row = (y0 + y) * width + x0
            for x in 0..<n { tile[y * n + x] = grey[row + x] }
        }
        var mean: Float = 0
        vDSP_meanv(tile, 1, &mean, vDSP_Length(n * n))
        var negMean = -mean
        vDSP_vsadd(tile, 1, &negMean, &tile, 1, vDSP_Length(n * n))
        vDSP_vmul(tile, 1, window, 1, &tile, 1, vDSP_Length(n * n))
        var re = tile
        var im = [Float](repeating: 0, count: n * n)
        fft(&re, &im, direction: FFTDirection(kFFTDirection_Forward))
        return Spectrum(re: re, im: im)
    }

    /// Shift that moves `reference` onto `current` (pixels, sub-pixel; x right, y down the rows),
    /// with the correlation peak height (0...1: 1 = identical apart from the shift).
    func shift(of current: Spectrum, from reference: Spectrum) -> (dx: Float, dy: Float, confidence: Float)? {
        let n = side, count = n * n
        var re = [Float](repeating: 0, count: count), im = [Float](repeating: 0, count: count)
        for k in 0..<count {
            // current * conj(reference), normalised to unit magnitude, then weighted.
            let a = current.re[k], b = current.im[k], c = reference.re[k], d = reference.im[k]
            let r = a * c + b * d, i = b * c - a * d
            let m = (r * r + i * i).squareRoot()
            if m > 1e-9 { re[k] = r / m * lowPass[k]; im[k] = i / m * lowPass[k] }
        }
        fft(&re, &im, direction: FFTDirection(kFFTDirection_Inverse))
        var peak: Float = 0
        var index: vDSP_Length = 0
        vDSP_maxvi(re, 1, &peak, &index, vDSP_Length(count))
        guard peak.isFinite else { return nil }
        let px = Int(index) % n, py = Int(index) / n
        func value(_ x: Int, _ y: Int) -> Float { re[((y + n) % n) * n + (x + n) % n] }
        // Sub-pixel peak: a 3-point Gaussian (log-parabola) fit. Tested 2026-12-11 on a scope photo:
        // a plain parabola on the unweighted peak read 0.5 px as 0.29; the sinc estimator
        // (Foroosh 2002) removed that but read grain alone as 0.2 px of movement; this reads known
        // shifts of 0-15 px within ~0.05 px.
        func refine(_ minus: Float, _ centre: Float, _ plus: Float) -> Float {
            guard centre > 1e-9 else { return 0 }
            let lm = log(max(minus, centre * 1e-3)), l0 = log(centre), lp = log(max(plus, centre * 1e-3))
            let denominator = lm - 2 * l0 + lp
            guard denominator < -1e-6 else { return 0 }
            return max(-0.5, min(0.5, 0.5 * (lm - lp) / denominator))
        }
        var dx = Float(px) + refine(value(px - 1, py), value(px, py), value(px + 1, py))
        var dy = Float(py) + refine(value(px, py - 1), value(px, py), value(px, py + 1))
        if dx > Float(n / 2) { dx -= Float(n) }
        if dy > Float(n / 2) { dy -= Float(n) }
        // A perfect match puts all of the weighted spectrum into the peak.
        return (dx, dy, peak / lowPassSum)
    }

    private func fft(_ re: inout [Float], _ im: inout [Float], direction: FFTDirection) {
        re.withUnsafeMutableBufferPointer { r in
            im.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                vDSP_fft2d_zip(setup, &split, 1, 0, log2Side, log2Side, direction)
            }
        }
    }

    static func median(_ values: [Float]) -> Float {
        guard !values.isEmpty else { return 0 }
        let s = values.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}
