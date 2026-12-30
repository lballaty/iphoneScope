//
// File: DigiScope/MountRules.swift
// Description: Mounting in the presets (release plan J4, Design/Mount-In-Presets.md): each configuration records how the
//              phone is mounted (Scope, Tripod, Handheld, Adapter). The pure rules, shared by the camera phone and the
//              remotes and checked on a Mac by Tools/MountPresets/MountPresetsCheck: the values and their mode, the mount
//              of a ready-made configuration, a configuration's mount when none is stored (migration), the current mount
//              (stored, but always one that fits the current Scope / No scope mode), the shutter hold's list with the
//              current mount's presets first, the one-time migration with counts, and the always-on log lines. Same
//              rules and names as Android (Mount.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J4)
// Created: 2026-12-30
//

import Foundation

/// How the phone is mounted. Stored, sent and logged by its raw value (the same on Android).
enum Mount: String, CaseIterable, Codable {
    /// On a spotting scope or telescope, in its eyepiece adapter or held to the eyepiece.
    case scope
    /// The phone on its own tripod (no scope).
    case tripod
    /// The phone in the hand (no scope).
    case handheld
    /// In an adapter on other optics: binoculars, a microscope.
    case adapter

    /// The settings key of the current mount (inside the saved lists, SetupLibrary.currentMount).
    static let key = "mount"

    /// The Scope / No scope mode a mount belongs to: the scope and adapter mounts look through optics.
    var mode: ScopeMode { self == .scope || self == .adapter ? .scope : .noScope }

    /// A stored value; nil when absent or unknown (a newer phone's).
    static func from(_ raw: String?) -> Mount? { raw.flatMap(Mount.init(rawValue:)) }

    /// The mount a mode stands for when nothing better is known (migration, a switch to a mode the mount does not fit).
    static func defaultFor(_ mode: ScopeMode) -> Mount { mode == .scope ? .scope : .handheld }

    /// The order of the editor's choices: the Scope mode's first.
    static let editorOrder: [Mount] = [.scope, .adapter, .tripod, .handheld]
}

enum MountRules {
    /// The ready-made configurations' mounts (ReadyMadeConfigurations.swift ids). Every Scope scene is on the scope; the
    /// long No scope exposures (night stack, meteors, aurora) need a tripod; the other No scope scenes are handheld.
    static let readyMadeMounts: [String: Mount] = [
        "action": .scope, "moon": .scope, "planets": .scope, "stars": .scope, "nightScene": .scope, "meteors": .scope,
        "aurora": .scope, "birds": .scope, "landscape": .scope,
        "nsNight": .tripod, "nsMeteors": .tripod, "nsAurora": .tripod,
        "nsAction": .handheld, "nsLandscape": .handheld, "nsPortrait": .handheld, "nsMacro": .handheld, "nsBacklit": .handheld,
    ]

    /// A configuration's mount: the stored one when it fits the configuration's mode, else a ready-made one's own, else the
    /// mode's default (Scope → Scope, No scope → Handheld). Every configuration saved before J4 reads this way.
    static func effective(stored: String?, mode: String?, readyMade: String?) -> Mount {
        let m = ScopeMode.from(mode)
        if let s = Mount.from(stored), s.mode == m { return s }
        if let id = readyMade, let r = readyMadeMounts[id], r.mode == m { return r }
        return Mount.defaultFor(m)
    }

    /// The current mount: the stored one while it fits the current mode, else the mode's default. The stored value is not
    /// changed by a switch, so returning to the mode brings its mount back.
    static func current(stored: String?, mode: ScopeMode) -> Mount {
        if let s = Mount.from(stored), s.mode == mode { return s }
        return Mount.defaultFor(mode)
    }

    /// Names in the given order with the current mount's first; the order within each part is kept.
    static func mountFirst(_ names: [String], mounts: [String: Mount], current: Mount) -> [String] {
        names.filter { mounts[$0] == current } + names.filter { mounts[$0] != current }
    }

    /// The shutter hold's list: QuickSettings.presets (pinned, ready-made, recent) for the current mount's configurations,
    /// then the same for the others, ten at most in all.
    static func presets(pinned: [String], recent: [String], all: [String], readyMade: [String: String],
                        mounts: [String: Mount], current: Mount) -> [(name: String, source: QuickSettings.PresetSource)] {
        let mine = all.filter { mounts[$0] == current }
        let others = all.filter { mounts[$0] != current }
        let first = QuickSettings.presets(pinned: pinned, recent: recent, all: mine, readyMade: readyMade)
        let rest = QuickSettings.presets(pinned: pinned, recent: recent, all: others, readyMade: readyMade)
        return Array((first + rest).prefix(QuickSettings.presetMax))
    }
}

/// The one-time migration (SetupLibrary.mounts): every configuration without a mount gets its effective one written.
enum MountMigration {
    static let version = 1

    struct Counts: Equatable {
        var fromMode = 0
        var fromReadyMade = 0
        var kept = 0
        var byMount: [Mount: Int] = [:]
    }

    struct Entry: Equatable {
        var mount: String?
        var mode: String?
        var readyMade: String?
    }

    static func migrated(_ entries: [Entry]) -> (mounts: [String], counts: Counts) {
        var c = Counts()
        let out = entries.map { e -> String in
            let m = MountRules.effective(stored: e.mount, mode: e.mode, readyMade: e.readyMade)
            if Mount.from(e.mount) == m { c.kept += 1 }
            else if let id = e.readyMade, MountRules.readyMadeMounts[id] == m { c.fromReadyMade += 1 }
            else { c.fromMode += 1 }
            c.byMount[m, default: 0] += 1
            return m.rawValue
        }
        return (out, c)
    }
}

/// Always-on log lines (Android writes the same words and codes).
enum MountLog {
    static func migration(_ c: MountMigration.Counts) -> String {
        let by = Mount.editorOrder.map { "\($0.rawValue)=\(c.byMount[$0] ?? 0)" }.joined(separator: " ")
        return "mount: migration [MOUNT_MIGRATION] v\(MountMigration.version) – configurations: \(c.fromMode) from their mode, \(c.fromReadyMade) ready-made, \(c.kept) kept; \(by)"
    }
    /// `name`: the configuration as the log shows it (typed text redacted by the caller).
    static func loaded(_ name: String, mount: Mount, was: Mount, mode: ScopeMode) -> String {
        "mount: [MOUNT_SET] \(was.rawValue) -> \(mount.rawValue) by=configuration \(name) mode=\(mode.rawValue)"
    }
    static func edited(_ name: String, mount: Mount, was: Mount) -> String {
        "mount: [MOUNT_EDIT] configuration \(name) \(was.rawValue) -> \(mount.rawValue)"
    }
    static func refused(_ name: String, mount: String, why: String) -> String {
        "mount: [MOUNT_EDIT] refused for configuration \(name) mount=\(mount): \(why)"
    }
    static func saved(_ name: String, mount: Mount) -> String {
        "mount: [MOUNT_SAVED] configuration \(name) recorded \(mount.rawValue)"
    }
    static func launch(stored: String?, current: Mount, mode: ScopeMode) -> String {
        "mount: at launch [MOUNT_LAUNCH] current=\(current.rawValue) (stored: \(stored ?? "none")) mode=\(mode.rawValue)"
    }
    static func list(current: Mount, first: Int, of total: Int) -> String {
        "mount: preset list [MOUNT_LIST] current=\(current.rawValue): \(first) of \(total) rows are this mount's, shown first"
    }
}
