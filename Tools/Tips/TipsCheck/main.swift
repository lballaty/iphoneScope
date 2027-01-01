//
// File: Tools/Tips/TipsCheck/main.swift
// Description: Mac check of the "!" tips (DigiScope/Tips.swift, plan E16): which tip applies, the order, never in
//              mounting mode or Video, turned-off tips, the 3 s settle, the histogram's average and the stored form.
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate 2 fixes): the "!" clear of No scope's level line (the reported 320 pt case and every phone
//               width, picture height, histogram height and roll)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16)
// Created: 2026-12-27
//

import CoreGraphics
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// Fresh install: no warnings, histogram or mask, ISO below the dark override.
func grid(_ value: UInt8, bright: Int = 0, fullRange: Bool = true) -> PictureChecks.Light {
    let bytes = [UInt8](repeating: fullRange ? 250 : 231, count: bright)
        + [UInt8](repeating: value, count: 192 - bright)
    return bytes.withUnsafeBytes {
        PictureChecks.sampleLight(base: $0.baseAddress!, width: 16, height: 12, bytesPerRow: 16, fullRange: fullRange)!
    }
}
func gridTip(_ light: PictureChecks.Light) -> Tip? {
    let inputs = TipInputs(singleMode: true, iso: 100, meanBrightness: light.mean, clippedFraction: light.clipped)
    return Tips.applicable(inputs, enabled: true, off: [])
}
let normal = grid(120)
check("first grid published", Tips.lightChanged(from: nil, to: normal))
check("no update for small changes", !Tips.lightChanged(from: normal, to: grid(121, bright: 3)))
check("warnings off: four clipped points trigger highlights", gridTip(grid(120, bright: 4)) == .highlights)
check("warnings off: low ISO still detects dark", gridTip(grid(20)) == .dark)
check("video range: 230 below clipping", gridTip(grid(230, fullRange: false)) == nil)
check("video range: 231 clipped", gridTip(grid(120, bright: 4, fullRange: false)) == .highlights)
check("both threshold transitions publish", Tips.lightChanged(from: normal, to: grid(20))
      && Tips.lightChanged(from: grid(120, bright: 4), to: normal))

let calm = TipInputs(singleMode: true, iso: 200, meanBrightness: 0.4, clippedFraction: 0.0)
check("nothing applies in a calm, bright scene", Tips.applicable(calm, enabled: true, off: []) == nil)
var dark = calm; dark.iso = 2000
check("high ISO in Single: dark → Stack", Tips.applicable(dark, enabled: true, off: []) == .dark)
var dim = calm; dim.meanBrightness = 0.05
check("a dark picture in Single: dark", Tips.applicable(dim, enabled: true, off: []) == .dark)
var stack = dark; stack.singleMode = false
check("not in Stack already", Tips.applicable(stack, enabled: true, off: []) == nil)
var manual = dark; manual.autoExposure = false
check("not with manual exposure (the user chose it)", Tips.applicable(manual, enabled: true, off: []) == nil)
var blown = calm; blown.clippedFraction = 0.05
check("blown highlights", Tips.applicable(blown, enabled: true, off: []) == .highlights)
var all = dark; all.clippedFraction = 0.05; all.shaking = true
check("most urgent first: shake", Tips.applicable(all, enabled: true, off: []) == .shake)
check("a turned-off tip gives way to the next", Tips.applicable(all, enabled: true, off: [.shake]) == .highlights)
check("all turned off: none", Tips.applicable(all, enabled: true, off: Set(Tip.allCases)) == nil)
check("tips off: none", Tips.applicable(all, enabled: false, off: []) == nil)
var mounting = all; mounting.mounting = true
check("never in mounting mode", Tips.applicable(mounting, enabled: true, off: []) == nil)
var video = all; video.videoMode = true
check("never in Video", Tips.applicable(video, enabled: true, off: []) == nil)
var busy = all; busy.busy = true
check("never while shooting", Tips.applicable(busy, enabled: true, off: []) == nil)
var remote = TipInputs(singleMode: true, iso: 1600, meanBrightness: nil, clippedFraction: nil)
check("remote (no measures): ISO alone decides dark", Tips.applicable(remote, enabled: true, off: []) == .dark)
remote.iso = 400
check("remote at low ISO: nothing", Tips.applicable(remote, enabled: true, off: []) == nil)

for width: CGFloat in [320, 390, 768, 1024, 1440] {
    let photo = CGRect(x: 0, y: 0, width: width, height: width * 4 / 3)
    for height: CGFloat in [56, 80, 120] {
        let badge = Tips.badgeCenter(picture: photo, histogramHeight: height)
        check("badge clears histogram at \(width) × \(height)", badge.y - 22 > 8 + height && photo.contains(badge))
    }
}

// The "!" and No scope's level line (build 13 gate 2027-01-01, iPhone 12 at 320 × 693 pt, exposure warnings on: the
// layout matrix found levelIndicator [91,252 137x11] × tip.badge [205,217 44x44]). The picture is 3:4 in the middle of
// the preview (LoupeView.pictureRect); the histogram is 132 pt wide, top right of the preview, 8 pt in.
func pictureRect(_ w: CGFloat, _ h: CGFloat) -> CGRect {
    let scale = min(w / 3, h / 4)
    return CGRect(x: (w - 3 * scale) / 2, y: (h - 4 * scale) / 2, width: 3 * scale, height: 4 * scale)
}
func histogramRect(previewWidth: CGFloat, height: CGFloat) -> CGRect {
    CGRect(x: previewWidth - 8 - 132, y: 8, width: 132, height: height)
}
/// The level line drawn level across the middle (137 × 11 pt, as the layout matrix measured it) and its tilt reading.
func levelRects(_ picture: CGRect) -> [CGRect] {
    [CGRect(x: picture.midX - 68.5, y: picture.midY - 5.5, width: 137, height: 11),
     CGRect(x: picture.midX - 37, y: picture.midY + 10.5, width: 74, height: 16)]
}
let reported = pictureRect(320, 249)
let oldBadge = Tips.badgeRect(Tips.badgeCenter(picture: reported, histogramHeight: 71))
check("reported case reproduced: the old place covers the level line",
      levelRects(reported).contains { $0.intersects(oldBadge) } && !Tips.clearOfLevel(oldBadge, picture: reported),
      "old badge \(oldBadge)")
let fixed = Tips.badgePlace(picture: reported, histogramHeight: 71, levelShown: true)
let fixedRect = Tips.badgeRect(fixed.center)
check("reported case: the badge moves to the top left, clear of the line, the reading and the histogram",
      fixed.place == "top left" && !levelRects(reported).contains { $0.intersects(fixedRect) }
        && !histogramRect(previewWidth: 320, height: 71).intersects(fixedRect) && reported.contains(fixedRect),
      "\(fixed.place ?? "none") \(fixedRect)")
// "AE/AF LOCK" (not translated): caption bold, about 91 pt with its padding, centred at the top of the preview.
check("top left clears the AE/AF LOCK label",
      !CGRect(x: 160 - 45.5, y: 6, width: 91, height: 20).intersects(fixedRect), "\(fixedRect)")
check("level line off: the badge stays top right",
      Tips.badgePlace(picture: reported, histogramHeight: 71, levelShown: false).center == Tips.badgeCenter(picture: reported, histogramHeight: 71))
// The line turns with the phone's roll (held sideways it runs up the picture): every angle, not just level.
func lineCrosses(_ r: CGRect, _ picture: CGRect, degrees: Double) -> Bool {
    let a = degrees * .pi / 180
    return stride(from: -69.0, through: 69.0, by: 1.0).contains { t in
        r.insetBy(dx: -1.5, dy: -1.5).contains(CGPoint(x: picture.midX + CGFloat(cos(a) * t), y: picture.midY + CGFloat(sin(a) * t)))
    }
}
// Every phone width (Display Zoom 320 to the Pro Max 440 pt), the camera screen's picture from the 249 pt of a 320 pt
// phone with the panel open up to full screen, with and without the histogram. English and Czech draw the same badge
// and line (no text in either; the tilt reading's chip stays inside the radius in both languages, checked above).
var badgeCases = 0, badgeBad: [String] = []
for width: CGFloat in [320, 360, 375, 390, 393, 402, 414, 428, 430, 440] {
    for height: CGFloat in [249, 280, 320, 360, 420, 500, 600, 693, 956] {
        let photo = pictureRect(width, height)
        guard photo.height >= 249 else { continue }
        for hist: CGFloat in [0, 56, 71, 80, 100] {
            badgeCases += 1
            let p = Tips.badgePlace(picture: photo, histogramHeight: hist, levelShown: true)
            let r = Tips.badgeRect(p.center)
            var why: [String] = []
            if p.place == nil { why.append("no clear place") }
            if !photo.contains(r) { why.append("outside the picture") }
            if levelRects(photo).contains(where: { $0.intersects(r) }) { why.append("over the level line or reading") }
            if stride(from: 0.0, through: 345.0, by: 15.0).contains(where: { lineCrosses(r, photo, degrees: $0) }) {
                why.append("over the turned line")
            }
            if hist > 0 && histogramRect(previewWidth: width, height: hist).intersects(r) { why.append("over the histogram") }
            if !why.isEmpty { badgeBad.append("\(Int(width))x\(Int(height)) hist \(Int(hist)): \(p.place ?? "none") \(r): \(why.joined(separator: ", "))") }
        }
    }
}
check("badge clear of the level line in \(badgeCases) phone layouts", badgeCases > 100 && badgeBad.isEmpty,
      badgeBad.prefix(5).joined(separator: "; "))

let t0 = Date(timeIntervalSince1970: 1000)
var s = Tips.settle(now: t0, applies: .dark, candidate: nil, since: nil)
check("settle: not shown at once", s.shown == nil && s.candidate == .dark)
s = Tips.settle(now: t0.addingTimeInterval(2), applies: .dark, candidate: s.candidate, since: s.since)
check("settle: not shown at 2 s", s.shown == nil)
s = Tips.settle(now: t0.addingTimeInterval(3.1), applies: .dark, candidate: s.candidate, since: s.since)
check("settle: shown after 3 s", s.shown == .dark)
s = Tips.settle(now: t0.addingTimeInterval(4), applies: .shake, candidate: s.candidate, since: s.since)
check("settle: a different tip starts again", s.shown == nil && s.candidate == .shake)
s = Tips.settle(now: t0.addingTimeInterval(5), applies: nil, candidate: s.candidate, since: s.since)
check("settle: gone when nothing applies", s.shown == nil && s.candidate == nil)

// Both state transitions happen between the 3.0 and 3.5 second timer ticks.
var pulse = all
func observe(_ seconds: Double) {
    let tip = Tips.applicable(pulse, enabled: true, off: [])
    s = Tips.settle(now: t0.addingTimeInterval(seconds), applies: tip, candidate: s.candidate, since: s.since)
}
observe(0)
observe(3)
check("visible before capture", s.shown == .shake)
pulse.busy = true
observe(3.1)
check("capture immediately clears the badge and hold", s.shown == nil && s.candidate == nil && s.since == nil)
pulse.busy = false
observe(3.2)
observe(6.1)
check("100 ms pulse restarts the full hold", s.shown == nil)
observe(6.3)
check("visible after another three seconds", s.shown == .shake)

check("histogram mean: all dark", Tips.meanBrightness(histogram: [1, 0, 0, 0]) == 0)
check("histogram mean: all bright", Tips.meanBrightness(histogram: [0, 0, 0, 1]) == 1)
check("histogram mean: middle", abs((Tips.meanBrightness(histogram: [1, 0, 0, 1]) ?? -1) - 0.5) < 1e-9)
check("histogram mean: empty", Tips.meanBrightness(histogram: [0, 0]) == nil)
check("stored form round trip", Tips.off(from: Tips.stored([.dark, .shake])) == [.dark, .shake] && Tips.stored([.dark, .shake]) == "dark,shake")
check("unknown stored names dropped", Tips.off(from: "dark,comet") == [.dark])

print(failures == 0 ? "TipsCheck: all passed" : "TipsCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
