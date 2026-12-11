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
        // Only tiles that agree with the median count: within consensusRadius of it. Real shimmer
        // moves tiles by tenths of a pixel; on a featureless or out-of-focus picture the "peaks" are
        // noise and scatter across the whole search range (iPhone 12 indoors, 2026-12-11: 490-1060
        // photo px/s with tiles ~20 analysis px apart, the sensors still, Steady gave up).
        let agreeing = shifts.filter { (($0.dx - dx) * ($0.dx - dx) + ($0.dy - dy) * ($0.dy - dy)).squareRoot() <= Self.consensusRadius }
        guard !agreeing.isEmpty else { return nil }
        let cx = TileCorrelator.median(agreeing.map(\.dx)), cy = TileCorrelator.median(agreeing.map(\.dy))
        let spread = TileCorrelator.median(agreeing.map { (($0.dx - cx) * ($0.dx - cx) + ($0.dy - cy) * ($0.dy - cy)).squareRoot() })
        return Reading(dx: cx, dy: cy, shimmer: spread, tilesUsed: agreeing.count, framePixelsPerUnit: framePixelsPerUnit)
    }

    /// A tile agrees with the whole-picture shift when within this distance (analysis px, ~6 photo px
    /// at the app's crop): far above real shimmer, far below the ±32 px a noise peak can land on.
    static let consensusRadius: Float = 2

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

    /// Grey analysis square straight from a camera frame's brightness (Y) plane, with Accelerate and no
    /// Core Image: on an iPhone 12 the Core Image route cost 6.9 ms per check (2026-12-11, Release),
    /// about 10% of a core at 15 checks a second. The square is in the sensor's own (landscape)
    /// orientation; only the size of the movement is used, so that doesn't matter. Nil if the frame
    /// isn't bi-planar YUV (then use grey(from: CIImage)).
    static func grey(from pixelBuffer: CVPixelBuffer, fraction: CGFloat) -> (pixels: [Float], framePixelsPerUnit: Float)? {
        let format = CVPixelBufferGetPixelFormatType(pixelBuffer)
        guard format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              CVPixelBufferGetPlaneCount(pixelBuffer) >= 2 else { return nil }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0), height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        var crop = Int(CGFloat(min(width, height)) * fraction)
        guard crop >= side / 2, min(width, height) >= side,
              let base = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0)?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        // Within 25% of the analysis size, take the square at the frame's own resolution: no resizing.
        // (Resizing 282 -> 256 px was most of the remaining 3 ms per check on the iPhone 12, 2026-12-11.)
        let native = crop <= side * 5 / 4
        if native { crop = side }
        let x0 = (width - crop) / 2, y0 = (height - crop) / 2
        var small = [UInt8](repeating: 0, count: side * side)
        if native {
            small.withUnsafeMutableBufferPointer { out in
                for y in 0..<side {
                    (out.baseAddress! + y * side).update(from: base + (y0 + y) * rowBytes + x0, count: side)
                }
            }
        } else {
            var source = vImage_Buffer(data: base + y0 * rowBytes + x0, height: vImagePixelCount(crop),
                                       width: vImagePixelCount(crop), rowBytes: rowBytes)
            let error = small.withUnsafeMutableBytes { bytes -> vImage_Error in
                var destination = vImage_Buffer(data: bytes.baseAddress, height: vImagePixelCount(side),
                                                width: vImagePixelCount(side), rowBytes: side)
                return vImageScale_Planar8(&source, &destination, nil, vImage_Flags(kvImageNoFlags))
            }
            guard error == kvImageNoError else { return nil }
        }
        let count = vDSP_Length(side * side)
        var grey = [Float](repeating: 0, count: side * side)
        vDSP_vfltu8(small, 1, &grey, 1, count)
        var scale: Float = 1 / 255
        vDSP_vsmul(grey, 1, &scale, &grey, 1, count)
        return (grey, Float(crop) / Float(side))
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
    /// Frames analysed per second (the camera delivers 30). Was 15: on the iPhone 12 a check costs
    /// ~3 ms even on the fast path (2026-12-11, Release; 0.3 ms on a Mac), so 10 keeps it near 3% of a
    /// core; Steady's 0.6 s hold still spans 6 checks.
    static let rate = 10.0
    /// Centre square analysed, as a fraction of the live frame's shorter side. A quarter keeps the
    /// analysis near the live frame's own resolution (1504x1128 on the iPhone 12, 2026-12-11), so a
    /// 0.05 px reading error is ~0.15 photo px.
    static let fraction: CGFloat = 0.25
    /// Fewer usable tiles than this (of 16): the picture has too little detail; sensors decide alone.
    static let minimumTiles = 4
    /// Level from the blur a photo would get at the current shutter speed: still under half a photo
    /// pixel (below what a photo resolves), settling under 1.5 px. A picture moving faster than
    /// `jumpSpeed` (40 photo px in one check) is shaking whatever the shutter: a bump.
    /// Tuned 2026-12-11 on the iPhone 12 on the scope in a breeze (unstabilised live frames, 1/331 s):
    /// the picture moved 40-200 photo px/s while the motion sensors read 0.003-0.004 rad/s. With the
    /// first guesses (0.25 / 1.0 px, bump 150 px/s, from the stabilised test video's 14-53 px/s) the
    /// dot changed 148 times in 7 minutes. Ordinary tremor must not read as a bump.
    static let stillBlur: Float = 0.5
    static let settlingBlur: Float = 1.5
    static let jumpSpeed: Float = 600
    /// Speed is the peak over this window, so the dot doesn't flicker (as for the sensors).
    static let window = 0.3
    /// After the measurement (re)starts (camera start, zoom change, a gap in frames), checks are
    /// ignored for this long: the camera is still settling (exposure, focus, the restored zoom), and
    /// on the iPhone 12 the first checks read 240-400 photo px/s with the scope still (2026-12-11).
    static let warmUp = 1.0

    struct Sample {
        /// Presentation time of the frame (seconds).
        var time: Double
        /// Whole-picture speed, photo pixels per second.
        var speed: Float
        /// The lower of this check's and the previous check's speed: a level needs two checks in a
        /// row, so one odd check (a capture, an exposure step) doesn't flip the dot. Used for the
        /// level, Steady and ranking; `speed` is logged.
        var confirmedSpeed: Float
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
        /// The frame came through the fast brightness-plane path (false: Core Image fallback).
        var fastPath = true
        /// Mean brightness of the analysed square (0...1): the live picture's brightness, for the
        /// low-light investigation (2026-12-11) and its exposure logging.
        var brightness: Float = -1
        /// Enough detail to measure (or a jump). False: the sensors decide alone.
        var measurable: Bool { jumped || tiles >= PictureSteadiness.minimumTiles }
    }

    private let meter = ImageMotionMeter()
    private var lastTime: Double?
    /// Time of the last check where most tiles agreed (solidTiles or more), frameQueue: only such a
    /// picture can "jump". On a defocused picture the matches flicker around minimumTiles, and every
    /// drop read as a bump (Mac test 2026-12-11 on the operator's video blurred 12 px: 13 of 61
    /// checks shaking with the scope still).
    private var lastSolid: Double?
    static let solidTiles = 10
    /// When the measurement (re)started, for the warm-up (frameQueue).
    private var startedAt: Double?
    /// Previous measurable check's speed, for confirmedSpeed (frameQueue).
    private var previousSpeed: Float?

    /// Forgets the previous frame (zoom changed, camera restarted). frameQueue.
    func reset() {
        meter.reset()
        lastTime = nil
        lastSolid = nil
        startedAt = nil
        previousSpeed = nil
    }

    /// frameQueue. photoScale: photo pixels per live-frame pixel. `fallback` makes the frame for the
    /// Core Image route when the buffer isn't YUV. Nil (ignore) for the first frame, after a gap of
    /// more than half a second, and during the warm-up; otherwise a sample, `measurable` false when
    /// the picture has too little detail (a loss of the matches within a second of a check where most
    /// tiles agreed is a jump instead).
    func analyse(_ pixelBuffer: CVPixelBuffer, fallback: () -> CIImage, time: Double, photoScale: Float,
                 context: CIContext) -> Sample? {
        let started = CACurrentMediaTime()
        let fast = ImageMotionMeter.grey(from: pixelBuffer, fraction: Self.fraction)
        let grey = fast ?? ImageMotionMeter.grey(from: fallback(), context: context, fraction: Self.fraction)
        let reading = meter.feed(grey.pixels, framePixelsPerUnit: grey.framePixelsPerUnit)
        var brightness: Float = 0
        vDSP_meanv(grey.pixels, 1, &brightness, vDSP_Length(grey.pixels.count))
        let previous = lastTime
        lastTime = time
        guard let previous, time > previous, time - previous < 0.5 else {
            startedAt = time
            previousSpeed = nil
            return nil
        }
        if let startedAt, time - startedAt < Self.warmUp { return nil }
        let cost = CACurrentMediaTime() - started
        guard let reading, reading.tilesUsed >= Self.minimumTiles else {
            if let lastSolid, time - lastSolid < 1 {
                let confirmed = min(Self.jumpSpeed, previousSpeed ?? Self.jumpSpeed)
                previousSpeed = Self.jumpSpeed
                return Sample(time: time, speed: Self.jumpSpeed, confirmedSpeed: confirmed, shimmer: 0,
                              tiles: reading?.tilesUsed ?? 0, cost: cost, jumped: true, fastPath: fast != nil, brightness: brightness)
            }
            previousSpeed = nil
            return Sample(time: time, speed: 0, confirmedSpeed: 0, shimmer: 0, tiles: reading?.tilesUsed ?? 0,
                          cost: cost, fastPath: fast != nil, brightness: brightness)
        }
        if reading.tilesUsed >= Self.solidTiles { lastSolid = time }
        let unit = reading.framePixelsPerUnit * photoScale
        let speed = reading.magnitude * unit / Float(time - previous)
        let confirmed = min(speed, previousSpeed ?? speed)
        previousSpeed = speed
        return Sample(time: time, speed: speed, confirmedSpeed: confirmed, shimmer: reading.shimmer * unit,
                      tiles: reading.tilesUsed, cost: cost, fastPath: fast != nil, brightness: brightness)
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

/// Once-a-second summary of the picture checks for the diagnostics log (frameQueue): an unbiased
/// record of the picture's movement. The dot's change lines alone showed only the moments it changed
/// (2026-12-11), which made the tremor look worse than it was.
struct PictureSummary {
    private var speeds: [Float] = []
    private var shimmers: [Float] = []
    private var minTiles = Int.max
    private var cost = 0.0
    private var count = 0
    private var notMeasurable = 0
    private var jumps = 0
    private var slow = 0
    private var since: Double?

    mutating func add(_ s: PictureSteadiness.Sample) {
        count += 1
        cost += s.cost
        if !s.fastPath { slow += 1 }
        if s.jumped { jumps += 1 } else if !s.measurable { notMeasurable += 1 } else {
            speeds.append(s.speed)
            shimmers.append(s.shimmer)
            minTiles = min(minTiles, s.tiles)
        }
    }

    /// The line for the last second, once a second (nil otherwise); starts a new second.
    mutating func lineIfDue(now: Double) -> String? {
        guard let start = since else { since = now; return nil }
        guard now - start >= 1, count > 0 else { return nil }
        defer { self = PictureSummary(); since = now }
        let sorted = speeds.sorted()
        func at(_ q: Double) -> Float { sorted.isEmpty ? -1 : sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * q))] }
        return String(format: "picture second: %d checks (%d measured, %d no detail, %d jumps, %d slow path), speed median %.1f max %.1f photo px/s, shimmer median %.2f px, fewest tiles %d, %.2f ms per check",
                      count, speeds.count, notMeasurable, jumps, slow, at(0.5), at(1), TileCorrelator.median(shimmers),
                      minTiles == Int.max ? 0 : minTiles, cost / Double(count) * 1000)
    }
}
