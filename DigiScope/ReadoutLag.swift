//
// File: DigiScope/ReadoutLag.swift
// Description: The live readouts' freshness self-check (controller request 2027-01-01, after the build 13 gate round 3
//              "shown ISO: expected 2999, got 800"): whatever the next CPU change does, a number the panel shows
//              (ISO, shutter, focus position, white balance) must not freeze while the camera's value moves. Once a
//              second (the main-queue probe) the camera's latest readout and the value the panel last drew are fed in;
//              when the drawn value has matched no camera value of the last ~1.2 s for longer than `limit` seconds, one
//              error line [READOUT_LAG] names the readout, both values and how long, and one line when it recovers.
//              Not applied where the app holds its own value on purpose: manual exposure (ISO, shutter: the photo's
//              values, the live view may differ, J3), manual white balance. Pure logic: the Mac check
//              Tools/ReadoutLag/ReadoutLagCheck runs it with the readout pacer (5 a second) on a camera ramp, a frozen
//              panel and a steady camera.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 gate3)
// Created: 2027-01-01
//

import Foundation

struct ReadoutLagWatch {
    static let code = "READOUT_LAG"
    /// "ISO", "shutter", "focus", "temperature": the log lines' subject.
    let name: String
    /// How close counts as the same value: relative (ISO, shutter, kelvin) or absolute (lens 0…1).
    let relative: Bool
    let tolerance: Double
    /// Seconds the drawn value may match no recent camera value before the error (pacing is 0.2 s; 1 s is 5 updates).
    var limit = 1.0
    /// Camera samples kept (seconds).
    var window = 1.2

    private var camera: [(t: Double, v: Double)] = []
    private var staleSince: Double?
    private(set) var reported = false
    /// Episodes reported since launch (for the summary).
    private(set) var episodes = 0

    init(name: String, relative: Bool, tolerance: Double) {
        self.name = name
        self.relative = relative
        self.tolerance = tolerance
    }

    private func near(_ a: Double, _ b: Double) -> Bool {
        relative ? abs(a - b) <= tolerance * max(abs(a), abs(b), 1e-9) : abs(a - b) <= tolerance
    }

    /// One sample at `t`: the camera's latest value, the value the panel drew last, and whether the readout should
    /// follow the camera now. Returns a line to log (the error once per episode, then the recovery), or nil.
    mutating func sample(at t: Double, camera c: Double?, shown s: Double?, applies: Bool) -> (line: String, error: Bool)? {
        if let c { camera.append((t, c)) }
        // The samples of the window (one a second: the value now and a second ago).
        while camera.count > 1, camera[0].t < t - window { camera.removeFirst() }
        guard applies, let s, !camera.isEmpty else {
            return recover(at: t, why: applies ? "no value" : "not following the camera now")
        }
        let values = camera.map(\.v)
        let lo = values.min()!, hi = values.max()!
        // Fresh: equal to a recent camera value, or between two of them (a ramp the pacer samples 5 times a second).
        let fresh = values.contains { near($0, s) } || (s >= lo && s <= hi)
        if fresh { return recover(at: t, why: "matches the camera again") }
        if staleSince == nil { staleSince = t }
        guard let since = staleSince, t - since >= limit, !reported else { return nil }
        reported = true
        episodes += 1
        let moving = lo != hi ? String(format: "moving %@…%@", fmt(lo), fmt(hi)) : "steady at \(fmt(hi))"
        return (String(format: "readout SELF-CHECK FAIL [%@]: %@ shown %@ has matched no camera value for %.1f s (camera %@); the panel does not follow the camera",
                       Self.code, name, fmt(s), t - since, moving), true)
    }

    private mutating func recover(at t: Double, why: String) -> (line: String, error: Bool)? {
        defer { staleSince = nil; reported = false }
        guard reported, let since = staleSince else { return nil }
        return (String(format: "readout [%@]: %@ follows the camera again after %.1f s (%@)", Self.code, name, t - since, why), false)
    }

    private func fmt(_ v: Double) -> String {
        if name == "shutter" { return v >= 1 ? String(format: "%.1f s", v) : String(format: "1/%.0f s", 1 / max(v, 1e-9)) }
        return relative ? String(format: "%.0f", v) : String(format: "%.3f", v)
    }
}

/// What the camera phone's panel drew last (main thread only): set by ControlPanel's body (the visible panel, not its
/// sizing copies) from the state it draws, read by the once-a-second readout check in CameraModel.
final class ShownReadouts {
    static let shared = ShownReadouts()
    private(set) var iso: Double?
    private(set) var duration: Double?
    private(set) var lens: Double?
    private(set) var temperature: Double?
    /// Drawings since launch (the check's summary says the panel is drawn at all).
    private(set) var drawings = 0
    /// Visible panels on screen now (full screen hides the panel: its last values are then not "shown").
    var onScreen = 0

    func note(iso: Float, duration: Double, lens: Float, temperature: Float) {
        self.iso = Double(iso)
        self.duration = duration
        self.lens = Double(lens)
        self.temperature = Double(temperature)
        drawings += 1
    }
}
