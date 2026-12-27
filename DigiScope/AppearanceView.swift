//
// File: DigiScope/AppearanceView.swift
// Description: ⋯ → Appearance (Design/Themes.md): the themes, ready-made first (Standard, High contrast, Daylight,
//              Night), tap to use, the change is immediate; New theme (copies the one in use), up to five of your own;
//              rename / change, duplicate, delete (with a confirmation; not the one in use). The editor: name, each
//              role's colour (a colour wheel and a few suggested swatches), the text size, a live preview of a control
//              panel and a menu, and the readability guard: every pair's contrast shown, Save refused below 4.5:1 with
//              the pair named ("Action on panel 3.1:1 — needs 4.5"). The same sheet on the camera phone and the remote
//              (the remote sends the choice to the camera phone, whose theme both follow).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the sheet and editor in the theme in use; the guard's six added pairs named
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//               a refused Save scrolls the editor to its reason
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): the theme editor page-sized on the iPad (roomySheet)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): AppearanceSheet Equatable (presented with .equatable()), redraw self-check APPEARANCE_SHEET_REDRAWS
//

import SwiftUI
import UIKit

extension ThemeRoles.Role {
    var shownName: LocalizedStringResource {
        switch self {
        case .background: return LocalizedStringResource("Background", comment: "Theme colour role")
        case .panel: return LocalizedStringResource("Panel", comment: "Theme colour role: control panel, sheets, cards")
        case .text: return LocalizedStringResource("Text", comment: "Theme colour role")
        case .dimText: return LocalizedStringResource("Dim text", comment: "Theme colour role: secondary text")
        case .action: return LocalizedStringResource("Action", comment: "Theme colour role: things you tap")
        case .on: return LocalizedStringResource("On", comment: "Theme colour role: on, locked, selected")
        case .warning: return LocalizedStringResource("Warning", comment: "Theme colour role")
        case .error: return LocalizedStringResource("Error", comment: "Theme colour role")
        }
    }

    /// A few suggested swatches per role (the colour wheel offers any other).
    var suggestions: [String] {
        switch self {
        case .background: return ["#000000", "#101418", "#F2F2F7", "#FFFFFF"]
        case .panel: return ["#1C1C1E", "#000000", "#2C2C2E", "#FFFFFF"]
        case .text: return ["#FFFFFF", "#E8E8EE", "#000000", "#FFE8C0"]
        case .dimText: return ["#B8B8C0", "#9A9AA2", "#3A3A3C", "#D0C0A0"]
        case .action: return ["#7CB4FF", "#5AC8FA", "#64D2FF", "#0040C0"]
        case .on: return ["#FFCC00", "#FFE000", "#30D158", "#B85C00"]
        case .warning: return ["#FF9F0A", "#FFB340", "#A04000"]
        case .error: return ["#FF6961", "#FF453A", "#C00000"]
        }
    }
}

extension ThemeGuard.Pair {
    var shownName: LocalizedStringResource {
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

extension ThemeGuard.Result {
    /// "3.1:1" in the phone's number format.
    var ratioText: String { "\(ratio.formatted(.number.precision(.fractionLength(1)))):1" }
}

/// Equatable (presented with .equatable()): drawn again only when night or the phone changes, or its own store and
/// state do. The screens around it redraw with every live picture and camera state packet, and a view holding a
/// closure is drawn again each time: each row's context menu was rebuilt while open (the Repeat sheet's cause, build
/// 10 regression run 2; StableMenu.swift). `choose` is not compared: it calls into the same store or link every time.
struct AppearanceSheet: View, Equatable {
    static func == (a: Self, b: Self) -> Bool {
        !StableMenu<EmptyView>.unstable && a.night == b.night && a.phone == b.phone
    }

    /// Night is in use (night mode on).
    let night: Bool
    /// "camera phone" or "remote", for the log.
    let phone: String
    /// Use this theme (the screen passes it on: camera phone to its store and night mode, remote to the camera phone).
    let choose: (ThemeDefinition) -> Void
    @ObservedObject private var store = ThemeStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.justScopeTheme) private var theme
    @State private var editing: ThemeDefinition?
    @State private var deleting: ThemeDefinition?
    @State private var notice: LocalizedStringResource?
    /// Redraw self-check (StableMenu.swift SheetRedrawMeter).
    @State private var redraws = SheetRedrawMeter(name: "Appearance sheet", code: "APPEARANCE_SHEET_REDRAWS")

    private var inUseID: String { night ? ThemeCatalog.nightID : store.applied.id }

    var body: some View {
        // Self-check: every drawing, with what it shows (SheetRedrawMeter).
        let _ = redraws.note("\(night)|\(phone)|\(inUseID)|\(store.library.all.map(\.id))|\(editing?.id ?? "")|\(deleting?.id ?? "")|\(notice != nil)")
        NavigationStack {
            ThemedList {
                Section {
                    ForEach(store.library.all) { t in row(t) }
                } footer: {
                    Text("Night shows everything in red, for dark-adapted eyes. Hold ⋯ to switch Night on or off.")
                }
                Section {
                    Button("New theme", systemImage: "plus") { newTheme(copying: store.applied) }
                        .disabled(store.library.custom.count >= ThemeCatalog.maxCustom)
                        .accessibilityIdentifier("appearance.new")
                } footer: {
                    Text("Up to \(ThemeCatalog.maxCustom) of your own. A new theme starts as a copy of the one in use.")
                }
                if let notice {
                    Section { Text(notice).foregroundStyle(.themeWarning) }
                }
            }
            .navigationTitle(Text("Appearance"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("appearance.done")
                }
            }
            .sheet(item: $editing) { t in
                ThemeEditor(theme: t, isNew: store.library.theme(id: t.id) == nil) { saved in
                    if store.library.theme(id: saved.id) != nil, saved.id != inUseID, !saved.isReadyMade {
                        // A new theme is put to use once saved (the person made it to use it).
                        choose(saved)
                    }
                }
                .roomySheet()
            }
            .alert(Text("Delete this theme?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
                Button("Delete", role: .destructive) {
                    if let t = deleting, let problem = store.delete(t.id, night: night) {
                        notice = problem == .inUse ? "The theme in use can't be deleted. Choose another one first." : "Not deleted"
                    }
                    deleting = nil
                }
                Button("Cancel", role: .cancel) { deleting = nil }
            } message: {
                Text(verbatim: deleting?.name ?? "")
            }
        }
        .onAppear { CaptureDiagnostics.mark("theme: Appearance opened on the \(phone) (in use \(inUseID))") }
        .onDisappear { redraws.closed() }
    }

    private func row(_ t: ThemeDefinition) -> some View {
        Button {
            notice = nil
            choose(t)
        } label: {
            HStack(spacing: 10) {
                ThemeSwatches(theme: t)
                Text(verbatim: t.shownName).foregroundStyle(.themeText)
                Spacer(minLength: 4)
                if t.id == inUseID {
                    Image(systemName: "checkmark").font(.body.weight(.semibold)).accessibilityLabel(Text("In use"))
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("appearance.theme.\(t.id)")
        .contextMenu {
            if !t.isReadyMade {
                Button("Change…", systemImage: "pencil") { editing = t }
            }
            Button("Duplicate", systemImage: "plus.square.on.square") { newTheme(copying: t) }
                .disabled(store.library.custom.count >= ThemeCatalog.maxCustom)
            if !t.isReadyMade {
                Button("Delete…", systemImage: "trash", role: .destructive) { deleting = t }
                    .disabled(t.id == inUseID || t.id == store.library.chosenID)
            }
        }
        .swipeActions(edge: .trailing) {
            if !t.isReadyMade {
                Button("Change…") { editing = t }.tint(theme.color(.action))
            }
        }
    }

    private func newTheme(copying source: ThemeDefinition) {
        let name = String(localized: "My theme \(store.library.custom.count + 1)", comment: "Name of a new theme, numbered")
        switch store.library.newTheme(copying: source.isNight ? ThemeCatalog.standard : source, name: name,
                                      id: "custom-\(UUID().uuidString.prefix(8))") {
        case .success(var t):
            t.bold = source.bold
            editing = t
        case .failure:
            notice = "You have five of your own. Delete one first."
        }
    }
}

/// Four small squares: background, panel, action, on.
struct ThemeSwatches: View {
    let theme: ThemeDefinition
    var body: some View {
        HStack(spacing: 2) {
            ForEach([ThemeRoles.Role.background, .panel, .action, .on], id: \.self) { r in
                RoundedRectangle(cornerRadius: 3).fill(theme.roles[r].color)
                    .frame(width: 12, height: 22)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(.themeDim.opacity(0.6), lineWidth: 0.5))
            }
        }
        .accessibilityHidden(true)
    }
}

struct ThemeEditor: View {
    @State var theme: ThemeDefinition
    let isNew: Bool
    let saved: (ThemeDefinition) -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = ThemeStore.shared
    @State private var refusal: [ThemeGuard.Result] = []
    @State private var problem: LocalizedStringResource?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ThemedForm {
                Section {
                    TextField("Name", text: $theme.name).accessibilityIdentifier("theme.name")
                    Picker("Text size", selection: $theme.textSize) {
                        ForEach(ThemeDefinition.textSizes, id: \.self) { Text(verbatim: "\($0) %").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Preview") { ThemePreview(theme: theme) }
                Section {
                    ForEach(ThemeRoles.Role.allCases, id: \.self) { role in roleRow(role) }
                } header: {
                    Text("Colours")
                }
                Section {
                    ForEach(ThemeGuard.results(theme.roles), id: \.pair) { r in
                        HStack {
                            Image(systemName: r.passes ? "checkmark.circle" : "xmark.octagon")
                                .foregroundStyle(r.passes ? .themeText : .themeError)
                                .accessibilityHidden(true)
                            Text(r.pair.shownName)
                            Spacer(minLength: 4)
                            Text(verbatim: r.ratioText).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("theme.contrast.\(r.pair.rawValue)")
                    }
                } header: {
                    Text("Readability")
                } footer: {
                    Text("Each pair needs a contrast of at least 4.5:1 to save.")
                }
                if let problem {
                    Section { Text(problem).foregroundStyle(.themeError).accessibilityIdentifier("theme.refused") }
                        .id("theme.refused")
                }
            }
            // A refused Save says why at the end of a long form: scrolled to, or the person saw nothing happen (iPhone 12
            // device run 2026-12-26: "theme.refused" logged, the text below the fold and not on screen).
            .onChange(of: problem != nil) { _, refused in
                if refused { withAnimation { proxy.scrollTo("theme.refused", anchor: .bottom) } }
            }
            }
            .navigationTitle(isNew ? Text("New theme") : Text("Change theme"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.accessibilityIdentifier("theme.save")
                }
            }
        }
    }

    private func roleRow(_ role: ThemeRoles.Role) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ColorPicker(selection: Binding(get: { theme.roles[role].color }, set: { c in
                let ui = UIColor(c)
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                ui.getRed(&r, green: &g, blue: &b, alpha: &a)
                theme.roles[role] = ThemeColor(r: Double(r), g: Double(g), b: Double(b))
                problem = nil
            }), supportsOpacity: false) {
                HStack {
                    Text(role.shownName)
                    Spacer(minLength: 4)
                    Text(verbatim: theme.roles[role].hex).font(.caption.monospaced()).foregroundStyle(.themeDim)
                }
            }
            HStack(spacing: 8) {
                ForEach(role.suggestions, id: \.self) { hex in
                    Button {
                        theme.roles[role] = ThemeColor(hex)
                        problem = nil
                    } label: {
                        Circle().fill(ThemeColor(hex).color).frame(width: 26, height: 26)
                            .overlay(Circle().stroke(theme.roles[role].hex == hex ? .themeText : .themeDim,
                                                     lineWidth: theme.roles[role].hex == hex ? 2.5 : 0.5))
                            .frame(minWidth: 44, minHeight: 36)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text(verbatim: hex))
                }
            }
        }
    }

    private func save() {
        switch store.save(theme) {
        case nil:
            saved(theme)
            dismiss()
        case .unreadable(let bad)?:
            let first = bad[0]
            problem = "\(String(localized: first.pair.shownName)) \(first.ratioText) — needs 4.5"
        case .tooMany?:
            problem = "You have five of your own. Delete one first."
        case .emptyName?:
            problem = "Give the theme a name."
        case .inUse?, .readyMade?:
            problem = "Ready-made themes can't be changed. Duplicate one to change it."
        }
    }
}

/// A live preview: a small control panel and a menu in the theme's colours.
struct ThemePreview: View {
    let theme: ThemeDefinition
    var body: some View {
        let r = theme.roles
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Focus").font(.subheadline.weight(.semibold)).foregroundStyle(r.text.color)
                Text(verbatim: "AF LOCK").font(.caption.weight(.bold)).foregroundStyle(ThemeColor.ink(on: r.on).color)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(r.on.color, in: RoundedRectangle(cornerRadius: 4))
                Spacer(minLength: 4)
                Text("Auto").font(.subheadline.weight(.semibold)).foregroundStyle(r.action.color)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .overlay(Capsule().stroke(r.action.color, lineWidth: theme.bold ? 1.5 : 0))
            }
            Text("Tap the picture to focus.").font(.caption).foregroundStyle(r.dimText.color)
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    Text("Grid")
                    Text("Exposure warnings")
                    Text("Night mode (red)")
                }
                .font(.subheadline).foregroundStyle(r.action.color)
                .padding(.vertical, 6).padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    Text("Battery 12%").font(.caption).foregroundStyle(r.warning.color)
                    Text("Save failed").font(.caption).foregroundStyle(r.error.color)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
            }
            .background(r.panel.color, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(r.text.color.opacity(theme.bold ? 1 : 0.15), lineWidth: 1))
        }
        .padding(10)
        .background(r.background.color, in: RoundedRectangle(cornerRadius: 12))
        .dynamicTypeSize(theme.typeSizes)
        .environment(\.legibilityWeight, theme.bold ? .bold : nil)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("theme.preview")
    }
}
