//
// File: DigiScope/MainThreadLoad.swift
// Description: Keeps the camera phone's main thread from redrawing the whole camera screen with every camera frame,
//              and measures the main thread so the next CPU report names its cause. Build 13 regression 2
//              (2026-12-31, iPhone 12): iOS wrote a CPU use report (90 s of CPU in 166 s, 54 %, limit 50 % over
//              180 s) during the fast-shutter test; most of its samples were SwiftUI/UIKit screen updates on the main
//              thread, while the app's own measured frame work was under 10 % of a core. The camera reports ISO,
//              shutter, white-balance gains and lens position as they change, up to every frame in auto, and each
//              report set a published value, so the camera screen (and the state sent to the remote) was rebuilt up
//              to 30 times a second. ReadoutPacer lets them through at most 5 times a second, latest value always
//              kept (Design/Main-Thread-Load.md). MainQueueDelay and ThreadCPU measure the main thread for the
//              always-on [MAIN_THREAD] line. Pure Foundation/Darwin: Tools/MainThreadLoad/MainThreadLoadCheck runs it
//              on a Mac. Android already paced its readouts the same way (CameraController.readoutCallback: every
//              200 ms, set only when changed); its main-thread line is not built yet (android/PARITY.md).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 cpu report)
// Created: 2026-12-31
//

import Darwin
import Foundation

/// Paces values that arrive from the camera at frame rate onto the main thread: the first change after a quiet
/// interval goes at once, later ones wait for the interval, and the latest value is always the one applied.
/// Not thread-safe: keep it behind one lock with the pending values.
struct ReadoutPacer {
    /// 5 a second: a number on screen read by a person needs no more (and the remote's state is sent at most 10 a
    /// second anyway, RemoteLink.publish).
    static let defaultInterval = 0.2

    let interval: Double
    private(set) var lastFlush = -Double.infinity
    private(set) var scheduled = false
    /// Changes offered and flushes run since the last takeCounts().
    private(set) var received = 0
    private(set) var flushes = 0

    init(interval: Double = ReadoutPacer.defaultInterval) {
        self.interval = interval
    }

    /// A value changed at `now` (seconds, any monotonic clock). Returns the wait before the caller should run a flush,
    /// or nil when a flush is already scheduled (it will apply this value too).
    mutating func offer(now: Double) -> Double? {
        received += 1
        guard !scheduled else { return nil }
        scheduled = true
        return max(0, lastFlush + interval - now)
    }

    /// The scheduled flush ran at `now`.
    mutating func flushed(now: Double) {
        scheduled = false
        lastFlush = now
        flushes += 1
    }

    mutating func takeCounts() -> (received: Int, flushes: Int) {
        defer { received = 0; flushes = 0 }
        return (received, flushes)
    }
}

/// The camera's latest readouts waiting for the next paced flush (nil: not changed since the last flush).
struct PendingReadouts: Equatable {
    var iso: Float?
    var duration: Double?
    var gains: [Float]?
    var temperature: Float?
    var tint: Float?
    var lens: Float?

    var isEmpty: Bool { self == PendingReadouts() }
}

/// How late work posted to the main queue runs: a probe is posted once a second from the frame queue and records how
/// long it waited. The remote's readback replies took ~5.7 s on the hot iPhone 12 (build 13 regression 2); this makes
/// such a wait visible in the always-on log. Main thread only.
struct MainQueueDelay: Equatable {
    /// A probe waiting longer than this counts as slow; longer than `stall` as a stall (logged at once).
    static let slow = 0.1
    static let stall = 1.0

    private(set) var probes = 0
    private(set) var slowCount = 0
    private(set) var stalls = 0
    private(set) var longest = 0.0
    private(set) var total = 0.0

    /// One probe that waited `seconds`. Returns true when it was a stall.
    @discardableResult
    mutating func record(_ seconds: Double) -> Bool {
        let s = max(0, seconds)
        probes += 1
        total += s
        longest = max(longest, s)
        if s > Self.slow { slowCount += 1 }
        guard s > Self.stall else { return false }
        stalls += 1
        return true
    }

    var mean: Double { probes > 0 ? total / Double(probes) : 0 }

    mutating func take() -> MainQueueDelay {
        defer { self = MainQueueDelay() }
        return self
    }
}

enum ThreadCPU {
    /// CPU time (user + system, seconds) a thread has used, or nil when it can't be read. One system call.
    static func seconds(_ thread: thread_act_t) -> Double? {
        var info = thread_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Double(info.user_time.seconds) + Double(info.user_time.microseconds) / 1_000_000
            + Double(info.system_time.seconds) + Double(info.system_time.microseconds) / 1_000_000
    }

    /// CPU time (user + system, seconds) the whole process has used.
    static func processSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }
}

/// The always-on [MAIN_THREAD] line, every 30 s (10 s with diagnostics on), and its verdict.
enum MainThreadLoadLog {
    /// Always-on interval; with diagnostics on the line comes with each 10 s load line instead.
    static let interval = 30.0
    static let testInterval = 10.0
    /// The main thread above this share of one core over a window is logged as a warning: the screen should cost little
    /// next to the camera work (a provisional budget, Design/Main-Thread-Load.md).
    static let mainBudgetPercent = 50.0

    struct Window: Equatable {
        var seconds: Double
        /// CPU seconds used in the window by the main thread (nil: unreadable) and the whole app.
        var mainCPU: Double?
        var processCPU: Double
        /// Published changes of the camera model (each asks SwiftUI to rebuild the camera screen).
        var modelChanges: Int
        /// Camera readouts received from the camera and paced flushes applied.
        var readoutsReceived: Int
        var readoutFlushes: Int
        var delay: MainQueueDelay
    }

    static func percent(_ cpu: Double, _ seconds: Double) -> Double { cpu / max(seconds, 0.001) * 100 }

    /// Warning when the main thread is over budget or a stall happened.
    static func isWarning(_ w: Window) -> Bool {
        w.delay.stalls > 0 || (w.mainCPU.map { percent($0, w.seconds) > mainBudgetPercent } ?? false)
    }

    static func line(_ w: Window) -> String {
        let main = w.mainCPU.map { String(format: "%.0f%%", percent($0, w.seconds)) } ?? "unreadable"
        return String(format: "main thread [MAIN_THREAD] %.0f s: CPU %@ of a core (whole app %.0f%%), screen updates asked %d (%.1f/s), camera readouts %d from the camera -> %d applied (at most %.0f/s), main queue delay longest %.0f ms, mean %.0f ms, %d over %.0f ms, %d over %.0f s (%d probes)",
                      w.seconds, main, percent(w.processCPU, w.seconds), w.modelChanges,
                      Double(w.modelChanges) / max(w.seconds, 0.001), w.readoutsReceived, w.readoutFlushes,
                      1 / ReadoutPacer.defaultInterval, w.delay.longest * 1000, w.delay.mean * 1000,
                      w.delay.slowCount, MainQueueDelay.slow * 1000, w.delay.stalls, MainQueueDelay.stall, w.delay.probes)
    }

    /// The line written at once when one probe waited over a second (at most one every 10 s; the rest are counted).
    static func stallLine(_ seconds: Double) -> String {
        String(format: "main thread STALL [MAIN_STALL]: work posted to the main thread waited %.0f ms (screen updates, remote replies and the shutter wait behind it)", seconds * 1000)
    }
}
