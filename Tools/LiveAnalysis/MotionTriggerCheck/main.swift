//
// File: Tools/LiveAnalysis/MotionTriggerCheck/main.swift
// Description: Checks the motion trigger (Armed, DigiScope/SceneMotionDetector.swift) on the Mac from synthetic grids,
//              the same cases as the Android unit test (android/.../MotionTriggerTest.kt), fed 5 checks a second as on
//              the phone:
//                - a textured scene drifting 12.5 px/s (an untracked scope; 14 px cells) for 60 s never fires on Low,
//                  Med or High, and never pauses the trigger (the drift is followed, not treated as a bump);
//                - a slow brightness ramp (1 EV down over 60 s while drifting, 0.4 EV up) never fires;
//                - sensor noise alone never fires;
//                - a bird-sized object flying in while the field drifts fires on Med within 20 checks;
//                - a drifting scene inside a black eyepiece circle (12.5, 25 and 50 px/s) does not fire with the
//                  circle given, and an object inside the circle still does;
//                - the earlier cases: grain, an exposure ramp, a bump pauses, a bird fires on Med, a tiny object only
//                  on High;
//                - the cost of one check.
//              2026-12-27: before the drift fix, the drift case fired on Med and the circle case fired every 6-8 s
//              (Android 0.4.0 emulator UI test "no false fire on a still scene").
//              Exit 1 on any failure.
//              Build: xcrun swiftc -O -o /tmp/MotionTriggerCheck Tools/LiveAnalysis/MotionTriggerCheck/main.swift \
//                     DigiScope/SceneMotionDetector.swift DigiScope/LiveLuma.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, motiondrift)
// Created: 2026-12-27
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

/// Small repeatable random numbers (no system seed).
struct Random {
    var state: UInt64
    mutating func next() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Float(Double(state >> 11) / Double(1 << 53))
    }
}
var rnd = Random(state: 3)

let W = SceneMotionDetector.gridWidth, H = SceneMotionDetector.gridHeight

/// The old tests' scene: gentle shading, whole-cell shifts.
func scene(dx: Int = 0, dy: Int = 0, gain: Float = 1, grain: Float = 0.01) -> [Float] {
    (0..<(W * H)).map { i in
        let x = Double(i % W + dx), y = Double(i / W + dy)
        return min(max((0.45 + 0.15 * Float(sin(x / 3)) + 0.12 * Float(sin(y / 4))) * gain + (rnd.next() - 0.5) * grain, 0), 1)
    }
}

/// A textured scene that can be moved by any fraction of a cell: gentle shading plus crater-like discs (sharp-edged,
/// ±0.25, the kind of edge that gave the drift false fires). Same function as the Android test.
func craterValue(_ x: Double, _ y: Double) -> Double {
    var v = 0.45 + 0.08 * sin(x / 5.3 + y / 9.1) + 0.06 * sin(y / 3.7 - x / 7.9)
    let lx = Int(floor(x / 9)), ly = Int(floor(y / 9))
    for j in (ly - 1)...(ly + 1) {
        for i in (lx - 1)...(lx + 1) {
            let h = Int32(truncatingIfNeeded: i &* 73856093) ^ Int32(truncatingIfNeeded: j &* 19349663)
            let u = UInt32(bitPattern: h)
            let cx = Double(i) * 9 + 2 + Double((u >> 3) & 0xFF) / 255 * 5
            let cy = Double(j) * 9 + 2 + Double((u >> 11) & 0xFF) / 255 * 5
            let r = 1.2 + Double((u >> 19) & 0xFF) / 255 * 1.6
            let dx = x - cx, dy = y - cy
            if dx * dx + dy * dy < r * r { v += (h & 1) == 0 ? 0.25 : -0.2 }
        }
    }
    return v
}

/// Each cell the mean of 4 x 4 samples, as the camera's area-averaged grid. (ox, oy): where the view sits, in cells.
func driftScene(_ ox: Double, _ oy: Double, gain: Double = 1, grain: Float = 0.01) -> [Float] {
    (0..<(W * H)).map { k in
        let c = Double(k % W), r = Double(k / W)
        var sum = 0.0
        for j in 0..<4 { for i in 0..<4 { sum += craterValue(c + ox + (Double(i) + 0.5) / 4, r + oy + (Double(j) + 0.5) / 4) } }
        return min(max(Float(sum / 16 * gain) + (rnd.next() - 0.5) * grain, 0), 1)
    }
}

/// 12.5 px/s on a 960 px wide upright frame: a cell is 0.7 x 960 / 48 = 14 px; 5 checks a second.
let cellsPerCheck = 12.5 / (0.7 * 960 / 48) / 5
func at(_ k: Int, speed: Double = 1) -> (Double, Double) { (Double(k) * cellsPerCheck * speed * 0.8, Double(k) * cellsPerCheck * speed * 0.6) }

func withObject(_ g: [Float], cx: Int, cy: Int, size: Int, by amount: Float = 0.25) -> [Float] {
    var out = g
    for y in (cy - size / 2)..<(cy + size / 2) {
        for x in (cx - size / 2)..<(cx + size / 2) where x >= 0 && x < W && y >= 0 && y < H {
            out[y * W + x] = max(0, out[y * W + x] - amount)
        }
    }
    return out
}

// MARK: Drift (the 2026-12-27 defect)

for s in [MotionSensitivity.low, .medium, .high] {
    var d = SceneMotionDetector()
    let results = (0..<300).map { k -> SceneMotionDetector.Result in let (x, y) = at(k); return d.feed(driftScene(x, y), sensitivity: s) }
    let fires = results.indices.filter { results[$0].fire }
    check("drift 12.5 px/s for 60 s does not fire on \(s.rawValue)", fires.isEmpty,
          "fired at checks \(fires), max score \(results.map(\.score).max() ?? 0)")
    check("drift does not pause the trigger on \(s.rawValue)", !results.contains { $0.pictureMoved })
    check("the shift found follows the drift (under a cell) on \(s.rawValue)",
          results.dropFirst(20).allSatisfy { abs($0.shift.dx) <= 1 && abs($0.shift.dy) <= 1 },
          "\(results.dropFirst(20).prefix(5).map(\.shift))")
}
for speed in [1.0, 3.0] {
    var d = SceneMotionDetector()
    let maxScore = (0..<300).map { k -> Float in let (x, y) = at(k, speed: speed); return d.feed(driftScene(x, y), sensitivity: .high).score }.max() ?? 0
    print(String(format: "info: drift x%.0f (%.1f px/s): max score %.4f (High fires above 0.0004)", speed, 12.5 * speed, maxScore))
    check(String(format: "drift x%.0f stays under High's threshold", speed), maxScore <= 0.0004, "\(maxScore)")
}

// MARK: Slow brightness ramp, noise

do {
    var down = SceneMotionDetector()
    let dr = (0..<300).map { k -> SceneMotionDetector.Result in
        let (x, y) = at(k); return down.feed(driftScene(x, y, gain: 1 - 0.5 * Double(k) / 300), sensitivity: .high)
    }
    check("1 EV darker over 60 s while drifting does not fire", !dr.contains { $0.fire })
    var up = SceneMotionDetector()
    let ur = (0..<300).map { k in up.feed(driftScene(3, 2, gain: 1 + 0.3 * Double(k) / 300), sensitivity: .high) }
    check("0.4 EV brighter over 60 s does not fire", !ur.contains { $0.fire })
    var noise = SceneMotionDetector()
    let nr = (0..<300).map { _ in noise.feed(driftScene(5, 5, grain: 0.05), sensitivity: .high) }
    check("sensor noise alone does not fire on High", !nr.contains { $0.fire }, "max score \(nr.map(\.score).max() ?? 0)")
}

// MARK: An object entering while the field drifts

do {
    var d = SceneMotionDetector()
    let before = (0..<50).map { k -> SceneMotionDetector.Result in let (x, y) = at(k); return d.feed(driftScene(x, y), sensitivity: .medium) }
    check("no fire before the object arrives", !before.contains { $0.fire })
    let during = (0..<40).map { n -> SceneMotionDetector.Result in
        let (x, y) = at(50 + n); return d.feed(withObject(driftScene(x, y), cx: W - n, cy: 30, size: 6), sensitivity: .medium)
    }
    let first = during.firstIndex { $0.fire }
    check("a bird-sized object flying in while drifting fires on Med within 20 checks", (first ?? 99) <= 20,
          "first fire \(first.map(String.init) ?? "none"); scores \(during.map { String(format: "%.4f", $0.score) })")
    if let first, let at = during[first].change {
        check("the change is located at the object (right side, its height)", at.x > 0.5 && abs(at.y - 0.48) < 0.06, "\(at)")
    } else { check("the change is located at the object (right side, its height)", false, "no location") }
}

// MARK: The eyepiece circle

do {
    let circle = SceneMotionDetector.Circle(centreX: 0.5, centreY: 0.5, radius: 0.36, aspect: 0.75)
    func inCircle(_ g: [Float]) -> [Float] {
        var out = g
        for k in out.indices {
            let ux = 0.15 + 0.7 * (Float(k % W) + 0.5) / Float(W), uy = 0.15 + 0.7 * (Float(k / W) + 0.5) / Float(H)
            let dx = (ux - 0.5) * 0.75, dy = uy - 0.5
            if dx * dx + dy * dy > 0.36 * 0.36 { out[k] = 0.02 }
        }
        return out
    }
    // Faster (25 and 50 px/s) and another direction: the scene entering at the circle's leading edge is not a change.
    for speed in [2.0, 4.0] {
        var f = SceneMotionDetector()
        let fast = (0..<300).map { k -> SceneMotionDetector.Result in
            let t = Double(k) * cellsPerCheck * speed
            return f.feed(inCircle(driftScene(t * 0.6, -t * 0.8)), sensitivity: .high, circle: circle)
        }
        check(String(format: "drift x%.0f (%.0f px/s) inside the circle does not fire", speed, 12.5 * speed), !fast.contains { $0.fire },
              "fired at \(fast.indices.filter { fast[$0].fire })")
    }
    var d = SceneMotionDetector()
    let drift = (0..<300).map { k -> SceneMotionDetector.Result in
        let (x, y) = at(k); return d.feed(inCircle(driftScene(x, y)), sensitivity: .high, circle: circle)
    }
    check("drift inside a black eyepiece circle does not fire", !drift.contains { $0.fire },
          "fired at \(drift.indices.filter { drift[$0].fire })")
    check("the circle is used", (100..<(W * H)).contains(drift.last?.insideCells ?? 0), "\(drift.last?.insideCells ?? 0)")
    let obj = (0..<6).map { n -> SceneMotionDetector.Result in
        let (x, y) = at(300 + n); return d.feed(inCircle(withObject(driftScene(x, y), cx: 24, cy: 32, size: 8)), sensitivity: .medium, circle: circle)
    }
    check("an object inside the circle fires", obj.contains { $0.fire }, "\(obj.map(\.score))")
    check("a circle too small to judge is ignored",
          SceneMotionDetector.insideMask(SceneMotionDetector.Circle(centreX: 0.5, centreY: 0.5, radius: 0.05, aspect: 0.75)) == nil)
}

// MARK: The earlier cases (2026-12-10 tuning)

do {
    var d = SceneMotionDetector()
    check("grain never fires", !(0..<50).map { _ in d.feed(scene(grain: 0.04), sensitivity: .high) }.contains { $0.fire })
    var down = SceneMotionDetector(); var gain: Float = 1
    check("exposure ramp 1.5 EV darker never fires", !(0..<22).map { _ -> SceneMotionDetector.Result in gain /= 1.05; return down.feed(scene(gain: gain), sensitivity: .high) }.contains { $0.fire })
    var bump = SceneMotionDetector()
    for _ in 0..<5 { _ = bump.feed(scene(), sensitivity: .high) }
    let r = bump.feed(scene(dx: 3), sensitivity: .high)
    check("a bump pauses instead of firing", r.pictureMoved && !r.fire, "\(r)")
    var bird = SceneMotionDetector()
    for _ in 0..<5 { _ = bird.feed(scene(), sensitivity: .medium) }
    let br = (0..<3).map { _ in bird.feed(withObject(scene(), cx: 24, cy: 32, size: 10, by: 0.2), sensitivity: .medium) }
    check("a bird-sized object fires on Med within 3 checks", br.contains { $0.fire }, "\(br.map(\.score))")
    var med = SceneMotionDetector(), high = SceneMotionDetector()
    for _ in 0..<5 { _ = med.feed(scene(), sensitivity: .medium); _ = high.feed(scene(), sensitivity: .high) }
    check("a tiny object does not fire on Med", !(0..<3).map { _ in med.feed(withObject(scene(), cx: 24, cy: 32, size: 4, by: 0.2), sensitivity: .medium) }.contains { $0.fire })
    check("a tiny object fires on High", (0..<3).map { _ in high.feed(withObject(scene(), cx: 24, cy: 32, size: 4, by: 0.2), sensitivity: .high) }.contains { $0.fire })
    var off = SceneMotionDetector()
    check("Off never fires", !off.feed(withObject(scene(), cx: 24, cy: 32, size: 10), sensitivity: .off).fire)
}

// MARK: Cost

do {
    var d = SceneMotionDetector()
    let frames = (0..<400).map { k -> [Float] in let (x, y) = at(k); return driftScene(x, y) }
    for k in 0..<100 { _ = d.feed(frames[k], sensitivity: .high) }
    let t0 = CFAbsoluteTimeGetCurrent()
    for k in 100..<400 { _ = d.feed(frames[k], sensitivity: .high) }
    let ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000 / 300
    print(String(format: "info: one trigger check (shift search, sub-cell fit, resample, compare, update): %.3f ms on this Mac; %.1f ms CPU a second at 5 checks a second", ms, ms * 5))
}

print(failures == 0 ? "MotionTriggerCheck: all checks PASS" : "MotionTriggerCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
