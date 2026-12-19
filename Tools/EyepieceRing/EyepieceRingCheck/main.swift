//
// File: Tools/EyepieceRing/EyepieceRingCheck/main.swift
// Description: Checks the eyepiece ring finder (DigiScope/EyepieceRing.swift) on a Mac with drawn frames: a centred
//              circle is found with its size; an off-centre circle is found where it is (operator: "it may not be
//              exactly on center"); the zoom that crops the ring leaves every corner inside the circle and an
//              off-centre circle needs more; no ring in a plain or textured picture; a dark subject (night) is not a
//              ring; a soft (blurred) edge still fits; the metering correction darkens when the black edge made the
//              phone brighten, and is 0 when there is no edge. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/EyepieceRingCheck Tools/EyepieceRing/EyepieceRingCheck/main.swift \
//                     DigiScope/EyepieceRing.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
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

print(failures == 0 ? "EyepieceRingCheck: all passed" : "EyepieceRingCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
