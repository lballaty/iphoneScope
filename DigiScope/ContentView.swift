//
// File: DigiScope/ContentView.swift
// Description: Chooses between Camera mode (phone on the scope) and Remote mode (second phone).
//              An iPad is always the remote: it never opens the camera (no camera prompt), and
//              the stored mode is left untouched.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): role for the always-on log
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-b6review): Mac Catalyst and review UI tests show the review module (ReviewEntry.swift), never the camera
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05): starts the local connector with the review module (DigiScope/Connector)
//

import SwiftUI
import UIKit

/// What kind of device the app runs on.
enum DeviceKind {
    /// iPads are supported as the remote only (operator, 2026-12-10).
    static let isPad = UIDevice.current.userInterfaceIdiom == .pad
}

struct ContentView: View {
    @AppStorage("isRemoteMode") private var isRemoteMode = false
    @StateObject private var link = RemoteLink()

    var body: some View {
        Group {
            if ReviewModule.isRoot {
                // Mac Catalyst (review and editing only, never the camera) and the review UI tests
                // (DigiScope/Review/ReviewEntry.swift).
                ReviewEntryView()
            } else if DeviceKind.isPad {
                RemoteScreen(link: link) {}
            } else if isRemoteMode {
                RemoteScreen(link: link) { isRemoteMode = false }
            } else {
                CameraScreen(link: link) { isRemoteMode = true }
            }
        }
        .onAppear {
            guard !ReviewModule.isRoot else {
                DiagnosticsLog.shared.setRole(DeviceKind.isMac ? "Mac review" : "review test")
                ReviewEntryView.logStart()
                // Local connector for assistants on the Mac; on iPhone/iPad only its simulator self-test
                // (DigiScope/Connector/ConnectorHost.swift).
                ConnectorHost.startIfAvailable()
                ConnectorSelfTest.shared.runIfRequested()
                return
            }
            DiagnosticsLog.shared.setRole(DeviceKind.isPad ? "iPad remote" : isRemoteMode ? "remote" : "camera")
            let screen = UIScreen.main.bounds.size
            CaptureDiagnostics.mark("device: \(UIDevice.current.model), \(DeviceKind.isPad ? "iPad: remote only" : "iPhone: \(isRemoteMode ? "remote" : "camera")"), screen \(Int(screen.width))x\(Int(screen.height)) pt, iOS \(UIDevice.current.systemVersion)")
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
        if DeviceKind.isPad {
            frame(maxWidth: 560).frame(maxWidth: .infinity)
        } else {
            self
        }
    }
}
