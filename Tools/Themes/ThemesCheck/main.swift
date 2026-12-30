//
// File: Tools/Themes/ThemesCheck/main.swift
// Description: Mac check of the theme rules (DigiScope/Themes.swift, Design/Themes.md): the contrast formula against
//              known WCAG values, the guard per pair (refuses below 4.5:1, names the pair), the ready-made themes'
//              values and their readability, at most five of the user's own, no deleting a ready-made one or the one
//              in use, the Night mapping from the old night-mode setting, the ⋯ hold (Night ↔ last non-Night theme),
//              a configuration's theme on loading, and the JSON round trip. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/ThemesCheck Tools/Themes/ThemesCheck/main.swift DigiScope/Themes.swift
//              (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): every ready-made theme (Night's dim text now #E0564A) passes all eleven text pairs,
//               each printed with its ratio; black-or-white ink on On, Action, Warning and Error; text on a chip over a
//               black and a white picture
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): ThemeGood (the green outline of the Scope / No scope part that is on) per theme, 3:1
//

import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "PASS" : "FAIL") \(what)")
    if !ok { failures += 1 }
}
func near(_ a: Double, _ b: Double, _ tol: Double = 0.05) -> Bool { abs(a - b) <= tol }

// Contrast formula (WCAG reference values)
check(near(ThemeColor.contrast(ThemeColor("#FFFFFF"), ThemeColor("#000000")), 21), "white on black 21:1")
check(near(ThemeColor.contrast(ThemeColor("#777777"), ThemeColor("#FFFFFF")), 4.48), "#777 on white 4.48:1")
check(near(ThemeColor.contrast(ThemeColor("#7CB4FF"), ThemeColor("#000000")), 9.83, 0.02), "action #7CB4FF on black 9.83:1")
check(ThemeColor.contrast(ThemeColor("#123456"), ThemeColor("#ABCDEF")) == ThemeColor.contrast(ThemeColor("#ABCDEF"), ThemeColor("#123456")), "contrast is symmetric")
check(ThemeColor.normalized("7cb4ff") == "#7CB4FF" && ThemeColor.normalized("#12345") == nil && ThemeColor.normalized("zzzzzz") == nil, "hex normalised, bad hex refused")
check(ThemeColor(r: 0x7C / 255.0, g: 0xB4 / 255.0, b: 1).hex == "#7CB4FF", "colour from components")

// Ready-made themes
let s = ThemeCatalog.standard
check(s.roles.action.hex == "#7CB4FF" && s.roles.on.hex == "#FFCC00" && s.roles.panel.hex == "#1C1C1E" && s.textSize == 100, "Standard roles as designed")
check(ThemeCatalog.highContrast.bold && ThemeCatalog.highContrast.textSize == 115 && ThemeCatalog.highContrast.roles.on.hex == "#FFE000", "High contrast: bold, 115 %, on #FFE000")
check(ThemeCatalog.daylight.isLight && !s.isLight && !ThemeCatalog.night.isLight, "Daylight is light, the others dark")
check(ThemeCatalog.daylight.roles.action.hex == "#0040C0" && ThemeCatalog.daylight.roles.on.hex == "#B85C00", "Daylight action and on as designed")
check(ThemeCatalog.night.roles.text.hex == "#FF3B30" && ThemeCatalog.night.roles.action.hex == "#FF453A", "Night red on black")
check(ThemeCatalog.readyMade.map(\.id) == ["standard", "highContrast", "daylight", "night"], "four ready-made, in order")
// Every ready-made theme, Night included (dim text #E0564A since 2026-12-25; the first design's #A02018 was 2.7:1),
// passes every text pair the screens draw, each pair printed with its ratio.
check(ThemeCatalog.night.roles.dimText.hex == "#E0564A", "Night dim text #E0564A")
for t in ThemeCatalog.readyMade {
    let bad = ThemeGuard.failures(t.roles)
    check(bad.isEmpty, "\(t.name) passes the guard\(bad.isEmpty ? "" : ": " + bad.map(ThemeGuard.englishRefusal).joined(separator: "; "))")
    for r in ThemeGuard.results(t.roles) { print("     \(t.name): \(r.pair.english) \(r.ratio):1") }
    // Text on a filled role (chips, badges, a chosen segment): black or white, whichever reads.
    for role in [ThemeRoles.Role.on, .action, .warning, .error] {
        let fill = t.roles[role], ink = ThemeColor.ink(on: fill)
        let ratio = ThemeColor.contrast(ink, fill)
        check(ratio >= ThemeGuard.minimum, "\(t.name): \(ink.hex) on \(role.rawValue) \(fill.hex) \((ratio * 10).rounded(.down) / 10):1")
    }
    // Chips over the live picture: Text on Panel at ThemeLook.chipOpacity, whatever the picture (black or white).
    for under in [ThemeColor.black, ThemeColor.white] {
        let chip = t.roles.panel.blended(alpha: ThemeLook.chipOpacity, over: under)
        let ratio = ThemeColor.contrast(t.roles.text, chip)
        check(ratio >= ThemeGuard.minimum, "\(t.name): text on a chip over \(under == .black ? "a black" : "a white") picture \((ratio * 10).rounded(.down) / 10):1")
    }
}
check(ThemeColor.ink(on: ThemeColor("#FFCC00")) == .black && ThemeColor.ink(on: ThemeColor("#0040C0")) == .white, "ink: black on yellow, white on dark blue")
// Any colour reads with black or white: the worst case is about 4.58:1.
var worstInk = 21.0
for v in stride(from: 0, through: 255, by: 3) {
    let c = ThemeColor(r: Double(v) / 255, g: Double(v) / 255, b: Double(v) / 255)
    worstInk = min(worstInk, ThemeColor.contrast(ThemeColor.ink(on: c), c))
}
check(worstInk >= 4.5, "ink reads on every grey (worst \((worstInk * 100).rounded() / 100):1)")
check(ThemeColor("#FFFFFF").blended(alpha: 0.5, over: .black).hex == "#808080", "blend: white at 50 % over black")

// Guard
var low = s.roles
low.action = ThemeColor("#3A4A66")
let f = ThemeGuard.failures(low)
check(f.map(\.pair) == [.actionOnPanel, .actionOnBackground] && !f[0].passes, "guard names the failing pairs, the design's first")
check(ThemeGuard.englishRefusal(f[0]).hasPrefix("Action on panel ") && ThemeGuard.englishRefusal(f[0]).hasSuffix(":1 — needs 4.5"), "refusal text: \(ThemeGuard.englishRefusal(f[0]))")
var edge = s.roles
edge.dimText = ThemeColor("#777777"); edge.panel = ThemeColor("#FFFFFF"); edge.text = ThemeColor("#000000"); edge.background = ThemeColor("#FFFFFF")
edge.action = ThemeColor("#0040C0"); edge.on = ThemeColor("#B85C00"); edge.warning = ThemeColor("#A04000"); edge.error = ThemeColor("#C00000")
check(ThemeGuard.failures(edge).map(\.pair) == [.dimTextOnPanel, .dimTextOnBackground], "4.48:1 is refused (never rounded up to 4.5)")
check(ThemeGuard.results(s.roles).count == 11, "eleven pairs checked")
var warn = s.roles
warn.warning = ThemeColor("#806000")
check(Set(ThemeGuard.failures(warn).map(\.pair)) == [.warningOnBackground, .warningOnPanel], "an unreadable warning colour is refused on background and panel")

// Library: save, five at most, delete rules
var lib = ThemeLibrary()
check(lib.chosen.id == "standard" && lib.inUse(night: true).id == "night", "default Standard; Night when night mode is on")
var mine = ThemeCatalog.standard; mine.id = "custom-a"; mine.name = "Mine"
var unreadable = mine; unreadable.roles = low
if case .unreadable(let r)? = lib.save(unreadable) { check(r.first?.pair == .actionOnPanel, "an unreadable theme is refused") } else { check(false, "an unreadable theme is refused") }
check(lib.save(mine) == nil && lib.custom.count == 1, "a readable theme is saved")
var renamed = mine; renamed.name = "Mine 2"
check(lib.save(renamed) == nil && lib.custom.count == 1 && lib.custom[0].name == "Mine 2", "saving again changes it in place")
var empty = mine; empty.name = "  "
check(lib.save(empty) == .emptyName, "a theme needs a name")
check(lib.save(ThemeCatalog.daylight) == .readyMade, "a ready-made theme cannot be changed")
for i in 2...5 { var t = mine; t.id = "custom-\(i)"; t.name = "T\(i)"; _ = lib.save(t) }
check(lib.custom.count == 5, "five of the user's own")
var sixth = mine; sixth.id = "custom-6"
check(lib.save(sixth) == .tooMany, "a sixth is refused")
if case .failure(.tooMany) = lib.newTheme(copying: s, name: "x", id: "custom-7") { check(true, "New theme refused at five") } else { check(false, "New theme refused at five") }
check(lib.logName(lib.custom[1]) == "custom 2" && lib.logName(ThemeCatalog.daylight) == "daylight", "log names: ready-made id or custom n (never the user's name)")
lib.chosenID = "custom-a"
check(lib.delete(id: "custom-a", night: false) == .inUse, "the theme in use cannot be deleted")
check(lib.delete(id: "custom-a", night: true) == .inUse, "nor while Night shows it will come back")
check(lib.delete(id: "night", night: false) == .readyMade && lib.delete(id: "standard", night: false) == .readyMade, "ready-made cannot be deleted")
check(lib.delete(id: "custom-2", night: false) == nil && lib.custom.count == 4, "another of the user's own is deleted")

// JSON round trip, and a damaged store
let back = ThemeLibrary.decoded(lib.encoded())
check(back == lib, "library JSON round trip")
check(ThemeLibrary.decoded("not json") == ThemeLibrary() && ThemeLibrary.decoded(nil) == ThemeLibrary(), "a damaged store starts from Standard")
var gone = ThemeLibrary(); gone.chosenID = "custom-deleted"
check(gone.chosen.id == "standard", "a chosen theme that has gone falls back to Standard")

// Night mapping (night mode = Night in use)
let m1 = ThemeNight.migrated(storedNightMode: true, library: nil)
check(m1.night && m1.library.inUse(night: m1.night).id == "night" && m1.library.chosenID == "standard", "old night mode on -> Night, Standard kept for off")
let m2 = ThemeNight.migrated(storedNightMode: false, library: nil)
check(!m2.night && m2.library.inUse(night: false).id == "standard", "old night mode off -> Standard")
var l2 = ThemeLibrary(); l2.chosenID = "daylight"
let c1 = ThemeNight.choose("night", in: l2)
check(c1.night && c1.library.chosenID == "daylight", "choosing Night keeps the last non-Night theme")
check(ThemeNight.toggled(night: true) == false && c1.library.inUse(night: false).id == "daylight", "⋯ hold from Night goes back to Daylight")
let c2 = ThemeNight.choose("highContrast", in: l2)
check(!c2.night && c2.library.chosenID == "highContrast", "choosing another theme turns Night off")
check(ThemeNight.choose("custom-missing", in: l2).library.chosenID == "daylight", "an unknown theme changes nothing but Night")

// Configuration carry-over
let o1 = ThemeCarry.load(configNight: true, carried: nil, night: false, library: l2)
check(o1.night && o1.changed && o1.chosenID == "daylight", "Stars (night) -> Night, said in the message")
let o2 = ThemeCarry.load(configNight: false, carried: nil, night: true, library: l2)
check(!o2.night && o2.chosenID == "daylight" && o2.changed, "an older day configuration -> back to the theme before Night")
let o3 = ThemeCarry.load(configNight: false, carried: ThemeCatalog.highContrast, night: false, library: l2)
check(o3.chosenID == "highContrast" && o3.changed, "a configuration carrying High contrast switches to it")
let o4 = ThemeCarry.load(configNight: false, carried: ThemeCatalog.daylight, night: false, library: l2)
check(!o4.changed, "the same theme: no change, no message")
var ghost = mine; ghost.id = "custom-ghost"
check(ThemeCarry.load(configNight: false, carried: ghost, night: false, library: l2).chosenID == "daylight", "a carried theme deleted since is ignored")
check(ThemeCarry.load(configNight: false, carried: ThemeCatalog.night, night: false, library: l2).night == false, "carried Night is ignored; the configuration's night mode decides")

// "Good" (operator 2026-12-30: the Scope / No scope part that is on outlined in green; a level reading)
check(ThemeGood.color(ThemeCatalog.standard).hex == "#30D158", "good: green on Standard")
check(ThemeGood.color(ThemeCatalog.highContrast).hex == "#30D158", "good: green on High contrast")
check(ThemeGood.color(ThemeCatalog.daylight).hex == "#1E7B34", "good: darker green on Daylight")
check(ThemeGood.color(ThemeCatalog.night) == ThemeCatalog.night.roles.on, "good: Night uses its On colour (no green under the red filter)")
for t in ThemeCatalog.readyMade {
    let g = ThemeGood.color(t)
    let worst = min(ThemeColor.contrast(g, t.roles.panel), ThemeColor.contrast(g, t.roles.background))
    check(worst >= ThemeGood.minimum, "good: \(t.id) \(g.hex) stands out \((worst * 10).rounded(.down) / 10):1 (needs 3)")
}
var greenTheme = ThemeCatalog.standard; greenTheme.id = "custom-green"; greenTheme.roles.panel = ThemeColor("#30C050")
check(ThemeGood.color(greenTheme) == greenTheme.roles.on, "good: a green panel falls back to the theme's On colour")

print(failures == 0 ? "ThemesCheck: all passed" : "ThemesCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
