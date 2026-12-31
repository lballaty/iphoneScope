//
// File: DigiScope/SetupsView.swift
// Description: The Setups button (top bar of both phones, shows the current framing) and the
//              Setups sheet: current framing and configuration, the Framings list (select,
//              new, edit, delete), the Configurations list (load, save as new, save over, rename,
//              delete) and the framing field names. The same views on the camera phone and the
//              remote: they show SetupsState and send SetupAction, so every action works from both.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-setups)
// Created: 2026-12-10
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, scope aim): Location
//              section's scope-aim status, Calibrate aim… (AimCalibrationEditor) and Clear
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): ready-made
//              configurations shown by their name in this phone's language and sorted by the names shown; commands and
//              test hooks keep the stored name
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes):
//              quick choice "Pin or unpin…" (the press-and-hold pin), tap gate after a Settings hold; theme appearance
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): every colour from the theme's roles; lists and forms in the theme
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): SetupsSheet Equatable (presented with .equatable()), redraw self-check SETTINGS_SHEET_REDRAWS
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): location mode rows (When I move, Once per session, Always precise)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): configurations under a heading per mode, the current one first; each framing's mode;
//               Calibrate aim… in Scope only (E23)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): Calibrate aim… explained in plain words, pointing to ⋯ → Calibrate scope level
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J4): each configuration's mount in its actions ("Mount: Scope", the mode's two mounts as rows)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 settings sheet fixes): sheet instance, action rows drawn/gone and a 0.5 s read-back of ⋯ logged;
//               the redraw key includes the open actions
//

import SwiftUI

/// The mounts' names on screen (J4, MountRules.swift).
extension Mount {
    var shownName: LocalizedStringResource {
        switch self {
        case .scope: return LocalizedStringResource("Mount Scope", defaultValue: "Scope", comment: "Mount of a configuration: the phone on a spotting scope or telescope")
        case .tripod: return LocalizedStringResource("Mount Tripod", defaultValue: "Tripod", comment: "Mount of a configuration: the phone on its own tripod")
        case .handheld: return LocalizedStringResource("Mount Handheld", defaultValue: "Handheld", comment: "Mount of a configuration: the phone in the hand")
        case .adapter: return LocalizedStringResource("Mount Adapter", defaultValue: "Adapter", comment: "Mount of a configuration: in an adapter on binoculars or a microscope")
        }
    }
}

/// Top-bar button: the current framing's name, or "Setups".
/// Equatable (used with .equatable()): drawn again only when what it shows changes, never on the screens' many redraws,
/// which rebuilt its open menu and cancelled the finger on a row (StableMenu.swift, 2026-12-19). The closures are not
/// compared: they call into the same camera or link every time.
struct SetupsButton: View, Equatable {
    static func == (a: Self, b: Self) -> Bool {
        !StableMenu<EmptyView>.unstable && a.state == b.state && a.maxWidth == b.maxWidth && a.timer == b.timer && a.phone == b.phone && (a.load == nil) == (b.load == nil)
    }

    let state: SetupsState?
    var maxWidth: CGFloat = 120
    /// This phone's timer, compared with the configuration's for "changed".
    var timer: Int? = nil
    /// Opens the Settings screen.
    let action: () -> Void
    /// Loads a configuration from the quick choice (nil: the button only opens the Settings screen).
    var load: ((String) -> Void)? = nil
    /// "camera phone" or "remote", for the log.
    var phone = ""
    /// Pins or unpins a configuration (name, pin); nil: no pinning from the quick choice (an older camera phone).
    var pin: ((String, Bool) -> Void)? = nil

    /// The quick choice (QuickSettings.swift); empty from an older camera phone or with nothing saved.
    private var quick: [String] { load == nil ? [] : state?.quick ?? [] }

    var body: some View {
        // All-controls device test: the quick choice and a way to choose from it (diagnostics only).
        let _ = ControlProbe.binding("Quick list", Binding(get: { quick }, set: { (_: [String]) in }))
        let _ = ControlProbe.handler("Quick setting") { (name: String) in choose(name, how: "test") }
        let _ = ControlProbe.handler("Quick pin") { (name: String) in togglePin(name, how: "test") }
        if quick.isEmpty {
            Button {
                // The release that ends a hold (which opened the list already) does not tap again.
                guard HoldCenter.shared.tapAllowed(.settings) else { return }
                action()
            } label: { label }
                .buttonStyle(.bordered)
                .accessibilityLabel("Settings: \(title)")
        } else {
            // One tap shows the top five (operator 2026-12-19: "the top 5 settings available via a quick slide out so
            // that one can choose quickly without having to scroll through the settings screen"); the menu closes on
            // a choice and covers the picture only while open.
            Menu {
                ForEach(quick, id: \.self) { name in
                    Button { choose(name, how: "menu") } label: {
                        Label {
                            // A ready-made one in this phone's language; a stored name stays the command's key.
                            Text(verbatim: state?.shownName(ofConfiguration: name) ?? name)
                        } icon: {
                            Image(systemName: icon(for: name))
                        }
                    }
                }
                // Pin or unpin from here (Design/Press-And-Hold.md: hold an item to pin it). iOS menus take no hold on
                // a row, so the same is offered as this submenu, one tap away (2026-12-25).
                if pin != nil, state?.pinned != nil {
                    Menu {
                        ForEach(quick, id: \.self) { name in
                            let on = state?.pinned?.contains(name) == true
                            Button { togglePin(name, how: "menu") } label: {
                                Label {
                                    Text(verbatim: name)
                                } icon: {
                                    Image(systemName: on ? "pin.slash" : "pin")
                                }
                            }
                            .accessibilityLabel(on ? "Unpin \(name)" : "Pin \(name)")
                        }
                    } label: {
                        Label("Pin or unpin…", systemImage: "pin")
                    }
                }
                Divider()
                Button("All settings…", systemImage: "list.bullet") {
                    CaptureDiagnostics.mark("setups: quick choice: All settings… on the \(phone)")
                    action()
                }
            } label: { label }
                .buttonStyle(.bordered)
                .accessibilityLabel("Settings: \(title)")
                .accessibilityHint("Shows the pinned and recent settings")
        }
    }

    private var label: some View {
        HStack(spacing: 4) {
            Image(systemName: "rectangle.stack")
            Text(verbatim: title)
                .lineLimit(1)
                .truncationMode(.tail)
            if state?.isChanged(timer: timer) == true {
                Circle().fill(.themeWarning).frame(width: 6, height: 6)
            }
        }
        .font(.caption.bold())
        .frame(maxWidth: maxWidth)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Pinned: a pin; the one in use: a tick; otherwise a clock (recent or from the list).
    private func icon(for name: String) -> String {
        if state?.pinned?.contains(name) == true { return "pin.fill" }
        if name == state?.selectedConfiguration { return "checkmark" }
        return "clock"
    }

    /// Pin or unpin one of the quick choice (five at most, as the Settings screen's pins); logged as hold.quickPin.
    private func togglePin(_ name: String, how: String) {
        guard let pin else { return }
        let pinned = state?.pinned ?? []
        guard let on = HoldQuickPin.change(name, pinned: pinned, max: QuickSettings.count) else {
            HoldCenter.log(.quickPin, "“\(name)” not pinned on the \(phone) (\(how)): \(pinned.count) pinned already", level: .warning)
            pin(name, true)  // the camera phone says why ("5 are pinned already") in its message
            return
        }
        HoldCenter.log(.quickPin, "“\(name)” \(on ? "pinned" : "unpinned") on the \(phone) (\(how))")
        pin(name, on)
    }

    private func choose(_ name: String, how: String) {
        let why = state?.pinned?.contains(name) == true ? "pinned" : "recent or listed"
        CaptureDiagnostics.mark("setups: quick choice: “\(name)” chosen on the \(phone) (\(why), \(how)); list [\(CaptureDiagnostics.userTextList(quick))]")
        load?(name)
    }

    /// The user's framing name as typed, or "Settings" in the phone's language (called "Setups" until 2026-12-19; the
    /// operator renamed it on screen; the code, logs and test hooks keep "setups").
    /// With no framing chosen, the configuration in use: the button then shows what a choice from its menu loaded
    /// (operator 2026-12-19: a choice from the menu looked as if nothing happened).
    private var title: String {
        state?.selectedFraming ?? state?.selectedConfiguration.map { state?.shownName(ofConfiguration: $0) ?? $0 }
            ?? String(localized: "Settings", comment: "Top-bar button: saved framings and configurations, none selected")
    }
}

/// Diagnostics only: -diagOpenSetups YES opens the sheet on launch (layout checks).
enum SetupsDiagnostics {
    static var openOnLaunch: Bool { CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagOpenSetups") }
}

/// Equatable (presented with .equatable()): drawn again only when what it shows changes. The screens around it redraw
/// with every live picture and camera state packet, and a view holding a closure is drawn again each time: the open
/// "More for configuration" menus were rebuilt while open (the Repeat sheet's cause, build 10 regression run 2;
/// StableMenu.swift). `send` is not compared: it calls into the same camera or link every time.
struct SetupsSheet: View, Equatable {
    static func == (a: Self, b: Self) -> Bool {
        !StableMenu<EmptyView>.unstable && a.state == b.state && a.nightMode == b.nightMode && a.timer == b.timer
    }

    /// nil: the camera phone runs an older version without setups.
    let state: SetupsState?
    let nightMode: Bool
    /// This phone's timer: saved with a configuration, and compared for "changed".
    var timer: Int? = nil
    let send: (SetupAction) -> Void
    // No @Environment(\.dismiss) here: it changes while the sheet is dragged or scrolled, and each change drew the whole
    // sheet again (build 13 iPhone 12 run 20:50: SETTINGS_SHEET_REDRAWS FAIL, 391 drawings in 152 s, 387 with nothing
    // changed, while the sheet's presentation was updated twice). Done reads it in its own small view.
    /// Redraw self-check (StableMenu.swift SheetRedrawMeter).
    @State private var redraws = SheetRedrawMeter(name: "Settings sheet", code: "SETTINGS_SHEET_REDRAWS")

    @State private var editing: FramingDraft?
    @State private var newConfigurationName = ""
    @State private var askingNewConfiguration = false
    @State private var renaming: String?
    @State private var renameText = ""
    @State private var confirmOverwrite: String?
    @State private var confirmDeleteConfiguration: String?
    @State private var confirmDeleteFraming: String?
    /// The configuration whose ⋯ actions are shown as rows under it (nil: none). Rows inside the sheet, not a pop-up
    /// menu: a menu in a sheet over the live picture never let the remote go idle and cancelled the finger on its row
    /// (the Repeat sheet's "Every" menu, build 10 run 8, fixed the same way in fe6f63f).
    @State private var actionsFor: String?
    /// J4: the configuration whose mount choices are shown under its "Mount:" row (rows, not a menu, as above).
    @State private var mountFor: String?
    /// This sheet view's own identity in the log: when it changes while the sheet is open, SwiftUI made a new sheet view
    /// and its @State (the open ⋯ actions) started again (build 13 run 19:13: "configuration actions shown for
    /// Portrait", then no action rows on screen).
    @State private var instance = String(UUID().uuidString.prefix(4))

    private struct ConfigurationRowID: Hashable {
        let name: String
    }

    var body: some View {
        // Self-check: every drawing, with what it shows (SheetRedrawMeter).
        let _ = redraws.note("\(String(describing: state))|\(nightMode)|\(String(describing: timer))|\(editing?.hashValue ?? 0)|\(renaming ?? "")|"
                             + "\(askingNewConfiguration)|\(confirmOverwrite ?? "")|\(confirmDeleteConfiguration ?? "")|\(confirmDeleteFraming ?? "")|"
                             + "\(actionsFor ?? "")|\(mountFor ?? "")")
        NavigationStack {
            Group {
                if let state {
                    ScrollViewReader { proxy in
                        list(state, openActions: actionsFor, openMount: mountFor)
                            .onAppear {
                                CaptureDiagnostics.mark("settings sheet: list shown (sheet \(instance))")
                                ControlProbe.handler("Scroll to configuration") { (name: String) in
                                    proxy.scrollTo(ConfigurationRowID(name: name), anchor: .center)
                                }
                            }
                    }
                } else {
                    Text("The camera phone runs an older version of justScope without saved settings. Update it to use framings and configurations.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.themeDim)
                        .padding()
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { SetupsDoneButton() }
            }
            .navigationDestination(item: $editing) { draft in
                FramingEditor(draft: draft, state: state, nightMode: nightMode) { original, framing in
                    send(.saveFraming(original: original, framing: framing))
                }
            }
        }
        .themeColorScheme()
        .nightMode(nightMode)
        .onDisappear { redraws.closed() }
        .alert("Save current settings as a new configuration", isPresented: $askingNewConfiguration) {
            TextField("Name", text: $newConfigurationName)
            Button("Save") {
                send(.saveConfigurationAsNew(name: newConfigurationName, timer: timer))
                newConfigurationName = ""
            }
            Button("Cancel", role: .cancel) { newConfigurationName = "" }
        } message: {
            Text("The selected configuration is not changed.")
        }
        .alert("Rename configuration", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Rename") {
                if let old = renaming { send(.renameConfiguration(from: old, to: renameText)) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        } message: {
            Text("Framings that use it follow the new name.")
        }
        .alert("Save the current settings into “\(confirmOverwrite.map { state?.shownName(ofConfiguration: $0) ?? $0 } ?? "")”?",
               isPresented: Binding(get: { confirmOverwrite != nil }, set: { if !$0 { confirmOverwrite = nil } })) {
            Button("Save over it", role: .destructive) {
                if let name = confirmOverwrite { send(.overwriteConfiguration(name: name, timer: timer)) }
                confirmOverwrite = nil
            }
            Button("Cancel", role: .cancel) { confirmOverwrite = nil }
        } message: {
            Text("Its saved settings are replaced by the ones in use now.")
        }
        .alert("Delete configuration “\(confirmDeleteConfiguration.map { state?.shownName(ofConfiguration: $0) ?? $0 } ?? "")”?",
               isPresented: Binding(get: { confirmDeleteConfiguration != nil }, set: { if !$0 { confirmDeleteConfiguration = nil } })) {
            Button("Delete", role: .destructive) {
                if let name = confirmDeleteConfiguration { send(.deleteConfiguration(name: name)) }
                confirmDeleteConfiguration = nil
            }
            Button("Cancel", role: .cancel) { confirmDeleteConfiguration = nil }
        } message: {
            Text("Framings that use it are kept and show it as not found.")
        }
        .alert("Delete framing “\(confirmDeleteFraming ?? "")”?",
               isPresented: Binding(get: { confirmDeleteFraming != nil }, set: { if !$0 { confirmDeleteFraming = nil } })) {
            Button("Delete", role: .destructive) {
                if let name = confirmDeleteFraming { send(.deleteFraming(name: name)) }
                confirmDeleteFraming = nil
            }
            Button("Cancel", role: .cancel) { confirmDeleteFraming = nil }
        } message: {
            Text("Its configuration is kept.")
        }
    }

    /// `openActions` and `openMount` are passed in, not only read from @State inside: ThemedList holds just its content
    /// closure, and SwiftUI compares that closure by what it captures. Capturing only `self` and `s`, it looked the same
    /// after a ⋯ tap (an @State holds a reference to its storage, not the value), so the list was not drawn again and the
    /// action rows never appeared (build 13 iPhone 12 runs 19:59 and 20:23: "configuration actions 0.5 s later:
    /// Portrait", no "action rows drawn" line, the screenshot showing ⋯ and no rows). Captured values make it differ.
    private func list(_ s: SetupsState, openActions: String?, openMount: String?) -> some View {
        ThemedList {
            let _ = (openActions, openMount)
            // This iPhone's own start-up procedure (StartupRole.swift), first so it is easy to find (operator 2026-12-27).
            // Not on iPad (remote only) or Mac (its own Remote/Review choice).
            if !DeviceKind.isPad, !DeviceKind.isMac { StartupRoleSetting() }
            Section("In use") {
                LabeledContent {
                    if let name = s.selectedFraming { Text(verbatim: name) } else { Text("None", comment: "No framing selected") }
                } label: {
                    Text("Framing")
                }
                if let framing = s.currentFraming {
                    ForEach(0..<SetupLibrary.fieldCount, id: \.self) { i in
                        if let value = framing.fields[safe: i], !value.isEmpty {
                            LabeledContent(SetupLibrary.shownLabel(s.fieldLabels[safe: i] ?? SetupLibrary.defaultLabels[i], index: i), value: value).font(.callout)
                        }
                    }
                    if let config = framing.configuration, !s.hasConfiguration(config) {
                        Label("Configuration “\(config)” not found", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.themeWarning)
                    }
                }
                LabeledContent("Configuration") {
                    VStack(alignment: .trailing, spacing: 2) {
                        if let name = s.selectedConfiguration { Text(verbatim: s.shownName(ofConfiguration: name)) } else { Text("None", comment: "No configuration selected") }
                        if s.isChanged(timer: timer) {
                            Text("changed: \(s.changedItems(timer: timer).map(SetupsState.shownItem).joined(separator: ", "))",
                                 comment: "Settings changed since the configuration was loaded")
                                .font(.caption)
                                .foregroundStyle(.themeWarning)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
                if let notice = s.notice {
                    // Already in the camera phone's language (CameraModel.setupsProblem).
                    Label { Text(verbatim: notice) } icon: { Image(systemName: "exclamationmark.triangle") }
                        .foregroundStyle(.themeWarning)
                }
            }

            Section {
                ForEach(s.framings) { framing in
                    framingRow(framing, s)
                }
                Button("New framing…", systemImage: "plus") {
                    editing = FramingDraft(original: nil, framing: Framing(name: "", configuration: s.selectedConfiguration))
                }
            } header: {
                Text("Framings")
            } footer: {
                Text("Tap a framing to use it: its configuration is loaded on the camera phone.")
            }

            // Both modes' configurations, the camera phone's current mode first, each under its heading (E23: "All
            // settings… still lists both, under two headings, so nothing is ever hidden for good"). One group from an
            // older camera phone, which has no modes.
            let sections = s.shownConfigurationSections
            ForEach(sections.indices, id: \.self) { index in
                let section = sections[index]
                Section {
                    ForEach(section.configs) { config in
                        configurationRow(config, s, actionsOpen: openActions == config.name)
                            .id(ConfigurationRowID(name: config.name))
                    }
                    if index == 0 {
                        Button("Save current settings as new…", systemImage: "square.and.arrow.down") {
                            askingNewConfiguration = true
                        }
                    }
                } header: {
                    if let mode = section.mode {
                        Label {
                            Text("Configurations – \(String(localized: mode.shownName))",
                                 comment: "Settings: the heading of one mode's configurations (Scope or No scope)")
                        } icon: {
                            Image(systemName: mode.symbol)
                        }
                        .accessibilityIdentifier("configurations.\(mode.rawValue)")
                    } else {
                        Text("Configurations")
                    }
                } footer: {
                    if index == sections.count - 1 {
                        if s.pinned == nil {
                            Text("Tap a configuration to load it. Changing a setting afterwards does not change the configuration.")
                        } else {
                            Text("Tap a configuration to load it. Changing a setting afterwards does not change the configuration. Pin up to 5 to the Settings button's quick choice; the most recently used fill the rest.")
                        }
                    }
                }
            }

            Section("Framing fields") {
                NavigationLink("Field names: \(s.fieldLabels.enumerated().map { SetupLibrary.shownLabel($0.element, index: $0.offset) }.joined(separator: ", "))") {
                    FieldLabelsEditor(labels: s.fieldLabels, nightMode: nightMode) { send(.setFieldLabels($0)) }
                }
                .font(.callout)
            }

            if let record = s.recordInPhotos {
                Section {
                    Toggle("Record setup in photos", isOn: Binding(get: { record }, set: { send(.setRecordInPhotos($0)) }))
                } header: {
                    Text("Photos")
                } footer: {
                    Text("Each photo and video gets a caption (framing, configuration, mode, what took it) and the full settings for photo tools. It travels with the photo when you share it. Location is recorded only with the switch below.")
                }
            }

            if let location = s.recordLocation {
                Section {
                    Toggle("Record location and direction", isOn: Binding(get: { location }, set: { send(.setRecordLocation($0)) }))
                    if location, let status = s.locationStatus, !status.isEmpty {
                        // Already in the camera phone's language (CaptureGeoSource.shownStatusText).
                        Text(verbatim: status).font(.caption).foregroundStyle(.themeDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // How the position is kept (battery package 2026-12-27): rows, not a pop-up menu, inside this sheet.
                    if location, let raw = s.locationMode {
                        LocationModeRows(current: LocationMode.from(raw)) { send(.setLocationMode($0.rawValue)) }
                    }
                    // Scope aim (port of Android's, 2026-12-25): calibrated after each mounting, so photos record the
                    // scope's direction and elevation, not the phone camera's (on an angled eyepiece they differ).
                    // Scope only (E23): in No scope the camera's own direction is the aim.
                    if let calibrated = s.aimCalibrated, s.scopeMode != ScopeMode.noScope.rawValue {
                        if let aim = s.aimStatus, !aim.isEmpty {
                            // Already in the camera phone's language (CameraModel.aimStatusText).
                            Text(verbatim: aim).font(.caption).foregroundStyle(calibrated ? .themeOn : .themeWarning)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        NavigationLink("Calibrate aim…") {
                            AimCalibrationEditor(nightMode: nightMode) { bearing, elevation in
                                send(.calibrateAim(bearingDeg: bearing, elevationDeg: elevation))
                            }
                        }
                        // Plain words (operator 2026-12-30: "the calibration function doesn't make sense to me").
                        Text("For the compass direction saved with photos: point the scope at a far landmark whose direction you know from a map. Just want the up/down reading to be the scope's? Use ⋯ → Calibrate scope level: one tap.",
                             comment: "Settings → Location, under Calibrate aim…: what the landmark calibration is for, and that the ⋯ menu has the quick level one")
                            .font(.caption).foregroundStyle(.themeDim)
                            .fixedSize(horizontal: false, vertical: true)
                        if calibrated {
                            Button("Clear aim calibration", role: .destructive) { send(.clearAimCalibration) }
                        }
                    }
                } header: {
                    Text("Location")
                } footer: {
                    Text("Each photo and video gets where it was taken (GPS position and GPS altitude), the compass direction the scope points and its angle above the horizon. Asks the camera phone for location access once. Anyone you share a photo with can see where it was taken. Outside temperature is not recorded: no weather source is set up.")
                }
            }
        }
    }

    private func framingRow(_ framing: Framing, _ s: SetupsState) -> some View {
        HStack {
            Button {
                send(.selectFraming(name: framing.name))
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(verbatim: framing.name).foregroundStyle(.themeText)
                            .fixedSize(horizontal: false, vertical: true)
                        if framing.name == s.selectedFraming {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                        // Its mode (E23 Q1: choosing it switches to it), from a camera phone that has modes.
                        if s.scopeMode != nil {
                            let mode = ScopeMode.from(framing.mode)
                            Image(systemName: mode.symbol)
                                .font(.caption)
                                .foregroundStyle(.themeDim)
                                .accessibilityLabel(Text(mode.shownName))
                        }
                    }
                    if let config = framing.configuration {
                        if s.hasConfiguration(config) {
                            Text(verbatim: s.shownName(ofConfiguration: config)).font(.caption).foregroundStyle(.themeDim)
                        } else {
                            Text("“\(config)” not found").font(.caption).foregroundStyle(.themeWarning)
                        }
                    } else {
                        Text("No configuration").font(.caption).foregroundStyle(.themeDim)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                editing = FramingDraft(original: framing.name, framing: framing)
            } label: {
                Image(systemName: "pencil")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Edit framing \(framing.name)")
            Button {
                confirmDeleteFraming = framing.name
            } label: {
                Image(systemName: "trash")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete framing \(framing.name)")
        }
    }

    private func configurationRow(_ config: SetupsState.ConfigurationInfo, _ s: SetupsState, actionsOpen: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
        HStack {
            Button(action: ControlProbe.action("Load \(config.name)") { send(.loadConfiguration(name: config.name)) }) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(verbatim: config.shownName).foregroundStyle(.themeText)
                            .fixedSize(horizontal: false, vertical: true)
                        if config.name == s.selectedConfiguration {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                            if s.isChanged(timer: timer) {
                                Text("changed").font(.caption).foregroundStyle(.themeWarning)
                            }
                        }
                    }
                    // Already in the camera phone's language (CameraConfiguration.shownSummary).
                    Text(verbatim: config.summary)
                        .font(.caption2)
                        .foregroundStyle(.themeDim)
                        .lineLimit(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Pinned ones lead the Settings button's quick choice (five at most; QuickSettings.swift). Not shown for
            // an older camera phone, which can't keep pins.
            if let pinned = s.pinned {
                let on = pinned.contains(config.name)
                Button(action: ControlProbe.action("Pin \(config.name)") {
                    send(.pinConfiguration(name: config.name, pinned: !on))
                }) {
                    Image(systemName: on ? "pin.fill" : "pin")
                        .foregroundStyle(on ? .themeOn : .themeDim)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(on ? "Unpin \(config.shownName) from the quick choice" : "Pin \(config.shownName) to the quick choice")
                .accessibilityIdentifier("pin.\(config.name)")
            }
            Button {
                let open = actionsFor != config.name
                actionsFor = open ? config.name : nil
                CaptureDiagnostics.mark("settings sheet: configuration actions \(open ? "shown" : "hidden") for \(config.name) (sheet \(instance))")
                // Read back after the next drawings: the state the sheet holds then (build 13 run 19:59: "shown",
                // yet the icon stayed ⋯ and no rows were drawn).
                let wanted = open ? config.name : nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    let held = actionsFor
                    CaptureDiagnostics.mark("settings sheet: configuration actions 0.5 s later: \(held ?? "none") (sheet \(instance))"
                                            + (held == wanted ? "" : " – NOT HELD (wanted \(wanted ?? "none"))"),
                                            level: held == wanted ? .info : .error)
                }
            } label: {
                Image(systemName: actionsOpen ? "chevron.up.circle" : "ellipsis.circle")
                    .imageScale(.large).padding(.leading, 4)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("More for configuration \(config.shownName)")
            .accessibilityIdentifier("config.more.\(config.name)")
        }
        if actionsOpen {
            // One VStack (the row's own alignment and spacing), so the lines below are logged once, not per row.
            VStack(alignment: .leading, spacing: 0) { configurationActions(config) }
                .onAppear { CaptureDiagnostics.mark("settings sheet: action rows drawn for \(config.name) (sheet \(instance))") }
                .onDisappear { CaptureDiagnostics.mark("settings sheet: action rows gone for \(config.name) (sheet \(instance), actions now \(actionsFor ?? "none"))") }
        }
        }
    }

    /// The ⋯ actions as full-width rows under the configuration (fit 320 pt in Czech; the labels are the menu's).
    @ViewBuilder
    private func configurationActions(_ config: SetupsState.ConfigurationInfo) -> some View {
        actionRow("Load", "arrow.down.circle", "load", config) { send(.loadConfiguration(name: config.name)) }
        actionRow("Save current settings here…", "square.and.arrow.down", "save", config) { confirmOverwrite = config.name }
        actionRow("Rename…", "pencil", "rename", config) { renameText = config.shownName; renaming = config.name }
        actionRow("Delete…", "trash", "delete", config, destructive: true) { confirmDeleteConfiguration = config.name }
        // J4: its mount (from a camera phone that sends mounts). The mode's two mounts as rows under it; loading the
        // configuration sets the current mount.
        if let mount = Mount.from(config.mount) {
            Button {
                let open = mountFor != config.name
                mountFor = open ? config.name : nil
                CaptureDiagnostics.mark("settings sheet: mount choices \(open ? "shown" : "hidden") for \(config.name) (now \(mount.rawValue))")
            } label: {
                Label {
                    Text("Mount: \(String(localized: mount.shownName))",
                         comment: "Configuration actions: the row showing how the phone is mounted for it (Scope, Tripod, Handheld, Adapter)")
                } icon: { Image(systemName: "camera.metering.center.weighted") }
                .foregroundStyle(.themeText)
                .padding(.leading, 20)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("config.action.mount.\(config.name)")
            if mountFor == config.name {
                ForEach(Mount.editorOrder.filter { $0.mode == mount.mode }, id: \.self) { choice in
                    Button {
                        mountFor = nil
                        CaptureDiagnostics.mark("settings sheet: mount \(choice.rawValue) chosen for \(config.name)")
                        if choice != mount { send(.setConfigurationMount(name: config.name, mount: choice.rawValue)) }
                    } label: {
                        HStack {
                            Text(choice.shownName).foregroundStyle(.themeText)
                            Spacer(minLength: 4)
                            if choice == mount { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                        .padding(.leading, 52)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityAddTraits(choice == mount ? .isSelected : [])
                    .accessibilityIdentifier("config.mount.\(choice.rawValue).\(config.name)")
                }
            }
        }
    }

    private func actionRow(_ title: LocalizedStringKey, _ icon: String, _ id: String, _ config: SetupsState.ConfigurationInfo,
                           destructive: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(role: destructive ? .destructive : nil) {
            actionsFor = nil
            CaptureDiagnostics.mark("settings sheet: configuration action \(id) for \(config.name)")
            act()
        } label: {
            Label(title, systemImage: icon)
                .foregroundStyle(destructive ? .themeWarning : .themeText)
                .padding(.leading, 20)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("config.action.\(id).\(config.name)")
    }
}

/// The Settings sheet's Done: the one place that reads the dismiss action, so its changes redraw only this button.
private struct SetupsDoneButton: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button("Done", action: ControlProbe.action("Setups done") { dismiss() })
    }
}

/// A framing being added (original nil) or edited.
struct FramingDraft: Hashable {
    var original: String?
    var framing: Framing
    private let id = UUID()

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct FramingEditor: View {
    let draft: FramingDraft
    let state: SetupsState?
    let nightMode: Bool
    let save: (_ original: String?, _ framing: Framing) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var framing: Framing

    init(draft: FramingDraft, state: SetupsState?, nightMode: Bool,
         save: @escaping (_ original: String?, _ framing: Framing) -> Void) {
        self.draft = draft
        self.state = state
        self.nightMode = nightMode
        self.save = save
        var f = draft.framing
        while f.fields.count < SetupLibrary.fieldCount { f.fields.append("") }
        _framing = State(initialValue: f)
    }

    var body: some View {
        ThemedForm {
            Section {
                TextField("Name", text: $framing.name)
                if let problem = nameProblem {
                    Text(problem).font(.caption).foregroundStyle(.themeWarning)
                }
            }
            Section("Details") {
                ForEach(0..<SetupLibrary.fieldCount, id: \.self) { i in
                    let label = SetupLibrary.shownLabel(state?.fieldLabels[safe: i] ?? SetupLibrary.defaultLabels[i], index: i)
                    LabeledContent(label) {
                        TextField(label, text: $framing.fields[i])
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            Section {
                Picker("Configuration", selection: Binding(get: { framing.configuration ?? "" },
                                                           set: { framing.configuration = $0.isEmpty ? nil : $0 })) {
                    Text("None").tag("")
                    ForEach(state?.shownConfigurations ?? []) { c in
                        Text(verbatim: c.shownName).tag(c.name)
                    }
                    // A linked configuration that no longer exists stays visible until changed.
                    if let c = framing.configuration, state?.hasConfiguration(c) != true {
                        Text("\(c) (not found)").tag(c)
                    }
                }
            } footer: {
                Text("Using this framing loads this configuration.")
            }
        }
        .navigationTitle(draft.original == nil ? "New framing" : "Edit framing")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    save(draft.original, framing)
                    dismiss()
                }
                .disabled(nameProblem != nil)
            }
        }
        .themeColorScheme()
        .nightMode(nightMode)
    }

    /// Checked here as well as on the camera phone, so the sheet can say why Save is off.
    private var nameProblem: LocalizedStringResource? {
        let name = framing.name == draft.original ? framing.name : SetupLibrary.clean(framing.name)
        if name.isEmpty { return "Give the framing a name" }
        let others = (state?.framings ?? []).map(\.name).filter { $0 != draft.original }
        if others.contains(where: { SetupLibrary.sameName($0, name) }) { return "A framing called “\(name)” already exists" }
        return nil
    }
}

struct FieldLabelsEditor: View {
    let nightMode: Bool
    let save: ([String]) -> Void
    @State private var labels: [String]
    @Environment(\.dismiss) private var dismiss

    init(labels: [String], nightMode: Bool, save: @escaping ([String]) -> Void) {
        self.nightMode = nightMode
        self.save = save
        _labels = State(initialValue: SetupLibrary.cleanLabels(labels))
    }

    var body: some View {
        ThemedForm {
            Section {
                ForEach(0..<SetupLibrary.fieldCount, id: \.self) { i in
                    TextField(SetupLibrary.shownDefaultLabels[i], text: $labels[i])
                }
            } footer: {
                Text("Names of the 5 fields every framing has. Renaming keeps each framing's values; an empty name goes back to the default.")
            }
            Section {
                Button("Back to defaults") { labels = SetupLibrary.defaultLabels }
            }
        }
        .navigationTitle("Field names")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    save(labels)
                    dismiss()
                }
            }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// "Calibrate aim…" (port of Android's AimDialog, 2026-12-25): on a landmark (its bearing from a map, true north, and
/// its angle above the horizon) or level (tilt only). The camera phone uses the second of readings before Calibrate,
/// so the scope is held on the target meanwhile. Works the same from the remote.
struct AimCalibrationEditor: View {
    let nightMode: Bool
    let calibrate: (Double?, Double) -> Void
    private enum Method: Hashable { case landmark, level }
    @State private var method = Method.landmark
    @State private var bearing = ""
    @State private var elevation = "0"
    @Environment(\.dismiss) private var dismiss

    private var bearingValue: Double? { ScopeAim.parseDegrees(bearing) }
    private var elevationValue: Double? { ScopeAim.parseDegrees(elevation) }
    private var valid: Bool {
        guard let e = elevationValue, (-90...90).contains(e) else { return false }
        if method == .level { return true }
        guard let b = bearingValue else { return false }
        return (0...360).contains(b)
    }

    var body: some View {
        ThemedForm {
            Section {
                Picker("How", selection: $method) {
                    Text("On a landmark").tag(Method.landmark)
                    Text("Level").tag(Method.level)
                }
                .pickerStyle(.segmented)
            } footer: {
                if method == .landmark {
                    Text("Point the scope at something far away whose direction you can read off a map, such as a church tower, and hold still. Type that direction (degrees from north) and how high it is above the horizon (0 if it is at about your eye height), then tap Calibrate. Photos then record where the scope points, not where the phone's camera points.",
                         comment: "Calibrate aim… (Settings → Location), landmark method: plain-language steps")
                } else {
                    Text("Point the scope level and hold still, then tap Calibrate. This sets the up/down angle only, the same as ⋯ → Calibrate scope level.",
                         comment: "Calibrate aim… (Settings → Location), level method: plain-language steps")
                }
            }
            Section {
                if method == .landmark {
                    TextField("Bearing (°, from true north)", text: $bearing)
                        .keyboardType(.decimalPad)
                }
                TextField("Angle above the horizon (°)", text: $elevation)
                    .keyboardType(.numbersAndPunctuation)
            } footer: {
                if !valid {
                    if method == .landmark {
                        Text("Enter a bearing 0–360° and an angle from −90 to 90°.").foregroundStyle(.themeError)
                    } else {
                        Text("Enter an angle from −90 to 90°.").foregroundStyle(.themeError)
                    }
                }
            }
        }
        .navigationTitle("Calibrate scope aim")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Calibrate") {
                    guard valid, let e = elevationValue else { return }
                    calibrate(method == .landmark ? bearingValue : nil, e)
                    dismiss()
                }
                .disabled(!valid)
            }
        }
        .nightMode(nightMode)
    }
}

/// The three ways "Record location and direction" keeps its position (LocationMode, battery package 2026-12-27), as
/// rows with a tick: a pop-up menu inside a sheet over the live picture stalled in build 10. Operator, verbatim: "GPS
/// once per session doesn't seem good unless the user chooses that. so would say fine but make it configurable since
/// the user may be walking around".
struct LocationModeRows: View {
    let current: LocationMode
    let choose: (LocationMode) -> Void

    var body: some View {
        ForEach(LocationMode.allCases, id: \.self) { mode in
            Button {
                choose(mode)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: mode == current ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(mode == current ? .themeOn : .themeDim)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        mode.title.foregroundStyle(.themeText)
                        mode.detail.font(.caption).foregroundStyle(.themeDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(mode == current ? .isSelected : [])
            .accessibilityIdentifier("location mode \(mode.rawValue)")
        }
    }
}

extension LocationMode {
    var title: Text {
        switch self {
        case .whenMoving: return Text("Location: when I move")
        case .oncePerSession: return Text("Location: once per session")
        case .alwaysPrecise: return Text("Location: always precise")
        }
    }

    var detail: Text {
        switch self {
        case .whenMoving: return Text("Updates as you walk; precise around each photo. Saves battery.")
        case .oncePerSession: return Text("One position when the camera starts, then location stops. Best on a tripod.")
        case .alwaysPrecise: return Text("The most accurate position all the time. Uses the most battery.")
        }
    }
}
