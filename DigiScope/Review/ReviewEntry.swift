//
// File: DigiScope/Review/ReviewEntry.swift
// Description: How the review module is reached before it is wired to the shutter's photo icon (that waits for
//              the Build 5 Assist merge and "Save photos on"):
//              - On a Mac (Mac Catalyst, "Optimize for Mac") it is the whole app. The Mac is for review and
//                editing only (operator, 2026-12-14): it never takes the camera role, never opens a camera and
//                never asks for camera access. The stored iPhone mode ("isRemoteMode") is left untouched.
//              - Simulator UI tests open it with the launch argument -diagReviewModule YES, and can pin the
//                screen to a phone's Display Zoom size with -diagReviewFrame 320x693.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-b6review): renamed from MacRootView.swift; test entry
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05): the connector
//               self-test's label (-diagConnectorSelfTest YES, UI tests only)
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): the assistant
//               approval card over the review module (inside the test frame in UI tests)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               the Mac's start-up line names its model and mode (Remote or Review)
//

import SwiftUI

extension DeviceKind {
    /// True only in the Mac Catalyst build. A compile-time fact, so iPhone and iPad code paths are unchanged.
    static var isMac: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        return false
        #endif
    }
}

enum ReviewModule {
    /// The review module is the root screen: on a Mac when Review is chosen (MacRemote.swift: the Mac can be the remote
    /// too); on iPhone/iPad only for its UI tests. True on every Mac, so the start-up steps of ContentView run there.
    static var isRoot: Bool { DeviceKind.isMac || UserDefaults.standard.bool(forKey: "diagReviewModule") }

    /// Test-only fixed size ("320x693"), so a stock simulator shows the screen as a Display Zoom phone does.
    static var testFrame: CGSize? {
        guard let text = UserDefaults.standard.string(forKey: "diagReviewFrame") else { return nil }
        let parts = text.split(separator: "x").compactMap { Double($0) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }
}

/// The review module as the app's root screen.
struct ReviewEntryView: View {
    /// The Mac's "About justScope" menu item (AboutView.swift).
    @ObservedObject private var about = AboutPresenter.shared

    var body: some View {
        root.overlay(alignment: .bottom) {
            // Review UI tests only: the connector self-test's result (-diagConnectorSelfTest YES) and the approval
            // demo's answers (-diagConnectorApprovalDemo YES).
            if ConnectorSelfTest.requested { ConnectorSelfTestLabel().padding(.bottom, 2) }
            if UserDefaults.standard.bool(forKey: "diagConnectorApprovalDemo") { ConnectorDemoLabel().padding(.bottom, 2) }
        }
        .sheet(isPresented: $about.isShown) { AboutView(openedFrom: "Mac") }
    }

    @ViewBuilder private var root: some View {
        if let size = ReviewModule.testFrame {
            ReviewRootView()
                .overlay { ConnectorApprovalView() }
                .frame(width: size.width, height: size.height)
                .border(Color.red.opacity(0.6))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("review.testFrame")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // The assistant approval card is drawn over everything (DigiScope/Connector/ConnectorApprovalView.swift).
            ReviewRootView()
                .overlay { ConnectorApprovalView() }
        }
    }

    static func logStart() {
        let screen = UIScreen.main.bounds.size
        let frame = ReviewModule.testFrame.map { ", test frame \(Int($0.width))x\(Int($0.height)) pt" } ?? ""
        if DeviceKind.isMac {
            let id = MacModelName.identifier()
            CaptureDiagnostics.mark("device: Mac (Catalyst), \(MacModelName.name(for: id)) (\(id)), \(MacMode.shared.mode.map { "Mac: \($0.rawValue)" } ?? "Mac: choosing Remote or Review"); camera never opened, screen \(Int(screen.width))x\(Int(screen.height)) pt\(frame), macOS (iOS \(UIDevice.current.systemVersion)), language \(Locale.preferredLanguages.first ?? "?")")
        } else {
            CaptureDiagnostics.mark("device: \(UIDevice.current.model), review module opened for test, screen \(Int(screen.width))x\(Int(screen.height)) pt\(frame)")
        }
    }
}
