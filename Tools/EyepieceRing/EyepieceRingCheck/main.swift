//
// File: Tools/EyepieceRing/EyepieceRingCheck/main.swift
// Description: Checks the eyepiece ring finder (DigiScope/EyepieceRing.swift) on a Mac with drawn frames: a centred
//              circle is found with its size; an off-centre circle is found where it is (operator: "it may not be
//              exactly on center"); the zoom that crops the ring leaves every corner inside the circle and an
//              off-centre circle needs more; no ring in a plain or textured picture; a dark subject (night) is not a
//              ring; a soft (blurred) edge still fits; the metering correction darkens when the black edge made the
//              phone brighten, and is 0 when there is no edge.
//              On-scope test 2026-12-25: a 60× circle cut by the frame is found from its arcs (fit ×1.9–2.2, corners
//              inside with the 4% margin), also with vignetting, noise and a dark branch (54 variations); too little
//              arc, a disc at the frame's side, plain, Moon and lamp give none; zoom mapping; a frame read with a stale
//              zoom; RingKeeper keeps the ring past the fit zoom and drops it when handled, after 10 min, or when the
//              whole circle should be in view. Follow-ups (on-scope 10:27–10:30): a kept ring is dropped after 3 s at
//              one zoom without a find while enough of it should be in view, and when found again moved over 0.05,
//              but stays at the fit zoom; the hint names where the black is and the control. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/EyepieceRingCheck Tools/EyepieceRing/EyepieceRingCheck/main.swift \
//                     DigiScope/EyepieceRing.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): on-scope cases
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis): Taubin fit bias and cost
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): typed reasons (daylight noDarkEdge, a cut circle partialArc, a circle
//               filling the frame noDarkEdge: the No telescope zoom limit; only two kinds say no telescope)
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

let w = 160, h = 120
/// A frame with a bright, slightly textured circle (centre cx, cy in px, radius r) on black, edge softened over `soft` px.
func ring(cx: Double, cy: Double, r: Double, inside: Double = 150, outside: Double = 6, soft: Double = 1.5) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: w * h)
    for y in 0..<h { for x in 0..<w {
        let d = hypot(Double(x) - cx, Double(y) - cy)
        let t = max(0, min(1, (r - d) / soft + 0.5))
        let texture = 20 * sin(Double(x) * 0.7) * cos(Double(y) * 0.5)
        p[y * w + x] = UInt8(max(0, min(255, outside + t * (inside + texture - outside))))
    } }
    return p
}
func describe(_ r: EyepieceRing.Result) -> String {
    switch r {
    case .none(let why): return "none (\(why))"
    case .ring(let g): return String(format: "ring centre %.3f,%.3f radius %.3f fit ×%.2f inside %.0f frame %.0f", g.centreX, g.centreY, g.radius, g.fitFactor, g.insideMean, g.frameMean)
    }
}

// Centred circle, radius 55 px of a 120 px high frame.
if case .ring(let g) = EyepieceRing.find(luma: ring(cx: 80, cy: 60, r: 55), width: w, height: h) {
    check("centred circle found at the centre", abs(g.centreX - 0.5) < 0.02 && abs(g.centreY - 0.5) < 0.02, describe(.ring(g)))
    check("its radius measured", abs(g.radius - 55.0 / 120) < 0.02, describe(.ring(g)))
    check("a ring needs zoom to crop", g.fitFactor > 1.2, describe(.ring(g)))
    check("inside brighter than the whole frame", g.insideMean > g.frameMean + 20, describe(.ring(g)))
    check("metering correction darkens", EyepieceRing.meteringCorrection(insideMean: g.insideMean, frameMean: g.frameMean) < -0.3)
} else { check("centred circle found", false, describe(EyepieceRing.find(luma: ring(cx: 80, cy: 60, r: 55), width: w, height: h))) }

// Off-centre circle: found where it is, and needs more zoom than the same circle centred.
let off = EyepieceRing.find(luma: ring(cx: 96, cy: 52, r: 55), width: w, height: h)
let centred = EyepieceRing.find(luma: ring(cx: 80, cy: 60, r: 55), width: w, height: h)
if case .ring(let g) = off, case .ring(let c) = centred {
    check("off-centre circle found where it is", abs(g.centreX - 96.0 / 160) < 0.02 && abs(g.centreY - 52.0 / 120) < 0.02, describe(off))
    check("off-centre needs more zoom than centred", g.fitFactor > c.fitFactor + 0.1, "\(g.fitFactor) vs \(c.fitFactor)")
    check("its offset reported (right and up)", g.offsetX > 0.1 && g.offsetY < -0.03, String(format: "%.3f,%.3f", g.offsetX, g.offsetY))
} else { check("off-centre circle found", false, describe(off)) }

// The fit zoom really crops inside the circle: every corner of the cropped frame inside it.
for (cx, cy, r) in [(80.0, 60.0, 55.0), (96.0, 52.0, 55.0), (70.0, 66.0, 70.0)] {
    let z = EyepieceRing.fitFactor(centreX: cx, centreY: cy, radius: r, width: Double(w), height: Double(h))
    let hw = Double(w) / (2 * z), hh = Double(h) / (2 * z)
    let worst = [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)].map { hypot(80 + $0.0 * hw - cx, 60 + $0.1 * hh - cy) }.max()!
    check(String(format: "fit ×%.2f keeps every corner inside the circle (%.0f,%.0f r%.0f)", z, cx, cy, r), worst <= r, "\(worst) > \(r)")
    let z2 = z * 0.97, hw2 = Double(w) / (2 * z2), hh2 = Double(h) / (2 * z2)
    let worst2 = [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)].map { hypot(80 + $0.0 * hw2 - cx, 60 + $0.1 * hh2 - cy) }.max()!
    check("and 3% less zoom would not", worst2 > r * (1 - EyepieceRing.edgeMargin) - 0.5, "\(worst2)")
}

// A big circle that already covers the frame: no zoom needed.
check("circle larger than the frame needs no zoom", EyepieceRing.fitFactor(centreX: 80, centreY: 60, radius: 120, width: Double(w), height: Double(h)) == 1)

// No ring: an evenly textured picture.
var plain = [UInt8](repeating: 0, count: w * h)
for y in 0..<h { for x in 0..<w { plain[y * w + x] = UInt8(110 + 40 * sin(Double(x) * 0.3) * cos(Double(y) * 0.2)) } }
if case .ring = EyepieceRing.find(luma: plain, width: w, height: h) { check("plain picture: no ring", false, "ring reported") } else { check("plain picture: no ring", true) }

// A dark night scene with a few lights: not a ring.
var night = [UInt8](repeating: 4, count: w * h)
for (x, y) in [(20, 30), (90, 80), (140, 20), (60, 100)] { for dy in -2...2 { for dx in -2...2 { night[(y + dy) * w + x + dx] = 240 } } }
if case .ring = EyepieceRing.find(luma: night, width: w, height: h) { check("night scene: no ring", false, "ring reported") } else { check("night scene: no ring", true) }

// The Moon: a small bright disc on black, inside a wider ring. The bright area is too small to be the image circle.
if case .ring = EyepieceRing.find(luma: ring(cx: 80, cy: 60, r: 14, inside: 230, outside: 3), width: w, height: h) {
    check("the Moon alone is not taken for the image circle", false, "ring reported")
} else { check("the Moon alone is not taken for the image circle", true) }

// A soft edge (out of focus ring, 8 px blur) still fits.
if case .ring(let g) = EyepieceRing.find(luma: ring(cx: 78, cy: 62, r: 50, soft: 8), width: w, height: h) {
    check("soft edge still fitted", abs(g.radius - 50.0 / 120) < 0.04, describe(.ring(g)))
} else { check("soft edge still fitted", false, describe(EyepieceRing.find(luma: ring(cx: 78, cy: 62, r: 50, soft: 8), width: w, height: h))) }

// Indoors without a scope (iPhone 12, 2026-12-19, false rings in a dark room): a bright window in a dark room, a lamp,
// and a dim room with a small bright patch are not rings.
var window = [UInt8](repeating: 10, count: w * h)
for y in 20..<70 { for x in 90..<140 { window[y * w + x] = 200 } }
if case .ring = EyepieceRing.find(luma: window, width: w, height: h) { check("bright window in a dark room: no ring", false, describe(EyepieceRing.find(luma: window, width: w, height: h))) } else { check("bright window in a dark room: no ring", true) }
var lamp = [UInt8](repeating: 12, count: w * h)
for y in 0..<h { for x in 0..<w { let d = hypot(Double(x) - 110, Double(y) - 40); if d < 30 { lamp[y * w + x] = UInt8(max(12, 240 - d * 6)) } } }
if case .ring = EyepieceRing.find(luma: lamp, width: w, height: h) { check("a lamp's glow: no ring", false, describe(EyepieceRing.find(luma: lamp, width: w, height: h))) } else { check("a lamp's glow: no ring", true) }
var dim = [UInt8](repeating: 22, count: w * h)
for y in 0..<h { for x in 0..<w { dim[y * w + x] = UInt8(20 + 12 * sin(Double(x) * 0.2) * cos(Double(y) * 0.15) + (x > 100 && y < 40 ? 60 : 0)) } }
if case .ring = EyepieceRing.find(luma: dim, width: w, height: h) { check("dim room with a bright corner: no ring", false, describe(EyepieceRing.find(luma: dim, width: w, height: h))) } else { check("dim room with a bright corner: no ring", true) }
// A small eyepiece circle (radius a fifth of the height) is still a ring.
if case .ring = EyepieceRing.find(luma: ring(cx: 80, cy: 60, r: 26), width: w, height: h) { check("small but real circle still found", true) } else { check("small but real circle still found", false, describe(EyepieceRing.find(luma: ring(cx: 80, cy: 60, r: 26), width: w, height: h))) }

check("no correction without a difference", EyepieceRing.meteringCorrection(insideMean: 100, frameMean: 100) == 0)
check("correction limited to -3 EV", EyepieceRing.meteringCorrection(insideMean: 250, frameMean: 5) == -3)

// ---- On-scope test 2026-12-25 (iPhone 12, build 9ec3895): partial circles, zoom, kept ring -------------------------
// The iPhone reads a portrait frame: 120 × 160 px.
let pw = 120, ph = 160
/// A portrait frame like the scope's: vignetting to the rim, noise, an optional dark branch across the picture.
func scopeFrame(cx: Double, cy: Double, r: Double, branch: Bool = false, seed start: UInt64 = 7) -> [UInt8] {
    var seed = start
    func rnd() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
    var p = [UInt8](repeating: 0, count: pw * ph)
    for y in 0..<ph { for x in 0..<pw {
        let d = hypot(Double(x) - cx, Double(y) - cy)
        let t = max(0, min(1, (r - d) / 4 + 0.5))
        var inside = 170 * (1 - 0.45 * pow(d / r, 2)) + 25 * sin(Double(x) * 0.3 + Double(y) * 0.11)
        if branch && abs(Double(y) - (0.3 * Double(x) + 70)) < 4 { inside = 25 }
        p[y * pw + x] = UInt8(max(0, min(255, 8 + t * (inside - 8) + (rnd() - 0.5) * 12)))
    } }
    return p
}
func portrait(_ cx: Double, _ cy: Double, _ r: Double, inside: Double = 150) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: pw * ph)
    for y in 0..<ph { for x in 0..<pw {
        let t = max(0, min(1, (r - hypot(Double(x) - cx, Double(y) - cy)) / 1.5 + 0.5))
        p[y * pw + x] = UInt8(max(0, min(255, 6 + t * (inside + 20 * sin(Double(x) * 0.7) * cos(Double(y) * 0.5) - 6))))
    } }
    return p
}

// 60×: radius 0.42 of the height, 0.10 below the centre: the frame's sides and bottom cut the circle. Measured on the
// scope at zoom 1: radius 0.40–0.42, offset +0.08…+0.11, fit 2.0–2.1 when it was found.
let sixty = EyepieceRing.find(luma: portrait(60, 96, 0.42 * 160), width: pw, height: ph)
if case .ring(let g) = sixty {
    check("60× cut circle found from its arcs", abs(g.radius - 0.42) < 0.02 && abs(g.offsetY - 0.10) < 0.02, describe(sixty))
    check("60× fit ×1.9–2.2 (measured on the scope ×2.0–2.1)", (1.9...2.2).contains(g.fitFactor), describe(sixty))
    check("60× arc under 360° and at least 150°", g.arcDegrees < 360 && g.arcDegrees >= EyepieceRing.minArcDegrees, "\(g.arcDegrees)°")
    // Fit still crops the ring: every corner of the zoomed frame inside the circle, with the 4% margin.
    let z = g.fitFactor, hw = Double(pw) / (2 * z), hh = Double(ph) / (2 * z)
    let cx = g.centreX * Double(pw), cy = g.centreY * Double(ph), r = g.radius * Double(ph)
    let worst = [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)].map { hypot(60 + $0.0 * hw - cx, 80 + $0.1 * hh - cy) }.max()!
    check("60× fit keeps every corner inside the circle less the 4% margin", worst <= r * (1 - EyepieceRing.edgeMargin) + 0.01, "\(worst) vs \(r)")
} else { check("60× cut circle found from its arcs", false, describe(sixty)) }

// The same with vignetting, noise and a dark branch across the picture: 54 variations (radius 0.40–0.42, offset
// 0.08–0.11, ±0.02 sideways, with and without the branch). Up to 2026-12-24 half were "none" (the branch was taken
// for the edge).
var foundNoisy = 0, noisyFits: [Double] = []
for r in [0.40, 0.41, 0.42] { for oy in [0.08, 0.10, 0.11] { for ox in [-0.02, 0.0, 0.02] { for b in [false, true] {
    if case .ring(let g) = EyepieceRing.find(luma: scopeFrame(cx: 60 + ox * 160, cy: 160 * (0.5 + oy), r: r * 160, branch: b), width: pw, height: ph) {
        foundNoisy += 1; noisyFits.append(g.fitFactor)
    }
} } } }
check("60× with vignetting, noise and a branch: found in all 54", foundNoisy == 54, "\(foundNoisy) of 54")
check("their fit ×1.8–2.4", (noisyFits.min() ?? 0) >= 1.8 && (noisyFits.max() ?? 99) <= 2.4, "\(noisyFits.min() ?? 0)–\(noisyFits.max() ?? 0)")
// 20×: the whole circle, with the branch: still found at its size.
let twenty = EyepieceRing.find(luma: scopeFrame(cx: 64, cy: 80, r: 0.28 * 160, branch: true), width: pw, height: ph)
if case .ring(let g) = twenty {
    check("20× whole circle with a branch across it found at its size", abs(g.radius - 0.28) < 0.02 && g.arcDegrees >= 300, describe(twenty))
} else { check("20× whole circle with a branch across it found", false, describe(twenty)) }

// Too little of the circle: a circle as tall as the frame, cut on all four sides, gives none (its radius could not be
// trusted); a bright disc at the frame's side (a lamp half in view) gives none; the plain picture and the Moon stay none.
let tooBig = EyepieceRing.find(luma: portrait(60, 96, 0.55 * 160), width: pw, height: ph)
if case .none(let why) = tooBig { check("circle cut on every side: none", why.text.contains("of the circle's edge seen") || why.text.contains("corners"), why.text) }
else { check("circle cut on every side: none", false, describe(tooBig)) }
let sideLamp = EyepieceRing.find(luma: portrait(115, 60, 0.35 * 160, inside: 220), width: pw, height: ph)
if case .ring = sideLamp { check("bright disc at the frame's side: none", false, describe(sideLamp)) } else { check("bright disc at the frame's side: none", true) }
var plainP = [UInt8](repeating: 0, count: pw * ph)
for y in 0..<ph { for x in 0..<pw { plainP[y * pw + x] = UInt8(110 + 40 * sin(Double(x) * 0.3) * cos(Double(y) * 0.2)) } }
if case .ring = EyepieceRing.find(luma: plainP, width: pw, height: ph) { check("plain portrait picture: none", false) } else { check("plain portrait picture: none", true) }
if case .ring = EyepieceRing.find(luma: portrait(60, 80, 16, inside: 230), width: pw, height: ph) { check("the Moon alone (portrait): none", false) } else { check("the Moon alone (portrait): none", true) }
var lampP = [UInt8](repeating: 12, count: pw * ph)
for y in 0..<ph { for x in 0..<pw { let d = hypot(Double(x) - 90, Double(y) - 40); if d < 30 { lampP[y * pw + x] = UInt8(max(12, 240 - d * 6)) } } }
if case .ring = EyepieceRing.find(luma: lampP, width: pw, height: ph) { check("a lamp's glow (portrait): none", false) } else { check("a lamp's glow (portrait): none", true) }

// Zoom: a ring seen at zoom 1 in zoom-1 terms maps to a frame at zoom z by scaling about the centre; normalising undoes it.
let seen20: EyepieceRing.Ring = { if case .ring(let g) = EyepieceRing.find(luma: portrait(64, 80, 0.28 * 160), width: pw, height: ph) { return g }; fatalError("20× ring") }()
let at2 = EyepieceRing.mapToZoom(seen20, zoom: 2.0)
check("mapped to zoom 2: radius doubles", abs(at2.radius - 2 * seen20.radius) < 1e-9)
check("mapped to zoom 2 and back: the same circle", abs(EyepieceRing.normalize(at2, frameZoom: 2).centreX - seen20.centreX) < 1e-9
      && abs(EyepieceRing.normalize(at2, frameZoom: 2).radius - seen20.radius) < 1e-9)
check("fit from zoom 2 is the rest of the way (×fit/2)", abs(at2.fitFactor - seen20.fitFactor / 2) < 0.02, "\(at2.fitFactor) vs \(seen20.fitFactor / 2)")
check("whole circle in view at zoom 1, not at zoom 3", EyepieceRing.wholeInView(seen20) && !EyepieceRing.wholeInView(EyepieceRing.mapToZoom(seen20, zoom: 3)))

// Stale frame (on-scope 09:15:14: a frame still taken at 1.5 read as if at 2.0, fit 3.4 instead of 2.6): the zoom-1 fit
// from a frame read with the wrong zoom is wrong, so frames are read only once the zoom has settled.
let takenAt15 = EyepieceRing.mapToZoom(seen20, zoom: 1.5)
let right = EyepieceRing.normalize(takenAt15, frameZoom: 1.5).fitFactor, wrong = EyepieceRing.normalize(takenAt15, frameZoom: 2.0).fitFactor
check("a frame read with its own zoom gives the zoom-1 fit", abs(right - seen20.fitFactor) < 0.02, "\(right) vs \(seen20.fitFactor)")
check("read with the newer zoom it would be wrong by over 20%", wrong > seen20.fitFactor * 1.2, "\(wrong)")
check("frame taken 0.05 s after a zoom change: not read", !EyepieceRing.zoomSettled(frameTime: 10.05, changedAt: 10, ramping: false))
check("frame taken 0.2 s after: read", EyepieceRing.zoomSettled(frameTime: 10.2, changedAt: 10, ramping: false))
check("zoom still moving: not read", !EyepieceRing.zoomSettled(frameTime: 20, changedAt: 10, ramping: true))

// Kept ring (on-scope: at 20× Fit went 1.0 → 2.74, then "none (edges do not lie on a circle)", correction back to 0).
var keeper = RingKeeper()
var watch = RingWatch()
let f1 = portrait(64, 80, 0.28 * 160)
let k1 = keeper.next(.ring(seen20), frameZoom: 1, now: 0, rotation: 0, luma: f1, width: pw, height: ph)
_ = watch.measured(k1.result, frame: k1.frame, frameZoom: 1, maxZoom: 10, autoExposure: true)
let fitAt1 = watch.published?.fitFactor ?? 0
// At the fit zoom the frame is nearly all picture: the finder sees no ring.
let zoomed = EyepieceRing.mapToZoom(seen20, zoom: fitAt1)
let fz = portrait(zoomed.centreX * Double(pw), zoomed.centreY * Double(ph), zoomed.radius * Double(ph))
let foundZoomed = EyepieceRing.find(luma: fz, width: pw, height: ph)
if case .ring = foundZoomed { check("at the fit zoom the finder sees no ring (as on the scope)", false, describe(foundZoomed)) }
let k2 = keeper.next(foundZoomed, frameZoom: fitAt1, now: 1, rotation: 0.1, luma: fz, width: pw, height: ph)
check("kept ring used at the fit zoom", k2.usedKept, "\(k2.lines)")
check("logged 'kept from zoom 1.0, mapped to …'", k2.lines.contains { $0.hasPrefix("eyepiece ring: kept from zoom 1.0, mapped to") }, "\(k2.lines)")
let o2 = watch.measured(k2.result, frame: k2.frame, frameZoom: fitAt1, maxZoom: 10, autoExposure: true)
check("Fit from the fit zoom sets the same zoom", abs(EyepieceRing.fitZoom(watch.published!, maxZoom: 10) - fitAt1) < 0.01,
      "\(watch.published.map { EyepieceRing.fitZoom($0, maxZoom: 10) } ?? 0) vs \(fitAt1)")
check("ring stays published (no 'none' at the fit zoom)", !o2.lines.contains { $0.contains("none (") }, "\(o2.lines)")
// Half way (zoom 2): only arcs of the circle in view, a little black in the corners: the correction follows the image
// and the frame measured with the kept circle, never "no ring" (the on-scope defect).
var keeperHalf = RingKeeper(), watchHalf = RingWatch()
let kh1 = keeperHalf.next(.ring(seen20), frameZoom: 1, now: 0, rotation: 0, luma: f1, width: pw, height: ph)
let oh1 = watchHalf.measured(kh1.result, frame: kh1.frame, frameZoom: 1, maxZoom: 10, autoExposure: true)
let half = EyepieceRing.mapToZoom(seen20, zoom: 2.0)
let fh = portrait(half.centreX * Double(pw), half.centreY * Double(ph), half.radius * Double(ph))
let foundHalf = EyepieceRing.find(luma: fh, width: pw, height: ph)
let kh2 = keeperHalf.next(foundHalf, frameZoom: 2.0, now: 1, rotation: 0, luma: fh, width: pw, height: ph)
let oh2 = watchHalf.measured(kh2.result, frame: kh2.frame, frameZoom: 2.0, maxZoom: 10, autoExposure: true)
check("at zoom 2 a ring is still read (found or kept)", watchHalf.published != nil, describe(foundHalf))
let expectedHalf = EyepieceRing.tenth(EyepieceRing.meteringCorrection(insideMean: kh2.frame?.insideMean ?? 0, frameMean: kh2.frame?.frameMean ?? 0))
check("at zoom 2 the metering correction is measured with the circle (not dropped for 'no ring')",
      kh2.frame != nil && abs(watchHalf.bias - expectedHalf) < 0.15 && !oh2.lines.contains { $0.contains("; no ring") },
      "bias \(watchHalf.bias) vs \(expectedHalf), was \(oh1.lines), now \(oh2.lines)")
check("at the fit zoom no black is left, so the correction goes to 0 for that reason (image = whole frame)",
      watch.bias == 0 && o2.lines.contains { $0.contains("image 150, whole frame 150") }, "\(o2.lines)")
let k3 = keeper.next(foundZoomed, frameZoom: fitAt1, now: 2, rotation: 2.0, luma: fz, width: pw, height: ph)
check("phone handled (2 rad/s): kept ring dropped and logged", !k3.usedKept && k3.lines.contains { $0.contains("kept ring dropped (phone moved") }, "\(k3.lines)")
var keeper2 = RingKeeper()
_ = keeper2.next(.ring(seen20), frameZoom: 1, now: 0, rotation: 0, luma: f1, width: pw, height: ph)
let k4 = keeper2.next(foundZoomed, frameZoom: fitAt1, now: 601, rotation: 0, luma: fz, width: pw, height: ph)
check("after 10 min without a sighting: dropped", !k4.usedKept && k4.lines.contains { $0.contains("not seen whole for 600 s") }, "\(k4.lines)")
var keeper3 = RingKeeper()
_ = keeper3.next(.ring(seen20), frameZoom: 1, now: 0, rotation: 0, luma: f1, width: pw, height: ph)
// Whole circle should be in view but none is found: kept for lostAfter (3 s), then dropped (build 13: an immediate drop on
// one missed frame made the metering correction flap between -0.8 and 0 EV twice a second).
let k5a = keeper3.next(.none("bright area too small"), frameZoom: 1, now: 1, rotation: 0, luma: plainP, width: pw, height: ph)
check("whole circle should be in view, one frame missed: kept, logged once [RING_BRIDGED]",
      k5a.usedKept && k5a.lines.contains { $0.contains("[RING_BRIDGED]") }, "\(k5a.lines)")
let k5 = keeper3.next(.none("bright area too small"), frameZoom: 1, now: 4.1, rotation: 0, luma: plainP, width: pw, height: ph)
check("whole circle should be in view but none is found for 3 s: dropped",
      !k5.usedKept && k5.lines.contains { $0.contains("the whole circle would be in view at zoom 1.0 but none is seen for 3 s") }, "\(k5.lines)")
// The iPhone 12 scene of run 19:51: found in one frame, missed in the next, for 10 s. The kept ring bridges the misses,
// so the metering correction holds instead of switching every frame.
do {
    var kf = RingKeeper(), wf = RingWatch()
    var corrections: [Double] = [], drops = 0
    var t = 0.0
    while t < 10 {
        let found: EyepieceRing.Result = Int(t * 2) % 2 == 0 ? .ring(seen20) : .none("only 130° of the circle's edge seen (needs 150°)")
        let r = kf.next(found, frameZoom: 1, now: t, rotation: 0, luma: f1, width: pw, height: ph)
        drops += r.lines.filter { $0.contains("dropped") }.count
        _ = wf.measured(r.result, frame: r.frame, frameZoom: 1, maxZoom: 10, autoExposure: true)
        corrections.append(wf.bias)
        t += 0.5
    }
    let changes = zip(corrections, corrections.dropFirst()).filter { abs($0 - $1) >= 0.15 }.count
    check("ring found every other frame for 10 s: never dropped, metering correction steady",
          drops == 0 && changes == 0, "drops \(drops), corrections \(corrections)")
}
// The 60× log line names the cut.
var watch60 = RingWatch()
if case .ring(let g) = sixty {
    let o = watch60.measured(.ring(g), frame: g, frameZoom: 1, maxZoom: 10, autoExposure: true)
    check("60× log line names the cut", o.lines.contains { $0.contains("frame cuts the circle, edge seen over") }, "\(o.lines)")
}

// ---- Follow-up A (on-scope 10:29:03, 2504432 on the iPhone 12 at 60×): the phone turned slowly in the adapter, the
// finder found no circle and "kept from zoom 1.0, mapped to 1.0" went on with the old ring. ----------------------------
if case .ring(let g60) = sixty {
    var ka = RingKeeper(), wa = RingWatch()
    let r0 = ka.next(.ring(g60), frameZoom: 1, now: 0, rotation: 0, luma: portrait(60, 96, 0.42 * 160), width: pw, height: ph)
    _ = wa.measured(r0.result, frame: r0.frame, frameZoom: 1, maxZoom: 10, autoExposure: true)
    check("60× circle at zoom 1: enough of it in view for the finder", EyepieceRing.arcInView(EyepieceRing.mapToZoom(ka.kept!.ring1, zoom: 1)) >= 150)
    var t = 0.5, lastA = RingKeeper.Reading(result: .none(""), frame: nil, usedKept: false, lines: [])
    var usedUntil = 0.0
    while t <= 4.0 {
        lastA = ka.next(.none("edges do not lie on a circle"), frameZoom: 1, now: t, rotation: 0.2, luma: plainP, width: pw, height: ph)
        if lastA.usedKept { usedUntil = t }
        if !lastA.lines.filter({ $0.contains("dropped") }).isEmpty { break }
        t += 0.5
    }
    check("slow turn, nothing found at zoom 1: kept ring used for under 3.5 s, then dropped",
          usedUntil < 3.5 && lastA.lines.contains("eyepiece ring: kept ring dropped (not seen again for 3 s at zoom 1.0)"), "used until \(usedUntil), \(lastA.lines)")
    let oa = wa.measured(lastA.result, frame: lastA.frame, frameZoom: 1, maxZoom: 10, autoExposure: true)
    check("after the drop: nothing published (Fit says no ring), correction back to 0",
          wa.published == nil && wa.bias == 0 && oa.lines.contains { $0.hasSuffix("; no ring") }, "\(oa.lines)")
    // Found again at the same zoom with its centre moved more than 0.05: the move is logged and the new circle used.
    var kb = RingKeeper()
    _ = kb.next(.ring(g60), frameZoom: 1, now: 0, rotation: 0, luma: plainP, width: pw, height: ph)
    var movedRing = g60; movedRing.centreX += 0.1   // 0.075 of the height sideways
    let rb = kb.next(.ring(movedRing), frameZoom: 1, now: 1, rotation: 0, luma: plainP, width: pw, height: ph)
    check("found again at the same zoom, moved 0.075: drop logged, new circle kept",
          rb.lines.contains { $0.hasPrefix("eyepiece ring: kept ring dropped (circle moved 0.07") && $0.contains("at zoom 1.0") } && abs(kb.kept!.ring1.centreX - movedRing.centreX) < 1e-9, "\(rb.lines)")
    var smallMove = movedRing; smallMove.centreX += 0.02
    check("moved 0.015: no drop", kb.next(.ring(smallMove), frameZoom: 1, now: 2, rotation: 0, luma: plainP, width: pw, height: ph).lines.isEmpty)
    // The timer counts at one zoom: a zoom change starts it again.
    var kc = RingKeeper()
    _ = kc.next(.ring(g60), frameZoom: 1, now: 0, rotation: 0, luma: plainP, width: pw, height: ph)
    _ = kc.next(.none("x"), frameZoom: 1, now: 0.5, rotation: 0, luma: plainP, width: pw, height: ph)
    _ = kc.next(.none("x"), frameZoom: 1, now: 2.5, rotation: 0, luma: plainP, width: pw, height: ph)
    let rc = kc.next(.none("x"), frameZoom: 1.1, now: 4.0, rotation: 0, luma: plainP, width: pw, height: ph)
    check("zoom changed before 3 s: not dropped yet", rc.usedKept, "\(rc.lines)")
}
// At the fit zoom too little of the circle is in view: the kept ring stays however long nothing is found (fix 1).
var kd = RingKeeper()
_ = kd.next(.ring(seen20), frameZoom: 1, now: 0, rotation: 0, luma: f1, width: pw, height: ph)
var keptAtFit = true
for s in 1...20 { if !kd.next(foundZoomed, frameZoom: fitAt1, now: Double(s), rotation: 0, luma: fz, width: pw, height: ph).usedKept { keptAtFit = false } }
check("at the fit zoom the kept ring stays for 20 s (too little arc in view to expect a find)",
      keptAtFit && EyepieceRing.arcInView(EyepieceRing.mapToZoom(seen20, zoom: fitAt1)) < 150)

// ---- Follow-up B: hint in upright-screen directions, naming the control (operator's adapter, step 2.4) ----------------
check("circle right of centre: black on the left, turn anticlockwise",
      EyepieceRing.side(offsetX: 0.08, offsetY: 0.02) == .blackLeft
      && EyepieceRing.hintEnglish(.blackLeft) == "Black on the left: turn the phone a little anticlockwise")
check("circle left of centre: black on the right, turn clockwise",
      EyepieceRing.side(offsetX: -0.08, offsetY: 0) == .blackRight
      && EyepieceRing.hintEnglish(.blackRight) == "Black on the right: turn the phone a little clockwise")
check("circle low: black at the top, slide (no direction)", EyepieceRing.side(offsetX: 0.01, offsetY: 0.10) == .blackTop
      && EyepieceRing.hintEnglish(.blackTop) == "Black at the top: slide the phone in the adapter")
check("circle high: black at the bottom, slide", EyepieceRing.side(offsetX: 0, offsetY: -0.10) == .blackBottom
      && EyepieceRing.hintEnglish(.blackBottom) == "Black at the bottom: slide the phone in the adapter")
check("within 0.05: no hint", EyepieceRing.side(offsetX: 0.04, offsetY: -0.05) == nil)
if case .ring(let g60) = sixty { check("today's 60× circle (0.10 low): black at the top", EyepieceRing.side(offsetX: g60.offsetX, offsetY: g60.offsetY) == .blackTop) }

// ---- Taubin fit (research 2026-12-27, live analysis item 9): less pull towards small circles on partial arcs ----------
// Edge points on a 150° arc of a circle of radius 80 px, with 1 px of noise, 400 trials: the mean radius error of each fit.
var seedT: UInt64 = 12345
func noiseT() -> Double {
    seedT = seedT &* 6364136223846793005 &+ 1442695040888963407
    let u1 = max(1e-12, Double(seedT >> 11) / Double(1 << 53))
    seedT = seedT &* 6364136223846793005 &+ 1442695040888963407
    let u2 = Double(seedT >> 11) / Double(1 << 53)
    return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
}
var kasaBias = 0.0, taubinBias = 0.0, trials = 0
for _ in 0..<400 {
    var pts: [(Double, Double)] = []
    for k in 0..<22 {
        let a = (-75.0 + 150.0 * Double(k) / 21.0) * .pi / 180
        let rr = 80 + noiseT()
        pts.append((60 + rr * cos(a), 70 + rr * sin(a)))
    }
    guard let k = EyepieceRing.kasaFit(pts), let tb = EyepieceRing.taubinFit(pts) else { continue }
    kasaBias += k.2 - 80; taubinBias += tb.2 - 80; trials += 1
}
kasaBias /= Double(max(1, trials)); taubinBias /= Double(max(1, trials))
check("Taubin fit: radius bias on a 150° arc with 1 px noise smaller than Kåsa's (400 trials)",
      trials == 400 && abs(taubinBias) < abs(kasaBias), String(format: "Taubin %+.3f px, Kåsa %+.3f px", taubinBias, kasaBias))
print(String(format: "info: radius bias on a 150° arc, 1 px noise: Taubin %+.3f px, Kåsa %+.3f px", taubinBias, kasaBias))
let exact = (0..<36).map { k -> (Double, Double) in let a = Double(k) * 10 * .pi / 180; return (50 + 40 * cos(a), 45 + 40 * sin(a)) }
if let e = EyepieceRing.taubinFit(exact) {
    check("Taubin fit: an exact full circle is recovered", abs(e.0 - 50) < 1e-6 && abs(e.1 - 45) < 1e-6 && abs(e.2 - 40) < 1e-6, "\(e)")
} else { check("Taubin fit: an exact full circle is recovered", false, "nil") }
check("Taubin fit: fewer than 3 points gives nil", EyepieceRing.taubinFit([(0, 0), (1, 1)]) == nil)
let tStart = CFAbsoluteTimeGetCurrent()
var tSink = 0.0
for _ in 0..<10_000 { tSink += EyepieceRing.taubinFit(exact)?.2 ?? 0 }
let tMs = (CFAbsoluteTimeGetCurrent() - tStart) * 1000 / 10_000
let kStart = CFAbsoluteTimeGetCurrent()
for _ in 0..<10_000 { tSink += EyepieceRing.kasaFit(exact)?.2 ?? 0 }
let kMs = (CFAbsoluteTimeGetCurrent() - kStart) * 1000 / 10_000
print(String(format: "info: fit of 36 points: Taubin %.4f ms, Kåsa (before) %.4f ms (sink %.0f)", tMs, kMs, tSink))

// Typed reasons (operator 2027-01-01, "No telescope seen"): the suggestion reads the kind, never the text. Daylight with
// no scope (low contrast, no dark surround) says noDarkEdge; a circle cut on every side (a telescope zoomed in) says
// partialArc, which is not "no telescope"; a night frame (little bright) is not "no telescope" either.
func kind(_ r: EyepieceRing.Result) -> EyepieceRing.NoRing.Kind? { if case .none(let n) = r { return n.kind }; return nil }
func says(_ r: EyepieceRing.Result) -> Bool? { if case .none(let n) = r { return n.saysNoTelescope }; return nil }
var daylight = [UInt8](repeating: 0, count: pw * ph)
for y in 0..<ph { for x in 0..<pw { daylight[y * pw + x] = UInt8(140 + 30 * sin(Double(x) * 0.21) * cos(Double(y) * 0.17)) } }
let dayResult = EyepieceRing.find(luma: daylight, width: pw, height: ph)
let dayKind = kind(dayResult)
check("daylight, no scope: typed reason noDarkEdge, says no telescope", dayKind == .noDarkEdge && says(dayResult) == true, "\(String(describing: dayKind))")
let cutResult = EyepieceRing.find(luma: portrait(60, 80, 0.55 * 160), width: pw, height: ph)
let cutKind = kind(cutResult)
check("telescope zoomed in a little (circle radius 0.55, cut on every side, black surround): partialArc, not 'no telescope'",
      cutKind == .partialArc && says(cutResult) == false, "\(String(describing: cutKind))")
// A room's arc (device, desk 2027-01-01: partialArc with the dark side at 50–69 of 255) counts; a black one never.
check("partialArc with a dark side of 55 says no telescope; of 6 (black) does not",
      EyepieceRing.NoRing(.partialArc, "x", dark: 55).saysNoTelescope && !EyepieceRing.NoRing(.partialArc, "x", dark: 6).saysNoTelescope)
check("the desk's notOnCircle (53 of 58 readings at 1×) says no telescope", EyepieceRing.NoRing(.notOnCircle, "x").saysNoTelescope)
// Zoomed in further the circle fills the frame and the dark corners are too small to tell: that also reads "no dark
// edge", which is why the suggestion asks for zoom ≤ SmartSuggestions.noTelescopeMaxZoom (1.2×: the largest circle
// measured on the scope, radius 0.42 at 60×, is 0.50 there and is found whole).
let fillKind = kind(EyepieceRing.find(luma: portrait(60, 80, 0.7 * 160), width: pw, height: ph))
check("circle filling the frame (radius 0.7) reads noDarkEdge: the zoom limit is needed", fillKind == .noDarkEdge, "\(String(describing: fillKind))")
if case .ring = EyepieceRing.find(luma: portrait(60, 80, 0.50 * 160), width: pw, height: ph) {
    check("the 60× circle (0.42) at 1.2× (radius 0.50) is still found whole", true)
} else { check("the 60× circle (0.42) at 1.2× (radius 0.50) is still found whole", false) }
let nightResult = EyepieceRing.find(luma: portrait(60, 80, 16, inside: 230), width: pw, height: ph)
check("night (the Moon alone): not 'no telescope'", kind(nightResult) != nil && says(nightResult) == false, "\(String(describing: kind(nightResult)))")
check("dark, plain or unknown pictures never say no telescope",
      ([.brightAreaTooSmall, .oneBrightness, .frameTooSmall, .noFrame, .other, .partialArc] as [EyepieceRing.NoRing.Kind]).allSatisfy { !$0.noCircleFound })
check("the daylight reasons are noDarkEdge and cornersNotDark",
      EyepieceRing.NoRing.Kind.allCases.filter(\.daylight) == [.noDarkEdge, .cornersNotDark])
let literal: EyepieceRing.NoRing = "x"
check("a string literal is an .other reason with its text", literal.kind == .other && literal.text == "x" && "\(literal)" == "x")

print(failures == 0 ? "EyepieceRingCheck: all passed" : "EyepieceRingCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
