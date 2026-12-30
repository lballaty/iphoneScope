//
// File: DigiScope/Themes.swift
// Description: Colour themes (Design/Themes.md, the same as Android's): the roles a theme sets, the four ready-made
//              themes (Standard, High contrast, Daylight, Night), up to five of the user's own, the readability guard
//              (WCAG contrast, 4.5:1 for every pair the design names), which theme is in use (Night is the old night
//              mode: on = Night, off = the last non-Night theme), and what loading a configuration does to the theme.
//              Plain data (JSON) and Foundation only, so Tools/Themes/ThemesCheck checks it on a Mac. Applying a theme
//              to the screens is ThemeStore.swift; the Appearance screen is AppearanceView.swift.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): Night dim text #E0564A; the guard covers every text pair the screens draw (eleven);
//               ink on a filled role (black or white); chips over the picture (ThemeLook.chipOpacity)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): ThemeGood (the green outline of the Scope / No scope part that is on, and a level reading)
//

import Foundation

/// An sRGB colour as #RRGGBB.
struct ThemeColor: Codable, Equatable, Hashable {
    var hex: String

    init(_ hex: String) { self.hex = Self.normalized(hex) ?? "#000000" }

    static func normalized(_ text: String) -> String? {
        var s = text.trimmingCharacters(in: .whitespaces).uppercased()
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, UInt32(s, radix: 16) != nil else { return nil }
        return "#" + s
    }

    /// 0...1 per channel.
    var rgb: (r: Double, g: Double, b: Double) {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    init(r: Double, g: Double, b: Double) {
        func c(_ x: Double) -> Int { Int((max(0, min(1, x)) * 255).rounded()) }
        hex = String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }

    /// WCAG 2 relative luminance.
    var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (r, g, b) = rgb
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// WCAG contrast ratio (1...21).
    static func contrast(_ a: ThemeColor, _ b: ThemeColor) -> Double {
        let la = a.luminance, lb = b.luminance
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static let black = ThemeColor("#000000")
    static let white = ThemeColor("#FFFFFF")

    /// The text drawn on a filled role colour (the "AF LOCK" chip on On, a chosen chip on Action, a warning badge on
    /// Warning): black or white, whichever reads better. Any colour reaches at least 4.58:1 with one of them.
    static func ink(on fill: ThemeColor) -> ThemeColor {
        contrast(black, fill) >= contrast(white, fill) ? black : white
    }

    /// `self` drawn at `alpha` over `under` (sRGB blend, as the screen draws it).
    func blended(alpha: Double, over under: ThemeColor) -> ThemeColor {
        let a = rgb, u = under.rgb
        return ThemeColor(r: a.r * alpha + u.r * (1 - alpha), g: a.g * alpha + u.g * (1 - alpha),
                          b: a.b * alpha + u.b * (1 - alpha))
    }
}

/// How the screens draw the roles where it matters for reading (ThemeStore.swift draws, ThemesCheck checks).
enum ThemeLook {
    /// Chips, labels and badges over the live picture or a photo: the Panel colour at this opacity, with Text on it,
    /// so the picture shows through a little but the text reads whatever the picture is (checked over black and white:
    /// at 0.8 Night's red text on a chip over a white sky was 3.5:1, at 0.9 it is 4.9:1).
    static let chipOpacity = 0.9
}

/// What a theme sets (Design/Themes.md, "Roles").
struct ThemeRoles: Codable, Equatable {
    var background: ThemeColor
    var panel: ThemeColor
    var text: ThemeColor
    var dimText: ThemeColor
    var action: ThemeColor
    var on: ThemeColor
    var warning: ThemeColor
    var error: ThemeColor

    enum Role: String, CaseIterable, Codable {
        case background, panel, text, dimText, action, on, warning, error
    }

    subscript(role: Role) -> ThemeColor {
        get {
            switch role {
            case .background: return background
            case .panel: return panel
            case .text: return text
            case .dimText: return dimText
            case .action: return action
            case .on: return on
            case .warning: return warning
            case .error: return error
            }
        }
        set {
            switch role {
            case .background: background = newValue
            case .panel: panel = newValue
            case .text: text = newValue
            case .dimText: dimText = newValue
            case .action: action = newValue
            case .on: on = newValue
            case .warning: warning = newValue
            case .error: error = newValue
            }
        }
    }
}

/// A theme: a ready-made one (fixed id) or one of the user's own ("custom-…").
struct ThemeDefinition: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var roles: ThemeRoles
    /// 100, 115 or 130 (%).
    var textSize: Int
    /// High contrast: bold text and outlined actions.
    var bold: Bool = false

    static let textSizes = [100, 115, 130]

    var isReadyMade: Bool { ThemeCatalog.readyMade.contains { $0.id == id } }
    var isNight: Bool { id == ThemeCatalog.nightID }
    /// A light background (Daylight): the screens use the light appearance.
    var isLight: Bool { roles.background.luminance > 0.5 }

    /// For the log: the ready-made name, or "custom n" (never the user's own name).
    func logName(customIndex: Int?) -> String {
        isReadyMade ? id : "custom \((customIndex ?? 0) + 1)"
    }
}

enum ThemeCatalog {
    static let standardID = "standard"
    static let highContrastID = "highContrast"
    static let daylightID = "daylight"
    static let nightID = "night"
    /// At most this many of the user's own.
    static let maxCustom = 5

    static let standard = ThemeDefinition(
        id: standardID, name: "Standard",
        roles: ThemeRoles(background: ThemeColor("#000000"), panel: ThemeColor("#1C1C1E"), text: ThemeColor("#FFFFFF"),
                          dimText: ThemeColor("#B8B8C0"), action: ThemeColor("#7CB4FF"), on: ThemeColor("#FFCC00"),
                          warning: ThemeColor("#FF9F0A"), error: ThemeColor("#FF6961")),
        textSize: 100)
    static let highContrast = ThemeDefinition(
        id: highContrastID, name: "High contrast",
        roles: ThemeRoles(background: ThemeColor("#000000"), panel: ThemeColor("#000000"), text: ThemeColor("#FFFFFF"),
                          dimText: ThemeColor("#FFFFFF"), action: ThemeColor("#FFFFFF"), on: ThemeColor("#FFE000"),
                          warning: ThemeColor("#FF9F0A"), error: ThemeColor("#FF6961")),
        textSize: 115, bold: true)
    static let daylight = ThemeDefinition(
        id: daylightID, name: "Daylight",
        roles: ThemeRoles(background: ThemeColor("#F2F2F7"), panel: ThemeColor("#FFFFFF"), text: ThemeColor("#000000"),
                          dimText: ThemeColor("#3A3A3C"), action: ThemeColor("#0040C0"), on: ThemeColor("#B85C00"),
                          warning: ThemeColor("#A04000"), error: ThemeColor("#C00000")),
        textSize: 100)
    /// Red on black. On the screens these are the roles under the red night filter (Overlays.swift .nightMode), which
    /// tints the controls and the screen only, never the saved photos. Panel: black (the design names none). Dim text
    /// #E0564A (5.5:1 on black; the first design's #A02018 was 2.7:1, lead's decision 2026-12-25).
    static let night = ThemeDefinition(
        id: nightID, name: "Night",
        roles: ThemeRoles(background: ThemeColor("#000000"), panel: ThemeColor("#000000"), text: ThemeColor("#FF3B30"),
                          dimText: ThemeColor("#E0564A"), action: ThemeColor("#FF453A"), on: ThemeColor("#FF6A50"),
                          warning: ThemeColor("#FF453A"), error: ThemeColor("#FF453A")),
        textSize: 100)

    static let readyMade = [standard, highContrast, daylight, night]

    static func readyMade(id: String) -> ThemeDefinition? { readyMade.first { $0.id == id } }
}

/// "Good": the outline of the part of a two-way choice that is on (Scope / No scope, operator 2026-12-30: "highlight
/// the outline of the button that is on with a green line so it is clear that one is active") and a level reading (the
/// level line and the front/back tilt within 1°). Worked out from the theme, the same on Android (Themes.kt): green on a
/// dark theme, a darker green on a light one, and the theme's On colour in Night (green would turn dark under the red
/// night filter) or wherever the green would not stand out (under 3:1, WCAG's minimum for a control's outline, against
/// the theme's panel or background, e.g. a user's own green theme).
enum ThemeGood {
    static let onDark = ThemeColor("#30D158")
    static let onLight = ThemeColor("#1E7B34")
    /// WCAG 2.1 1.4.11: a control's outline or a graphic must reach 3:1 against what is next to it.
    static let minimum = 3.0

    static func color(_ theme: ThemeDefinition) -> ThemeColor {
        let r = theme.roles
        if theme.isNight { return r.on }
        let green = theme.isLight ? onLight : onDark
        let stands = ThemeColor.contrast(green, r.panel) >= minimum && ThemeColor.contrast(green, r.background) >= minimum
        return stands ? green : r.on
    }
}

/// The readability guard: every pair the screens draw as text must reach 4.5:1 (WCAG AA). The design's five pairs, and
/// (since every screen follows the theme, 2026-12-25) the others the screens use: dim text, action, warning and error
/// on the background (sheet footers, the remote, the review grid) and warning and error on panels. On is drawn as
/// text only on panels; elsewhere it is a fill with black or white text (ThemeColor.ink) or a frame.
enum ThemeGuard {
    static let minimum = 4.5

    enum Pair: String, CaseIterable, Codable {
        case textOnBackground, textOnPanel, actionOnPanel, onOnPanel, dimTextOnPanel
        case dimTextOnBackground, actionOnBackground, warningOnBackground, warningOnPanel, errorOnBackground, errorOnPanel

        var roles: (ThemeRoles.Role, ThemeRoles.Role) {
            switch self {
            case .textOnBackground: return (.text, .background)
            case .textOnPanel: return (.text, .panel)
            case .actionOnPanel: return (.action, .panel)
            case .onOnPanel: return (.on, .panel)
            case .dimTextOnPanel: return (.dimText, .panel)
            case .dimTextOnBackground: return (.dimText, .background)
            case .actionOnBackground: return (.action, .background)
            case .warningOnBackground: return (.warning, .background)
            case .warningOnPanel: return (.warning, .panel)
            case .errorOnBackground: return (.error, .background)
            case .errorOnPanel: return (.error, .panel)
            }
        }

        /// English, for the log ("Action on panel").
        var english: String {
            switch self {
            case .textOnBackground: return "Text on background"
            case .textOnPanel: return "Text on panel"
            case .actionOnPanel: return "Action on panel"
            case .onOnPanel: return "On on panel"
            case .dimTextOnPanel: return "Dim text on panel"
            case .dimTextOnBackground: return "Dim text on background"
            case .actionOnBackground: return "Action on background"
            case .warningOnBackground: return "Warning on background"
            case .warningOnPanel: return "Warning on panel"
            case .errorOnBackground: return "Error on background"
            case .errorOnPanel: return "Error on panel"
            }
        }
    }

    struct Result: Equatable {
        let pair: Pair
        /// Rounded down to one decimal, so "4.5" is never shown for a failing 4.46.
        let ratio: Double
        var passes: Bool { ratio >= ThemeGuard.minimum }
    }

    static func results(_ r: ThemeRoles) -> [Result] {
        Pair.allCases.map { pair in
            let (a, b) = pair.roles
            let ratio = ThemeColor.contrast(r[a], r[b])
            return Result(pair: pair, ratio: (ratio * 10).rounded(.down) / 10)
        }
    }

    /// The pairs below 4.5:1 (empty: the theme may be saved).
    static func failures(_ r: ThemeRoles) -> [Result] { results(r).filter { !$0.passes } }

    /// "Action on panel 3.1:1 — needs 4.5", in English (the log; the screen builds its own translated line).
    static func englishRefusal(_ f: Result) -> String {
        String(format: "%@ %.1f:1 — needs 4.5", f.pair.english, f.ratio)
    }
}

/// The user's own themes and the choice, as stored on the device (not in photos).
struct ThemeLibrary: Codable, Equatable {
    var custom: [ThemeDefinition] = []
    /// The theme in use when Night is off (never Night itself).
    var chosenID: String = ThemeCatalog.standardID

    static let storageKey = "themes.v1"

    var all: [ThemeDefinition] { ThemeCatalog.readyMade + custom }

    func theme(id: String) -> ThemeDefinition? { all.first { $0.id == id } }

    /// The theme in use when Night is off (Standard when the stored one has gone).
    var chosen: ThemeDefinition {
        guard let t = theme(id: chosenID), !t.isNight else { return ThemeCatalog.standard }
        return t
    }

    /// Night on: Night; off: the chosen theme.
    func inUse(night: Bool) -> ThemeDefinition { night ? ThemeCatalog.night : chosen }

    func customIndex(_ id: String) -> Int? { custom.firstIndex { $0.id == id } }

    func logName(_ t: ThemeDefinition) -> String { t.logName(customIndex: customIndex(t.id)) }

    enum Problem: Error, Equatable {
        case tooMany
        case unreadable([ThemeGuard.Result])
        case inUse
        case readyMade
        case emptyName
    }

    /// A new theme copying `source` (the chosen one); nil with .tooMany at five.
    func newTheme(copying source: ThemeDefinition, name: String, id: String) -> Result<ThemeDefinition, Problem> {
        guard custom.count < ThemeCatalog.maxCustom else { return .failure(.tooMany) }
        var t = source
        t.id = id
        t.name = name
        return .success(t)
    }

    /// Saves a new or changed theme of the user's own; refuses an unreadable one or a sixth.
    mutating func save(_ t: ThemeDefinition) -> Problem? {
        guard !t.isReadyMade else { return .readyMade }
        guard !t.name.trimmingCharacters(in: .whitespaces).isEmpty else { return .emptyName }
        let bad = ThemeGuard.failures(t.roles)
        guard bad.isEmpty else { return .unreadable(bad) }
        if let i = customIndex(t.id) {
            custom[i] = t
        } else {
            guard custom.count < ThemeCatalog.maxCustom else { return .tooMany }
            custom.append(t)
        }
        return nil
    }

    /// Deletes one of the user's own; never a ready-made one or the one in use.
    mutating func delete(id: String, night: Bool) -> Problem? {
        guard ThemeCatalog.readyMade(id: id) == nil else { return .readyMade }
        guard inUse(night: night).id != id, chosenID != id else { return .inUse }
        custom.removeAll { $0.id == id }
        return nil
    }

    func encoded() -> String { (try? String(data: JSONEncoder().encode(self), encoding: .utf8) ?? "") ?? "" }

    static func decoded(_ text: String?) -> ThemeLibrary {
        guard let data = text?.data(using: .utf8),
              var lib = try? JSONDecoder().decode(ThemeLibrary.self, from: data) else { return ThemeLibrary() }
        lib.custom = Array(lib.custom.filter { !$0.isReadyMade }.prefix(ThemeCatalog.maxCustom))
        return lib
    }
}

/// Night is the old night mode (Design/Themes.md: it replaces the separate switch). The stored night-mode setting,
/// configurations' night mode, the remote command and the "night mode on/off" logs stay as they were and mean "Night
/// in use"; the theme stored for Night off is the last non-Night theme. These rules say what each change does.
enum ThemeNight {
    /// What an install from before themes starts with: Night if night mode was on, otherwise Standard.
    static func migrated(storedNightMode: Bool, library: ThemeLibrary?) -> (night: Bool, library: ThemeLibrary) {
        (storedNightMode, library ?? ThemeLibrary())
    }

    /// Choosing a theme in Appearance: Night turns night mode on (the chosen theme is kept for later); any other
    /// theme becomes the chosen one and turns night mode off.
    static func choose(_ id: String, in lib: ThemeLibrary) -> (night: Bool, library: ThemeLibrary) {
        var lib = lib
        if id == ThemeCatalog.nightID { return (true, lib) }
        if lib.theme(id: id) != nil { lib.chosenID = id }
        return (false, lib)
    }

    /// The hold on ⋯: Night ↔ the last non-Night theme.
    static func toggled(night: Bool) -> Bool { !night }
}

/// A configuration can carry a theme ("Appearance"). Loading one: its night mode on → Night (as night mode did); off →
/// the theme it carries, or (older configurations, none carried) the theme in use before Night.
enum ThemeCarry {
    struct Outcome: Equatable {
        let night: Bool
        /// The chosen theme after loading (unchanged when nil was carried or it no longer exists).
        let chosenID: String
        /// The theme in use changed (the message says so).
        let changed: Bool
    }

    static func load(configNight: Bool, carried: ThemeDefinition?, night: Bool, library: ThemeLibrary) -> Outcome {
        let before = library.inUse(night: night).id
        var chosen = library.chosenID
        if let carried, !carried.isNight, library.theme(id: carried.id) != nil { chosen = carried.id }
        var after = library
        after.chosenID = chosen
        let now = after.inUse(night: configNight).id
        return Outcome(night: configNight, chosenID: chosen, changed: now != before)
    }
}
