//
// File: DigiScopeUITests/PinchUserTests.swift
// Description: Pinch on the camera phone's live picture (operator 2026-12-18): a person spreads two fingers on the
//              picture, then pinches them together. The device suite's pinch.sh checks the app log for the two
//              "touch: two-finger pinch zoom a → b (camera phone)" lines (zoom up, then down). XCUITest cannot make a
//              three-finger gesture, so three-finger focus is checked by hand (Design/Manual-Test-Playbook.md) and its
//              arithmetic on the Mac (PinchMappingCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-18)
// Created: 2026-12-18
//

import XCTest

final class PinchUserTests: XCTestCase {
    func testTwoFingerPinchZoomsInAndOut() {
        let app = XCUIApplication()
        app.launchArguments = ["-isRemoteMode", "NO", "-diagCapture", "YES", "-diagUITest", "YES",
                               "-panelTab", "Zoom", "-cameraFullScreen", "NO"]
        app.launch()
        let picture = app.otherElements["picture.visible"]
        XCTAssertTrue(picture.waitForExistence(timeout: 20), "the live picture")
        sleep(2)
        picture.pinch(withScale: 2.5, velocity: 1.5)
        sleep(2)
        picture.pinch(withScale: 0.5, velocity: -1.5)
        sleep(2)
    }
}
