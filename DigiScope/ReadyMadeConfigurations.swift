//
// File: DigiScope/ReadyMadeConfigurations.swift
// Description: The ready-made configurations (Action, Moon, Planets, Stars, Night scene) by a stable id, so their
//              names are shown in the viewing phone's language (operator 2026-12-25: a person who chooses Czech sees
//              everything in Czech). The stored name stays the English one and remains the key everywhere (framing
//              links, selection, pins, recent list, remote commands, the setup record in photos); only what is shown
//              changes. A ready-made entry the user renamed is the user's own from then on (its id is dropped).
//              Saved lists from before ids get them once (SetupLibrary.readyMadeIds, Setups.swift): an entry whose
//              stored name is exactly a ready-made name is tagged, nothing else changes, and the migration is logged.
//              Pure (Foundation only), so Tools/ReadyMade/ReadyMadeCheck tests it on a Mac; the localized names
//              themselves are in ShownText.swift. Same ids and rules as Android (Setups.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code)
// Created: 2026-12-25
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): the E23 scenes per mode (birds, landscape, ns…)
//

import Foundation

enum ReadyMade {
    /// Stable id and stored (English) name, in offer order. Ids are never shown and never change.
    static let all: [(id: String, name: String)] = [
        ("action", "Action"), ("moon", "Moon"), ("planets", "Planets"), ("stars", "Stars"), ("nightScene", "Night scene"),
        ("meteors", "Meteors"), ("aurora", "Aurora"),
        // E23 Scope / No scope scenes (ScopeScenes.swift, Design/Scope-Modes.md §3); No scope ones' stored names carry
        // "(no scope)" so they never collide with the Scope ones, and are shown without it.
        ("birds", "Birds and wildlife"), ("landscape", "Landscape"),
        ("nsNight", "Night (no scope)"), ("nsAction", "Action (no scope)"), ("nsLandscape", "Landscape (no scope)"),
        ("nsPortrait", "Portrait"), ("nsMacro", "Close-up"), ("nsBacklit", "Backlit"),
        ("nsMeteors", "Meteors (no scope)"), ("nsAurora", "Aurora (no scope)"),
    ]
    /// Version of the id migration a saved library has had (SetupLibrary.readyMadeIds).
    static let migrationVersion = 1

    static func id(forStoredName name: String) -> String? {
        all.first { $0.name == name }?.id
    }

    static func storedName(id: String) -> String? {
        all.first { $0.id == id }?.name
    }

    /// The name to show: a ready-made entry's localized name (`localized` gives it for an id; nil = unknown id, e.g.
    /// from a newer phone), otherwise the stored name as the user typed it.
    static func shownName(stored: String, readyMade: String?, localized: (String) -> String?) -> String {
        guard let readyMade, let shown = localized(readyMade), !shown.isEmpty else { return stored }
        return shown
    }

    /// Ids for a library saved before ids existed: exactly a ready-made stored name (letter case included) gets its id,
    /// an id already set is kept, anything else stays the user's own (nil). One entry per name.
    static func migratedIds(names: [String], ids: [String?]) -> [String?] {
        names.indices.map { i in
            (i < ids.count ? ids[i] : nil) ?? id(forStoredName: names[i]).flatMap { taggedByName.contains($0) ? $0 : nil }
        }
    }

    /// The ids a library saved before 2026-12-25 can be tagged with by name: the seven that existed then. A user's own
    /// "Portrait" or "Landscape" is never taken for one of the E23 scenes (review 2026-12-29); those are added with ids.
    static let taggedByName: Set<String> = ["action", "moon", "planets", "stars", "nightScene", "meteors", "aurora"]

    /// A rename of a ready-made entry to one of its own names (stored, or shown in any language, e.g. the remote sent
    /// back the Czech name it showed) changes nothing: it stays ready-made.
    static func renameKeepsReadyMade(newName: String, stored: String, shownNames: [String]) -> Bool {
        ([stored] + shownNames).contains { $0.compare(newName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    /// Names a new or renamed configuration must not take: every stored name and every ready-made entry's shown names
    /// (so "Měsíc" can't be saved next to the ready-made Moon a Czech user sees as "Měsíc").
    static func takenNames(stored: [String], readyMade: [String?], shownNames: (String) -> [String]) -> [String] {
        var out = stored
        for id in readyMade.compactMap({ $0 }) { out += shownNames(id) }
        return out
    }
}
