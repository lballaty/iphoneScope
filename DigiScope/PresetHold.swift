//
// File: DigiScope/PresetHold.swift
// Description: The shutter's press and hold (Design/Press-And-Hold.md, operator 2026-12-26: "a single long hold would
//              provide direct access to the presets and list the pinned ones first"): a compact list over the shutter
//              with the pinned configurations, then the ready-made ones this phone has, then the recently loaded
//              (QuickSettings.presets), and All settings… at the foot. One tap loads a configuration with the same
//              command as the Settings quick choice (so the same message and night-mode note); a tap outside closes
//              it. Camera phone, iPhone/iPad remote and Mac remote (the same ControlPanel and full-screen controls).
//              Logged: the list shown with its names, the choice loaded, or the list closed without a choice.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, presethold)
// Created: 2026-12-26
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): the list holds the camera phone's current mode's presets (E23, SetupsState.presets) and
//               opens by itself after mounting on the phone whose Done ended it (Q9, PresetListRequest)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J4): the heading names the current mount (its presets first); the list line logs each row's mount
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 iPad run fixes): the list is no taller than the room above the shutter (PresetListFit), logged
//               when it opens (iPad held sideways: rows were drawn above the screen's top)
//

import SwiftUI

/// What the shutter's hold needs: the camera phone's lists and how to load one (nil on the shutter: no hold there).
struct ShutterPresets {
    let setups: SetupsState
    /// "camera phone" or "remote", for the log.
    let phone: String
    /// Loads a configuration by its stored name (the quick choice's command).
    let load: (String) -> Void
    /// Opens the full Settings screen; nil: no All settings… row (the full-screen controls have no sheet to open).
    var allSettings: (() -> Void)? = nil
}

/// The list the shutter's hold opens. Each row: a pin, a star (ready-made) or a clock (recent), then the name in this
/// phone's language.
struct PresetListView: View {
    let presets: ShutterPresets
    /// Closes the list after a choice (the popover's binding).
    let close: () -> Void
    /// Set when a row or All settings… was chosen, so closing without one is logged as dismissed.
    @Binding var chose: Bool
    /// The tallest the list may be: the room above the shutter (PresetListFit), so the popover stays on the screen.
    var maxHeight: CGFloat = PresetListFit.tallest

    var body: some View {
        let items = presets.setups.presets
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("Presets", comment: "Shutter hold: the list of pinned, ready-made and recent configurations")
                    // J4: the current mount, whose presets come first (from a camera phone that sends it).
                    if let mount = Mount.from(presets.setups.mount) {
                        Text(verbatim: "·").accessibilityHidden(true)
                        Text(mount.shownName).lineLimit(1).minimumScaleFactor(0.8)
                            .accessibilityIdentifier("presets.mount")
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.themeDim)
                .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 4)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                if items.isEmpty {
                    Text("No saved configurations yet.")
                        .font(.footnote)
                        .foregroundStyle(.themeDim)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                }
                ForEach(Array(items.enumerated()), id: \.element.name) { index, item in
                    Button {
                        choose(item.name, source: item.source, row: index, of: items)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: icon(item.source))
                                .frame(width: 22)
                                .foregroundStyle(item.source == .pinned ? .themeOn : .themeDim)
                                .accessibilityHidden(true)
                            Text(verbatim: presets.setups.shownName(ofConfiguration: item.name))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 0)
                            if item.name == presets.setups.selectedConfiguration {
                                Image(systemName: "checkmark").foregroundStyle(.themeAction).accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.themeText)
                    .accessibilityValue(Text(sourceName(item.source)))
                    .accessibilityIdentifier("presets.row.\(index)")
                }
                if let allSettings = presets.allSettings {
                    Divider().padding(.vertical, 2)
                    Button {
                        chose = true
                        HoldCenter.log(.presets, "All settings… on the \(presets.phone)")
                        close()
                        allSettings()
                    } label: {
                        Label("All settings…", systemImage: "list.bullet")
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.themeAction)
                    .accessibilityIdentifier("presets.all")
                }
            }
            .padding(.bottom, 6)
        }
        // Wide enough for a long name; never wider than a 320 pt phone allows (the popover keeps its margins).
        .frame(idealWidth: 280, maxWidth: 300)
        // Never taller than the room above the shutter (iPad held sideways: rows were drawn above the screen's top).
        .frame(maxHeight: maxHeight)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("presets.list")
    }

    private func icon(_ source: QuickSettings.PresetSource) -> String {
        switch source {
        case .pinned: return "pin.fill"
        case .readyMade: return "star"
        case .recent: return "clock"
        }
    }

    private func sourceName(_ source: QuickSettings.PresetSource) -> LocalizedStringResource {
        switch source {
        case .pinned: return LocalizedStringResource("Pinned", comment: "Shutter hold list: a configuration pinned to the quick choice (VoiceOver)")
        case .readyMade: return LocalizedStringResource("Ready-made", comment: "Shutter hold list: one of the app's ready-made configurations (VoiceOver)")
        case .recent: return LocalizedStringResource("Recently used", comment: "Shutter hold list: a recently loaded configuration (VoiceOver)")
        }
    }

    private func choose(_ name: String, source: QuickSettings.PresetSource, row: Int,
                        of items: [(name: String, source: QuickSettings.PresetSource)]) {
        chose = true
        HoldCenter.log(.presets, "\(CaptureDiagnostics.userText(name)) loaded on the \(presets.phone) (\(source.rawValue), row \(row + 1) of \(items.count))")
        close()
        presets.load(name)
    }

    /// The always-on line when the list opens: what it offers, in order, with why.
    static func shownLine(_ presets: ShutterPresets) -> String {
        let items = presets.setups.presets
        let setups = presets.setups
        let rows = items.map { item in
            "\(CaptureDiagnostics.userText(item.name)) (\(item.source.rawValue)\(setups.mount(of: item.name).map { ", \($0.rawValue)" } ?? ""))"
        }.joined(separator: ", ")
        // J4: the current mount, and how many rows are its own (shown first).
        let mountText = Mount.from(setups.mount).map { m in
            "; " + MountLog.list(current: m, first: items.filter { setups.mount(of: $0.name) == m }.count, of: items.count)
        } ?? ""
        return "list shown on the \(presets.phone): \(items.count) [\(rows)]\(presets.allSettings == nil ? "" : " + All settings…")\(mountText)"
    }
}

/// E23 Q9: finishing mounting (hold Done on the camera phone, or tap Done on the remote) opens the current mode's preset
/// list on the phone whose Done ended it, as the natural next step after 1× and ∞; choosing nothing just closes it.
/// Main thread only. A request waits up to 3 s for that phone's shutter to be on screen (the camera phone's appears
/// only once the mounting screen has gone).
enum PresetListRequest {
    static let notification = Notification.Name("justScope.presetListRequest")
    private static var pending: (phone: String, at: Date)?

    static func ask(phone: String) {
        // Test launches open it only when asked (-diagPresetsAfterMounting YES, the layout matrix): the other device suites
        // turn mounting off and go straight on to the shutter, which an open list would catch.
        if CaptureDiagnostics.isEnabled && !UserDefaults.standard.bool(forKey: "diagPresetsAfterMounting") {
            CaptureDiagnostics.mark("scope mode: presets after mounting not opened on the \(phone) (test launch without -diagPresetsAfterMounting)")
            return
        }
        pending = (phone, Date())
        NotificationCenter.default.post(name: notification, object: phone)
    }

    /// Takes a request for `phone` made in the last 3 s (once).
    static func take(phone: String) -> Bool {
        guard let p = pending, p.phone == phone, Date().timeIntervalSince(p.at) < 3 else { return false }
        pending = nil
        return true
    }
}

/// The shutter's hold on a ShutterButton: a 0.5 s hold (or VoiceOver's "Presets") opens the list as a popover over
/// the shutter; the press that opened it takes no photo (ShutterHold, checked in ShutterButton.tapped()).
struct PresetHoldModifier: ViewModifier {
    let presets: ShutterPresets?
    let enabled: Bool
    @Binding var open: Bool
    @Binding var heldThisPress: Bool
    @State private var chose = false
    /// The shutter's top in window points (0 until measured), for the list's height limit (PresetListFit).
    @State private var shutterTop: CGFloat = 0
    @Environment(\.nightModeOn) private var night

    /// The app window's top safe-area inset (the status bar); 0 when no window is found. The normal-level window, not
    /// the key one: in UI-test launches the test strip has a small window of its own above the app's.
    private var safeTop: CGFloat {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        let app = windows.first { $0.windowLevel == .normal && !$0.isHidden } ?? windows.first
        return app?.safeAreaInsets.top ?? 0
    }

    private var listHeight: CGFloat {
        PresetListFit.height(shutterTop: shutterTop, safeTop: safeTop, popoverMayLeaveWindow: DeviceKind.isMac)
    }

    func body(content: Content) -> some View {
        if let presets {
            content
                .background(GeometryReader { g in
                    Color.clear
                        .onAppear { shutterTop = g.frame(in: .global).minY }
                        .onChange(of: g.frame(in: .global).minY) { _, y in shutterTop = y }
                }.allowsHitTesting(false))
                .holdAction(.presets, name: LocalizedStringResource("Presets", comment: "Shutter hold: the list of pinned, ready-made and recent configurations"),
                            enabled: enabled) {
                    heldThisPress = true
                    chose = false
                    HoldCenter.log(.presets, PresetListView.shownLine(presets))
                    open = true
                }
                .popover(isPresented: $open, arrowEdge: .bottom) {
                    PresetListView(presets: presets, close: { open = false }, chose: $chose, maxHeight: listHeight)
                        .background(.themePanel)
                        // A presented list is outside the screen's night filter: it takes its own (red at night).
                        .nightMode(night)
                        .presentationBackground(.themePanel)
                        .presentationCompactAdaptation(.popover)
                        .themeColorScheme()
                }
                .onChange(of: open) { _, isOpen in
                    if isOpen {
                        CaptureDiagnostics.mark(PresetListFit.logLine(phone: presets.phone, shutterTop: shutterTop, safeTop: safeTop,
                                                                      popoverMayLeaveWindow: DeviceKind.isMac))
                        return
                    }
                    if !chose { HoldCenter.log(.presets, "list closed without a choice on the \(presets.phone)") }
                    chose = false
                    // Any tap from here on is a new press.
                    heldThisPress = false
                }
                // E23 Q9: the list after mounting (PresetListRequest), when this phone's Done ended it.
                .onAppear { openIfAsked(presets) }
                .onReceive(NotificationCenter.default.publisher(for: PresetListRequest.notification)) { _ in openIfAsked(presets) }
        } else {
            content
        }
    }

    private func openIfAsked(_ presets: ShutterPresets) {
        guard enabled, !open, PresetListRequest.take(phone: presets.phone) else { return }
        let mode = ScopeMode.from(presets.setups.scopeMode)
        CaptureDiagnostics.mark(ScopeModeLog.presetsAfterMounting(mode: mode, phone: presets.phone, rows: presets.setups.presets.count))
        HoldCenter.log(.presets, PresetListView.shownLine(presets))
        chose = false
        // A moment after the screen has settled (the camera phone's shutter has only just appeared): a popover asked
        // for while its anchor is being laid out may not show.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { open = true }
    }
}
