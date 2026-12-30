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
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              feat/lightremotehint): LightRemoteHint, the once-per-session focusing hint's show rule (peaking, loupe or
//              focus helper on with Light remote: follow the focus number, which keeps its full pace, or the camera phone)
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

/// The focusing hint (feat/lightremotehint, operator 2026-12-30: Light remote keeps its 4 a second even while focusing).
/// The focus aid's and the focus helper's readings travel in the camera phone's state (sent when they change, at most
/// 10 times a second, RemoteLink.publish), not with the live pictures, so they keep their full pace on a light remote;
/// peaking is worked out from the received pictures, so it follows the 4 a second. Once per session, when Light remote
/// is on and peaking, the loupe or the focus helper is on, the remote says so: follow the focus number or the camera
/// phone's screen. Dismissable; it also goes by itself after `showSeconds`.
enum LightRemoteHint {
    static let showSeconds = 20.0

    /// Whether to show the hint now.
    static func shouldShow(light: Bool, connected: Bool, peaking: Bool, loupe: Bool, focusHelper: Bool,
                           shownThisSession: Bool) -> Bool {
        light && connected && !shownThisSession && (peaking || loupe || focusHelper)
    }

    /// Which aids are on, for the log ("peaking, loupe").
    static func aidsText(peaking: Bool, loupe: Bool, focusHelper: Bool) -> String {
        [peaking ? "peaking" : nil, loupe ? "loupe" : nil, focusHelper ? "focus helper" : nil].compactMap { $0 }.joined(separator: ", ")
    }
}
