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
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): the fixed accent replaced by the theme's Action colour (ThemeStore, ThemeRoot)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): Color.justScopeAction removed (the screens use .themeAction)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//               uncaught-exception handler installed first (DiagnosticsLog.installExceptionHandler)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               Mac: View › Remote / Review and the Remote menu (MacModeCommands)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               Mac: battery from macOS in the app-state line
//

import SwiftUI
import UIKit

@main
struct DigiScopeApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Before anything else can raise: an uncaught Objective-C exception (build 8's iPhone 13 crash) is written to
        // the always-on log, flushed, and named by the next launch (DiagnosticsLog.installExceptionHandler).
        DiagnosticsLog.installExceptionHandler()
        // First thing: the always-on log, so the start and the previous session's end are recorded.
        DiagnosticsLog.shared.start()
        // Buttons, menus, top-bar items and segmented controls drawn by UIKit take the window's tint, not SwiftUI's
        // .tint(): without this they stayed iOS's default blue (operator 2026-12-25: "it's the same as it was"). The
        // colour is the theme's Action colour (Design/Themes.md; Standard #7CB4FF), set again on every theme change,
        // for every open window too (ThemeStore.apply).
        MainActor.assumeIsolated { ThemeStore.shared.apply(reason: "launch") }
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
            // Buttons, links and switches in the theme's Action colour (Standard: a light blue that reads on the app's
            // dark panels, operator 2026-12-25: "the blue on dark background is hard to see"), with the theme's text
            // size and weight (ThemeStore.swift). Same roles on Android (Design/Themes.md).
            ContentView().modifier(ThemeRoot())
        }
        #if targetEnvironment(macCatalyst)
        .commands {
            // View › Remote / Review and the Remote menu (MacRemote.swift); the Photo menu while reviewing.
            MacModeCommands()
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
            CaptureDiagnostics.mark("app \(name), \(DeviceKind.isMac ? MacPowerRule.logText(MacPower.reading()) : "battery \(battery < 0 ? "unknown" : "\(Int(battery * 100))%")")")
        }
    }
}
// The colour of things you can tap is the theme's Action role: `.themeAction` (ThemeStore.swift), taken from the theme
// in the environment, so the remote's followed theme and Night are honoured (the old static Color.justScopeAction read
// only this phone's own choice).
