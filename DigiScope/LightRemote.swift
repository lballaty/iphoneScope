//
// File: DigiScope/LightRemote.swift
// Description: Light remote (plan E6, operator 2026-12-27): an older or cheaper iPhone used as the remote (iPhone XR, XS,
//              SE 2nd generation: the oldest that run iOS 18) asks for the live picture at most 4 times a second instead
//              of up to 12, and works out the exposure warnings once a second instead of five times. The camera phone
//              needs no change: it sends the next live picture only when the remote has acknowledged the last one (or
//              after 1 s), so a remote that acknowledges later gets fewer pictures, and both phones decode, send and
//              draw less. On by default on phones with less than 3.5 GB of memory (the iPhone XR, XS and SE 2 have
//              3 GB); a switch under ⋯ → Screen and power on the remote changes it. Logged: the setting at start and
//              when changed, with the memory that chose the default.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, lightremote)
// Created: 2026-12-27
//

import Foundation
import os

enum LightRemote {
    /// Live pictures a second a light remote asks for, at most.
    static let framesPerSecond = 4.0
    /// Exposure warnings worked out this often on a light remote (seconds), and normally.
    static let lightAnalysisInterval = 1.0
    static let normalAnalysisInterval = 0.2
    /// Phones with less memory than this start with Light remote on.
    static let memoryThreshold: UInt64 = 3_500_000_000

    static let key = "lightRemote"

    /// The default before anyone has chosen: on for phones with little memory.
    static func defaultOn(physicalMemory: UInt64) -> Bool { physicalMemory < memoryThreshold }

    /// How long to wait before acknowledging a live picture so pictures arrive at most `framesPerSecond` (0: at once).
    /// sinceLastAck: seconds since the previous acknowledgement was sent.
    static func ackDelay(light: Bool, sinceLastAck: TimeInterval) -> TimeInterval {
        guard light, sinceLastAck.isFinite, sinceLastAck >= 0 else { return 0 }
        return max(0, 1 / framesPerSecond - sinceLastAck)
    }

    static func analysisInterval(light: Bool) -> TimeInterval { light ? lightAnalysisInterval : normalAnalysisInterval }

    private static let cached = OSAllocatedUnfairLock<Bool?>(initialState: nil)

    /// On or off (any thread; read once from the settings, then kept).
    static var isOn: Bool {
        if let v = cached.withLock({ $0 }) { return v }
        let memory = ProcessInfo.processInfo.physicalMemory
        let stored = UserDefaults.standard.object(forKey: key) as? Bool
        let on = stored ?? defaultOn(physicalMemory: memory)
        cached.withLock { $0 = on }
        CaptureDiagnostics.mark(String(format: "light remote: %@ (%@, memory %.1f GB)", on ? "on" : "off",
                                       stored == nil ? "default for this phone" : "chosen", Double(memory) / 1e9))
        return on
    }

    /// Main: the switch on the remote.
    static func set(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: key)
        cached.withLock { $0 = on }
        CaptureDiagnostics.mark("light remote: \(on ? "on" : "off") (switched on the remote; live picture at most \(on ? "\(Int(framesPerSecond))" : "12") a second)")
    }
}
