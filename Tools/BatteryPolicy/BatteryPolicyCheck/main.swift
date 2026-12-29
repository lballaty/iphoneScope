//
// File: Tools/BatteryPolicy/BatteryPolicyCheck/main.swift
// Description: Mac check of the battery package's decisions (DigiScope/BatteryPolicy.swift): the three location modes
//              (When I move with a precise fix around each photo, Once per session stopping after a 20 m fix or 60 s,
//              Always precise), the remote's asked-for live-picture rate (12 / 4 / 1 / 0, Light remote's cap), the
//              camera's rate under heat, camera pressure and the power saver (0 during Lucky and Stack), the still
//              scene that lets the power saver drop to 10 fps, and the cool-down before a Lucky or Stack run on a hot
//              phone. Also: a simulated hour of an idle remote sends far fewer pictures than build 11's fixed 12 a
//              second.
//              Build and run: swiftc -o /tmp/bp-check Tools/BatteryPolicy/BatteryPolicyCheck/main.swift DigiScope/BatteryPolicy.swift
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/batterypackage)
// Created: 2026-12-27
//

import Foundation

var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

let t0 = Date(timeIntervalSinceReferenceDate: 0)
func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

print("== Location modes")
gate(LocationMode.standard == .whenMoving && LocationMode.from(nil) == .whenMoving && LocationMode.from("bogus") == .whenMoving,
     "default is When I move (also for an unknown stored value)")
gate(LocationMode.allCases.allSatisfy { LocationMode.from($0.rawValue) == $0 }, "stored values round-trip")
let off = LocationPlan.plan(mode: .alwaysPrecise, wanted: false, now: at(0), startedAt: at(0), bestAccuracyM: nil, boostUntil: nil)
gate(!off.run, "setting off, camera stopped or not allowed: location stops in every mode")
let precise = LocationPlan.plan(mode: .alwaysPrecise, wanted: true, now: at(3600), startedAt: at(0), bestAccuracyM: 5, boostUntil: nil)
gate(precise.run && precise.accuracyM == 0 && precise.distanceFilterM == 5, "Always precise: best accuracy, 5 m filter, all the time (build 11)")
var once = LocationPlan.plan(mode: .oncePerSession, wanted: true, now: at(5), startedAt: at(0), bestAccuracyM: 65, boostUntil: nil)
gate(once.run && once.accuracyM == 0, "Once per session: runs at best accuracy until a good fix")
once = LocationPlan.plan(mode: .oncePerSession, wanted: true, now: at(8), startedAt: at(0), bestAccuracyM: 12, boostUntil: nil)
gate(!once.run, "Once per session: stops after a fix of 20 m or better")
once = LocationPlan.plan(mode: .oncePerSession, wanted: true, now: at(61), startedAt: at(0), bestAccuracyM: 48, boostUntil: nil)
gate(!once.run, "Once per session: stops after 60 s with the best fix it got")
once = LocationPlan.plan(mode: .oncePerSession, wanted: true, now: at(30), startedAt: at(0), bestAccuracyM: nil, boostUntil: nil)
gate(once.run, "Once per session: keeps trying in its first 60 s while there is no fix")
once = LocationPlan.plan(mode: .oncePerSession, wanted: true, now: at(61), startedAt: at(0), bestAccuracyM: nil, boostUntil: nil)
gate(!once.run, "Once per session: stops at 60 s even with no fix at all (review 2026-12-27: GPS ran for ever indoors)")
// A fix's place in the session (review 2026-12-27; Android LocationPlan.ONCE_SEED_MAX_AGE_MS).
gate(!LocationPlan.fixCountsForSession(fixTime: at(-7200), now: at(1), sessionStart: at(0)),
     "a 2-hour-old cached seed fix never counts for the session (never completes Once per session)")
gate(!LocationPlan.fixCountsForSession(fixTime: at(-30), now: at(1), sessionStart: at(0)),
     "a fix from before the session started does not count")
gate(LocationPlan.fixCountsForSession(fixTime: at(5), now: at(6), sessionStart: at(0)), "a fix made in this session counts")
gate(!LocationPlan.fixCountsForSession(fixTime: at(5), now: at(200), sessionStart: at(0)), "a fix over 2 min old at its arrival does not count")
// A photo's position ("When I move"; Android LocationPlan.shotFixGood / lateFixForShot).
gate(LocationPlan.shotFixGood(age: 30, accuracyM: 12), "a 30 s old, 12 m fix is good for a photo as it is")
gate(!LocationPlan.shotFixGood(age: 30, accuracyM: 100), "a 30 s old coarse (±100 m) fix is not: the press asks for a precise one")
gate(!LocationPlan.shotFixGood(age: 90, accuracyM: 8), "a 90 s old fix is not good for a photo as it is")
gate(!LocationPlan.shotFixGood(age: nil, accuracyM: nil), "no fix: not good")
gate(LocationPlan.stationaryFixGood(fixTime: at(10), trackingSince: at(0), accuracyM: 9),
     "a precise fix the phone has not moved away from (updates ran since) is kept, however old (no drop at the shutter)")
gate(!LocationPlan.stationaryFixGood(fixTime: at(10), trackingSince: at(20), accuracyM: 9),
     "a fix from before updates last (re)started is not taken as stationary")
gate(!LocationPlan.stationaryFixGood(fixTime: at(10), trackingSince: at(0), accuracyM: 100),
     "a coarse fix is not taken as stationary")
gate(!LocationPlan.stationaryFixGood(fixTime: at(10), trackingSince: nil, accuracyM: 9), "updates not running: not stationary")
gate(LocationPlan.lateFixForShot(press: at(100), fixTime: at(101), accuracyM: 6), "a precise fix made 1 s after the press is bound to the photo")
gate(!LocationPlan.lateFixForShot(press: at(100), fixTime: at(102), accuracyM: 6), "a fix made 2 s after the press is too late for it")
gate(!LocationPlan.lateFixForShot(press: at(100), fixTime: at(30), accuracyM: 6), "a fix made 70 s before the press is too old")
gate(!LocationPlan.lateFixForShot(press: at(100), fixTime: at(100.5), accuracyM: 80), "a late fix worse than 50 m is not bound")
gate(LocationPlan.shotWait == 1.5 && LocationPlan.shotFixMaxAge == 60 && LocationPlan.shotFixMaxAccuracyM == 50 && LocationPlan.seedMaxAge == 120,
     "same limits as Android (1.5 s wait, 60 s, 50 m, 2 min seed)")
var move = LocationPlan.plan(mode: .whenMoving, wanted: true, now: at(3), startedAt: at(0), bestAccuracyM: nil, boostUntil: nil)
gate(move.run && move.accuracyM == 0, "When I move: a precise first fix")
move = LocationPlan.plan(mode: .whenMoving, wanted: true, now: at(30), startedAt: at(0), bestAccuracyM: 8, boostUntil: nil)
gate(move.run && move.accuracyM == 100 && move.distanceFilterM == 30, "When I move: then coarse, updating after 30 m of walking")
move = LocationPlan.plan(mode: .whenMoving, wanted: true, now: at(300), startedAt: at(0), bestAccuracyM: 8, boostUntil: at(310))
gate(move.run && move.accuracyM == 0 && move.distanceFilterM == 0, "When I move: best accuracy for 15 s around a photo")
move = LocationPlan.plan(mode: .whenMoving, wanted: true, now: at(311), startedAt: at(0), bestAccuracyM: 8, boostUntil: at(310))
gate(move.accuracyM == 100, "When I move: coarse again after the photo's 15 s")
move = LocationPlan.plan(mode: .whenMoving, wanted: true, now: at(90), startedAt: at(0), bestAccuracyM: 70, boostUntil: nil)
gate(move.accuracyM == 100, "When I move: no good first fix in 60 s goes coarse anyway (a poor sky doesn't keep GPS on)")

print("== Remote's asked-for rate")
gate(StreamRate.requested(screenOn: false, inUse: true, sinceTouch: 0, light: false) == 0, "screen off or app in the background: 0")
gate(StreamRate.requested(screenOn: true, inUse: true, sinceTouch: 600, light: false) == 12, "loupe, focus helper or a drag: 12")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 2, light: false) == 12, "within 5 s of a touch: 12")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 30, light: false) == 4, "idle: 4")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 121, light: false) == 1, "2 min without a touch: 1")
gate(StreamRate.requested(screenOn: true, inUse: true, sinceTouch: 0, light: true) == 4, "Light remote caps at 4 even while used")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 200, light: true) == 1, "Light remote idle still drops to 1")

gate(StreamRate.ackDelay(requested: 12, sinceLastAck: 0.01) == 0, "acknowledgement at 12: at once (build 11)")
gate(abs((StreamRate.ackDelay(requested: 4, sinceLastAck: 0.05) ?? -1) - 0.2) < 1e-9, "acknowledgement at 4: a picture 0.05 s after the last waits 0.2 s")
gate(StreamRate.ackDelay(requested: 1, sinceLastAck: 2) == 0, "acknowledgement at 1: a picture 2 s after the last at once")
gate(StreamRate.ackDelay(requested: 0, sinceLastAck: 0) == nil, "rate 0: no acknowledgement (an older camera falls back to 1 a second)")
gate(StreamRate.ackDelay(requested: 4, sinceLastAck: .infinity) == 0, "the first picture is acknowledged at once")

print("== Camera's rate")
gate(StreamRate.camera(requested: nil, thermalCap: 12, pressureCap: nil, saverCap: nil, heavyRun: false) == 12,
     "an older remote that asks nothing: the camera's own cap (as build 11)")
gate(StreamRate.camera(requested: 4, thermalCap: 12, pressureCap: nil, saverCap: nil, heavyRun: false) == 4, "honours the remote's request")
gate(StreamRate.camera(requested: 12, thermalCap: 8, pressureCap: nil, saverCap: 6, heavyRun: false) == 6, "the power saver's 6 wins")
gate(StreamRate.camera(requested: 12, thermalCap: 12, pressureCap: StreamRate.pressureCap(.serious), saverCap: nil, heavyRun: false) == 4,
     "camera pressure serious: 4")
gate(StreamRate.pressureCap(.nominal) == nil && StreamRate.pressureCap(.shutdown) == 0, "pressure nominal: no cap; shutdown: 0")
gate(StreamRate.camera(requested: 12, thermalCap: 12, pressureCap: nil, saverCap: nil, heavyRun: true) == 0, "Lucky or Stack run: stream paused")
gate(CameraPressure.from(name: "Serious") == .serious && CameraPressure.from(name: "?") == .nominal && CameraPressure.fair < .critical,
     "pressure level names and order")

/// One hour of an idle remote (one touch at the start), against build 11's 12 a second.
var pictures = 0.0
var s = 0.0
while s < 3600 {
    pictures += StreamRate.requested(screenOn: true, inUse: false, sinceTouch: s, light: false)
    s += 1
}
let build11 = 12.0 * 3600
gate(pictures < build11 / 10, String(format: "an idle hour sends %.0f pictures, build 11 sent %.0f (%.0f%% of it)", pictures, build11, pictures / build11 * 100))

print("== Still scene")
var still = StaticScene()
for i in 0..<20 { still.feed(changed: 0.0005, phoneStill: true, at: at(Double(i) * 0.5)) }
gate(still.isStatic(at: at(10)), "picture and phone still for 10 s: still")
still.touched(at: at(10.2))
gate(!still.isStatic(at: at(15)), "a touch starts the 10 s again")
var moving = StaticScene()
for i in 0..<40 { moving.feed(changed: i % 7 == 0 ? 0.05 : 0.0005, phoneStill: true, at: at(Double(i) * 0.5)) }
gate(!moving.isStatic(at: at(20)), "something moving in the picture every few seconds: not still")
var shaking = StaticScene()
for i in 0..<40 { shaking.feed(changed: 0, phoneStill: i % 9 != 0, at: at(Double(i) * 0.5)) }
gate(!shaking.isStatic(at: at(20)), "phone handled every few seconds: not still")

print("== Cool-down between Lucky and Stack runs")
gate(HeavyRunCooldown.wait(hot: false, lastEnded: at(0), now: at(1)) == 0, "phone not hot: no wait")
gate(HeavyRunCooldown.wait(hot: true, lastEnded: nil, now: at(1)) == 0, "hot, but the first run: no wait")
gate(HeavyRunCooldown.wait(hot: true, lastEnded: at(0), now: at(20)) == 40, "hot, 20 s after the last run: waits 40 s")
gate(HeavyRunCooldown.wait(hot: true, lastEnded: at(0), now: at(90)) == 0, "hot, 90 s after: no wait")
gate(HeavyRunCooldown.wait(hot: true, lastEnded: at(10), now: at(0)) == 60, "clock went back: at most the full pause")

print(failures.isEmpty ? "BATTERY POLICY: PASS" : "BATTERY POLICY: FAIL (\(failures.count))")
exit(failures.isEmpty ? 0 : 1)
