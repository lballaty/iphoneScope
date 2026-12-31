//
// File: Tools/VideoSettings/FrameRateExposureCheck/main.swift
// Description: Mac check of the frame-rate change in every exposure state (DigiScope/FrameRateExposure.swift,
//              Design/Frame-Rate-Exposure.md). Reproduces the build 13 regression crash (2026-12-31 03:12:45, iPhone 12,
//              SIGABRT in setActiveVideoMaxFrameDuration): manual 1/502 s ISO 5804 held on the photo format, then Video
//              mode at 30 fps on a format whose ISO tops out at 3168, and slow shutter's 1/4 s meeting a 30 fps frame. The
//              held exposure must be brought inside the format and the frame before the durations change, the same rate
//              must not touch the camera again, and the log line must carry the values. Also the screen's manual exposure
//              brought inside a new format's ranges (shown ISO 5805 while the camera ran 3168). Source scan of
//              DigiScope/*.swift: every frame-duration assignment is inside CameraModel.setFrameDurations (the diagnostic
//              exposure probe, which runs with auto exposure, is the one named exception), setFrameRate and the power
//              saver cap go through it, and applyVideoFormat publishes the new format's ranges.
//              Build and run: swiftc -o /tmp/fre-check Tools/VideoSettings/FrameRateExposureCheck/main.swift DigiScope/FrameRateExposure.swift
//              then /tmp/fre-check DigiScope
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes)
// Created: 2026-12-31
//

import Foundation

var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

// iPhone 12 wide camera, the 1920x1440 video format of the crash (ISO 34…3168) and the 4032x3024 photo format.
let video = (minD: 1.0 / 46_000, maxD: 1.0, minI: Float(34), maxI: Float(3168))

print("== the crash: ISO 5804 held, Video mode at 30 fps")
let crash = FrameRateExposure.safe(duration: 1.0 / 502, iso: 5804, minDuration: video.minD, maxDuration: video.maxD,
                                   minISO: video.minI, maxISO: video.maxI, longestFrame: 1.0 / 30)
gate(crash.iso == 3168, "ISO brought to the format's maximum (got \(crash.iso))")
gate(abs(crash.duration - 1.0 / 502) < 1e-12, "a shutter shorter than the frame is kept (got \(crash.duration))")
gate(crash.changed, "the change is reported (warning in the log)")

print("== slow shutter meets a 30 fps frame")
let slow = FrameRateExposure.safe(duration: 0.25, iso: 800, minDuration: video.minD, maxDuration: video.maxD,
                                  minISO: video.minI, maxISO: video.maxI, longestFrame: 1.0 / 30)
gate(abs(slow.duration - 1.0 / 30) < 1e-12, "1/4 s shortened to the frame, 1/30 s (got \(slow.duration))")
gate(slow.iso == 800, "an ISO inside the format is kept")
gate(slow.changed, "reported")

print("== format default (no explicit longest frame)")
let dflt = FrameRateExposure.safe(duration: 0.25, iso: 800, minDuration: video.minD, maxDuration: video.maxD,
                                  minISO: video.minI, maxISO: video.maxI, longestFrame: nil)
gate(abs(dflt.duration - 0.25) < 1e-12 && !dflt.changed, "inside the format and no frame bound: untouched")
let tiny = FrameRateExposure.safe(duration: 1e-7, iso: 10, minDuration: video.minD, maxDuration: video.maxD,
                                  minISO: video.minI, maxISO: video.maxI, longestFrame: 1.0 / 240)
gate(abs(tiny.duration - video.minD) < 1e-12 && tiny.iso == 34, "too short / too low brought up to the format's minimum")
let silly = FrameRateExposure.safe(duration: .nan, iso: .infinity, minDuration: video.minD, maxDuration: video.maxD,
                                   minISO: video.minI, maxISO: video.maxI, longestFrame: 1.0 / 30)
gate(silly.duration >= video.minD && silly.duration <= 1.0 / 30 && silly.iso >= 34 && silly.iso <= 3168,
     "values the camera reports as nan / infinite still give a valid exposure")
let narrow = FrameRateExposure.safe(duration: 0.5, iso: 100, minDuration: 0.01, maxDuration: 1, minISO: 50, maxISO: 100,
                                    longestFrame: 0.001)
gate(narrow.duration == 0.01, "a frame shorter than the format's shortest shutter: the shortest shutter (never below it)")

print("== the same rate again touches nothing")
gate(!FrameRateExposure.needsChange(currentMin: 1.0 / 30, currentMax: 1.0 / 30, askedMin: 1.0 / 30, askedMax: 1.0 / 30),
     "30 fps on a camera at 30 fps: no change (the exposure is not dropped to automatic for a moment)")
gate(FrameRateExposure.needsChange(currentMin: 1.0 / 30, currentMax: 1.0 / 15, askedMin: 1.0 / 30, askedMax: 1.0 / 30),
     "longest frame differs: change")
gate(FrameRateExposure.needsChange(currentMin: 1.0 / 30, currentMax: 1.0 / 30, askedMin: nil, askedMax: nil),
     "back to the format default: change")
gate(!FrameRateExposure.needsChange(currentMin: nil, currentMax: nil, askedMin: nil, askedMax: nil), "default to default: none")

print("== log line")
let line = FrameRateExposure.logLine(reason: "video 30 fps, Video mode", askedMin: 1.0 / 30, askedMax: 1.0 / 30, custom: true,
                                     held: (1.0 / 502, 5804), plan: crash)
print("    \(line)")
gate(line.contains("[FRAME_RATE_EXPOSURE]") && line.contains("1/30 s") && line.contains("ISO 5804") && line.contains("ISO 3168"),
     "carries the code, the frame, the held and the safe values")
gate(line.contains("exposure automatic while the frame changed"), "says the exposure stepped through automatic")
let fits = FrameRateExposure.logLine(reason: "video 30 fps", askedMin: 1.0 / 30, askedMax: 1.0 / 30, custom: true,
                                     held: (1.0 / 120, 400), plan: nil)
gate(fits.contains("fits, untouched") && !fits.contains("automatic"), "held values that fit: logged as untouched, no step through automatic (\(fits))")
let plain = FrameRateExposure.logLine(reason: "full rate", askedMin: nil, askedMax: nil, custom: false, held: nil, plan: nil)
gate(plain.contains("format default") && plain.contains("untouched"), "auto exposure: says untouched (\(plain))")

print("== the screen's manual exposure inside a new format (shown ISO 5805, camera 3168)")
let shown = FrameRateExposure.safe(duration: 1.0 / 500, iso: 5805, minDuration: video.minD, maxDuration: 30, minISO: video.minI,
                                   maxISO: video.maxI, longestFrame: nil)
gate(shown.iso == 3168 && abs(shown.duration - 1.0 / 500) < 1e-12, "shown ISO follows the camera, shutter kept")
let longExposure = FrameRateExposure.safe(duration: 8, iso: 400, minDuration: video.minD, maxDuration: 30, minISO: video.minI,
                                          maxISO: video.maxI, longestFrame: nil)
gate(!longExposure.changed, "a Long exposure shutter within the offered 30 s is not cut")

// Source scan.
let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
print("== source scan of \(dir)")
let files = (try? FileManager.default.contentsOfDirectory(atPath: dir))?.filter { $0.hasSuffix(".swift") } ?? []
gate(!files.isEmpty, "found the app's Swift files")
var outside: [String] = []
var cameraModel = ""
for f in files {
    guard let text = try? String(contentsOfFile: "\(dir)/\(f)", encoding: .utf8) else { continue }
    if f == "CameraModel.swift" { cameraModel = text }
    if f == "ExposureProbe.swift" { continue }   // diagnostic probe, auto exposure throughout (named exception)
    // Inside the helper: from its declaration until its braces close again.
    var depth = 0, inHelper = false
    for (n, raw) in text.components(separatedBy: "\n").enumerated() {
        let l = raw.trimmingCharacters(in: .whitespaces)
        if l.hasPrefix("nonisolated static func setFrameDurations(") { inHelper = true; depth = 0 }
        if l.hasPrefix("//") { continue }
        if (l.contains("activeVideoMinFrameDuration =") || l.contains("activeVideoMaxFrameDuration =")) && !inHelper {
            outside.append("\(f):\(n + 1): \(l)")
        }
        if inHelper {
            depth += l.filter { $0 == "{" }.count - l.filter { $0 == "}" }.count
            if depth <= 0 && l.contains("}") { inHelper = false }
        }
    }
}
gate(outside.isEmpty, "frame durations set only in CameraModel.setFrameDurations\(outside.isEmpty ? "" : ": " + outside.joined(separator: "; "))")
func body(_ name: String) -> String {
    guard let r = cameraModel.range(of: name) else { return "" }
    return String(cameraModel[r.lowerBound...].prefix(4000))
}
gate(body("static func setFrameRate(").contains("setFrameDurations("), "setFrameRate goes through setFrameDurations")
gate(body("func applyCameraFrameCap(").contains("setFrameDurations("), "the power saver cap goes through setFrameDurations")
let helper = body("nonisolated static func setFrameDurations(")
gate(helper.contains("FrameRateExposure.safe(") && helper.contains(".continuousAutoExposure") && helper.contains("setExposureModeCustom("),
     "the helper brings the custom exposure inside, steps through automatic and puts it back")
gate(helper.contains("FrameRateExposure.logLine("), "the helper logs the values")
// Device run 2026-12-31 03:55: stepping through automatic on every change made the next call read the automatic values
// in flight (1/120 s ISO 33) and put them back as the manual exposure. Only out-of-range values may step through.
if let fitsAt = helper.range(of: ").changed {"), let autoAt = helper.range(of: ".continuousAutoExposure") {
    gate(fitsAt.lowerBound < autoAt.lowerBound, "held values that fit are left alone before any step through automatic")
} else {
    gate(false, "the helper checks whether the held values fit before stepping through automatic")
}
// Device run 2026-12-31 04:12: a manual white balance set at launch was carried over the format change as the camera's
// old gains (4095 K instead of 4465 K). The person's temperature and tint are carried by value.
gate(cameraModel.contains("restore(carried, on: d, fps: made.fps, manualWB: manualWB)")
     && cameraModel.contains("restore(carried, on: d, fps: nil, manualWB: manualWB)")
     && cameraModel.contains("whiteBalance == .manual ? (temperature, tint) : nil"),
     "a format change carries the manual white balance as set, both ways")
gate(cameraModel.contains("self.applyExposureRanges(") && cameraModel.contains("func applyExposureRanges("),
     "applyVideoFormat publishes the new format's exposure ranges to the screen")

print(failures.isEmpty ? "ALL PASS" : "\(failures.count) FAILED")
exit(failures.isEmpty ? 0 : 1)
