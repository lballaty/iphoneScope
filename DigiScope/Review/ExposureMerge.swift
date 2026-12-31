//
// File: DigiScope/Review/ExposureMerge.swift
// Description: Merge exposures (experimental; Design/Development-Plan.md "Merge Exposures"): two to five photos of
//              the same scene taken at different exposures become one photo with the highlight and shadow detail
//              of all of them. Steps, each logged with its numbers and time:
//              1. Same shape: every photo is scaled to the smallest one (shapes that differ by more than 1 % are
//                 refused).
//              2. Reference: the photo of middle brightness (its framing, metadata and the "before" picture).
//              3. Alignment on a 2048 px grey copy, each photo's brightness equalised (histogram) so different
//                 exposures look alike: a whole-frame phase correlation (TileCorrelator, ImageMotionMeter.swift)
//                 finds a coarse shift, then up to 140 tiles with real detail are correlated and a shift + rotation +
//                 scale is fitted to them (all tile pairs tried, then least squares weighted by each tile's match).
//                 Refused when fewer than 8 tiles (or under 20 % of the clearly matched ones) agree, or when the
//                 framing changed too much.
//              4. Crop to the area every aligned photo covers; refused below 60 % of the frame.
//              5. Motion: where a photo's local pattern disagrees with the reference's (windowed correlation, after
//                 matching its brightness to the reference's), it is left out there, so moving things come from
//                 the reference alone; refused when more than 30 % of a photo moved.
//              6. Blend: ExposureFusion.swift, one photo at a time, at preview size or full resolution.
//              7. Save: the reference's metadata, upright, the new size, a caption and the merge provenance in the
//                 app's XMP namespace (SetupRecord.namespace); SDR, HEIC when the reference is HEIC, else JPEG.
//              Core Image, ImageIO and plain Swift only (no UIKit, no Photos), so it is tested on a Mac:
//              Tools/MergeExposures/MergeExposuresCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures)
// Created: 2026-12-26
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3): encode takes the merged photo's own setup record (Merge bracket,
//               BracketMerge.swift) and extra provenance fields (time, memory); Provenance can name the sources itself
//

import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ExposureMerge {
    /// How many photos can be merged.
    static let countRange = 2...5
    /// Long side of the grey copies used to align (at most the photo's own size).
    static let alignLongSide: CGFloat = 2048
    /// Long side of the grey copies used to find motion.
    static let workLongSide: CGFloat = 1024
    /// Long side of the on-screen preview.
    static let previewLongSide: CGFloat = 1600
    /// Written into the saved photo (digiscope:mergeMethod).
    static let method = "ExposureFusion/1"

    // Limits (each refusal names the one it hit).
    static let maxRotationDegrees = 5.0
    static let scaleRange = 0.93...1.07
    static let maxShiftFraction = 0.2
    static let minCoverage = 0.6
    static let maxMovingFraction = 0.3
    static let minTilesUsed = 8
    /// Share of the tiles with a clear peak that must agree. Unrelated photos and a 12° turn agree on 2–5 tiles (Mac
    /// check), so the 8-tile minimum is the real test; 35 % refused a real bracket of a hallway (34 of 106, 2026-12-26).
    static let minTilesAgreeing = 0.2

    // MARK: Inputs

    /// What a photo's metadata says about its exposure; any part may be missing.
    struct ExposureFacts: Equatable {
        var exposureTime: Double?
        var fNumber: Double?
        var iso: Double?
        var bias: Double?

        /// Relative brightness in stops (log2 of time x ISO / f-number²); nil without all three.
        var stops: Double? {
            guard let t = exposureTime, t > 0, let n = fNumber, n > 0, let s = iso, s > 0 else { return nil }
            return log2(t * s / (n * n))
        }

        var summary: String {
            var parts: [String] = []
            if let t = exposureTime { parts.append(t >= 1 ? String(format: "%.1f s", t) : "1/\(Int((1 / t).rounded())) s") }
            if let n = fNumber { parts.append(String(format: "f/%.1f", n)) }
            if let s = iso { parts.append("ISO \(Int(s))") }
            if let b = bias, b != 0 { parts.append(String(format: "%+.1f EV", b)) }
            return parts.isEmpty ? "no exposure data" : parts.joined(separator: " ")
        }

        static func read(_ data: Data) -> ExposureFacts {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] else { return ExposureFacts() }
            return ExposureFacts(exposureTime: exif[kCGImagePropertyExifExposureTime] as? Double,
                                 fNumber: exif[kCGImagePropertyExifFNumber] as? Double,
                                 iso: (exif[kCGImagePropertyExifISOSpeedRatings] as? [Double])?.first,
                                 bias: exif[kCGImagePropertyExifExposureBiasValue] as? Double)
        }
    }

    /// One photo to merge: upright, origin (0, 0).
    struct Source {
        let image: CIImage
        /// File name (or another short label) for the log and the provenance.
        let name: String
        let facts: ExposureFacts
        /// HEIC or JPEG, from the file.
        let isHEIC: Bool
    }

    /// File types the first version merges.
    static func isMergeable(typeIdentifier: String?) -> Bool {
        guard let id = typeIdentifier, let type = UTType(id) else { return false }
        return type.conforms(to: .heic) || type.conforms(to: .heif) || type.conforms(to: .jpeg)
    }

    /// A photo file as a Source; nil if it can't be decoded or isn't HEIC/JPEG.
    static func source(_ data: Data, name: String) -> Source? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(src) as String?, isMergeable(typeIdentifier: type),
              let image = PhotoTools.uprightImage(data) else { return nil }
        let heic = UTType(type).map { $0.conforms(to: .heic) || $0.conforms(to: .heif) } ?? false
        return Source(image: image, name: name, facts: ExposureFacts.read(data), isHEIC: heic)
    }

    // MARK: Outcomes

    enum Refusal: Error, Equatable {
        case count(Int)
        case differentShapes(String)
        case notEnoughDetail(Int)
        case noOverlap(photo: Int, agreeing: Int, tried: Int)
        case framingChanged(photo: Int, what: String)
        case smallOverlap(percent: Int)
        case tooMuchMotion(photo: Int, percent: Int)

        /// Machine-readable reason for the log and the screen's reference.
        var code: String {
            switch self {
            case .count: return "count"
            case .differentShapes: return "different-shapes"
            case .notEnoughDetail: return "not-enough-detail"
            case .noOverlap: return "no-overlap"
            case .framingChanged: return "framing-changed"
            case .smallOverlap: return "small-overlap"
            case .tooMuchMotion: return "too-much-motion"
            }
        }

        var logText: String {
            switch self {
            case .count(let n): return "\(n) photo(s); \(ExposureMerge.countRange.lowerBound)-\(ExposureMerge.countRange.upperBound) can be merged"
            case .differentShapes(let s): return "the photos have different shapes (\(s))"
            case .notEnoughDetail(let p): return "photo \(p + 1) has too little detail to line up"
            case .noOverlap(let p, let a, let t): return "photo \(p + 1) does not line up: \(a) of \(t) tiles agree"
            case .framingChanged(let p, let w): return "photo \(p + 1): framing changed too much (\(w))"
            case .smallOverlap(let pc): return "the photos share only \(pc) % of the frame"
            case .tooMuchMotion(let p, let pc): return "\(pc) % of photo \(p + 1) moved against the reference"
            }
        }
    }

    /// How one photo lines up with the reference.
    struct Alignment: Equatable {
        /// Maps reference coordinates (Core Image, full resolution, origin bottom left) to this photo's.
        var transform: CGAffineTransform
        var tilesUsed: Int
        var tilesTried: Int
        var meanPeak: Float

        static let identity = Alignment(transform: .identity, tilesUsed: 0, tilesTried: 0, meanPeak: 1)

        /// Where the reference's centre is in this photo, minus the centre (pixels; y up).
        func shift(size: CGSize) -> CGPoint {
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let m = c.applying(transform)
            return CGPoint(x: m.x - c.x, y: m.y - c.y)
        }
        var rotationDegrees: Double { atan2(Double(transform.b), Double(transform.a)) * 180 / .pi }
        var scale: Double { hypot(Double(transform.a), Double(transform.b)) }

        func logText(size: CGSize) -> String {
            let s = shift(size: size)
            return String(format: "shift %+.2f,%+.2f px, rotation %+.3f°, scale %.4f, %d of %d tiles, peak %.2f",
                          s.x, s.y, rotationDegrees, scale, tilesUsed, tilesTried, meanPeak)
        }
    }

    /// Where a photo moved against the reference: 0...1 per cell of a grid over the crop (row 0 at the top).
    struct MotionMask {
        let width: Int, height: Int
        let values: [Float]

        /// Bilinear value at (u, v), each 0...1 across the crop from the top left.
        func value(u: Float, v: Float) -> Float {
            let x = min(max(u * Float(width) - 0.5, 0), Float(width - 1))
            let y = min(max(v * Float(height) - 0.5, 0), Float(height - 1))
            let x0 = Int(x), y0 = Int(y), x1 = min(x0 + 1, width - 1), y1 = min(y0 + 1, height - 1)
            let fx = x - Float(x0), fy = y - Float(y0)
            let a = values[y0 * width + x0], b = values[y0 * width + x1]
            let c = values[y1 * width + x0], d = values[y1 * width + x1]
            return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
        }
    }

    struct Plan {
        /// The photos at one size (upright, origin 0,0).
        let images: [CIImage]
        let names: [String]
        let size: CGSize
        let referenceIndex: Int
        let alignments: [Alignment]
        /// Shared area, reference coordinates (Core Image, origin bottom left), whole pixels.
        let crop: CGRect
        /// Mean grey 0...1 and the fraction of clipped pixels (below 2 % or above 98 %) of each photo.
        let brightness: [Float]
        let clipped: [Float]
        /// Fraction of each photo left out for motion (0 for the reference).
        let moving: [Float]
        let masks: [MotionMask?]
        /// Spread of the exposures in stops and where it came from ("metadata" or "pixels").
        let stopsSpan: Double
        let stopsFrom: String
        let colorSpace: CGColorSpace

        var coverage: Double { Double(crop.width * crop.height / (size.width * size.height)) }
    }

    // MARK: Plan

    /// Checks, aligns and crops; everything up to the blend. `log` receives one line per step.
    static func plan(_ sources: [Source], context: CIContext, log: (String) -> Void) -> Result<Plan, Refusal> {
        let started = Date()
        guard countRange.contains(sources.count) else { return .failure(.count(sources.count)) }
        for (i, s) in sources.enumerated() {
            log("input \(i + 1): \(Int(s.image.extent.width))x\(Int(s.image.extent.height)) \(s.isHEIC ? "HEIC" : "JPEG"), \(s.facts.summary)")
        }
        // 1. One shape: the one most photos have (wide or tall). A photo whose shape is exactly that one turned a quarter
        // is turned back, whichever way lines up with the others: the phone's orientation guess flipped between shots
        // (phone lying flat or on a scope; iPhone 13 bracket, 2026-12-26: 4032x3024, 4032x3024, 3024x4032).
        let aspects = sources.map { $0.image.extent.width / $0.image.extent.height }
        func same(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) / b <= 0.01 }
        let wideCount = aspects.filter { $0 >= 1 }.count
        let target = (wideCount * 2 >= aspects.count ? aspects.first { $0 >= 1 } : aspects.first { $0 < 1 }) ?? aspects[0]
        var upright = sources.map(\.image)
        var turned: [Int] = []
        for (i, a) in aspects.enumerated() where !same(a, target) {
            guard same(a, 1 / target) else {
                return .failure(.differentShapes(String(format: "%.3f vs %.3f", Double(target), Double(a))))
            }
            turned.append(i)
        }
        if !turned.isEmpty, let anchor = aspects.firstIndex(where: { same($0, target) }) {
            let a = upright[anchor].extent
            let s = min(1, workLongSide / max(a.width, a.height))
            let ww = Int((a.width * s).rounded()), wh = Int((a.height * s).rounded())
            let anchorGrey = workGrey(upright[anchor], scale: s, width: ww, height: wh, context: context)
            for i in turned {
                let options = [quarterTurn(upright[i], clockwise: true), quarterTurn(upright[i], clockwise: false)]
                let agree = options.map { img -> Int in
                    let g = workGrey(img, scale: CGFloat(ww) / img.extent.width, width: ww, height: wh, context: context)
                    if case .success(let f) = align(g, to: anchorGrey, width: ww, height: wh) { return f.used }
                    return -1
                }
                let pick = agree[1] > agree[0] ? 1 : 0
                upright[i] = options[pick]
                log("photo \(i + 1) was turned a quarter (orientation flipped between shots): turned back \(pick == 0 ? "clockwise" : "anticlockwise") (\(agree[0]) vs \(agree[1]) tiles agree)")
            }
        }
        let smallest = upright.min { $0.extent.width < $1.extent.width }!.extent.size
        let size = CGSize(width: smallest.width.rounded(.down), height: smallest.height.rounded(.down))
        let images: [CIImage] = upright.map { image in
            let e = image.extent
            guard e.size != size else { return image }
            let k = size.width / e.width
            return image.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: k, kCIInputAspectRatioKey: 1.0])
                .cropped(to: CGRect(origin: .zero, size: size))
        }
        // 2. Grey copies, brightness, reference.
        let s = min(1, alignLongSide / max(size.width, size.height))
        let ww = Int((size.width * s).rounded()), wh = Int((size.height * s).rounded())
        let greys = images.map { workGrey($0, scale: s, width: ww, height: wh, context: context) }
        let brightness = greys.map { g in g.reduce(0, +) / Float(g.count) }
        let clipped = greys.map { g in Float(g.filter { $0 < 0.02 || $0 > 0.98 }.count) / Float(g.count) }
        let byBrightness = brightness.indices.sorted { brightness[$0] < brightness[$1] }
        let ref = byBrightness[(byBrightness.count - 1) / 2]
        var stopsSpan: Double, stopsFrom: String
        let stops = sources.compactMap { $0.facts.stops }
        if stops.count == sources.count {
            stopsSpan = stops.max()! - stops.min()!; stopsFrom = "metadata"
        } else {
            let lo = max(brightness.min()!, 0.005), hi = max(brightness.max()!, 0.005)
            stopsSpan = Double(log2(hi / lo)) * 2.2; stopsFrom = "pixels"
        }
        log("work copies \(ww)x\(wh); brightness " + brightness.map { String(format: "%.3f", $0) }.joined(separator: ", ")
            + "; clipped " + clipped.map { String(format: "%.1f%%", $0 * 100) }.joined(separator: ", ")
            + "; reference photo \(ref + 1); exposure spread \(String(format: "%.1f", stopsSpan)) stops (\(stopsFrom))")

        // 3. Alignment.
        let t0 = Date()
        var alignments = [Alignment](repeating: .identity, count: images.count)
        for i in images.indices where i != ref {
            switch align(greys[i], to: greys[ref], width: ww, height: wh, log: { log("align photo \(i + 1) step: \($0)") }) {
            case .failure(let why):
                switch why {
                case .notEnoughDetail: return .failure(.notEnoughDetail(i))
                case .noOverlap(_, let a, let t): return .failure(.noOverlap(photo: i, agreeing: a, tried: t))
                default: return .failure(why)
                }
            case .success(let fit):
                let a = Alignment(transform: ciTransform(fit.sim, size: size, workWidth: ww, workHeight: wh),
                                  tilesUsed: fit.used, tilesTried: fit.tried, meanPeak: fit.peak)
                log("align photo \(i + 1) to \(ref + 1): \(a.logText(size: size))")
                let shift = a.shift(size: size)
                if abs(a.rotationDegrees) > maxRotationDegrees {
                    return .failure(.framingChanged(photo: i, what: String(format: "turned %.1f°", a.rotationDegrees)))
                }
                if !scaleRange.contains(a.scale) {
                    return .failure(.framingChanged(photo: i, what: String(format: "zoomed %.0f %%", (a.scale - 1) * 100)))
                }
                if hypot(shift.x, shift.y) > size.width * maxShiftFraction {
                    return .failure(.framingChanged(photo: i, what: String(format: "moved %.0f px", hypot(shift.x, shift.y))))
                }
                alignments[i] = a
            }
        }
        log("alignment \(ms(t0)) ms")

        // 4. Shared crop.
        var crop = CGRect(origin: .zero, size: size)
        for a in alignments {
            let inv = a.transform.inverted()
            let bl = CGPoint(x: 0, y: 0).applying(inv), br = CGPoint(x: size.width, y: 0).applying(inv)
            let tl = CGPoint(x: 0, y: size.height).applying(inv), tr = CGPoint(x: size.width, y: size.height).applying(inv)
            let left = max(bl.x, tl.x), right = min(br.x, tr.x), bottom = max(bl.y, br.y), top = min(tl.y, tr.y)
            crop = crop.intersection(CGRect(x: left, y: bottom, width: right - left, height: top - bottom))
        }
        // Whole pixels, one pixel in from the edges (interpolation there reads past the photo).
        crop = CGRect(x: ceil(crop.minX) + 1, y: ceil(crop.minY) + 1,
                      width: max(0, floor(crop.maxX) - ceil(crop.minX) - 2), height: max(0, floor(crop.maxY) - ceil(crop.minY) - 2))
        let coverage = Double(crop.width * crop.height / (size.width * size.height))
        log(String(format: "shared crop %.0f,%.0f %.0fx%.0f of %.0fx%.0f (%.1f %%)", crop.minX, crop.minY, crop.width, crop.height,
                   size.width, size.height, coverage * 100))
        guard crop.width > 16, crop.height > 16, coverage >= minCoverage else {
            return .failure(.smallOverlap(percent: Int(coverage * 100)))
        }

        // 5. Motion.
        let t1 = Date()
        let ms_ = workLongSide / max(crop.width, crop.height)
        let mw = max(Int((crop.width * ms_).rounded()), 1), mh = max(Int((crop.height * ms_).rounded()), 1)
        let cropGreys = images.indices.map { i in
            workGrey(warped(images[i], alignments[i], crop: crop), scale: ms_, width: mw, height: mh, context: context)
        }
        var masks = [MotionMask?](repeating: nil, count: images.count)
        var moving = [Float](repeating: 0, count: images.count)
        for i in images.indices where i != ref {
            let m = motionMask(cropGreys[i], reference: cropGreys[ref], width: mw, height: mh)
            masks[i] = m.mask
            moving[i] = m.fraction
        }
        log("motion " + moving.enumerated().map { "photo \($0.offset + 1) \(String(format: "%.1f", $0.element * 100)) %" }.joined(separator: ", ")
            + ", \(ms(t1)) ms")
        if let worst = moving.indices.max(by: { moving[$0] < moving[$1] }), Double(moving[worst]) > maxMovingFraction {
            return .failure(.tooMuchMotion(photo: worst, percent: Int(moving[worst] * 100)))
        }
        log("plan ready, \(ms(started)) ms")
        let space = images[ref].colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        return .success(Plan(images: images, names: sources.map(\.name), size: size, referenceIndex: ref, alignments: alignments,
                             crop: crop, brightness: brightness, clipped: clipped, moving: moving, masks: masks,
                             stopsSpan: stopsSpan, stopsFrom: stopsFrom,
                             colorSpace: space.model == .rgb ? space : CGColorSpace(name: CGColorSpace.sRGB)!))
    }

    // MARK: Render

    /// A photo moved onto the reference and cut to the shared crop (reference coordinates).
    static func warped(_ image: CIImage, _ a: Alignment, crop: CGRect) -> CIImage {
        let moved = a.transform == .identity ? image : image.clampedToExtent().transformed(by: a.transform.inverted())
        return moved.cropped(to: crop).transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
    }

    /// The reference cut to the crop, at `longSide` (nil = full resolution): the "before" picture.
    static func reference(_ plan: Plan, longSide: CGFloat?) -> CIImage {
        scaled(warped(plan.images[plan.referenceIndex], .identity, crop: plan.crop), longSide: longSide, crop: plan.crop).image
    }

    struct Rendered {
        let rgba: [UInt8]
        let width: Int, height: Int
        let colorSpace: CGColorSpace
        var cgImage: CGImage? {
            let data = rgba.withUnsafeBytes { Data($0) } as CFData
            guard let provider = CGDataProvider(data: data) else { return nil }
            return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                           space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
    }

    /// The merged picture at `longSide` (nil = full resolution of the crop).
    static func render(_ plan: Plan, longSide: CGFloat?, context: CIContext, log: (String) -> Void) -> Rendered {
        let started = Date()
        let first = scaled(CIImage.empty(), longSide: longSide, crop: plan.crop)
        let w = first.width, h = first.height
        let acc = ExposureFusion.Accumulator(width: w, height: h)
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        for i in plan.images.indices {
            let img = scaled(warped(plan.images[i], plan.alignments[i], crop: plan.crop), longSide: longSide, crop: plan.crop).image
            rgba.withUnsafeMutableBytes { buf in
                context.render(img.clampedToExtent(), toBitmap: buf.baseAddress!, rowBytes: w * 4,
                               bounds: CGRect(x: 0, y: 0, width: w, height: h), format: .RGBA8, colorSpace: plan.colorSpace)
            }
            context.clearCaches()
            let keep: ((Int, Int) -> Float)? = plan.masks[i].map { m in
                let fw = Float(w), fh = Float(h)
                return { x, y in 1 - m.value(u: (Float(x) + 0.5) / fw, v: (Float(y) + 0.5) / fh) }
            }
            rgba.withUnsafeBufferPointer { acc.add(rgba: $0, keep: keep) }
        }
        let out = acc.result()
        log("render \(w)x\(h), \(acc.levels) levels, \(plan.images.count) photos, \(ms(started)) ms")
        return Rendered(rgba: out, width: w, height: h, colorSpace: plan.colorSpace)
    }

    /// A crop-sized image (origin 0,0) scaled to `longSide`, and its whole-pixel size.
    private static func scaled(_ image: CIImage, longSide: CGFloat?, crop: CGRect) -> (image: CIImage, width: Int, height: Int) {
        guard let longSide, longSide < max(crop.width, crop.height) else {
            return (image, Int(crop.width), Int(crop.height))
        }
        let k = longSide / max(crop.width, crop.height)
        let w = max(Int((crop.width * k).rounded(.down)), 1), h = max(Int((crop.height * k).rounded(.down)), 1)
        let out = image.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: k, kCIInputAspectRatioKey: 1.0])
        return (out, w, h)
    }

    // MARK: Save

    /// Text and fields written into the saved photo.
    struct Provenance {
        let sourceNames: [String]
        let referenceName: String
        let alignments: [String]
        let crop: String
        let moving: String
        /// More merge fields (name without the "merge" prefix's lower case, e.g. ("mergeMillis", "2140")): Merge bracket
        /// adds its time and memory.
        var extra: [(String, String)] = []

        var caption: String { "Merged from \(sourceNames.count) exposures with justScope (experimental). Reference: \(referenceName)." }

        init(plan: Plan, sourceNames names: [String]? = nil) {
            sourceNames = names ?? plan.names
            referenceName = sourceNames.indices.contains(plan.referenceIndex) ? sourceNames[plan.referenceIndex] : plan.names[plan.referenceIndex]
            alignments = plan.alignments.map { $0.logText(size: plan.size) }
            crop = String(format: "%.0f,%.0f %.0fx%.0f of %.0fx%.0f", plan.crop.minX, plan.size.height - plan.crop.maxY,
                          plan.crop.width, plan.crop.height, plan.size.width, plan.size.height)
            moving = plan.moving.map { String(format: "%.1f%%", $0 * 100) }.joined(separator: ", ")
        }
    }

    /// The merged photo as HEIC or JPEG with the reference's metadata (upright, new size) and the provenance. `setup`
    /// (Merge bracket, E3): the merged photo's own setup record replaces the reference's (every digiscope field of the
    /// reference removed first, so its bracket place and EV do not stay) and its caption is the photo's caption.
    static func encode(_ image: CGImage, referenceData: Data, heic: Bool, provenance: Provenance, setup: SetupRecord? = nil) -> Data? {
        let metadata = CGImageSourceCreateWithData(referenceData as CFData, nil)
            .flatMap { CGImageSourceCopyMetadataAtIndex($0, 0, nil) }
            .flatMap { CGImageMetadataCreateMutableCopy($0) } ?? CGImageMetadataCreateMutable()
        // The reference's HDR gain map is not carried over (the merged photo is SDR); its description goes too.
        var gainMapTags: [String] = []
        CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, nil) { path, tag in
            let prefix = CGImageMetadataTagCopyPrefix(tag) as String?
            if prefix == "HDRGainMap" || (setup != nil && prefix == SetupRecord.prefix) { gainMapTags.append(path as String) }
            return true
        }
        for path in gainMapTags { CGImageMetadataRemoveTagWithPath(metadata, nil, path as CFString) }
        func set(_ dictionary: CFString, _ key: CFString, _ value: CFTypeRef) {
            _ = CGImageMetadataSetValueMatchingImageProperty(metadata, dictionary, key, value)
        }
        set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFOrientation, 1 as CFNumber)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifPixelXDimension, image.width as CFNumber)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifPixelYDimension, image.height as CFNumber)
        set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFSoftware, "justScope Merge exposures (experimental)" as CFString)
        let caption = setup?.caption ?? provenance.caption
        // A reference that already has a caption (every justScope photo: its setup record's) must lose it first:
        // setting the caption again over it made ImageIO fail the whole encode (Mac check 2026-12-31: nil from a
        // stamped reference, a crash in a plain harness), so a merge of justScope photos could not be saved.
        CGImageMetadataRemoveTagWithPath(metadata, nil, "dc:description" as CFString)
        set(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCCaptionAbstract, caption as CFString)
        set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFImageDescription, caption as CFString)
        var error: Unmanaged<CFError>?
        if CGImageMetadataRegisterNamespaceForPrefix(metadata, SetupRecord.namespace as CFString, SetupRecord.prefix as CFString, &error) {
            var fields: [(String, String)] = setup?.fields ?? []
            fields += [
                ("mergeMethod", method),
                ("mergeSourceCount", "\(provenance.sourceNames.count)"),
                ("mergeSources", provenance.sourceNames.joined(separator: ", ")),
                ("mergeReference", provenance.referenceName),
                ("mergeAlignment", provenance.alignments.joined(separator: "; ")),
                ("mergeCrop", provenance.crop),
                ("mergeMoving", provenance.moving),
            ] + provenance.extra
            for (name, value) in fields {
                CGImageMetadataSetValueWithPath(metadata, nil, "\(SetupRecord.prefix):\(name)" as CFString, value as CFString)
            }
        }
        let type = (heic ? UTType.heic : UTType.jpeg).identifier as CFString
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, type, 1, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92, kCGImagePropertyOrientation: 1]
        CGImageDestinationAddImageAndMetadata(dest, image, metadata, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    /// The merge fields of a saved photo (tests and the after-save check): name -> text.
    static func readProvenance(_ data: Data) -> [String: String] {
        SetupRecord.readFields(from: data).fields.filter { $0.key.hasPrefix("merge") }
    }

    // MARK: Alignment

    /// Similarity in top-left work coordinates: q = (a x - b y + tx, b x + a y + ty).
    struct Similarity: Equatable {
        var a: Double = 1, b: Double = 0, tx: Double = 0, ty: Double = 0
        func apply(_ x: Double, _ y: Double) -> (Double, Double) { (a * x - b * y + tx, b * x + a * y + ty) }
    }

    struct Fit {
        var sim: Similarity
        /// Tiles that agree with `sim`, tiles with a clear correlation peak, and tiles with detail at all.
        var used: Int
        var tried: Int
        var textured = 0
        var peak: Float
    }

    /// Lines `floating` up with `reference` (grey 0...1, same size): the similarity that maps reference positions to
    /// floating ones. Both are histogram-equalised first, so different exposures look alike; tiles with more than
    /// 15 % clipped pixels in either are not used (a clipping edge is not where the detail is in the other photo).
    static func align(_ floatingGrey: [Float], to referenceGrey: [Float], width w: Int, height h: Int,
                      log: (String) -> Void = { _ in }) -> Result<Fit, Refusal> {
        func text(_ name: String, _ f: Fit) -> String {
            String(format: "%@ %d of %d agree (%d with detail), shift %+.1f,%+.1f, turn %+.2f°, scale %.4f, peak %.2f", name,
                   f.used, f.tried, f.textured, f.sim.tx, f.sim.ty, atan2(f.sim.b, f.sim.a) * 180 / .pi, hypot(f.sim.a, f.sim.b), f.peak)
        }
        let floating = equalised(floatingGrey), reference = equalised(referenceGrey)
        let usable = zip(floatingGrey, referenceGrey).map { f, r -> Bool in f > 0.02 && f < 0.98 && r > 0.02 && r < 0.98 }
        // Coarse: the whole frame squeezed into 256 x 256, one correlation.
        let side = 256
        let small = TileCorrelator(side: side)
        let r = squeeze(reference, w, h, side), f = squeeze(floating, w, h, side)
        var starts = [Similarity()]
        if let d = r.withUnsafeBufferPointer({ rb in f.withUnsafeBufferPointer { fb in
            small.shift(of: small.spectrum(fb, width: side, x0: 0, y0: 0), from: small.spectrum(rb, width: side, x0: 0, y0: 0))
        } }) {
            starts.append(Similarity(tx: Double(d.dx) * Double(w) / Double(side), ty: Double(d.dy) * Double(h) / Double(side)))
        }
        // Tile sizes follow the copy's size (2048 px: 256 then 128; up to 1536 px: 128 then 64).
        let k = max(w, h) > 1536 ? 2 : 1
        // Middle: big tiles from each start; keep the start more tiles agree with.
        var best: Fit?
        for start in starts {
            if let fit = fitTiles(floating, reference, raw: (floatingGrey, referenceGrey), usable, w, h, side: 128 * k, columns: 6, rows: 4, start: start,
                                  tolerance: 3 * Double(k)),
               fit.used > (best?.used ?? -1) { best = fit }
        }
        log(String(format: "coarse shift %+.1f,%+.1f; ", starts[starts.count - 1].tx, starts[starts.count - 1].ty)
            + (best.map { text("big tiles", $0) } ?? "big tiles: none with detail"))
        // The big tiles only give a start: with detail in one corner (a plain wall elsewhere) few of them have any, so
        // with fewer than 2 agreeing the coarse shift is the start. Detail and agreement are judged on the small tiles.
        var fit = best ?? Fit(sim: starts[starts.count - 1], used: 0, tried: 0, peak: 0)
        if fit.used < 2 { fit = Fit(sim: starts[starts.count - 1], used: 0, tried: 0, peak: 0) }
        let big = best
        // Fine: small tiles, three times. (A tighter last pass threw good tiles away on a soft real bracket and moved
        // the estimate by 1.4 px, iPhone 12, 2026-12-26; the least squares over many tiles gives the precision.)
        var textured = 0, lastFine: Fit?
        for tolerance in [1.0, 1.0, 1.0] {
            guard let next = fitTiles(floating, reference, raw: (floatingGrey, referenceGrey), usable, w, h, side: 64 * k, columns: 14, rows: 10, start: fit.sim,
                                      tolerance: tolerance * Double(k)) else { break }
            textured = max(textured, next.textured)
            lastFine = next
            log(text(String(format: "small tiles (%.1f px)", tolerance * Double(k)), next))
            guard next.used >= 3 else { break }
            fit = next
        }
        if textured < minTilesUsed { return .failure(.notEnoughDetail(0)) }
        // Nothing agreed on the small tiles: report what they said.
        if fit.tried == 0, let lastFine { fit = lastFine }
        // Lines up: enough small tiles agree, by count and share; or, on soft photos whose small tiles match weakly,
        // the big tiles agree clearly (at least 6 and 60 %) and the small-tile count is still met.
        let smallAgree = fit.used >= minTilesUsed && Double(fit.used) >= Double(fit.tried) * minTilesAgreeing
        let bigAgree = (big?.used ?? 0) >= 6 && Double(big?.used ?? 0) >= 0.6 * Double(big?.tried ?? 1) && fit.used >= minTilesUsed
        if !(smallAgree || bigAgree) {
            return .failure(.noOverlap(photo: 0, agreeing: fit.used, tried: fit.tried))
        }
        return .success(fit)
    }

    /// Correlates a grid of tiles at the positions `start` predicts and fits a similarity to the tiles that agree.
    /// Nil when fewer than 3 tiles have detail.
    static func fitTiles(_ floating: [Float], _ reference: [Float], raw: ([Float], [Float]), _ usable: [Bool], _ w: Int, _ h: Int,
                         side: Int, columns: Int, rows: Int,
                         start: Similarity, tolerance: Double) -> Fit? {
        let correlator = TileCorrelator(side: side)
        let half = side / 2, margin = half + 4
        guard w > 2 * margin, h > 2 * margin else { return nil }
        var refOrigins: [(Int, Int)] = [], floOrigins: [(Int, Int)] = []
        var centres: [(Double, Double)] = []
        for row in 0..<rows {
            for col in 0..<columns {
                let px = Double(margin) + Double(w - 2 * margin) * (Double(col) + 0.5) / Double(columns)
                let py = Double(margin) + Double(h - 2 * margin) * (Double(row) + 0.5) / Double(rows)
                let rx = Int(px) - half, ry = Int(py) - half
                let q = start.apply(Double(rx + half), Double(ry + half))
                let fx = Int(q.0.rounded()) - half, fy = Int(q.1.rounded()) - half
                guard fx >= 0, fy >= 0, fx + side <= w, fy + side <= h,
                      textured(raw.1, w, rx, ry, side), textured(raw.0, w, fx, fy, side),
                      unclipped(usable, w, rx, ry, side) else { continue }
                refOrigins.append((rx, ry)); floOrigins.append((fx, fy))
                centres.append((Double(rx + half), Double(ry + half)))
            }
        }
        guard centres.count >= 3 else { return nil }
        let refSpectra = reference.withUnsafeBufferPointer { correlator.spectra($0, width: w, origins: refOrigins) }
        let floSpectra = floating.withUnsafeBufferPointer { correlator.spectra($0, width: w, origins: floOrigins) }
        let shifts = correlator.shifts(of: floSpectra, from: refSpectra)
        var p: [(Double, Double)] = [], q: [(Double, Double)] = [], peaks: [Float] = []
        for (i, s) in shifts.enumerated() {
            guard let s, s.confidence >= 0.05 else { continue }
            p.append(centres[i])
            q.append((Double(floOrigins[i].0 + half) + Double(s.dx), Double(floOrigins[i].1 + half) + Double(s.dy)))
            peaks.append(s.confidence)
        }
        // Tried = tiles with a clear correlation peak (a tile of plain noise has none and says nothing either way).
        let tried = p.count
        guard p.count >= 2 else { return Fit(sim: start, used: p.count, tried: tried, textured: centres.count, peak: 0) }
        // Every pair of tiles proposes a similarity; keep the one most tiles agree with.
        func inliers(_ sim: Similarity) -> [Int] {
            p.indices.filter { i in let m = sim.apply(p[i].0, p[i].1); return hypot(m.0 - q[i].0, m.1 - q[i].1) <= tolerance }
        }
        var bestSet: [Int] = []
        for i in 0..<p.count {
            for j in (i + 1)..<p.count {
                let dpx = p[j].0 - p[i].0, dpy = p[j].1 - p[i].1, dqx = q[j].0 - q[i].0, dqy = q[j].1 - q[i].1
                let n = dpx * dpx + dpy * dpy
                guard n > Double(side * side) else { continue }
                let a = (dqx * dpx + dqy * dpy) / n, b = (dqy * dpx - dqx * dpy) / n
                let scale = hypot(a, b)
                // Wide enough to recognise a framing change well past the limits, so it is refused as one.
                guard scale > 0.8, scale < 1.25, abs(atan2(b, a)) < 0.35 else { continue }
                let sim = Similarity(a: a, b: b, tx: q[i].0 - (a * p[i].0 - b * p[i].1), ty: q[i].1 - (b * p[i].0 + a * p[i].1))
                let set = inliers(sim)
                if set.count > bestSet.count { bestSet = set }
            }
        }
        // Translation alone (all tiles in one row or too close for pairs): each tile's own shift.
        for i in p.indices {
            let sim = Similarity(tx: q[i].0 - p[i].0, ty: q[i].1 - p[i].1)
            let set = inliers(sim)
            if set.count > bestSet.count { bestSet = set }
        }
        guard bestSet.count >= 2 else { return Fit(sim: start, used: bestSet.count, tried: tried, textured: centres.count, peak: 0) }
        func fit(_ set: [Int]) -> Similarity { leastSquares(set.map { p[$0] }, set.map { q[$0] }, weights: set.map { Double(peaks[$0]) }) }
        var sim = fit(bestSet)
        let refined = inliers(sim)
        if refined.count >= bestSet.count { sim = fit(refined); bestSet = refined }
        let peak = bestSet.map { peaks[$0] }.reduce(0, +) / Float(bestSet.count)
        return Fit(sim: sim, used: bestSet.count, tried: tried, textured: centres.count, peak: peak)
    }

    /// Least-squares similarity, each pair weighted (the tile's correlation peak: a clearer match counts more).
    static func leastSquares(_ p: [(Double, Double)], _ q: [(Double, Double)], weights: [Double]? = nil) -> Similarity {
        let wt = weights ?? [Double](repeating: 1, count: p.count)
        let n = wt.reduce(0, +)
        let pmx = p.indices.map { p[$0].0 * wt[$0] }.reduce(0, +) / n, pmy = p.indices.map { p[$0].1 * wt[$0] }.reduce(0, +) / n
        let qmx = q.indices.map { q[$0].0 * wt[$0] }.reduce(0, +) / n, qmy = q.indices.map { q[$0].1 * wt[$0] }.reduce(0, +) / n
        var sxx = 0.0, sa = 0.0, sb = 0.0
        for i in p.indices {
            let px = p[i].0 - pmx, py = p[i].1 - pmy, qx = q[i].0 - qmx, qy = q[i].1 - qmy
            sxx += wt[i] * (px * px + py * py)
            sa += wt[i] * (px * qx + py * qy)
            sb += wt[i] * (px * qy - py * qx)
        }
        let a = sxx > 0 ? sa / sxx : 1, b = sxx > 0 ? sb / sxx : 0
        return Similarity(a: a, b: b, tx: qmx - (a * pmx - b * pmy), ty: qmy - (b * pmx + a * pmy))
    }

    /// Top-left work-coordinate similarity -> Core Image full-resolution transform (reference -> photo).
    static func ciTransform(_ s: Similarity, size: CGSize, workWidth: Int, workHeight: Int) -> CGAffineTransform {
        let sx = CGFloat(workWidth) / size.width, sy = CGFloat(workHeight) / size.height
        let toWork = CGAffineTransform(a: sx, b: 0, c: 0, d: -sy, tx: 0, ty: size.height * sy)
        let sim = CGAffineTransform(a: CGFloat(s.a), b: CGFloat(s.b), c: CGFloat(-s.b), d: CGFloat(s.a), tx: CGFloat(s.tx), ty: CGFloat(s.ty))
        return toWork.concatenating(sim).concatenating(toWork.inverted())
    }

    // MARK: Motion

    /// Windowed comparison of a photo with the reference, after matching its brightness to the reference's.
    /// A window is judged only where both are at least 97 % unclipped. It moved where the local patterns don't
    /// correlate (below 0.6), or, in flat windows, where the brightness differs by more than 0.2.
    static func motionMask(_ photo: [Float], reference: [Float], width w: Int, height h: Int) -> (mask: MotionMask, fraction: Float) {
        let n = w * h
        func level(_ v: Float) -> Int { min(max(Int(v * 255 + 0.5), 0), 255) }
        func usable(_ v: Float) -> Bool { v > 0.04 && v < 0.94 }
        // Brightness match: the photo's histogram onto the reference's, over pixels usable in both.
        var hp = [Double](repeating: 0, count: 256), hr = [Double](repeating: 0, count: 256)
        for i in 0..<n where usable(photo[i]) && usable(reference[i]) { hp[level(photo[i])] += 1; hr[level(reference[i])] += 1 }
        var lut = (0..<256).map { Float($0) / 255 }
        let tp = hp.reduce(0, +), tr = hr.reduce(0, +)
        if tp > 100, tr > 100 {
            var cp = 0.0, cr = 0.0, u = 0
            var cdfR = [Double](repeating: 0, count: 256)
            for v in 0..<256 { cr += hr[v] / tr; cdfR[v] = cr }
            for v in 0..<256 {
                cp += hp[v] / tp
                while u < 255 && cdfR[u] < cp { u += 1 }
                lut[v] = Float(u) / 255
            }
        }
        let x = photo.map { lut[level($0)] }
        let valid = (0..<n).map { usable(photo[$0]) && usable(reference[$0]) ? Float(1) : 0 }
        // Window sums from integral images: valid, x, y, x², y², xy.
        let radius = max(3, w / 128)
        let sv = boxSums(valid, w, h, radius)
        let sx = boxSums(zip(x, valid).map { $0 * $1 }, w, h, radius)
        let sy = boxSums(zip(reference, valid).map { $0 * $1 }, w, h, radius)
        let sxx = boxSums(zip(x, valid).map { $0 * $0 * $1 }, w, h, radius)
        let syy = boxSums(zip(reference, valid).map { $0 * $0 * $1 }, w, h, radius)
        let sxy = boxSums((0..<n).map { x[$0] * reference[$0] * valid[$0] }, w, h, radius)
        let area = Float((2 * radius + 1) * (2 * radius + 1))
        var raw = [Float](repeating: 0, count: n)
        var judged = 0, moved: Float = 0
        for i in 0..<n {
            let c = sv[i]
            // Nearly all usable: at a clipping edge the unclipped rest of the texture correlates poorly by itself
            // (found on the Mac check: a 4 % band of false motion along the bright photo's clipping edge).
            guard c >= 0.97 * area else { continue }
            judged += 1
            let mx = sx[i] / c, my = sy[i] / c
            let vx = max(sxx[i] / c - mx * mx, 0), vy = max(syy[i] / c - my * my, 0)
            let dx = sqrt(vx), dy = sqrt(vy)
            var m: Float
            if max(dx, dy) < 0.02 {
                m = min(max((abs(mx - my) - 0.15) / 0.1, 0), 1)
            } else {
                let ncc = (sxy[i] / c - mx * my) / max(dx * dy, 1e-6)
                m = min(max((0.7 - ncc) / 0.2, 0), 1)
                if min(dx, dy) < 0.25 * max(dx, dy) { m = max(m, 1) }
            }
            raw[i] = m
            moved += m
        }
        // Grown a little, so the edges of a moving thing are left out too.
        let grown = boxSums(raw, w, h, radius).map { min(1, 2 * $0 / area) }
        return (MotionMask(width: w, height: h, values: grown), judged > 0 ? moved / Float(judged) : 0)
    }

    /// Sum of each (2r+1)² window (clamped at the edges), from an integral image.
    static func boxSums(_ v: [Float], _ w: Int, _ h: Int, _ r: Int) -> [Float] {
        var integral = [Double](repeating: 0, count: (w + 1) * (h + 1))
        for y in 0..<h {
            var row = 0.0
            for x in 0..<w {
                row += Double(v[y * w + x])
                integral[(y + 1) * (w + 1) + x + 1] = integral[y * (w + 1) + x + 1] + row
            }
        }
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            let y0 = max(y - r, 0), y1 = min(y + r + 1, h)
            for x in 0..<w {
                let x0 = max(x - r, 0), x1 = min(x + r + 1, w)
                let s = integral[y1 * (w + 1) + x1] - integral[y0 * (w + 1) + x1] - integral[y1 * (w + 1) + x0] + integral[y0 * (w + 1) + x0]
                out[y * w + x] = Float(s)
            }
        }
        return out
    }

    // MARK: Helpers

    /// Grey (0...1, row 0 at the top) of an image scaled by `scale`, width x height.
    static func workGrey(_ image: CIImage, scale: CGFloat, width: Int, height: Int, context: CIContext) -> [Float] {
        let small = scale < 1
            ? image.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1.0])
            : image
        let grey = ImageMotionMeter.greyPixels(small.clampedToExtent(), width: width, height: height, context: context)
        // Core Image keeps the decoded full-size photo otherwise (about 100 MB per 12 MP photo, measured on the Mac).
        context.clearCaches()
        return grey
    }

    /// The image turned a quarter, origin (0, 0).
    static func quarterTurn(_ image: CIImage, clockwise: Bool) -> CIImage {
        let turned = image.oriented(clockwise ? .right : .left)
        let e = turned.extent
        return turned.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
    }

    /// Histogram-equalised copy: each value replaced by the fraction of pixels at or below it.
    static func equalised(_ g: [Float]) -> [Float] {
        var hist = [Float](repeating: 0, count: 256)
        for v in g { hist[min(max(Int(v * 255 + 0.5), 0), 255)] += 1 }
        var cdf = [Float](repeating: 0, count: 256), sum: Float = 0
        for i in 0..<256 { sum += hist[i]; cdf[i] = sum / Float(g.count) }
        return g.map { cdf[min(max(Int($0 * 255 + 0.5), 0), 255)] }
    }

    /// Whole frame averaged into side x side cells (each axis on its own).
    static func squeeze(_ g: [Float], _ w: Int, _ h: Int, _ side: Int) -> [Float] {
        var out = [Float](repeating: 0, count: side * side)
        for j in 0..<side {
            let y0 = j * h / side, y1 = max((j + 1) * h / side, y0 + 1)
            for i in 0..<side {
                let x0 = i * w / side, x1 = max((i + 1) * w / side, x0 + 1)
                var s: Float = 0
                for y in y0..<y1 { for x in x0..<x1 { s += g[y * w + x] } }
                out[j * side + i] = s / Float((y1 - y0) * (x1 - x0))
            }
        }
        return out
    }

    /// Enough detail to correlate, judged on the grey before equalising (equalising stretches a plain wall's noise until
    /// it looks like detail): the standard deviation of 4 x 4 pixel averages (noise mostly averaged away) above 0.012.
    static func textured(_ g: [Float], _ w: Int, _ x0: Int, _ y0: Int, _ side: Int) -> Bool {
        var s: Float = 0, s2: Float = 0, n: Float = 0
        for y in stride(from: y0, to: y0 + side - 3, by: 4) {
            for x in stride(from: x0, to: x0 + side - 3, by: 4) {
                var b: Float = 0
                for yy in y..<(y + 4) { for xx in x..<(x + 4) { b += g[yy * w + xx] } }
                b /= 16
                s += b; s2 += b * b; n += 1
            }
        }
        let mean = s / n
        return s2 / n - mean * mean > 0.012 * 0.012
    }

    /// At most 15 % of a tile's pixels clipped in either photo (`usable` is false there).
    static func unclipped(_ usable: [Bool], _ w: Int, _ x0: Int, _ y0: Int, _ side: Int) -> Bool {
        var bad = 0, n = 0
        for y in stride(from: y0, to: y0 + side, by: 2) {
            for x in stride(from: x0, to: x0 + side, by: 2) { n += 1; if !usable[y * w + x] { bad += 1 } }
        }
        return bad * 100 <= n * 15
    }

    static func ms(_ since: Date) -> Int { Int(Date().timeIntervalSince(since) * 1000) }
}
