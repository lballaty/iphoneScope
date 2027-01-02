//
// File: Tools/RawCapture/RawRulesCheck/main.swift
// Description: Checks the RAW and high-resolution rules (DigiScope/RawAndResolution.swift, Design/RAW-And-High-Resolution.md)
//              on a Mac: RAW kind chosen from what the camera has (the Bayer / ProRAW choice only where both exist);
//              the plan per mode and zoom (Single and Repeat at 1x in the capture, zoomed Bayer from a whole-sensor
//              capture at 1x, never on a lens-switching camera, ProRAW at any zoom, Burst up to 10 frames and never
//              zoomed with Bayer, Stack as a 16-bit TIFF, Lucky and Video without); the storage guard (1 GB stays
//              free); the photo sizes offered on a 12 MP and a 48 MP sensor (24 MP deferred-only never offered, Full for
//              Single only); the log lines' codes; and a source scan that the app wires them (ProRAW enabled only where
//              supported, the zoom put back after the whole-sensor RAW, PHOTO_SAVED written by the Photos save, the
//              UI hides the kind and size choices on cameras without them). Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/RawRulesCheck Tools/RawCapture/RawRulesCheck/main.swift DigiScope/RawAndResolution.swift \
//                     DigiScope/PhotoNamePattern.swift
//              Run: /tmp/RawRulesCheck DigiScope   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
// Created: 2026-12-30
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 log privacy): the PHOTO_SAVED name shows the session as ‹session› (needs PhotoNamePattern.swift)
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: Kind

check("kind: Bayer chosen, both exist", RawRule.kind(chosen: .bayer, bayer: true, proRAW: true) == .bayer)
check("kind: ProRAW chosen, both exist", RawRule.kind(chosen: .proRAW, bayer: true, proRAW: true) == .proRAW)
check("kind: ProRAW chosen, only Bayer (iPhone 12/13)", RawRule.kind(chosen: .proRAW, bayer: true, proRAW: false) == .bayer)
check("kind: Bayer chosen, only ProRAW (No scope on a Pro)", RawRule.kind(chosen: .bayer, bayer: false, proRAW: true) == .proRAW)
check("kind: none", RawRule.kind(chosen: .bayer, bayer: false, proRAW: false) == nil)
check("choice offered only with both", RawRule.offersKindChoice(bayer: true, proRAW: true)
      && !RawRule.offersKindChoice(bayer: true, proRAW: false) && !RawRule.offersKindChoice(bayer: false, proRAW: true))
check("unknown stored kind reads as Bayer", RawKind.from("nonsense") == .bayer && RawKind.from(nil) == .bayer && RawKind.from("proRAW") == .proRAW)

// MARK: Plan (iPhone 12 / 13: Bayer only)

func plan(_ shot: RawShot, wanted: Bool = true, chosen: RawKind = .bayer, bayer: Bool = true, proRAW: Bool = false,
          zoomed: Bool = false, lensSwitching: Bool = false, burst: Int = 10) -> RawRule.Plan {
    RawRule.plan(shot: shot, wanted: wanted, chosen: chosen, bayer: bayer, proRAW: proRAW, zoomed: zoomed,
                 lensSwitching: lensSwitching, burstShots: burst)
}
check("off: nothing", plan(.single, wanted: false) == RawRule.Plan(skipped: .off))
check("single 1x: Bayer in the capture", plan(.single) == RawRule.Plan(inCapture: .bayer))
check("repeat 1x: Bayer in the capture", plan(.repeatSingle) == RawRule.Plan(inCapture: .bayer))
check("single zoomed: whole sensor after", plan(.single, zoomed: true) == RawRule.Plan(sensorFrameAfter: true))
check("single zoomed: carries Bayer", plan(.single, zoomed: true).kind == .bayer && plan(.single, zoomed: true).takesRaw)
check("repeat zoomed: whole sensor after", plan(.repeatSingle, zoomed: true).sensorFrameAfter)
check("single zoomed on a lens-switching camera: skipped", plan(.single, zoomed: true, lensSwitching: true).skipped == .zoomedLens)
check("burst 1x 10 frames: Bayer in each", plan(.burst, burst: 10) == RawRule.Plan(inCapture: .bayer))
check("burst 11 frames: skipped", plan(.burst, burst: 11).skipped == .burstTooLong)
check("burst zoomed Bayer: skipped", plan(.burst, zoomed: true).skipped == .zoomedBurst)
check("stack: 16-bit TIFF, no frame RAW", plan(.stack) == RawRule.Plan(stackTIFF: true) && !plan(.stack).takesRaw)
check("long stack: 16-bit TIFF", plan(.longStack).stackTIFF)
check("stack: TIFF even on a camera without RAW", plan(.stack, bayer: false).stackTIFF)
check("lucky: none", plan(.lucky).skipped == .mode)
check("video: none", plan(.video).skipped == .mode)
check("no RAW camera: unsupported", plan(.single, bayer: false).skipped == .unsupported)

// MARK: Plan (Pro iPhones: both)

check("ProRAW zoomed: in the capture (no 1x rule)", plan(.single, chosen: .proRAW, proRAW: true, zoomed: true) == RawRule.Plan(inCapture: .proRAW))
check("ProRAW zoomed burst: in each", plan(.burst, chosen: .proRAW, proRAW: true, zoomed: true).inCapture == .proRAW)
check("ProRAW on a lens-switching camera zoomed: in the capture", plan(.single, chosen: .proRAW, bayer: false, proRAW: true, zoomed: true, lensSwitching: true).inCapture == .proRAW)
check("Bayer chosen on a Pro, zoomed: whole sensor", plan(.single, chosen: .bayer, proRAW: true, zoomed: true).sensorFrameAfter)

// MARK: Storage guard

let bayer12 = LargeFileGuard.estimate(rawKind: .bayer, rawPixels: 4032 * 3024)
check("Bayer 12 MP estimate ~24 MB", bayer12 > 20_000_000 && bayer12 < 30_000_000, "\(bayer12)")
let pro48 = LargeFileGuard.estimate(rawKind: .proRAW, rawPixels: 8064 * 6048)
check("ProRAW 48 MP estimate 90-110 MB", pro48 > 90_000_000 && pro48 < 110_000_000, "\(pro48)")
let tiff = LargeFileGuard.estimate(rawKind: nil, rawPixels: 0, tiffPixels: 4032 * 3024)
check("TIFF 12 MP estimate ~73 MB", tiff > 60_000_000 && tiff < 90_000_000, "\(tiff)")
check("guard: plenty free allows", LargeFileGuard.allows(freeBytes: 5_000_000_000, needed: bayer12 * 10))
check("guard: 1.02 GB free refuses 24 MB", !LargeFileGuard.allows(freeBytes: 1_020_000_000, needed: bayer12))
check("guard: exactly reserve + needed allows", LargeFileGuard.allows(freeBytes: 1_000_000_000 + bayer12, needed: bayer12))
check("guard: unknown free allows", LargeFileGuard.allows(freeBytes: nil, needed: pro48))

// MARK: Sizes

let twelve = [PixelSize(width: 4032, height: 3024)]
let iPhone12Sizes = [PixelSize(width: 1920, height: 1440), PixelSize(width: 4032, height: 3024)]
let pro14Sizes = [PixelSize(width: 4032, height: 3024), PixelSize(width: 5712, height: 4284), PixelSize(width: 8064, height: 6048)]
check("12 MP sensor: standard 4032x3024", ResolutionRule.standard(iPhone12Sizes) == twelve[0])
check("12 MP sensor: no Full", !ResolutionRule.offersFull(iPhone12Sizes) && !ResolutionRule.offersFull(twelve))
check("48 MP sensor: standard 12 MP", ResolutionRule.standard(pro14Sizes) == twelve[0])
check("48 MP sensor: Full 8064x6048", ResolutionRule.full(pro14Sizes) == PixelSize(width: 8064, height: 6048))
check("48 MP sensor: 24 MP never used", !ResolutionRule.usable(pro14Sizes).contains(ResolutionRule.deferredOnly))
check("only 24 MP beside 12: no Full", !ResolutionRule.offersFull([twelve[0], ResolutionRule.deferredOnly]))
check("Full applies to Single (48 MP)", ResolutionRule.size(for: .single, choice: .full, sizes: pro14Sizes)?.megapixels == 48)
check("Full applies to Repeat's Single", ResolutionRule.size(for: .repeatSingle, choice: .full, sizes: pro14Sizes)?.width == 8064)
check("Full not for Burst", ResolutionRule.size(for: .burst, choice: .full, sizes: pro14Sizes) == twelve[0])
check("Full not for Stack", ResolutionRule.size(for: .stack, choice: .full, sizes: pro14Sizes) == twelve[0])
check("Full on a 12 MP phone: standard", ResolutionRule.size(for: .single, choice: .full, sizes: iPhone12Sizes) == twelve[0])
check("megapixels as said", twelve[0].megapixels == 12 && ResolutionRule.deferredOnly.megapixels == 24)
check("Android 50 MP sensor: Full 8160x6144", ResolutionRule.full([PixelSize(width: 4080, height: 3072), PixelSize(width: 8160, height: 6144)])?.width == 8160)
check("stored resolution: unknown reads standard", PhotoResolution.from("x") == .standard && PhotoResolution.from("full") == .full)
check("resolution kept per mode", PhotoResolution.key(mode: "scope") != PhotoResolution.key(mode: "noScope"))

// MARK: Log lines

let p1 = RawRule.planLine(.single, plan(.single, zoomed: true), zoom: 2)
check("RAW_PLAN code and words", p1.contains("[RAW_PLAN]") && p1.contains("shot=single") && p1.contains("whole sensor at 1x"), p1)
let p2 = RawRule.planLine(.burst, plan(.burst, burst: 20), zoom: 1)
check("RAW_PLAN says why skipped", p2.contains("no RAW: burst of more than 10 frames"), p2)
let saved = SavedPhotoLine.text(name: "TEST_x", session: "", photo: .init(format: "HEIC", size: twelve[0], bytes: 2_100_000),
                                raw: .init(format: "DNG", size: twelve[0], bytes: 11_800_000), rawKind: .bayer, rawNote: "whole sensor at 1x")
check("PHOTO_SAVED carries format, size, bytes and RAW kind",
      saved.contains("[PHOTO_SAVED]") && saved.contains("photo=HEIC 4032x3024 2.1 MB") && saved.contains("raw=Bayer DNG 4032x3024 11.8 MB")
      && saved.contains("whole sensor"), saved)
let noRaw = SavedPhotoLine.text(name: nil, session: "", photo: .init(format: "TIFF", size: twelve[0], bytes: 50_000_000), raw: nil, rawKind: nil)
check("PHOTO_SAVED without RAW", noRaw.contains("raw=none") && noRaw.contains("photo=TIFF"), noRaw)
// Build 13: the name carries the session the person typed; the log shows it as ‹session›, like "photo name:".
let sessioned = SavedPhotoLine.text(name: "justScope_2027-01-01_2201_Secret-Place_Single_003", session: "Secret Place",
                                    photo: .init(format: "HEIC", size: twelve[0], bytes: 2_100_000), raw: nil, rawKind: nil)
check("PHOTO_SAVED hides the session name", !sessioned.contains("Secret")
      && sessioned.contains("name=justScope_2027-01-01_2201_‹session›_Single_003 "), sessioned)
check("formats from types", SavedPhotoLine.format(uti: "public.heic") == "HEIC" && SavedPhotoLine.format(uti: "com.adobe.raw-image") == "DNG"
      && SavedPhotoLine.format(uti: "public.tiff") == "TIFF")
let res = ResolutionRule.line(mode: "noScope", choice: .full, sizes: pro14Sizes, when: "at start")
check("PHOTO_RESOLUTION line", res.contains("[PHOTO_RESOLUTION]") && res.contains("full=8064x6048") && res.contains("standard=4032x3024"), res)

// MARK: Source scan (the app wires the rules)

if CommandLine.arguments.count > 1 {
    let dir = CommandLine.arguments[1]
    func source(_ name: String) -> String { (try? String(contentsOfFile: "\(dir)/\(name)", encoding: .utf8)) ?? "" }
    let model = source("CameraModel.swift")
    let capture = source("PhotoCapture.swift")
    let panel = source("ControlPanel.swift")
    check("ProRAW enabled only where supported", model.contains("if photoOutput.isAppleProRAWSupported") && model.contains("isAppleProRAWEnabled = true"))
    check("ProRAW format picked with isAppleProRAWPixelFormat", model.contains("AVCapturePhotoOutput.isAppleProRAWPixelFormat"))
    check("the plan decides each shot", model.contains("RawRule.plan(") && model.contains("RawRule.planLine("))
    check("whole-sensor RAW puts the zoom back", model.contains("func takeSensorRaw") && model.contains("zoom put back"))
    check("storage guard consulted", model.contains("LargeFileGuard.allows("))
    check("per-photo size from the rule", model.contains("ResolutionRule.size(for:"))
    check("PHOTO_SAVED written by the Photos save", capture.contains("SavedPhotoLine.text("))
    check("stack TIFF written", model.contains("StackTIFF.encode(") && source("LongStackCapture.swift").contains("StackTIFF.encode("))
    check("kind choice hidden without both", panel.contains("rawKindChoice") && panel.contains("offersKindChoice"))
    check("full resolution hidden without it", panel.contains("fullResolutionPixels") )
} else {
    print("(source scan skipped: pass the DigiScope folder)")
}

print(failures == 0 ? "RawRulesCheck: all passed" : "RawRulesCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
