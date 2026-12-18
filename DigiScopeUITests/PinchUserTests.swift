//
// File: DigiScopeUITests/PinchUserTests.swift
// Description: Pinch on the live picture (operator 2026-12-18), on the camera phone and on the remote: a person
//              spreads two fingers on the picture, then pinches them together. The device suite's pinch.sh checks the app log for the two
//              "touch: two-finger pinch zoom a → b (camera phone)" lines (zoom up, then down). XCUITest cannot make a
//              three-finger gesture, so three-finger focus is checked by hand (Design/Manual-Test-Playbook.md) and its
//              arithmetic on the Mac (PinchMappingCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-18)
// Created: 2026-12-18
//

import XCTest

final class PinchUserTests: XCTestCase {
    /// The camera phone's own picture.
    func testTwoFingerPinchZoomsInAndOut() { pinch(remote: false) }

    /// The remote's picture (an iPad or iPhone connected to the camera phone): the zoom goes to the camera phone.
    func testTwoFingerPinchOnTheRemote() { pinch(remote: true) }

    private func pinch(remote: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-isRemoteMode", remote ? "YES" : "NO", "-diagCapture", "YES", "-diagUITest", "YES",
                               "-panelTab", "Zoom", "-cameraFullScreen", "NO", "-remoteFullScreen", "NO"]
        app.launch()
        let picture = app.otherElements["picture.visible"]
        XCTAssertTrue(picture.waitForExistence(timeout: 30), "the live picture")
        // The remote shows the camera's picture only once connected.
        sleep(remote ? 8 : 2)
        picture.pinch(withScale: 2.5, velocity: 1.5)
        sleep(2)
        picture.pinch(withScale: 0.5, velocity: -1.5)
        sleep(2)
    }
}
