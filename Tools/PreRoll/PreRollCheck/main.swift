//
// File: Tools/PreRoll/PreRollCheck/main.swift
// Description: Mac check of video pre-roll and "Sharpest from before the press" (DigiScope/PreRoll.swift, J11): the offered
//              lengths, the ring's trim (covers N seconds, at most one segment extra, a memory cap), the save plan at a
//              press (which segments, where the clip starts, short rings), when armed pre-roll disarms (battery, heat),
//              the sharpest-frame choice and its tally; then a real encode through VideoRecorder's segmented mode:
//              synthetic 30 fps frames for 16 s, a 5 s pre-roll press at 12 s, 3 s more, finish, export: the saved .mov must
//              be about pre-roll + recorded length (8 s), and the ring must have held no more than ~6 s before the press.
//              Prints the encoder's bytes a second (memory estimate for Design/Pre-Capture.md).
//              Then a short encode with a video settings plan: the writer's size, crop, rate and bitrate follow the plan and
//              the saved clip has no sound track.
//              Build and run: swiftc -o /tmp/preroll-check Tools/PreRoll/PreRollCheck/main.swift DigiScope/PreRoll.swift DigiScope/VideoRecorder.swift DigiScope/VideoSettings.swift
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 13
//               integration): the planned encode (video settings with pre-roll); builds with VideoSettings.swift
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import AVFoundation
import CoreImage
import Foundation

var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}
func near(_ a: Double, _ b: Double, _ tol: Double = 0.0001) -> Bool { abs(a - b) <= tol }

typealias Seg = PreRollRules.Segment

print("Offered lengths")
gate(PreRollRules.choices.first == 0, "off is a choice and the first")
gate(PreRollRules.offered.allSatisfy { $0 <= PreRollRules.offeredMaximum }, "nothing above the offered maximum (\(PreRollRules.offeredMaximum) s)")
gate(PreRollRules.rounded(12) == 10 && PreRollRules.rounded(-3) == 0 && PreRollRules.rounded(999) == PreRollRules.offeredMaximum,
     "rounded: 12 -> 10, -3 -> off, 999 -> the maximum")

print("Ring trim")
func ring(_ n: Int, from t0: Double = 100, seg: Double = 1, bytes: Int = 1000) -> [Seg] {
    (0..<n).map { Seg(start: t0 + Double($0) * seg, duration: seg, bytes: bytes) }
}
// 15 one-second segments 100..115, keep 10 s at now = 115: the oldest kept segment must start at or before 105.
var r = ring(15)
var drop = PreRollRules.dropCount(r, keep: 10, now: 115)
gate(drop == 5 && r[drop].start == 105, "15 s held, keep 10: drops 5, keeps from 105 (got \(drop))")
gate(115 - r[drop].start >= 10, "what is kept still covers 10 s")
drop = PreRollRules.dropCount(r, keep: 10, now: 115.5)
gate(r[drop].start <= 105.5 && 115.5 - r[drop].start < 11.5, "at most one segment beyond the 10 s (now 115.5 keeps from \(r[drop].start))")
gate(PreRollRules.dropCount(ring(3), keep: 10, now: 103) == 0, "a short ring is kept whole")
gate(PreRollRules.dropCount(ring(1), keep: 0.1, now: 200) == 0, "the newest segment is never dropped")
r = ring(30, bytes: 10_000_000)
drop = PreRollRules.dropCount(r, keep: 30, now: 130, maximumBytes: 50_000_000)
gate(r.count - drop == 5, "memory cap: 10 MB segments, 50 MB cap keeps 5 (kept \(r.count - drop))")

print("Simulated 60 s armed, keep 10 s")
var held: [Seg] = []
var most = 0
var shortAt: [Int] = []
for i in 0..<60 {
    held.append(Seg(start: 100 + Double(i), duration: 1, bytes: 1))
    held.removeFirst(PreRollRules.dropCount(held, keep: 10, now: held.last!.end))
    most = max(most, held.count)
    if i >= 10, held.last!.end - held.first!.start < 10 { shortAt.append(i + 1) }
}
gate(shortAt.isEmpty, "from 10 s on, every second covers 10 s\(shortAt.isEmpty ? "" : " (short at \(shortAt))")")
gate(most <= 11, "never more than 11 one-second segments held (most \(most))")

print("Save plan")
r = ring(12)   // 100 .. 112
var plan = PreRollRules.savePlan(r, press: 111.4, preRoll: 5)
gate(plan.firstSegment == 6 && near(plan.keptStart, 106) && near(plan.trimStart, 106.4) && near(plan.preRollSeconds, 5),
     "press 111.4, 5 s: keep from segment 106, trim to 106.4, 5 s before the press (\(plan))")
gate(near(PreRollRules.trimOffset(plan), 0.4), "trim 0.4 s off the saved file's start")
gate(near(PreRollRules.expectedSeconds(plan, lastFrame: 114.4), 8), "clip to 114.4 is 8 s")
plan = PreRollRules.savePlan(ring(3), press: 103, preRoll: 10)
gate(plan.firstSegment == 0 && near(plan.trimStart, 100) && near(plan.preRollSeconds, 3),
     "armed only 3 s: the clip starts at the oldest frame with 3 s before the press")
plan = PreRollRules.savePlan([], press: 50, preRoll: 10)
gate(near(plan.preRollSeconds, 0) && near(plan.trimStart, 50), "nothing held: no pre-roll, the clip starts at the press")
plan = PreRollRules.savePlan(r, press: 106, preRoll: 5)
gate(plan.firstSegment == 1 && near(plan.trimStart, 101), "a wanted start exactly on a segment start keeps that segment")

print("Disarm")
gate(PreRollRules.disarmReason(batteryPercent: 80, charging: false, heat: .fair) == nil, "80 %, fair: stays armed")
gate(PreRollRules.disarmReason(batteryPercent: 80, charging: false, heat: .serious) == .heat, "serious heat disarms")
gate(PreRollRules.disarmReason(batteryPercent: 15, charging: false, heat: .nominal) == .battery, "15 % not charging disarms")
gate(PreRollRules.disarmReason(batteryPercent: 10, charging: true, heat: .nominal) == nil, "10 % but charging stays armed")
gate(PreRollRules.disarmReason(batteryPercent: nil, charging: false, heat: .nominal) == nil, "battery unknown (Mac): stays armed")
gate(PreRollRules.ringBytes(seconds: 30, bitsPerSecond: 12_000_000) == 46_500_000, "30 s at 12 Mbit/s needs 46.5 MB")

print("Sharpest from before the press")
gate(PreCaptureBest.sharpest([]) == nil, "no frames: none")
gate(PreCaptureBest.sharpest([1, 5, 3]) == 1, "the sharpest")
gate(PreCaptureBest.sharpest([4, 2, 4]) == 2, "a tie goes to the frame nearest the press")
var tally = PreCaptureBest.Tally()
tally.add(before: 5, atPress: 4); tally.add(before: 3, atPress: 4); tally.add(before: 3, atPress: nil)
gate(tally.compared == 2 && tally.beforeSharper == 1, "tally counts comparisons with a frame at the press only")
gate(tally.line.contains("1 of 2"), "tally line: \(tally.line)")

print("Real encode: segmented VideoRecorder, 5 s pre-roll")
let width = 1280, height = 960, fps = 30.0
let context = CIContext()
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("preroll-check-\(UUID().uuidString)")
try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tmp) }

func frame(_ i: Int) -> CVPixelBuffer {
    var pb: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA,
                        [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &pb)
    let image = CIImage(color: CIColor(red: Double(i % 30) / 30, green: 0.4, blue: 0.6))
        .cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
        .composited(over: CIImage(color: .black))
    let bar = CIImage(color: .white).cropped(to: CGRect(x: (i * 13) % width, y: 0, width: 40, height: height))
    context.render(bar.composited(over: image).cropped(to: CGRect(x: 0, y: 0, width: width, height: height)), to: pb!)
    return pb!
}

let keep = 5.0
let preRing = PreRollRing(keepSeconds: keep)
let t0 = 1000.0
let pressAt = t0 + 12, endAt = t0 + 15
var heldBeforePress = 0.0
var pressPlan: PreRollRules.SavePlan?
do {
    let rec = try VideoRecorder(ring: preRing, segmentSeconds: PreRollRules.segmentSeconds, sourceWidth: width,
                                sourceHeight: height, transform: .identity)
    var i = 0
    while true {
        let t = t0 + Double(i) / fps
        if t > endAt + 0.0001 { break }
        if pressPlan == nil, t >= pressAt {
            heldBeforePress = preRing.held.seconds
            pressPlan = preRing.press(at: pressAt, directory: tmp)
        }
        var waited = 0
        while !rec.readyForMore, waited < 2000 { usleep(1000); waited += 1 }
        rec.append(frame(i), time: CMTime(seconds: t, preferredTimescale: 600), context: context, frameInterval: 1 / fps, adjust: nil)
        i += 1
    }
    gate(rec.framesDropped == 0, "no frames dropped (written \(rec.framesWritten), dropped \(rec.framesDropped))")
    let sem = DispatchSemaphore(value: 0)
    var finishError: Error?
    rec.finishSegments { finishError = $0; sem.signal() }
    sem.wait()
    gate(finishError == nil, "writer finished (\(finishError?.localizedDescription ?? "ok")), \(rec.segmentsOut) segments")
    gate(heldBeforePress >= keep - 0.05 && heldBeforePress <= keep + PreRollRules.segmentSeconds + 0.6,
         String(format: "before the press the ring held %.2f s (keep %.0f s, at most one segment extra + one in progress)", heldBeforePress, keep))
    let closed = preRing.close()
    gate(closed.error == nil && closed.url != nil, "pre-roll file complete (\(closed.error ?? "ok"))")
    if let url = closed.url, let plan = closed.plan {
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        let fileSeconds = endAt - plan.keptStart
        print(String(format: "  info  pre-roll file %d bytes for %.1f s at %dx%d HEVC/H.264: %.1f Mbit/s (30 s ring ~ %.0f MB)",
                     bytes, fileSeconds, width, height, Double(bytes) * 8 / fileSeconds / 1e6,
                     Double(PreRollRules.ringBytes(seconds: 30, bitsPerSecond: Double(bytes) * 8 / fileSeconds)) / 1e6))
        let out = tmp.appendingPathComponent("saved.mov")
        let sem2 = DispatchSemaphore(value: 0)
        var saved: Double = -1
        var exportError: String?
        let metadataItem = AVMutableMetadataItem()
        metadataItem.keySpace = .quickTimeMetadata
        metadataItem.key = "com.apple.quicktime.description" as NSString
        metadataItem.value = "preroll-check" as NSString
        Task {
            do { saved = try await VideoRecorder.exportPreRoll(file: url, trimOffset: PreRollRules.trimOffset(plan),
                                                               metadata: [metadataItem], to: out) }
            catch { exportError = error.localizedDescription }
            sem2.signal()
        }
        sem2.wait()
        let expected = PreRollRules.expectedSeconds(plan, lastFrame: endAt)
        gate(exportError == nil, "export to .mov (\(exportError ?? "ok"))")
        gate(abs(saved - expected) <= 0.25 && abs(saved - 8) <= 0.25,
             String(format: "saved clip %.2f s, expected %.2f s (5 s pre-roll + 3 s recorded)", saved, expected))
        gate(near(plan.preRollSeconds, keep, 0.001), String(format: "plan gives %.2f s before the press", plan.preRollSeconds))
        // Phone hold (Design/Phone-Hold.md): the clip is turned to the hold at the press on a passthrough composition,
        // whatever the writer was armed with; same length, track transform as asked.
        for (hold, wantA, wantB) in [(0, 1.0, 0.0), (180, -1.0, 0.0), (90, 0.0, 1.0)] {
            let turnedOut = tmp.appendingPathComponent("saved-hold-\(hold).mov")
            let sem3 = DispatchSemaphore(value: 0)
            var facts: (seconds: Double, a: Double, b: Double)? = nil
            var turnError: String?
            Task {
                do {
                    let s = try await VideoRecorder.exportPreRoll(file: url, trimOffset: PreRollRules.trimOffset(plan), metadata: [metadataItem],
                                                                  to: turnedOut, rotation: Double(hold) * .pi / 180)
                    let t = try await AVURLAsset(url: turnedOut).loadTracks(withMediaType: .video).first?.load(.preferredTransform) ?? .identity
                    facts = (s, Double(t.a), Double(t.b))
                } catch { turnError = error.localizedDescription }
                sem3.signal()
            }
            sem3.wait()
            gate(turnError == nil && facts.map { abs($0.seconds - saved) <= 0.1 && near($0.a, wantA, 0.001) && near($0.b, wantB, 0.001) } == true,
                 String(format: "pre-roll turned to hold %d°: %@", hold,
                        turnError ?? facts.map { String(format: "%.2f s (unturned %.2f s), transform a %.2f b %.2f", $0.seconds, saved, $0.a, $0.b) } ?? "no facts"))
        }
    }
} catch {
    gate(false, "segmented recorder could not start: \(error.localizedDescription)")
}

// Build 13 merge: the armed pre-roll records with the video settings (Design/Video-Settings.md): the writer gets the
// recording's plan (16:9 centre band, size, rate, bitrate); its segments never carry sound, even with sound on.
print("Real encode: segmented VideoRecorder with a video settings plan (720p 30 fps, sound asked)")
do {
    let ring2 = PreRollRing(keepSeconds: 1)
    let plan = VideoRecorder.Plan(width: 1280, height: 720, fps: 30, bitrate: 6_000_000, sound: true)
    let rec = try VideoRecorder(ring: ring2, segmentSeconds: PreRollRules.segmentSeconds, sourceWidth: width,
                                sourceHeight: height, transform: .identity, plan: plan)
    gate(rec.width == 1280 && rec.height == 720 && rec.fps == 30 && rec.bitrate == 6_000_000,
         "planned writer: \(rec.width)x\(rec.height) \(rec.fps) fps, bitrate \(rec.bitrate ?? 0)")
    gate(Int(rec.sourceCrop.width) == 1280 && Int(rec.sourceCrop.height) == 720, "the frame's centred 16:9 band (\(rec.sourceCrop))")
    gate(!rec.hasAudio, "no sound track in the pre-roll's segments")
    let start2 = 2000.0, press2 = start2 + 2, end2 = start2 + 3
    var j = 0, plan2: PreRollRules.SavePlan?
    while true {
        let t = start2 + Double(j) / fps
        if t > end2 + 0.0001 { break }
        if plan2 == nil, t >= press2 { plan2 = ring2.press(at: press2, directory: tmp) }
        var waited = 0
        while !rec.readyForMore, waited < 2000 { usleep(1000); waited += 1 }
        rec.append(frame(j), time: CMTime(seconds: t, preferredTimescale: 600), context: context, frameInterval: 1 / fps, adjust: nil)
        j += 1
    }
    let sem = DispatchSemaphore(value: 0)
    var finishError: Error?
    rec.finishSegments { finishError = $0; sem.signal() }
    sem.wait()
    let closed = ring2.close()
    gate(finishError == nil && closed.url != nil, "planned pre-roll file complete (\(finishError?.localizedDescription ?? closed.error ?? "ok"))")
    if let url = closed.url, let p = closed.plan {
        let out = tmp.appendingPathComponent("saved-planned.mov")
        let sem2 = DispatchSemaphore(value: 0)
        var facts = ""
        Task {
            do {
                _ = try await VideoRecorder.exportPreRoll(file: url, trimOffset: PreRollRules.trimOffset(p), metadata: [], to: out)
                let asset = AVURLAsset(url: out)
                let v = try await asset.loadTracks(withMediaType: .video)
                let a = try await asset.loadTracks(withMediaType: .audio)
                let size = try await v.first?.load(.naturalSize) ?? .zero
                facts = "\(Int(size.width))x\(Int(size.height)) audio \(a.count)"
            } catch { facts = "error \(error.localizedDescription)" }
            sem2.signal()
        }
        sem2.wait()
        gate(facts == "1280x720 audio 0", "planned clip saved at the plan's size without sound (\(facts))")
    }
} catch {
    gate(false, "planned segmented recorder could not start: \(error.localizedDescription)")
}

print(failures.isEmpty ? "PreRollCheck: all passed" : "PreRollCheck: \(failures.count) FAILED")
exit(failures.isEmpty ? 0 : 1)
