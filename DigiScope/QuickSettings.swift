//
// File: DigiScope/QuickSettings.swift
// Description: Which saved configurations the Settings button offers for a quick choice (operator 2026-12-19: "the top
//              5 settings available via a quick slide out … pinning is fine and it should be possible for all 5 and if
//              nothing is pinned then recents - if only 1 or 2 are pinned then the next 3 the most recent and so on").
//              The list: pinned ones first (in the order pinned), then the most recently loaded, then the rest in the
//              library's order, five at most, names that no longer exist left out. Up to five can be pinned. Pure, so
//              it is checked on a Mac (Tools/QuickSettings/QuickSettingsCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
//

import Foundation

enum QuickSettings {
    /// How many the quick choice shows, and how many can be pinned.
    static let count = 5
    /// How many recently loaded names are kept.
    static let recentKept = 10

    enum Source: String { case pinned, recent, other }

    /// The quick choice, with why each one is there.
    static func list(pinned: [String], recent: [String], all: [String]) -> [(name: String, source: Source)] {
        let existing = Set(all)
        var out: [(name: String, source: Source)] = []
        var taken = Set<String>()
        func add(_ name: String, _ source: Source) {
            guard out.count < count, existing.contains(name), !taken.contains(name) else { return }
            out.append((name, source))
            taken.insert(name)
        }
        pinned.forEach { add($0, .pinned) }
        recent.forEach { add($0, .recent) }
        all.forEach { add($0, .other) }
        return out
    }

    /// The recent list after loading `name`: moved to the front, at most `recentKept`.
    static func recent(after name: String, in recent: [String]) -> [String] {
        Array(([name] + recent.filter { $0 != name }).prefix(recentKept))
    }

    /// The pinned list after pinning or unpinning; nil when pinning would make more than `count`.
    static func pinned(_ name: String, pin: Bool, in pinned: [String]) -> [String]? {
        if !pin { return pinned.filter { $0 != name } }
        if pinned.contains(name) { return pinned }
        guard pinned.count < count else { return nil }
        return pinned + [name]
    }

    /// A list after renaming one of its names.
    static func renamed(_ list: [String], from old: String, to new: String) -> [String] {
        list.map { $0 == old ? new : $0 }
    }
}
