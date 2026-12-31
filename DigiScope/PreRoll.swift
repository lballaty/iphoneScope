//
// File: DigiScope/PreRoll.swift
// Description: Video pre-roll ("recording just before you press", release plan J11, Design/Pre-Capture.md). While armed in
//              Video mode the camera phone keeps encoding the live picture into 1-second fragmented-MP4 segments held in
//              memory (VideoRecorder's segmented mode); only the last N seconds are kept. A press keeps those segments and
//              everything after it on disk, and the stop saves pre-roll + the recorded part as one clip, trimmed to start
//              N seconds before the press.
//              PreRollRules: the pure rules (choices, the ring's trim, the save plan, when to disarm), tested on the Mac
//              (Tools/PreRoll/PreRollCheck). PreRollRing: the segment store (thread-safe), which spills to a file after
//              the press so a long recording is not held in memory.
//              Also PreCaptureBest: the photo side ("Sharpest from before the press"): which kept live frame is the
//              sharpest before the press, and the running tally of how often it beats the frame at the press.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40)
// Created: 2026-12-30
//

import Foundation

/// The camera phone's settings, kept between launches. A launch argument with the same key (`-preRollSeconds 10`,
/// `-preCaptureBest YES`) applies for that launch (device tests) without being saved.
enum PreRollSettings {
    static let secondsKey = "preRollSeconds"
    static let preCaptureBestKey = "preCaptureBest"
    static var seconds: Int { PreRollRules.rounded(UserDefaults.standard.integer(forKey: secondsKey)) }
    static var preCaptureBest: Bool { UserDefaults.standard.bool(forKey: preCaptureBestKey) }
}

enum PreRollRules {
    /// Offered lengths in seconds; 0 = off (the default).
    static let choices: [Int] = [0, 5, 10, 20, 30]
    /// The longest length offered. Set from the 10-minute heat and battery measurement (Design/Pre-Capture.md, section 4).
    static let offeredMaximum = 30
    /// Segment length (seconds): each segment starts with a key frame, so the clip can start within one segment of the
    /// asked time and is then trimmed exactly. 1 s keeps the extra held in memory to at most one segment.
    static let segmentSeconds = 1.0
    /// Safety cap on what the ring may hold in memory (bytes), whatever the bit rate.
    static let maximumRingBytes = 120 * 1_048_576
    /// Battery at or below this (not charging) disarms pre-roll; it is not armed again until the user chooses it.
    static let batteryFloorPercent = 15

    static var offered: [Int] { choices.filter { $0 <= offeredMaximum } }

    /// The nearest offered length (0 = off).
    static func rounded(_ seconds: Int) -> Int {
        let clamped = max(0, min(offeredMaximum, seconds))
        return offered.min { abs($0 - clamped) < abs($1 - clamped) } ?? 0
    }

    struct Segment: Equatable {
        /// Presentation time of the segment's first frame (seconds, the camera clock).
        var start: Double
        var duration: Double
        var bytes: Int
        var end: Double { start + duration }
    }

    /// How many of the oldest segments to drop so the ring still covers `keep` seconds before `now`, and no more than
    /// one extra segment: the oldest goes when the next one alone already starts `keep` seconds or more before now.
    /// Also drops oldest segments while the ring holds more than `maximumBytes`.
    static func dropCount(_ ring: [Segment], keep: Double, now: Double, maximumBytes: Int = maximumRingBytes) -> Int {
        var drop = 0
        while ring.count - drop >= 2, now - ring[drop + 1].start >= keep { drop += 1 }
        var bytes = ring[drop...].reduce(0) { $0 + $1.bytes }
        while ring.count - drop >= 2, bytes > maximumBytes {
            bytes -= ring[drop].bytes
            drop += 1
        }
        return drop
    }

    struct SavePlan: Equatable {
        /// First segment of the ring to keep.
        var firstSegment: Int
        /// Start of that segment (the saved file's first frame): the export trims `trimStart - keptStart` from it.
        var keptStart: Double
        /// Where the saved clip starts (seconds, camera clock): N seconds before the press, or the oldest kept frame.
        var trimStart: Double
        /// Pre-roll actually available (seconds before the press).
        var preRollSeconds: Double
    }

    /// Which segments to keep at a press and where the clip starts. `ring` oldest first.
    static func savePlan(_ ring: [Segment], press: Double, preRoll: Double) -> SavePlan {
        guard let oldest = ring.first else { return SavePlan(firstSegment: 0, keptStart: press, trimStart: press, preRollSeconds: 0) }
        let wanted = press - preRoll
        // The last segment starting at or before the wanted start (it holds the wanted start, from its key frame).
        let first = ring.lastIndex { $0.start <= wanted + 0.0005 } ?? 0
        let start = max(wanted, oldest.start, ring[first].start)
        return SavePlan(firstSegment: first, keptStart: ring[first].start, trimStart: start, preRollSeconds: max(0, press - start))
    }

    /// The saved clip's expected length: from the trim start to the last frame.
    static func expectedSeconds(_ plan: SavePlan, lastFrame: Double) -> Double { max(0, lastFrame - plan.trimStart) }

    /// Seconds to trim from the start of the saved file.
    static func trimOffset(_ plan: SavePlan) -> Double { max(0, plan.trimStart - plan.keptStart) }

    /// Heat levels as the phones report them, mapped to one scale: 0 nominal, 1 fair/moderate, 2 serious/severe,
    /// 3 critical and above.
    enum Heat: Int, Comparable {
        case nominal = 0, fair, serious, critical
        static func < (a: Heat, b: Heat) -> Bool { a.rawValue < b.rawValue }
        var name: String { ["nominal", "fair", "serious", "critical"][rawValue] }
    }

    enum DisarmReason: String, Equatable {
        case battery, heat
    }

    /// Why armed pre-roll must stop now (nil: it may stay armed). Serious heat or a low battery that is not charging.
    static func disarmReason(batteryPercent: Int?, charging: Bool, heat: Heat) -> DisarmReason? {
        if heat >= .serious { return .heat }
        if let b = batteryPercent, b <= batteryFloorPercent, !charging { return .battery }
        return nil
    }

    /// Memory the ring needs for `seconds` at `bitsPerSecond` (one segment extra), in bytes.
    static func ringBytes(seconds: Int, bitsPerSecond: Double) -> Int {
        Int((Double(seconds) + segmentSeconds) * bitsPerSecond / 8)
    }
}

/// The segments of an armed pre-roll (any thread; a lock guards it). Before the press: init segment + the last N seconds in
/// memory. At the press: the kept segments go to `file`, and every later segment is appended there.
final class PreRollRing {
    private let lock = NSLock()
    private var initSegment: Data?
    private var segments: [(info: PreRollRules.Segment, data: Data)] = []
    private var keepSeconds: Double
    private(set) var file: URL?
    private var handle: FileHandle?
    private var plan: PreRollRules.SavePlan?
    private var droppedTotal = 0
    private var writeError: String?

    init(keepSeconds: Double) { self.keepSeconds = keepSeconds }

    var pressed: Bool { lock.withLock { plan != nil } }

    /// Seconds of video now held and bytes in memory (for the log and the indicator).
    var held: (seconds: Double, bytes: Int, segments: Int) {
        lock.withLock {
            let secs = (segments.last?.info.end ?? 0) - (segments.first?.info.start ?? 0)
            return (max(0, secs), segments.reduce(0) { $0 + $1.data.count }, segments.count)
        }
    }

    func addInit(_ data: Data) {
        lock.withLock { initSegment = data }
    }

    /// A finished media segment (the writer's delegate queue).
    func add(_ data: Data, start: Double, duration: Double) {
        lock.withLock {
            let info = PreRollRules.Segment(start: start, duration: duration, bytes: data.count)
            if plan != nil {
                write(data)
                return
            }
            segments.append((info, data))
            let drop = PreRollRules.dropCount(segments.map(\.info), keep: keepSeconds, now: info.end)
            if drop > 0 {
                segments.removeFirst(drop)
                droppedTotal += drop
            }
        }
    }

    /// The press: keeps the segments the plan needs and writes them to a new file. Returns the plan.
    func press(at time: Double, directory: URL) -> PreRollRules.SavePlan {
        lock.withLock {
            let p = PreRollRules.savePlan(segments.map(\.info), press: time, preRoll: keepSeconds)
            plan = p
            let url = directory.appendingPathComponent("DigiScope-preroll-\(UUID().uuidString).mp4")
            FileManager.default.createFile(atPath: url.path, contents: nil)
            file = url
            handle = try? FileHandle(forWritingTo: url)
            if handle == nil { writeError = "could not open \(url.lastPathComponent)" }
            if let initSegment { write(initSegment) }
            for s in segments[min(p.firstSegment, segments.count)...] { write(s.data) }
            segments.removeAll()
            return p
        }
    }

    /// After the writer has finished (all segments delivered): closes the file. Nil error = the file is complete.
    func close() -> (url: URL?, plan: PreRollRules.SavePlan?, error: String?) {
        lock.withLock {
            try? handle?.close()
            handle = nil
            return (file, plan, writeError)
        }
    }

    private func write(_ data: Data) {
        guard let handle else { return }
        do { try handle.write(contentsOf: data) } catch { writeError = error.localizedDescription }
    }
}

/// "Sharpest from before the press" (photo pre-capture, J11): the sharpest kept frame before the press, compared with the
/// frame at the press (same live-picture size, so the measure is comparable).
enum PreCaptureBest {
    /// The ring kept for it (seconds), at the pre-capture rate (10 frames a second).
    static let windowSeconds = 1.0

    /// Index of the sharpest score (ties: the latest, nearest the press), or nil for none.
    static func sharpest(_ scores: [Float]) -> Int? {
        guard !scores.isEmpty else { return nil }
        var best = 0
        for i in scores.indices where scores[i] >= scores[best] { best = i }
        return best
    }

    /// Running tally: presses compared, and how many times the before-press frame was sharper than the frame at the press.
    struct Tally: Equatable {
        var compared = 0
        var beforeSharper = 0
        mutating func add(before: Float, atPress: Float?) {
            guard let atPress else { return }
            compared += 1
            if before > atPress { beforeSharper += 1 }
        }
        var line: String {
            compared == 0 ? "no comparisons yet"
                : String(format: "before-press frame sharper in %d of %d presses (%.0f%%)", beforeSharper, compared,
                         Double(beforeSharper) * 100 / Double(compared))
        }
    }
}
