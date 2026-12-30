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
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               geofix): a photo's accuracy (50 m preferred, up to 100 m on timeout, worse left out, truthful logs) and
//               the status's usable-fix rule
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/focusstreamrate): focusing by hand keeps the full rate (overlays, 20 s touch hold, a changing
//               picture up to 10 min after a touch), PictureActivity (noise, defocus, shake, slow turn, size change), and
//               the regression for the field report of 2026-12-29: 3 min without a touch while focusing ⇒ 12 a second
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

print("== A photo's accuracy (lead decision 2026-12-29; Android ShotLocationPolicyTest)")
let pr = at(1000)
var dec = LocationPlan.decideShotFix(press: pr, pressFix: (at(990), 90), pressFixStationary: false, lateFix: (at(1000.8), 40))
gate(dec.source == .late && dec.accuracyM == 40, "50 m preferred: a 40 m fix 0.8 s after the press beats a 90 m press fix")
dec = LocationPlan.decideShotFix(press: pr, pressFix: (at(970), 20), pressFixStationary: false, lateFix: (at(1000.5), 90))
gate(dec.source == .press, "a press fix good for a photo is kept over a 90 m late one")
gate(LocationPlan.lateFixForShot(press: pr, fixTime: at(1000.5), accuracyM: 50) && !LocationPlan.lateFixForShot(press: pr, fixTime: at(1000.5), accuracyM: 100),
     "only a 50 m fix ends the wait early; 100 m waits for the timeout")
dec = LocationPlan.decideShotFix(press: pr, pressFix: (at(995), 100), pressFixStationary: false, lateFix: nil)
gate(dec.source == .press && dec.accuracyM == 100 && dec.log.hasPrefix("location recorded: best available fix ±100 m")
     && dec.log.contains("accuracy written into the photo") && dec.omitted == nil,
     "up to 100 m on timeout: the emulator's ±100 m fix is written, its accuracy in the photo (\(dec.log))")
dec = LocationPlan.decideShotFix(press: pr, pressFix: (at(995), 95), pressFixStationary: false, lateFix: (at(1001), 70))
gate(dec.source == .late && dec.accuracyM == 70, "the better of a 95 m press fix and a 70 m late one")
dec = LocationPlan.decideShotFix(press: pr, pressFix: nil, pressFixStationary: false, lateFix: (at(1000.7), 349))
gate(dec.source == .none && dec.log == "location not recorded: best fix ±349 m worse than the 100 m limit"
     && dec.omitted == "location: best fix ±349 m worse than the 100 m limit", "worse than 100 m left out (the field log's ±349 m): \(dec.log)")
dec = LocationPlan.decideShotFix(press: pr, pressFix: (at(939), 80), pressFixStationary: false, lateFix: nil)
gate(dec.source == .none && dec.log == "location not recorded: last fix 61 s old, none within 60 s of the photo", "a press fix over a minute old is no fallback: \(dec.log)")
let decisions = [
    LocationPlan.decideShotFix(press: pr, pressFix: (at(995), 12), pressFixStationary: false, lateFix: nil),
    LocationPlan.decideShotFix(press: pr, pressFix: nil, pressFixStationary: false, lateFix: (at(1000.9), 8)),
    LocationPlan.decideShotFix(press: pr, pressFix: (at(995), 100), pressFixStationary: false, lateFix: nil),
    LocationPlan.decideShotFix(press: pr, pressFix: (at(-800), 12), pressFixStationary: true, lateFix: nil),
    LocationPlan.decideShotFix(press: pr, pressFix: nil, pressFixStationary: false, lateFix: (at(1000.7), 349)),
    LocationPlan.decideShotFix(press: pr, pressFix: nil, pressFixStationary: false, lateFix: nil),
    LocationPlan.decideShotFix(press: pr, pressFix: nil, pressFixStationary: false, lateFix: (at(1005), 8)),
]
gate(decisions.allSatisfy { d in
    let written = d.source != .none
    return d.log.hasPrefix("location recorded") == written && d.log.hasPrefix("location not recorded") == !written
        && (d.accuracyM != nil) == written && (d.omitted == nil) == written
        && (d.accuracyM.map { d.log.contains(String(format: "±%.0f m", $0)) } ?? true)
}, "logs are truthful: 'recorded' exactly when a position is written, with its accuracy")
gate(decisions[5].log == "location not recorded: no fix" && decisions[6].log == "location not recorded: no fix",
     "no fix, or one made 5 s after the press: not recorded")
gate(decisions[3].log.contains("no movement since it was made"), "a stationary press fix is kept and says why")
gate(LocationPlan.photoMaxAccuracyM == 100, "no photo carries a fix worse than 100 m")

print("== The status says recording only with a usable fix")
gate(!LocationPlan.fixUsableNow(mode: .whenMoving, age: 7200, accuracyM: 12, stationary: false, sessionFix: false, maxPositionAge: 600),
     "a two-hour-old cached fix is not 'recording' (the Android field case)")
gate(LocationPlan.fixUsableNow(mode: .whenMoving, age: 5, accuracyM: 12, stationary: false, sessionFix: false, maxPositionAge: 600), "a fresh fix is")
gate(LocationPlan.fixUsableNow(mode: .whenMoving, age: 1800, accuracyM: 12, stationary: true, sessionFix: false, maxPositionAge: 600),
     "an old fix the phone has not moved away from is")
gate(!LocationPlan.fixUsableNow(mode: .whenMoving, age: 5, accuracyM: 150, stationary: false, sessionFix: false, maxPositionAge: 600), "a 150 m fix is not")
gate(LocationPlan.fixUsableNow(mode: .oncePerSession, age: 7200, accuracyM: 12, stationary: false, sessionFix: true, maxPositionAge: 600)
     && !LocationPlan.fixUsableNow(mode: .oncePerSession, age: 7200, accuracyM: 12, stationary: false, sessionFix: false, maxPositionAge: 600),
     "Once per session: its own fix lasts, one from before the session does not")
gate(!LocationPlan.fixUsableNow(mode: .alwaysPrecise, age: 7200, accuracyM: 5, stationary: false, sessionFix: false, maxPositionAge: 600),
     "Always precise: 10 minutes")
let fresh = LocationPlan.plan(mode: .whenMoving, wanted: true, now: at(7203), startedAt: at(7200), bestAccuracyM: nil, boostUntil: nil)
gate(fresh.run && fresh.accuracyM == 0, "a new session asks for a precise fix whatever is cached (best accuracy reset at session start)")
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

print("== Focusing by hand (field report 2026-12-29, feat/focusstreamrate)")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 15, light: false) == 12, "within 20 s of a touch: 12 (was 5 s)")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 21, light: false) == 4, "21 s after a touch, picture still: 4")
gate(StreamRate.decide(screenOn: true, inUse: false, sinceTouch: 180, sincePictureChange: 1, light: false)
        == StreamRate.Decision(rate: 12, why: .pictureChanging), "no touch for 3 min, picture changing: 12, why: the picture is changing")
gate(StreamRate.decide(screenOn: true, inUse: true, sinceTouch: 3600, light: false) == StreamRate.Decision(rate: 12, why: .overlay),
     "peaking, loupe or focus helper shown, an hour without a touch: 12")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 180, sincePictureChange: 30, light: false) == 4,
     "picture changed 30 s ago, no touch for 3 min: 4 (not 1: someone was there 30 s ago)")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 300, sincePictureChange: 150, light: false) == 1,
     "no touch for 5 min and no change for 2.5 min: 1")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 601, sincePictureChange: 0.5, light: false) == 1,
     "10 min without a touch: a picture shaking in the wind no longer keeps the rate up (1)")
gate(StreamRate.requested(screenOn: false, inUse: true, sinceTouch: 0, sincePictureChange: 0, light: false) == 0,
     "nothing on screen: 0 whatever the picture does")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 180, sincePictureChange: 1, light: true) == 4,
     "Light remote while the picture changes: its full rate (4)")
gate(StreamRate.Why.pictureChanging.text.contains("focusing") && StreamRate.Why.overlay.text.contains("peaking"),
     "the log names the new reasons")

print("== Operator's rules (2026-12-30): overlays never drop, and the slowdown can be switched off")
// Peaking, the focus assistant or the loupe on: 12 at every idle step, whatever the picture does.
var overlayNeverDrops = true
for t in stride(from: 0.0, through: 7200, by: 7) {
    for change in [0.0, 30, 500, Double.infinity] {
        let d = StreamRate.decide(screenOn: true, inUse: true, sinceTouch: t, sincePictureChange: change, light: false)
        if d.rate != 12 || d.why != .overlay { overlayNeverDrops = false }
    }
}
gate(overlayNeverDrops, "peaking, assistant or loupe on: 12 for 2 hours without a touch, still or changing picture")
gate(StreamRate.decide(screenOn: true, inUse: true, sinceTouch: 3600, slowWhenIdle: false, light: false).why == .overlay,
     "overlay shown with the switch off: still 12 (the overlay named in the log)")
var switchOff = true
for t in stride(from: 0.0, through: 7200, by: 7) {
    if StreamRate.decide(screenOn: true, inUse: false, sinceTouch: t, sincePictureChange: .infinity, slowWhenIdle: false, light: false)
        != StreamRate.Decision(rate: 12, why: .slowdownOff) { switchOff = false }
}
gate(switchOff, "\"slower live picture when idle\" off: 12 always (2 hours without a touch, still picture)")
gate(StreamRate.requested(screenOn: false, inUse: false, sinceTouch: 0, slowWhenIdle: false, light: false) == 0,
     "switch off, but the app in the background or Review open: 0")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 300, slowWhenIdle: true, light: false) == 1,
     "switch on (the default): the ladder as before (1 after 5 min still and untouched)")
gate(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: 300, light: false) == 1, "the default is on")

/// A textured test picture (48 x 64 grey), blurred by `blur` (box radius) and shifted right by `shift` pixels.
func testPicture(blur: Int, shift: Int = 0, noise: Int = 0, seed: UInt64 = 7) -> [UInt8] {
    let w = PictureActivity.width, h = PictureActivity.height
    var base = [Double](repeating: 0, count: w * h)
    for y in 0..<h { for x in 0..<w {
        let xs = x - shift
        // Edges at several scales: a bird-ish blob, branches, a horizon.
        let v = 90.0 + 60 * sin(Double(xs) * 0.9) * cos(Double(y) * 0.7) + (xs > 20 && xs < 30 && y > 25 && y < 40 ? 70 : 0)
            + (y > 50 ? -40 : 0)
        base[y * w + x] = v
    } }
    var out = [UInt8](repeating: 0, count: w * h)
    var rng = seed
    for y in 0..<h { for x in 0..<w {
        var sum = 0.0, n = 0.0
        for dy in -blur...blur { for dx in -blur...blur {
            let yy = min(max(y + dy, 0), h - 1), xx = min(max(x + dx, 0), w - 1)
            sum += base[yy * w + xx]; n += 1
        } }
        rng = rng &* 6364136223846793005 &+ 1442695040888963407
        let jitter = noise == 0 ? 0 : Int((rng >> 33) % UInt64(2 * noise + 1)) - noise
        out[y * w + x] = UInt8(min(max(Int(sum / n) + jitter, 0), 255))
    } }
    return out
}
func sig(_ g: [UInt8], size: (Int, Int) = (720, 960)) -> PictureActivity.Signature {
    PictureActivity.signature(grey: g, sourceWidth: size.0, sourceHeight: size.1)!
}

print("== Is the live picture changing? (PictureActivity)")
var act = PictureActivity()
gate(!act.feed(sig(testPicture(blur: 1)), at: at(0)), "the first picture is the reference, not a change")
var noisy = false
for i in 1...40 { noisy = act.feed(sig(testPicture(blur: 1, noise: 2, seed: UInt64(i))), at: at(Double(i))) || noisy }
gate(!noisy && act.sinceChange(at: at(41)) == .infinity, "a still picture with JPEG-size noise (±2 levels) never counts as changing")
gate(act.feed(sig(testPicture(blur: 3)), at: at(42)), "focus turned (sharp → blurred): a change")
gate(act.sinceChange(at: at(45)) == 3, "seconds since the change")
let sharpE = PictureActivity.edgeEnergy(testPicture(blur: 1), width: PictureActivity.width, height: PictureActivity.height)
let blurE = PictureActivity.edgeEnergy(testPicture(blur: 3), width: PictureActivity.width, height: PictureActivity.height)
gate(blurE < sharpE * 0.8, String(format: "edge energy falls with defocus (%.1f → %.1f)", sharpE, blurE))
var wind = PictureActivity()
_ = wind.feed(sig(testPicture(blur: 1)), at: at(0))
gate(wind.feed(sig(testPicture(blur: 1, shift: 2)), at: at(1)), "the view shaken 2 pixels sideways (wind): a change")
// A slow turn of the knob: each step alone is under the limits, together they count (compared with the reference).
var slow = PictureActivity()
_ = slow.feed(sig(testPicture(blur: 0)), at: at(0))
var steps: [Bool] = []
let slowA = testPicture(blur: 0), slowB = testPicture(blur: 2)
let blurSteps: [[UInt8]] = (0...64).map { k in
    // Mix sharp and blurred in 64ths: a defocus step too small to count alone.
    zip(slowA, slowB).map { UInt8((Int($0) * (64 - k) + Int($1) * k) / 64) }
}
let oneStep = PictureActivity.difference(sig(blurSteps[0]), sig(blurSteps[1]))
for (i, g) in blurSteps.enumerated().dropFirst() { steps.append(slow.feed(sig(g), at: at(Double(i) / 12))) }
gate(oneStep.mean <= PictureActivity.meanChangeLimit && oneStep.sharpness <= PictureActivity.sharpnessChangeLimit
     && steps.contains(true), String(format: "a slow turn at 12 a second (each step %.1f levels, %.1f%% sharpness) adds up to a change",
                                    oneStep.mean, oneStep.sharpness * 100))
var resized = PictureActivity()
_ = resized.feed(sig(testPicture(blur: 1), size: (720, 960)), at: at(0))
gate(!resized.feed(sig(testPicture(blur: 3), size: (480, 640)), at: at(1)), "a different picture size starts afresh (not a change)")
gate(PictureActivity.signature(grey: [1, 2, 3], sourceWidth: 1, sourceHeight: 1) == nil, "a copy of the wrong size is refused")
var blank = PictureActivity()
_ = blank.feed(sig([UInt8](repeating: 120, count: PictureActivity.width * PictureActivity.height)), at: at(0))
gate(!blank.feed(sig(testPicture(blur: 6, noise: 1).map { _ in UInt8(121) }), at: at(1)), "a blank sky one level brighter: not a change")

/// The regression that would have caught the field defect: no touch for 3 minutes while the operator turns the scope's
/// knob (the picture's sharpness keeps changing, one picture a second at the slowest rate) ⇒ the full rate throughout
/// after the first change is seen. Build 12 asked for 4, then 1.
var field = PictureActivity()
var rates: [Double] = []
var blurNow = 0
for second in 0...180 {
    if second % 2 == 0 { blurNow = (blurNow + 1) % 4 }   // the knob turned back and forth
    let t = Double(second) + 5                           // the last touch was 5 s before
    _ = field.feed(sig(testPicture(blur: blurNow, noise: 2, seed: UInt64(second))), at: at(t))
    rates.append(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: t, sincePictureChange: field.sinceChange(at: at(t)), light: false))
}
gate(rates.allSatisfy { $0 == 12 }, String(format: "REGRESSION: 3 min without a touch while focusing by hand: 12 a second throughout (lowest %.0f)",
                                           rates.min() ?? -1))
var unattended = PictureActivity()
var restRates: [Double] = []
for second in 0...300 {
    let t = Double(second) + 5
    _ = unattended.feed(sig(testPicture(blur: 1, noise: 2, seed: UInt64(second))), at: at(t))
    restRates.append(StreamRate.requested(screenOn: true, inUse: false, sinceTouch: t, sincePictureChange: unattended.sinceChange(at: at(t)), light: false))
}
gate(restRates.last == 1, "a still picture and nobody touching: down to 1 after 2 min, as before")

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
