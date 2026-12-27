//
// File: Tools/AstroMeasurements/DriftArrowCheck/main.swift
// Description: Checks the drift arrow's rules (DigiScope/DriftArrow.swift) on the Mac from synthetic drift readings,
//              through the real picture-movement meter's drift average (PictureDrift, DigiScope/ImageMotionMeter.swift)
//              fed 10 checks a second as on the phone:
//                - direction on the upright picture (0 right, 90 down, 180 left, 270 up), eight compass words;
//                - time to leave from the centre: the photo's rectangle, the eyepiece's image circle (against a
//                  step-by-step walk), the rounding and words the badge shows;
//                - a steady drift with tremor shows the right arrow within 10 s and counts down;
//                - a scope trembling in a breeze (no drift) never shows an arrow;
//                - still, too slow, the show/hide margin, one odd reading, a reversal, a bump (re-aim starts the
//                  countdown again), the time running out (re-centre);
//                - the log lines (state changes, a reading every 10 s) and the diagnostics fake drift.
//              Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/DriftArrowCheck Tools/AstroMeasurements/DriftArrowCheck/main.swift \
//                     DigiScope/DriftArrow.swift DigiScope/ImageMotionMeter.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker)
// Created: 2026-12-26
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, iosanalysis): least-squares drift scatter against the plain mean, standard-error coverage, early show for a sure drift, uncertain hiding, log line
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

/// Small repeatable random numbers (no system seed).
struct Random {
    var state: UInt64
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
    mutating func gaussian() -> Double {
        let u = max(next(), 1e-12), v = next()
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}

/// The iPhone 12's upright photo: 3024 x 4032.
let photo = DriftArrow.Field(width: 3024, height: 4032, circle: nil)

// MARK: Direction

for (x, y, want, name) in [(Float(1), Float(0), 0, "right"), (0, 1, 90, "down"), (-1, 0, 180, "left"), (0, -1, 270, "up"),
                           (1, -1, 315, "up-right"), (3, 1, 20, "18.4° rounds to 20"), (-2, -2, 225, "up-left")] {
    check("direction \(name): \(want)°", DriftArrow.degrees(x: x, y: y) == want, "\(DriftArrow.degrees(x: x, y: y))")
}
check("direction 359° rounds to 0, never 360", DriftArrow.degrees(x: 1, y: -0.01) == 0, "\(DriftArrow.degrees(x: 1, y: -0.01))")
for (d, c) in [(0, DriftArrow.Compass.right), (45, .downRight), (90, .down), (135, .downLeft), (180, .left), (225, .upLeft),
               (270, .up), (315, .upRight), (350, .right), (20, .right), (25, .downRight)] {
    check("compass \(d)° is \(c.rawValue)", DriftArrow.compass(d) == c, "\(DriftArrow.compass(d))")
}
check("turn 350° to 10° is 20°", abs(DriftArrow.turn(350, 10) - 20) < 1e-9)
check("turn 90° to -90° is 180°", abs(DriftArrow.turn(90, -90) - 180) < 1e-9)

// MARK: Time to leave

func near(_ a: Double?, _ b: Double, _ tol: Double = 0.01) -> Bool { a.map { abs($0 - b) <= tol } ?? false }
check("rectangle: 12 px/s right leaves the 3024 px width in 126 s", near(DriftArrow.secondsToLeave(x: 12, y: 0, field: photo), 126))
check("rectangle: 20 px/s up leaves the 4032 px height in 100.8 s", near(DriftArrow.secondsToLeave(x: 0, y: -20, field: photo), 100.8))
check("rectangle: diagonal leaves by the nearer edge (min of 189 and 336 s)",
      near(DriftArrow.secondsToLeave(x: 8, y: -6, field: photo), 189))
check("rectangle: no movement, no time", DriftArrow.secondsToLeave(x: 0, y: 0, field: photo) == nil)

/// Step-by-step: when does a point leaving the centre at (vx, vy) leave the rectangle or the circle?
func walk(_ vx: Double, _ vy: Double, _ f: DriftArrow.Field) -> Double {
    var t = 0.0
    while t < 100_000 {
        let x = f.width / 2 + vx * t, y = f.height / 2 + vy * t
        if x < 0 || x > f.width || y < 0 || y > f.height { return t }
        if let c = f.circle {
            let dx = x - c.centreX * f.width, dy = y - c.centreY * f.height
            if (dx * dx + dy * dy).squareRoot() > c.radius * f.height { return t }
        }
        t += 0.01
    }
    return t
}
let ringed = DriftArrow.Field(width: 3024, height: 4032, circle: (0.5, 0.5, 0.3))
check("circle (radius 0.3 of the height, 1209.6 px) inside the frame: 10 px/s leaves it in 121 s, not the frame's 151 s",
      near(DriftArrow.secondsToLeave(x: 10, y: 0, field: ringed), 120.96))
let offRing = DriftArrow.Field(width: 3024, height: 4032, circle: (0.6, 0.45, 0.32))
for (vx, vy) in [(10.0, 0.0), (-7.0, 5.0), (0.0, -9.0), (3.0, 11.0), (-12.0, -4.0)] {
    let got = DriftArrow.secondsToLeave(x: Float(vx), y: Float(vy), field: offRing) ?? -1
    let want = walk(vx, vy, offRing)
    check(String(format: "off-centre circle, drift (%.0f, %.0f): %.2f s against the walk's %.2f s", vx, vy, got, want),
          abs(got - want) <= 0.02)
}
let bigRing = DriftArrow.Field(width: 3024, height: 4032, circle: (0.5, 0.5, 0.9))
check("a circle larger than the frame: the frame's edge counts", near(DriftArrow.secondsToLeave(x: 12, y: 0, field: bigRing), 126))
let farRing = DriftArrow.Field(width: 3024, height: 4032, circle: (0.1, 0.1, 0.05))
check("the centre outside the circle (ring far off): the frame alone", near(DriftArrow.secondsToLeave(x: 12, y: 0, field: farRing), 126))

for (t, want) in [(-3.0, 0), (0.0, 0), (0.3, 1), (37.2, 38), (119.0, 119), (119.5, 120), (150.0, 180), (1799.0, 1800)] {
    check("shown time for \(t) s is \(want) s", DriftArrow.rounded(leavesIn: t) == want, "\(DriftArrow.rounded(leavesIn: t))")
}
check("label 0 s: re-centre", DriftArrow.label(leavesIn: 0) == .recentre)
check("label 38 s: seconds", DriftArrow.label(leavesIn: 38) == .seconds(38))
check("label 119 s: seconds", DriftArrow.label(leavesIn: 119) == .seconds(119))
check("label 120 s: 2 min", DriftArrow.label(leavesIn: 120) == .minutes(2))
check("label 1800 s: 30 min", DriftArrow.label(leavesIn: 1800) == .minutes(30))

// MARK: Through the meter's drift average

/// Feeds `seconds` of checks at 10 a second through a real PictureDrift; `velocity(t)` is the picture's true velocity,
/// `jumpAt` puts a bump in. Asks the tracker once a second, as the camera phone does. Returns the statuses by second.
func run(seconds: Int, field: DriftArrow.Field = photo, jumpAt: Set<Int> = [], noDetailAt: Set<Int> = [],
         tracker: inout DriftArrowTracker, velocity: (Double) -> (Double, Double)) -> [DriftArrow.Status] {
    let drift = PictureDrift()
    var out: [DriftArrow.Status] = []
    for i in 0..<(seconds * 10) {
        let t = Double(i) / 10
        let (vx, vy) = velocity(t)
        let second = Int(t)
        let jumped = jumpAt.contains(second) && i % 10 == 0
        let tiles = noDetailAt.contains(second) ? 2 : 16
        let speed = Float((vx * vx + vy * vy).squareRoot())
        drift.add(PictureSteadiness.Sample(time: t, speed: jumped ? PictureSteadiness.jumpSpeed : speed, confirmedSpeed: speed,
                                           velocity: jumped || tiles < 4 ? (0, 0) : (Float(vx), Float(vy)),
                                           shimmer: 0, tiles: tiles, cost: 0, jumped: jumped))
        if i % 10 == 9 { out.append(tracker.update(drift.reading(), now: t, field: field)) }
    }
    return out
}

// A steady drift (8, -6) px/s (10 px/s up and right) with tremor 30 px/s at 1.7 Hz and check noise.
var rng = Random(state: 7)
var tracker = DriftArrowTracker()
let steady = run(seconds: 60, tracker: &tracker) { t in
    (8 + 30 * sin(2 * .pi * 1.7 * t) + 3 * rng.gaussian(), -6 + 30 * cos(2 * .pi * 1.7 * t) + 3 * rng.gaussian())
}
let firstShown = steady.firstIndex { $0.reading != nil }
check("steady drift: the arrow shows within 15 s", (firstShown ?? 99) < 15, "first at \(firstShown.map(String.init) ?? "never") s")
let shownAfter = steady[16...].allSatisfy { $0.reading != nil }
check("steady drift: stays shown from 16 s on", shownAfter)
if let r15 = steady[15].reading, let r40 = steady[40].reading {
    check("steady drift: points up and right (323° true) within 10°", DriftArrow.turn(Double(r15.degrees), 323.13) <= 10,
          "\(r15.degrees)°")
    check("steady drift: compass word up-right", DriftArrow.compass(r40.degrees) == .upRight)
    // Centre to edge 189 s, measured from the start: about 189 - 16 at 16 s and 189 - 41 at 41 s, in minutes above 2 min.
    check("steady drift: at 16 s, leaves view in about 3 min (173 s)", abs(r15.leavesIn - 173) <= 30, "\(r15.leavesIn) s")
    check("steady drift: counts down (41 s: about 148 s, shown 2 min)", r40.leavesIn < r15.leavesIn && abs(r40.leavesIn - 148) <= 30,
          "\(r15.leavesIn) → \(r40.leavesIn) s")
} else { check("steady drift: readings at 15 and 40 s", false) }

// A faster drift: 25 px/s left leaves the 3024 px width in 60.5 s; under 2 min it is shown in seconds and counts down.
tracker = DriftArrowTracker()
let fast = run(seconds: 30, tracker: &tracker) { t in (-25 + 20 * sin(2 * .pi * 2.3 * t), 15 * cos(2 * .pi * 2.3 * t)) }
if let a = fast[15].reading, let b = fast[25].reading {
    check("fast drift left: 180°", a.degrees == 180, "\(a.degrees)°")
    check("fast drift left: 60.5 s from the centre, about 44 s left at 16 s", abs(a.leavesIn - 44) <= 3, "\(a.leavesIn) s")
    check("fast drift left: 10 s later 10 s less", abs((a.leavesIn - b.leavesIn) - 10) <= 2, "\(a.leavesIn) → \(b.leavesIn)")
    check("fast drift left: shown in seconds", DriftArrow.label(leavesIn: a.leavesIn) == .seconds(a.leavesIn))
} else { check("fast drift: readings at 15 and 25 s", false) }

// A scope trembling in a breeze, no drift, five seeds of 300 s each: three swaying components (1-4 Hz, 20-80 px/s;
// up to ±13 px of sway) and check noise.
//  - realistic: each component's phase wanders (a tripod's resonance shaken by gusts keeps its rhythm for a few
//    seconds): never an arrow;
//  - steady pure tones, whose phase lines up with the once-a-second readings: never either.
// Without the tremor floor these showed an arrow 2.6 % and 1.3 % of the time (2026-12-26).
for (name, wander, limit) in [("wandering phase", 1.5, 0.0), ("pure tones", 0.0, 0.0)] {
    var shownSeconds = 0, total = 0
    for seed in 1...5 {
        var g = Random(state: UInt64(seed * 101))
        var parts = (0..<3).map { _ in (f: 1 + 3 * g.next(), a: 20 + 60 * g.next(), px: 2 * .pi * g.next(), py: 2 * .pi * g.next()) }
        var tr = DriftArrowTracker()
        let st = run(seconds: 300, tracker: &tr) { t in
            var vx = 20 * g.gaussian(), vy = 20 * g.gaussian()
            for i in parts.indices {
                // Phase random walk: `wander` radians per square-root second.
                parts[i].px += wander * 0.316 * g.gaussian(); parts[i].py += wander * 0.316 * g.gaussian()
                let p = parts[i]
                vx += p.a * sin(2 * .pi * p.f * t + p.px); vy += p.a * sin(2 * .pi * p.f * t + p.py)
            }
            return (vx, vy)
        }
        shownSeconds += st.filter { $0.reading != nil }.count
        total += st.count
    }
    check("breeze, no drift, \(name): an arrow \(shownSeconds) of \(total) s (limit \(Int(limit * 100)) %)",
          Double(shownSeconds) <= limit * Double(total))
}

// The scatter the meter reports: a 30 px/s tremor on one axis (RMS 21.2 px/s) about a 10 px/s drift.
let spreadMeter = PictureDrift()
for i in 0..<50 {
    let t = Double(i) / 10
    let vx = 10 + 30 * sin(2 * .pi * 2 * t)
    spreadMeter.add(PictureSteadiness.Sample(time: t, speed: Float(abs(vx)), confirmedSpeed: Float(abs(vx)), velocity: (Float(vx), 0),
                                             shimmer: 0, tiles: 16, cost: 0))
}
if let s = spreadMeter.reading() {
    check(String(format: "meter scatter: 30 px/s tremor reads %.1f px/s (21.2 true)", s.spread), abs(s.spread - 21.2) < 1.5)
    check(String(format: "meter scatter: mean stays %.1f px/s (10 true)", s.x), abs(s.x - 10) < 1)
} else { check("meter scatter: a reading", false) }

// A drift through the same strong breeze: a fast one (30 px/s) still shows; a slow one (6 px/s) is hidden as trembling,
// because a breeze leaves that much random movement too.
for (speed, wantShown) in [(30.0, true), (6.0, false)] {
    var g = Random(state: 909)
    var parts = (0..<3).map { _ in (f: 1 + 3 * g.next(), a: 20 + 60 * g.next(), px: 2 * .pi * g.next(), py: 2 * .pi * g.next()) }
    var tr = DriftArrowTracker()
    let st = run(seconds: 60, tracker: &tr) { t in
        var vx = speed + 20 * g.gaussian(), vy = 20 * g.gaussian()
        for i in parts.indices {
            parts[i].px += 0.5 * g.gaussian(); parts[i].py += 0.5 * g.gaussian()
            vx += parts[i].a * sin(2 * .pi * parts[i].f * t + parts[i].px); vy += parts[i].a * sin(2 * .pi * parts[i].f * t + parts[i].py)
        }
        return (vx, vy)
    }
    let shownShare = Double(st[20...].filter { $0.reading != nil }.count) / Double(st.count - 20)
    if wantShown {
        check(String(format: "breeze with a %.0f px/s drift: shown %.0f %% of the time after 20 s (at least 70 %%; 78 %% on 2026-12-26)",
                     speed, shownShare * 100),
              shownShare >= 0.7)
        check("breeze with a \(Int(speed)) px/s drift: pointing right", st[50].reading.map { DriftArrow.turn(Double($0.degrees), 0) <= 15 } == true,
              "\(st[50])")
    } else {
        let trembling = st[20...].contains { if case .hidden(.trembling) = $0 { return true }; return false }
        check(String(format: "breeze with a %.0f px/s drift: hidden (shown %.0f %%), reason trembling", speed, shownShare * 100),
              shownShare == 0 && trembling)
    }
}

// A slow sway (0.4 Hz, 60 px/s, ±24 px) with no drift: its period divides 5 s, so the readings 5 s apart agree; the
// one 11 s earlier does not.
tracker = DriftArrowTracker()
let sway = run(seconds: 120, tracker: &tracker) { t in (60 * sin(2 * .pi * 0.4 * t), 40 * sin(2 * .pi * 0.4 * t + 1)) }
let swayShown = sway.filter { $0.reading != nil }.count
check("slow sway, no drift: never an arrow", swayShown == 0, "\(swayShown) of \(sway.count) s")

// Still: under 2 photo px/s.
tracker = DriftArrowTracker()
let still = run(seconds: 20, tracker: &tracker) { t in (1.2 + 10 * sin(2 * .pi * 3 * t), -0.3) }
check("still: never an arrow", still.allSatisfy { $0.reading == nil })
if case .hidden(.still) = still[15] { check("still: the reason is still", true) } else { check("still: the reason is still", false, "\(still[15])") }

// Too slow: 3 px/s across a wide field (12000 px) takes 2000 s from the centre, over the 30 min limit.
tracker = DriftArrowTracker()
let slow = run(seconds: 20, field: DriftArrow.Field(width: 12000, height: 16000, circle: nil), tracker: &tracker) { _ in (3, 0) }
if case .hidden(.slow(let s)) = slow[15] { check("too slow: hidden, centre to edge \(s) s", abs(s - 2000) <= 2) }
else { check("too slow: hidden as slow", false, "\(slow[15])") }

// The margin: shown at 1500 s from the centre; when it slows to 2000 s it stays (under 2400 s), at 2600 s it hides.
tracker = DriftArrowTracker()
let wide = DriftArrow.Field(width: 16000, height: 20000, circle: nil)
let margin = run(seconds: 60, field: wide, tracker: &tracker) { t in (t < 20 ? 8000 / 1500 : (t < 40 ? 8000 / 2000 : 8000 / 2600), 0) }
check("margin: shown at 1500 s", margin[15].reading != nil, "\(margin[15])")
check("margin: still shown at 2000 s (under 2400)", margin[35].reading != nil, "\(margin[35])")
if case .hidden(.slow) = margin[57] { check("margin: hidden at 2600 s", true) } else { check("margin: hidden at 2600 s", false, "\(margin[57])") }

// One odd reading does not hide a shown arrow; two in a row do.
tracker = DriftArrowTracker()
let field = photo
var now = 0.0
var last: DriftArrow.Status = .hidden(.notMeasured)
for _ in 0..<14 {
    now += 1
    last = tracker.update(PictureDrift.Reading(x: 10, y: 0, seconds: min(now + 2, 5), checks: 30), now: now, field: field)
}
check("direct readings: shown after 14 s", last.reading?.degrees == 0, "\(last)")
now += 1
let odd = tracker.update(PictureDrift.Reading(x: -10, y: 0, seconds: 5, checks: 50), now: now, field: field)
check("one odd reading: still shown, pointing as before", odd.reading?.degrees == 0, "\(odd)")
now += 1
let odd2 = tracker.update(PictureDrift.Reading(x: -10, y: 0, seconds: 5, checks: 50), now: now, field: field)
if case .hidden(.unsteady) = odd2 { check("two odd readings in a row: hidden (unsteady)", true) }
else { check("two odd readings in a row: hidden (unsteady)", false, "\(odd2)") }

// A reversal: drifting right, then left; the arrow hides and comes back pointing left.
tracker = DriftArrowTracker()
let reversal = run(seconds: 50, tracker: &tracker) { t in (t < 20 ? 12 : -12, 0) }
check("reversal: right before", reversal[18].reading?.degrees == 0, "\(reversal[18])")
check("reversal: hidden while the readings disagree", reversal[20...30].contains { $0.reading == nil })
check("reversal: left after", reversal[45].reading?.degrees == 180, "\(reversal[45])")

// A bump (re-aiming) at 30 s: hidden, then shown again with the countdown started again from the full time.
tracker = DriftArrowTracker()
let bumped = run(seconds: 55, jumpAt: [30], tracker: &tracker) { _ in (25, 0) }
if case .hidden(.notMeasured) = bumped[30] { check("bump: hidden, not measured", true) } else { check("bump: hidden, not measured", false, "\(bumped[30])") }
if let before = bumped[28].reading, let after = bumped[50].reading {
    check("bump: countdown starts again (\(before.leavesIn) s at 29 s, \(after.leavesIn) s at 51 s)", after.leavesIn > before.leavesIn + 5)
} else { check("bump: readings before and after", false, "\(bumped[28]) / \(bumped[50])") }
// A moment without detail (cloud): hidden, as the meter's reading goes.
tracker = DriftArrowTracker()
let cloud = run(seconds: 40, noDetailAt: [20, 21], tracker: &tracker) { _ in (25, 0) }
check("no detail: hidden while the picture has no detail", cloud[21].reading == nil, "\(cloud[21])")
check("no detail: back afterwards", cloud[38].reading != nil, "\(cloud[38])")

// The time running out: 40 px/s right leaves the 3024 px width in 37.8 s; after that the badge says to re-centre.
tracker = DriftArrowTracker()
let runOut = run(seconds: 50, tracker: &tracker) { _ in (40, 0) }
check("time runs out: counts down to under 30 s", (runOut[14].reading?.leavesIn ?? 99) < 30, "\(runOut[14])")
check("time runs out: re-centre at 45 s", runOut[45].reading.map { DriftArrow.label(leavesIn: $0.leavesIn) } == .recentre, "\(runOut[45])")

// MARK: Log lines

var arrowLog = DriftArrowLog()
let shownStatus = DriftArrow.Status.shown(DriftArrowReading(degrees: 325, leavesIn: 120), speed: 10, fromCentre: 189, elapsed: 10)
let l0 = arrowLog.line(.hidden(.notMeasured), now: 0)
check("log: first hidden line", l0?.hasPrefix("drift arrow: hidden – not measured") == true, l0 ?? "nil")
check("log: same reason again, no line", arrowLog.line(.hidden(.notMeasured), now: 1) == nil)
let l1 = arrowLog.line(.hidden(.confirming(speed: 10)), now: 2)
check("log: new reason, a line", l1?.contains("confirming") == true, l1 ?? "nil")
let l2 = arrowLog.line(shownStatus, now: 3)
check("log: shown line with heading, speed and time", l2?.contains("shown, heading 325° (upRight), 10.0 photo px/s") == true
      && l2?.contains("leaves view in 120 s") == true, l2 ?? "nil")
check("log: no reading line within 10 s", arrowLog.line(shownStatus, now: 8) == nil)
let l3 = arrowLog.line(shownStatus, now: 13.5)
check("log: a reading line after 10 s", l3?.hasPrefix("drift arrow: reading: heading 325°") == true, l3 ?? "nil")
let l4 = arrowLog.line(.hidden(.unsteady(turn: 170, speedRatio: 1)), now: 14)
check("log: hidden again says why", l4?.contains("direction not steady (turned 170°") == true, l4 ?? "nil")
let l5 = arrowLog.line(.shown(DriftArrowReading(degrees: 0, leavesIn: 0), speed: 40, fromCentre: 37.8, elapsed: 45), now: 15)
check("log: run-out says re-centre", l5?.contains("re-centre") == true, l5 ?? "nil")

// MARK: Place with the loupe on

check("loupe lift on a phone (36 pt box, 48 pt high): 78 pt, above the box and its label", DriftArrow.loupeLift(mapWidth: 36) == 78)
check("loupe lift on an iPad or Mac (56 pt box): 104.7 pt", abs(DriftArrow.loupeLift(mapWidth: 56) - 104.67) < 0.01)
check("loupe lift never under 72 pt (the focus aid badge's top)", DriftArrow.loupeLift(mapWidth: 10) == 72)

// MARK: Fake drift and the wire

check("fake drift \"12,-5\"", DriftArrow.fakeReading("12,-5").map { $0.x == 12 && $0.y == -5 && $0.seconds == PictureDrift.window } == true)
check("fake drift \" 3 , 4 \" (spaces)", DriftArrow.fakeReading(" 3 , 4 ").map { $0.x == 3 && $0.y == 4 } == true)
check("fake drift unreadable: none", DriftArrow.fakeReading("left") == nil && DriftArrow.fakeReading(nil) == nil
      && DriftArrow.fakeReading("1,2,3") == nil)
let wire = try! JSONEncoder().encode(DriftArrowReading(degrees: 325, leavesIn: 38))
let wireText = String(data: wire, encoding: .utf8) ?? ""
check("wire: keys degrees and leavesIn", wireText.contains("\"degrees\":325") && wireText.contains("\"leavesIn\":38"), wireText)
check("wire: reads back equal", (try? JSONDecoder().decode(DriftArrowReading.self, from: wire)) == DriftArrowReading(degrees: 325, leavesIn: 38))

// MARK: Least-squares drift (research 2026-12-27, live analysis item 7)
// The same noisy drift track (10 px/s right, tremor 40 px/s at 1.3 Hz with a wandering phase, check noise 5 px/s),
// 200 seeds: the scatter of the fitted velocity against the plain mean's, from 5 s windows.
var lsErr: [Double] = [], meanErr: [Double] = [], covered = 0, withError = 0
for seed in 1...200 {
    var g = Random(state: UInt64(seed * 7919))
    var phase = 2 * .pi * g.next()
    let meter = PictureDrift()
    for i in 0..<50 {
        let t = Double(i) / 10
        phase += 0.5 * 0.316 * g.gaussian()
        let vx = 10 + 40 * sin(2 * .pi * 1.3 * t + phase) + 5 * g.gaussian()
        let vy = 40 * cos(2 * .pi * 1.3 * t + phase) + 5 * g.gaussian()
        meter.add(PictureSteadiness.Sample(time: t, speed: Float((vx * vx + vy * vy).squareRoot()), confirmedSpeed: 0,
                                           velocity: (Float(vx), Float(vy)), shimmer: 0, tiles: 16, cost: 0))
    }
    guard let r = meter.reading() else { continue }
    lsErr.append(hypot(Double(r.x) - 10, Double(r.y)))
    meanErr.append(hypot(Double(r.meanX) - 10, Double(r.meanY)))
    if r.slopeError > 0 { withError += 1; if hypot(Double(r.x) - 10, Double(r.y)) <= 3 * Double(r.slopeError) { covered += 1 } }
}
func rms(_ v: [Double]) -> Double { (v.reduce(0) { $0 + $1 * $1 } / Double(max(1, v.count))).squareRoot() }
print(String(format: "info: 5 s window, 10 px/s drift in a 40 px/s tremor: velocity error RMS least squares %.2f, plain mean %.2f photo px/s", rms(lsErr), rms(meanErr)))
check("least-squares drift scatters less than the plain mean (200 seeds)", rms(lsErr) < rms(meanErr),
      String(format: "%.2f vs %.2f", rms(lsErr), rms(meanErr)))
check("every reading carries a standard error", withError == lsErr.count && withError == 200, "\(withError) of \(lsErr.count)")
check("the true velocity is within 3 standard errors in most readings (at least 70 %; tremor makes the error optimistic)",
      Double(covered) >= 0.7 * Double(withError), "\(covered) of \(withError)")
print("info: true velocity within 3 standard errors in \(covered) of \(withError) readings")

// Time to show on the steady drift above (8, -6 px/s with 30 px/s tremor). Since the review of 2026-12-27 both earlier
// readings (about 5 and 11 s) are always needed, so even a very sure drift waits for the 11 s comparison.
print("info: steady drift arrow first shown at \(firstShown.map(String.init) ?? "never") s (needed under 15 s)")
tracker = DriftArrowTracker()
var gClean = Random(state: 4242)
let clean = run(seconds: 30, tracker: &tracker) { _ in (20 + 2 * gClean.gaussian(), 2 * gClean.gaussian()) }
let cleanFirst = clean.firstIndex { $0.reading != nil }
check("clean fast drift: not shown before the 11 s comparison exists (both earlier readings needed)", (cleanFirst ?? 0) >= 11,
      "first at \(cleanFirst.map(String.init) ?? "never") s")
check("clean fast drift: shown once both comparisons exist (by 15 s)", (cleanFirst ?? 99) <= 15, "first at \(cleanFirst.map(String.init) ?? "never") s")

// A rejected reading never confirms a later one (review 2026-12-27). Readings straight from the tracker, once a second:
// a steady 10 px/s rightward drift, except that the reading 5 s before the decision is too uncertain (rejected) and the
// one 11 s before is fine. Before the fix the uncertain reading, stored in the history anyway, confirmed the later ones.
func driftReading(_ x: Float, _ y: Float, slopeError: Float) -> PictureDrift.Reading {
    PictureDrift.Reading(x: x, y: y, seconds: 5, checks: 50, spread: 1, slopeError: slopeError)
}
var gated = DriftArrowTracker()
var gatedStatuses: [DriftArrow.Status] = []
for s in 0...16 {
    // Seconds 7-13 uncertain (±60 %): with tolerance 1.5 s, every 5 s comparison from 14 to 16 s finds only rejected
    // readings (and before 11 s no 11 s comparison exists).
    let r = (7...13).contains(s) ? driftReading(10, 0, slopeError: 6) : driftReading(10, 0, slopeError: 0.5)
    gatedStatuses.append(gated.update(r, now: Double(s), field: photo))
}
check("rejected readings in between: the arrow is never confirmed by them (hidden 0-16 s)", gatedStatuses.allSatisfy { $0.reading == nil },
      "\(gatedStatuses.firstIndex { $0.reading != nil }.map { "shown at \($0) s" } ?? "")")
// Control: the same run with every reading sure does show by 16 s, so the hiding above is the gate's doing.
var control = DriftArrowTracker()
var controlShown = false
for s in 0...16 { if control.update(driftReading(10, 0, slopeError: 0.5), now: Double(s), field: photo).reading != nil { controlShown = true } }
check("control: the same drift with every reading sure is shown by 16 s", controlShown)
// A noisy drift (9-11 px/s, direction scattered ±10°) with a run of rejected (±60 %) readings at 7-13 s: hidden while
// only rejected readings sit in the 5 s window, shown again once confident readings fill both windows.
var noisyT = DriftArrowTracker()
var gN = Random(state: 99)
var noisy: [DriftArrow.Status] = []
for s in 0...30 {
    let angle = (gN.next() - 0.5) * 20 * Double.pi / 180, speed = 9 + 2 * gN.next()
    let err: Float = (7...13).contains(s) ? Float(speed) * 0.6 : 0.4
    noisy.append(noisyT.update(driftReading(Float(speed * cos(angle)), Float(speed * sin(angle)), slopeError: err), now: Double(s), field: photo))
}
check("noisy drift with rejected readings in between: hidden 0-16 s", noisy[0...16].allSatisfy { $0.reading == nil },
      "\(noisy[0...16].firstIndex { $0.reading != nil }.map { "shown at \($0) s" } ?? "")")
check("noisy drift: shown again once confident readings fill both windows (by 30 s)", noisy[17...30].contains { $0.reading != nil })
// A drift too uncertain is hidden as uncertain, not shown.
var unsure = DriftArrowTracker()
var lastUnsure = DriftArrow.Status.hidden(.notMeasured)
for s in 0..<20 {
    lastUnsure = unsure.update(PictureDrift.Reading(x: 10, y: 0, seconds: 5, checks: 50, spread: 1, slopeError: 6), now: Double(s), field: photo)
}
if case .hidden(.uncertain(let rel)) = lastUnsure {
    check("a drift known only to ±60 % is hidden as uncertain", abs(rel - 0.6) < 0.01, "\(rel)")
} else { check("a drift known only to ±60 % is hidden as uncertain", false, "\(lastUnsure)") }
var logged = DriftArrowLog()
let line = logged.line(.shown(DriftArrowReading(degrees: 0, leavesIn: 100), speed: 10, fromCentre: 150, elapsed: 50), now: 0,
                       drift: PictureDrift.Reading(x: 10, y: 0, seconds: 5, checks: 50, spread: 1, slopeError: 1, meanX: 9.5, meanY: 0.2))
check("log line gives the time to leave with its uncertainty", line?.contains("speed ±10 % (leaves view in 100 ±10 s)") == true, line ?? "nil")
let t0 = CFAbsoluteTimeGetCurrent()
let costMeter = PictureDrift()
for i in 0..<50 { let t = Double(i) / 10; costMeter.add(PictureSteadiness.Sample(time: t, speed: 10, confirmedSpeed: 10, velocity: (10, 0), shimmer: 0, tiles: 16, cost: 0)) }
var sinkR: Float = 0
for _ in 0..<2000 { sinkR += costMeter.reading()?.x ?? 0 }
print(String(format: "info: one drift reading (50 checks, least squares): %.4f ms (sink %.0f)", (CFAbsoluteTimeGetCurrent() - t0) * 1000 / 2000, sinkR))

print(failures == 0 ? "DriftArrowCheck: all checks PASS" : "DriftArrowCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
