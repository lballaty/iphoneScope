//
// File: Tools/ReadyMade/ReadyMadeCheck/main.swift
// Description: Checks the ready-made configurations' ids and names (DigiScope/ReadyMadeConfigurations.swift) on a Mac:
//              the id table; the name shown (localized for a ready-made one, as typed for the user's own, the stored
//              name for an unknown id); the one-time migration of saved lists (only exact stored names get ids, ids
//              already set stay, the user's own stay untagged, running it again changes nothing); a rename to one of
//              its own names keeps it ready-made, any other does not; new names may not repeat a shown ready-made
//              name. Then the string catalog: every ready-made name and the split haze / motion-trigger Low and High
//              have reviewed Czech with the right gender (haze "opar" masculine, sensitivity "citlivost" feminine)
//              and unchanged English. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/ReadyMadeCheck Tools/ReadyMade/ReadyMadeCheck/main.swift \
//                     DigiScope/ReadyMadeConfigurations.swift
//              Run from the repo root (reads DigiScope/Localizable.xcstrings); run by Tools/run-mac-checks.sh.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code)
// Created: 2026-12-25
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): the E23 scenes (17 ready-made), Czech checked by each id's shown name (Action is shown as
//               Birds in flight in Scope)
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// The table.
check("seventeen ready-made (E23 adds ten), ids unique", ReadyMade.all.count == 17 && Set(ReadyMade.all.map(\.id)).count == 17)
check("stored names are the English ones",
      ReadyMade.all.map(\.name) == ["Action", "Moon", "Planets", "Stars", "Night scene", "Meteors", "Aurora",
                                    "Birds and wildlife", "Landscape", "Night (no scope)", "Action (no scope)",
                                    "Landscape (no scope)", "Portrait", "Close-up", "Backlit", "Meteors (no scope)",
                                    "Aurora (no scope)"], "\(ReadyMade.all.map(\.name))")
check("stored names unique ignoring letter case", Set(ReadyMade.all.map { $0.name.lowercased() }).count == ReadyMade.all.count)
check("Meteors and Aurora (build 12) by id and name", ReadyMade.id(forStoredName: "Meteors") == "meteors"
      && ReadyMade.storedName(id: "aurora") == "Aurora")
check("id by stored name", ReadyMade.id(forStoredName: "Night scene") == "nightScene" && ReadyMade.id(forStoredName: "night scene") == nil)
check("stored name by id", ReadyMade.storedName(id: "moon") == "Moon" && ReadyMade.storedName(id: "comet") == nil)

// The name shown.
let czech = ["action": "Ptáci v letu", "moon": "Měsíc", "planets": "Planety", "stars": "Hvězdy", "nightScene": "Noční scéna",
             "meteors": "Meteory", "aurora": "Polární záře",
             // E23 (ScopeScenes.swift): shown names; Action is shown as Birds in flight in Scope.
             "birds": "Ptáci a zvěř", "landscape": "Krajina", "nsNight": "Noc", "nsAction": "Akce", "nsLandscape": "Krajina",
             "nsPortrait": "Portrét", "nsMacro": "Zblízka", "nsBacklit": "Protisvětlo", "nsMeteors": "Meteory",
             "nsAurora": "Polární záře"]
/// The English catalog key each id is shown by (ShownText.swift ReadyMade.localizedName).
let shownKey = ["action": "Birds in flight", "moon": "Moon", "planets": "Planets", "stars": "Stars", "nightScene": "Night scene",
                "meteors": "Meteors", "aurora": "Aurora", "birds": "Birds and wildlife", "landscape": "Landscape",
                "nsNight": "Night", "nsAction": "Action", "nsLandscape": "Landscape", "nsPortrait": "Portrait",
                "nsMacro": "Close-up", "nsBacklit": "Backlit", "nsMeteors": "Meteors", "nsAurora": "Aurora"]
let cs: (String) -> String? = { czech[$0] }
check("ready-made shown in the language", ReadyMade.shownName(stored: "Moon", readyMade: "moon", localized: cs) == "Měsíc")
check("Aurora shown in the language", ReadyMade.shownName(stored: "Aurora", readyMade: "aurora", localized: cs) == "Polární záře")
check("user's own shown as typed", ReadyMade.shownName(stored: "Moon", readyMade: nil, localized: cs) == "Moon")
check("renamed ready-made (id dropped) shown as typed", ReadyMade.shownName(stored: "My moon", readyMade: nil, localized: cs) == "My moon")
check("unknown id (newer phone) shows the stored name", ReadyMade.shownName(stored: "Comet", readyMade: "comet", localized: cs) == "Comet")

// Migration of lists saved before ids.
let saved = ["Action", "Birds", "moon", "Moon", "Night scene", "Stars 2"]
let before: [String?] = [nil, nil, nil, nil, nil, nil]
let ids = ReadyMade.migratedIds(names: saved, ids: before)
check("migration tags exact stored names only", ids == ["action", nil, nil, "moon", "nightScene", nil], "\(ids)")
check("migration keeps the names (nothing renamed)", saved == ["Action", "Birds", "moon", "Moon", "Night scene", "Stars 2"])
check("migration again changes nothing", ReadyMade.migratedIds(names: saved, ids: ids) == ids)
check("an id already set is kept", ReadyMade.migratedIds(names: ["Evening"], ids: ["stars"]) == ["stars"])
check("an empty library stays empty", ReadyMade.migratedIds(names: [], ids: []).isEmpty)

// Rename and new names.
let moonNames = ["Moon", "Měsíc", "Mond", "Lua"]
check("rename to its Czech name keeps it ready-made", ReadyMade.renameKeepsReadyMade(newName: "Měsíc", stored: "Moon", shownNames: moonNames))
check("rename to its name in other letter case keeps it", ReadyMade.renameKeepsReadyMade(newName: "mesic", stored: "Moon", shownNames: moonNames))
check("rename to another name makes it the user's", !ReadyMade.renameKeepsReadyMade(newName: "Moon at dawn", stored: "Moon", shownNames: moonNames))
let taken = ReadyMade.takenNames(stored: ["Moon", "Birds"], readyMade: ["moon", nil], shownNames: { $0 == "moon" ? moonNames : [] })
check("a ready-made one's shown names are taken", taken.contains("Měsíc") && taken.contains("Birds") && !taken.contains("Planety"), "\(taken)")

// The string catalog.
func catalogValue(_ strings: [String: Any], _ key: String, _ lang: String) -> (state: String?, value: String?) {
    let unit = ((strings[key] as? [String: Any])?["localizations"] as? [String: Any])?[lang] as? [String: Any]
    let s = unit?["stringUnit"] as? [String: Any]
    return (s?["state"] as? String, s?["value"] as? String)
}
let url = URL(fileURLWithPath: "DigiScope/Localizable.xcstrings")
if let data = try? Data(contentsOf: url), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
   let strings = json["strings"] as? [String: Any] {
    for (id, name) in ReadyMade.all {
        guard let key = shownKey[id], let cs = czech[id] else {
            check("catalog: ready-made \(name) (\(id)) has a shown name and Czech in this check", false)
            continue
        }
        let c = catalogValue(strings, key, "cs")
        check("catalog: ready-made \(name) shown as \(key) has reviewed Czech \(cs)", c.state == "translated" && c.value == cs, "\(c)")
    }
    let expected: [(key: String, en: String, cs: String)] = [
        ("haze.level.low", "Low", "Nízký"), ("haze.level.high", "High", "Vysoký"),
        ("motion.sensitivity.low", "Low", "Nízká"), ("motion.sensitivity.high", "High", "Vysoká"),
    ]
    for e in expected {
        let c = catalogValue(strings, e.key, "cs"), en = catalogValue(strings, e.key, "en")
        check("catalog: \(e.key) Czech \(e.cs)", c.state == "translated" && c.value == e.cs, "\(c)")
        check("catalog: \(e.key) English unchanged (\(e.en))", en.value == e.en, "\(en)")
    }
} else {
    check("catalog DigiScope/Localizable.xcstrings readable (run from the repo root)", false)
}

print(failures == 0 ? "ReadyMadeCheck: all passed" : "ReadyMadeCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
