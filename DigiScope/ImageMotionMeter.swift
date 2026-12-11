//
// File: DigiScope/ImageMotionMeter.swift
// Description: Movement measured from the picture itself, for the shake dot and Steady alongside
//              Core Motion. The centre of each analysed live frame is reduced to a small grey square,
//              cut into tiles, and each tile is lined up with the same tile of the previous frame by
//              phase correlation (TileCorrelator: Accelerate FFT, sub-pixel peak). The median tile
//              shift is the whole picture moving (scope tremor, which the motion sensors miss below
//              their thresholds); how far the tiles disagree with it is air shimmer (heat haze moves
//              parts of the picture independently). Accelerate + Core Image only, so it can be tested
//              on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
//

import Accelerate
import CoreImage
import QuartzCore
import os

/// Phase correlation of square grey tiles: the sub-pixel shift between two tiles of the same place.
/// Also used by the shimmer-aware stack (patch-by-patch alignment).
final class TileCorrelator {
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

final class ImageMotionMeter {
    /// Side of the grey analysis square (pixels) and of each tile.
    static let side = 256
    static let tileSide = 64
    static var tilesPerSide: Int { side / tileSide }
    /// Side of the live-frame centre square that is reduced to the analysis square, as a fraction of
    /// the frame's shorter side.
    static let centreFraction: CGFloat = 0.5
    /// A tile counts only when its correlation peak is at least this high (0...1): blank sky, a
    /// flat wall or deep shadow give no reliable shift.
    static let minimumConfidence: Float = 0.08

    /// One comparison of a frame with the previous one. Shifts are in analysis pixels (x to the
    /// right, y down the picture's rows); multiply by `framePixelsPerUnit` for live-frame pixels.
    struct Reading {
        /// Whole-picture shift since the previous frame (median of the usable tiles).
        var dx: Float
        var dy: Float
        /// Shimmer: median distance of the usable tiles' shifts from the whole-picture shift.
        var shimmer: Float
        /// Tiles with a clear correlation peak, of tilesPerSide².
        var tilesUsed: Int
        /// Live-frame pixels per analysis pixel.
        var framePixelsPerUnit: Float
        var magnitude: Float { (dx * dx + dy * dy).squareRoot() }
    }

    private let correlator = TileCorrelator(side: ImageMotionMeter.tileSide)
    /// Previous frame's tile spectra.
    private var previous: [TileCorrelator.Spectrum]?
    private var previousUnit: Float = 1

    /// Forgets the previous frame (camera restarted, zoom changed).
    func reset() { previous = nil }

    /// Feeds one grey analysis square (side x side, row-major, 0...1). Returns nil for the first frame
    /// after a reset or when no tile has enough detail.
    func feed(_ grey: [Float], framePixelsPerUnit: Float) -> Reading? {
        guard grey.count == Self.side * Self.side else { return nil }
        let t = Self.tilesPerSide, n = Self.tileSide
        let spectra = grey.withUnsafeBufferPointer { g in
            (0..<(t * t)).map { correlator.spectrum(g, width: Self.side, x0: ($0 % t) * n, y0: ($0 / t) * n) }
        }
        defer {
            previous = spectra
            previousUnit = framePixelsPerUnit
        }
        guard let previous, previous.count == spectra.count, previousUnit == framePixelsPerUnit else { return nil }
        var shifts: [(dx: Float, dy: Float)] = []
        for i in spectra.indices {
            if let s = correlator.shift(of: spectra[i], from: previous[i]), s.confidence >= Self.minimumConfidence {
                shifts.append((s.dx, s.dy))
            }
        }
        guard !shifts.isEmpty else { return nil }
        let dx = TileCorrelator.median(shifts.map(\.dx)), dy = TileCorrelator.median(shifts.map(\.dy))
        let spread = TileCorrelator.median(shifts.map { (($0.dx - dx) * ($0.dx - dx) + ($0.dy - dy) * ($0.dy - dy)).squareRoot() })
        return Reading(dx: dx, dy: dy, shimmer: spread, tilesUsed: shifts.count, framePixelsPerUnit: framePixelsPerUnit)
    }

    /// Grey analysis square from the centre of a live frame (any orientation), and live-frame pixels
    /// per analysis pixel. `fraction`: side of the centre square / the frame's shorter side.
    static func grey(from image: CIImage, context: CIContext,
                     fraction: CGFloat = centreFraction) -> (pixels: [Float], framePixelsPerUnit: Float) {
        let e = image.extent
        let crop = min(e.width, e.height) * fraction
        let scale = CGFloat(side) / crop
        let centre = image.cropped(to: CGRect(x: e.midX - crop / 2, y: e.midY - crop / 2, width: crop, height: crop))
        let small = centre
            .transformed(by: CGAffineTransform(translationX: -centre.extent.minX, y: -centre.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return (greyPixels(small, width: side, height: side, context: context), Float(1 / scale))
    }

    /// Grey values (0...1, row-major from the top) of an image's (0, 0, width, height) area.
    static func greyPixels(_ image: CIImage, width: Int, height: Int, context: CIContext) -> [Float] {
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        context.render(image, toBitmap: &rgba, rowBytes: width * 4,
                       bounds: CGRect(x: 0, y: 0, width: width, height: height),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        var grey = [Float](repeating: 0, count: width * height)
        for i in grey.indices {
            let p = i * 4
            grey[i] = (0.2126 * Float(rgba[p]) + 0.7152 * Float(rgba[p + 1]) + 0.0722 * Float(rgba[p + 2])) / 255
        }
        return grey
    }
}

/// Picture steadiness for the shake dot and Steady: runs ImageMotionMeter on live frames (frameQueue)
/// and turns its readings into a level (main).
final class PictureSteadiness {
    /// Frames analysed per second (the camera delivers 30).
    static let rate = 15.0
    /// Centre square analysed, as a fraction of the live frame's shorter side. A quarter keeps the
    /// analysis near the live frame's own resolution (1504x1128 on the iPhone 12, 2026-12-11), so a
    /// 0.05 px reading error is ~0.15 photo px.
    static let fraction: CGFloat = 0.25
    /// Fewer usable tiles than this (of 16): the picture has too little detail; sensors decide alone.
    static let minimumTiles = 4
    /// Level from the blur a photo would get at the current shutter speed: still under 0.25 photo px,
    /// settling under 1 px. A picture moving faster than `jumpSpeed` is shaking whatever the shutter
    /// (a bump). First guesses from the 2026-12-11 railing test (1x, 1/332 s, breeze): picture speed
    /// median 14, max 53 photo px/s (5 s video, checked 15 times a second), i.e. under 0.2 px of blur
    /// per photo, while the motion sensors read 0.002-0.007 rad/s (their still threshold is 0.02).
    static let stillBlur: Float = 0.25
    static let settlingBlur: Float = 1.0
    static let jumpSpeed: Float = 150
    /// Speed is the peak over this window, so the dot doesn't flicker (as for the sensors).
    static let window = 0.3

    struct Sample {
        /// Presentation time of the frame (seconds).
        var time: Double
        /// Whole-picture speed, photo pixels per second.
        var speed: Float
        /// Tile disagreement since the previous analysed frame, photo pixels (air shimmer).
        var shimmer: Float
        var tiles: Int
        /// Time spent (grey square + comparison), seconds.
        var cost: Double
        /// The picture had detail just before and now no tile matches: it moved further than the
        /// tiles can follow (half a tile, ~32 live px between checks), i.e. a bump. Speed is then
        /// set to jumpSpeed. Tested 2026-12-11: a 20 px/frame jump on the real video otherwise
        /// read as "no detail" and was ignored.
        var jumped = false
    }

    private let meter = ImageMotionMeter()
    private var lastTime: Double?
    /// Time of the last frame with enough detail to measure (frameQueue).
    private var lastMeasured: Double?

    /// Forgets the previous frame (zoom changed, camera restarted). frameQueue.
    func reset() {
        meter.reset()
        lastTime = nil
        lastMeasured = nil
    }

    /// frameQueue. photoScale: photo pixels per live-frame pixel. Nil for the first frame, a gap of
    /// more than half a second, or a picture without enough detail (unless that follows a measured
    /// frame within a second: then a jump).
    func analyse(_ frame: CIImage, time: Double, photoScale: Float, context: CIContext) -> Sample? {
        let started = CACurrentMediaTime()
        let grey = ImageMotionMeter.grey(from: frame, context: context, fraction: Self.fraction)
        let reading = meter.feed(grey.pixels, framePixelsPerUnit: grey.framePixelsPerUnit)
        let previous = lastTime
        lastTime = time
        guard let previous, time > previous, time - previous < 0.5 else { return nil }
        guard let reading, reading.tilesUsed >= Self.minimumTiles else {
            if let lastMeasured, time - lastMeasured < 1 {
                return Sample(time: time, speed: Self.jumpSpeed, shimmer: 0, tiles: reading?.tilesUsed ?? 0,
                              cost: CACurrentMediaTime() - started, jumped: true)
            }
            return nil
        }
        lastMeasured = time
        let unit = reading.framePixelsPerUnit * photoScale
        return Sample(time: time, speed: reading.magnitude * unit / Float(time - previous),
                      shimmer: reading.shimmer * unit, tiles: reading.tilesUsed,
                      cost: CACurrentMediaTime() - started)
    }

    /// Level for a picture speed (photo px/s) at a shutter speed (seconds).
    static func level(speed: Float, exposure: Double) -> ShakeLevel {
        if speed >= jumpSpeed { return .shaking }
        let blur = speed * Float(exposure)
        return blur < stillBlur ? .still : blur < settlingBlur ? .settling : .shaking
    }
}

/// How much the phone (and scope) is moving, shown as a green / amber / red dot. Mirrored to the
/// remote in RemoteState (raw values are on the wire: don't rename). Moved here from MotionMonitor.swift
/// on 2026-12-11 so this file builds on a Mac.
enum ShakeLevel: String, Codable {
    case still
    case settling
    case shaking
}

extension ShakeLevel {
    private var rank: Int {
        switch self {
        case .still: return 0
        case .settling: return 1
        case .shaking: return 2
        }
    }

    /// The less steady of two levels.
    func worse(_ other: ShakeLevel) -> ShakeLevel { other.rank > rank ? other : self }
}

/// Highest picture speed seen while each capture is open, like MotionMonitor's sensor peak (any thread).
final class PicturePeakRecorder {
    private let state = OSAllocatedUnfairLock(initialState: (next: 0, open: [Int: Float]()))

    /// Starts recording; pass the token to end(_:).
    func begin() -> Int {
        state.withLock { s in
            s.next += 1
            s.open[s.next] = -1
            return s.next
        }
    }

    /// A picture sample's speed (photo px/s), from the frame queue.
    func record(_ speed: Float) {
        state.withLock { s in
            for key in s.open.keys { s.open[key] = max(s.open[key] ?? -1, speed) }
        }
    }

    /// Peak speed since begin; nil if no picture sample arrived meanwhile.
    func end(_ token: Int) -> Float? {
        let peak = state.withLock { $0.open.removeValue(forKey: token) } ?? -1
        return peak >= 0 ? peak : nil
    }
}
