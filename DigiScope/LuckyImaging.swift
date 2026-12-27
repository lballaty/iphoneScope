//
// File: DigiScope/LuckyImaging.swift
// Description: Lucky imaging for the Moon and planets: many short frames through moving air, keep the
//              sharpest few percent, line them up, average them into one photo.
//              - measure(): finds the bright object (planet disc or Moon) in a frame and scores how sharp
//                it is. The score is the object's gradient energy divided by its signal energy, so it does
//                not change when the air makes the object brighter or dimmer (scintillation), and a 3x3
//                smoothing first keeps sensor noise from counting as detail. It rewards a crisp planet
//                limb and bands, and crisp craters along the Moon's terminator.
//              - Selector: keeps only the best N frames while frames stream in, so a run of hundreds of
//                frames never holds more than N in memory.
//              - combine(): aligns the kept frames to the sharpest (translation: object centroid or a
//                coarse search on a small copy, then a +/-4 px full-resolution search with sub-pixel
//                refinement on normalised windows) and averages them (PhotoStacker.average).
//              Core Image only, so it runs and is tested on a Mac (Tools/AstroMeasurements/LuckyImagingCheck).
//              Patch-by-patch alignment for the Moon's surface is a later step.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
//

import CoreImage
import ImageIO

enum LuckyImaging {
    /// One frame's measurement.
    struct Measure: Equatable {
        /// Where the object is, full-resolution image coordinates (origin bottom-left, as Core Image).
        var centre: CGPoint
        /// Higher = sharper. Comparable only between frames of the same run.
        var quality: Float
        /// Rough size of the bright object (pixels, full resolution).
        var objectSide: CGFloat
        /// Object brightness above the background (0...1).
        var contrast: Float
        /// The object fills most of the frame (a Moon close-up): aligned by searching, not by centroid.
        var filled: Bool
    }

    /// Why a frame could not be measured (logged).
    enum MeasureFailure: String, Error {
        case tooDark = "no bright object (frame too dark or empty)"
        case unreadable = "frame could not be read"
    }

    struct Result {
        /// The averaged image (upright, origin 0,0, same size as the frames).
        let image: CIImage
        /// Index (into the frames given) of the reference (sharpest) frame.
        let reference: Int
        /// Indices of the frames averaged, reference first.
        let used: [Int]
        /// Indices left out because they could not be aligned or moved too far.
        let rejected: [Int]
        /// Translation applied to each used frame (pixels), same order as `used`.
        let shifts: [CGPoint]
        /// Spare frames (indices at or past the kept count) that stood in for kept ones that did not line up.
        var fromSpares = 0
        /// Frames lined up only with the motion sensor's prediction of where their picture was (plan B6).
        var byMotion = 0
        /// The motion sensor model learnt from the frames that lined up, when one could be made.
        var motion: AlignmentFallback.MotionModel?
    }

    /// What is being photographed: sets how many frames are taken and how many kept.
    /// Keep fractions from the Mac check (Tools/AstroMeasurements/LuckyImagingCheck, 2026-12-11): on noisy
    /// planet frames keeping 3-10% beat the sharpest single frame (5% best); quiet Moon frames gain from 10%.
    enum Target: String, Codable, CaseIterable {
        case moon = "Moon"
        case planet = "Planet"

        var keepFraction: Double {
            switch self {
            case .moon: return 0.10
            case .planet: return 0.05
            }
        }

        /// Frames taken in one run (at ~30 a second from the live stream).
        var frameCount: Int {
            switch self {
            case .moon: return 200
            case .planet: return 400
            }
        }
    }

    /// Long side of the small copy used to find the object.
    static let findLongSide: CGFloat = 384
    /// Side of the full-resolution window used for the score and the fine alignment.
    static let windowSide = 256
    /// Fine alignment search range (pixels each way, full resolution).
    static let fineRange = 4
    /// Frames whose fine alignment does not settle inside the search range are left out.
    static let maxFineResidual: CGFloat = 3.5
    /// Search range (pixels each way) around the motion sensor's prediction of where a frame's picture is (plan B6):
    /// wider than the usual fine search, because the prediction is less exact than a picture search.
    static let motionRange = 12
    /// An object brighter than the background by less than this is "nothing there".
    static let minContrast: Float = 0.03

    // MARK: - Measure

    static func measure(_ image: CIImage, context: CIContext) -> Outcome<Measure> {
        let e = image.extent
        guard e.width >= 16, e.height >= 16, e.width.isFinite, e.height.isFinite else { return .failure(.unreadable) }
        let scale = min(1, findLongSide / max(e.width, e.height))
        let sw = max(1, Int((e.width * scale).rounded(.down))), sh = max(1, Int((e.height * scale).rounded(.down)))
        let small = grey(image, rect: e, scale: scale, width: sw, height: sh, context: context)
        let smooth = boxSmooth(small, width: sw, height: sh)
        let background = percentile(smooth, 0.2)
        let peak = smooth.max() ?? 0
        let contrast = peak - background
        guard contrast >= minContrast else { return .failure(.tooDark) }
        let threshold = background + 0.3 * contrast

        var sum: Double = 0, sx: Double = 0, sy: Double = 0, count = 0
        var minX = sw, maxX = 0, minY = sh, maxY = 0
        for y in 0..<sh {
            for x in 0..<sw {
                let v = smooth[y * sw + x]
                guard v > threshold else { continue }
                let w = Double(v - background)
                sum += w; sx += w * Double(x); sy += w * Double(y); count += 1
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard sum > 0 else { return .failure(.tooDark) }
        let boxW = CGFloat(maxX - minX + 1), boxH = CGFloat(maxY - minY + 1)
        let filled = Double(count) > 0.5 * Double(sw * sh)
            || (boxW > 0.8 * CGFloat(sw) && boxH > 0.8 * CGFloat(sh))
        // Small-image pixel (x, y) from the top row -> full-resolution point (Core Image: y up).
        let cxSmall = CGFloat(sx / sum) + 0.5, cySmall = CGFloat(sy / sum) + 0.5
        let centroid = CGPoint(x: e.minX + cxSmall / scale, y: e.maxY - cySmall / scale)
        let centre = filled ? CGPoint(x: e.midX, y: e.midY) : centroid

        let window = windowRect(around: centre, in: e)
        let full = grey(image, rect: window, scale: 1, width: Int(window.width), height: Int(window.height), context: context)
        let quality = sharpness(full, width: Int(window.width), height: Int(window.height), background: background)
        return .success(Measure(centre: centre, quality: quality,
                                objectSide: max(boxW, boxH) / scale, contrast: contrast, filled: filled))
    }

    /// A measurement, or why there is none (logged).
    enum Outcome<T> {
        case success(T)
        case failure(MeasureFailure)
        var value: T? { if case .success(let v) = self { return v }; return nil }
        var failure: MeasureFailure? { if case .failure(let f) = self { return f }; return nil }
    }

    /// Gradient energy over signal energy, after a 3x3 smoothing (noise is not detail).
    static func sharpness(_ g: [Float], width w: Int, height h: Int, background: Float) -> Float {
        guard w >= 4, h >= 4 else { return 0 }
        let s = boxSmooth(g, width: w, height: h)
        var gradient: Double = 0, signal: Double = 0
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                let gx = Double(s[i + 1] - s[i - 1]), gy = Double(s[i + w] - s[i - w])
                gradient += gx * gx + gy * gy
                let v = Double(max(0, s[i] - background))
                signal += v * v
            }
        }
        guard signal > 0 else { return 0 }
        return Float(gradient / signal * 1000)
    }

    // MARK: - Keeping the best while frames stream in

    /// Holds the best `capacity` items by quality. Not thread-safe: use from one queue.
    struct Selector<Item> {
        let capacity: Int
        private(set) var items: [(quality: Float, item: Item)] = []
        private(set) var offered = 0

        init(capacity: Int) { self.capacity = max(1, capacity) }

        /// True if the quality would be kept (call before making a costly copy of the frame).
        func wouldKeep(_ quality: Float) -> Bool {
            items.count < capacity || quality > (items.last?.quality ?? -.infinity)
        }

        /// Offers an item; returns the item pushed out, if any (so the caller can free it).
        @discardableResult
        mutating func offer(_ item: Item, quality: Float) -> Item? {
            offered += 1
            guard wouldKeep(quality) else { return item }
            let at = items.firstIndex { quality > $0.quality } ?? items.count
            items.insert((quality, item), at: at)
            if items.count > capacity { return items.removeLast().item }
            return nil
        }

        /// Best first.
        var best: [Item] { items.map(\.item) }
        var qualities: [Float] { items.map(\.quality) }
    }

    /// How many frames to keep of `total`: `fraction`, at least `minimum`, never more than total.
    static func keepCount(of total: Int, fraction: Double, minimum: Int = 3) -> Int {
        guard total > 0 else { return 0 }
        return min(total, max(minimum, Int((Double(total) * fraction).rounded())))
    }

    // MARK: - Combine

    /// frames: upright images of equal size (origin 0,0); measures: one per frame (same order).
    /// Aligns every frame to the sharpest and averages them.
    ///
    /// Spares (plan B6, operator 2026-12-27; iPhone 13 outdoors 2026-12-26: "best 2 of 200", 18 of the 20 sharpest
    /// failed to line up because the view moved): `spares` more frames (next sharpest first) may follow the kept
    /// ones in `frames`; only the first `frames.count - spares` are meant to be combined, and a spare is tried for
    /// each kept frame that does not line up. attitudes: the phone's attitude when each frame arrived (MotionMonitor
    /// matrices, same order, nil where unknown). When given, the turns of the frames that lined up teach how the
    /// picture moves with the phone, and a frame that failed is tried again where that predicts its picture to be.
    static func combine(_ frames: [CIImage], measures: [Measure], context: CIContext,
                        spares: Int = 0, attitudes: [[Double]?] = []) -> Result? {
        guard !frames.isEmpty, frames.count == measures.count, spares >= 0, spares < frames.count else { return nil }
        let wanted = frames.count - spares
        let refIndex = (0..<wanted).max { measures[$0].quality < measures[$1].quality }!
        let reference = frames[refIndex], extent = reference.extent
        let refMeasure = measures[refIndex]
        let window = windowRect(around: refMeasure.centre, in: extent, margin: CGFloat(fineRange + 1))
        let refWindow = normalised(grey(reference, rect: window, scale: 1, width: Int(window.width),
                                        height: Int(window.height), context: context))
        // Small copy of the reference for the coarse search (filled frames only).
        let coarseScale = min(1, findLongSide / max(extent.width, extent.height))
        let cw = Int(extent.width * coarseScale), ch = Int(extent.height * coarseScale)
        let refSmall = refMeasure.filled
            ? normalised(grey(reference, rect: extent, scale: coarseScale, width: cw, height: ch, context: context)) : []
        let refAttitude = attitudes.indices.contains(refIndex) ? attitudes[refIndex] : nil

        /// The fine search from a coarse shift: the frame's window where the reference window's content should be.
        /// range: pixels searched each way (wider around the motion sensor's prediction).
        func fine(_ frame: CIImage, from coarse: CGPoint, range: Int = fineRange) -> CGPoint? {
            let coarse = CGPoint(x: coarse.x.rounded(), y: coarse.y.rounded())
            let source = window.offsetBy(dx: -coarse.x, dy: -coarse.y)
            let frameWindow = normalised(grey(frame, rect: source, scale: 1, width: Int(window.width),
                                              height: Int(window.height), context: context))
            let limit = range == fineRange ? maxFineResidual : CGFloat(range) - 0.5
            guard let d = bestOffset(frame: frameWindow, reference: refWindow, width: Int(window.width),
                                     height: Int(window.height), inset: range, range: range),
                  abs(d.x) <= limit, abs(d.y) <= limit
            else { return nil }
            let shift = CGPoint(x: coarse.x - d.x, y: coarse.y + d.y)
            guard abs(shift.x) < extent.width / 2, abs(shift.y) < extent.height / 2 else { return nil }
            return shift
        }

        /// The usual way: object centroids, or a search on small copies when the object fills the frame.
        func lineUp(_ i: Int) -> CGPoint? {
            let frame = frames[i]
            guard frame.extent.size == extent.size else { return nil }
            var coarse: CGPoint
            if refMeasure.filled || measures[i].filled {
                let small = normalised(grey(frame, rect: extent, scale: coarseScale, width: cw, height: ch, context: context))
                let refS = refSmall.isEmpty
                    ? normalised(grey(reference, rect: extent, scale: coarseScale, width: cw, height: ch, context: context)) : refSmall
                guard let d = coarseOffset(frame: small, reference: refS, width: cw, height: ch, range: max(8, min(cw, ch) / 6))
                else { return nil }
                // frame(x + d) matches reference(x) in top-row pixel steps -> translation onto reference.
                coarse = CGPoint(x: -d.x / coarseScale, y: d.y / coarseScale)
            } else {
                coarse = CGPoint(x: refMeasure.centre.x - measures[i].centre.x, y: refMeasure.centre.y - measures[i].centre.y)
            }
            return fine(frame, from: coarse)
        }

        func angle(_ i: Int) -> SIMD2<Double>? {
            AlignmentFallback.smallRotation(from: refAttitude, to: attitudes.indices.contains(i) ? attitudes[i] : nil)
        }

        var shiftOf: [Int: CGPoint] = [refIndex: .zero]
        var failed: [Int] = []
        // 1. The kept frames, the usual way.
        for i in 0..<wanted where i != refIndex {
            if let s = lineUp(i) { shiftOf[i] = s } else { failed.append(i) }
        }
        // 2. The motion sensor's model from the frames that lined up, and the failed kept frames tried again with it,
        //    the smallest turns first: each frame lined up this way joins the model, so larger turns are predicted better
        //    (a model learnt from small jitter alone missed 0.14 rad turns by ~8 px in the Android check).
        func samples() -> [(angle: SIMD2<Double>, shift: CGPoint)] {
            shiftOf.compactMap { i, s in i == refIndex ? nil : angle(i).map { (angle: $0, shift: s) } }
        }
        var model = AlignmentFallback.MotionModel.fit(samples())
        var byMotion = 0
        func lineUpByMotion(_ i: Int) -> Bool {
            guard let m = model, frames[i].extent.size == extent.size, let a = angle(i),
                  let s = fine(frames[i], from: m.predict(a), range: motionRange) else { return false }
            shiftOf[i] = s
            byMotion += 1
            model = AlignmentFallback.MotionModel.fit(samples()) ?? model
            return true
        }
        func turnSize(_ i: Int) -> Double { angle(i).map { $0.x * $0.x + $0.y * $0.y } ?? .infinity }
        var rejected: [Int] = []
        for i in failed.sorted(by: { turnSize($0) < turnSize($1) }) where !lineUpByMotion(i) {
            rejected.append(i)
        }
        // 3. Spares, next sharpest first, for the kept frames still missing.
        var fromSpares = 0
        let missing = wanted - shiftOf.count
        if missing > 0, spares > 0 {
            let filled = AlignmentFallback.fill(order: Array(wanted..<frames.count), target: missing) { i in
                if let s = lineUp(i) { shiftOf[i] = s; return true }
                return lineUpByMotion(i)
            }
            fromSpares = filled.kept.count
        }

        let used = [refIndex] + shiftOf.keys.filter { $0 != refIndex }.sorted()
        let shifts = used.map { shiftOf[$0]! }
        let aligned = used.map { i in
            i == refIndex ? reference
                : frames[i].transformed(by: CGAffineTransform(translationX: shiftOf[i]!.x, y: shiftOf[i]!.y))
                    .clampedToExtent().cropped(to: extent)
        }
        guard let mean = PhotoStacker.average(aligned, extent: extent) else { return nil }
        return Result(image: mean, reference: refIndex, used: used, rejected: rejected, shifts: shifts,
                      fromSpares: fromSpares, byMotion: byMotion, motion: model)
    }

    /// Measures every frame, keeps the best `fraction`, combines them. Frames that cannot be measured
    /// are left out (returned in `unmeasured`). For the Mac tool and for photo-based runs.
    static func process(_ frames: [CIImage], fraction: Double, context: CIContext)
        -> (result: Result?, measures: [Measure?], kept: [Int], unmeasured: [Int]) {
        let measures = frames.map { measure($0, context: context).value }
        let measured = measures.indices.filter { measures[$0] != nil }
        let unmeasured = measures.indices.filter { measures[$0] == nil }
        let keep = keepCount(of: measured.count, fraction: fraction)
        let kept = Array(measured.sorted { measures[$0]!.quality > measures[$1]!.quality }.prefix(keep))
        guard !kept.isEmpty,
              let r = combine(kept.map { frames[$0] }, measures: kept.map { measures[$0]! }, context: context)
        else { return (nil, measures, kept, unmeasured) }
        // Map indices back to the caller's frame numbers.
        let result = Result(image: r.image, reference: kept[r.reference], used: r.used.map { kept[$0] },
                            rejected: r.rejected.map { kept[$0] }, shifts: r.shifts)
        return (result, measures, kept, unmeasured)
    }

    // MARK: - Checking and saving the result

    /// Shutters longer than this blur every frame the same way, so there is little luck to pick from.
    static let longestUsefulShutter = 1.0 / 60

    /// Mean brightness of the stack and of the frames it used (each moved onto the reference), over the
    /// reference window. Equal within a few percent unless the averaging went wrong (self-check).
    static func brightnessCheck(_ result: Result, frames: [CIImage], context: CIContext) -> (stack: Double, frames: Double)? {
        guard result.used.count == result.shifts.count, !result.used.isEmpty else { return nil }
        let e = result.image.extent
        let window = windowRect(around: CGPoint(x: e.midX, y: e.midY), in: e)
        func mean(_ img: CIImage) -> Double {
            let g = grey(img, rect: window, scale: 1, width: Int(window.width), height: Int(window.height), context: context)
            return g.isEmpty ? 0 : Double(g.reduce(0, +)) / Double(g.count)
        }
        var total = 0.0
        for (k, i) in result.used.enumerated() where i < frames.count {
            total += mean(frames[i].transformed(by: CGAffineTransform(translationX: result.shifts[k].x, y: result.shifts[k].y))
                .clampedToExtent().cropped(to: e))
        }
        return (mean(result.image), total / Double(result.used.count))
    }

    /// How a lucky photo was made, written into the photo.
    struct Record {
        var target: Target
        var kept: Int
        var scored: Int
        var exposureSeconds: Double
        var iso: Float
        var zoom: Double
        /// Locked lens position; nil = autofocus.
        var lensPosition: Float?
        /// The configuration (Setups) in use, if any.
        var configuration: String?
        var taken: Date

        /// "justScope Lucky Moon: best 20 of 200 frames, 1/250 s, ISO 640, zoom 2.0x, focus 0.812, configuration Moon"
        var text: String {
            var parts = [String(format: "best %d of %d frames", kept, scored)]
            if exposureSeconds > 0 { parts.append(String(format: "1/%.0f s", 1 / exposureSeconds)) }
            parts.append(String(format: "ISO %.0f", iso))
            parts.append(String(format: "zoom %.1fx", zoom))
            parts.append(lensPosition.map { String(format: "focus %.3f", $0) } ?? "focus auto")
            if let configuration { parts.append("configuration \(configuration)") }
            return "justScope Lucky \(target.rawValue): " + parts.joined(separator: ", ")
        }
    }

    /// HEIC (as the app's other photos, see CameraModel.photoSettings) with the record in the description
    /// and user comment, and the shutter, ISO and time in EXIF. nil if encoding fails.
    static func encodeHEIC(_ image: CIImage, record: Record, context: CIContext) -> Data? {
        let extent = image.extent
        guard let colourSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB),
              let cg = context.createCGImage(image, from: extent, format: .RGBA8, colorSpace: colourSpace)
        else { return nil }
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy:MM:dd HH:mm:ss"
        let when = stamp.string(from: record.taken)
        var exif: [CFString: Any] = [
            kCGImagePropertyExifDateTimeOriginal: when,
            kCGImagePropertyExifDateTimeDigitized: when,
            kCGImagePropertyExifISOSpeedRatings: [Int(record.iso.rounded())],
            kCGImagePropertyExifUserComment: record.text,
        ]
        if record.exposureSeconds > 0 { exif[kCGImagePropertyExifExposureTime] = record.exposureSeconds }
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: 1,
            kCGImageDestinationLossyCompressionQuality: 0.9,
            kCGImagePropertyExifDictionary: exif,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFImageDescription: record.text,
                kCGImagePropertyTIFFSoftware: "justScope",
                kCGImagePropertyTIFFMake: "Apple",
                kCGImagePropertyTIFFOrientation: 1,
            ] as [CFString: Any],
        ]
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, "public.heic" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, cg, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    // MARK: - Pixels

    /// Full-resolution window of `windowSide` (smaller if the frame is) around a point, inside the frame
    /// by `margin` where possible, on whole pixels.
    static func windowRect(around p: CGPoint, in e: CGRect, margin: CGFloat = 0) -> CGRect {
        let side = CGFloat(min(windowSide, Int(e.width), Int(e.height)))
        let lo = CGPoint(x: e.minX + margin, y: e.minY + margin)
        let hi = CGPoint(x: e.maxX - margin - side, y: e.maxY - margin - side)
        let x = max(min(lo.x, hi.x), min(max(lo.x, hi.x), (p.x - side / 2).rounded()))
        let y = max(min(lo.y, hi.y), min(max(lo.y, hi.y), (p.y - side / 2).rounded()))
        return CGRect(x: x, y: y, width: side, height: side)
    }

    /// Luminance of `rect` scaled by `scale` into a width x height buffer, top row first.
    static func grey(_ image: CIImage, rect: CGRect, scale: CGFloat, width: Int, height: Int, context: CIContext) -> [Float] {
        let placed = image.clampedToExtent().cropped(to: rect)
            .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        var rgba = [Float](repeating: 0, count: width * height * 4)
        context.render(placed, toBitmap: &rgba, rowBytes: width * 16,
                       bounds: CGRect(x: 0, y: 0, width: width, height: height), format: .RGBAf, colorSpace: nil)
        var out = [Float](repeating: 0, count: width * height)
        for i in 0..<(width * height) {
            out[i] = 0.299 * rgba[i * 4] + 0.587 * rgba[i * 4 + 1] + 0.114 * rgba[i * 4 + 2]
        }
        return out
    }

    static func boxSmooth(_ g: [Float], width w: Int, height h: Int) -> [Float] {
        guard w >= 3, h >= 3 else { return g }
        var t = g, o = g
        for y in 0..<h { for x in 1..<(w - 1) { t[y * w + x] = (g[y * w + x - 1] + g[y * w + x] + g[y * w + x + 1]) / 3 } }
        for y in 1..<(h - 1) { for x in 0..<w { o[y * w + x] = (t[(y - 1) * w + x] + t[y * w + x] + t[(y + 1) * w + x]) / 3 } }
        return o
    }

    static func percentile(_ v: [Float], _ p: Double) -> Float {
        guard !v.isEmpty else { return 0 }
        // A sample is enough for the background level.
        let stride = max(1, v.count / 4096)
        var sample: [Float] = []
        sample.reserveCapacity(v.count / stride + 1)
        var i = 0
        while i < v.count { sample.append(v[i]); i += stride }
        sample.sort()
        return sample[min(sample.count - 1, Int(Double(sample.count - 1) * p))]
    }

    /// Zero mean, unit spread, so brightness changes between frames do not affect the match.
    static func normalised(_ g: [Float]) -> [Float] {
        guard !g.isEmpty else { return g }
        let mean = g.reduce(0, +) / Float(g.count)
        var v: Float = 0
        for x in g { v += (x - mean) * (x - mean) }
        let sd = max(1e-6, (v / Float(g.count)).squareRoot())
        return g.map { ($0 - mean) / sd }
    }

    /// Large offsets on the small copies in two steps: +/-range on a quarter-size copy, then +/-2 around
    /// that at the small copy's own size (the one-step search took 0.4 s a frame on a Mac for a Moon close-up).
    static func coarseOffset(frame: [Float], reference: [Float], width w: Int, height h: Int, range: Int) -> CGPoint? {
        let qw = w / 4, qh = h / 4
        let qr = max(2, range / 4)
        guard qw > 2 * qr + 8, qh > 2 * qr + 8 else {
            return bestOffset(frame: frame, reference: reference, width: w, height: h, inset: range, range: range)
        }
        func quarter(_ g: [Float]) -> [Float] {
            var o = [Float](repeating: 0, count: qw * qh)
            for y in 0..<qh { for x in 0..<qw {
                var s: Float = 0
                for j in 0..<4 { for i in 0..<4 { s += g[(y * 4 + j) * w + x * 4 + i] } }
                o[y * qw + x] = s / 16
            } }
            return o
        }
        guard let rough = bestOffset(frame: quarter(frame), reference: quarter(reference), width: qw, height: qh,
                                     inset: qr, range: qr) else { return nil }
        let cx = Int((rough.x * 4).rounded()), cy = Int((rough.y * 4).rounded())
        return bestOffset(frame: frame, reference: reference, width: w, height: h,
                          inset: max(abs(cx), abs(cy)) + 2, range: 2, centre: (cx, cy))
    }

    /// Offset d (top-row pixel steps; sub-pixel) such that frame(x + d) best matches reference(x), over the
    /// buffer minus `inset` on every side, searching centre +/-range. nil when the best match is on the edge of
    /// the range.
    static func bestOffset(frame: [Float], reference: [Float], width w: Int, height h: Int, inset: Int, range: Int,
                           centre: (x: Int, y: Int) = (0, 0)) -> CGPoint? {
        guard w > 2 * inset + 4, h > 2 * inset + 4 else { return nil }
        let side = 2 * range + 1
        var cost = [Double](repeating: .infinity, count: side * side)
        frame.withUnsafeBufferPointer { f in
            reference.withUnsafeBufferPointer { r in
                for oy in -range...range {
                    for ox in -range...range {
                        let dx = centre.x + ox, dy = centre.y + oy
                        var s: Double = 0
                        for y in inset..<(h - inset) {
                            let fy = y + dy
                            guard fy >= 0, fy < h else { continue }
                            let fr = fy * w, rr = y * w
                            for x in inset..<(w - inset) {
                                let fx = x + dx
                                guard fx >= 0, fx < w else { continue }
                                let d = Double(f[fr + fx] - r[rr + x])
                                s += d * d
                            }
                        }
                        cost[(oy + range) * side + (ox + range)] = s
                    }
                }
            }
        }
        guard let best = cost.indices.min(by: { cost[$0] < cost[$1] }) else { return nil }
        let bx = best % side, by = best / side
        guard bx > 0, by > 0, bx < side - 1, by < side - 1 else { return nil }
        func vertex(_ a: Double, _ b: Double, _ c: Double) -> Double {
            let den = a - 2 * b + c
            return den > 0 ? 0.5 * (a - c) / den : 0
        }
        let i = by * side + bx
        let fx = vertex(cost[i - 1], cost[i], cost[i + 1])
        let fy = vertex(cost[i - side], cost[i], cost[i + side])
        return CGPoint(x: CGFloat(centre.x + bx - range) + CGFloat(fx), y: CGFloat(centre.y + by - range) + CGFloat(fy))
    }
}
