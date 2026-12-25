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
        // Buttons, menus, top-bar items and segmented controls drawn by UIKit take the window's tint, not SwiftUI's
        // .tint(): without this they stayed iOS's default blue (operator 2026-12-25: "it's the same as it was").
        let action = UIColor(red: 0x7C / 255.0, green: 0xB4 / 255.0, blue: 0xFF / 255.0, alpha: 1)
        UIView.appearance().tintColor = action
        UIWindow.appearance().tintColor = action
        CaptureDiagnostics.mark("accent colour #7CB4FF set for UIKit and SwiftUI (buttons, menus, top bars, segments)")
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
            // Buttons, links and switches in a light blue that reads on the app's dark panels (operator 2026-12-25:
            // "the blue on dark background is hard to see"); iOS's default blue was too dim there. Yellow stays
            // the colour for "on / locked / selected". Same colour on Android (JustScopeColors.Action).
            ContentView().tint(.justScopeAction)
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

extension Color {
    /// The colour of things you can tap (#7CB4FF): contrast about 8.6:1 on black and 7:1 on the dark panels
    /// (WCAG asks 4.5:1). Also the manual's link colour and Android's JustScopeColors.Action.
    static let justScopeAction = Color(red: 0x7C / 255.0, green: 0xB4 / 255.0, blue: 0xFF / 255.0)
}
