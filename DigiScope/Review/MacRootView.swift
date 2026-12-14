//
// File: DigiScope/Review/MacRootView.swift
// Description: What the app shows on a Mac (Mac Catalyst, "Optimize for Mac"). The Mac is for review and
//              editing only (operator, 2026-12-14): it never takes the camera role, never opens a camera and
//              never asks for camera access. The stored iPhone mode ("isRemoteMode") is left untouched.
//              Build 6 puts the review and editing module here.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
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

/// The Mac's root screen: review and editing only, no camera role.
struct MacRootView: View {
    var body: some View {
        ContentUnavailableView("Review and editing", systemImage: "photo.on.rectangle",
                               description: Text("On a Mac, justScope reviews and edits photos. It doesn't use a camera."))
            .onAppear {
                CaptureDiagnostics.mark("device: Mac (Catalyst), review and editing only; camera role not offered")
            }
    }
}
