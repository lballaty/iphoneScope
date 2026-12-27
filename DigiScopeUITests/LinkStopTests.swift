//
// File: DigiScopeUITests/LinkStopTests.swift
// Description: Device regression for the link crash fixed in 0847b60 (RemoteLink.retire): stopping the link while
//              connected released an MCSession with its delegate still set (EXC_BAD_ACCESS in session(_:peer:didChange:)).
//              On the remote, connected to the camera phone, ⋯ → "Use this phone as camera" stops the link while
//              connected; the app must still be running and show the camera screen. Run twice (connect, switch, back
//              to remote and connect again). Run by Tools/DeviceTests/linkstop.sh, which also checks the remote's log for
//              "link: stopped while connected to …" and no new crash report.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9)
// Created: 2026-12-26
//

import XCTest
import UIKit

final class LinkStopTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    func testSwitchToCameraWhileConnectedDoesNotCrash() throws {
        let u = UserSimulation(role: .remote)
        for round in 1...2 {
            try u.launch()   // waits until the remote shows a connected camera's controls
            u.menu("Use this phone as camera")
            let shutter = u.app.buttons["Shutter"].firstMatch
            let camera = shutter.waitForExistence(timeout: 20)
            let alive = u.app.state == .runningForeground
            u.report("round \(round): switched to camera while connected", ok: alive && camera,
                     "app \(alive ? "running" : "NOT running (state \(u.app.state.rawValue))"), camera screen \(camera ? "shown" : "not shown")")
            sleep(3)
            let still = u.app.state == .runningForeground
            u.report("round \(round): still running 3 s later", ok: still, "state \(u.app.state.rawValue)")
            // And back: the camera's ⋯ menu has the switch on its top level too (2026-12-27; it was inside About and
            // diagnostics, where the operator could not find it). The remote screen must come back.
            if camera {
                let back = u.app.buttons["menu.switchRole"].firstMatch
                u.tap("menu")
                let found = back.waitForExistence(timeout: 5)
                if found { back.tap() } else { u.app.closeMenuTap() }
                // The remote screen: its waiting-screen button while it looks for the camera, or (already connected
                // again) its own ⋯ top-level row "Use this phone as camera".
                var remote = u.app.buttons["remote.switchToCamera"].firstMatch.waitForExistence(timeout: 10)
                if !remote {
                    u.tap("menu")
                    remote = u.app.buttons["Use this phone as camera"].firstMatch.waitForExistence(timeout: 5)
                    u.app.closeMenuTap()
                }
                u.report("round \(round): switched back to remote from the camera's ⋯ top level", ok: found && remote,
                         "row \(found ? "found on the top level" : "NOT on the top level"), remote screen \(remote ? "shown" : "not shown")")
            }
            u.app.terminate()
        }
        u.summary("link stop while connected")
    }
}
