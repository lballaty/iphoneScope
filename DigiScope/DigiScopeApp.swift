//
// File: DigiScope/DigiScopeApp.swift
// Description: App entry point for DigiScope, a minimal digiscoping camera.
//              Records app state changes (on screen / in the background) in the diagnostics log,
//              so a blank screen or an interrupted capture can be matched to what the app was doing.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-fieldlink): transfer queue self-test hook (merged with
//               worker-loupe's -diagPutBackKeys and worker-logging's always-on log start, session state)
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review): Mac Catalyst only: the review "Photo" menu
//               (DigiScope/Review/ReviewCommands.swift); iPhone and iPad unchanged
//

import SwiftUI
import UIKit

@main
struct DigiScopeApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // First thing: the always-on log, so the start and the previous session's end are recorded.
        DiagnosticsLog.shared.start()
        // Every real touch, one line each (TouchTrace.swift; operator 2026-12-19: taps on menus unreliable).
        MainActor.assumeIsolated { TouchTrace.start() }
        // Diagnostics only (-diagTransferTest YES): self-test of the photo transfer queue.
        PhotoTransferTest.runIfRequested()
        // Device tests: screen choices put back as found (diagnostics only, UITestSupport.swift).
        UITestSupport.putBackKeysIfRequested()
        // Device tests: the setups lists and "offered" flags put back as found (NightSetups.swift).
        NightSetups.putBackIfRequested()
        // Device test: a Siri request before any screen has shown (-diagAssistantColdStart, AssistantSweep.swift).
        AssistantColdStartTest.runIfRequested()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        #if targetEnvironment(macCatalyst)
        .commands {
            ReviewCommands()
            AboutCommands()
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            let name: String
            switch phase {
            case .active: name = "on screen"
            case .inactive: name = "inactive"
            case .background: name = "in the background"
            @unknown default: name = "unknown"
            }
            UIDevice.current.isBatteryMonitoringEnabled = true
            let battery = UIDevice.current.batteryLevel
            DiagnosticsLog.shared.appState(name)
            CaptureDiagnostics.mark("app \(name), battery \(battery < 0 ? "unknown" : "\(Int(battery * 100))%")")
        }
    }
}
