//
// File: DigiScope/ShutterDelay.swift
// Description: Shutter delay on the iPhone, measured per photo (release plan J2/J5, Design/Shutter-Delay.md). Every camera
//              photo carries a ShutterDelay.Clock from the press: when the camera was asked (capturePhoto), when iOS
//              said the sensor took it (didCapturePhotoFor), the frame's own time (AVCapturePhoto.timestamp, converted
//              to the host clock: negative = exposed before the press, as zero shutter lag does) and when it was in
//              Photos. One always-on line per photo, code [SHUTTER_TIMING]:
//                "shutter timing [SHUTTER_TIMING] capture 12 (press, auto): press→asked 2 ms, press→taken 171 ms,
//                 frame 38 ms before the press, press→saved 905 ms"
//              The same numbers as Android's shot.timing (android/…/ShutterTiming.kt; the iPhone's name differs because AssistantIntents.swift already has a ShutterTiming). Also the "Shutter sound" rule
//              (iOS 18 shutter sound suppression; hidden where the phone does not allow it, as in Japan and Korea).
//              Pure (Foundation only): the clock values are passed in (host-clock seconds, CMClockGetHostTimeClock), so
//              Tools/ShutterDelay/ShutterDelayCheck checks the lines and rules on the Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)
// Created: 2026-12-30
//

import Foundation

enum ShutterDelay {
    /// One photo's times, host-clock seconds. `reference`: "press" (the shutter, timer off), or "shot start" (after a
    /// timer, Steady, Repeat or the motion trigger, where the press was seconds earlier on purpose).
    struct Clock: Equatable, Sendable {
        var reference: String
        var exposure: String
        var start: Double
        /// When the app asked for the photo (askCamera) and when the session queue started on it: where press→asked goes.
        var requested: Double?
        var onQueue: Double?
        var asked: Double?
        var taken: Double?
        var frame: Double?
    }

    /// Milliseconds from `from` to `to`, rounded to whole ms.
    static func ms(_ from: Double, _ to: Double) -> Int { Int(((to - from) * 1000).rounded()) }

    /// The frame's time against the press, in words: "38 ms before the press" / "12 ms after the press".
    static func frameText(_ ms: Int, reference: String) -> String {
        ms < 0 ? "\(-ms) ms before the \(reference)" : "\(ms) ms after the \(reference)"
    }

    /// The always-on line for one photo once it is in Photos (`saved`), or when it was lost (`saved` nil).
    static func line(capture id: Int64, clock c: Clock, saved: Double?) -> String {
        var parts: [String] = []
        var asked = "press→asked " + (c.asked.map { "\(ms(c.start, $0)) ms" } ?? "not asked")
        if let r = c.requested, let q = c.onQueue {
            asked += " (requested at \(ms(c.start, r)) ms, session queue from \(ms(c.start, q)) ms)"
        }
        parts.append(asked)
        parts.append("press→taken " + (c.taken.map { "\(ms(c.start, $0)) ms" } ?? "not reported"))
        parts.append("frame " + (c.frame.map { frameText(ms(c.start, $0), reference: c.reference) } ?? "time not reported"))
        parts.append("press→saved " + (saved.map { "\(ms(c.start, $0)) ms" } ?? "not saved"))
        return "shutter timing [SHUTTER_TIMING] capture \(id) (\(c.reference), \(c.exposure)): " + parts.joined(separator: ", ")
    }

    /// Whether a press may ask the camera at once, before the shot's bookkeeping (Design/Shutter-Delay.md): a Single photo
    /// with the timer off. Everything else (timer, Steady, Burst, Stack, Lucky, video) keeps its own start.
    static func asksAtPress(single: Bool, delay: Int, cameraPaused: Bool) -> Bool {
        single && delay == 0 && !cameraPaused
    }
}

/// A one-time value that can be awaited before or after it arrives; later values are ignored. Lets the shutter ask the
/// camera synchronously from the press (no hop to another task first) and wait for the sensor and the photo afterwards.
final class OneShot<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value?
    private var waiters: [CheckedContinuation<Value, Never>] = []

    init() {}

    /// The first call wins; every waiter (now or later) gets that value.
    func fulfil(_ v: Value) {
        lock.lock()
        guard value == nil else { lock.unlock(); return }
        value = v
        let w = waiters
        waiters = []
        lock.unlock()
        for c in w { c.resume(returning: v) }
    }

    func wait() async -> Value {
        await withCheckedContinuation { (c: CheckedContinuation<Value, Never>) in
            lock.lock()
            if let v = value {
                lock.unlock()
                c.resume(returning: v)
            } else {
                waiters.append(c)
                lock.unlock()
            }
        }
    }
}

/// "Shutter sound" (release plan R4): iOS 18's shutter sound suppression. The switch is shown only where the phone allows
/// it (AVCapturePhotoOutput.isShutterSoundSuppressionSupported is false in regions that require the sound, such as Japan
/// and Korea); the photo asks for silence only when the switch is off AND the phone allows it.
enum ShutterSound {
    /// Saved on the camera phone; true (the default) = the shutter sound plays, as before.
    static let key = "shutterSoundOn"

    static func showsSwitch(supported: Bool, cameraPhone: Bool) -> Bool { supported && cameraPhone }
    static func suppress(soundOn: Bool, supported: Bool) -> Bool { !soundOn && supported }
}
