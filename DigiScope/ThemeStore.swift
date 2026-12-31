//
// File: DigiScope/ThemeStore.swift
// Description: The theme in use on this device (Design/Themes.md; rules in Themes.swift): the user's own themes and the
//              chosen one, stored on the device (UserDefaults "themes.v1", not in photos); the camera phone's theme
//              while this phone is its connected remote (the remote follows it); and applying it. The Action colour
//              replaces the fixed accent everywhere: SwiftUI's tint at the root, and UIKit's tint (UIView/UIWindow
//              appearance for new views and every open window's tintColor, re-applied on each change, so menus, top-bar
//              buttons and segments follow). Text size, bold (High contrast), the light appearance (Daylight) and the
//              screens' background come from the theme too. Night is drawn by the red night filter (Overlays.swift),
//              over the controls and the screen only; the live picture and saved photos are never tinted otherwise.
//              Logs: theme.chosen, theme.saved, theme.refused, theme.deleted, theme.applied.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): every role as a style for every screen (ThemeStyle: .themeText, .themeDim,
//               .themePanel, .themeOn, .themeInk(on:), .themeChip …), ThemedForm / ThemedList for sheets
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): .themeGood (ThemeGood: the Scope / No scope outline, a level reading)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 stale lists): ThemedForm / ThemedList keep their content as a view built in the caller's body
//

import SwiftUI
import UIKit

extension ThemeColor {
    var color: Color { let c = rgb; return Color(red: c.r, green: c.g, blue: c.b) }
    var uiColor: UIColor { let c = rgb; return UIColor(red: c.r, green: c.g, blue: c.b, alpha: 1) }
}

extension ThemeDefinition {
    /// The text size as a Dynamic Type floor (100 %: the phone's own setting; 115 %, 130 %: at least that).
    var typeSizes: ClosedRange<DynamicTypeSize> {
        switch textSize {
        case 130...: return .xxLarge ... .accessibility5
        case 115...: return .xLarge ... .accessibility5
        default: return .xSmall ... .accessibility5
        }
    }

    /// The name on screen: ready-made ones in the phone's language, the user's own as typed.
    var shownName: String {
        switch id {
        case ThemeCatalog.standardID: return String(localized: "Standard", comment: "Theme name")
        case ThemeCatalog.highContrastID: return String(localized: "High contrast", comment: "Theme name")
        case ThemeCatalog.daylightID: return String(localized: "Daylight", comment: "Theme name")
        case ThemeCatalog.nightID: return String(localized: "Night", comment: "Theme name: red on black, for astronomy")
        default: return name
        }
    }
}

@MainActor
final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published private(set) var library: ThemeLibrary {
        didSet { Self.setChosenNow(library.chosen) }
    }

    /// The chosen theme (Night off), readable from any thread: the camera's state for the remote and a saved
    /// configuration's "Appearance" are built where the camera model runs, not always on the main thread.
    nonisolated static var chosenNow: ThemeDefinition {
        chosenLock.lock()
        defer { chosenLock.unlock() }
        return chosenCache
    }
    private nonisolated static let chosenLock = NSLock()
    private nonisolated(unsafe) static var chosenCache = ThemeCatalog.standard
    private nonisolated static func setChosenNow(_ t: ThemeDefinition) {
        chosenLock.lock()
        chosenCache = t
        chosenLock.unlock()
    }

    /// Runs `body` on the store when called on the main thread (always, for commands from the screens and the link);
    /// elsewhere logs an error and returns nil, never crashing a capture.
    nonisolated static func onMain<T>(_ what: String, _ body: @MainActor () -> T) -> T? {
        guard Thread.isMainThread else {
            CaptureDiagnostics.mark("theme ERROR: \(what) asked off the main thread – theme left as it was", level: .error)
            return nil
        }
        return MainActor.assumeIsolated(body)
    }
    /// The camera phone's theme (Night off) while this phone is its connected remote; nil otherwise.
    @Published private(set) var followed: ThemeDefinition?

    /// What the screens show when Night is off.
    var applied: ThemeDefinition { followed ?? library.chosen }

    private init() {
        let stored = UserDefaults.standard.string(forKey: ThemeLibrary.storageKey)
        // Before themes: night mode on means Night in use (its own setting, unchanged); Standard for Night off.
        let migrated = ThemeNight.migrated(storedNightMode: UserDefaults.standard.bool(forKey: "nightMode"),
                                           library: stored == nil ? nil : ThemeLibrary.decoded(stored))
        library = migrated.library
        Self.setChosenNow(migrated.library.chosen)
        CaptureDiagnostics.mark("theme: \(library.logName(library.chosen)) for Night off, \(library.custom.count) of the user's own, night mode \(migrated.night ? "on (Night)" : "off")\(stored == nil ? " (first start with themes)" : "")")
    }

    private func store() { UserDefaults.standard.set(library.encoded(), forKey: ThemeLibrary.storageKey) }

    /// Appearance: use a theme. Night turns night mode on (through `setNight`, both phones); any other theme becomes the
    /// chosen one and turns night mode off.
    func choose(_ id: String, night: Bool, from: String, setNight: (Bool) -> Void) {
        let r = ThemeNight.choose(id, in: library)
        library = r.library
        store()
        let t = r.night ? ThemeCatalog.night : library.chosen
        CaptureDiagnostics.mark("theme.chosen: \(library.logName(t)) (from the \(from); night mode \(night ? "on" : "off") -> \(r.night ? "on" : "off"))")
        if r.night != night { setNight(r.night) }
        apply(reason: "chosen")
    }

    /// The camera phone takes a theme sent by its remote (RemoteCommand.setTheme): a ready-made one or one of this
    /// phone's by id, or the remote's own one added here (if readable and there is room). Returns the message.
    func adopt(_ t: ThemeDefinition, from: String) -> LocalizedStringResource? {
        if library.theme(id: t.id) == nil, !t.isReadyMade {
            if let problem = library.save(t) {
                CaptureDiagnostics.mark("theme.refused: the \(from)'s theme not added here (\(Self.problemText(problem)))", level: .warning)
                return "The camera phone could not take that theme (five of your own already, or unreadable)"
            }
            store()
            CaptureDiagnostics.mark("theme.saved: \(library.logName(t)) added from the \(from)")
        }
        library.chosenID = t.id
        store()
        CaptureDiagnostics.mark("theme.chosen: \(library.logName(library.chosen)) (from the \(from))")
        apply(reason: "chosen on the \(from)")
        return nil
    }

    /// Saves a new or changed theme of the user's own; nil when saved, else why not (the editor shows it).
    func save(_ t: ThemeDefinition) -> ThemeLibrary.Problem? {
        let problem = library.save(t)
        if let problem {
            CaptureDiagnostics.mark("theme.refused: \(library.logName(t)): \(Self.problemText(problem))", level: .warning)
            return problem
        }
        store()
        CaptureDiagnostics.mark("theme.saved: \(library.logName(t)) (\(t.textSize) %, action \(t.roles.action.hex), on \(t.roles.on.hex), background \(t.roles.background.hex))")
        if t.id == applied.id { apply(reason: "changed") }
        return nil
    }

    func delete(_ id: String, night: Bool) -> ThemeLibrary.Problem? {
        let name = library.theme(id: id).map(library.logName) ?? id
        if let problem = library.delete(id: id, night: night) {
            CaptureDiagnostics.mark("theme: delete \(name) refused: \(Self.problemText(problem))", level: .warning)
            return problem
        }
        store()
        CaptureDiagnostics.mark("theme.deleted: \(name)")
        return nil
    }

    /// A configuration's theme on loading (ThemeCarry): the chosen theme it carries, if it still exists.
    func loadCarried(_ carried: ThemeDefinition?, configNight: Bool, night: Bool) -> ThemeCarry.Outcome {
        let o = ThemeCarry.load(configNight: configNight, carried: carried, night: night, library: library)
        if o.chosenID != library.chosenID {
            library.chosenID = o.chosenID
            store()
            CaptureDiagnostics.mark("theme.chosen: \(library.logName(library.chosen)) (carried by a configuration)")
            apply(reason: "configuration")
        }
        return o
    }

    /// The remote follows the connected camera phone's theme; nil when it disconnects (or the camera phone is older).
    func follow(_ t: ThemeDefinition?) {
        guard t != followed else { return }
        followed = t
        CaptureDiagnostics.mark("theme: \(t.map { "following the camera phone's \($0.isReadyMade ? $0.id : "own theme")" } ?? "this phone's own") ")
        apply(reason: t == nil ? "camera phone's theme no longer followed" : "camera phone's theme")
    }

    /// UIKit's tint: new views (appearance) and every open window, so buttons, menus and segments drawn by UIKit
    /// take the theme's Action colour at once (the key window's tintColor included).
    func apply(reason: String) {
        let t = applied
        let action = t.roles.action.uiColor
        UIView.appearance().tintColor = action
        UIWindow.appearance().tintColor = action
        var windows = 0
        for scene in UIApplication.shared.connectedScenes {
            for w in (scene as? UIWindowScene)?.windows ?? [] {
                w.tintColor = action
                windows += 1
            }
        }
        CaptureDiagnostics.mark("theme.applied: \(library.logName(t)) (\(reason)): action \(t.roles.action.hex) on \(windows) window(s), text \(t.textSize) %\(t.bold ? ", bold" : ""), \(t.isLight ? "light" : "dark")")
    }

    static func problemText(_ p: ThemeLibrary.Problem) -> String {
        switch p {
        case .tooMany: return "five of the user's own already"
        case .unreadable(let r): return r.map(ThemeGuard.englishRefusal).joined(separator: "; ")
        case .inUse: return "in use"
        case .readyMade: return "ready-made"
        case .emptyName: return "no name"
        }
    }
}

extension EnvironmentValues {
    /// The theme the screens show (Night off; Night is the red filter over it).
    @Entry var justScopeTheme: ThemeDefinition = ThemeCatalog.standard
}

/// At the root (DigiScopeApp): the theme's Action colour as the tint, its text size and weight, and the theme in the
/// environment for the screens (background, light or dark appearance, the On colour).
struct ThemeRoot: ViewModifier {
    @ObservedObject private var store = ThemeStore.shared

    func body(content: Content) -> some View {
        let t = store.applied
        content
            .tint(t.roles.action.color)
            .dynamicTypeSize(t.typeSizes)
            .environment(\.legibilityWeight, t.bold ? .bold : nil)
            .environment(\.justScopeTheme, t)
            .onAppear { store.apply(reason: "app start") }
    }
}

extension ThemeDefinition {
    /// A role's colour, for places that need a Color (a tint, a shadow, a UIKit fill).
    func color(_ role: ThemeRoles.Role) -> Color { roles[role].color }
    /// Black or white text on a role's fill (ThemeColor.ink).
    func ink(on role: ThemeRoles.Role) -> Color { ThemeColor.ink(on: roles[role]).color }
    /// A chip over the live picture or a photo: the Panel colour at ThemeLook.chipOpacity.
    var chip: Color { roles.panel.color.opacity(ThemeLook.chipOpacity) }
}

/// Every screen's colours (Design/Themes.md roles): a role of the theme in the environment, taken when the view is
/// drawn, so a theme change (or Night, which puts the Night roles under the red filter) reaches every view at once.
/// `.foregroundStyle(.themeText)`, `.background(.themePanel)`, `.fill(.themeOn)`, `.foregroundStyle(.themeInk(on: .on))`.
/// No fixed colours on the screens (Tools/Themes/FixedColourCheck): the live picture and photos are never tinted.
struct ThemeStyle: ShapeStyle {
    enum Kind: Hashable { case role(ThemeRoles.Role), ink(ThemeRoles.Role), chip, good }
    let kind: Kind

    func resolve(in environment: EnvironmentValues) -> Color {
        let t = environment.justScopeTheme
        switch kind {
        case .role(let r): return t.color(r)
        case .ink(let r): return t.ink(on: r)
        case .chip: return t.chip
        case .good: return ThemeGood.color(t).color
        }
    }
}

extension ShapeStyle where Self == ThemeStyle {
    static var themeBackground: ThemeStyle { ThemeStyle(kind: .role(.background)) }
    static var themePanel: ThemeStyle { ThemeStyle(kind: .role(.panel)) }
    static var themeText: ThemeStyle { ThemeStyle(kind: .role(.text)) }
    static var themeDim: ThemeStyle { ThemeStyle(kind: .role(.dimText)) }
    static var themeAction: ThemeStyle { ThemeStyle(kind: .role(.action)) }
    static var themeOn: ThemeStyle { ThemeStyle(kind: .role(.on)) }
    static var themeWarning: ThemeStyle { ThemeStyle(kind: .role(.warning)) }
    static var themeError: ThemeStyle { ThemeStyle(kind: .role(.error)) }
    /// Black or white, whichever reads on that role's fill.
    static func themeInk(on role: ThemeRoles.Role) -> ThemeStyle { ThemeStyle(kind: .ink(role)) }
    /// A chip, label or badge over the live picture or a photo (Panel at ThemeLook.chipOpacity; Text on it).
    static var themeChip: ThemeStyle { ThemeStyle(kind: .chip) }
    /// Green (ThemeGood): the outline of the part of a two-way choice that is on, and a level reading.
    static var themeGood: ThemeStyle { ThemeStyle(kind: .good) }
}

extension View {
    /// The screens' appearance from the theme (instead of a fixed dark one): light for Daylight, dark otherwise.
    func themeColorScheme() -> some View { modifier(ThemeColorScheme()) }

    /// A Form or List in the theme: the Background role behind it. Its text keeps the default colour of the theme's
    /// light or dark appearance (no foregroundStyle here: on a container it would also recolour the buttons inside,
    /// which take the Action colour from the tint).
    func themedList() -> some View {
        scrollContentBackground(.hidden)
            .background(.themeBackground)
    }

    /// Rows on the theme's Panel colour (on a Section, or a Group of sections).
    func themedRows() -> some View { listRowBackground(Rectangle().fill(.themePanel)) }
}

/// A Form in the theme (sheets: Settings, Save photos on, the theme editor, diagnostics, …): Background behind, Panel
/// rows. Written like a Form: `ThemedForm { Section { … } }`.
///
/// The content is built when the wrapper is made (in the caller's body) and kept as a view, like SwiftUI's own
/// containers, not kept as a closure run in this view's body. Kept as a closure, a row shown or hidden by the caller's
/// own @State never changed on screen: the state was read inside this view's body, not the caller's, and SwiftUI judged
/// the closure unchanged (build 13 iPhone 12 run 20:23, Settings sheet: "configuration actions 0.5 s later: Portrait",
/// the screenshot showing no action rows; the Connector's "Copied", Appearance's notice and Review's Info rows had the
/// same shape). TestGuards check 12 keeps it this way.
struct ThemedForm<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        Form { Group { content }.themedRows() }.themedList()
    }
}

/// A List in the theme, the same way (content built in the caller's body, see ThemedForm).
struct ThemedList<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        List { Group { content }.themedRows() }.themedList()
    }
}

private struct ThemeColorScheme: ViewModifier {
    @Environment(\.justScopeTheme) private var theme
    func body(content: Content) -> some View { content.preferredColorScheme(theme.isLight ? .light : .dark) }
}
