//
// File: Tools/FlipMode/FlipModeCheck/main.swift
// Description: Checks Flip picture (DigiScope/FlipMode.swift, plan E13) on a Mac, in all four modes: a shown point
//              un-flips to the camera's own point and back; a tap on the shown picture reaches the same camera point
//              as a tap on the unflipped picture at the un-flipped place (as LoupeArea.devicePoint does it); an overlay
//              drawn from the flipped frames lands where the flipped preview shows it; the live-frame connection
//              setting equals R⁻¹ F R (the portrait flip seen on the landscape frame); the photo's EXIF orientation
//              composed with the flip shows the flipped picture, for all eight orientations; the drift direction is
//              shown flipped; the eyepiece hint's side maps to the physical side that picks the turn (Mirror and Turned
//              round swap the turn). Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/FlipModeCheck Tools/FlipMode/FlipModeCheck/main.swift \
//                     DigiScope/FlipMode.swift DigiScope/EyepieceRing.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
// Created: 2026-12-27
//

import CoreGraphics
import Foundation
import ImageIO

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: CGPoint, _ b: CGPoint) -> Bool { abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9 }

/// LoupeArea.devicePoint's formula (Loupe.swift), here without SwiftUI.
func devicePoint(_ p: CGPoint, _ flip: FlipMode) -> CGPoint {
    let q = flip.unflipped(p)
    return CGPoint(x: q.y, y: 1 - q.x)
}

typealias M = (a: Int, b: Int, c: Int, d: Int)
func mul(_ l: M, _ r: M) -> M { (l.a * r.a + l.b * r.c, l.a * r.b + l.b * r.d, l.c * r.a + l.d * r.c, l.c * r.b + l.d * r.d) }
func eq(_ l: M, _ r: M) -> Bool { l.a == r.a && l.b == r.b && l.c == r.c && l.d == r.d }
func portraitFlip(_ f: FlipMode) -> M { (f.swapsLeftRight ? -1 : 1, 0, 0, f.swapsTopBottom ? -1 : 1) }
/// What the connection does to the landscape frame: mirroring is the frame's own left–right (x), then the rotation.
func frameOp(_ f: FlipMode) -> M {
    let c = f.frameConnection
    let mirror: M = c.mirrored ? (-1, 0, 0, 1) : (1, 0, 0, 1)
    let rot: M = c.rotation == 180 ? (-1, 0, 0, -1) : (1, 0, 0, 1)
    return mul(rot, mirror)
}
let quarter: M = (0, -1, 1, 0)        // landscape frame -> portrait picture (a quarter turn clockwise, y down)
let quarterInv: M = (0, 1, -1, 0)

let samples = [CGPoint(x: 0.1, y: 0.2), CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.9, y: 0.35), CGPoint(x: 0, y: 1)]

for mode in FlipMode.allCases {
    let name = mode.logName
    // Points: un-flip then flip back is the identity.
    check("\(name): un-flip then flip is the same point", samples.allSatisfy { near(mode.flipped(mode.unflipped($0)), $0) })
    // Tap: tapping the shown picture at p reaches the camera point the unflipped picture has at unflipped(p).
    check("\(name): a tap reaches the camera's own point",
          samples.allSatisfy { near(devicePoint($0, mode), devicePoint(mode.unflipped($0), .off)) })
    // Overlay: a feature at camera point q appears on the flipped frames at flipped(q); the flipped preview shows the
    // camera's q at flipped(q) too (view transform = previewScale), so the overlay sits on the feature.
    let s = mode.previewScale
    check("\(name): an overlay from the frames lands on the preview's feature", samples.allSatisfy { q in
        let viaPreview = CGPoint(x: s.x < 0 ? 1 - q.x : q.x, y: s.y < 0 ? 1 - q.y : q.y)
        return near(viaPreview, mode.flipped(q))
    })
    // Connection: the frame operation, seen through the quarter turn, is the portrait flip.
    let seen = mul(mul(quarter, frameOp(mode)), quarterInv)
    check("\(name): the live-frame connection gives the portrait flip (R⁻¹ F R)", eq(seen, portraitFlip(mode)),
          "seen \(seen), want \(portraitFlip(mode))")
    // Drift: a drift to the right on the camera's picture is shown flipped.
    let d = mode.shownDirection(dx: 1, dy: 0.5)
    check("\(name): drift direction shown flipped", d.dx == (mode.swapsLeftRight ? -1 : 1) && d.dy == (mode.swapsTopBottom ? -0.5 : 0.5))
    // Hint: the physical side of each shown side.
    let lr = mode.physicalSide(ofShown: .blackLeft)
    check("\(name): black on the left (shown) is \(mode.swapsLeftRight ? "on the right" : "on the left") of the real image",
          lr == (mode.swapsLeftRight ? .blackRight : .blackLeft))
    check("\(name): top and bottom follow the flip",
          mode.physicalSide(ofShown: .blackTop) == (mode.swapsTopBottom ? .blackBottom : .blackTop))
}

// Photos: for every orientation the camera may write, the composed orientation shows the flipped picture.
let orientations: [(CGImagePropertyOrientation, M)] = [
    (.up, (1, 0, 0, 1)), (.upMirrored, (-1, 0, 0, 1)), (.down, (-1, 0, 0, -1)), (.downMirrored, (1, 0, 0, -1)),
    (.leftMirrored, (0, 1, 1, 0)), (.right, (0, -1, 1, 0)), (.rightMirrored, (0, -1, -1, 0)), (.left, (0, 1, -1, 0)),
]
for mode in FlipMode.allCases {
    var ok = true
    var detail = ""
    for (o, m) in orientations {
        let composed = mode.composed(o)
        guard let cm = orientations.first(where: { $0.0 == composed })?.1 else { ok = false; detail = "\(o.rawValue) -> nothing"; break }
        let want = mul(portraitFlip(mode), m)
        if !eq(cm, want) { ok = false; detail = "\(o.rawValue) -> \(composed.rawValue)"; break }
    }
    check("\(mode.logName): photo orientation composed with the flip, all 8", ok, detail)
}
check("off leaves the photo's orientation alone", FlipMode.off.composed(.right) == .right)
check("mirror of a portrait photo (6) is 5", FlipMode.mirror.composed(.right) == .leftMirrored)

// Menu values round-trip.
check("menu values round-trip", FlipMode.allCases.allSatisfy { FlipMode.at($0.index) == $0 })
check("an unknown menu value is Off", FlipMode.at(99) == .off)

print(failures == 0 ? "FLIPMODE: PASS" : "FLIPMODE: FAIL (\(failures))")
exit(failures == 0 ? 0 : 1)
