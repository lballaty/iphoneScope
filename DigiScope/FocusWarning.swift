//
// File: DigiScope/FocusWarning.swift
// Description: Out-of-focus warning (operator 2027-01-01: "if images are blurry a graphical or some warning would be good
//              to see just because I may not have noticed - keep in mind I wear glasses so I may rely on the tools more
//              than what I see"; field session: 64 min in Scope without a telescope, focus locked at infinity, every photo
//              blurred, nothing said). Design/Focus-Warning.md.
//              - FocusBlur.measure: the edge width of Marziliano, Dufaux, Winkler and Ebrahimi, "A no-reference perceptual
//                blur metric" (IEEE ICIP 2002, vol. 3, pp. 57–60, doi:10.1109/ICIP.2002.1038902): at the strong edges
//                of the picture (local peaks of the brightness gradient, at least 30 % of the strongest), the width of
//                the edge from the darkest to the brightest point it rises through; the median over every row and
//                column edge, in live-frame pixels. Sharp pictures measure 4–6 px whatever the scene; a blur widens every
//                edge (Gaussian σ 1 px: 5–9 px, σ 2 px: 7–12 px). Chosen over variance of the Laplacian, Tenengrad and
//                Crété-Roffet's re-blur ratio (SPIE 6492, 2007), which were tried on the same synthetic pictures (Mac
//                check): those depend on the scene's amount of texture and on sensor noise, so no one threshold tells a
//                blurred picture from a sharp one with little texture; edge width is in pixels and the same for a sharp
//                brick wall and a sharp landscape. A [1 4 6 4 1] smoothing along each line, and an edge threshold of at
//                least 4 × the median gradient (mostly noise), keep sensor noise from ending an edge early or counting.
//                Read on a small window (side × side samples) at the centre of the camera's own brightness (Y) plane at
//                its full live resolution: the shared 240 px grey copy is too small (a 0.5 m scene with the focus at
//                infinity blurs about 6 px of the 1504 px live frame, 1 px at 240 px: below what any measure sees there).
//                Every `step`-th pixel, step = the digital zoom's whole part, so a zoomed (upscaled) picture is not read
//                as blur. Twice a second with the ring's reading; no other per-frame work.
//              - FocusWarningWatch: when to show the warning. Only while the focus is fixed (locked: Scope's infinity, a
//                manual focus or a lock); a reading counts as blurred at a width ≥ showAt, or at relFactor × the best
//                (narrowest) of the last minute at the same zoom; 2 s of blurred readings show it, 2 s under hideAt clear
//                it; nothing when the picture has too little contrast or too few edges, when movement would blur it
//                anyway (expected motion blur ≥ 1.5 px) or while mounting. A tap hides it until it clears.
//              Pure (Foundation; the Y-plane window reader needs CoreVideo), so Tools/FocusWarning/FocusWarningCheck checks
//              the measure on synthetic sharp and blurred pictures and the watch's rules on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940)
// Created: 2027-01-01
//

import CoreVideo
import Foundation

enum FocusBlur {
    /// The window's side in samples (the centre of the live frame).
    static let side = 160
    /// Under this standard deviation (grey levels) the picture has too little contrast to judge (a wall, the sky).
    static let minContrast = 5.0
    /// Fewer edges than this: too little to judge.
    static let minEdges = 30
    /// An edge's gradient must be at least this share of the strongest (99th percentile) and this many levels.
    static let edgeShare = 0.3
    static let edgeFloor = 1.5
    /// … and this many times the median gradient (mostly sensor noise).
    static let noiseFactor = 4.0
    /// Longest edge counted (samples): wider than this is shading, not an edge.
    static let maxWidth = 40

    struct Reading: Equatable {
        /// The 25th-percentile edge width in window samples (live-frame px ÷ the zoom step); nil when too little to judge.
        var width: Double?
        var edges: Int
        /// Standard deviation of the window (grey levels).
        var contrast: Double
        /// Seconds (reference-date clock) and the zoom it was read at.
        var at: Double
        var zoom: Double
        /// Time the measure took (ms).
        var ms: Double
        /// The 10th and 50th percentile widths (samples), for the log.
        var p10: Double? = nil
        var p50: Double? = nil
    }

    /// The measure on a grey picture (rows top first, 0–255), in samples: the 25th-percentile edge width (nil when too little to
    /// judge), the number of edges and the contrast.
    static func measure(_ p: [UInt8], width w: Int, height h: Int) -> (width: Double?, edges: Int, contrast: Double) {
        let m = measureAll(p, width: w, height: h)
        return (m.width, m.edges, m.contrast)
    }

    /// measure, with the 10th and 50th percentile widths as well (for the log: how the widths spread).
    static func measureAll(_ p: [UInt8], width w: Int, height h: Int) -> (width: Double?, edges: Int, contrast: Double, p10: Int?, p50: Int?) {
        guard w >= 16, h >= 16, p.count >= w * h else { return (nil, 0, 0, nil, nil) }
        var sum = 0.0, sum2 = 0.0
        for v in p.prefix(w * h) { let d = Double(v); sum += d; sum2 += d * d }
        let count = Double(w * h)
        let contrast = max(0, sum2 / count - (sum / count) * (sum / count)).squareRoot()
        guard contrast >= minContrast else { return (nil, 0, contrast, nil, nil) }
        // Every second line across and down: the smoothed line and its gradient.
        var lines: [(s: [Double], g: [Double])] = []
        for dir in 0..<2 {
            let count = dir == 0 ? h : w, length = dir == 0 ? w : h
            for line in stride(from: 0, to: count, by: 2) {
                var row = [Double](repeating: 0, count: length)
                for i in 0..<length { row[i] = Double(dir == 0 ? p[line * w + i] : p[i * w + line]) }
                var s = row
                for i in 2..<(length - 2) { s[i] = (row[i - 2] + 4 * row[i - 1] + 6 * row[i] + 4 * row[i + 1] + row[i + 2]) / 16 }
                var g = [Double](repeating: 0, count: length)
                for i in 1..<(length - 1) { g[i] = (s[i + 1] - s[i - 1]) / 2 }
                lines.append((s, g))
            }
        }
        // The strongest gradients (99th percentile) set the edge threshold, so a blurred picture's softer edges still count.
        // Percentiles from a histogram of quarter levels (no sort of every gradient).
        var hist = [Int](repeating: 0, count: 1024)
        var total = 0
        for (_, g) in lines { for v in g { hist[min(1023, Int(abs(v) * 4))] += 1; total += 1 } }
        func percentile(_ q: Double) -> Double {
            let target = Int(Double(total) * q)
            var seen = 0
            for (i, c) in hist.enumerated() { seen += c; if seen > target { return Double(i) / 4 } }
            return 255
        }
        let p99 = percentile(0.99)
        // … but always well above the noise: most of a picture is not an edge, so the median gradient is mostly noise.
        let median = percentile(0.5)
        let threshold = max(edgeFloor, edgeShare * p99, noiseFactor * median)
        var widths: [Int] = []
        for (s, g) in lines {
            let length = s.count
            for i in 2..<(length - 2) {
                let a = abs(g[i])
                guard a >= threshold, a >= abs(g[i - 1]), a > abs(g[i + 1]) else { continue }
                let up = g[i] > 0
                var l = i, r = i
                while l > 0, up ? s[l - 1] < s[l] : s[l - 1] > s[l] { l -= 1 }
                while r < length - 1, up ? s[r + 1] > s[r] : s[r + 1] < s[r] { r += 1 }
                // Only edges whole inside the window, and not a slow shading.
                if l > 0 && r < length - 1 && r - l <= maxWidth { widths.append(r - l) }
            }
        }
        guard widths.count >= minEdges else { return (nil, widths.count, contrast, nil, nil) }
        widths.sort()
        return (Double(widths[Int(Double(widths.count) * widthPercentile)]), widths.count, contrast,
                widths[widths.count / 10], widths[widths.count / 2])
    }

    /// The reading is this percentile of the edge widths, not the median: a sharp scene also has soft edges (shading, a
    /// background out of the depth of field), and its sharpest edges are what blur widens (iPhone 12 desk 2027-01-01: the
    /// median read 16 px in autofocus and 23 px at infinity; Design/Focus-Warning.md).
    static let widthPercentile = 0.25

    /// The sampling step for a digital zoom: its whole part (at 2× every 2nd pixel), so an upscaled picture is read at
    /// about the sensor's own detail.
    static func step(zoom: Double) -> Int { max(1, Int(zoom.rounded(.down))) }

    /// The centre window of the Y plane (the sensor's layout; across and down are both measured, so the turn to upright
    /// does not matter): side × side samples, every `step`-th pixel. Nil for a frame that is not 4:2:0 YCbCr or too small.
    static func window(_ pb: CVPixelBuffer, step: Int) -> [UInt8]? {
        let format = CVPixelBufferGetPixelFormatType(pb)
        guard format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              CVPixelBufferIsPlanar(pb) else { return nil }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return nil }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        let row = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        let span = side * step
        guard w >= span, h >= span else { return nil }
        let x0 = (w - span) / 2, y0 = (h - span) / 2
        let src = base.assumingMemoryBound(to: UInt8.self)
        var out = [UInt8](repeating: 0, count: side * side)
        for y in 0..<side {
            let r = src + (y0 + y * step) * row + x0
            for x in 0..<side { out[y * side + x] = r[x * step] }
        }
        return out
    }

    /// One reading of a live frame (frame queue): the window at the zoom's step, measured; widths in live-frame px.
    static func read(_ pb: CVPixelBuffer, zoom: Double, at: Double) -> Reading? {
        let t0 = CFAbsoluteTimeGetCurrent()
        let k = step(zoom: zoom)
        guard let win = window(pb, step: k) else { return nil }
        let m = measureAll(win, width: side, height: side)
        // In window samples (live-frame px ÷ the zoom step): the same for a sharp picture at any zoom (iPhone 12 desk,
        // autofocus: 5 samples at 2×; Design/Focus-Warning.md).
        return Reading(width: m.width, edges: m.edges, contrast: m.contrast, at: at, zoom: zoom,
                       ms: (CFAbsoluteTimeGetCurrent() - t0) * 1000, p10: m.p10.map(Double.init), p50: m.p50.map(Double.init))
    }
}

/// What the camera phone and the remote show while the warning is on (RemoteState.focusWarning).
struct FocusWarningInfo: Codable, Equatable {
    /// The edge width that showed it (samples).
    var width: Double
    /// Scope mode (focus fixed at infinity) rather than a manual focus or a lock: the second line says which.
    var scope: Bool
    /// Seconds (reference-date clock) when it appeared: a new episode on the remote, and the haptic once per episode.
    var since: Double
}

struct FocusWarningWatch {
    /// A reading this wide (samples) or wider is blurred. iPhone 12 on a desk (2027-01-01 22:1x): autofocus 5 samples
    /// (p10 4, p50 8), focus at infinity 20 at 1× and 20–21 at 2.1×; synthetic pictures: sharp 5, Gaussian σ 3 px 11–13
    /// (FocusWarningCheck; Design/Focus-Warning.md has the tables).
    static let showAt = 11.0
    /// The warning clears only under this (hysteresis).
    static let hideAt = 8.0
    /// … or this many times the best (narrowest) reading of the last minute at the same zoom (and at least hideAt).
    static let relFactor = 1.6
    static let bestWindow = 60.0
    /// Blurred (or clear) for this long before it shows (or clears).
    static let holdSeconds = 2.0
    /// Movement blur over this (photo px, SmartSuggestions.blurLimit) explains a soft picture: no focus judgement.
    static let motionLimit = 1.5

    struct Inputs: Equatable {
        var reading: FocusBlur.Reading?
        /// The focus is locked (Scope's infinity, a manual focus or a lock).
        var focusFixed: Bool
        var scope: Bool
        var mounting = false
        /// Expected motion blur in one exposure (photo px); nil when the picture can't be measured.
        var motionBlurPx: Double?
    }

    enum Event: Equatable {
        case shown(FocusWarningInfo, detail: String)
        case cleared(after: Double, why: String)
    }

    private(set) var shown: FocusWarningInfo?
    /// Hidden by a tap until it clears.
    private(set) var dismissed = false
    private(set) var blurredSince: Double?
    private(set) var clearSince: Double?
    private var best: [(at: Double, width: Double, zoom: Double)] = []
    private var lastReadingAt: Double?

    /// The latest reading was judged blurred (the photo's record says "Out of focus" while true), and its width.
    private(set) var judgedBlurred = false
    private(set) var latestWidth: Double?

    /// Whether one reading is blurred: absolute, or relative to the best of the last minute at the same zoom.
    static func blurred(_ width: Double, best: Double?, showing: Bool) -> Bool {
        let abs = showing ? width >= hideAt : width >= showAt
        let rel = best.map { width >= max(hideAt, $0 * relFactor) } ?? false
        return abs || rel
    }

    /// One step (twice a second). Returns what to log.
    mutating func step(now: Double, _ s: Inputs) -> [Event] {
        var events: [Event] = []
        func clear(_ why: String) {
            if let on = shown { events.append(.cleared(after: now - on.since, why: why)) }
            shown = nil; dismissed = false; blurredSince = nil; clearSince = nil; judgedBlurred = false
        }
        guard s.focusFixed else { clear("focus no longer fixed"); best.removeAll(); latestWidth = nil; return events }
        guard !s.mounting else { clear("mounting"); return events }
        // Only a fresh reading counts (the ring's reading is twice a second; a stale one is ignored after 1.5 s).
        guard let r = s.reading, now - r.at <= 1.5 else { return events }
        guard r.at != lastReadingAt else { return events }
        lastReadingAt = r.at
        latestWidth = r.width
        guard let width = r.width else { clear("too little contrast or too few edges to judge"); return events }
        if let m = s.motionBlurPx, m >= Self.motionLimit { clear(String(format: "movement blur %.1f px", m)); return events }
        best.removeAll { now - $0.at > Self.bestWindow || abs($0.zoom / r.zoom - 1) > 0.02 }
        let bestWidth = best.map(\.width).min()
        best.append((now, width, r.zoom))
        let isBlurred = Self.blurred(width, best: bestWidth, showing: shown != nil)
        judgedBlurred = isBlurred
        if isBlurred {
            clearSince = nil
            if blurredSince == nil { blurredSince = now }
            if shown == nil, let since = blurredSince, now - since >= Self.holdSeconds - 1e-9 {
                let info = FocusWarningInfo(width: width, scope: s.scope, since: now)
                shown = info
                events.append(.shown(info, detail: String(format: "edge width %.0f samples (shows at %.0f%@), %d edges, contrast %.0f, zoom %.1f×, %@",
                                                          width, Self.showAt,
                                                          bestWidth.map { String(format: ", best of the last minute %.1f", $0) } ?? "",
                                                          r.edges, r.contrast, r.zoom, s.scope ? "Scope, focus fixed at infinity" : "focus locked")))
            }
        } else {
            blurredSince = nil
            if shown != nil {
                if clearSince == nil { clearSince = now }
                if let since = clearSince, now - since >= Self.holdSeconds - 1e-9 {
                    clear(String(format: "sharp again (edge width %.0f under %.0f)", width, Self.hideAt))
                }
            }
        }
        return events
    }

    /// A tap on the warning: hidden until it clears. Returns false when none is shown.
    mutating func dismiss() -> Bool {
        guard shown != nil, !dismissed else { return false }
        dismissed = true
        return true
    }

    /// What the screens show: the warning unless it was tapped away.
    var visible: FocusWarningInfo? { dismissed ? nil : shown }
}
