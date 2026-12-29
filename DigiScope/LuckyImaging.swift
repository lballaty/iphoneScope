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
//              - combine(): lines the kept frames up to a reference with FrameAlignment (inside the eyepiece
//                circle; phase correlation, then ±2 px with a sub-pixel fit and a correlation gate; a drift
//                line over the frames' times), lets spares stand in for frames that fail, and averages the
//                rest (PhotoStacker.average). Plan B6, reworked 2026-12-27 after the research review.
//              Core Image and Accelerate only, so it runs and is tested on a Mac
//              (Tools/AstroMeasurements/LuckyImagingCheck). Patch-by-patch alignment for the Moon's surface is a later step.
// Last Updated: 2026-12-27 by Claude Opus 5.5 (iphonescope lead-f11abb, B6 rework): FrameAlignment, times, drift line,
//              motion sensor behind a diagnostics switch, one-channel grey readback
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//              Target.recordName ("Whole picture", "Small bright object"); the photo's record no longer names the Moon or a planet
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
        /// Frames lined up only with the motion sensor's prediction of where their picture was (diagnostics switch only).
        var byMotion = 0
        /// The motion sensor model learnt from the frames that lined up, when one could be made.
        var motion: AlignmentFallback.MotionModel?
        /// Frames lined up from the drift line's prediction after the picture search alone failed.
        var byDrift = 0
        /// Frames that matched but lay far off the drift line (wrong matches), left out.
        var offLine = 0
        /// The drift line fitted over the frames' times, when there was one.
        var drift: FrameAlignment.DriftLine?
        /// The eyepiece circle the alignment worked inside (nil: the picture filled the frame).
        var circle: FrameAlignment.Circle?
        /// One record per frame tried (logged and plotted).
        var records: [FrameAlignment.Record] = []
        /// How the fine window was placed (FrameAlignment.Aligner.windowPlacement), for the log.
        var windowPlacement = ""
    }

    /// What is being photographed: sets how many frames are taken and how many kept.
    /// Keep fractions from the Mac check (Tools/AstroMeasurements/LuckyImagingCheck, 2026-12-11): on noisy
    /// planet frames keeping 3-10% beat the sharpest single frame (5% best); quiet Moon frames gain from 10%.
    /// The raw values ("Moon", "Planet") are stored in saved settings and configurations and sent to the remote, so
    /// they stay; people see "Whole picture" and "Small bright object" (E30, operator 2026-12-29: Lucky is used on
    /// landscapes too, and "Saved Lucky Moon" on a non-Moon subject was wrong).
    enum Target: String, Codable, CaseIterable {
        case moon = "Moon"
        case planet = "Planet"

        /// The target in the photo's record, the setup record and assistant answers (English, never translated, as the
        /// rest of the record). Never names a celestial body.
        var recordName: String {
            switch self {
            case .moon: return "Whole picture"
            case .planet: return "Small bright object"
            }
        }

        /// recordName inside a sentence: "whole picture", "small bright object" (assistant answers, the photo's record).
        var spoken: String { recordName.lowercased() }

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
    /// Fine alignment search range (pixels each way, full resolution) for StarStack's picture search. Lucky and Stack
    /// now line up with FrameAlignment (phase correlation, then ±2 px).
    static let fineRange = 4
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
    /// Lines every frame up to a reference (FrameAlignment: inside the eyepiece circle, phase correlation, a ±2 px
    /// fine search and a correlation gate) and averages the ones that pass.
    ///
    /// spares (plan B6, operator 2026-12-27; iPhone 13 outdoors 2026-12-26: "best 2 of 200", 18 of the 20 sharpest
    /// failed to line up because the view moved): `spares` more frames (next sharpest first) may follow the kept ones;
    /// only the first `frames.count - spares` are meant to be combined, and a spare stands in for each kept frame that
    /// does not line up.
    /// times: when each frame was exposed (seconds, same order). With times, the reference is the sharpest frame near
    /// the middle of the run (halving the worst drift to it), and a drift line over the accepted frames rejects wrong
    /// matches and says where to look for the ones that failed (research review recommendations 4 and 5).
    /// attitudes: the phone's attitude per frame (MotionMonitor). Its predictions are always logged beside the measured
    /// shifts; they are used to line frames up only when `useMotionSensor` (diagnostics switch): at 60× the sensor's
    /// noise is tens of pixels and it cannot see the sky drifting (research review §4).
    static func combine(_ frames: [CIImage], measures: [Measure], context: CIContext,
                        spares: Int = 0, attitudes: [[Double]?] = [], times: [Double] = [],
                        useMotionSensor: Bool = false) -> Result? {
        guard !frames.isEmpty, frames.count == measures.count, spares >= 0, spares < frames.count else { return nil }
        let wanted = frames.count - spares
        // Times must all be finite: one NaN made every frame "off the drift line" (independent review L3).
        let timed = times.count == frames.count && times.allSatisfy { $0.isFinite }
        func time(_ i: Int) -> Double { timed ? times[i] : Double(i) }
        // Reference: the sharpest frame in the middle half of the run's time (the sharpest overall without times).
        var candidates = Array(0..<wanted)
        if timed, wanted >= 4 {
            let sorted = candidates.map(time).sorted()
            let lo = sorted[sorted.count / 4], hi = sorted[(3 * sorted.count) / 4]
            let middle = candidates.filter { time($0) >= lo && time($0) <= hi }
            if !middle.isEmpty { candidates = middle }
        }
        let refIndex = candidates.max { measures[$0].quality < measures[$1].quality }!
        let reference = frames[refIndex], extent = reference.extent
        let refMeasure = measures[refIndex]
        if frames.count == 1 {
            return Result(image: reference, reference: 0, used: [0], rejected: [], shifts: [.zero])
        }
        // A planet disc: the fine window goes on it; a filled Moon: on the most detailed part inside the eyepiece circle
        // (FrameAlignment.detailCentre; independent review M1: the circle's centre may be dark), else the frame's middle.
        guard let aligner = FrameAlignment.Aligner(reference: reference, context: context,
                                                   windowCentre: refMeasure.filled ? nil : refMeasure.centre,
                                                   windowSide: windowSide)
        else { return nil }
        let refAttitude = attitudes.indices.contains(refIndex) ? attitudes[refIndex] : nil
        func angle(_ i: Int) -> SIMD2<Double>? {
            AlignmentFallback.smallRotation(from: refAttitude, to: attitudes.indices.contains(i) ? attitudes[i] : nil)
        }

        var shiftOf: [Int: CGPoint] = [refIndex: .zero]
        var record: [Int: FrameAlignment.Record] = [:]
        record[refIndex] = FrameAlignment.Record(frame: refIndex, time: time(refIndex), shift: .zero, ncc: 1, psr: 0, how: "reference")

        /// Accepts or records a failure; true when lined up.
        @discardableResult
        func note(_ i: Int, _ outcome: FrameAlignment.Aligner.Outcome, how: String) -> Bool {
            switch outcome {
            case .lined(let s, let ncc, let psr):
                shiftOf[i] = s
                record[i] = FrameAlignment.Record(frame: i, time: time(i), shift: s, ncc: ncc, psr: psr, how: how,
                                                  coarse: aligner.lastCoarse)
                return true
            case .failed(let why, let ncc, let psr, let edge):
                record[i] = FrameAlignment.Record(frame: i, time: time(i), shift: nil, ncc: ncc, psr: psr, edge: edge, how: why,
                                                  coarse: aligner.lastCoarse)
                return false
            }
        }
        /// The usual way: the object centroids' difference as the start for a planet disc, phase correlation otherwise.
        func lineUp(_ i: Int) -> Bool {
            let hint: CGPoint? = (refMeasure.filled || measures[i].filled) ? nil
                : CGPoint(x: refMeasure.centre.x - measures[i].centre.x, y: refMeasure.centre.y - measures[i].centre.y)
            return note(i, aligner.align(frames[i], hint: hint), how: "picture")
        }

        // 1. The kept frames, by the picture.
        for i in 0..<wanted where i != refIndex { lineUp(i) }

        // 2. The drift line (with times): matches far off it are wrong; failed frames are looked for where it predicts.
        var drift: FrameAlignment.DriftLine?
        var offLine = 0, byDrift = 0
        func fitDrift() -> FrameAlignment.DriftLine? {
            timed ? FrameAlignment.DriftLine.fit(shiftOf.map { (t: time($0.key), shift: $0.value) }) : nil
        }
        drift = fitDrift()
        if let line = drift {
            for (i, s) in shiftOf where i != refIndex && !line.fits(time(i), s) {
                shiftOf[i] = nil
                record[i]?.shift = nil
                record[i]?.how = "off the drift line"
                record[i]?.drift = line.predict(time(i))
                offLine += 1
            }
            drift = fitDrift() ?? line
        }
        func lineUpByDrift(_ i: Int) -> Bool {
            guard let line = drift else { return false }
            let p = line.predict(time(i))
            let outcome = aligner.refine(frames[i], from: p)
            if case .lined(let s, _, _) = outcome, !line.fits(time(i), s) { return false }
            guard note(i, outcome, how: "drift") else { return false }
            byDrift += 1
            return true
        }
        for i in 0..<wanted where i != refIndex && shiftOf[i] == nil { _ = lineUpByDrift(i) }

        // 3. The motion sensor: its prediction is logged for every frame; used only behind the diagnostics switch.
        func samples() -> [(angle: SIMD2<Double>, shift: CGPoint)] {
            shiftOf.compactMap { i, s in i == refIndex ? nil : angle(i).map { (angle: $0, shift: s) } }
        }
        var model = AlignmentFallback.MotionModel.fit(samples())
        var byMotion = 0
        func lineUpByMotion(_ i: Int) -> Bool {
            guard useMotionSensor, let m = model, let a = angle(i) else { return false }
            let outcome = aligner.refine(frames[i], from: m.predict(a))
            if case .lined(let s, _, _) = outcome, let line = drift, !line.fits(time(i), s) { return false }
            guard note(i, outcome, how: "sensor") else { return false }
            byMotion += 1
            model = AlignmentFallback.MotionModel.fit(samples()) ?? model
            return true
        }
        if useMotionSensor {
            func turnSize(_ i: Int) -> Double { angle(i).map { $0.x * $0.x + $0.y * $0.y } ?? .infinity }
            for i in (0..<wanted).filter({ $0 != refIndex && shiftOf[$0] == nil }).sorted(by: { turnSize($0) < turnSize($1) }) {
                _ = lineUpByMotion(i)
            }
        }

        // 4. Spares, next sharpest first, for the kept frames still missing.
        var fromSpares = 0
        let missing = wanted - shiftOf.count
        if missing > 0, spares > 0 {
            let filled = AlignmentFallback.fill(order: Array(wanted..<frames.count), target: missing) { i in
                if lineUp(i), drift.map({ $0.fits(time(i), shiftOf[i]!) }) ?? true { return true }
                if shiftOf[i] != nil { shiftOf[i] = nil; record[i]?.shift = nil; record[i]?.how = "off the drift line"; offLine += 1 }
                return lineUpByDrift(i) || lineUpByMotion(i)
            }
            fromSpares = filled.kept.count
        }

        // Predictions beside each record, for the log and the scope session.
        for (i, r) in record {
            var r = r
            if r.drift == nil { r.drift = drift?.predict(time(i)) }
            if let m = model, let a = angle(i) { r.gyro = m.predict(a) }
            record[i] = r
        }
        let rejected = (0..<wanted).filter { shiftOf[$0] == nil }
        let used = [refIndex] + shiftOf.keys.filter { $0 != refIndex }.sorted()
        let shifts = used.map { shiftOf[$0]! }
        let aligned = used.map { i in
            i == refIndex ? reference
                : frames[i].transformed(by: CGAffineTransform(translationX: shiftOf[i]!.x, y: shiftOf[i]!.y))
                    .clampedToExtent().cropped(to: extent)
        }
        guard let mean = PhotoStacker.average(aligned, extent: extent) else { return nil }
        return Result(image: mean, reference: refIndex, used: used, rejected: rejected, shifts: shifts,
                      fromSpares: fromSpares, byMotion: byMotion, motion: model, byDrift: byDrift, offLine: offLine,
                      drift: drift, circle: aligner.circle, records: record.values.sorted { $0.time < $1.time },
                      windowPlacement: aligner.windowPlacement)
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

        /// "justScope Lucky (whole picture): best 20 of 200 frames, 1/250 s, ISO 640, zoom 2.0x, focus 0.812, configuration Moon"
        var text: String {
            var parts = [String(format: "best %d of %d frames", kept, scored)]
            if exposureSeconds > 0 { parts.append(String(format: "1/%.0f s", 1 / exposureSeconds)) }
            parts.append(String(format: "ISO %.0f", iso))
            parts.append(String(format: "zoom %.1fx", zoom))
            parts.append(lensPosition.map { String(format: "focus %.3f", $0) } ?? "focus auto")
            if let configuration { parts.append("configuration \(configuration)") }
            return "justScope Lucky (\(target.spoken)): " + parts.joined(separator: ", ")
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
    /// The luminance is made on the GPU and read back as one float channel (a quarter of the old RGBA float readback,
    /// and no per-pixel loop on the CPU): plan B6 rework, research review recommendation 7.
    static func grey(_ image: CIImage, rect: CGRect, scale: CGFloat, width: Int, height: Int, context: CIContext) -> [Float] {
        let placed = image.clampedToExtent().cropped(to: rect)
            .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
                "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            ])
        var out = [Float](repeating: 0, count: width * height)
        context.render(placed, toBitmap: &out, rowBytes: width * 4,
                       bounds: CGRect(x: 0, y: 0, width: width, height: height), format: .Rf, colorSpace: nil)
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
