//
// File: Tools/MountPresets/MountPresetsCheck/main.swift
// Description: Mounting in the presets on the Mac (release plan J4, Design/Mount-In-Presets.md; DigiScope/MountRules.swift):
//              the shared values and their modes, the ready-made scenes' mounts, a configuration's mount when none is
//              stored (Scope → Scope, No scope → Handheld; a ready-made one its own), the current mount (stored while it
//              fits the mode, kept across a switch and back), the shutter hold's list with the current mount's presets
//              first (and ten at most), the one-time migration and its counts, the log lines; then a scan of the app's
//              source that FAILS when loading stops setting the mount, saving stops recording it, the hold list stops
//              ordering by it, the migration is not run at launch, or the editor stops offering it.
//              Build: xcrun swiftc -o /tmp/MountPresetsCheck Tools/MountPresets/MountPresetsCheck/main.swift \
//                     DigiScope/MountRules.swift DigiScope/ScopeMode.swift DigiScope/QuickSettings.swift \
//                     DigiScope/ReadyMadeConfigurations.swift
//              Run:   /tmp/MountPresetsCheck DigiScope      (run by Tools/run-mac-checks.sh). Exit 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J4)
// Created: 2026-12-30
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

// MARK: Values

check("raw values are the shared names", Mount.allCases.map(\.rawValue) == ["scope", "tripod", "handheld", "adapter"])
check("scope and adapter look through optics (Scope mode)", Mount.scope.mode == .scope && Mount.adapter.mode == .scope)
check("tripod and handheld are No scope", Mount.tripod.mode == .noScope && Mount.handheld.mode == .noScope)
check("unknown or absent reads as nil", Mount.from(nil) == nil && Mount.from("rail") == nil && Mount.from("tripod") == .tripod)
check("defaults per mode", Mount.defaultFor(.scope) == .scope && Mount.defaultFor(.noScope) == .handheld)
check("editor order covers every mount once", Set(Mount.editorOrder) == Set(Mount.allCases) && Mount.editorOrder.count == 4)

// MARK: Ready-made scenes

for id in ReadyMade.all.map(\.id) {
    let m = MountRules.readyMadeMounts[id]
    check("ready-made \(id) has a mount", m != nil)
    if let m, let mode = ScopeScenes.mode(ofReadyMade: id) { check("ready-made \(id)'s mount fits its mode", m.mode == mode, "\(m) vs \(mode)") }
}
check("night No scope scenes are on a tripod",
      ["nsNight", "nsMeteors", "nsAurora"].allSatisfy { MountRules.readyMadeMounts[$0] == .tripod })

// MARK: A configuration's mount (migration on read)

check("old Scope configuration → Scope", MountRules.effective(stored: nil, mode: "scope", readyMade: nil) == .scope)
check("old No scope configuration → Handheld", MountRules.effective(stored: nil, mode: "noScope", readyMade: nil) == .handheld)
check("no mode at all (before E23) → Scope", MountRules.effective(stored: nil, mode: nil, readyMade: nil) == .scope)
check("ready-made without a stored mount → its own", MountRules.effective(stored: nil, mode: "noScope", readyMade: "nsNight") == .tripod)
check("stored mount wins", MountRules.effective(stored: "adapter", mode: "scope", readyMade: "moon") == .adapter)
check("a stored mount of the other mode is not trusted", MountRules.effective(stored: "tripod", mode: "scope", readyMade: nil) == .scope)
check("unknown stored mount → derived", MountRules.effective(stored: "rail", mode: "noScope", readyMade: nil) == .handheld)

// MARK: The current mount

check("never set: the mode's default", MountRules.current(stored: nil, mode: .scope) == .scope
      && MountRules.current(stored: nil, mode: .noScope) == .handheld)
check("stored and fitting", MountRules.current(stored: "tripod", mode: .noScope) == .tripod)
check("a switch to the other mode reads the default", MountRules.current(stored: "tripod", mode: .scope) == .scope)
check("and back brings the stored mount back", MountRules.current(stored: "tripod", mode: .noScope) == .tripod)

// MARK: The shutter hold's list, current mount first

let names = ["Moon", "Mine A", "Birds and wildlife", "Mine B", "Pinned C"]
let ready = ["Moon": "moon", "Birds and wildlife": "birds"]
let mounts: [String: Mount] = ["Moon": .scope, "Mine A": .adapter, "Birds and wildlife": .scope, "Mine B": .adapter, "Pinned C": .scope]
let list = MountRules.presets(pinned: ["Pinned C"], recent: ["Mine B", "Moon"], all: names, readyMade: ready, mounts: mounts, current: .adapter)
check("adapter presets first, in recent order, then the others (pinned, ready-made)",
      list.map(\.name) == ["Mine B", "Pinned C", "Moon", "Birds and wildlife"], "\(list.map(\.name))")
check("sources kept", list.map(\.source) == [.recent, .pinned, .readyMade, .readyMade], "\(list.map(\.source))")
let scopeFirst = MountRules.presets(pinned: ["Pinned C"], recent: ["Mine B", "Moon"], all: names, readyMade: ready, mounts: mounts, current: .scope)
check("with Scope current, the list is as before for Scope presets",
      scopeFirst.map(\.name) == ["Pinned C", "Moon", "Birds and wildlife", "Mine B"], "\(scopeFirst.map(\.name))")
let many = (0..<14).map { "N\($0)" }
let manyMounts = Dictionary(uniqueKeysWithValues: many.enumerated().map { ($1, $0 % 2 == 0 ? Mount.tripod : .handheld) })
let manyList = MountRules.presets(pinned: [], recent: many, all: many, readyMade: [:], mounts: manyMounts, current: .handheld)
check("ten at most", manyList.count == QuickSettings.presetMax, "\(manyList.count)")
check("all seven handheld ones before any tripod one",
      manyList.prefix(7).allSatisfy { manyMounts[$0.name] == .handheld } && manyMounts[manyList[7].name] == .tripod, "\(manyList.map(\.name))")
check("mountFirst keeps order within parts",
      MountRules.mountFirst(["a", "b", "c", "d"], mounts: ["a": .tripod, "b": .handheld, "c": .tripod, "d": .handheld], current: .handheld) == ["b", "d", "a", "c"])

// MARK: Migration

let out = MountMigration.migrated([
    .init(mount: nil, mode: "scope", readyMade: nil), .init(mount: nil, mode: "noScope", readyMade: nil),
    .init(mount: nil, mode: "noScope", readyMade: "nsAurora"), .init(mount: "adapter", mode: "scope", readyMade: nil),
    .init(mount: nil, mode: "scope", readyMade: "moon"),
])
check("migrated mounts", out.mounts == ["scope", "handheld", "tripod", "adapter", "scope"], "\(out.mounts)")
check("counts", out.counts.fromMode == 2 && out.counts.fromReadyMade == 2 && out.counts.kept == 1, "\(out.counts)")
check("counts per mount", out.counts.byMount == [.scope: 2, .handheld: 1, .tripod: 1, .adapter: 1], "\(out.counts.byMount)")
let line = MountLog.migration(out.counts)
check("migration line", line.contains("[MOUNT_MIGRATION] v1") && line.contains("2 from their mode") && line.contains("tripod=1"), line)
check("load line", MountLog.loaded("‹text 1›", mount: .tripod, was: .handheld, mode: .noScope)
      == "mount: [MOUNT_SET] handheld -> tripod by=configuration ‹text 1› mode=noScope")
check("list line", MountLog.list(current: .adapter, first: 2, of: 5).contains("current=adapter: 2 of 5"))

// MARK: Source scan

if CommandLine.arguments.count > 1 {
    let dir = CommandLine.arguments[1]
    func source(_ f: String) -> String { (try? String(contentsOfFile: "\(dir)/\(f)", encoding: .utf8)) ?? "" }
    let setups = source("Setups.swift"), view = source("SetupsView.swift"), model = source("CameraModel.swift")
    let hold = source("PresetHold.swift")
    check("scan: sources read", !setups.isEmpty && !view.isEmpty && !model.isEmpty && !hold.isEmpty)
    check("scan: loading a configuration sets the current mount",
          setups.contains("setups.currentMount = mount.rawValue") && setups.contains("MountLog.loaded("))
    check("scan: saving records the mount", setups.contains("mount: mount.rawValue)") && setups.contains("MountLog.saved("))
    check("scan: the hold list orders by mount", setups.contains("MountRules.presets("))
    check("scan: the remote gets each configuration's mount and the current one",
          // (The list's closure names the configuration `c` since its lines are cached, build 13 CPU fix 2026-12-31.)
          (setups.contains("mount: lib.mount(of: $0).rawValue") || setups.contains("mount: lib.mount(of: c).rawValue"))
              && setups.contains("mount: currentMount.rawValue"))
    check("scan: the migration runs at launch", model.contains("migrateMounts()"))
    check("scan: the editor offers the mount", view.contains("setConfigurationMount(") && view.contains("config.action.mount."))
    check("scan: the hold list logs the mount", hold.contains("MountLog.list("))
}

print(failures == 0 ? "MountPresetsCheck: all passed" : "MountPresetsCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
