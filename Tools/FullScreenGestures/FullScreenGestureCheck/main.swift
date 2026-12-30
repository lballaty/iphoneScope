//
// File: Tools/FullScreenGestures/FullScreenGestureCheck/main.swift
// Description: Checks the full-screen drag rules (DigiScope/FullScreenGestureRules.swift) on a Mac: the axis locks after
//              12 pt and picks the larger movement; where a drag may start (screen edges, the buttons' band, the loupe);
//              the exposure compensation's direction, 1/3 EV steps and clamping; ISO by stops in manual exposure; the
//              shutter stops (standard 1/3 stops, the camera's range, Video no slower than 1/30), right = faster, clamped;
//              ISO following to keep the brightness; the custom-exposure fallback rule (never a custom exposure on a
//              camera that can't take one); the texts; the throttle (15 a second, held-back value due, the last value
//              always sent). Then a scan of the app's source: both screens use the gestures, the camera reads and sends
//              customExposureSupported, and the gestures choose the shutter path before any setManualExposure.
//              Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/FullScreenGestureCheck Tools/FullScreenGestures/FullScreenGestureCheck/main.swift \
//                     DigiScope/FullScreenGestureRules.swift DigiScope/ExposureResponseSummary.swift
//              Run:   /tmp/FullScreenGestureCheck DigiScope      (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fullscreengestures)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fsdragfix): 12 pt shutter steps, the drag's 1/15 s cap, manual up/down going on with the shutter at
//               ISO's limit, the [EXPOSURE_RESPONSE] line, and source checks for the track log and the camera's tracing
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J3): the 1/15 s cap only for the shutter limit and older camera phones;
//               the uncapped drag to 30 s, the readout notes (liveNote), manual up/down to the camera's longest
//

import CoreGraphics
import Foundation

typealias R = FullScreenGestureRules
var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: Double, _ b: Double, _ tol: Double = 1e-9) -> Bool { abs(a - b) < tol }

// MARK: Axis locking

check("no axis before 12 pt", R.axis(dx: 8, dy: 8) == nil, "\(String(describing: R.axis(dx: 8, dy: 8)))")
check("vertical once 12 pt mostly up/down", R.axis(dx: 3, dy: -12) == .vertical)
check("horizontal once 12 pt mostly sideways", R.axis(dx: 12, dy: 4) == .horizontal)
check("a diagonal tie goes to up/down (exposure, the safer change)", R.axis(dx: 9, dy: 9) == .vertical)
check("leftwards counts as sideways", R.axis(dx: -14, dy: 2) == .horizontal)

// MARK: Where a drag may start

let screen = CGSize(width: 390, height: 844), area = screen, photo = CGRect(x: 0, y: 162, width: 390, height: 520)
func refusal(_ x: CGFloat, _ y: CGFloat, loupe: Bool = false) -> String? {
    R.startRefusal(point: CGPoint(x: x, y: y), area: area, screenPoint: CGPoint(x: x, y: y), screen: screen,
                   pictureRect: photo, loupeOn: loupe)
}
check("the middle of the picture starts a drag", refusal(195, 400) == nil)
check("left edge left to iOS", refusal(10, 400) != nil)
check("right edge left to iOS", refusal(380, 400) != nil)
check("top edge left to iOS", refusal(195, 8) != nil)
check("the buttons' band takes no drag", refusal(195, 844 - 60) != nil)
check("just above the band still starts", refusal(195, 844 - 100) == nil)
check("loupe on: a drag on the picture moves the loupe", refusal(195, 400, loupe: true)?.contains("loupe") == true)
check("loupe on: a drag in the margin above the picture sets exposure", refusal(195, 100, loupe: true) == nil)

// MARK: Exposure compensation

check("up is brighter: 60 pt up = +1 EV", near(R.bias(start: 0, dy: -60), 1))
check("down is darker: 20 pt down = −1/3 EV", near(R.bias(start: 0, dy: -0 + 20), -1.0 / 3))
check("snapped to 1/3 EV steps", near(R.bias(start: 0, dy: -25), 1.0 / 3), "\(R.bias(start: 0, dy: -25))")
check("starts from the current compensation", near(R.bias(start: 1, dy: -20), 4.0 / 3))
check("clamped at +3 EV (the EV slider)", near(R.bias(start: 2, dy: -600), 3))
check("clamped at −3 EV", near(R.bias(start: -2, dy: 600), -3))
check("clamped to a narrower camera range (±2)", near(R.bias(start: 0, dy: -600, range: -2...2), 2))
check("vertical in auto = compensation", R.verticalPath(manualExposure: false) == .bias)
check("vertical in manual = ISO (compensation does nothing there)", R.verticalPath(manualExposure: true) == .iso)
check("manual: +1 EV doubles ISO", near(R.iso(start: 200, evDelta: 1, minISO: 32, maxISO: 3200), 400))
check("manual: ISO stops at the camera's maximum", near(R.iso(start: 2000, evDelta: 2, minISO: 32, maxISO: 3200), 3200))
check("manual: ISO stops at the camera's minimum", near(R.iso(start: 50, evDelta: -2, minISO: 32, maxISO: 3200), 32))

// MARK: Shutter stops

check("stops run fastest first from 1/8000 to 1 s", near(R.stops.first!, 1.0 / 8000) && near(R.stops.last!, 1)
      && zip(R.stops, R.stops.dropFirst()).allSatisfy { $0 < $1 })
check("standard 1/3 stops include 1/500, 1/250, 1/125, 1/60, 1/30", [500.0, 250, 125, 60, 30].allSatisfy { d in R.stops.contains { near($0, 1 / d) } })
check("about 1/3 stop apart", zip(R.stops, R.stops.dropFirst()).allSatisfy { let s = log2($1 / $0); return s > 0.2 && s < 0.5 })
let iphone = R.allowedStops(minDuration: 1.0 / 10_000, maxDuration: 1, video: false)
check("the camera's whole range: all stops", iphone.count == R.stops.count)
let shortRange = R.allowedStops(minDuration: 1.0 / 4000, maxDuration: 1.0 / 3, video: false)
check("only stops the camera can do", near(shortRange.first!, 1.0 / 4000) && shortRange.last! <= 1.0 / 3 + 1e-9, "\(shortRange.first!) … \(shortRange.last!)")
let video = R.allowedStops(minDuration: 1.0 / 8000, maxDuration: 1, video: true)
check("Video: no slower than 1/30", near(video.last!, 1.0 / 30), "\(video.last!)")
check("nearest stop to 1/120 is 1/125", near(iphone[R.nearestIndex(1.0 / 120, in: iphone)], 1.0 / 125))
let i500 = R.nearestIndex(1.0 / 500, in: iphone)
check("right is faster: 12 pt right = one step faster", near(iphone[R.shutterIndex(startIndex: i500, dx: 12, count: iphone.count)], 1.0 / 640))
check("left is slower: 36 pt left = three steps (one full stop) slower", near(iphone[R.shutterIndex(startIndex: i500, dx: -36, count: iphone.count)], 1.0 / 250))
check("sensitivity: 1/8000 … 1/15 s fits in one 390 pt width (27 steps ≤ 350 pt)", 27 * R.pointsPerShutterStep <= 350)

// MARK: The 1/15 s cap: kept for the shutter limit and older camera phones (fsdragfix: 1/2 s gave a 1 fps live picture),
// lifted for custom exposure where the live view stays at 1/15 s (J3, Design/Slow-Shutter.md)

let dragStops = R.dragStops(minDuration: 1.0 / 71_429, maxDuration: 1, video: false, current: 1.0 / 120, cap: R.autoSlowest)
check("capped drag stops end at 1/15 s on a camera that can do 1 s", near(dragStops.last!, 1.0 / 15), "\(dragStops.last!)")
check("drag stops start at the camera's fastest", near(dragStops.first!, 1.0 / 8000))
let slowStart = R.dragStops(minDuration: 1.0 / 71_429, maxDuration: 1, video: false, current: 0.5, cap: R.autoSlowest)
check("capped, already slower (0.5 s): the drag can come back to it, no further", near(slowStart.last!, 0.5), "\(slowStart.last!)")
check("Video still no slower than 1/30", near(R.dragStops(minDuration: 1.0 / 8000, maxDuration: 30, video: true, current: 1.0 / 60).last!, 1.0 / 30))
check("capped: left 500 pt from 1/125 stops at 1/15 s",
      near(dragStops[R.shutterIndex(startIndex: R.nearestIndex(1.0 / 125, in: dragStops), dx: -500, count: dragStops.count)], 1.0 / 15))
check("1/15 s is the capped drag's end on a camera that goes slower", R.atDragCap(1.0 / 15, maxDuration: 1))
check("not a cap where the camera itself stops at 1/15", !R.atDragCap(1.0 / 15, maxDuration: 1.0 / 15))
let freeStops = R.dragStops(minDuration: 1.0 / 71_429, maxDuration: 30, video: false, current: 1.0 / 120)
check("uncapped (J3): the drag goes on to 30 s", near(freeStops.last!, 30), "\(freeStops.last!)")
check("uncapped: left 500 pt from 1/125 reaches past 1/15 s",
      freeStops[R.shutterIndex(startIndex: R.nearestIndex(1.0 / 125, in: freeStops), dx: -500, count: freeStops.count)] > 1.0 / 15)
check("readout note: none at 1/30", R.liveNote(duration: 1.0 / 30, deviceMax: 1, video: false) == .none)
check("readout note: split at 1/2 s", R.liveNote(duration: 0.5, deviceMax: 1, video: false) == .split)
check("readout note: Long exposure 8 × 1 s at 8 s", R.liveNote(duration: 8, deviceMax: 1, video: false) == .longExposure(frames: 8, frame: 1))
check("readout note: none in Video", R.liveNote(duration: 0.5, deviceMax: 1, video: true) == .none)

// MARK: Manual exposure up/down: ISO, then the shutter (fsdragfix: at ISO 34 the drag did nothing)

let m1 = R.manualBrightness(startISO: 200, startDuration: 1.0 / 125, evDelta: 1, minISO: 34, maxISO: 7616,
                            minDuration: 1.0 / 71_429, maxDuration: 1)
check("manual +1: ISO doubles, shutter kept", near(m1.iso, 400, 1e-6) && near(m1.duration, 1.0 / 125) && m1.limit == nil, "\(m1)")
let m2 = R.manualBrightness(startISO: 50, startDuration: 1.0 / 125, evDelta: -3, minISO: 34, maxISO: 7616,
                            minDuration: 1.0 / 71_429, maxDuration: 1)
check("manual −3 from ISO 50: ISO to 34, then a shorter shutter", near(m2.iso, 34) && near(m2.duration * m2.iso, 50.0 / 125 / 8, 1e-9) && m2.limit == nil, "\(m2)")
let m3 = R.manualBrightness(startISO: 34, startDuration: 1.0 / 15, evDelta: -2, minISO: 34, maxISO: 7616,
                            minDuration: 1.0 / 71_429, maxDuration: 1)
check("manual at ISO 34 going darker still changes (the operator's ISO 34 → 34)", m3.duration < 1.0 / 15 * 0.3, "\(m3)")
let m4 = R.manualBrightness(startISO: 4000, startDuration: 1.0 / 60, evDelta: 3, minISO: 34, maxISO: 7616,
                            minDuration: 1.0 / 71_429, maxDuration: 1)
check("manual +3 from ISO 4000: ISO to the top, then the shutter (past 1/15 s now, J3)",
      near(m4.iso, 7616) && near(m4.duration, 4000.0 / 60 * 8 / 7616) && m4.limit == nil, "\(m4)")
let m4b = R.manualBrightness(startISO: 4000, startDuration: 1.0 / 60, evDelta: 10, minISO: 34, maxISO: 7616,
                             minDuration: 1.0 / 71_429, maxDuration: 1)
check("manual +10: stops at the camera's longest (1 s) and the top ISO, brightest", near(m4b.duration, 1) && near(m4b.iso, 7616) && m4b.limit == "brightest", "\(m4b)")
let m5 = R.manualBrightness(startISO: 400, startDuration: 0.5, evDelta: 1, minISO: 34, maxISO: 7616,
                            minDuration: 1.0 / 71_429, maxDuration: 1)
check("already at 0.5 s: brighter by ISO, the shutter is not made longer", near(m5.duration, 0.5) && near(m5.iso, 800, 1e-6), "\(m5)")
let m6 = R.manualBrightness(startISO: 34, startDuration: 1.0 / 71_429, evDelta: -1, minISO: 34, maxISO: 7616,
                            minDuration: 1.0 / 71_429, maxDuration: 1)
check("darkest end reported", m6.limit == "darkest", "\(m6)")

let run3 = R.manualBrightness(startISO: 7616, startDuration: 1.0 / 82, evDelta: R.manualEV(dy: 480), minISO: 34, maxISO: 7616,
                              minDuration: 1.0 / 71_429, maxDuration: 1)
check("device run 3: 480 pt down from 1/82 s ISO 7616 goes to ISO 34 and a faster shutter (was ISO 952)",
      near(run3.iso, 34) && run3.duration < 1.0 / 82 * 0.9, "\(run3)")
let run3up = R.manualBrightness(startISO: 7616, startDuration: 1.0 / 82, evDelta: R.manualEV(dy: -60), minISO: 34, maxISO: 7616,
                                minDuration: 1.0 / 71_429, maxDuration: 1)
check("at ISO's ceiling, 60 pt up doubles the shutter", near(run3up.duration, 2.0 / 82) && near(run3up.iso, 7616), "\(run3up)")
check("manual drag stops: 480 pt down = −8 stops (not capped at the compensation's ±3)", near(R.manualEV(dy: 480), -8))
check("manual drag stops: 1/3 steps, ±16 at most", near(R.manualEV(dy: -20), 1.0 / 3) && near(R.manualEV(dy: -5000), 16))

// MARK: Exposure response line (ExposureResponseSummary)

let ramp: [(after: Double, product: Double)] = [(-0.3, 1), (-0.1, 1.2), (0, 1.5), (0.1, 1.8), (0.2, 1.95), (0.3, 2.0), (0.4, 2.0), (1.5, 2.0)]
check("settles when within 1/6 stop and staying", near(ExposureResponseSummary.settleSeconds(ramp) ?? -9, 0.1), "\(String(describing: ExposureResponseSummary.settleSeconds(ramp)))")
check("still moving: nil", ExposureResponseSummary.settleSeconds([(0, 1), (0.5, 2), (1, 4)]) == nil)
let line = ExposureResponseSummary.line(commands: 9, kinds: ["compensation"], spanMs: 600, appliedMs: [40, 80, 35], samples: ramp)
check("response line: commands, frame wait, stops, settle, tag",
      line.contains("9 commands (compensation) over 600 ms") && line.contains("median 40 ms, max 80 ms")
      && line.contains("moved by +1.0 stops") && line.contains("settled 100 ms after the last command") && line.hasSuffix("[EXPOSURE_RESPONSE]"), line)
check("clamped at the fastest", R.shutterIndex(startIndex: 3, dx: 5000, count: iphone.count) == 0)
check("clamped at the slowest", R.shutterIndex(startIndex: 3, dx: -5000, count: iphone.count) == iphone.count - 1)
check("ISO follows: 1/125 ISO 400 → 1/500 keeps brightness at ISO 1600",
      near(R.isoFollowing(duration: 1.0 / 500, exposureProduct: 400.0 / 125, minISO: 32, maxISO: 3200), 1600))
check("ISO follows only to the camera's maximum", near(R.isoFollowing(duration: 1.0 / 8000, exposureProduct: 400.0 / 125, minISO: 32, maxISO: 3200), 3200))
check("ISO follows only to the camera's minimum", near(R.isoFollowing(duration: 1, exposureProduct: 400.0 / 125, minISO: 32, maxISO: 3200), 32))

// MARK: Custom exposure fallback

check("custom exposure supported: manual shutter", R.shutterPath(customExposureSupported: true, shutterLimitAvailable: true) == .manual)
check("older camera build (nil): manual (it guards custom exposure itself)", R.shutterPath(customExposureSupported: nil, shutterLimitAvailable: false) == .manual)
check("no custom exposure: the shutter limit, never a custom exposure", R.shutterPath(customExposureSupported: false, shutterLimitAvailable: true) == .shutterLimit)
check("no custom exposure and no shutter limit: nothing set", R.shutterPath(customExposureSupported: false, shutterLimitAvailable: false) == .unavailable)

// MARK: Texts

check("1/500 text", R.shutterText(1.0 / 500) == "1/500")
check("1/4 text", R.shutterText(0.25) == "1/4")
check("0.5 s text", R.shutterText(0.5) == "0.5")
check("1 s text", R.shutterText(1) == "1")
check("EV texts", R.evText(2.0 / 3) == "+0.7" && R.evText(0) == "0.0" && R.evText(-4.0 / 3) == "−1.3" && R.evText(-0.01) == "0.0",
      "\(R.evText(2.0 / 3)) \(R.evText(0)) \(R.evText(-4.0 / 3))")
check("began log line", R.beganLine(axis: .horizontal, x: 120, y: 300, phone: "remote", acting: "shutter speed, ISO following")
      == "touch: full-screen sideways drag began at 120,300 pt: shutter speed, ISO following (remote)")
check("ended log line", R.endedLine(axis: .vertical, from: "EV 0.0", to: "EV +0.7", phone: "camera phone")
      == "touch: full-screen up/down drag ended: EV 0.0 → EV +0.7 (camera phone)")
check("ended log line without a change", R.endedLine(axis: .vertical, from: "EV 0.0", to: nil, phone: "remote").contains("no change"))

// MARK: Throttle

var t = GestureThrottle<Int>(perSecond: 15)
check("the first value goes at once", t.offer(1, now: 10) == 1)
check("a value within 1/15 s is held back", t.offer(2, now: 10.03) == nil && t.pending == 2)
check("held back: due at 1/15 s after the last send", near(t.dueAt ?? 0, 10 + 1.0 / 15))
check("not due before its time", t.due(now: 10.05) == nil)
check("due once the interval has passed", t.due(now: 10.07) == 2 && t.pending == nil)
check("the same value again is not sent", t.offer(2, now: 11) == nil)
var sent = 0
var t2 = GestureThrottle<Int>(perSecond: 15)
for i in 0..<120 { if t2.offer(i, now: Double(i) / 120) != nil { sent += 1 } }   // 120 changes in one second
check("at most 15 a second (16 with the first)", sent <= 16, "\(sent)")
check("the last value always goes out at the end", t2.finish(now: 1.0) == 119 && t2.lastSent == 119)
check("nothing more after the end", t2.finish(now: 1.1) == nil)

// MARK: The app's source

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
func source(_ file: String) -> String { (try? String(contentsOfFile: "\(root)/\(file)", encoding: .utf8)) ?? "" }
let gestures = source("FullScreenGestures.swift"), cameraScreen = source("CameraScreen.swift"), remoteScreen = source("RemoteScreen.swift")
let model = source("CameraModel.swift"), link = source("RemoteLink.swift"), strings = source("Localizable.xcstrings")
check("source: files read", !gestures.isEmpty && !cameraScreen.isEmpty && !model.isEmpty, "run with the DigiScope folder as argument")
check("camera screen: drags in full screen only, not in mounting mode",
      cameraScreen.contains(".fullScreenExposureGestures(phone: \"camera phone\", enabled: fullScreen && !camera.mounting.isOn"))
check("remote screen: drags in full screen only, not in mounting mode",
      remoteScreen.contains(".fullScreenExposureGestures(phone: \"remote\", enabled: fullScreen && state.mounting != true"))
check("camera: reads custom exposure support with the ranges, in both places", model.components(separatedBy: "isExposureModeSupported(.custom)\n").count - 1 >= 2)
check("camera: sends customExposureSupported", model.contains("customExposureSupported: customExposureSupported") && link.contains("var customExposureSupported: Bool? = nil"))
check("gestures: the shutter path is chosen from the camera's support", gestures.contains("Rules.shutterPath(customExposureSupported: s.customExposureSupported"))
check("gestures: a manual shutter command only on the manual path (with ISO following, or ISO Auto's shutter only)",
      gestures.components(separatedBy: "command = .setManualExposure(duration: d").count == 3
      && gestures.contains("case .shutter(let stops, let startIndex, let product")
      && gestures.contains("command = .setManualExposure(duration: d, iso: nil)"))
check("gestures: the 1/15 s cap only for older camera phones on the manual path",
      gestures.contains("cap: s.slowShutter == nil ? Rules.autoSlowest : nil") && gestures.contains("Rules.liveNote(duration: d"))
check("gestures: throttled, last value at the end", gestures.contains("throttle.offer(command") && gestures.contains("throttle.finish("))
check("gestures: start and end logged", gestures.contains("Rules.beganLine(") && gestures.contains("Rules.endedLine("))
check("gestures: the end line carries the finger's track and the commands sent",
      gestures.contains("+ track)") && gestures.contains("command%@ sent") && gestures.contains("translation used"))
check("gestures: manual up/down uses ISO then shutter, sideways the capped stops",
      gestures.contains("Rules.manualBrightness(") && gestures.contains("Rules.dragStops(") && !gestures.contains("Rules.allowedStops("))
check("gestures: manual up/down uses manualEV", gestures.contains("Rules.manualEV(dy:"))
check("gestures: the lift's own position is the final value", gestures.contains("translation = track.endTranslation ?? translation"))
check("camera: exposure commands traced with the camera's frame confirmation",
      model.contains("traceExposureCommand(\"compensation\")") && model.contains("traceExposureCommand(\"manual\")")
      && model.contains("exposureResponse.applied(sentAt: sent)"))
check("strings: the cap and limit notes with Czech",
      ["Slowest while dragging, so the live picture keeps moving", "Brightest this drag can go", "Darkest this drag can go",
       "This camera keeps auto exposure: brightness stays", "Nejdelší čas při tažení"].allSatisfy { strings.contains($0) })
check("strings: the tip and readouts with Czech",
      ["Tip: drag up or down for brightness, sideways for shutter speed.", "\"Shutter limit %@\"", "This camera can't set the shutter speed",
       "Tip: tažením nahoru", "Limit závěrky %@"].allSatisfy { strings.contains($0) })

print(failures == 0 ? "FullScreenGestureCheck: all passed" : "FullScreenGestureCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
