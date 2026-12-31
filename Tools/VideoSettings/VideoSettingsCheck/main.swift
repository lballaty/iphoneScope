//
// File: Tools/VideoSettings/VideoSettingsCheck/main.swift
// Description: Mac check of the video settings' rules (DigiScope/VideoSettings.swift, Design/Video-Settings.md):
//              the format chosen for each setting on iPhone 12/13-like format lists (4:3 only, the 16:9 video a centre
//              crop), every fallback and its reason, the offered choices, the crop and the live mask, the bitrate and
//              MB a minute, minutes that fit, the slowest shutter for a frame rate, the heat advice, frame-by-frame
//              stepping, the stabilisation default per Scope mode and decoding of old or unknown stored values.
//              The same cases run on Android in VideoSettingsTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): where the Photo / Video switch sits (PhotoVideoSwitchLayout)
//

import Foundation
import CoreGraphics

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func near(_ a: Double, _ b: Double, _ tol: Double = 1e-6) -> Bool { abs(a - b) <= tol }

// An iPhone 12/13 wide camera's formats as AVFoundation lists them (sizes, fps ranges, stabilisation), shortened.
let iphone: [VideoFormatCandidate] = [
    .init(index: 0, width: 640, height: 480, minFPS: 1, maxFPS: 30, stabilization: [.standard], binned: true),
    .init(index: 1, width: 1280, height: 720, minFPS: 1, maxFPS: 240, stabilization: [.standard], binned: true),
    .init(index: 2, width: 1920, height: 1080, minFPS: 1, maxFPS: 60, stabilization: [.standard, .cinematic]),
    .init(index: 3, width: 1920, height: 1440, minFPS: 1, maxFPS: 60, stabilization: [.standard, .cinematic], fullRange: false),
    .init(index: 4, width: 1920, height: 1440, minFPS: 1, maxFPS: 60, stabilization: [.standard, .cinematic], fullRange: true),
    .init(index: 5, width: 3840, height: 2160, minFPS: 1, maxFPS: 60, stabilization: [.standard, .cinematic]),
    .init(index: 6, width: 4032, height: 3024, minFPS: 1, maxFPS: 30, stabilization: [.standard]),
]

// Usable: 4:3 only.
check("usable formats are the 4:3 ones", VideoFormatRules.usable(iphone).map(\.index) == [0, 3, 4, 6],
      "\(VideoFormatRules.usable(iphone).map(\.index))")
check("offered resolutions: 720p, 1080p, 4K", VideoFormatRules.offeredResolutions(iphone) == [.hd720, .hd1080, .uhd4k])
check("frame rates at 1080p: 24 25 30 60 (no 120: only a 16:9 format has it)",
      VideoFormatRules.offeredFrameRates(iphone, resolution: .hd1080) == [24, 25, 30, 60],
      "\(VideoFormatRules.offeredFrameRates(iphone, resolution: .hd1080))")
check("frame rates at 4K: 24 25 30", VideoFormatRules.offeredFrameRates(iphone, resolution: .uhd4k) == [24, 25, 30])
check("stabilisation at 4K 30: Off, Standard (no Cinematic on 4032x3024)",
      VideoFormatRules.offeredStabilization(iphone, resolution: .uhd4k, fps: 30) == [.off, .standard])
check("stabilisation at 1080p 30: all three",
      VideoFormatRules.offeredStabilization(iphone, resolution: .hd1080, fps: 30) == [.off, .standard, .cinematic])

// The default setting in Scope.
if let c = VideoFormatRules.choose(VideoSettings(), scopeMode: "scope", candidates: iphone) {
    check("default: 1080p 30 fps from 1920x1440 full range", c.resolution == .hd1080 && c.fps == 30 && c.candidate.index == 4,
          "\(c.resolution) \(c.fps) #\(c.candidate.index)")
    check("default in Scope: stabilisation Off", c.stabilization == .off)
    check("default: no fallbacks", c.fallbacks.isEmpty, "\(c.fallbacks)")
    let crop = c.crop
    check("crop 1920x1080 at 0,180", crop.width == 1920 && crop.height == 1080 && crop.x == 0 && crop.y == 180, "\(crop)")
    let line = VideoFormatRules.logLine(c, codec: "hvc1", hevc: true, sound: false)
    check("log line names the format, crop, bitrate and code", line.contains("[VIDEO_FORMAT]") && line.contains("from 1920x1440")
          && line.contains("crop 1920x1080 at 0,180") && line.contains("~8.0 Mb/s") && line.contains("fallbacks: none"), line)
} else { check("default chosen", false) }
check("No scope: stabilisation Standard by default",
      VideoFormatRules.choose(VideoSettings(), scopeMode: "noScope", candidates: iphone)?.stabilization == .standard)
check("unknown Scope mode reads as Scope (Off)", VideoFormatRules.defaultStabilization(scopeMode: nil) == .off)

// 4K.
if let c = VideoFormatRules.choose(VideoSettings(resolution: .uhd4k, fps: 30), scopeMode: "scope", candidates: iphone) {
    check("4K 30 from 4032x3024", c.candidate.index == 6 && c.fps == 30 && c.fallbacks.isEmpty, "#\(c.candidate.index) \(c.fallbacks)")
    check("4K crop 4032x2268 band holds 3840x2160", c.crop.width == 4032 && c.crop.height == 2268 && c.crop.y == 378, "\(c.crop)")
}
if let c = VideoFormatRules.choose(VideoSettings(resolution: .uhd4k, fps: 60), scopeMode: "scope", candidates: iphone) {
    check("4K 60 falls back to 4K 30 (the size is kept)", c.resolution == .uhd4k && c.fps == 30, "\(c.resolution) \(c.fps)")
    check("4K 60 fallback says why", c.fallbacks == ["60 fps not offered at 4K: 30 fps"], "\(c.fallbacks)")
}
if let c = VideoFormatRules.choose(VideoSettings(resolution: .uhd4k, fps: 30, stabilization: .cinematic), scopeMode: "scope", candidates: iphone) {
    check("4K Cinematic falls back to Standard", c.stabilization == .standard && c.fallbacks.count == 1, "\(c.stabilization) \(c.fallbacks)")
}
if let c = VideoFormatRules.choose(VideoSettings(resolution: .hd1080, fps: 120), scopeMode: "scope", candidates: iphone) {
    check("1080p 120 falls back to 60", c.fps == 60 && c.candidate.index == 4, "\(c.fps) #\(c.candidate.index)")
}
if let c = VideoFormatRules.choose(VideoSettings(resolution: .hd720, fps: 25), scopeMode: "scope", candidates: iphone) {
    check("720p 25 from the 1920x1440 format (640x480 cannot hold 1280x720)", c.candidate.width == 1920 && c.fps == 25, "\(c.candidate)")
}
// A phone without a large 4:3 format.
let small: [VideoFormatCandidate] = [
    .init(index: 0, width: 1440, height: 1080, minFPS: 15, maxFPS: 30, stabilization: []),
    .init(index: 1, width: 3840, height: 2160, minFPS: 15, maxFPS: 30, stabilization: [.standard]),
]
check("no 4:3 format holds 1080p: only 720p offered", VideoFormatRules.offeredResolutions(small) == [.hd720])
if let c = VideoFormatRules.choose(VideoSettings(resolution: .uhd4k, fps: 30, stabilization: .standard), scopeMode: "scope", candidates: small) {
    check("4K on it falls back twice to 720p", c.resolution == .hd720 && c.fallbacks.count == 3, "\(c.resolution) \(c.fallbacks)")
    check("…and Standard to Off", c.stabilization == .off)
}
check("no usable format: nil", VideoFormatRules.choose(VideoSettings(), scopeMode: nil, candidates: [iphone[1]]) == nil)
// A newer phone with a fast 4:3 format: 120 fps offered.
let fast = iphone + [.init(index: 7, width: 1920, height: 1440, minFPS: 1, maxFPS: 120, stabilization: [.standard], binned: true)]
check("a 120 fps 4:3 format: 120 offered", VideoFormatRules.offeredFrameRates(fast, resolution: .hd1080).contains(120))
check("30 fps still from the 60 fps format, not the binned 120",
      VideoFormatRules.choose(VideoSettings(), scopeMode: "scope", candidates: fast)?.candidate.index == 4)

// Live mask: upright 3:4 picture, the 16:9 band runs full height, narrower width.
let m = VideoFormatRules.uprightMask(frameWidth: 1920, frameHeight: 1440)
check("mask: full height, 75 % width centred", near(m.y, 0) && near(m.height, 1) && near(m.width, 0.75) && near(m.x, 0.125), "\(m)")

// Bitrate and sizes.
let b1080 = VideoFormatRules.bitrate(width: 1920, height: 1080, fps: 30, hevc: true)
check("1080p 30 HEVC ~8 Mb/s", abs(b1080 - 8_000_000) < 100_000, "\(b1080)")
check("H.264 twice HEVC", VideoFormatRules.bitrate(width: 1920, height: 1080, fps: 30, hevc: false) == b1080 * 2 ||
      abs(VideoFormatRules.bitrate(width: 1920, height: 1080, fps: 30, hevc: false) - b1080 * 2) <= 1)
let b4k60 = VideoFormatRules.bitrate(width: 3840, height: 2160, fps: 60, hevc: true)
check("4K 60 HEVC between 40 and 60 Mb/s (Apple ~53)", b4k60 > 40_000_000 && b4k60 < 60_000_000, "\(b4k60)")
check("60 MB a minute at 8 Mb/s", near(VideoFormatRules.megabytesPerMinute(videoBitrate: 8_000_000, sound: false), 60))
check("sound adds ~1 MB a minute", near(VideoFormatRules.megabytesPerMinute(videoBitrate: 8_000_000, sound: true), 60.96))
check("minutes that fit keep 500 MB", VideoFormatRules.minutesThatFit(freeBytes: 6_500_000_000, videoBitrate: 8_000_000, sound: false) == 100)
check("nothing fits under 500 MB", VideoFormatRules.minutesThatFit(freeBytes: 400_000_000, videoBitrate: 8_000_000, sound: false) == 0)

// Shutter while recording.
check("slowest shutter at 30 fps: 1/30", near(VideoFormatRules.slowestShutter(fps: 30), 1.0 / 30))
check("1/15 s at 30 fps is shortened to 1/30", VideoFormatRules.shutterForRecording(1.0 / 15, fps: 30).map { near($0, 1.0 / 30) } == true)
check("1/60 s at 60 fps fits", VideoFormatRules.shutterForRecording(1.0 / 60, fps: 60) == nil)
check("1/30 s at 60 fps is shortened to 1/60", VideoFormatRules.shutterForRecording(1.0 / 30, fps: 60).map { near($0, 1.0 / 60) } == true)

// Heat.
check("nominal: no advice", VideoFormatRules.heatAdvice(thermalState: 0, resolution: .uhd4k, fps: 60, stabilization: .cinematic) == nil)
check("fair with 1080p 30: no advice", VideoFormatRules.heatAdvice(thermalState: 1, resolution: .hd1080, fps: 30, stabilization: .standard) == nil)
check("fair with 4K: warned before throttling", VideoFormatRules.heatAdvice(thermalState: 1, resolution: .uhd4k, fps: 30, stabilization: .off) == .warmHeavy)
check("fair with 60 fps: warned", VideoFormatRules.heatAdvice(thermalState: 1, resolution: .hd720, fps: 60, stabilization: .off) == .warmHeavy)
check("fair with Cinematic: warned", VideoFormatRules.heatAdvice(thermalState: 1, resolution: .hd1080, fps: 30, stabilization: .cinematic) == .warmHeavy)
check("serious: hot", VideoFormatRules.heatAdvice(thermalState: 2, resolution: .hd720, fps: 24, stabilization: .off) == .hot)
check("critical: critical", VideoFormatRules.heatAdvice(thermalState: 3, resolution: .hd720, fps: 24, stabilization: .off) == .critical)
let light = VideoFormatRules.lighter(VideoSettings(resolution: .uhd4k, fps: 60, sound: true, stabilization: .cinematic))
check("lighter: 1080p 30 Standard, sound kept", light == VideoSettings(resolution: .hd1080, fps: 30, sound: true, stabilization: .standard), "\(light)")
check("dropped 2: no warning, 3: warning", !VideoFormatRules.droppedWorthWarning(2) && VideoFormatRules.droppedWorthWarning(3))
check("dropped 3 of 150 frames = 2 %", near(VideoFormatRules.droppedPercent(dropped: 3, seconds: 5, fps: 30), 2))

// Frame stepping.
check("frame at 0 s is 0", VideoFrameStep.frame(at: 0, fps: 30) == 0)
check("frame at 0.40 s, 30 fps, is 12", VideoFrameStep.frame(at: 0.4, fps: 30) == 12)
check("frame 12's seek time lands inside it", VideoFrameStep.frame(at: VideoFrameStep.time(ofFrame: 12, fps: 30), fps: 30) == 12)
check("every frame's seek lands on itself (29.97 fps)",
      (0..<300).allSatisfy { VideoFrameStep.frame(at: VideoFrameStep.time(ofFrame: $0, fps: 29.97), fps: 29.97) == $0 })
check("5 s at 30 fps = 150 frames", VideoFrameStep.frameCount(duration: 5, fps: 30) == 150)
check("step back from 0 stays 0", VideoFrameStep.step(0, by: -1, frameCount: 150) == 0)
check("step past the end stays on the last", VideoFrameStep.step(149, by: 1, frameCount: 150) == 149)
check("log text", VideoFrameStep.logText(frame: 12, of: 150, fps: 30) == "frame 13 of 150 · 0:00.40", VideoFrameStep.logText(frame: 12, of: 150, fps: 30))

// Manual settings held while recording.
func hold(_ kind: String, manual: Bool = false, locked: Bool = false, wbAuto: Bool = true, focus: Bool = false) -> VideoRecordingHold.Held? {
    VideoRecordingHold.refusal(kind: kind, manualExposure: manual, exposureLocked: locked, whiteBalanceAuto: wbAuto, focusLocked: focus)
}
check("auto exposure refused with manual exposure", hold("autoExposure", manual: true) == .exposure)
check("auto exposure allowed when already auto", hold("autoExposure") == nil)
check("unlocking AE refused, locking allowed", hold("toggleExposureLock", locked: true) == .exposure && hold("toggleExposureLock") == nil)
check("auto white balance refused when set by hand", hold("autoWhiteBalance", wbAuto: false) == .whiteBalance)
check("tap on the picture refused with locked focus", hold("focusAt", focus: true) == .focus)
check("tap on the picture refused with manual exposure", hold("focusAt", manual: true) == .exposure)
check("tap on the picture allowed when all is automatic", hold("focusAt") == nil)
check("manual value changes allowed", hold("setManualExposure", manual: true) == nil && hold("setLensPosition", focus: true) == nil
      && hold("setWhiteBalance", wbAuto: false) == nil)
check("refusal log line", VideoRecordingHold.logLine(.exposure, kind: "autoExposure", source: "remote").contains("[VIDEO_EXPOSURE]"))

// What the remote is told.
if let o = VideoOffered.make(settings: VideoSettings(resolution: .uhd4k, fps: 60, sound: true), scopeMode: "scope", candidates: iphone,
                             hevc: true, microphones: [.init(id: "built-in", name: "iPhone Microphone")], freeBytes: 10_000_000_000) {
    check("offered: used is 4K 30 after the fallback", o.used?.resolution == .uhd4k && o.used?.fps == 30, "\(String(describing: o.used))")
    check("offered: 4K frame rates", o.frameRates == [24, 25, 30])
    check("offered: one microphone = no choice", o.microphones.isEmpty)
    check("offered: minutes fit", (o.minutesFit ?? 0) > 30 && (o.minutesFit ?? 0) < 60, "\(String(describing: o.minutesFit)) at \(o.megabytesPerMinute) MB/min")
} else { check("offered made", false) }
check("level fill: -50 dBFS empty, 0 full", AudioLevelRule.fill(dBFS: -50) == 0 && AudioLevelRule.fill(dBFS: 0) == 1)
check("level bands", AudioLevelRule.band(dBFS: -20) == .normal && AudioLevelRule.band(dBFS: -6) == .loud && AudioLevelRule.band(dBFS: -1) == .clipping)
check("level quantised to 2 dB", AudioLevelRule.quantised(-31.2) == -32 && AudioLevelRule.quantised(-80) == -50)

// Stored values.
let stored = VideoSettings(resolution: .uhd4k, fps: 25, sound: true, stabilization: .cinematic, microphone: "usb-1")
check("round trip", VideoSettings.load(stored.stored) == stored)
let newer = #"{"resolution":"8K","fps":30,"sound":true,"stabilization":"Hyper","future":1}"#.data(using: .utf8)
let read = VideoSettings.load(newer)
check("a newer phone's unknown values fall back, the rest kept",
      read.resolution == .hd1080 && read.sound && read.stabilization == nil && read.fps == 30, "\(read)")
check("nothing stored: the defaults (1080p 30, sound off, mode default)", VideoSettings.load(nil) == VideoSettings())
check("an absurd frame rate is clamped", VideoSettings.load(#"{"fps":10000}"#.data(using: .utf8)).fps == 240)
check("log text names the mode default",
      VideoSettings().logText(scopeMode: "scope") == "1080p 30 fps, sound off, stabilisation Off (mode default)",
      VideoSettings().logText(scopeMode: "scope"))

// Where the Photo / Video switch sits (build 13 device regression 2026-12-31: on the iPhone 12 at 320 x 693 pt it covered
// 10 % of the 187 x 249 pt photo and lay under the drift arrow).
do {
    let phone = CGRect(x: 66, y: 134, width: 187, height: 249)   // camera phone, panel open, measured on the iPhone 12
    let p = PhotoVideoSwitchLayout.place(picture: phone)
    check("320 pt camera phone: in the left margin", p?.placement == .margin, "\(String(describing: p))")
    if let p {
        let frame = CGRect(x: p.centre.x - p.size.width / 2, y: p.centre.y - p.size.height / 2, width: p.size.width, height: p.size.height)
        check("margin: covers none of the photo", frame.intersection(phone).isNull || frame.intersection(phone).width <= 0, "\(frame)")
        check("margin: inside the screen (x >= 0)", frame.minX >= 0, "\(frame)")
        check("margin: bottom at the photo's bottom", abs(frame.maxY - phone.maxY) < 0.01, "\(frame)")
        check("margin: buttons at least 44 pt", PhotoVideoSwitchLayout.button >= 44)
        check("margin: the drift arrow is not lifted", PhotoVideoSwitchLayout.driftLift(p) == 0)
    }
    let full = CGRect(x: 0, y: 139, width: 320, height: 427)    // a photo the full width: no margin
    let q = PhotoVideoSwitchLayout.place(picture: full)
    check("full-width photo: inside", q?.placement == .inside, "\(String(describing: q))")
    if let q {
        check("inside: under 4 % of the photo (so never an overlay ERROR at 5 %)", q.share < 0.04 && (q.share * 100).rounded() < 5, "\(q.share)")
        check("inside: drift arrow lifted by its height and the gap", PhotoVideoSwitchLayout.driftLift(q) == Double(q.size.height) + PhotoVideoSwitchLayout.gap)
        let frame = CGRect(x: q.centre.x - q.size.width / 2, y: q.centre.y - q.size.height / 2, width: q.size.width, height: q.size.height)
        check("inside: wholly inside the photo", full.contains(frame), "\(frame)")
    }
    let small = CGRect(x: 0, y: 100, width: 240, height: 320)   // no margin, and 92 x 48 would be 5.8 %
    check("small photo with no margin: not shown", PhotoVideoSwitchLayout.place(picture: small) == nil)
    check("not shown: the drift arrow stays", PhotoVideoSwitchLayout.driftLift(nil) == 0)
    check("log line: margin", PhotoVideoSwitchLayout.logText(p, picture: phone, phone: "camera phone")
          == "photo/video switch [PHOTO_VIDEO_PLACE] (camera phone): in the margin left of the photo 187x249 pt, 48x92 pt, covers 0 % of it",
          PhotoVideoSwitchLayout.logText(p, picture: phone, phone: "camera phone"))
    check("log line: not shown names the share", PhotoVideoSwitchLayout.logText(nil, picture: small, phone: "remote").contains("5.8 %"),
          PhotoVideoSwitchLayout.logText(nil, picture: small, phone: "remote"))
    // The E29 suggestion chip (bottom centre) clears the drift arrow, else an inside switch, else sits at the bottom.
    check("chip above the drift arrow", PhotoVideoSwitchLayout.chipLift(driftShown: true, driftLift: 0, switchResult: p) == 38)
    check("chip above a lifted drift arrow and the inside switch",
          PhotoVideoSwitchLayout.chipLift(driftShown: true, driftLift: PhotoVideoSwitchLayout.driftLift(q), switchResult: q) == 54 + 38)
    check("chip above the inside switch, no drift arrow", PhotoVideoSwitchLayout.chipLift(driftShown: false, driftLift: 0, switchResult: q) == 54)
    check("chip at the bottom: nothing there", PhotoVideoSwitchLayout.chipLift(driftShown: false, driftLift: 0, switchResult: p) == 0)
    let ipad = CGRect(x: 129, y: 60, width: 623, height: 831)  // iPad Air remote, sideways
    check("iPad remote: in the margin", PhotoVideoSwitchLayout.place(picture: ipad)?.placement == .margin)
}

print(failures == 0 ? "VideoSettingsCheck: all passed" : "VideoSettingsCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
