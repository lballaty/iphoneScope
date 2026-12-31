//
// File: Tools/MainThreadLoad/MainThreadLoadCheck/main.swift
// Description: Mac check of the main-thread load fix (DigiScope/MainThreadLoad.swift, Design/Main-Thread-Load.md).
//              Build 13 regression 2 (2026-12-31, iPhone 12): iOS wrote a CPU use report (54 % over 166 s) whose
//              samples were mostly SwiftUI screen updates on the main thread; the camera's ISO, shutter, white-balance
//              and lens readouts each set a published value on every change, up to every frame. Checks: the readout
//              pacer lets a 30-a-second stream of four readouts through at most 5 times a second, applies the latest
//              value, sends the first change at once and the last one within the interval; before/after counts of
//              main-thread updates for 10 s of frames; the pacer's own cost per change; the main-queue delay counts;
//              the main thread's CPU reading against a measured busy loop; the [MAIN_THREAD] line; and a source scan
//              that the camera's four readouts go through the pacer, the frame handler posts the probe and the motion
//              handler writes the line.
//              Usage: MainThreadLoadCheck <DigiScope folder>
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 cpu report)
// Created: 2026-12-31
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: - Pacer: a 30 fps camera reporting four readouts each frame, 10 s

/// Simulated main queue: flushes scheduled at a time run in time order. Returns (offers, flushes, applied values).
func simulate(frames: Int, fps: Double, readoutsPerFrame: Int, interval: Double) -> (offers: Int, flushes: Int, lastApplied: Int, firstFlushAt: Double, lastFlushAt: Double) {
    var pacer = ReadoutPacer(interval: interval)
    var pending: Int?
    var scheduled: [Double] = []
    var applied = -1
    var flushTimes: [Double] = []
    var offers = 0
    func runFlushes(until t: Double) {
        while let first = scheduled.first, first <= t {
            scheduled.removeFirst()
            pacer.flushed(now: first)
            flushTimes.append(first)
            if let v = pending { applied = v; pending = nil }
        }
    }
    for frame in 0..<frames {
        let t = Double(frame) / fps
        runFlushes(until: t)
        for _ in 0..<readoutsPerFrame {
            offers += 1
            pending = frame
            if let wait = pacer.offer(now: t) { scheduled.append(t + wait) }
        }
    }
    runFlushes(until: .infinity)
    return (offers, flushTimes.count, applied, flushTimes.first ?? -1, flushTimes.last ?? -1)
}

let frames = 300, fps = 30.0
let before = frames * 4   // build 13: one main hop and one published set per readout change
let r = simulate(frames: frames, fps: fps, readoutsPerFrame: 4, interval: ReadoutPacer.defaultInterval)
print(String(format: "measured: 10 s at 30 fps, 4 readouts a frame: %d main-thread updates before, %d after (%.1f/s, %.0fx fewer)",
             before, r.flushes, Double(r.flushes) / 10, Double(before) / Double(max(r.flushes, 1))))
check("pacer: every change offered", r.offers == before, "\(r.offers)")
check("pacer: at most 5 a second (51 in 10 s)", r.flushes <= 51, "\(r.flushes)")
check("pacer: at least 4.5 a second while changes keep coming", r.flushes >= 45, "\(r.flushes)")
check("pacer: the last frame's value is the one applied", r.lastApplied == frames - 1, "\(r.lastApplied)")
check("pacer: the first change goes at once", r.firstFlushAt == 0, "\(r.firstFlushAt)")
check("pacer: the last change applied within the interval", r.lastFlushAt - Double(frames - 1) / fps <= ReadoutPacer.defaultInterval + 1e-9,
      "\(r.lastFlushAt)")
// A single change after a quiet second goes at once (a tap that changes ISO is shown without waiting).
var quiet = ReadoutPacer()
_ = quiet.offer(now: 0); quiet.flushed(now: 0)
check("pacer: a change after a quiet second goes at once", quiet.offer(now: 1.0) == 0)
quiet.flushed(now: 1.0)
let soon = quiet.offer(now: 1.05)
check("pacer: a change 50 ms after a flush waits the rest of the interval", soon.map { abs($0 - 0.15) < 1e-9 } == true, "\(String(describing: soon))")
check("pacer: further changes join the scheduled flush", quiet.offer(now: 1.1) == nil)
let counts = quiet.takeCounts()
check("pacer: counts taken and reset", counts.received == 4 && counts.flushes == 2 && quiet.takeCounts().received == 0, "\(counts)")
var pend = PendingReadouts()
check("pending: empty at start", pend.isEmpty)
pend.iso = 100
check("pending: not empty after a change", !pend.isEmpty)

// The pacer's own cost per change (it runs under a lock in each KVO callback).
var costPacer = ReadoutPacer()
let n = 2_000_000
let t0 = DispatchTime.now().uptimeNanoseconds
for i in 0..<n {
    if costPacer.offer(now: Double(i) * 1e-4) != nil, i % 7 == 0 { costPacer.flushed(now: Double(i) * 1e-4) }
}
let perChange = Double(DispatchTime.now().uptimeNanoseconds - t0) / Double(n)
print(String(format: "measured: pacer cost %.1f ns per change (%.3f ms a second at 120 changes a second)", perChange, perChange * 120 / 1e6))
check("pacer: under 1 µs per change", perChange < 1000, String(format: "%.1f ns", perChange))

// MARK: - Main-queue delay

var delay = MainQueueDelay()
check("delay: 50 ms is neither slow nor a stall", delay.record(0.05) == false && delay.slowCount == 0)
check("delay: 300 ms is slow, not a stall", delay.record(0.3) == false && delay.slowCount == 1 && delay.stalls == 0)
check("delay: 5.7 s (the remote's readback on the hot iPhone 12) is a stall", delay.record(5.7) == true && delay.stalls == 1)
check("delay: longest and mean", abs(delay.longest - 5.7) < 1e-9 && abs(delay.mean - 6.05 / 3) < 1e-9, "\(delay)")
let taken = delay.take()
check("delay: take returns the window and resets", taken.probes == 3 && delay.probes == 0 && delay.longest == 0)

// MARK: - Thread CPU against a measured busy loop

let port = mach_thread_self()
let cpuBefore = ThreadCPU.seconds(port)
let wallStart = Date()
var sink = 0.0
while Date().timeIntervalSince(wallStart) < 0.3 { for k in 0..<10_000 { sink += sqrt(Double(k)) } }
let cpuAfter = ThreadCPU.seconds(port)
if let b = cpuBefore, let a = cpuAfter {
    let used = a - b
    print(String(format: "measured: busy loop 0.30 s wall, thread CPU %.3f s (checksum %.0f)", used, sink.truncatingRemainder(dividingBy: 10)))
    check("thread CPU: a 0.3 s busy loop reads 0.2–0.4 s", used > 0.2 && used < 0.4, String(format: "%.3f", used))
} else {
    check("thread CPU: readable", false, "thread_info failed")
}
check("process CPU: at least the thread's", ThreadCPU.processSeconds() >= (cpuAfter ?? 0) - 0.01)

// MARK: - The line

let w = MainThreadLoadLog.Window(seconds: 10, mainCPU: 6.1, processCPU: 9.7, modelChanges: 312,
                                 readoutsReceived: 1180, readoutFlushes: 50, delay: taken)
let line = MainThreadLoadLog.line(w)
print("line: \(line)")
check("line: tagged and names the main thread's share", line.contains("[MAIN_THREAD]") && line.contains("CPU 61% of a core (whole app 97%)"), line)
check("line: screen updates, readouts and delay", line.contains("screen updates asked 312 (31.2/s)")
      && line.contains("camera readouts 1180 from the camera -> 50 applied (at most 5/s)")
      && line.contains("longest 5700 ms") && line.contains("1 over 1 s (3 probes)"), line)
check("line: over budget or a stall is a warning", MainThreadLoadLog.isWarning(w))
let calm = MainThreadLoadLog.Window(seconds: 30, mainCPU: 3, processCPU: 9, modelChanges: 90, readoutsReceived: 0,
                                    readoutFlushes: 0, delay: MainQueueDelay())
check("line: 10 % and no stall is not a warning", !MainThreadLoadLog.isWarning(calm))
check("line: unreadable main thread said so", MainThreadLoadLog.line(.init(seconds: 10, mainCPU: nil, processCPU: 1, modelChanges: 0,
                                                                           readoutsReceived: 0, readoutFlushes: 0,
                                                                           delay: MainQueueDelay())).contains("CPU unreadable"))
check("stall line: tagged with the wait", MainThreadLoadLog.stallLine(5.7).contains("[MAIN_STALL]") && MainThreadLoadLog.stallLine(5.7).contains("5700 ms"))

// MARK: - Source scan

let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
guard let model = try? String(contentsOfFile: folder + "/CameraModel.swift", encoding: .utf8) else {
    print("FAIL source: CameraModel.swift not readable in \(folder)"); exit(1)
}
/// The body of one KVO observation, from `device.observe(\.<key>` to the next `device.observe(`.
func observation(_ key: String) -> String? {
    guard let start = model.range(of: "device.observe(\\.\(key),") else { return nil }
    let rest = model[start.upperBound...]
    let end = rest.range(of: "device.observe(")?.lowerBound ?? rest.endIndex
    return String(rest[..<end])
}
for key in ["lensPosition", "exposureDuration", "iso", "deviceWhiteBalanceGains"] {
    let body = observation(key)
    check("source: \(key) goes through the readout pacer", body.map { $0.contains("offerReadout") && !$0.contains("onMain") } == true,
          body.map { String($0.prefix(300)) } ?? "observation not found")
}
func function(_ name: String) -> String? {
    guard let start = model.range(of: "func \(name)(") else { return nil }
    let rest = model[start.upperBound...]
    let end = rest.range(of: "\n    private func ")?.lowerBound ?? rest.range(of: "\n    func ")?.lowerBound ?? rest.endIndex
    return String(rest[..<end])
}
check("source: the frame handler posts the main-queue probe", function("handleFrame").map { $0.contains("probeMainQueueIfDue()") } == true)
check("source: the motion handler writes the [MAIN_THREAD] line", function("handleMotion").map { $0.contains("logMainThreadIfDue()") } == true)
check("source: applied readouts only set a value that differs", function("applyReadouts").map {
    $0.contains("if lensPosition != v") && $0.contains("iso != v") && $0.contains("exposureDuration != v")
        && $0.contains("temperature != v") && $0.contains("tint != v")
} == true)

print(failures == 0 ? "MainThreadLoadCheck: all passed" : "MainThreadLoadCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
