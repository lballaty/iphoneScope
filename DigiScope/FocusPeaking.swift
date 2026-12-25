//
// File: DigiScope/FocusPeaking.swift
// Description: Focus peaking (build 3; operator 2026-12-11: "the peaking would help though for sure"): outlines the
//              sharpest edges of the live picture in red, as a see-through layer over the live view. View only, never
//              the photo. Each phone computes its own: the camera phone from the camera's frames (the Y plane, as the
//              picture steadiness does: no Core Image, about a millisecond), the remote from the frames it receives,
//              so the camera phone pays nothing for the remote's peaking.
//              - Whole picture: the frame scaled to at most half size and at most `wholeLongSide` (512) on its long
//                side (less noise, fewer pixels).
//              - Loupe: the loupe's area at the frame's full resolution, so the 4× view gets fine outlines.
//              Edge strength = |left - right| + |up - down| (fine detail, which is what blur removes first).
//              A pixel is marked when its edge strength is near the sharpest in the picture (55% of the 99.9th
//              percentile) and well above the noise (4 × the median + 8), so a blurred or noisy picture shows few
//              or no marks, and the marks gather on what is in focus as focus improves.
//              Night mode (everything shown red): the red marks get a dark rim, so they stand out on a red screen.
//              Tools/StabilizeMeasurements/FocusPeakingCheck tests orientation, the response and timing on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix): whole picture peaked at 512 px long (about 0.2 Mpx) for the 5 ms target
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix): whole picture reads every k-th row only (k = 3 on the iPhone 12)
//

import Accelerate
import CoreGraphics
import CoreVideo
import Foundation

enum FocusPeaking {
    /// Per-phone display choice (like the grid), kept across launches; not part of configurations.
    static let defaultsKey = "focusPeaking"
    /// Peaking updates per second on the camera phone (halved when the phone is hot).
    static let rate = 15.0
    /// Longest side of the whole picture that is peaked (pixels). 512 (about 0.2 Mpx from the iPhone 12's 1504 × 1128
    /// live frames, a third of their size) by lead decision 2026-12-25: at half size (0.42 Mpx) peaking cost 9.9 ms a
    /// frame on a cool iPhone 12 (build 7 device run), over the 5 ms target and the self-check's 12 % of a core. The
    /// marks are coarser; the loupe still peaks at the frame's full resolution.
    static let wholeLongSide = 512
    /// Marked when the edge strength is at least this share of the picture's 99.9th percentile ...
    static let shareOfSharpest = 0.55
    /// ... and at least noiseFactor × the median edge strength + noiseFloor (the median is mostly noise).
    static let noiseFactor = 4
    static let noiseFloor = 8
    /// Never below this edge strength (0-510), so a flat grey picture shows nothing.
    static let minimumStrength = 16

    /// An 8-bit grey picture, upright (portrait as the app shows it), row-major, no padding.
    struct Grey {
        var pixels: [UInt8]
        var width: Int
        var height: Int
    }

    /// The marks, with what they were made from (for logging).
    struct Result {
        var image: CGImage
        var marked: Int
        var threshold: Int
        var median: Int
        var p999: Int
        var pixels: Int
        /// Time per stage (seconds), for the log: grey picture (camera phone only), edges, overlay image.
        var greySeconds = 0.0, edgeSeconds = 0.0, imageSeconds = 0.0
    }

    /// Working memory kept from frame to frame, so a frame does not allocate and zero-fill ~4 MB afresh
    /// (2026-12-12: the camera phone's peaking cost 11.8 ms a frame on the iPhone 12 vs 0.85 ms on the Mac for
    /// the same picture; allocation is the leading suspect, checked with the stage timings in the log line).
    /// One instance per queue: never shared between the camera's frame queue and the remote's.
    final class Buffers {
        var binned: [UInt8] = []
        var upright: [UInt8] = []
        var strength: [UInt16] = []
        var rgba: [UInt8] = []
        public init() {}

        /// `array` with exactly `count` elements: reused when the size is unchanged, else made afresh (zeroed).
        static func sized<T: Numeric>(_ array: inout [T], _ count: Int) {
            if array.count != count { array = [T](repeating: 0, count: count) }
        }
    }

    /// Seconds since `start` (DispatchTime uptime, nanoseconds).
    static func since(_ start: UInt64) -> Double { Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9 }

    // MARK: - Grey pictures

    /// From the camera's luma plane: `y` points at a sensor-orientation (landscape) plane of `width` × `height`
    /// with `rowBytes`. The app shows it rotated a quarter turn clockwise (portrait). `crop` is the part to use,
    /// in portrait picture coordinates (0...1, origin top-left); nil = the whole picture, scaled down (`wholeLongSide`).
    static func grey(y: UnsafeRawPointer, width: Int, height: Int, rowBytes: Int, crop: CGRect?,
                     buffers: Buffers? = nil) -> Grey? {
        // Portrait (px, py) <-> sensor (sx, sy) = (py × W, (1 - px) × H); see LoupeArea.devicePoint.
        var sx0 = 0, sy0 = 0, sw = width, sh = height
        if let c = crop {
            let x0 = Int((c.minY * Double(width)).rounded()), x1 = Int((c.maxY * Double(width)).rounded())
            let y0 = Int(((1 - c.maxX) * Double(height)).rounded()), y1 = Int(((1 - c.minX) * Double(height)).rounded())
            sx0 = max(0, min(width - 1, x0)); sy0 = max(0, min(height - 1, y0))
            sw = max(1, min(width, x1) - sx0); sh = max(1, min(height, y1) - sy0)
        }
        guard sw >= 8, sh >= 8 else { return nil }
        var source = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: y.advanced(by: sy0 * rowBytes + sx0)),
                                   height: vImagePixelCount(sh), width: vImagePixelCount(sw), rowBytes: rowBytes)
        // Whole picture: at most half size and at most `wholeLongSide` on the long side (averaging also lowers the
        // noise). The iPhone 12's live frames are 1504 × 1128: 512 × 384 peaked (about 0.2 Mpx, since 2026-12-25; it
        // was half size, 0.42 Mpx, at 9.9 ms a frame).
        let work = buffers ?? Buffers()
        var bw = sw, bh = sh
        if crop == nil {
            let scale = min(0.5, Double(wholeLongSide) / Double(max(sw, sh)))
            bw = max(8, Int(Double(sw) * scale)); bh = max(8, Int(Double(sh) * scale))
            Buffers.sized(&work.binned, bw * bh)
            let ok = work.binned.withUnsafeMutableBytes { out -> Bool in
                var dest = vImage_Buffer(data: out.baseAddress, height: vImagePixelCount(bh),
                                         width: vImagePixelCount(bw), rowBytes: bw)
                // Read only every k-th row of the camera's frame (k = source rows per output row, rounded: 3 for the
                // iPhone 12's 1128 rows -> 376, scaled to 384): reading the frame was the largest step (grey 2.84 of
                // 5.38 ms a frame at 512 px, build 7 device run 2026-12-25; lead decision: fewer rows read, same 512 px
                // output). Every 2nd row measured 5.10 ms (grey 2.26), still over the 5 ms target.
                let k = max(1, Int((Double(sh) / Double(bh)).rounded()))
                var rows = vImage_Buffer(data: source.data, height: vImagePixelCount(sh / k), width: source.width,
                                         rowBytes: source.rowBytes * k)
                return vImageScale_Planar8(&rows, &dest, nil, vImage_Flags(kvImageNoFlags)) == kvImageNoError
            }
            guard ok else { return nil }
        }
        // A quarter turn clockwise: sensor bw × bh -> portrait bh × bw.
        Buffers.sized(&work.upright, bw * bh)
        let rotated = work.upright.withUnsafeMutableBytes { out -> Bool in
            var dest = vImage_Buffer(data: out.baseAddress, height: vImagePixelCount(bw),
                                     width: vImagePixelCount(bh), rowBytes: bh)
            if crop == nil {
                return work.binned.withUnsafeMutableBytes { b -> Bool in
                    var src = vImage_Buffer(data: b.baseAddress, height: vImagePixelCount(bh),
                                            width: vImagePixelCount(bw), rowBytes: bw)
                    return vImageRotate90_Planar8(&src, &dest, UInt8(kRotate90DegreesClockwise), 0,
                                                  vImage_Flags(kvImageNoFlags)) == kvImageNoError
                }
            }
            return vImageRotate90_Planar8(&source, &dest, UInt8(kRotate90DegreesClockwise), 0,
                                          vImage_Flags(kvImageNoFlags)) == kvImageNoError
        }
        guard rotated else { return nil }
        // Shares the buffer's storage (no copy); the Grey must not outlive this frame's work.
        return Grey(pixels: work.upright, width: bh, height: bw)
    }

    /// From a picture (the remote's received frames), at most `maxLongSide` on the long side.
    static func grey(from image: CGImage, maxLongSide: Int = 800) -> Grey? {
        let long = max(image.width, image.height)
        let scale = long > maxLongSide ? Double(maxLongSide) / Double(long) : 1
        let w = max(1, Int(Double(image.width) * scale)), h = max(1, Int(Double(image.height) * scale))
        guard w >= 8, h >= 8 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h)
        let drawn = pixels.withUnsafeMutableBytes { out -> Bool in
            guard let context = CGContext(data: out.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? Grey(pixels: pixels, width: w, height: h) : nil
    }

    // MARK: - Marks

    /// The marks for a grey picture: red where the edges are sharpest, see-through elsewhere; with `rim`
    /// (night mode) a dark rim around each mark.
    static func marks(_ g: Grey, rim: Bool, buffers: Buffers? = nil) -> Result? {
        let t0 = DispatchTime.now().uptimeNanoseconds
        let w = g.width, h = g.height
        guard w >= 3, h >= 3, g.pixels.count >= w * h else { return nil }
        let work = buffers ?? Buffers()
        // Only the inner pixels are written; the border stays 0 from when the buffer was made at this size.
        Buffers.sized(&work.strength, w * h)
        var histogram = [Int](repeating: 0, count: 511)
        g.pixels.withUnsafeBufferPointer { p in
            work.strength.withUnsafeMutableBufferPointer { s in
                for y in 1..<(h - 1) {
                    let row = y * w
                    for x in 1..<(w - 1) {
                        let i = row + x
                        let dx = abs(Int(p[i + 1]) - Int(p[i - 1]))
                        let dy = abs(Int(p[i + w]) - Int(p[i - w]))
                        let e = dx + dy
                        s[i] = UInt16(e)
                        histogram[e] += 1
                    }
                }
            }
        }
        let n = (w - 2) * (h - 2)
        func percentile(_ q: Double) -> Int {
            let target = Int(Double(n) * q)
            var sum = 0
            for (v, c) in histogram.enumerated() {
                sum += c
                if sum > target { return v }
            }
            return 510
        }
        let median = percentile(0.5), p999 = percentile(0.999)
        let threshold = max(Int(Double(p999) * shareOfSharpest), noiseFactor * median + noiseFloor, minimumStrength)
        let edgeSeconds = since(t0)
        let t1 = DispatchTime.now().uptimeNanoseconds
        Buffers.sized(&work.rgba, w * h * 4)
        work.rgba.withUnsafeMutableBytes { _ = memset($0.baseAddress!, 0, $0.count) }
        var marked = 0
        work.strength.withUnsafeBufferPointer { s in
            work.rgba.withUnsafeMutableBufferPointer { o in
                for i in 0..<(w * h) where Int(s[i]) >= threshold {
                    marked += 1
                    o[i * 4] = 255; o[i * 4 + 1] = 0; o[i * 4 + 2] = 0; o[i * 4 + 3] = 255
                }
                if rim {
                    // Dark rim (premultiplied black, 70%) on the unmarked neighbours of each mark.
                    for y in 1..<(h - 1) {
                        for x in 1..<(w - 1) {
                            let i = y * w + x
                            guard o[i * 4 + 3] == 255, o[i * 4] == 255 else { continue }
                            for j in [i - 1, i + 1, i - w, i + w] where o[j * 4 + 3] == 0 {
                                o[j * 4 + 3] = 180
                            }
                        }
                    }
                }
            }
        }
        // The image keeps its own copy: the screen shows it while the next frame is worked out.
        guard let provider = CGDataProvider(data: Data(work.rgba) as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        return Result(image: image, marked: marked, threshold: threshold, median: median, p999: p999, pixels: w * h,
                      edgeSeconds: edgeSeconds, imageSeconds: since(t1))
    }

    /// The camera phone's peaking for one frame (frameQueue): grey picture from the luma plane, then the marks.
    static func marks(from pixelBuffer: CVPixelBuffer, crop: CGRect?, rim: Bool, buffers: Buffers? = nil) -> Result? {
        // The camera's live frames are YUV (luma plane first); anything else is not peaked (logged by the caller).
        let format = CVPixelBufferGetPixelFormatType(pixelBuffer)
        guard format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              CVPixelBufferGetPlaneCount(pixelBuffer) >= 2 else { return nil }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else { return nil }
        let t0 = DispatchTime.now().uptimeNanoseconds
        guard let g = grey(y: base, width: CVPixelBufferGetWidthOfPlane(pixelBuffer, 0),
                           height: CVPixelBufferGetHeightOfPlane(pixelBuffer, 0),
                           rowBytes: CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0), crop: crop,
                           buffers: buffers) else { return nil }
        let greySeconds = since(t0)
        guard var result = marks(g, rim: rim, buffers: buffers) else { return nil }
        result.greySeconds = greySeconds
        return result
    }
}

/// Peaking time per frame for the log, once every 10 s (any one queue).
struct PeakingTally {
    var total = 0.0, count = 0, markedShare = 0.0, lastThreshold = 0, lastPixels = 0
    var grey = 0.0, edges = 0.0, image = 0.0
    /// Frames that could not be peaked (not YUV, too small a crop).
    var failed = 0
    var since = Date()

    mutating func add(seconds: Double, result: FocusPeaking.Result) {
        total += seconds; count += 1
        markedShare += Double(result.marked) / Double(max(result.pixels, 1))
        lastThreshold = result.threshold
        lastPixels = result.pixels
        grey += result.greySeconds; edges += result.edgeSeconds; image += result.imageSeconds
    }

    /// Most of a processor core peaking may use before the self-check calls it a problem: 12 %. Per second,
    /// not per frame: the camera phone peaks 15 frames a second, the remote about 7.5 (device test 2026-12-12:
    /// camera phone 11.8 ms × 15 = 18 % is a problem; the remote's 10.3 ms × 7.5 = 8 % is not).
    static let budgetShare = 0.12

    /// The self-check's finding for the last 10 s, set by lineIfDue (nil = fine). Logged by the caller as
    /// "log self-check: …" at error level (worker-logging, 2026-12-12: every feature leaves a self-check).
    private(set) var problem: String?

    /// The log line when 10 s have passed (and resets), else nil. Sets `problem` for the same 10 s.
    mutating func lineIfDue(_ who: String, now: Date = Date()) -> String? {
        guard now.timeIntervalSince(since) >= 10 else { return nil }
        let found = Self.problem(who: who, count: count, failed: failed, total: total,
                                 seconds: now.timeIntervalSince(since))
        defer { self = PeakingTally(since: now); problem = found }
        guard count > 0 || failed > 0 else { return nil }
        let n = Double(max(count, 1))
        return String(format: "peaking (%@): %d frames in %.0f s, %.2f ms per frame (grey %.2f + edges %.2f + image %.2f), %.2f Mpx per frame, %.1f%% of pixels marked on average, last threshold %d%@",
                      who, count, now.timeIntervalSince(since), total / n * 1000,
                      grey / n * 1000, edges / n * 1000, image / n * 1000,
                      Double(lastPixels) / 1_000_000, markedShare / Double(max(count, 1)) * 100, lastThreshold,
                      failed > 0 ? ", \(failed) frames NOT PEAKED (unusable frame)" : "")
    }

    /// Peaking is on but nothing could be peaked, or it costs more than its budget.
    static func problem(who: String, count: Int, failed: Int, total: Double, seconds: Double = 10) -> String? {
        if count == 0, failed > 0 {
            return "peaking (\(who)) is on but no frame could be peaked in 10 s (\(failed) unusable)"
        }
        if count > 0, seconds > 0, total / seconds > budgetShare {
            return String(format: "peaking (%@) uses %.0f %% of a processor core (%.1f ms per frame, %.1f frames a second; budget %.0f %%)",
                          who, total / seconds * 100, total / Double(count) * 1000, Double(count) / seconds, budgetShare * 100)
        }
        return nil
    }
}
