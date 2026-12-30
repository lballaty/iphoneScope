//
// File: DigiScopeUITests/FullScreenDragTests.swift
// Description: Full-screen drags on the camera phone's picture (operator 2026-12-30 16:50 on the iPhone 13: "super slow
//              to react and unreliable ... the shutter speed doesn't work at all"). Real one-finger drags of known length
//              and speed, slow and fast, up, down and sideways, and the two-finger tap back to auto, in Scope (Back
//              Camera: custom exposure) and No scope (Back Dual Wide: the shutter limit). After each drag the big readout
//              must show the value the finger's travel gives (FullScreenGestureRules: 60 pt per EV, 12 pt per 1/3 stop of
//              shutter; custom exposure past 1/15 s since J3, the shutter limit no slower than 1/15 s), read while it is
//              still shown. Prints "UISIM FSDrag <step> PASS|FAIL
//              – …" lines. The device script Tools/DeviceTests/fsdrag.sh then checks every "drag ended" line in the app
//              log against the finger's travel at the lift, and reads the camera's [EXPOSURE_RESPONSE] times.
//              Camera role, full screen and no loupe set with -diagPutBackKeys (a launch argument would outrank the app's
//              own writes). Each test ends in auto exposure (two-finger tap); the No scope test also puts the shutter
//              limit back to Any (Expo tab), and fsdrag.sh puts the screen's own settings back as found.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fsdragfix)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J3/J14): custom-exposure drags go past 1/15 s; Slowest is a menu
//

import XCTest

final class FullScreenDragTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(scopeMode: String, fullScreen: Bool = true, panelTab: String? = nil) {
        var present: [String: Any] = ["cameraFullScreen": fullScreen, "cameraLoupe": false, "scopeMode": scopeMode]
        if let panelTab { present["panelTab"] = panelTab }
        let json = String(data: try! JSONSerialization.data(withJSONObject: ["present": present]), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-isRemoteMode", "NO", "-diagPutBackKeys", json]
        app.launch()
        XCTAssertTrue(app.otherElements["picture.visible"].waitForExistence(timeout: 30), "the live picture")
        sleep(3)
        let dismiss = app.buttons["fullScreen.gestureTip.dismiss"]
        if dismiss.exists { dismiss.tap() }
    }

    private var window: XCUIElement { app.mainWindow }

    private func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    private func label(_ id: String) -> String? {
        let e = app.descendants(matching: .any)[id].firstMatch
        return e.exists ? e.label : nil
    }

    private func report(_ step: String, _ ok: Bool, _ text: String) {
        print("UISIM FSDrag \(step) \(ok ? "PASS" : "FAIL") – \(text)")
        XCTAssertTrue(ok, "\(step): \(text)")
    }

    /// One drag from (x, y) by (dx, dy) points at `speed` points a second; the readout and its note just after the lift.
    private func drag(_ step: String, x: CGFloat, y: CGFloat, dx: CGFloat, dy: CGFloat, speed: CGFloat) -> (String?, String?) {
        at(x, y).press(forDuration: 0.05, thenDragTo: at(x + dx, y + dy), withVelocity: XCUIGestureVelocity(speed),
                       thenHoldForDuration: 0.05)
        let text = label("fullScreen.gestureReadout"), note = label("fullScreen.gestureReadoutNote")
        print("UISIM FSDrag \(step) readout '\(text ?? "none")' note '\(note ?? "none")' after \(Int(dx)),\(Int(dy)) pt at \(Int(speed)) pt/s")
        sleep(2)   // the camera's response line closes 1.5 s after the last command
        return (text, note)
    }

    private func backToAuto(_ step: String) {
        app.otherElements["picture.visible"].firstMatch.twoFingerTap()
        let text = label("fullScreen.gestureReadout")
        report(step, text?.contains("automatic") == true, "two-finger tap readout '\(text ?? "none")'")
        sleep(2)
    }

    /// "1/125 s · ISO 400" → seconds.
    private func shutter(_ readout: String?) -> Double? {
        guard let r = readout, let part = r.components(separatedBy: " s").first else { return nil }
        if part.hasPrefix("1/"), let n = Double(part.dropFirst(2)) { return 1 / n }
        return Double(part.replacingOccurrences(of: "Shutter limit ", with: ""))
    }

    private func iso(_ readout: String?) -> Double? {
        // The readout groups thousands ("ISO 7,616"; first device run 2026-12-30 20:48 failed to read it).
        readout?.components(separatedBy: "ISO ").last.flatMap {
            Double($0.filter { $0.isNumber || $0 == "." })
        }
    }

    /// Scope: Back Camera, custom exposure. Up/down EV in auto, sideways shutter with the 1/15 s cap, up/down in manual.
    func testScopeDragsTrackTheFinger() {
        launch(scopeMode: "scope")
        let w = window.frame
        let cx = w.width / 2, low = w.height - 140
        backToAuto("scope: auto first")

        var r = drag("scope: up 120 slow", x: cx, y: low, dx: 0, dy: -120, speed: 200)
        report("scope: up 120 slow", r.0 == "EV +2.0", "readout '\(r.0 ?? "none")', expected EV +2.0 (0 + 120/60)")
        r = drag("scope: down 300 fast", x: cx, y: low - 320, dx: 0, dy: 300, speed: 1500)
        report("scope: down 300 fast", r.0 == "EV −3.0", "readout '\(r.0 ?? "none")', expected EV −3.0 (2 − 5, clamped)")
        r = drag("scope: up 60 fast", x: cx, y: low, dx: 0, dy: -60, speed: 1200)
        report("scope: up 60 fast", r.0 == "EV −2.0", "readout '\(r.0 ?? "none")', expected EV −2.0")
        r = drag("scope: up 400 fast", x: cx, y: low, dx: 0, dy: -400, speed: 2000)
        report("scope: up 400 fast", r.0 == "EV +3.0", "readout '\(r.0 ?? "none")', expected EV +3.0 (clamped)")
        backToAuto("scope: auto after up/down")

        // Sideways left, far: slower and slower, now past 1/15 s (J3: the live view stays at 1/15 s, the photo takes the
        // slower shutter), and the note says so.
        r = drag("scope: left 300 slow", x: w.width - 40, y: low - 100, dx: -300, dy: 0, speed: 250)
        let slowLeft = shutter(r.0)
        let past = slowLeft.map { $0 > 1.0 / 15 * 1.05 } ?? false
        report("scope: left 300 goes past 1/15 s, the note says the live view stays at 1/15 s",
               past && (r.1?.contains("live view 1/15") == true || r.1?.contains("Long exposure") == true),
               "readout '\(r.0 ?? "none")' note '\(r.1 ?? "none")'")
        // Right 120 pt = 10 steps (3 1/3 stops) faster: the shutter about a tenth of what it was.
        r = drag("scope: right 120 fast", x: 60, y: low - 100, dx: 120, dy: 0, speed: 1500)
        let tenth = shutter(r.0).flatMap { d in slowLeft.map { d / $0 } }
        report("scope: right 120 = 10 steps faster", tenth.map { $0 > 0.085 && $0 < 0.12 } ?? false,
               "readout '\(r.0 ?? "none")', ratio \(tenth.map { String(format: "%.3f", $0) } ?? "?") (expected about 0.1)")
        // Manual now: up/down moves ISO, and the shutter carries on at ISO's limit, so brightness always changes.
        func product(_ s: String?) -> Double? { shutter(s).flatMap { d in iso(s).map { d * $0 } } }
        let before = product(r.0)
        r = drag("scope: up 60 in manual", x: cx, y: low, dx: 0, dy: -60, speed: 400)
        let ratio = product(r.0).flatMap { a in before.map { a / $0 } }
        report("scope: up 60 in manual is one stop brighter", ratio.map { abs($0 - 2) < 0.15 } ?? false,
               "readout '\(r.0 ?? "none")', shutter × ISO ×\(ratio.map { String(format: "%.2f", $0) } ?? "?")")
        // Up 300 more (5 stops): past ISO's ceiling the shutter gets longer, at most the camera's own longest (1 s on the
        // iPhone 12/13; this drag never starts a Long exposure).
        let shutterMid = shutter(r.0)
        r = drag("scope: up 300 in manual", x: cx, y: low, dx: 0, dy: -300, speed: 800)
        let longer = shutter(r.0).flatMap { d in shutterMid.map { d > $0 * 1.1 && d <= 1.0 + 1e-4 } } ?? false
        report("scope: up 300 in manual goes on into a longer shutter, at most the camera's longest", longer,
               "readout '\(r.0 ?? "none")' note '\(r.1 ?? "none")' (before \(shutterMid.map { "1/\(Int((1 / $0).rounded()))" } ?? "?"))")
        // Down 540 (9 stops): ISO to its floor, then a faster shutter (the first run stopped at −3 stops: ISO 952).
        let shutterBefore = shutter(r.0)
        r = drag("scope: down 540 in manual", x: cx, y: 60, dx: 0, dy: 540, speed: 1200)
        let faster = shutter(r.0).flatMap { d in shutterBefore.map { d < $0 * 0.9 } } ?? false
        report("scope: down 540 in manual goes on with the shutter at ISO's floor", faster && iso(r.0).map { $0 < 60 } == true,
               "readout '\(r.0 ?? "none")' note '\(r.1 ?? "none")' (ISO at its floor and a shutter faster than \(shutterBefore.map { "1/\(Int((1 / $0).rounded()))" } ?? "?"))")
        backToAuto("scope: auto at the end")
    }

    /// No scope: Back Dual Wide, no custom exposure: sideways sets the shutter limit, with the same 1/15 s cap.
    func testNoScopeShutterLimitDrags() {
        launch(scopeMode: "noScope")
        let w = window.frame
        let low = w.height - 140
        backToAuto("no scope: auto first")
        var r = drag("no scope: left 300", x: w.width - 40, y: low - 100, dx: -300, dy: 0, speed: 300)
        report("no scope: left 300 limit stops at 1/15 s", r.0 == "Shutter limit 1/15" && r.1?.contains("Slowest while dragging") == true,
               "readout '\(r.0 ?? "none")' note '\(r.1 ?? "none")'")
        r = drag("no scope: right 96", x: 60, y: low - 100, dx: 96, dy: 0, speed: 1200)
        report("no scope: right 96 = 8 steps faster (1/100)", r.0 == "Shutter limit 1/100" && r.1?.contains("auto exposure") == true,
               "readout '\(r.0 ?? "none")' note '\(r.1 ?? "none")'")
        backToAuto("no scope: auto at the end")

        // The shutter limit back to Any (the two-finger tap puts back only what this launch's drags changed).
        launch(scopeMode: "noScope", fullScreen: false, panelTab: "Expo")
        // Slowest is a menu since J14 (nine choices, 1/15 … 1/2000): open it, choose Any, read the menu's value back.
        let picker = app.descendants(matching: .any).matching(identifier: "shutterLimitPicker").firstMatch
        if picker.waitForExistence(timeout: 5) {
            picker.tap()
            let any = app.buttons["Any"]
            if any.waitForExistence(timeout: 3) { any.tap() }
        }
        sleep(1)
        let shown = [picker.label, picker.value as? String ?? ""].joined(separator: " ")
        report("no scope: shutter limit back to Any", picker.exists && shown.contains("Any"), "Slowest menu \(picker.exists ? "shows '\(shown)'" : "not found")")
    }
}
