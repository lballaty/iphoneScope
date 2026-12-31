//
// File: DigiScope/Setups.swift
// Description: Saved framings and configurations (design: Design/Framings-and-Configurations.md).
//              A configuration is a named snapshot of everything the camera phone saves (camera,
//              capture, Repeat, picture, view) except screen off. A framing is a name, values for
//              5 fields whose labels the user names, and the name of one configuration. Both lists
//              are held and saved on the camera phone and shown and edited from either phone
//              through RemoteCommand.setups / RemoteState.setups. Loading a configuration uses the
//              same path as the start-up restore and then reads the camera back to check it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-setups)
// Created: 2026-12-10
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): user text in log lines marked for redaction
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): Lucky target compared when a configuration is checked
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-fieldlink): "Save photos on" reminder after loading
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): "Record location and direction" setting and its status
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, scope aim): calibrateAim
//              and clearAimCalibration commands, aimCalibrated and aimStatus in SetupsState
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): ready-made
//              ids (NamedConfiguration.readyMade, one-time migration, sent to the remote); renaming one makes it the
//              user's own; new names may not repeat a ready-made one's shown name; messages show the localized name
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes):
//              configurations carry the theme ("Appearance"); "Pinned" / "Unpinned" messages
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): locationMode in the state and setLocationMode
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): Scope / No scope (E23): configurations and framings carry their mode (one-time
//               migration to scope), the quick choice and the shutter hold list the current mode's, All settings… both
//               under headings; loading one of the other mode or choosing a framing switches mode and says so
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): Scope focus at infinity by default: NamedConfiguration.focusChosen (a save in
//               Scope away from infinity), the one-time focus migration, a Scope configuration loads at infinity unless
//               its focus was chosen (ScopeFocusRule.swift)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): calibrateScopeLevel(from:) for the ⋯ menu; the quick level calibration (no bearing,
//               elevation 0) says "Scope level calibrated: eyepiece at …° to the scope" or "Hold still and try again",
//               and logs succeeded (offset) or failed (spread) with its source
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J4): each configuration's mount, the current mount (set on load), its migration, the hold list ordered
//               by it, setConfigurationMount (MountRules.swift, Design/Mount-In-Presets.md)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): a configuration's metering and bracket count as changes
//               feat/aspectratio): "aspect ratio" in a configuration's differences
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import Foundation

/// Everything the camera phone saves today, except the camera-phone screen off (a power state,
/// operator-confirmed 2026-12-10) and per-phone screen options (grid, warnings, timer, loupe).
struct CameraConfiguration: Codable, Equatable {
    var camera: SavedCameraSettings
    var picture: PictureSettings
    var repeatSettings: RepeatSettings
    var stabilizeVideo: Bool
    var viewEnhanced: Bool
    var nightMode: Bool
    /// Shutter timer (seconds, 0 = off, CameraModel.steadyDelay = Steady) of the phone that saved it;
    /// loading sets the timer of the phone that pressed Load (the timer is per phone; lead decision
    /// 2026-12-11 21:58). nil = older configuration: loading leaves the timer alone.
    var timer: Int? = nil
    /// "Appearance": the theme in use (Night off) when it was saved (Design/Themes.md). Loading it switches to that
    /// theme if it still exists; its night mode decides Night as before. nil = older configuration: the theme stays.
    var appearance: ThemeDefinition? = nil

    static func timerLabel(_ t: Int) -> String {
        t == CameraModel.steadyDelay ? "Steady" : t == 0 ? "off" : "\(t) s"
    }

    /// One line for the list and the log.
    var summary: String {
        var parts = [camera.summary]
        parts.append(picture.isNeutral ? "picture neutral" : "picture adjusted")
        parts.append(repeatSettings.enabled ? "Repeat every \(repeatSettings.interval) s" : "Repeat off")
        if camera.captureMode == .video { parts.append("stabilize \(stabilizeVideo ? "on" : "off")") }
        parts.append(viewEnhanced ? "view Enhanced" : "view Original")
        if nightMode { parts.append("night mode") }
        if let timer { parts.append("timer \(Self.timerLabel(timer))") }
        return parts.joined(separator: ", ")
    }

    /// The settings that differ from `other`, with the camera's own small deviations allowed
    /// (the lens, shutter and colour come back a little off what was asked). Empty = same.
    func differences(from other: CameraConfiguration) -> [String] {
        var out: [String] = []
        let a = camera, b = other.camera
        func near<T: BinaryFloatingPoint>(_ x: T?, _ y: T?, _ tolerance: T) -> Bool {
            switch (x, y) {
            case (nil, nil): return true
            case let (p?, q?): return abs(p - q) <= tolerance
            default: return false
            }
        }
        // A ready-made No scope scene names a lens, not a zoom (E23): its zoom differs per phone, so it is not compared.
        if a.lensChoice == nil && b.lensChoice == nil && !near(a.zoom, b.zoom, 0.02) { out.append("zoom") }
        if !near(a.lockedLensPosition, b.lockedLensPosition, 0.02) { out.append("focus") }
        if !near(a.manualDuration, b.manualDuration, (b.manualDuration ?? 0) * 0.03)
            || !near(a.manualISO, b.manualISO, 2) { out.append("exposure") }
        if (a.exposureLocked == true) != (b.exposureLocked == true) { out.append("exposure lock") }
        if !near(a.exposureBias, b.exposureBias, 0.05) { out.append("EV") }
        if a.whiteBalance != b.whiteBalance
            || (a.whiteBalance != .auto && !(near(a.temperature, b.temperature, 100) && near(a.tint, b.tint, 3))) {
            out.append("white balance")
        }
        if a.raw != b.raw { out.append("RAW") }
        if a.captureMode != b.captureMode { out.append("mode") }
        if (a.luckyTarget ?? .moon) != (b.luckyTarget ?? .moon) { out.append("Lucky target") }
        if (a.stackFrames ?? 12) != (b.stackFrames ?? 12) { out.append("stack frames") }
        if a.motionTrigger != b.motionTrigger { out.append("trigger") }
        if (a.armed == true) != (b.armed == true) { out.append("armed") }
        if (a.tapAction ?? .focusAndExposure) != (b.tapAction ?? .focusAndExposure) { out.append("tap") }
        if a.burst != b.burst { out.append("burst") }
        if (a.fastShutter == true) != (b.fastShutter == true) { out.append("fast shutter") }
        if !near(a.shutterLimit, b.shutterLimit, 0.000_01) { out.append("shutter limit") }
        if (a.preCaptureSeconds ?? 0) != (b.preCaptureSeconds ?? 0) { out.append("pre-capture") }
        if (a.highSpeedBurst == true) != (b.highSpeedBurst == true) { out.append("high-speed burst") }
        // As stored: nil is the mode's default (Auto in Scope), so a stored "4:3" differs from it (Design/Phone-Hold.md).
        if a.aspectRatio != b.aspectRatio { out.append("aspect ratio") }
        if MeteringMode.from(a.metering) != MeteringMode.from(b.metering) { out.append("metering") }
        if a.bracket != b.bracket { out.append("bracket") }
        if picture != other.picture { out.append("picture adjustments") }
        if repeatSettings != other.repeatSettings { out.append("Repeat") }
        if stabilizeVideo != other.stabilizeVideo { out.append("stabilize video") }
        if viewEnhanced != other.viewEnhanced { out.append("Enhanced/Original") }
        if nightMode != other.nightMode { out.append("night mode") }
        return out
    }
}

struct NamedConfiguration: Codable, Equatable {
    var name: String
    var configuration: CameraConfiguration
    /// A ready-made configuration's stable id (ReadyMadeConfigurations.swift): its name is shown in the viewing phone's
    /// language. nil: the user's own name, shown as typed (also once a ready-made one is renamed). Optional, so lists
    /// saved before 2026-12-25 still read (they get ids once, SetupLibrary.migrateReadyMadeIds).
    var readyMade: String? = nil
    /// The mode it was saved in, "scope" or "noScope" (E23, ScopeMode.swift). nil only before the one-time migration
    /// (SetupLibrary.migrateScopeModes), and read as scope.
    var mode: String? = nil
    /// Scope only: the user saved this configuration's focus on purpose (a Save or Update in Scope while the focus was not
    /// at infinity, or the user's own locked focus kept by the one-time migration). nil: loading it in Scope puts the focus
    /// at infinity (ScopeFocusRule.swift). Never on the last settings.
    var focusChosen: Bool? = nil
    /// How the phone is mounted for it (J4, MountRules.swift): "scope", "tripod", "handheld" or "adapter". nil only before
    /// the one-time migration (SetupLibrary.migrateMounts); read with MountRules.effective (its mode's default).
    var mount: String? = nil
}

/// A physical setup: name, the 5 field values, and the configuration it loads (by name).
struct Framing: Codable, Equatable, Identifiable {
    var name: String
    var fields: [String] = Array(repeating: "", count: SetupLibrary.fieldCount)
    /// Name of the linked configuration; nil = none. Kept when that configuration is deleted,
    /// so the framing can show it as missing.
    var configuration: String?
    /// The mode it was saved in (E23 Q1: a framing remembers its mode, and choosing it switches to it); nil only before
    /// the migration or from an older remote's new framing (then the camera phone's current mode).
    var mode: String? = nil
    var id: String { name }
}

/// Both lists, the field labels and the current selection (camera phone, saved).
struct SetupLibrary: Codable, Equatable {
    static let fieldCount = 5
    /// Operator, 2026-12-10: "ok since they are configurable/changeable".
    static let defaultLabels = ["Scope", "Eyepiece", "Magnification", "Adapter", "Notes"]
    static let key = "setupLibrary"
    static let nameLimit = 40

    var configurations: [NamedConfiguration] = []
    var framings: [Framing] = []
    var fieldLabels: [String] = SetupLibrary.defaultLabels
    var selectedFraming: String?
    var selectedConfiguration: String?
    /// The Settings button's quick choice (QuickSettings.swift): configurations pinned there, in pin order, and the
    /// most recently loaded first. Optional, so lists saved before 2026-12-19 still read.
    var pinnedConfigurations: [String]?
    var recentConfigurations: [String]?
    /// Ready-made ids migration done (ReadyMade.migrationVersion); nil in lists saved before 2026-12-25.
    var readyMadeIds: Int?
    /// Scope / No scope migration done (ScopeModeMigration.version); nil in lists saved before E23.
    var scopeModes: Int?
    /// Scope focus migration done (ScopeFocusMigration.version); nil in lists saved before 2026-12-30.
    var scopeFocus: Int?
    /// The current mount (J4, MountRules.current): set when a configuration loads; nil = the mode's default. A Scope / No
    /// scope switch leaves it as it is (a mount that does not fit the mode reads as the mode's default).
    var currentMount: String?
    /// Mount migration done (MountMigration.version); nil in lists saved before J4.
    var mounts: Int?

    /// A configuration's mount (its stored one, else from its ready-made id or its mode).
    func mount(of c: NamedConfiguration) -> Mount {
        MountRules.effective(stored: c.mount, mode: c.mode, readyMade: c.readyMade)
    }

    /// Once per saved library (J4): every configuration without a mount gets the one its ready-made id or its mode gives
    /// (Scope → Scope, No scope → Handheld). Returns the log line with the counts, or nil when already done.
    mutating func migrateMounts() -> String? {
        guard (mounts ?? 0) < MountMigration.version else { return nil }
        let out = MountMigration.migrated(configurations.map { .init(mount: $0.mount, mode: $0.mode, readyMade: $0.readyMade) })
        for i in configurations.indices { configurations[i].mount = out.mounts[i] }
        mounts = MountMigration.version
        return MountLog.migration(out.counts)
    }

    /// Once per saved library (2026-12-30): Scope focus that only came from defaults becomes infinity; the user's own
    /// locked focus stays and is marked chosen (ScopeFocusMigration). Ready-made Scope ones also get tap = exposure only.
    /// `last`: the last settings (not a profile), moved to infinity in Scope. Returns the log line, or nil when done.
    mutating func migrateScopeFocus(last: inout SavedCameraSettings?, lastMode: ScopeMode) -> String? {
        guard (scopeFocus ?? 0) < ScopeFocusMigration.version else { return nil }
        let entries = configurations.map {
            ScopeFocusMigration.Entry(mode: $0.mode, readyMade: $0.readyMade, lockedLens: $0.configuration.camera.lockedLensPosition,
                                      focusChosen: $0.focusChosen)
        }
        let out = ScopeFocusMigration.migrated(entries, lastSettingsLens: last.map(\.lockedLensPosition), lastSettingsMode: lastMode)
        for i in configurations.indices {
            switch out.outcomes[i] {
            case .infinity:
                configurations[i].configuration.camera.lockedLensPosition = 1
                configurations[i].focusChosen = nil
                if configurations[i].readyMade != nil { configurations[i].configuration.camera.tapAction = .exposureOnly }
            case .kept: configurations[i].focusChosen = true
            case .unchanged: break
            }
        }
        if out.counts.lastSettingsWas != nil { last?.lockedLensPosition = 1 }
        scopeFocus = ScopeFocusMigration.version
        return ScopeFocusLog.migration(out.counts)
    }

    /// Once per saved library (E23): every configuration and framing without a mode is marked scope, today's behaviour.
    /// Nothing else changes. Returns the log line with the counts, or nil when already done.
    mutating func migrateScopeModes() -> String? {
        guard (scopeModes ?? 0) < ScopeModeMigration.version else { return nil }
        let out = ScopeModeMigration.migrated(configurationModes: configurations.map(\.mode), framingModes: framings.map(\.mode))
        for i in configurations.indices { configurations[i].mode = out.configurations[i] }
        for i in framings.indices { framings[i].mode = out.framings[i] }
        scopeModes = ScopeModeMigration.version
        return ScopeModeLog.migration(out.counts)
    }

    /// The quick choice for a mode: only that mode's configurations (pins and recent of the other mode left out).
    func quickList(in mode: ScopeMode) -> [(name: String, source: QuickSettings.Source)] {
        QuickSettings.list(pinned: pinnedConfigurations ?? [], recent: recentConfigurations ?? [],
                           all: ScopeModePresets.names(in: mode, names: configurations.map(\.name), modes: configurations.map(\.mode)))
    }

    /// Once per saved library: entries whose stored name is exactly a ready-made name get its id, so they are shown in
    /// the phone's language. Names, settings, framings, selection, pins and the recent list are not touched. Returns
    /// the log line, or nil when already done.
    mutating func migrateReadyMadeIds() -> String? {
        guard (readyMadeIds ?? 0) < ReadyMade.migrationVersion else { return nil }
        let ids = ReadyMade.migratedIds(names: configurations.map(\.name), ids: configurations.map(\.readyMade))
        var tagged: [String] = []
        for i in configurations.indices where configurations[i].readyMade != ids[i] {
            configurations[i].readyMade = ids[i]
            tagged.append(ids[i] ?? "")
        }
        readyMadeIds = ReadyMade.migrationVersion
        let own = configurations.filter { $0.readyMade == nil }.count
        return "setups: migration: ready-made ids v\(ReadyMade.migrationVersion) – \(tagged.isEmpty ? "none tagged" : "tagged [\(tagged.joined(separator: ", "))]"); \(own) of \(configurations.count) configurations stay the user's own names; nothing else changed"
    }

    /// The quick choice as the Settings button shows it.
    var quickList: [(name: String, source: QuickSettings.Source)] {
        QuickSettings.list(pinned: pinnedConfigurations ?? [], recent: recentConfigurations ?? [], all: configurations.map(\.name))
    }

    static func load() -> SetupLibrary {
        guard let data = UserDefaults.standard.data(forKey: key) else { return SetupLibrary() }
        do {
            return try JSONDecoder().decode(SetupLibrary.self, from: data)
        } catch {
            // Never silently start empty over the user's lists: keep the unreadable copy.
            UserDefaults.standard.set(data, forKey: key + ".unreadable")
            CaptureDiagnostics.mark("setups: saved lists could not be read (\(data.count) bytes, kept as \(key).unreadable): \(error)")
            return SetupLibrary()
        }
    }

    func save() {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(self), forKey: Self.key)
        } catch {
            CaptureDiagnostics.mark("setups: lists could not be saved: \(error)")
        }
    }

    func configuration(named name: String?) -> NamedConfiguration? {
        guard let name else { return nil }
        return configurations.first { $0.name == name }
    }

    func framing(named name: String?) -> Framing? {
        guard let name else { return nil }
        return framings.first { $0.name == name }
    }

    /// Trimmed and shortened; empty = not a usable name.
    static func clean(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(nameLimit))
    }

    static func sameName(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    static func sortedByName<T>(_ items: [T], _ name: (T) -> String) -> [T] {
        items.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }

    /// Five labels, blanks back to their defaults.
    static func cleanLabels(_ labels: [String]) -> [String] {
        (0..<fieldCount).map { i in
            let l = i < labels.count ? clean(labels[i]) : ""
            return l.isEmpty ? defaultLabels[i] : l
        }
    }
}

/// What the remote phone sees and edits (configuration contents stay on the camera phone).
struct SetupsState: Codable, Equatable {
    struct ConfigurationInfo: Codable, Equatable, Identifiable {
        var name: String
        var summary: String
        /// The ready-made id (NamedConfiguration.readyMade): each phone shows the name in its own language. Nil from
        /// an older camera phone, or for the user's own names.
        var readyMade: String? = nil
        /// The configuration's mode ("scope" / "noScope", E23); nil from an older camera phone (read as scope).
        var mode: String? = nil
        /// The configuration's mount (J4, Mount raw value); nil from an older camera phone.
        var mount: String? = nil
        var id: String { name }
    }
    var configurations: [ConfigurationInfo]
    var framings: [Framing]
    var fieldLabels: [String]
    var selectedFraming: String?
    var selectedConfiguration: String?
    /// A setting was changed after the selected configuration was loaded or saved.
    var configurationChanged: Bool
    /// Which settings differ from the selected configuration.
    var changedItems: [String]
    var notice: String?
    /// "Record setup in photos" on the camera phone; nil from a camera phone that doesn't have it.
    var recordInPhotos: Bool? = nil
    /// "Record location and direction" on the camera phone (CaptureGeo); nil from a camera phone without it.
    var recordLocation: Bool? = nil
    /// What that setting can record now (permission, waiting for a fix), shown under it on both phones.
    var locationStatus: String? = nil
    /// How the camera phone keeps its position (LocationMode raw value; battery package 2026-12-27); nil from a camera
    /// phone without the choice.
    var locationMode: String? = nil
    /// The scope's aim is calibrated on the camera phone (nil from a camera phone without the calibration).
    var aimCalibrated: Bool? = nil
    /// The calibration's status line, in the camera phone's language.
    var aimStatus: String? = nil
    /// The selected configuration's timer (nil: none saved). Each phone compares it with its own
    /// timer for the "changed" list, since the camera phone can't see the remote's timer.
    var configurationTimer: Int? = nil
    /// Set when a configuration with a timer was loaded from the remote: the remote sets its own
    /// timer once per id. Nil from an older camera phone.
    var timerLoad: TimerLoad? = nil

    struct TimerLoad: Codable, Equatable {
        var id: String
        var seconds: Int
    }
    /// The Settings button's quick choice (five at most, QuickSettings.swift) and which of them are pinned. Nil from a
    /// camera phone before 2026-12-19: the remote then opens the Settings screen directly and offers no pins.
    var quick: [String]? = nil
    var pinned: [String]? = nil
    /// The most recently loaded configurations, newest first, for the shutter hold's presets (QuickSettings.presets).
    /// Nil from a camera phone before 2026-12-26: the remote's list then has the pinned and ready-made ones only.
    var recent: [String]? = nil
    /// The camera phone's mode, by which the quick choice and the shutter hold's list are filtered (E23). Nil from an
    /// older camera phone: no filtering.
    var scopeMode: String? = nil
    /// The camera phone's current mount (J4, MountRules.current); nil from an older camera phone: no mount order, no
    /// mount choice in the editor.
    var mount: String? = nil

    /// The shutter hold's list (QuickSettings.presets): pinned, ready-made, recent; computed on each phone from the
    /// camera phone's lists, so an older camera phone still gets one. Only the camera phone's current mode's
    /// configurations (E23; all of them from an older camera phone, which sends no mode).
    var presets: [(name: String, source: QuickSettings.PresetSource)] {
        var readyMade: [String: String] = [:]
        for c in configurations { if let id = c.readyMade { readyMade[c.name] = id } }
        // J4: the current mount's presets first (from a camera phone that sends its mount).
        if let current = Mount.from(mount) {
            var mounts: [String: Mount] = [:]
            for c in configurations { mounts[c.name] = MountRules.effective(stored: c.mount, mode: c.mode, readyMade: c.readyMade) }
            return MountRules.presets(pinned: pinned ?? [], recent: recent ?? [], all: namesInMode, readyMade: readyMade,
                                      mounts: mounts, current: current)
        }
        return QuickSettings.presets(pinned: pinned ?? [], recent: recent ?? [], all: namesInMode, readyMade: readyMade)
    }

    /// A configuration's mount by its stored name (nil from an older camera phone or when not found).
    func mount(of name: String) -> Mount? {
        guard mount != nil, let c = configurations.first(where: { $0.name == name }) else { return nil }
        return MountRules.effective(stored: c.mount, mode: c.mode, readyMade: c.readyMade)
    }

    /// The configurations of the camera phone's current mode (all of them from an older camera phone).
    var namesInMode: [String] {
        guard let raw = scopeMode else { return configurations.map(\.name) }
        return ScopeModePresets.names(in: ScopeMode.from(raw), names: configurations.map(\.name), modes: configurations.map(\.mode))
    }

    /// All settings…: both modes, the current one first, under their headings (one group from an older camera phone).
    var sections: [(mode: ScopeMode?, names: [String])] {
        guard let raw = scopeMode else { return [(nil, configurations.map(\.name))] }
        return ScopeModePresets.sections(current: ScopeMode.from(raw), names: configurations.map(\.name),
                                         modes: configurations.map(\.mode)).map { ($0.mode, $0.names) }
    }

    /// A configuration's mode by its stored name (scope when not marked or not found).
    func mode(of name: String) -> ScopeMode { ScopeMode.from(configurations.first { $0.name == name }?.mode) }

    /// The camera's changed list plus "timer" when this phone's timer differs from the configuration's.
    func changedItems(timer: Int?) -> [String] {
        guard let saved = configurationTimer, let timer, timer != saved, selectedConfiguration != nil else { return changedItems }
        return changedItems + ["timer"]
    }

    func isChanged(timer: Int?) -> Bool { !changedItems(timer: timer).isEmpty }

    func hasConfiguration(_ name: String?) -> Bool {
        guard let name else { return false }
        return configurations.contains { $0.name == name }
    }

    /// The ready-made id of a configuration by its stored name (nil: the user's own, or not found).
    func readyMade(of name: String?) -> String? {
        guard let name else { return nil }
        return configurations.first { $0.name == name }?.readyMade
    }

    var currentFraming: Framing? {
        guard let name = selectedFraming else { return nil }
        return framings.first { $0.name == name }
    }
}

/// Every action on the lists, from either phone.
enum SetupAction: Codable, Equatable {
    /// Current settings under a new name; never changes the selected configuration or any other.
    /// timer: the sending phone's timer (nil from an older phone: the configuration has none).
    case saveConfigurationAsNew(name: String, timer: Int? = nil)
    /// Current settings into an existing configuration (the phones ask first).
    case overwriteConfiguration(name: String, timer: Int? = nil)
    case loadConfiguration(name: String)
    case renameConfiguration(from: String, to: String)
    case deleteConfiguration(name: String)
    /// New framing (original nil) or an edit of one (original = its name before the edit).
    case saveFraming(original: String?, framing: Framing)
    case selectFraming(name: String)
    case deleteFraming(name: String)
    case setFieldLabels([String])
    /// "Record setup in photos" (Design/Setup-Metadata-In-Photos.md): on by default, saved on the camera
    /// phone on its own, not in configurations. Sent only to a camera phone whose SetupsState has
    /// recordInPhotos (an older one can't read it).
    case setRecordInPhotos(Bool)
    /// "Record location and direction" (CaptureGeo): off by default, independent of setRecordInPhotos, saved
    /// on the camera phone on its own. Turning it on asks for location permission on the camera phone (once).
    /// Sent only to a camera phone whose SetupsState has recordLocation.
    case setRecordLocation(Bool)
    /// How the position is kept: LocationMode raw value ("move", "once", "precise"). Sent only to a camera phone whose
    /// SetupsState has locationMode.
    case setLocationMode(String)
    /// Scope-aim calibration (port of Android's, 2026-12-25): the scope held on a landmark at `bearingDeg` (true north,
    /// from a map) and `elevationDeg` above the horizon, or level with `bearingDeg` nil (tilt only); the last second of
    /// the camera phone's attitude is used. Sent only to a camera phone whose SetupsState has aimCalibrated.
    case calibrateAim(bearingDeg: Double?, elevationDeg: Double)
    /// Back to recording the phone camera's aim.
    case clearAimCalibration
    /// Pin a configuration to the Settings button's quick choice, or unpin it (five at most). Sent only to a camera
    /// phone whose SetupsState has `pinned`.
    case pinConfiguration(name: String, pinned: Bool)
    /// A configuration's mount (J4, Mount raw value), from the editor. Sent only to a camera phone whose SetupsState has
    /// `mount`. A mount of the other mode is refused (the mount and the mode go together).
    case setConfigurationMount(name: String, mount: String)
}

/// The configurations' list lines (shownSummary, ~15 localized texts each), made again only when the configurations or
/// the language change. Build 13 CPU reports (2026-12-31, iPhone 12, 57–78% over 2 min during the controls and shutter
/// sweeps): about 30% of the samples were CameraScreen.body → snapshot → setupsState → shownSummary, rebuilt for every
/// configuration on every screen update. Logged when the lines are made, with the count and time.
enum SetupsSummaryCache {
    static let shared = ListLineCache<CameraConfiguration>()

    static func summaries(_ now: [CameraConfiguration]) -> [String] {
        let lang = Locale.preferredLanguages.first ?? ""
        let got = shared.lines(for: now, language: lang) { $0.shownSummary }
        if let made = got.made {
            CaptureDiagnostics.mark(String(format: "setups: list lines made for %d configurations in %.1f ms (%@, make %d)",
                                           now.count, made.ms, lang, made.count))
        }
        return got.lines
    }
}

extension CameraModel {
    /// The settings as a configuration (main).
    func currentConfiguration() -> CameraConfiguration {
        CameraConfiguration(camera: currentSettings(), picture: picture, repeatSettings: repeatSettings,
                            stabilizeVideo: stabilizeVideo, viewEnhanced: viewEnhanced, nightMode: nightMode,
                            appearance: ThemeStore.chosenNow)
    }

    /// For RemoteState (main).
    var setupsState: SetupsState {
        let lib = setups
        var changed: [String] = []
        if let selected = lib.configuration(named: lib.selectedConfiguration), Date() >= configurationSettleUntil {
            changed = currentConfiguration().differences(from: selected.configuration)
        }
        // Lasting log (operator rule 2026-12-11 23:22): every change of the "changed" list, so a setting
        // missing from it (Tap was, until 2026-12-11) shows in the log next to the setting's own change.
        let changedKey = "\(lib.selectedConfiguration ?? "")|\(changed.joined(separator: ","))"
        if changedKey != lastLoggedChanged {
            lastLoggedChanged = changedKey
            if let name = lib.selectedConfiguration {
                CaptureDiagnostics.mark("setups: \(DiagnosticsText.userText(name)) \(changed.isEmpty ? "matches the settings in use" : "changed: \(changed.joined(separator: ", "))")")
            }
        }
        let summaries = SetupsSummaryCache.summaries(lib.configurations.map(\.configuration))
        return SetupsState(
            // The list line in the camera phone's language (sent as text, as before), made again only when the library
            // or the language changes (SetupsSummaryCache).
            configurations: lib.configurations.enumerated().map { i, c in
                .init(name: c.name, summary: summaries[i], readyMade: c.readyMade,
                      mode: ScopeMode.from(c.mode).rawValue, mount: lib.mount(of: c).rawValue)
            },
            framings: lib.framings, fieldLabels: lib.fieldLabels,
            selectedFraming: lib.selectedFraming, selectedConfiguration: lib.selectedConfiguration,
            configurationChanged: !changed.isEmpty, changedItems: changed, notice: setupsNotice,
            recordInPhotos: recordSetupInPhotos,
            recordLocation: recordLocation,
            locationStatus: locationStatus,
            locationMode: captureGeo.mode.rawValue,
            aimCalibrated: captureGeo.aimCalibration != nil,
            aimStatus: aimStatus,
            configurationTimer: lib.configuration(named: lib.selectedConfiguration)?.configuration.timer,
            timerLoad: setupsTimerLoad,
            quick: lib.quickList(in: scopeMode).map(\.name),
            pinned: (lib.pinnedConfigurations ?? []).filter { lib.configuration(named: $0) != nil },
            recent: (lib.recentConfigurations ?? []).filter { lib.configuration(named: $0) != nil },
            scopeMode: scopeMode.rawValue,
            mount: currentMount.rawValue)
    }

    /// The current mount (J4): the stored one while it fits the current mode, else the mode's default.
    var currentMount: Mount { MountRules.current(stored: setups.currentMount, mode: scopeMode) }

    /// The camera phone's own timer (CameraScreen keeps it in UserDefaults).
    static let cameraTimerKey = "timerSeconds"

    /// Main. Saves the sending phone's timer with the configuration (nil from an older phone).
    private func withTimer(_ config: CameraConfiguration, _ timer: Int?, from: String) -> CameraConfiguration {
        var c = config
        c.timer = timer
        CaptureDiagnostics.mark("setups: timer \(timer.map(CameraConfiguration.timerLabel) ?? "not sent (older phone), none saved") from the \(from)")
        return c
    }

    /// Main. Sets the timer of the phone that pressed Load: this phone's directly, the remote's
    /// through RemoteState (it applies each load id once and logs it).
    private func applyConfigurationTimer(_ timer: Int?, name: String, from: String) {
        guard let timer else {
            CaptureDiagnostics.mark("setups: configuration “\(name)” has no timer, the \(from)'s timer is left as it is")
            return
        }
        if from == "remote" {
            setupsTimerLoad = SetupsState.TimerLoad(id: UUID().uuidString, seconds: timer)
            CaptureDiagnostics.mark("setups: configuration “\(name)” timer \(CameraConfiguration.timerLabel(timer)) sent to the remote")
        } else {
            let was = UserDefaults.standard.object(forKey: Self.cameraTimerKey) as? Int
            UserDefaults.standard.set(timer, forKey: Self.cameraTimerKey)
            CaptureDiagnostics.mark("setups: configuration “\(name)” timer \(CameraConfiguration.timerLabel(timer)) set on the camera phone (was \(was.map(CameraConfiguration.timerLabel) ?? "default"))")
        }
    }

    func handleSetup(_ action: SetupAction) {
        let from = commandSource
        setupsNotice = nil
        switch action {
        case .saveConfigurationAsNew(let raw, let timer):
            let name = SetupLibrary.clean(raw)
            guard validNewName(name, existing: setups.takenConfigurationNames(except: nil), kind: "configuration") else { return }
            let config = withTimer(currentConfiguration(), timer, from: from)
            // Saved in the current mode (E23): listed under it and loading it switches to it.
            // Scope: the focus counts as chosen only when it is not at infinity (ScopeFocusRule.focusChosenOnSave).
            let chosen = scopeFocusChosenOnSave(name)
            // J4: with the current mount.
            let mount = currentMount
            setups.configurations = SetupLibrary.sortedByName(setups.configurations + [NamedConfiguration(name: name, configuration: config, mode: scopeMode.rawValue,
                                                                                                          focusChosen: chosen, mount: mount.rawValue)], \.name)
            CaptureDiagnostics.mark(MountLog.saved(DiagnosticsText.userText(name), mount: mount))
            // The selected configuration stays selected (operator: "saved under a new name not
            // affecting the current one"); with none selected, the new one becomes the selection.
            if setups.selectedConfiguration == nil { setups.selectedConfiguration = name }
            CaptureDiagnostics.mark("setups: configuration “\(name)” saved as new, from the \(from) (selected stays \(setups.selectedConfiguration.map { "“\($0)”" } ?? "none")): \(config.summary)")
            show("Configuration “\(name)” saved")

        case .overwriteConfiguration(let name, let timer):
            guard let i = setups.configurations.firstIndex(where: { $0.name == name }) else {
                setupsProblem("Configuration “\(name)” not found – nothing saved", from: from)
                return
            }
            let config = withTimer(currentConfiguration(), timer, from: from)
            setups.configurations[i].configuration = config
            // The current settings belong to the current mode (E23).
            let wasMode = ScopeMode.from(setups.configurations[i].mode)
            setups.configurations[i].mode = scopeMode.rawValue
            setups.configurations[i].focusChosen = scopeFocusChosenOnSave(name)
            // J4: its own mount stays when it fits the mode it is now saved in, else the current mount.
            let keptMount = Mount.from(setups.configurations[i].mount).flatMap { $0.mode == scopeMode ? $0 : nil } ?? currentMount
            setups.configurations[i].mount = keptMount.rawValue
            CaptureDiagnostics.mark(MountLog.saved(DiagnosticsText.userText(name), mount: keptMount))
            CaptureDiagnostics.mark("setups: configuration “\(name)” overwritten with the current settings, from the \(from): \(config.summary); mode \(scopeMode.rawValue)\(wasMode != scopeMode ? " (was \(wasMode.rawValue))" : "")")
            show("Configuration “\(setups.shownName(ofConfiguration: name))” updated")

        case .loadConfiguration(let name):
            loadConfiguration(named: name, from: from, reason: "loaded")

        case .renameConfiguration(let oldName, let raw):
            let name = SetupLibrary.clean(raw)
            guard let i = setups.configurations.firstIndex(where: { $0.name == oldName }) else {
                setupsProblem("Configuration “\(oldName)” not found – not renamed", from: from)
                return
            }
            guard name != oldName else { return }
            // A ready-made one renamed to one of its own names (the remote sends back the name it showed, e.g. Czech)
            // stays ready-made; any other name makes it the user's own (shown as typed from then on).
            let wasReadyMade = setups.configurations[i].readyMade
            if let id = wasReadyMade, ReadyMade.renameKeepsReadyMade(newName: name, stored: oldName, shownNames: ReadyMade.shownNames(id: id)) {
                CaptureDiagnostics.mark("setups: ready-made [\(oldName)] rename to one of its own names, from the \(from): kept as it is")
                return
            }
            guard validNewName(name, existing: setups.takenConfigurationNames(except: oldName), kind: "configuration") else { return }
            var lib = setups
            lib.configurations[i].name = name
            lib.configurations[i].readyMade = nil
            if let id = wasReadyMade {
                CaptureDiagnostics.mark("setups: ready-made [\(id)] renamed by the user: now the user's own name, shown as typed")
            }
            lib.configurations = SetupLibrary.sortedByName(lib.configurations, \.name)
            // Framings linked to it follow the new name (operator-confirmed 2026-12-10).
            var linked: [String] = []
            for j in lib.framings.indices where lib.framings[j].configuration == oldName {
                lib.framings[j].configuration = name
                linked.append(lib.framings[j].name)
            }
            if lib.selectedConfiguration == oldName { lib.selectedConfiguration = name }
            lib.pinnedConfigurations = lib.pinnedConfigurations.map { QuickSettings.renamed($0, from: oldName, to: name) }
            lib.recentConfigurations = lib.recentConfigurations.map { QuickSettings.renamed($0, from: oldName, to: name) }
            setups = lib
            CaptureDiagnostics.mark("setups: configuration “\(oldName)” renamed “\(name)”, from the \(from); framings updated: \(linked.isEmpty ? "none" : linked.map { "“\($0)”" }.joined(separator: ", "))")

        case .deleteConfiguration(let name):
            guard setups.configuration(named: name) != nil else {
                setupsProblem("Configuration “\(name)” not found – nothing deleted", from: from)
                return
            }
            var lib = setups
            lib.configurations.removeAll { $0.name == name }
            if lib.selectedConfiguration == name { lib.selectedConfiguration = nil }
            lib.pinnedConfigurations?.removeAll { $0 == name }
            lib.recentConfigurations?.removeAll { $0 == name }
            setups = lib
            // Framings keep the name and show it as missing.
            let orphaned = lib.framings.filter { $0.configuration == name }.map(\.name)
            CaptureDiagnostics.mark("setups: configuration “\(name)” deleted, from the \(from); framings now without it: \(orphaned.isEmpty ? "none" : orphaned.map { "“\($0)”" }.joined(separator: ", "))")

        case .saveFraming(let original, var framing):
            // Editing details must preserve a stored name even if it exceeds today's limit.
            if framing.name != original { framing.name = SetupLibrary.clean(framing.name) }
            framing.fields = (0..<SetupLibrary.fieldCount).map { i in
                i < framing.fields.count ? String(framing.fields[i].trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)) : ""
            }
            if let c = framing.configuration, SetupLibrary.clean(c).isEmpty { framing.configuration = nil }
            // Its mode (E23 Q1): an edit keeps the framing's own; a new one (or one from an older remote, which sends
            // none) is the current mode's.
            let originalMode = original.flatMap { setups.framing(named: $0)?.mode }
            framing.mode = ScopeMode.from(framing.mode ?? originalMode ?? scopeMode.rawValue).rawValue
            let others = setups.framings.map(\.name).filter { $0 != original }
            guard validNewName(framing.name, existing: others, kind: "framing") else { return }
            var lib = setups
            if let original, let i = lib.framings.firstIndex(where: { $0.name == original }) {
                lib.framings[i] = framing
                if lib.selectedFraming == original { lib.selectedFraming = framing.name }
            } else {
                lib.framings.append(framing)
            }
            lib.framings = SetupLibrary.sortedByName(lib.framings, \.name)
            setups = lib
            let link = framing.configuration.map { "“\($0)”\(setups.configuration(named: $0) == nil ? " (not found)" : "")" } ?? "none"
            CaptureDiagnostics.mark("setups: framing “\(framing.name)” \(original == nil ? "added" : "edited\(original != framing.name ? " (was “\(original!)”)" : "")"), from the \(from); configuration \(link); mode \(framing.mode ?? "scope"); fields [\(CaptureDiagnostics.userTextList(framing.fields))]")

        case .selectFraming(let name):
            guard let framing = setups.framing(named: name) else {
                setupsProblem("Framing “\(name)” not found", from: from)
                return
            }
            // E23 Q1: choosing a framing switches to its mode (refused while mounting or taking pictures: then nothing
            // is selected or loaded, and the message says why).
            let framingMode = ScopeMode.from(framing.mode)
            if framingMode != scopeMode {
                CaptureDiagnostics.mark(ScopeModeLog.framing(DiagnosticsText.userText(name), is: framingMode, from: scopeMode))
                guard setScopeMode(framingMode, source: "framing", carrySettings: framing.configuration == nil) else { return }
            }
            setups.selectedFraming = name
            guard let config = framing.configuration else {
                CaptureDiagnostics.mark("setups: framing “\(name)” selected, from the \(from); it has no configuration, nothing loaded")
                return
            }
            guard setups.configuration(named: config) != nil else {
                CaptureDiagnostics.mark("setups: link not found – framing “\(name)” selected, from the \(from); its configuration “\(config)” does not exist, nothing loaded")
                let notice: LocalizedStringResource = "Configuration “\(config)” not found – nothing loaded"
                setupsNotice = notice.shown
                show(notice)
                return
            }
            CaptureDiagnostics.mark("setups: framing “\(name)” selected, from the \(from); loading its configuration “\(config)”")
            loadConfiguration(named: config, from: from, reason: "loaded for framing “\(name)”")

        case .deleteFraming(let name):
            guard setups.framing(named: name) != nil else {
                setupsProblem("Framing “\(name)” not found – nothing deleted", from: from)
                return
            }
            var lib = setups
            lib.framings.removeAll { $0.name == name }
            if lib.selectedFraming == name { lib.selectedFraming = nil }
            setups = lib
            CaptureDiagnostics.mark("setups: framing “\(name)” deleted, from the \(from)")

        case .setFieldLabels(let labels):
            let clean = SetupLibrary.cleanLabels(labels)
            CaptureDiagnostics.mark("setups: field labels [\(CaptureDiagnostics.userTextList(setups.fieldLabels))] -> [\(CaptureDiagnostics.userTextList(clean))], from the \(from) (framing values kept)")
            setups.fieldLabels = clean
        case .setRecordInPhotos(let on):
            CaptureDiagnostics.mark("record setup in photos: \(recordSetupInPhotos ? "on" : "off") -> \(on ? "on" : "off"), from the \(from)")
            recordSetupInPhotos = on
            UserDefaults.standard.set(on, forKey: SetupRecord.settingKey)
        case .setRecordLocation(let on):
            CaptureDiagnostics.mark("record location and direction: \(recordLocation ? "on" : "off") -> \(on ? "on" : "off"), from the \(from)")
            recordLocation = on
            UserDefaults.standard.set(on, forKey: CaptureGeo.settingKey)
            captureGeo.setEnabled(on, ask: on)
            refreshLocationStatus()
        case .setLocationMode(let raw):
            captureGeo.setMode(LocationMode.from(raw), from: from)
        case .calibrateAim(let bearing, let elevation):
            handleAim(calibrate: (bearing, elevation), from: from)
        case .clearAimCalibration:
            handleAim(calibrate: nil, from: from)
        case .pinConfiguration(let name, let pin):
            guard setups.configuration(named: name) != nil else {
                setupsProblem("Configuration “\(name)” not found – not pinned", from: from)
                return
            }
            let was = setups.pinnedConfigurations ?? []
            guard let now = QuickSettings.pinned(name, pin: pin, in: was) else {
                CaptureDiagnostics.mark("setups: quick choice: “\(name)” not pinned, from the \(from): \(QuickSettings.count) are pinned already [\(CaptureDiagnostics.userTextList(was))]", level: .warning)
                let notice: LocalizedStringResource = "Up to 5 can be pinned. Unpin one first."
                setupsNotice = notice.shown
                show(notice)
                return
            }
            setups.pinnedConfigurations = now
            // Design/Press-And-Hold.md: "Pinned" / "Unpinned" (from the quick choice, the Settings screen or a remote).
            show(pin ? "Pinned: \(name)" : "Unpinned: \(name)")
            CaptureDiagnostics.mark("setups: quick choice: “\(name)” \(pin ? "pinned" : "unpinned"), from the \(from); pinned [\(CaptureDiagnostics.userTextList(now))]; quick choice [\(CaptureDiagnostics.userTextList(setups.quickList.map { "\($0.name) (\($0.source.rawValue))" }))]")

        case .setConfigurationMount(let name, let raw):
            // J4: the editor's mount choice. Only a mount of the configuration's own mode (the mount and the mode go together).
            guard let i = setups.configurations.firstIndex(where: { $0.name == name }) else {
                setupsProblem("Configuration “\(name)” not found – mount not changed", from: from)
                return
            }
            let mode = ScopeMode.from(setups.configurations[i].mode)
            guard let mount = Mount.from(raw), mount.mode == mode else {
                CaptureDiagnostics.mark(MountLog.refused(DiagnosticsText.userText(name), mount: raw, why: "not a \(mode.rawValue) mount"), level: .warning)
                return
            }
            let was = setups.mount(of: setups.configurations[i])
            setups.configurations[i].mount = mount.rawValue
            // The configuration in use: its new mount is the current one too.
            if setups.selectedConfiguration == name && mode == scopeMode { setups.currentMount = mount.rawValue }
            CaptureDiagnostics.mark(MountLog.edited(DiagnosticsText.userText(name), mount: mount, was: was) + " from the \(from)")
        }
    }

    /// Main. Updates the location status shown in the Setups sheet (published, so the remote gets it too).
    func refreshLocationStatus() {
        let text = captureGeo.shownStatusText
        if text != locationStatus { locationStatus = text }
        let aim = Self.aimStatusText(captureGeo.aimCalibration).shown
        if aim != aimStatus { aimStatus = aim }
    }

    /// The scope-aim status under "Calibrate aim…" (Android's aim_calibrated / aim_not_calibrated).
    static func aimStatusText(_ c: AimCalibration?) -> LocalizedStringResource {
        guard let c else {
            return "Scope aim not calibrated: the phone camera's direction is recorded. After mounting the phone (especially on an angled eyepiece), calibrate the aim."
        }
        let when = c.time.formatted(date: .abbreviated, time: .shortened)
        let offset = ShownNumber.fixed(c.offsetDeg, decimals: 0)
        if c.method == "level" {
            return "Scope aim calibrated \(when) (level, tilt only); phone camera to scope \(offset)°. Calibrate again after each mounting."
        }
        let bearing = ShownNumber.upTo(c.bearingDeg ?? 0, decimals: 1)
        return "Scope aim calibrated \(when) (landmark at \(bearing)°); phone camera to scope \(offset)°. Calibrate again after each mounting."
    }

    /// Main. Calibrates or clears the scope's aim for a Setups command (CaptureGeoSource), with the result as a notice.
    /// Main. The ⋯ menu's quick scope level calibration on this phone, at the end of its hold-still countdown
    /// (ScopeLevelCalibration): the existing level method, bearing nil and elevation 0.
    func calibrateScopeLevel(from: String) {
        handleAim(calibrate: (nil, 0), from: from)
    }

    private func handleAim(calibrate: (bearing: Double?, elevation: Double)?, from: String) {
        if let calibrate {
            CaptureDiagnostics.mark(String(format: "aim calibration asked by the %@: %@, elevation %@°", from,
                                           calibrate.bearing.map { "landmark at \(SetupRecord.number($0))°" } ?? "level",
                                           SetupRecord.number(calibrate.elevation)))
            // The quick level calibration (⋯ menu, or the remote's command with no bearing and elevation 0) has its own
            // plain messages (feat/scopelevelcal).
            let quickLevel = calibrate.bearing == nil && calibrate.elevation == 0
            let result = captureGeo.calibrateAim(bearingTrueDeg: calibrate.bearing, elevationDeg: calibrate.elevation)
            let spread = captureGeo.lastCalibrationSpreadDeg
            let notice: LocalizedStringResource?
            switch result {
            case .ok: notice = nil
            case .noReadings: notice = "Not calibrated: no orientation reading yet. Keep the camera on and try again."
            case .moved: notice = quickLevel ? "Hold still and try again"
                                             : "Not calibrated: the scope moved. Hold it still on the landmark and try again."
            case .noCompass: notice = "Not calibrated: turn on Record location and direction first (a landmark needs the compass)."
            }
            if quickLevel {
                if result == .ok, let c = captureGeo.aimCalibration {
                    CaptureDiagnostics.mark(ScopeLevelCalibration.succeededLogText(source: from, offsetDeg: c.offsetDeg, spreadDeg: spread))
                } else {
                    CaptureDiagnostics.mark(ScopeLevelCalibration.failedLogText(source: from, reason: result.rawValue, spreadDeg: spread),
                                            level: .warning)
                }
            }
            if let notice {
                setupsNotice = notice.shown
                show(notice)
            } else if quickLevel, let c = captureGeo.aimCalibration {
                show("Scope level calibrated: eyepiece at \(ShownNumber.upTo(c.offsetDeg, decimals: 1))° to the scope")
            } else {
                show("Scope aim calibrated")
            }
        } else {
            captureGeo.clearAimCalibration("cleared by the \(from)")
        }
        refreshLocationStatus()
    }

    /// Main. Applies a configuration through the start-up restore path, then reads the camera
    /// back: settings applied at the wrong moment have silently reverted on the camera before
    /// while the app showed them (2026-12-10).
    private func loadConfiguration(named name: String, from: String, reason: String) {
        guard let named = setups.configuration(named: name) else {
            setupsProblem("Configuration “\(name)” not found – nothing loaded", from: from)
            return
        }
        if isCapturing || isRecording || isRepeating || countdown != nil {
            setupsProblem(isRecording ? "Not loaded while recording – try again after it"
                          : isRepeating ? "Not loaded while Repeat is running – try again after it"
                          : "Not loaded while taking a photo – try again after it", from: from)
            return
        }
        // E23: a configuration of the other mode switches mode first (by "preset"), and the message says so. The new
        // camera is opened before the settings below reach it (both go through the session queue in order).
        let configMode = ScopeMode.from(named.mode)
        var switchedMode = false
        if configMode != scopeMode {
            CaptureDiagnostics.mark(ScopeModeLog.preset(DiagnosticsText.userText(name), is: configMode, from: scopeMode))
            guard setScopeMode(configMode, source: "preset", carrySettings: false) else { return }
            switchedMode = true
        }
        var c = named.configuration
        // Scope: focus at infinity unless this configuration's focus was chosen on purpose (ScopeFocusRule.swift).
        c.camera.lockedLensPosition = scopeFocusForLoad(named, mode: configMode)
        // A ready-made No scope scene names a lens, not a zoom: the zoom of that lens on this phone (1x without it).
        if let raw = c.camera.lensChoice, let lens = ScopeLens.Kind(rawValue: raw) {
            let info = lensInfoForMode(configMode)
            let z = info.userZoom(of: lens) ?? 1
            CaptureDiagnostics.mark(String(format: "scope mode: preset lens %@ -> zoom %.2f on this phone (lenses [%@])", raw, z,
                                           info.lenses.map(\.rawValue).joined(separator: ", ")))
            c.camera.zoom = z
        }
        // Night mode changes the whole screen: the message says so (operator 2026-12-19: a configuration turned the
        // screen red with nothing saying why or how to undo it).
        let nightChange: Bool? = c.nightMode != nightMode ? c.nightMode : nil
        configurationSettleUntil = Date().addingTimeInterval(3)
        holdSettingsSave()
        applySavedSettings(c.camera, resetOthers: true)
        setPicture(c.picture)
        setRepeat(c.repeatSettings)
        setStabilizeVideo(c.stabilizeVideo)
        setViewEnhanced(c.viewEnhanced)
        // Its theme ("Appearance", if it carries one) and its night mode = Night (Design/Themes.md, ThemeCarry).
        let wasNight = nightMode
        let themeOutcome = ThemeStore.onMain("configuration “\(name)”'s theme") {
            ThemeStore.shared.loadCarried(c.appearance, configNight: c.nightMode, night: wasNight)
        }
        setNightMode(c.nightMode)
        // J4: loading a configuration sets the mount (its mode was set above).
        let mountWas = currentMount
        let mount = setups.mount(of: named)
        setups.currentMount = mount.rawValue
        CaptureDiagnostics.mark(MountLog.loaded(DiagnosticsText.userText(name), mount: mount, was: mountWas, mode: configMode))
        setups.selectedConfiguration = name
        // Most recent first, for the Settings button's quick choice (QuickSettings.swift).
        setups.recentConfigurations = QuickSettings.recent(after: name, in: setups.recentConfigurations ?? [])
        CaptureDiagnostics.mark("setups: configuration “\(name)” \(reason), from the \(from): \(c.summary)")
        applyConfigurationTimer(c.timer, name: name, from: from)
        // "Save photos on" is not part of configurations: remind both screens (operator, 2026-12-11).
        // On screen a ready-made one by its name in the camera phone's language; the log above keeps the stored name.
        let shown = setups.shownName(ofConfiguration: name)
        PhotoTransferService.shared.remindAfterSetupLoaded(shown)
        if c.camera.raw && !rawSupported {
            CaptureDiagnostics.mark("setups: configuration “\(name)” has RAW on but this camera has no RAW")
        }
        switch nightChange {
        case _ where switchedMode:
            // The mode switch first: it changes the most (E23 design §5: "Loading a preset from the other mode
            // switches mode, and says so").
            let modeName = String(localized: configMode.shownName)
            show("Configuration “\(shown)” loaded – switched to \(modeName)")
        case true?: show("Configuration “\(shown)” loaded – night mode on (⋯ menu to turn off)")
        case false?: show("Configuration “\(shown)” loaded – night mode off")
        case nil where themeOutcome?.changed == true:
            let theme = ThemeStore.chosenNow.shownName
            CaptureDiagnostics.mark("setups: configuration “\(name)” changed the theme, said in the message")
            show("Configuration “\(shown)” loaded – theme \(theme)")
        case nil: show("Configuration “\(shown)” loaded")
        }
        if let nightChange {
            CaptureDiagnostics.mark("setups: configuration “\(name)” turned night mode \(nightChange ? "on" : "off"), said in the message")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
            self?.checkLoadedConfiguration(named: name, expected: c) { _ in }
        }
    }

    /// Main. Compares the app's settings and the camera itself with a loaded configuration;
    /// logs the result and tells the user if the camera did not take something.
    func checkLoadedConfiguration(named name: String, expected c: CameraConfiguration,
                                  completion: @escaping @MainActor ([String]) -> Void) {
        let appDifferences = currentConfiguration().differences(from: c)
        deviceReadback { [weak self] text, d in
            guard let self else { return }
            // A focus lock on a camera that cannot hold a lens position is not a failure: "load it again" cannot help
            // (operator's iPhone 13, No scope with the ultra wide, 2026-12-31 16:08:19; SetupFocusLock.swift).
            let focus = d.map { SetupFocusLock.judge(expectedLens: c.camera.lockedLensPosition, canLockLens: $0.canLockLens,
                                                     focusLocked: $0.focusLocked, lens: $0.lens) }
            let unsupported = focus?.unsupported == true
            var failed = SetupFocusLock.appDifferences(appDifferences, unsupported: unsupported).map { "app: \($0)" }
            if let d {
                let e = c.camera
                if abs(d.zoom - e.zoom) > 0.02 { failed.append("camera: zoom \(d.zoom)") }
                if let problem = focus?.failure { failed.append(problem) }
                if let dur = e.manualDuration, let iso = e.manualISO {
                    if d.exposure != "manual" || abs(d.duration - dur) > dur * 0.03 || abs(d.iso - iso) > 2 {
                        failed.append("camera: exposure \(d.exposure) \(d.duration) s ISO \(d.iso)")
                    }
                } else if e.exposureLocked == true {
                    if d.exposure != "locked" { failed.append("camera: exposure \(d.exposure), not locked") }
                } else if d.exposure == "manual" || d.exposure == "locked" {
                    failed.append("camera: exposure still \(d.exposure)")
                }
                if abs(d.bias - e.exposureBias) > 0.05 { failed.append("camera: EV \(d.bias)") }
                if e.whiteBalance != .auto {
                    if d.whiteBalance != "locked" || abs(d.temperature - e.temperature) > 100 {
                        failed.append("camera: white balance \(d.whiteBalance) \(Int(d.temperature)) K")
                    }
                } else if d.whiteBalance == "locked" {
                    failed.append("camera: white balance still locked")
                }
            }
            if unsupported, let lens = c.camera.lockedLensPosition {
                CaptureDiagnostics.mark(SetupFocusLock.unsupportedLine(name: name, expectedLens: lens), level: .warning)
            }
            if failed.isEmpty {
                CaptureDiagnostics.mark("setups: configuration “\(name)” check PASS – the camera has it\(unsupported ? " (focus automatic: this camera can't hold a lens position)" : "") (\(text))")
                if unsupported {
                    let notice: LocalizedStringResource = "“\(name)”: this camera can't hold a set focus – focus stays automatic"
                    self.setupsNotice = notice.shown
                    self.show(notice)
                }
            } else {
                CaptureDiagnostics.mark("setups: configuration “\(name)” check FAIL – \(failed.joined(separator: "; ")) (\(text))")
                // Shown on both phones: the user must not believe a setting is on when it is not.
                // "camera: exposure manual 0.01 s ISO 80" -> "exposure"
                let items = failed.map { $0.split(separator: ":").last.map { String($0).trimmingCharacters(in: .whitespaces) } ?? $0 }
                    .map { $0.split(separator: " ").first.map(String.init) ?? $0 }
                // The items are the camera's own setting names (exposure, focus, …), in English.
                let notice: LocalizedStringResource = "“\(name)”: the camera did not take \(Array(Set(items)).sorted().joined(separator: ", ")) – load it again"
                self.setupsNotice = notice.shown
                self.show(notice)
            }
            completion(failed)
        }
    }

    private func validNewName(_ name: String, existing: [String], kind: String) -> Bool {
        if name.isEmpty {
            setupsProblem(kind == "framing" ? "Give the framing a name" : "Give the configuration a name", from: commandSource)
            return false
        }
        if existing.contains(where: { SetupLibrary.sameName($0, name) }) {
            setupsProblem(kind == "framing" ? "A framing called “\(name)” already exists"
                          : "A configuration called “\(name)” already exists", from: commandSource)
            return false
        }
        return true
    }

    private func setupsProblem(_ text: LocalizedStringResource, from: String) {
        CaptureDiagnostics.mark("setups: refused, from the \(from): \(text.english)")
        setupsNotice = text.shown
        show(text)
    }
}
