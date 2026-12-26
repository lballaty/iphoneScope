//
// File: DigiScope/MacRemote.swift
// Description: The Mac app's two uses (Mac Catalyst): **Remote** (control an iPhone camera: the same remote screen as
//              the iPad's, in a resizable window, with a Remote menu and keyboard shortcuts) and **Review** (review and
//              edit photos, as before). The first launch asks which; the choice is remembered ("macAppMode") and
//              switched any time with View › Remote (⌘1) / Review (⌘2) or from each screen. The Mac never opens its
//              own camera. Also the Mac-only parts of the remote: the Mac's own battery from macOS (no warning on mains
//              power or without a battery), keeping the display awake while the remote is open, the window's size
//              limits, and test switches (-diagCapture YES): -diagMacMode remote|review|ask (one launch, not saved),
//              -diagMacWindow 1280x800|full (the window's size, for the layout screenshots), -diagMacKeysTest YES
//              (RemoteScreen: each Remote-menu key's action in turn once connected).
//              The rules without UIKit are in MacRemoteRules.swift (checked on the Mac by Tools/MacTests/MacRemoteCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): roomySheet() (was macRoomySheet): page-sized sheets on the iPad too (upright, the form
//               sheet showed 20–33 % of About, Save photos on, Settings and Repeat with half the screen empty)
//

import SwiftUI
import UIKit
#if targetEnvironment(macCatalyst)
import IOKit.ps
import IOKit.pwr_mgt
#endif

/// Which way the Mac app is used; the stored choice, the start screen and the switches.
@MainActor
final class MacMode: ObservableObject {
    static let shared = MacMode()

    /// nil: not chosen yet (the start screen asks).
    @Published private(set) var mode: MacAppMode?

    private init() {
        let override = CaptureDiagnostics.isEnabled ? UserDefaults.standard.string(forKey: "diagMacMode") : nil
        let stored = UserDefaults.standard.string(forKey: MacAppMode.defaultsKey)
        mode = MacAppMode.resolve(stored: stored, override: override)
    }

    /// The mode at launch, for the start-up log.
    func logLaunch() {
        let override = CaptureDiagnostics.isEnabled ? UserDefaults.standard.string(forKey: "diagMacMode") : nil
        if let mode {
            CaptureDiagnostics.mark(mode.logText(how: MacAppMode.launchOverride(override) != nil ? "test switch -diagMacMode, this launch only" : "remembered"))
        } else {
            CaptureDiagnostics.mark("Mac mode: not chosen yet; the start screen asks (Remote or Review)")
        }
    }

    /// A user's choice (start screen, menu, a screen's button): saved, logged.
    func choose(_ new: MacAppMode, from: String) {
        let old = mode
        UserDefaults.standard.set(new.rawValue, forKey: MacAppMode.defaultsKey)
        mode = new
        CaptureDiagnostics.mark(new.logText(how: "chosen from \(from)\(old.map { ", was \($0.rawValue)" } ?? ", first choice")"))
    }
}

/// The Mac app's root: the start choice, the remote or review.
struct MacRootView: View {
    @ObservedObject var link: RemoteLink
    @ObservedObject private var macMode = MacMode.shared
    @ObservedObject private var about = AboutPresenter.shared

    var body: some View {
        Group {
            switch macMode.mode {
            case nil:
                MacStartChoiceView()
            case .remote?:
                RemoteScreen(link: link) { macMode.choose(.review, from: "the remote's ⋯ menu") }
                    .sheet(isPresented: $about.isShown) { AboutView(openedFrom: "Mac remote") }
                    .onAppear { MacDisplayAwake.shared.hold(true) }
                    .onDisappear {
                        MacDisplayAwake.shared.hold(false)
                        // In Review the Mac is no remote: stop looking for cameras, and free the camera phone for
                        // another remote.
                        link.stop()
                        CaptureDiagnostics.mark("Mac remote closed: link stopped (camera phone free for another remote)")
                    }
            case .review?:
                ReviewEntryView()
            }
        }
        .onChange(of: macMode.mode, initial: true) { _, mode in
            DiagnosticsLog.shared.setRole(mode == .remote ? "Mac remote" : mode == .review ? "Mac review" : "Mac (choosing)")
            if mode == .remote { MacWindow.logScreen() }
            // Review names the window "Review" (its navigation title); the remote and the start screen put
            // "justScope" back (2026-12-26: after Review → Remote the remote's window still said "Kontrola").
            if mode != .review { MacWindow.setTitle("justScope") }
        }
    }
}

/// First launch on a Mac: Remote or Review. Two large choices; the View menu switches later.
struct MacStartChoiceView: View {
    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            Text("How do you want to use justScope on this Mac?")
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
            HStack(alignment: .top, spacing: 20) {
                choice(.remote, symbol: "iphone.gen3.radiowaves.left.and.right",
                       title: "Remote", detail: "Control an iPhone camera on your scope: live picture, focus, exposure, shutter.")
                choice(.review, symbol: "photo.on.rectangle.angled",
                       title: "Review", detail: "Look through your photos, flag the best and edit them.")
            }
            .frame(maxWidth: 720)
            Text("You can switch at any time in the View menu (⌘1 Remote, ⌘2 Review).")
                .font(.footnote)
                .foregroundStyle(.themeDim)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Rectangle().fill(.themeBackground).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { CaptureDiagnostics.mark("Mac start screen shown: Remote or Review") }
    }

    private func choice(_ mode: MacAppMode, symbol: String, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        Button {
            MacMode.shared.choose(mode, from: "the start screen")
        } label: {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(.themeAction)
                Text(title).font(.title3.weight(.semibold)).foregroundStyle(.themeText)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.themeDim)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 190)
            .background(.themePanel, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.themeAction, lineWidth: 1).opacity(0.5))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        // Plain: a bordered Mac button keeps its label to one line (the Remote text was cut off, 2026-12-25 check).
        .buttonStyle(.plain)
        .accessibilityIdentifier("mac.start.\(mode.rawValue)")
    }
}

/// What the remote screen can do from the Mac's Remote menu. Nil closures disable their items.
struct MacRemoteActions {
    var shutter: (() -> Void)?
    var loupe: (() -> Void)?
    var loupeOn = false
    var focusCloser: (() -> Void)?
    var focusFarther: (() -> Void)?
    var fullScreen: (() -> Void)?
    var fullScreenOn = false
    var closeSheet: (() -> Void)?
}

extension FocusedValues {
    @Entry var macRemoteActions: MacRemoteActions?
}

extension View {
    /// Publishes the remote's menu actions; only on a Mac (iPhone and iPad have no menu bar).
    @ViewBuilder func macRemoteActions(_ actions: MacRemoteActions) -> some View {
        if DeviceKind.isMac { focusedSceneValue(\.macRemoteActions, actions) } else { self }
    }
}

extension View {
    /// On a Mac or an iPad, a sheet as large as the window allows (page size): the default form sheet is about
    /// 580 x 500 pt in the middle of a Mac window, and the Setups and "Save photos on" lists scrolled in it with their
    /// footers cut off (Mac remote layout check 2026-12-26). On an upright iPad it is 580 x 660 pt in the lower middle
    /// of the screen: About, Save photos on, Settings and Repeat showed 20–33 % of their content with half the screen
    /// empty (layout matrix "scrollbox", iPad Air M4, 2026-12-26). The iPhone keeps its sheets as they are.
    @ViewBuilder func roomySheet() -> some View {
        if DeviceKind.isLargeRemote { presentationSizing(.page) } else { self }
    }
}

#if targetEnvironment(macCatalyst)
/// View › Remote / Review, and the Remote menu (shown while the Mac is the remote). Every choice is logged.
struct MacModeCommands: Commands {
    @ObservedObject private var macMode = MacMode.shared
    @FocusedValue(\.macRemoteActions) private var actions

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            Toggle("Remote: Control an iPhone Camera", isOn: modeBinding(.remote))
                .keyboardShortcut("1", modifiers: .command)
            Toggle("Review and Edit Photos", isOn: modeBinding(.review))
                .keyboardShortcut("2", modifiers: .command)
            Divider()
        }
        CommandMenu("Remote") {
            item("Take Photo", key: .space, [], actions?.shutter)
            item(actions?.loupeOn == true ? "Loupe Off" : "Loupe On", key: "l", [], actions?.loupe)
            Divider()
            item("Focus Closer (One Step)", key: .leftArrow, [], actions?.focusCloser)
            item("Focus Farther (One Step)", key: .rightArrow, [], actions?.focusFarther)
            Divider()
            item(actions?.fullScreenOn == true ? "Leave Full-Screen Picture" : "Full-Screen Picture", key: "f", [.command, .shift], actions?.fullScreen)
            item("Close Sheet", key: .escape, [], actions?.closeSheet)
        }
    }

    /// A View menu item: ticked for the current mode; choosing it switches (choosing the current one keeps it).
    private func modeBinding(_ mode: MacAppMode) -> Binding<Bool> {
        Binding(get: { macMode.mode == mode }, set: { _ in
            CaptureDiagnostics.mark("Mac menu: View › \(mode == .remote ? "Remote" : "Review")")
            MacMode.shared.choose(mode, from: "the View menu")
        })
    }

    private func item(_ title: LocalizedStringResource, key: KeyEquivalent, _ modifiers: EventModifiers, _ action: (() -> Void)?) -> some View {
        Button {
            CaptureDiagnostics.mark("Mac menu: Remote › \(title.english)\(action == nil ? " (not available now)" : "")")
            action?()
        } label: {
            Text(title)
        }
        .keyboardShortcut(key, modifiers: modifiers)
        .disabled(action == nil || macMode.mode != .remote)
    }
}
#endif

/// Keeps the Mac's display awake while the remote is open (the remote is watched, not touched). On iPhone and iPad
/// the remote screen's idle-timer setting does this; on a Mac a power assertion does.
@MainActor
final class MacDisplayAwake {
    static let shared = MacDisplayAwake()
    #if targetEnvironment(macCatalyst)
    private var assertion: IOPMAssertionID = 0
    #endif

    func hold(_ on: Bool) {
        #if targetEnvironment(macCatalyst)
        if on, assertion == 0 {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                                     IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                     "justScope remote is showing the camera's live picture" as CFString, &id)
            if result == kIOReturnSuccess {
                assertion = id
                CaptureDiagnostics.mark("Mac display kept awake while the remote is open (power assertion \(id))")
            } else {
                CaptureDiagnostics.mark("Mac display: keeping it awake FAILED (IOKit \(result)); the Mac may dim during a session", level: .error)
            }
        } else if !on, assertion != 0 {
            IOPMAssertionRelease(assertion)
            CaptureDiagnostics.mark("Mac display: may sleep again (power assertion \(assertion) released)")
            assertion = 0
        }
        #endif
    }
}

/// The Mac's own power source, read from macOS (UIDevice reports a Mac's battery as "1%, full": as-is check
/// 2026-12-25).
enum MacPower {
    static func reading() -> MacPowerRule.Reading {
        #if targetEnvironment(macCatalyst)
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return .init(percent: nil, onBattery: false)
        }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let current = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0
            else { continue }
            let onBattery = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSBatteryPowerValue
            return .init(percent: Int((Double(current) / Double(max) * 100).rounded()), onBattery: onBattery)
        }
        #endif
        return .init(percent: nil, onBattery: false)
    }
}

/// The Mac window's size limits and the layout test's sizes.
enum MacWindow {
    /// Smallest window the remote is laid out for (picture beside the controls).
    static let minimum = CGSize(width: 900, height: 600)

    /// Called when the window appears: the size limits, and a test size (-diagCapture YES -diagMacWindow WxH|full).
    @MainActor static func configure() {
        #if targetEnvironment(macCatalyst)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        scene.sizeRestrictions?.minimumSize = minimum
        scene.sizeRestrictions?.maximumSize = CGSize(width: 10000, height: 10000)
        scene.sizeRestrictions?.allowsFullScreen = true
        guard CaptureDiagnostics.isEnabled, let text = UserDefaults.standard.string(forKey: "diagMacWindow") else { return }
        if text == "full" {
            UIApplication.shared.sendAction(Selector(("toggleFullScreen:")), to: nil, from: nil, for: nil)
            CaptureDiagnostics.mark("Mac window: full screen asked (test switch -diagMacWindow full)")
            return
        }
        let parts = text.split(separator: "x").compactMap { Double($0) }
        guard parts.count == 2 else { return }
        let size = CGSize(width: parts[0], height: parts[1])
        // Pinned for a moment so the window takes this size, then free again.
        scene.sizeRestrictions?.minimumSize = size
        scene.sizeRestrictions?.maximumSize = size
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            scene.sizeRestrictions?.minimumSize = minimum
            scene.sizeRestrictions?.maximumSize = CGSize(width: 10000, height: 10000)
            CaptureDiagnostics.mark("Mac window: \(Int(size.width))x\(Int(size.height)) pt asked (test switch -diagMacWindow), now \(Int(scene.coordinateSpace.bounds.width))x\(Int(scene.coordinateSpace.bounds.height)) pt")
        }
        #endif
    }

    @MainActor static func setTitle(_ title: String) {
        #if targetEnvironment(macCatalyst)
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) { scene.title = title }
        #endif
    }

    @MainActor static func logScreen() {
        #if targetEnvironment(macCatalyst)
        let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        let bounds = scene?.coordinateSpace.bounds.size ?? .zero
        CaptureDiagnostics.mark("Mac remote window \(Int(bounds.width))x\(Int(bounds.height)) pt, resizable (at least \(Int(minimum.width))x\(Int(minimum.height)) pt), full screen allowed")
        #endif
    }
}
