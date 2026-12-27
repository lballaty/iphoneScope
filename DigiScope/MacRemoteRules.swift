//
// File: DigiScope/MacRemoteRules.swift
// Description: The Mac remote's rules that need no UIKit, so the Mac check (Tools/MacTests/MacRemoteCheck) compiles
//              this file as it is: which way the Mac app opens (Remote or Review, remembered), the Mac's name on the
//              link from its model identifier (hw.model, e.g. "Mac16,5" → "MacBook Pro 16-inch"), which link names
//              a test may choose (only those listed in NSBonjourServices: macOS and iOS refuse others with
//              NSNetServices error -72008), when the Mac's own battery deserves a warning (never on mains power or
//              without a battery), the keyboard shortcuts of the Remote menu (no clash with the Photo menu's) and
//              the fine-focus step the arrow keys send (the control panel's −/+ rule).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote)
// Created: 2026-12-25
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 regression fixes): RemoteLayoutLog (a layout flip on a squeezed screen is an error)
//

import Foundation

/// How the Mac app is used: as the remote of an iPhone camera, or for reviewing and editing photos.
enum MacAppMode: String, CaseIterable {
    case remote
    case review

    /// The stored choice ("macAppMode"); nil before the first choice, so the start screen asks.
    static let defaultsKey = "macAppMode"

    /// Test switch (-diagMacMode remote|review|ask): opens that way for one launch, never saved.
    static func launchOverride(_ value: String?) -> (mode: MacAppMode?, ask: Bool)? {
        guard let value = value?.lowercased() else { return nil }
        if value == "ask" { return (nil, true) }
        return MacAppMode(rawValue: value).map { ($0, false) }
    }

    /// The mode to open in: a test's override, else the stored choice; nil means "ask" (the start screen).
    static func resolve(stored: String?, override: String?) -> MacAppMode? {
        if let o = launchOverride(override) { return o.ask ? nil : o.mode }
        return stored.flatMap(MacAppMode.init(rawValue:))
    }

    /// One log line naming the mode and how it was chosen.
    func logText(how: String) -> String { "Mac mode: \(rawValue) (\(how))" }
}

/// The Mac's model name from its identifier (sysctl hw.model). Apple's own family names, without the chip; an
/// identifier not in the list is named by its family prefix, and the identifier always goes in the log.
enum MacModelName {
    static let known: [String: String] = [
        "MacBookAir10,1": "MacBook Air", "Mac14,2": "MacBook Air", "Mac14,15": "MacBook Air 15-inch",
        "Mac15,12": "MacBook Air", "Mac15,13": "MacBook Air 15-inch", "Mac16,12": "MacBook Air",
        "Mac16,13": "MacBook Air 15-inch",
        "MacBookPro17,1": "MacBook Pro 13-inch", "Mac14,7": "MacBook Pro 13-inch",
        "MacBookPro18,3": "MacBook Pro 14-inch", "MacBookPro18,4": "MacBook Pro 14-inch",
        "MacBookPro18,1": "MacBook Pro 16-inch", "MacBookPro18,2": "MacBook Pro 16-inch",
        "Mac14,5": "MacBook Pro 14-inch", "Mac14,9": "MacBook Pro 14-inch",
        "Mac14,6": "MacBook Pro 16-inch", "Mac14,10": "MacBook Pro 16-inch",
        "Mac15,3": "MacBook Pro 14-inch", "Mac15,6": "MacBook Pro 14-inch", "Mac15,8": "MacBook Pro 14-inch",
        "Mac15,10": "MacBook Pro 14-inch", "Mac15,7": "MacBook Pro 16-inch", "Mac15,9": "MacBook Pro 16-inch",
        "Mac15,11": "MacBook Pro 16-inch",
        "Mac16,1": "MacBook Pro 14-inch", "Mac16,6": "MacBook Pro 14-inch", "Mac16,8": "MacBook Pro 14-inch",
        "Mac16,5": "MacBook Pro 16-inch", "Mac16,7": "MacBook Pro 16-inch",
        "Macmini9,1": "Mac mini", "Mac14,3": "Mac mini", "Mac14,12": "Mac mini", "Mac16,10": "Mac mini",
        "Mac16,11": "Mac mini",
        "iMac21,1": "iMac", "iMac21,2": "iMac", "Mac15,4": "iMac", "Mac15,5": "iMac", "Mac16,2": "iMac",
        "Mac16,3": "iMac",
        "Mac13,1": "Mac Studio", "Mac13,2": "Mac Studio", "Mac14,13": "Mac Studio", "Mac14,14": "Mac Studio",
        "Mac16,9": "Mac Studio", "Mac15,14": "Mac Studio",
        "Mac14,8": "Mac Pro",
    ]

    /// "MacBook Pro 16-inch" for "Mac16,5"; "MacBook Air" for an unknown "MacBookAir99,1"; "Mac" when nothing fits.
    static func name(for identifier: String) -> String {
        let id = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        if let name = known[id] { return name }
        for (prefix, family) in [("MacBookAir", "MacBook Air"), ("MacBookPro", "MacBook Pro"), ("Macmini", "Mac mini"),
                                 ("iMac", "iMac"), ("MacPro", "Mac Pro")] where id.hasPrefix(prefix) {
            return family
        }
        return "Mac"
    }

    /// The model identifier from sysctl ("Mac16,5"); empty if unreadable.
    static func identifier() -> String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else { return "" }
        return String(decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

/// Link names (the Bonjour service type): a test may choose one only when the app's Info.plist lists it, for
/// MultipeerConnectivity (both "_<name>._tcp" and "_<name>._udp"). Anything else falls back to the default, with a
/// reason for the log; macOS and iOS would otherwise refuse to look or to advertise at all (error -72008).
enum LinkNameRule {
    static let defaultName = "digiscope"

    /// (name to use, reason when the wish was refused).
    static func choose(wish: String?, listed: [String]) -> (name: String, refused: String?) {
        guard let wish, !wish.isEmpty else { return (defaultName, nil) }
        guard (1...15).contains(wish.count),
              wish.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }) else {
            return (defaultName, "link name \"\(wish)\" is not 1–15 lowercase letters, digits or hyphens")
        }
        guard listed.contains("_\(wish)._tcp"), listed.contains("_\(wish)._udp") else {
            return (defaultName, "link name \"\(wish)\" is not listed in NSBonjourServices (_\(wish)._tcp and _\(wish)._udp)")
        }
        return (wish, nil)
    }
}

/// The Mac's own battery on the remote: a warning only when it runs on its battery and is low. A Mac on mains power,
/// or without a battery (Mac mini, iMac, Mac Studio), never shows one.
enum MacPowerRule {
    struct Reading: Equatable {
        /// nil: no battery (or none readable).
        var percent: Int?
        var onBattery: Bool
    }

    /// The battery level (0...1) to hand to the shared battery warning, and whether it counts as charging. On mains
    /// power the level is reported as charging, so no warning shows; without a battery, nil (no warning).
    static func warningInput(_ r: Reading) -> (level: Float, charging: Bool)? {
        guard let percent = r.percent else { return nil }
        return (Float(max(0, min(100, percent))) / 100, !r.onBattery)
    }

    static func logText(_ r: Reading) -> String {
        guard let percent = r.percent else { return "Mac power: no battery (mains power), no battery warning" }
        return "Mac power: battery \(percent)%, \(r.onBattery ? "on battery" : "on mains power")"
    }
}

/// The Remote menu's keys on the Mac. Unmodified keys clash with nothing: the Photo (review) menu is not shown while
/// the Mac is the remote, and the Mode items use ⌘1/⌘2.
enum MacRemoteKeys {
    struct Key: Equatable {
        let action: String
        let key: String
        let modifiers: [String]
    }

    static let all: [Key] = [
        Key(action: "Take Photo", key: "space", modifiers: []),
        Key(action: "Loupe", key: "l", modifiers: []),
        Key(action: "Focus Closer", key: "leftArrow", modifiers: []),
        Key(action: "Focus Farther", key: "rightArrow", modifiers: []),
        Key(action: "Full-Screen Picture", key: "f", modifiers: ["command", "shift"]),
        Key(action: "Close Sheet", key: "escape", modifiers: []),
        Key(action: "Remote", key: "1", modifiers: ["command"]),
        Key(action: "Review", key: "2", modifiers: ["command"]),
    ]

    /// Keys used twice (should be none).
    static var clashes: [String] {
        var seen: [String: String] = [:], out: [String] = []
        for k in all {
            let id = (k.modifiers.sorted() + [k.key]).joined(separator: "+")
            if let other = seen[id] { out.append("\(id): \(other) and \(k.action)") } else { seen[id] = k.action }
        }
        return out
    }
}

/// The remote's layout line (RemoteScreen): which layout, at what screen size. A flip on a squeezed screen (either side
/// under `squeezed` points) is an error: build 10 regression (iPad Air upright, 2026-12-27), a keyboard squeezed the
/// screen to 954x25 pt, the layout flipped to wide and back, and the rebuilt control panel lost its open More… card.
enum RemoteLayoutLog {
    static let squeezed = 200.0

    static func flip(wide: Bool, width: Double, height: Double) -> (text: String, ok: Bool) {
        let ok = width >= squeezed && height >= squeezed
        let text = "remote layout: \(wide ? "wide (picture left, controls right)" : "upright (picture above controls)"), screen \(Int(width))x\(Int(height)) pt"
        return ok ? (text, true) : (text + " – ERROR: chosen on a squeezed screen (a keyboard or a resize?); the control panel is rebuilt and loses an open More… card [REMOTE_LAYOUT_SQUEEZED]", false)
    }
}

/// The fine-focus step of the arrow keys: one whole lens position (1/255) from where the lens is, asking a
/// quarter-position below the target so the lens's round-up lands on it (the control panel's −/+ rule,
/// ControlPanel.nudgeLens).
enum FocusNudge {
    static let positions: Float = 255

    /// (position now, target position, value to ask).
    static func step(lens: Float, steps: Int) -> (current: Int, target: Int, asked: Float) {
        let current = Int((lens * positions).rounded())
        let target = max(0, min(Int(positions), current + steps))
        return (current, target, max(0, (Float(target) - 0.25) / positions))
    }
}
