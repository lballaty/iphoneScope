// File: DigiScope/RemoteBattery.swift
// Description: Battery levels on the remote (Development plan, "Later": battery levels on the remote, E5). Two compact
//              round percentage indicators on the remote's top bar, the Scope phone's (from the camera phone's state,
//              RemoteState.batteryPercent) and the Remote's own (UIDevice, or macOS's power source on a Mac). The rules
//              here are pure so the Mac check (Tools/MacTests/RemoteBatteryCheck) runs them as they are: when the scope
//              phone's reading counts as unavailable (not connected, no reading sent, or no state for staleAfter
//              seconds) instead of carrying a stale percentage forward; the number in the ring; the colour step; the
//              captions and the VoiceOver text; and the log line with the actual values.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery, E5)
// Created: 2026-12-27

import Foundation

enum RemoteBattery {
    /// Which device a ring is for.
    enum Device: String { case scope, remote }

    /// The camera phone re-sends its state at least this often while a remote is connected (CameraScreen's keep-alive),
    /// re-reading its battery first; so its reading is never older than this when the link is alive.
    static let keepAliveSeconds: TimeInterval = 30
    /// No state from the camera phone for this long: its percentage is shown as unavailable (two keep-alives missed,
    /// with room for a slow link).
    static let staleAfter: TimeInterval = 75

    /// Why a reading is not shown (English, for the log).
    enum Unavailable: String, Equatable {
        case notConnected = "not connected"
        case noReading = "the scope phone sent no reading"
        case stale = "no update from the scope phone"
        case unknown = "the system reports no battery level"
    }

    enum Reading: Equatable {
        case percent(Int)
        case unavailable(Unavailable)

        var percent: Int? { if case .percent(let p) = self { return p } else { return nil } }
    }

    /// The scope phone's reading on the remote. `ageSeconds`: time since the last state arrived (nil: none yet).
    static func scope(connected: Bool, percent: Int?, ageSeconds: TimeInterval?) -> Reading {
        guard connected, let age = ageSeconds else { return .unavailable(.notConnected) }
        guard age <= staleAfter else { return .unavailable(.stale) }
        guard let percent, percent >= 0 else { return .unavailable(.noReading) }
        return .percent(min(100, percent))
    }

    /// The remote's own battery from UIDevice's level (0...1; negative when iOS reports none).
    static func own(level: Float) -> Reading {
        guard level >= 0 else { return .unavailable(.unknown) }
        return .percent(min(100, Int((level * 100).rounded())))
    }

    /// The Mac remote's own battery; nil when the Mac has no battery (Mac mini, iMac, Mac Studio): then it shows no
    /// Remote ring at all rather than an empty one.
    static func mac(_ r: MacPowerRule.Reading) -> Reading? {
        r.percent.map { .percent(max(0, min(100, $0))) }
    }

    /// The number inside the ring: the percentage without the sign (the ring says it is a share), or a dash.
    static func ringText(_ r: Reading) -> String {
        r.percent.map(String.init) ?? "–"
    }

    /// How much of the ring is filled (0 when unavailable: an empty ring with a dash, never the last value).
    static func fraction(_ r: Reading) -> Double {
        Double(r.percent ?? 0) / 100
    }

    /// Colour step, the same thresholds as the battery warnings (DeviceWarning.battery: red below 10 %, amber below 30 %).
    enum Tone: Equatable { case normal, low, critical, unavailable }

    static func tone(_ r: Reading) -> Tone {
        guard let p = r.percent else { return .unavailable }
        return p < 10 ? .critical : p < 30 ? .low : .normal
    }

    /// The short caption under a ring.
    static func caption(_ d: Device) -> String {
        switch d {
        case .scope: return String(localized: "Scope phone", comment: "Caption under the scope (camera) phone's battery ring on the remote (keep short)")
        case .remote: return String(localized: "Remote", comment: "Save photos on: the phone or iPad that controls the camera phone")
        }
    }

    /// What VoiceOver reads for a ring.
    static func spokenText(_ d: Device, _ r: Reading) -> String {
        switch (d, r.percent) {
        case (.scope, let p?): return String(localized: "Scope phone battery: \(p)%", comment: "VoiceOver: the scope (camera) phone's battery on the remote")
        case (.scope, nil): return String(localized: "Scope phone battery: unavailable", comment: "VoiceOver: the scope phone's battery reading is not available on the remote")
        case (.remote, let p?): return String(localized: "Remote battery: \(p)%", comment: "VoiceOver: the remote's own battery")
        case (.remote, nil): return String(localized: "Remote battery: unavailable", comment: "VoiceOver: the remote's own battery reading is not available")
        }
    }

    /// One log line with the actual values: "battery rings: scope 82% (state 3 s old), remote 64%".
    static func logText(scope: Reading, ageSeconds: TimeInterval?, own: Reading?) -> String {
        func part(_ r: Reading) -> String {
            switch r {
            case .percent(let p): return "\(p)%"
            case .unavailable(let why): return "unavailable (\(why.rawValue))"
            }
        }
        let age = ageSeconds.map { String(format: " (state %.0f s old)", $0) } ?? ""
        return "battery rings: scope \(part(scope))\(age), remote \(own.map(part) ?? "none (no battery)")"
    }

    /// What the log records: the shown values only (a percentage change, or a change of availability), so a reading
    /// that only ages is not logged every second.
    static func logKey(scope: Reading, own: Reading?) -> String {
        "\(scope)|\(own.map { "\($0)" } ?? "none")"
    }
}
