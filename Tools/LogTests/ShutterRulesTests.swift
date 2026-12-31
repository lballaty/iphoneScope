//
// File: Tools/LogTests/ShutterRulesTests.swift
// Description: Mac regression test of the camera phone's shutter dispatch rules (DigiScope/ShutterRules.swift,
//              compiled with this file by run.sh; CameraModel calls the same functions). The defect (Astro device
//              run 2026-12-14): with pre-capture 1 s on, 8 Single presses in 0.37 s gave 1 taken and 7 refused
//              ("9 photos still being saved"), because pre-capture's 9 live frames counted as 9 full-size photos
//              against the 6-photo bound; and every press would have saved the same second of frames again.
//              Replays that press sequence through the rules: all 8 must be taken, no live frame saved twice;
//              full-size photos must still hold the shutter at the bound; the other refusals are unchanged.
//              Prints PASS/FAIL per case; exit status 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05)
// Created: 2026-12-14
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): the bound is ShutterRules.maxLoad (12 units, RAW 2); 8 quick Single presses all taken
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-06): the remote race (presses
//               1 ms apart, every window claimed before any fetch) through ShutterRules.PreCaptureClaims
//

import Foundation

@main
struct ShutterRulesTests {
    static var failures = 0
    static let limit = ShutterRules.maxLoad   // CameraModel.maxPendingSaves

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    /// The device run's sequence: Single presses `gap` seconds apart, each queueing its pre-capture frames (ring at
    /// 10 frames a second) and its one photo; no save finishes during the burst of presses (they take longer).
    static func replay(presses: Int, gap: Double, preCapture: Double) -> (taken: Int, refused: [String], frames: [Double]) {
        let ring = stride(from: 0.0, through: 100.0, by: 0.1).map { ($0 * 10).rounded() / 10 }   // frame times
        var held = 0, taken = 0
        var refused: [String] = []
        var saved: [Double] = []
        var claims = ShutterRules.PreCaptureClaims()
        for i in 0..<presses {
            let now = 50.0 + Double(i) * gap
            if let reason = ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: i > 0,
                                                    single: true, heldPhotos: held, limit: limit) {
                refused.append(reason)
                continue
            }
            taken += 1
            if preCapture > 0 {
                let window = claims.claim(now: now, duration: preCapture)
                let frames = ring.filter { $0 >= window.from && $0 <= window.to }
                saved += frames
                held += ShutterRules.holdsShutter(.preCaptureFrames, items: frames.count)
            }
            held += ShutterRules.holdsShutter(.photos, items: 1)
        }
        return (taken, refused, saved)
    }

    /// The remote's sequence (final Build 5 device run 2026-12-15): press times as they arrived, every window
    /// claimed before any fetch finishes (the worst interleaving), then the frames fetched for each window.
    static func remoteRace(times: [Double], preCapture: Double) -> [Double] {
        let ring = stride(from: 0.0, through: 100.0, by: 0.1).map { ($0 * 10).rounded() / 10 }
        var claims = ShutterRules.PreCaptureClaims()
        let windows = times.map { claims.claim(now: $0, duration: preCapture) }
        return windows.flatMap { w in ring.filter { $0 >= w.from && $0 <= w.to } }
    }

    static func main() {
        // The device run: 8 presses in 0.37 s with pre-capture 1 s on.
        let run = replay(presses: 8, gap: 0.05, preCapture: 1)
        check("pre-capture on: 8 Single presses 0.05 s apart, all taken (under the \(limit)-unit bound)", run.taken == min(8, limit),
              "taken \(run.taken), refused \(run.refused)")
        check("pre-capture on: no press refused for live frames", !run.refused.contains { $0.contains("9 photos") || $0.contains("10 photos") },
              "\(run.refused)")
        check("pre-capture on: the first press takes the last second (10 or 11 frames)", (10...11).contains(run.frames.filter { $0 <= 50.0 }.count),
              "\(run.frames.filter { $0 <= 50.0 }.count)")
        check("pre-capture on: no live frame saved twice", Set(run.frames).count == run.frames.count,
              "\(run.frames.count) saved, \(Set(run.frames).count) different")
        let plain = replay(presses: 8, gap: 0.05, preCapture: 0)
        check("pre-capture on holds the shutter exactly as off", run.taken == plain.taken && run.refused == plain.refused,
              "on \(run.taken)/\(run.refused), off \(plain.taken)/\(plain.refused)")

        // The weighting itself (the old code counted each live frame as a photo).
        check("live frames never hold the shutter", ShutterRules.holdsShutter(.preCaptureFrames, items: 9) == 0)
        check("full-size photos hold the shutter", ShutterRules.holdsShutter(.photos, items: 3) == 3)
        // Build 13 device run (2026-12-31, C05-fast-single-8): 8 Single presses at 5.5 a second, every save about 1.2 s,
        // so 7 photos were waiting at the 8th press and the old 6-photo bound refused it.
        var load = 0
        var refused = 0
        for _ in 1...8 {
            if ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: true, single: true,
                                       heldPhotos: load, load: load, limit: limit) != nil { refused += 1; continue }
            load += ShutterRules.load(.photos, items: 1, raw: false)
        }
        check("8 quick Single presses, none saved yet: all taken", refused == 0)
        check("a photo with RAW weighs 2", ShutterRules.load(.photos, items: 1, raw: true) == 2)
        // CameraModel keeps the bound as a literal (the Mac connector's mirror is checked against it): the same number.
        let model = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../DigiScope/CameraModel.swift")
        let modelText = (try? String(contentsOf: model, encoding: .utf8)) ?? ""
        check("CameraModel.maxPendingSaves is ShutterRules.maxLoad", modelText.contains("static let maxPendingSaves = \(ShutterRules.maxLoad)\n"),
              "not found in \(model.path)")
        check("live frames weigh nothing, RAW or not", ShutterRules.load(.preCaptureFrames, items: 9, raw: true) == 0)
        check("6 RAW photos waiting hold the shutter (the old bound for RAW)",
              ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: false, single: true,
                                      heldPhotos: 6, load: 6 * ShutterRules.rawWeight, limit: limit) == "6 photos still being saved")
        check("12 processed photos waiting hold the shutter",
              ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: false, single: true,
                                      heldPhotos: 12, load: 12, limit: limit) == "12 photos still being saved")
        check("11 processed photos waiting: taken",
              ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: false, single: true,
                                      heldPhotos: 11, load: 11, limit: limit) == nil)
        check("after one pre-capture press (9 frames + 1 photo) the next Single press is taken",
              ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: true, single: true,
                                      heldPhotos: ShutterRules.holdsShutter(.preCaptureFrames, items: 9) + 1, limit: limit) == nil)

        // The memory bound and the other refusals are unchanged.
        check("photos at the bound: refused", ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: false,
                                                                     single: true, heldPhotos: limit, limit: limit) == "\(limit) photos still being saved")
        check("Burst still finishes its frames first", ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: true,
                                                                              single: false, heldPhotos: 0, limit: limit) == "previous picture still being taken")
        check("Single overlaps a picture still being taken", ShutterRules.busyReason(countingDown: false, waitingForSteady: false, capturing: true,
                                                                                    single: true, heldPhotos: 0, limit: limit) == nil)
        check("timer and steady wait still refuse", ShutterRules.busyReason(countingDown: true, waitingForSteady: false, capturing: false, single: true,
                                                                           heldPhotos: 0, limit: limit) == "timer counting down"
              && ShutterRules.busyReason(countingDown: false, waitingForSteady: true, capturing: false, single: true,
                                         heldPhotos: 0, limit: limit) == "waiting for steady")

        // The remote race: presses at the device run's arrival times (ms after the first: 0, 1, 71, 111, 190, 224, 277),
        // all claimed before any fetch finished. Before the fix the first two both took the same 9 frames (21 in total).
        let race = remoteRace(times: [50.000, 50.001, 50.071, 50.111, 50.190, 50.224, 50.277], preCapture: 1)
        check("remote race: no live frame saved twice", Set(race).count == race.count, "\(race.count) saved, \(Set(race).count) different")
        check("remote race: frames fit the presses' span plus 1 s (≤ 14)", race.count <= 14, "\(race.count)")
        var two = ShutterRules.PreCaptureClaims()
        let first = two.claim(now: 50.000, duration: 1), second = two.claim(now: 50.001, duration: 1)
        check("two presses 1 ms apart: the second window starts after the first ends", second.from > first.to,
              "first \(first), second \(second)")

        // Pre-capture windows.
        check("first press: the whole window", ShutterRules.preCaptureStart(now: 10, duration: 1, previousEnd: nil) == 9)
        check("press 0.05 s later: only frames after the previous press's newest",
              ShutterRules.preCaptureStart(now: 10.05, duration: 1, previousEnd: 10) > 10)
        check("press long after: the whole window again", ShutterRules.preCaptureStart(now: 20, duration: 1, previousEnd: 10) == 19)

        print(failures == 0 ? "shutter rules: all PASS" : "shutter rules: \(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
