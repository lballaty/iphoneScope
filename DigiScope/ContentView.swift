//
// File: DigiScope/ContentView.swift
// Description: Chooses between Camera mode (phone on the scope) and Remote mode (second phone).
//              An iPad is always the remote: it never opens the camera (no camera prompt), and
//              the stored mode is left untouched.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): role for the always-on log
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-b6review): Mac Catalyst and review UI tests show the review module (ReviewEntry.swift), never the camera
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-08): -diagScreenFrame for
//               the long-language layout run on a stock simulator
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05): starts the local connector with the review module (DigiScope/Connector)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               the Mac opens MacRootView (Remote or Review, MacRemote.swift)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 iPad run fixes): always-on "accessibility: AssistiveTouch on/off" line at launch and on change
//

import SwiftUI
import UIKit

/// What kind of device the app runs on.
enum DeviceKind {
    /// iPads are supported as the remote only (operator, 2026-12-10).
    static let isPad = UIDevice.current.userInterfaceIdiom == .pad
    /// A large-screen remote: an iPad, or a Mac as the remote (Mac Catalyst reports the Mac idiom, not .pad).
    static var isLargeRemote: Bool { isPad || isMac }
    /// "Mac", "iPad" or "iPhone", for texts about this device ("Save photos on this Mac").
    static var shortName: String { isMac ? "Mac" : isPad ? "iPad" : "iPhone" }
}

struct ContentView: View {
    @AppStorage("isRemoteMode") private var isRemoteMode = false
    @StateObject private var link = RemoteLink()
    /// Ask each time: the start screen shows until a choice is made (StartupRole.swift). Decided once per launch, before
    /// the first screen, so the camera never starts when the user is about to choose Remote.
    @State private var askingRole = ContentView.applyStartupRole()

    /// iPhone only, once per launch: applies "When justScope starts" (sets isRemoteMode for Use my default and Use the
    /// last one) and returns true when the start screen should ask. Logged with the procedure and the result.
    private static var startupApplied = false
    static func applyStartupRole() -> Bool {
        guard !startupApplied, !DeviceKind.isPad, !DeviceKind.isMac, !ReviewModule.isRoot else { return false }
        startupApplied = true
        let defaults = UserDefaults.standard
        let hasStored = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["isRemoteMode"] != nil
        let (decision, why) = StartupRole.decide(lastRoleWasRemote: defaults.bool(forKey: "isRemoteMode"), hasStoredRole: hasStored)
        CaptureDiagnostics.mark("startup: \(why) [STARTUP_ROLE]")
        switch decision {
        case .ask: return true
        case .open(let remote):
            if !StartupRole.roleSetByLaunch { defaults.set(remote, forKey: "isRemoteMode") }
            return false
        }
    }

    var body: some View {
        if let size = Self.testFrame {
            screen
                .frame(width: size.width, height: size.height)
                .clipped()
                .border(Color.red.opacity(0.6))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("screen.testFrame")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            screen
        }
    }

    /// Test mode only (-diagCapture YES): -diagScreenFrame 320x693 shows the camera or remote screen at that size, so
    /// a stock simulator shows it as a Display Zoom iPhone does (Build 7: the long-language layout run).
    static var testFrame: CGSize? {
        guard CaptureDiagnostics.isEnabled, let text = UserDefaults.standard.string(forKey: "diagScreenFrame") else { return nil }
        let parts = text.split(separator: "x").compactMap { Double($0) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }

    /// The always-on line for AssistiveTouch (its floating button takes the touches under it).
    static func logAssistiveTouch(_ when: String) {
        let on = UIAccessibility.isAssistiveTouchRunning
        CaptureDiagnostics.mark("accessibility: AssistiveTouch \(on ? "on" : "off") (\(when))\(on ? "; its floating button takes the touches under it" : "")")
    }

    private var screen: some View {
        Group {
            if DeviceKind.isMac {
                // Mac Catalyst: Remote (an iPhone camera's remote) or Review, never the camera (MacRemote.swift).
                MacRootView(link: link)
            } else if ReviewModule.isRoot {
                // The review UI tests (DigiScope/Review/ReviewEntry.swift).
                ReviewEntryView()
            } else if DeviceKind.isPad {
                RemoteScreen(link: link) {}
            } else if askingRole {
                StartupChooserView { remote in
                    CaptureDiagnostics.mark("startup: chose \(remote ? "remote" : "camera") on the start screen [STARTUP_CHOSEN]")
                    isRemoteMode = remote
                    askingRole = false
                }
            } else if isRemoteMode {
                RemoteScreen(link: link) { isRemoteMode = false }
            } else {
                CameraScreen(link: link) { isRemoteMode = true }
            }
        }
        .onAppear {
            guard !ReviewModule.isRoot else {
                if DeviceKind.isMac {
                    // The role follows the mode (MacRootView); the Mac's window limits, mode and power for the log.
                    MacMode.shared.logLaunch()
                    MacWindow.configure()
                    CaptureDiagnostics.mark(MacPowerRule.logText(MacPower.reading()))
                } else {
                    DiagnosticsLog.shared.setRole("review test")
                }
                ReviewEntryView.logStart()
                // Local connector for assistants on the Mac; on iPhone/iPad only its simulator self-test
                // (DigiScope/Connector/ConnectorHost.swift).
                ConnectorHost.startIfAvailable()
                ConnectorSelfTest.shared.runIfRequested()
                return
            }
            DiagnosticsLog.shared.setRole(DeviceKind.isPad ? "iPad remote" : isRemoteMode ? "remote" : "camera")
            let screen = UIScreen.main.bounds.size
            let frame = Self.testFrame.map { ", test frame \(Int($0.width))x\(Int($0.height)) pt" } ?? ""
            CaptureDiagnostics.mark("device: \(UIDevice.current.model), \(DeviceKind.isPad ? "iPad: remote only" : "iPhone: \(isRemoteMode ? "remote" : "camera")"), screen \(Int(screen.width))x\(Int(screen.height)) pt\(frame), iOS \(UIDevice.current.systemVersion), language \(Locale.preferredLanguages.first ?? "?")\(UserDefaults.standard.bool(forKey: "NSDoubleLocalizedStrings") ? " (double-length pseudolanguage)" : "")")
            // AssistiveTouch's floating button lies over the app and takes the touches under it (iPad Air run 2026-12-31:
            // over the Scope part of the mode switch, so a test's touch never reached the app). Logged at launch and on
            // every change, so a touch missing from the "touch trace" lines can be explained.
            Self.logAssistiveTouch("at launch")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.assistiveTouchStatusDidChangeNotification)) { _ in
            Self.logAssistiveTouch("changed")
        }
        .onChange(of: isRemoteMode) { _, remote in
            guard !DeviceKind.isPad, !ReviewModule.isRoot else { return }
            DiagnosticsLog.shared.setRole(remote ? "remote" : "camera")
        }
    }
}

extension View {
    /// On iPad, keeps controls at a readable width, centred; on iPhone the view is unchanged.
    @ViewBuilder func padReadableWidth() -> some View {
        if DeviceKind.isLargeRemote {
            frame(maxWidth: 560).frame(maxWidth: .infinity)
        } else {
            self
        }
    }
}
