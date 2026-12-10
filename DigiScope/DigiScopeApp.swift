//
// File: DigiScope/DigiScopeApp.swift
// Description: App entry point for DigiScope, a minimal digiscoping camera.
//              Records app state changes (on screen / in the background) in the diagnostics log,
//              so a blank screen or an interrupted capture can be matched to what the app was doing.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-10 by Claude Opus 5.5 (iphonescope lead-7fdc9f): app state logging
//

import SwiftUI
import UIKit

@main
struct DigiScopeApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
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
            CaptureDiagnostics.mark("app \(name), battery \(battery < 0 ? "unknown" : "\(Int(battery * 100))%")")
        }
    }
}
