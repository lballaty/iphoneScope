//
// File: DigiScope/RepeatRun.swift
// Description: Settings for Repeat (interval shooting): how often, when to stop (photo count,
//              time, battery level) and whether to make a timelapse video at the end. Repeat
//              applies to Single, Burst and Stack (not Video). The run itself lives in CameraModel.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-astro): Star trails option (trails)
//

import Foundation

struct RepeatSettings: Codable, Equatable {
    /// Repeat on or off (the shutter starts a run only when on).
    var enabled = false
    /// Seconds between shots.
    var interval = 10
    /// Stop after this many photos (when limitCount is on).
    var limitCount = true
    var count = 30
    /// Stop after this many minutes (when limitTime is on).
    var limitTime = false
    var minutes = 10
    /// Stop when the camera phone's battery falls to this percentage (0 = never).
    var batteryStop = 20
    /// Assemble the run's photos into a video at the end.
    var timelapse = true
    /// Timelapse playback rate, photos per second.
    var timelapseFPS = 15
    /// Star trails (build 5): the run's photos lightened into one more photo; the timelapse then shows the trail
    /// building. Optional, so settings saved by an older version still load (nil = off).
    var trails: Bool?

    static let intervalPresets = [1, 2, 5, 10, 30, 60, 300, 900]
    static let intervalRange = 1...3600
    static let countRange = 2...9999
    static let minutesRange = 1...600
    static let batteryChoices = [0, 10, 20, 30, 50]
    static let fpsChoices = [10, 15, 30]

    /// Values within range, with at least one stop limit on.
    var clamped: RepeatSettings {
        var s = self
        s.interval = min(max(interval, Self.intervalRange.lowerBound), Self.intervalRange.upperBound)
        s.count = min(max(count, Self.countRange.lowerBound), Self.countRange.upperBound)
        s.minutes = min(max(minutes, Self.minutesRange.lowerBound), Self.minutesRange.upperBound)
        if !Self.batteryChoices.contains(s.batteryStop) { s.batteryStop = 20 }
        if !Self.fpsChoices.contains(s.timelapseFPS) { s.timelapseFPS = 15 }
        if !s.limitCount && !s.limitTime { s.limitCount = true }
        return s
    }

    /// "Every 10 s · 30 photos" (Shoot tab row).
    var summary: String {
        guard enabled else { return "Off" }
        var parts = ["Every \(Self.duration(interval))"]
        if limitCount { parts.append("\(count) photos") }
        if limitTime { parts.append("\(minutes) min") }
        if trails == true { parts.append("trails") }
        return parts.joined(separator: " · ")
    }

    /// The Shoot tab row on screen, in the phone's language (`summary` stays English for the log).
    var shownSummary: LocalizedStringResource {
        guard enabled else { return LocalizedStringResource("Off", comment: "Repeat: off") }
        var parts = [String(localized: "Every \(Self.shownDuration(interval))", comment: "Repeat: interval, e.g. Every 10 s")]
        if limitCount { parts.append(String(localized: "\(count) photos", comment: "Repeat: stop after this many photos")) }
        if limitTime { parts.append(String(localized: "\(minutes) min", comment: "Repeat: stop after this many minutes")) }
        if trails == true { parts.append(String(localized: "trails", comment: "Repeat: star trails are made")) }
        return "\(parts.joined(separator: " · "))"
    }

    /// A duration on screen: 1 s, 30 s, 1 min, 1 min 30 s.
    static func shownDuration(_ seconds: Int) -> LocalizedStringResource {
        if seconds < 60 { return LocalizedStringResource("\(seconds) s", comment: "A duration in seconds") }
        let m = seconds / 60, s = seconds % 60
        return s == 0 ? LocalizedStringResource("\(m) min", comment: "A duration in minutes")
            : LocalizedStringResource("\(m) min \(s) s", comment: "A duration in minutes and seconds")
    }

    /// 1 s, 30 s, 1 min, 1 min 30 s, 15 min.
    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        let m = seconds / 60, s = seconds % 60
        return s == 0 ? "\(m) min" : "\(m) min \(s) s"
    }

    /// 0:07, 12:30, 1:02:00.
    static func clock(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
