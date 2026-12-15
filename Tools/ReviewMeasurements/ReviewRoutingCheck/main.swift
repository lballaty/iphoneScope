//
// File: Tools/ReviewMeasurements/ReviewRoutingCheck/main.swift
// Description: Mac proof of where the review module opens and of the "photo just taken" timing
//              (DigiScope/Review/ReviewRouting.swift), with pass/fail gates:
//              - every "Save photos on" choice x device gives the operator's rule: review only where photos are
//                saved; the icon hidden elsewhere, except the remote's quick check (kept in every mode);
//              - the module offers the quick check on the remote only, and only with a last photo;
//              - the shutter time is read from the photo's own EXIF to the hundredth, with and without an offset;
//              - the verdict: arrived when found, waiting before the limit, missing at the limit;
//              - the always-on lines carry the times.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/reviewrouting-check Tools/ReviewMeasurements/ReviewRoutingCheck/main.swift \
//                  DigiScope/Review/ReviewRouting.swift
//                /tmp/reviewrouting-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-08): strip texts are translatable
//

import CoreGraphics
import Foundation
import ImageIO

setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func gate(_ ok: Bool, _ text: String) {
    print("\(ok ? "PASS" : "FAIL") \(text)")
    if !ok { failures += 1 }
}

print("== Where review opens (Save photos on x device)")
typealias A = ReviewRouting.IconAction
// (setting, savesOnCamera, savesOnRemote, camera icon, remote icon with a last photo, remote icon without)
let table: [(String, Bool, Bool, A, A, A)] = [
    ("Camera phone", true, false, .module, .quickCheck, .hidden),
    ("Remote", false, true, .hidden, .module, .module),
    ("Both", true, true, .module, .module, .module),
]
for (name, cam, rem, camera, remoteWith, remoteWithout) in table {
    let c = ReviewRouting.iconAction(on: .cameraPhone, savesOnCamera: cam, savesOnRemote: rem, hasLastPhoto: true)
    let r1 = ReviewRouting.iconAction(on: .remote, savesOnCamera: cam, savesOnRemote: rem, hasLastPhoto: true)
    let r0 = ReviewRouting.iconAction(on: .remote, savesOnCamera: cam, savesOnRemote: rem, hasLastPhoto: false)
    gate(c == camera && r1 == remoteWith && r0 == remoteWithout,
         "\(name): camera phone \(c), remote \(r1) (no last photo: \(r0))")
}
gate(ReviewRouting.iconAction(on: .mac, savesOnCamera: true, savesOnRemote: false, hasLastPhoto: false) == .module,
     "Mac: always the module")
gate(ReviewRouting.moduleOffersQuickCheck(on: .remote, hasLastPhoto: true)
     && !ReviewRouting.moduleOffersQuickCheck(on: .remote, hasLastPhoto: false)
     && !ReviewRouting.moduleOffersQuickCheck(on: .cameraPhone, hasLastPhoto: true),
     "quick check offered inside the module on the remote only, with a last photo")

print("\n== Shutter time from the photo's EXIF")
func photo(exif: [CFString: Any]) -> Data {
    let ctx = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let out = NSMutableData()
    let dest = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImagePropertyExifDictionary: exif] as CFDictionary)
    _ = CGImageDestinationFinalize(dest)
    return out as Data
}
let utc = TimeZone(identifier: "UTC")!
let expected = ISO8601DateFormatter().date(from: "2026-12-15T09:30:15Z")!
let withOffset = photo(exif: [kCGImagePropertyExifDateTimeOriginal: "2026:12:15 10:30:15",
                              kCGImagePropertyExifSubsecTimeOriginal: "437",
                              kCGImagePropertyExifOffsetTimeOriginal: "+01:00"])
let t1 = JustTaken.shutterTime(of: withOffset, timeZone: utc)
gate(t1.map { abs($0.timeIntervalSince(expected) - 0.437) < 0.001 } == true,
     "with offset +01:00 and subseconds: \(t1.map { "\($0)" } ?? "nil") + \(t1.map { String(format: "%.3f", $0.timeIntervalSince(expected)) } ?? "-") s (expected +0.437)")
let noOffset = photo(exif: [kCGImagePropertyExifDateTimeOriginal: "2026:12:15 09:30:15", kCGImagePropertyExifSubsecTimeOriginal: "05"])
let t2 = JustTaken.shutterTime(of: noOffset, timeZone: utc)
gate(t2.map { abs($0.timeIntervalSince(expected) - 0.05) < 0.001 } == true, "no offset, device zone, subseconds \"05\" = 0.05 s")
gate(JustTaken.shutterTime(of: photo(exif: [:])) == nil && JustTaken.shutterTime(of: Data([1, 2, 3])) == nil,
     "no EXIF time or unreadable bytes: nil, no crash")
gate(JustTaken.timeZoneFrom("-05:30")?.secondsFromGMT() == -19800 && JustTaken.timeZoneFrom("bad") == nil, "offset text parsed")

print("\n== Verdict and log lines")
gate(JustTaken.verdict(found: true, elapsed: 30) == .arrived, "found: arrived (even late)")
gate(JustTaken.verdict(found: false, elapsed: 9.9) == .waiting, "not found before 10 s: waiting")
gate(JustTaken.verdict(found: false, elapsed: 10) == .missing, "not found at 10 s: missing")
let saved = expected.addingTimeInterval(1.2)
let arrived = JustTaken.arrivedLine(ref: "ABCD1234", device: .remote, shutter: expected, saved: saved, found: saved.addingTimeInterval(0.35))
gate(arrived == "just-taken: ABCD1234 in Photos on the remote, 1.55 s after the shutter, 0.35 s after saving", "arrival line: \(arrived)")
let missing = JustTaken.missingLine(ref: "ABCD1234", device: .cameraPhone, shutter: expected, saved: saved, now: saved.addingTimeInterval(10))
gate(missing.contains("NOT in Photos on the camera phone 10.0 s after saving (11.2 s after the shutter)"), "missing line: \(missing)")

print("\n== Warning on the strip below the photo (since Build 5 95e4534)")
let camWarn = JustTaken.warning(.cameraPhone), remWarn = JustTaken.warning(.remote)
// The strip texts are translatable (Build 7); here, with no translation, they read as the English source.
func stripText(_ problem: String, shownOnRemote: Bool) -> String? {
    JustTaken.stripText(problem, shownOnRemote: shownOnRemote).map { String(localized: $0) }
}
let s1 = stripText(camWarn, shownOnRemote: false), s2 = stripText(camWarn, shownOnRemote: true)
let s3 = stripText(remWarn, shownOnRemote: true), s4 = stripText(remWarn, shownOnRemote: false)
gate(s1 == "Last photo not in Photos" && s3 == "Last photo not in Photos", "own device: \(s1 ?? "nil") / \(s3 ?? "nil")")
gate(s2 == "Not in camera phone's Photos" && s4 == "Not in the remote's Photos", "other device named: \(s2 ?? "nil") / \(s4 ?? "nil")")
gate([s1, s2, s3, s4].allSatisfy { ($0?.count ?? 99) <= 30 }, "every strip text within 30 characters (strip's longest line)")
gate(JustTaken.stripText("Photos access is off", shownOnRemote: false) == nil, "a transfer problem is not taken for ours (keeps \"Not saved on the remote\")")
gate(camWarn.contains("camera phone") && !camWarn.contains("this device"), "warning names the device: \(camWarn)")

print(failures == 0 ? "\nALL GATES PASSED" : "\n\(failures) GATE(S) FAILED")
exit(failures == 0 ? 0 : 1)
