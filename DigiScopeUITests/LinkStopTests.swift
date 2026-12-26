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
            u.app.terminate()
        }
        u.summary("link stop while connected")
    }
}
