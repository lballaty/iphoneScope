//
// File: Tools/ShutterDelay/ShutterDelayCheck/main.swift
// Description: Mac check of the shutter delay work (DigiScope/ShutterDelay.swift, Design/Shutter-Delay.md, release plan
//              J2/J5 and R4): the SHUTTER_TIMING line (press→asked with where the wait went, press→taken, the frame's own
//              time before or after the press, press→saved; missing values named), which presses ask the camera at once,
//              the one-time value the press waits on (OneShot: before or after it arrives, first value wins), and the
//              "Shutter sound" rules (switch only on a camera phone where iOS allows it; silence asked only then). Source
//              scan of CameraModel.swift: the camera is asked before any per-shot log line (capturePhoto ahead of the
//              PhotoQuality line), a Single press asks the camera in shutter(delay:) before the task hop, and deferred
//              photo processing stays off.
//              Build and run: swiftc -o /tmp/sd-check Tools/ShutterDelay/ShutterDelayCheck/main.swift DigiScope/ShutterDelay.swift
//              then /tmp/sd-check DigiScope
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)
// Created: 2026-12-30
//

import Foundation

var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

print("== SHUTTER_TIMING line")
let full = ShutterDelay.Clock(reference: "press", exposure: "auto", start: 100.0, requested: 100.0004, onQueue: 100.001,
                              asked: 100.003, taken: 100.122, frame: 99.981)
let line = ShutterDelay.line(capture: 12, clock: full, saved: 100.749)
print("    \(line)")
gate(line.hasPrefix("shutter timing [SHUTTER_TIMING] capture 12 (press, auto): "), "the line carries its code, the capture and press/exposure")
gate(line.contains("press→asked 3 ms (requested at 0 ms, session queue from 1 ms)"), "press→asked with where the wait went")
gate(line.contains("press→taken 122 ms"), "press→taken in whole ms")
gate(line.contains("frame 19 ms before the press"), "a frame exposed before the press (zero shutter lag) says so")
gate(line.contains("press→saved 749 ms"), "press→saved")
var late = full
late.frame = 100.252
late.reference = "shot start"
late.exposure = "manual"
let lateLine = ShutterDelay.line(capture: 3, clock: late, saved: nil)
gate(lateLine.contains("(shot start, manual)") && lateLine.contains("frame 252 ms after the shot start"), "a later frame and the shot-start reference")
gate(lateLine.contains("press→saved not saved"), "a photo not saved is said, not left out")
let bare = ShutterDelay.line(capture: 1, clock: ShutterDelay.Clock(reference: "press", exposure: "auto", start: 5), saved: 6)
gate(bare.contains("press→asked not asked") && !bare.contains("requested at") && bare.contains("press→taken not reported")
     && bare.contains("frame time not reported") && bare.contains("press→saved 1000 ms"), "missing times are named")
gate(ShutterDelay.ms(0, 0.0005) == 1 && ShutterDelay.ms(0, 0.0004) == 0 && ShutterDelay.ms(1, 0.9) == -100, "ms rounding and sign")

print("== Which presses ask the camera at once")
gate(ShutterDelay.asksAtPress(single: true, delay: 0, cameraPaused: false), "Single, timer off: asked at the press")
gate(!ShutterDelay.asksAtPress(single: true, delay: 3, cameraPaused: false), "a timer keeps its own start")
gate(!ShutterDelay.asksAtPress(single: true, delay: -1, cameraPaused: false), "Steady keeps its own start")
gate(!ShutterDelay.asksAtPress(single: false, delay: 0, cameraPaused: false), "Burst, Stack, Lucky and video keep their own start")
gate(!ShutterDelay.asksAtPress(single: true, delay: 0, cameraPaused: true), "a paused camera is not asked")

print("== OneShot (the press waits on it)")
let early = OneShot<Int>()
early.fulfil(7)
early.fulfil(9)
/// Values the waiters got (any thread).
final class Got: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []
    func add(_ v: String) { lock.lock(); values.append(v); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return values }
}
let waitedBefore = DispatchSemaphore(value: 0)
let gotBefore = Got()
Task.detached { gotBefore.add("\(await early.wait())"); waitedBefore.signal() }
gate(waitedBefore.wait(timeout: .now() + 2) == .success && gotBefore.all == ["7"], "a value set before the wait is returned; the first value wins")
let later = OneShot<String>()
let waitedAfter = DispatchSemaphore(value: 0)
let gotAfter = Got()
for _ in 0..<2 { Task.detached { gotAfter.add(await later.wait()); waitedAfter.signal() } }
DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { later.fulfil("x") }
gate(waitedAfter.wait(timeout: .now() + 2) == .success && waitedAfter.wait(timeout: .now() + 2) == .success && gotAfter.all == ["x", "x"],
     "every waiter gets a value that arrives later")

print("== Shutter sound (R4)")
gate(ShutterSound.showsSwitch(supported: true, cameraPhone: true), "switch shown on a camera phone where iOS allows silence")
gate(!ShutterSound.showsSwitch(supported: false, cameraPhone: true), "switch hidden where iOS requires the sound (Japan, Korea)")
gate(!ShutterSound.showsSwitch(supported: true, cameraPhone: false), "switch not on the remote")
gate(ShutterSound.suppress(soundOn: false, supported: true), "sound off and allowed: silence asked")
gate(!ShutterSound.suppress(soundOn: false, supported: false), "never asked where iOS does not allow it (it would throw)")
gate(!ShutterSound.suppress(soundOn: true, supported: true), "sound on: not silenced")

print("== Source (CameraModel.swift)")
let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
if let model = try? String(contentsOfFile: dir + "/CameraModel.swift", encoding: .utf8) {
    func body(of signature: String) -> String {
        guard let r = model.range(of: signature) else { return "" }
        let rest = model[r.upperBound...]
        let end = rest.range(of: "\n    func ") ?? rest.range(of: "\n    private func ") ?? rest.range(of: "\n    // MARK:")
        return String(rest[..<(end?.lowerBound ?? rest.endIndex)])
    }
    let ask = body(of: "func askCamera(")
    let capture = ask.range(of: "self.photoOutput.capturePhoto(with:")
    let quality = ask.range(of: "PhotoQuality.line(")
    let processing = ask.range(of: "asks for processing")
    gate(capture != nil && quality != nil && processing != nil
         && capture!.lowerBound < quality!.lowerBound && capture!.lowerBound < processing!.lowerBound,
         "askCamera asks the camera before the per-shot log lines")
    gate(ask.contains("processor.asked(at:") && ask.contains("timing?.onQueue"), "askCamera stamps when it was asked and when the queue began")
    let shutter = body(of: "func shutter(delay: Int)")
    let begin = shutter.range(of: "beginPhoto(")
    let hop = shutter.range(of: "Task { @MainActor in")
    gate(begin != nil && hop != nil && begin!.lowerBound < hop!.lowerBound, "a Single press asks the camera before the task hop")
    gate(shutter.contains("ShutterDelay.asksAtPress("), "the press uses the ShutterDelay rule")
    gate(model.contains("isAutoDeferredPhotoDeliveryEnabled = false"), "deferred photo processing stays off (photos are adjusted before saving)")
    gate(model.contains("isShutterSoundSuppressionEnabled = true") && model.contains("ShutterSound.suppress("),
         "silence is asked only through the ShutterSound rule")
} else {
    gate(false, "CameraModel.swift readable in \(dir)")
}

print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
