//
// File: DigiScopeUITests/ReviewClipShots.swift
// Description: Drives the App Review clip retakes (C7: 03 the remote connecting, 04 the remote in use, and the camera
//              phone's side of 07 the Mac remote) and the App Store screenshots (C4b) on real devices while their screens
//              are recorded over the cable. Camera: the iPhone 13; remote: the iPad Pro (iPads are remote-only).
//              The camera is put in Single mode with Auto focus first. No test strip (-diagUITest off), so nothing
//              test-only is in frame. Prints "C7MARK <shot> <event> <unix time>" so recordings can be trimmed to the
//              action; C4b screenshots are kept as XCTAttachments named "C4b-<side>-<NN>-<what>".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb C7/C4b worker)
// Created: 2026-12-29
//

import XCTest

final class ReviewClipShots: XCTestCase {
    private let app = XCUIApplication()
    private let camera = ProcessInfo.processInfo.environment["C7_CAMERA_NAME"] ?? "iPhone 13"
    /// Clean frames: panel shown, no grid; English labels. Launch arguments only, so nothing is saved by them.
    private let look = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-showGrid", "NO"]

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private func mark(_ shot: String, _ event: String) {
        print("C7MARK \(shot) \(event) \(Date().timeIntervalSince1970)")
    }

    private func pause(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    private func centre() -> XCUICoordinate {
        let f = app.windows.firstMatch.frame
        return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.minY + f.height * 0.38))
    }

    private func launchCamera() {
        app.launchArguments = ["-diagCapture", "YES", "-isRemoteMode", "NO", "-cameraFullScreen", "NO"] + look
        app.launch()
        XCTAssertTrue(app.buttons["Shutter"].firstMatch.waitForExistence(timeout: 25), "camera screen")
    }

    private func launchRemote() -> XCUIElement {
        app.launchArguments = ["-diagCapture", "YES", "-isRemoteMode", "YES", "-remoteFullScreen", "NO",
                               "-diagLinkPreferCamera", camera] + look
        app.launch()
        return app.descendants(matching: .any)["remote.camera"].firstMatch
    }

    private func tab(_ name: String) {
        let b = app.descendants(matching: .any)["panelTabs"].firstMatch.buttons[name]
        if b.waitForExistence(timeout: 5) { b.tap(); pause(0.8) } else { print("C7INFO tab \(name) not on screen") }
    }

    /// Single mode (the segmented row that holds "Burst") and Auto focus, then the Shoot tab.
    private func singleAndAuto() {
        tab("Shoot")
        var done = false
        let single = app.buttons["Single"].firstMatch
        if single.waitForExistence(timeout: 4) { single.tap(); done = true; pause(0.6) }
        print("C7INFO single tapped: \(done) selected: \(single.exists ? single.isSelected : false)")
        tab("Focus")
        let auto = app.buttons["Auto"].firstMatch
        if auto.waitForExistence(timeout: 4), auto.isHittable { auto.tap(); pause(0.8) }
        print("C7INFO auto focus tapped: \(auto.exists)")
        tab("Shoot")
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        print("C7INFO screenshot \(name)")
    }

    // MARK: Device checks

    /// Cooling the camera phone without losing it to Auto-Lock (at most 5 min on the iPhone 13, and nobody is there to
    /// unlock it): justScope goes to the background (its camera stops), and a tap on the status bar of the Home Screen,
    /// which does nothing, keeps the phone awake every 40 s for C7_AWAKE seconds.
    func testKeepAwakeCooling() throws {
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let total = Double(ProcessInfo.processInfo.environment["C7_AWAKE"] ?? "900") ?? 900
        let start = Date()
        while Date().timeIntervalSince(start) < total {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.012)).tap()
            let t = ProcessInfo.processInfo.thermalState
            let name = [ProcessInfo.ThermalState.nominal: "nominal", .fair: "fair", .serious: "serious", .critical: "critical"][t] ?? "?"
            print("C7INFO awake tap \(Int(Date().timeIntervalSince(start))) s thermal \(name)")
            if ProcessInfo.processInfo.environment["C7_UNTIL_COOL"] == "1", t.rawValue <= ProcessInfo.ThermalState.fair.rawValue,
               Date().timeIntervalSince(start) > 60 {
                print("C7INFO cool enough: \(name)")
                return
            }
            pause(40)
        }
    }

    /// The device's battery level as the status bar says it (the iPad Pro is on battery: used only above 30%).
    func testBatteryLevel() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let items = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'battery'"))
        for e in items.allElementsBoundByIndex.prefix(4) { print("C7INFO battery: \(e.label) \(e.value ?? "")") }
        print("C7INFO battery level (UIDevice in runner): see status bar lines above")
    }

    /// Hand-back: deletes exactly the Photos items test mode recorded (-diagDeleteTestPhotos) and confirms iOS's alert.
    func testDeleteTestPhotos() throws {
        app.launchArguments = ["-diagCapture", "YES", "-isRemoteMode", ProcessInfo.processInfo.environment["C7_REMOTE"] ?? "NO",
                               "-diagDeleteTestPhotos", "YES", "-diagLinkPreferCamera", "none"] + look
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let delete = springboard.buttons["Delete"].firstMatch
        if delete.waitForExistence(timeout: 20) {
            print("C7INFO delete alert: \(springboard.alerts.firstMatch.label)")
            delete.tap()
            print("C7INFO delete confirmed")
        } else {
            print("C7INFO no delete alert within 20 s")
        }
        pause(4)
    }

    // MARK: C7

    /// The camera phone: Single mode and Auto focus, then held open (awake, lit) while it is recorded.
    func testCameraHold() throws {
        launchCamera()
        singleAndAuto()
        mark("cam", "ready")
        pause(Double(ProcessInfo.processInfo.environment["C7_HOLD"] ?? "100") ?? 100)
    }

    func test03RemoteConnect() throws {
        mark("03", "start")
        let connected = launchRemote()
        XCTAssertTrue(connected.waitForExistence(timeout: 75), "connected to the camera")
        mark("03", "connected")
        print("C7INFO 03 connected label: \(connected.label)")
        pause(6)
        mark("03", "end")
    }

    func test04RemoteInUse() throws {
        let connected = launchRemote()
        XCTAssertTrue(connected.waitForExistence(timeout: 75), "connected to the camera")
        print("C7INFO 04 connected label: \(connected.label)")
        tab("Shoot")
        pause(3)
        mark("04", "start")
        centre().tap()
        pause(3)
        mark("04", "shutter")
        let shutter = app.buttons["Shutter"].firstMatch
        XCTAssertTrue(shutter.waitForExistence(timeout: 5), "Shutter")
        shutter.tap()
        pause(9)
        mark("04", "end")
    }

    // MARK: C4b

    /// The iPhone 13 as the camera, live frames: the tabs, then a photo and the just-taken photo.
    func testC4bCamera() throws {
        launchCamera()
        singleAndAuto()
        pause(2)
        shot("C4b-camera-01-shoot")
        tab("Focus"); pause(1.5); shot("C4b-camera-02-focus")
        tab("Zoom"); pause(1.5); shot("C4b-camera-03-zoom")
        tab("Colour"); pause(1.5); shot("C4b-camera-04-colour")
        tab("Expo"); pause(1.5); shot("C4b-camera-05-exposure")
        tab("Shoot"); pause(1)
        let shutter = app.buttons["Shutter"].firstMatch
        if shutter.waitForExistence(timeout: 5) { shutter.tap() }
        pause(1.2); shot("C4b-camera-06-photo-taken")
        pause(2.5); shot("C4b-camera-07-after-photo")
        pause(2)
    }

    /// The iPad Pro as the remote of the iPhone 13: the live picture and controls, then a photo arriving.
    func testC4bRemote() throws {
        let connected = launchRemote()
        XCTAssertTrue(connected.waitForExistence(timeout: 75), "connected to the camera")
        tab("Shoot"); pause(3)
        shot("C4b-remote-01-shoot")
        tab("Focus"); pause(1.5); shot("C4b-remote-02-focus")
        tab("Zoom"); pause(1.5); shot("C4b-remote-03-zoom")
        tab("Colour"); pause(1.5); shot("C4b-remote-04-colour")
        tab("Shoot"); pause(1)
        let shutter = app.buttons["Shutter"].firstMatch
        if shutter.waitForExistence(timeout: 5) { shutter.tap() }
        pause(2); shot("C4b-remote-05-photo-taken")
        pause(4); shot("C4b-remote-06-photo-arrived")
        pause(2)
    }
}
