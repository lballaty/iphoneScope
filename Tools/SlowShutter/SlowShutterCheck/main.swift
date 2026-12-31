//
// File: Tools/SlowShutter/SlowShutterCheck/main.swift
// Description: Checks the slow shutter and Auto ISO rules (DigiScope/SlowShutterRules.swift, Design/Slow-Shutter.md,
//              Design/Shutter-Priority.md) on a Mac: the live view never slower than 1/15 s with ISO matched, the ISO
//              range limit and the darker stops, the press's plan (live / single / long exposure), the long exposure's
//              frame count and per-frame ISO, the delivered-exposure tolerance, the stop lists, Auto ISO (dead band, step
//              limit, ceiling, live ISO with a slow shutter), the luma offset, the ceiling and Slowest lists, the log
//              lines; and the drag rules now going past 1/15 s. Then a scan of the app's source: the camera uses the live
//              plan and bracketed stills, and the full-screen drag no longer stops at 1/15 s. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/SlowShutterCheck Tools/SlowShutter/SlowShutterCheck/main.swift \
//                     DigiScope/SlowShutterRules.swift DigiScope/FullScreenGestureRules.swift
//              Run:   /tmp/SlowShutterCheck DigiScope      (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-aba36dea75a6f7f1f): where a delivered photo goes (photoPart) and the source scan that only
//              the exposure bracket keeps bracket parts apart (the slow still had no photo after the bracketing merge)
//

import Foundation

typealias S = SlowShutterRules
var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: Double, _ b: Double, _ tol: Double = 1e-6) -> Bool { abs(a - b) <= tol * max(1, abs(b)) }

// MARK: Live view

let fast = S.live(photoDuration: 1.0 / 60, photoISO: 400, minISO: 34, maxISO: 3264)
check("1/60 s: the live view is the photo's exposure", fast == S.Live(duration: 1.0 / 60, iso: 400, darkerStops: 0, split: false), "\(fast)")
let at15 = S.live(photoDuration: 1.0 / 15, photoISO: 100, minISO: 34, maxISO: 3264)
check("1/15 s itself is not split", !at15.split && near(at15.duration, 1.0 / 15))
let oneSec = S.live(photoDuration: 1, photoISO: 100, minISO: 34, maxISO: 3264)
check("1 s at ISO 100: live view 1/15 s at ISO 1500 (same brightness)", oneSec.split && near(oneSec.duration, 1.0 / 15) && near(oneSec.iso, 1500) && oneSec.darkerStops == 0, "\(oneSec)")
check("live view never slower than 1/15 s", [0.1, 0.25, 0.5, 1, 8, 30].allSatisfy {
    S.live(photoDuration: $0, photoISO: 50, minISO: 34, maxISO: 3264).duration <= 1.0 / 15 + 1e-12 })
let dark = S.live(photoDuration: 1, photoISO: 800, minISO: 34, maxISO: 3264)
check("1 s at ISO 800: ISO stops at 3264, live view darker by log2(12000/3264)", near(dark.iso, 3264) && near(dark.darkerStops, log2(12000.0 / 3264)), "\(dark)")
check("brightness kept when in range (duration × ISO)", near(oneSec.duration * oneSec.iso, 1 * 100))

// MARK: The press

check("1/30 s: the camera's own exposure", S.still(duration: 1.0 / 30, iso: 100, deviceMax: 1, minISO: 34, maxISO: 3264) == .live)
check("1/4 s: one still at 1/4 s ISO 200", S.still(duration: 0.25, iso: 200, deviceMax: 1, minISO: 34, maxISO: 3264) == .single(duration: 0.25, iso: 200))
check("1 s on a 1 s camera: one still (not a stack)", S.still(duration: 1, iso: 100, deviceMax: 1, minISO: 34, maxISO: 3264) == .single(duration: 1, iso: 100))
let eight = S.still(duration: 8, iso: 100, deviceMax: 1, minISO: 34, maxISO: 3264)
check("8 s ISO 100 on a 1 s camera: Long exposure 8 × 1 s, each frame ISO 800 (averaged frames keep 8 s × ISO 100)",
      eight == .stack(frames: 8, frameDuration: 1, iso: 800, darkerStops: 0), "\(eight)")
if case let .stack(_, d, iso, _) = eight { check("each frame alone has the photo's brightness", near(d * iso, 8 * 100)) }
let two5 = S.still(duration: 2.5, iso: 100, deviceMax: 1, minISO: 34, maxISO: 3264)
check("2.5 s: 3 frames at ISO 250", two5 == .stack(frames: 3, frameDuration: 1, iso: 250, darkerStops: 0), "\(two5)")
let iphoneMax = S.still(duration: 4, iso: 800, deviceMax: 0.5, minISO: 34, maxISO: 3264)
if case let .stack(n, d, iso, darker) = iphoneMax {
    check("4 s ISO 800 on a 1/2 s camera: 8 frames of 1/2 s at ISO 3264 (the top), darker by log2(6400/3264)",
          n == 8 && near(d, 0.5) && near(iso, 3264) && near(darker, log2(6400.0 / 3264)), "\(iphoneMax)")
} else { check("4 s on a 1/2 s camera is a stack", false, "\(iphoneMax)") }
check("frames: 30 s / 1 s = 30", S.stackFrames(total: 30, frame: 1) == 30)
check("frames: a hair over a whole number adds none", S.stackFrames(total: 3.0005, frame: 1) == 3)
check("frames: 1.3 s / 1 s = 2", S.stackFrames(total: 1.3, frame: 1) == 2)
check("kept: 0.98 s for 1 s", S.kept(asked: 1, delivered: 0.98))
check("clamped: 0.5 s for 1 s", !S.kept(asked: 1, delivered: 0.5))

// MARK: Stops

let base = FullScreenGestureRules.stops
let photo = S.photoStops(base: base, minDuration: 1.0 / 71_429, deviceMax: 1, longExposure: true)
check("photo stops end at 30 s with Long exposure", near(photo.last!, 30), "\(photo.last!)")
check("photo stops have no duplicates and rise", zip(photo, photo.dropFirst()).allSatisfy { $0 < $1 })
check("photo stops include 1/15, 1/4, 1, 2, 8 s", [1.0 / 15, 0.25, 1, 2, 8].allSatisfy { s in photo.contains { near($0, s) } })
let noLong = S.photoStops(base: base, minDuration: 1.0 / 8000, deviceMax: 1, longExposure: false)
check("without Long exposure: no slower than the camera's longest", near(noLong.last!, 1))

// MARK: The drag past 1/15 s

let drag = FullScreenGestureRules.dragStops(minDuration: 1.0 / 71_429, maxDuration: 30, video: false, current: 1.0 / 120)
check("the drag now goes past 1/15 s, to 30 s", near(drag.last!, 30), "\(drag.last!)")
check("the drag in Video still stops at 1/30", near(FullScreenGestureRules.dragStops(minDuration: 1.0 / 8000, maxDuration: 30, video: true, current: 1.0 / 60).last!, 1.0 / 30))

// MARK: Auto ISO

check("dead band: +0.1 EV changes nothing", S.autoISO(offset: 0.1, liveISO: 400, liveDuration: 1.0 / 1000, photoDuration: 1.0 / 1000, ceiling: 1600, minISO: 34, maxISO: 3264) == nil)
let under = S.autoISO(offset: -1, liveISO: 400, liveDuration: 1.0 / 1000, photoDuration: 1.0 / 1000, ceiling: 1600, minISO: 34, maxISO: 3264)!
check("1 EV too dark at ISO 400: ISO 800", near(under.photoISO, 800) && near(under.liveISO, 800) && near(under.shortStops, 0, 1e-9), "\(under)")
let big = S.autoISO(offset: -4, liveISO: 100, liveDuration: 1.0 / 1000, photoDuration: 1.0 / 1000, ceiling: nil, minISO: 34, maxISO: 3264)!
check("4 EV too dark: one step of 1.5 EV at most", near(big.correction, 1.5) && near(big.photoISO, 100 * pow(2, 1.5)), "\(big)")
let capped = S.autoISO(offset: -2, liveISO: 1200, liveDuration: 1.0 / 1000, photoDuration: 1.0 / 1000, ceiling: 1600, minISO: 34, maxISO: 3264)!
check("ceiling 1600: ISO stops there and the photo is short by log2(1200×2^1.5/1600)", near(capped.photoISO, 1600) && near(capped.shortStops, log2(1200 * pow(2, 1.5) / 1600)), "\(capped)")
let bright = S.autoISO(offset: 3, liveISO: 50, liveDuration: 1.0 / 1000, photoDuration: 1.0 / 1000, ceiling: 1600, minISO: 34, maxISO: 3264)!
check("too bright at the lowest ISO: negative short stops", near(bright.photoISO, 34) && bright.shortStops < 0, "\(bright)")
let slowAuto = S.autoISO(offset: -1, liveISO: 1500, liveDuration: 1.0 / 15, photoDuration: 1, ceiling: 1600, minISO: 34, maxISO: 3264)!
check("ISO Auto with a 1 s shutter: photo ISO 200, live 1/15 s at ISO 3000", near(slowAuto.photoISO, 200) && near(slowAuto.liveISO, 3000), "\(slowAuto)")
check("ceilings 400/800/1600/3200/Max, default 1600", S.isoCeilings == [400, 800, 1600, 3200, nil] && S.defaultCeiling == 1600)
check("luma 0.46 (sRGB mid grey) is about 0 EV", abs(S.offsetFromLuma(0.46)) < 0.1, "\(S.offsetFromLuma(0.46))")
check("black luma clamps at −4 EV", S.offsetFromLuma(0) == -4)
check("white luma is brighter than target", S.offsetFromLuma(1) > 2)

// MARK: Slowest list

check("Slowest: Any, 1/15 … 1/2000 (9 choices)", S.slowestChoices.count == 9 && S.slowestChoices.first! == nil
      && near(S.slowestChoices[1]!, 1.0 / 15) && near(S.slowestChoices.last!!, 1.0 / 2000))

// MARK: Texts

check("texts: 1/15, 0.5, 8, 1.3", S.secondsText(1.0 / 15) == "1/15" && S.secondsText(0.5) == "0.5" && S.secondsText(8) == "8" && S.secondsText(1.3) == "1.3")
let line = S.liveLine(photoDuration: 1, photoISO: 100, live: oneSec)
check("live line", line == "[SLOW_SHUTTER] live view 1/15 s ISO 1500 for photo 1 s ISO 100", line)
let aline = S.autoISOLine(under, offset: -1, liveDuration: 1.0 / 1000, photoDuration: 1.0 / 1000, ceiling: 1600, path: "app loop")
check("auto ISO line carries the metered value and the path", aline.hasPrefix("[AUTO_ISO] metered -1.00 EV, step +1.00 EV: photo 1/1000 s ISO 800") && aline.hasSuffix("(app loop)"), aline)

// MARK: Where a delivered photo goes (build 13 iPhone 12 run 2026-12-31: the slow still came with no photo)

check("a slow still's bracketed photo (single request) is the photo itself",
      S.photoPart(isRaw: false, bracketed: true, requestIsExposureBracket: false) == .processed)
check("an exposure bracket's photo is kept apart",
      S.photoPart(isRaw: false, bracketed: true, requestIsExposureBracket: true) == .bracketPart)
check("a plain photo is the photo itself", S.photoPart(isRaw: false, bracketed: false, requestIsExposureBracket: false) == .processed)
check("RAW is RAW in any request", S.photoPart(isRaw: true, bracketed: true, requestIsExposureBracket: true) == .raw
      && S.photoPart(isRaw: true, bracketed: false, requestIsExposureBracket: false) == .raw)

// MARK: Source scan

let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
func source(_ name: String) -> String { (try? String(contentsOfFile: "\(dir)/\(name)", encoding: .utf8)) ?? "" }
let model = source("CameraModel.swift") + source("SlowShutter.swift")
check("the camera sets the live view from SlowShutterRules.live", model.contains("SlowShutterRules.live("))
check("the press uses a bracketed manual still", model.contains("AVCaptureManualExposureBracketedStillImageSettings"))
check("the bracketed still checks maxBracketedCapturePhotoCount", model.contains("maxBracketedCapturePhotoCount"))
check("the delivered exposure is logged against the asked one", model.contains("SlowShutterRules.kept("))
check("the Auto ISO loop reads exposureTargetOffset", model.contains("exposureTargetOffset"))
// The processor routes by the rule, never by bracketSettings alone, and only the exposure bracket keeps parts apart.
let capture = source("PhotoCapture.swift")
check("the photo processor routes delivered photos by SlowShutterRules.photoPart",
      capture.contains("SlowShutterRules.photoPart(") && !capture.contains("} else if photo.bracketSettings != nil {"))
check("a single request with no photo fails as no data (never an empty save)",
      capture.contains("!keepsBracketParts && result.processed == nil && result.raw == nil"))
let cameraModel = source("CameraModel.swift")
let keepers = cameraModel.components(separatedBy: "keepsBracketParts: true").count - 1
let bracketFunc = cameraModel.range(of: "func takeBracketRequest(").map { String(cameraModel[$0.lowerBound...].prefix(6000)) } ?? ""
check("exactly one processor keeps bracket parts apart, in takeBracketRequest",
      keepers == 1 && bracketFunc.contains("keepsBracketParts: true"), "\(keepers) in CameraModel.swift")
let askCamera = cameraModel.range(of: "func askCamera(").map { String(cameraModel[$0.lowerBound...].prefix(9000)) } ?? ""
check("the press's processor (slow still, long-stack frames) does not keep bracket parts apart",
      !askCamera.isEmpty && askCamera.contains("PhotoCaptureProcessor(") && !askCamera.contains("keepsBracketParts: true"))
let gestures = source("FullScreenGestureRules.swift")
check("the drag's cap is no longer 1/15 s", !gestures.contains("static let dragSlowest = 1.0 / 15"))

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
