//
// File: DigiScopeUITests/UserSimulation.swift
// Description: Shared driver for the user-simulation UI tests: launches justScope in the camera or
//              remote role with real-touch automation, marks each step in the app's own log (the
//              app's hidden UI-test bridge: diag.mark / diag.check / diag.state), reads the camera's
//              readback and what the screen shows, and records PASS/FAIL per step without stopping the
//              run. Each step's result is printed as "UISIM <role> <step> PASS|FAIL …" so the runner
//              script (Tools/DeviceTests) can summarise it, and the app logs the same step ID.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
// Created: 2026-12-11
//

import XCTest

/// One role (camera phone or remote) driven like a person would.
final class UserSimulation {
    enum Role: String { case camera, remote }

    let role: Role
    let app = XCUIApplication()
    private(set) var passed = 0
    private(set) var failed: [String] = []
    private var stepName = ""

    init(role: Role) { self.role = role }

    // MARK: Launch

    func launch(extra: [String] = []) throws {
        // UISIM_FAKE_CAMERA=1 (runner): the remote works against its built-in sample camera (no
        // camera phone; the device readback then says "no camera"), for checking the tests themselves.
        let fake = ProcessInfo.processInfo.environment["UISIM_FAKE_CAMERA"] == "1" && role == .remote
        // Numbers on screen follow the phone's region since Build 7 (1.5× or 1,5×); the tests read them as en_US.
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-AppleLocale", "en_US",
                               "-isRemoteMode", role == .remote ? "YES" : "NO"] + (fake ? ["-diagFakeRemote", "YES"] : []) + extra
        app.launch()
        if role == .remote {
            // The remote shows its controls once the camera phone is connected and has sent its state.
            let panel = app.segmentRow("panelTabs")
            let connected = waitFor(panel, 45) || waitFor(app.buttons["Focus"], 5)
            _ = try XCTUnwrap(connected ? true : nil, "The remote never showed its controls. A connected camera is required.")
        } else {
            _ = waitFor(app.buttons["Shutter"], 20)
        }
        sleep(2)
        let id = try XCTUnwrap(markStep(), "The UI-test bridge did not advance to its first step")
        print("UISIM \(role.rawValue) \(id) bridge baseline begin")
        _ = try XCTUnwrap(checkStep(id)["step"], "The camera did not acknowledge the initial bridge step \(id)")
    }

    @discardableResult
    func waitFor(_ e: XCUIElement, _ seconds: Double) -> Bool { e.waitForExistence(timeout: seconds) }

    func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    /// A person's pause between touches: 150–600 ms.
    func humanPause(_ rng: inout SeededRandom) { pause(Double(rng.next(in: 150...600)) / 1000) }

    // MARK: The bridge

    private var stateElement: XCUIElement { app.descendants(matching: .any)["diag.state"].firstMatch }

    /// The hidden state as key → value.
    func state() -> [String: String] {
        guard stateElement.exists else { return [:] }
        var out: [String: String] = [:]
        for part in stateElement.label.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1)
            if kv.count == 2 { out[String(kv[0])] = String(kv[1]) }
        }
        return out
    }

    private func tapBridge(_ id: String) -> Bool {
        let e = app.buttons[id].firstMatch
        guard e.waitForExistence(timeout: 3), e.isHittable else { return false }
        e.tap()
        return true
    }

    private func markStep() -> String? {
        guard let before = state()["current"], tapBridge("diag.mark") else { return nil }
        let deadline = Date().addingTimeInterval(2)
        repeat {
            if let current = state()["current"], current != before { return current }
            pause(0.1)
        } while Date() < deadline
        return nil
    }

    private func checkStep(_ id: String) -> [String: String] {
        guard tapBridge("diag.check") else { return [:] }
        let deadline = Date().addingTimeInterval(6)
        repeat {
            let current = state()
            if current["step"] == id { return current }
            pause(0.2)
        } while Date() < deadline
        return [:]
    }

    /// Runs one step: mark, the person's action, wait, check; returns the readback (empty on failure).
    @discardableResult
    func step(_ name: String, settle: Double = 1.2, until: (([String: String]) -> Bool)? = nil, maxWait: Double = 8,
              _ action: () -> Void, expect: ([String: String]) -> [Check] = { _ in [] }) -> [String: String] {
        stepName = name
        guard let id = markStep() else {
            report(name, ok: false, "the UI-test bridge did not advance; action was not sent")
            return [:]
        }
        print("UISIM \(role.rawValue) \(id) \(name) begin")
        action()
        // Lens, exposure and white balance changes land at a frame boundary: wait two frames.
        let frame = Double(state()["shown.duration"] ?? "0") ?? 0
        pause(max(settle, 2 * frame + 0.3))
        if let until {
            let start = Date()
            while Date().timeIntervalSince(start) < maxWait, !until(state()) { pause(0.2) }
        }
        var s = checkStep(id)
        guard !s.isEmpty else {
            report("\(id) \(name)", ok: false, "no readback from the camera for \(id) within 6 s (last: \(state()["step"] ?? "none"))")
            return [:]
        }
        // (b) What the screen shows must agree with the camera within 1 s.
        var checks: [Check] = []
        let shownAt = Date()
        repeat {
            s = state()
            checks = expect(s) + agreement(s)
            if checks.allSatisfy(\.ok) { break }
            pause(0.2)
        } while Date().timeIntervalSince(shownAt) < 1.0
        let bad = checks.filter { !$0.ok }
        report("\(id) \(name)", ok: bad.isEmpty,
               bad.isEmpty ? "\(checks.count) checks; lens \(s["dev.lens"] ?? "?") \(s["dev.focus"] ?? "?"), exposure \(s["dev.exposure"] ?? "?"), zoom \(s["dev.zoom"] ?? "?")"
                           : bad.map { "\($0.what): expected \($0.expected), got \($0.actual)" }.joined(separator: "; "))
        return s
    }

    func report(_ step: String, ok: Bool, _ text: String) {
        if ok { passed += 1 } else { failed.append(step) }
        print("UISIM \(role.rawValue) \(step) \(ok ? "PASS" : "FAIL") – \(text)")
        if !ok { XCTContext.runActivity(named: "FAIL \(step): \(text)") { _ in } }
    }

    func summary(_ test: String) {
        // The remote writes its second independent display sample one second after readback.
        pause(1.2)
        print("UISIM \(role.rawValue) SUMMARY \(test): \(passed + failed.count) steps, \(passed) PASS, \(failed.count) FAIL" +
              (failed.isEmpty ? "" : "; failed: " + failed.joined(separator: ", ")))
        XCTAssertTrue(failed.isEmpty, "\(failed.count) steps failed: \(failed.joined(separator: ", "))")
    }

    // MARK: Checks

    struct Check { var what: String; var expected: String; var actual: String; var ok: Bool }

    static func num(_ s: [String: String], _ k: String) -> Double? { s[k].flatMap(Double.init) }

    static func near(_ what: String, _ expected: Double, _ actual: Double?, _ tol: Double) -> Check {
        Check(what: what, expected: String(format: "%.4g ±%.3g", expected, tol), actual: actual.map { String(format: "%.4g", $0) } ?? "nothing",
              ok: actual.map { abs($0 - expected) <= tol } ?? false)
    }

    static func rel(_ what: String, _ expected: Double, _ actual: Double?, _ f: Double) -> Check {
        Check(what: what, expected: String(format: "%.4g ±%.0f%%", expected, f * 100), actual: actual.map { String(format: "%.4g", $0) } ?? "nothing",
              ok: actual.map { abs($0 - expected) <= abs(expected) * f + 1e-9 } ?? false)
    }

    static func same(_ what: String, _ expected: String, _ actual: String?) -> Check {
        Check(what: what, expected: expected, actual: actual ?? "nothing", ok: actual == expected)
    }

    /// Every step: the state the screen renders equals the camera app's state; held values equal the
    /// device; the on-screen value labels equal the device.
    func agreement(_ s: [String: String]) -> [Check] {
        var out: [Check] = []
        for k in ["focusHeld", "manual", "aeLock", "wb", "mode", "raw", "stabilize", "trigger", "armed", "haze", "detail",
                  "contrast", "shadows", "highlights", "repeat", "every", "batteryStop", "timelapse", "night", "screenOff", "enhanced"] {
            out.append(Self.same("shown \(k)", s["cam.\(k)"] ?? "nothing", s["shown.\(k)"]))
        }
        if let z = Self.num(s, "dev.zoom") {
            out.append(Self.near("shown zoom", z, Self.num(s, "shown.zoom"), 0.02))
            if let label = onScreenNumber("value.Zoom") { out.append(Self.near("Zoom value on screen", z, label, 0.06)) }
        }
        // Manual exposure retains the user's compensation for the next Auto session.
        let biasSource = s["cam.manual"] == "true" ? "cam.bias" : "dev.bias"
        if let b = Self.num(s, biasSource) { out.append(Self.near("shown EV", b, Self.num(s, "shown.bias"), 0.06)) }
        if s["cam.focusHeld"] == "true", let lens = Self.num(s, "dev.lens") {
            out.append(Self.near("shown lens", lens, Self.num(s, "shown.lens"), 0.006))
            if let label = onScreenNumber("value.Focus") { out.append(Self.near("Focus value on screen", lens, label, 0.006)) }
        }
        if s["cam.manual"] == "true" || s["cam.aeLock"] == "true", let iso = Self.num(s, "dev.iso") {
            out.append(Self.rel("shown ISO", iso, Self.num(s, "shown.iso"), 0.03))
            if s["cam.manual"] == "true", let label = onScreenNumber("value.ISO") { out.append(Self.rel("ISO value on screen", iso, label, 0.03)) }
        }
        if s["cam.wb"] == "Manual", let t = Self.num(s, "dev.temperature") {
            out.append(Self.rel("shown temperature", t, Self.num(s, "shown.temperature"), 0.02))
            if let label = onScreenNumber("value.Temp") { out.append(Self.rel("Temp value on screen", t, label, 0.02)) }
        }
        return out
    }

    /// A value label on screen ("0.400", "2.5×", "+1.0", "4500K") as a number; nil if not shown.
    func onScreenNumber(_ id: String) -> Double? {
        let e = app.staticTexts[id].firstMatch
        guard e.exists else { return nil }
        let cleaned = e.label.filter { "0123456789.-+".contains($0) }
        return Double(cleaned.replacingOccurrences(of: "+", with: ""))
    }

    // MARK: Touch helpers (all real touches)

    func button(_ label: String) -> XCUIElement { app.buttons[label].firstMatch }

    func tap(_ label: String) {
        let b = button(label)
        if waitFor(b, 3) { b.tap() } else { report(stepName, ok: false, "button “\(label)” not on screen") }
    }

    /// The segmented control that has a segment called `member`.
    func segmented(containing member: String) -> XCUIElement? {
        for c in app.allSegmentRows where c.buttons[member].exists { return c }
        return nil
    }

    func segment(_ label: String, in member: String) {
        guard let c = segmented(containing: member) else { return report(stepName, ok: false, "segmented control with “\(member)” not on screen") }
        c.buttons[label].tap()
    }

    func showTab(_ name: String) {
        guard let c = segmented(containing: "Focus"), c.buttons["Shoot"].exists else {
            return report("tab \(name)", ok: false, "tab bar not on screen")
        }
        if !c.buttons[name].isSelected { c.buttons[name].tap(); pause(0.5) }
    }

    func slider(_ title: String) -> XCUIElement { app.sliders["slider.\(title)"].firstMatch }

    /// Drag the slider's thumb with a finger from where it is to a position (0...1 of its width).
    func dragSlider(_ title: String, to position: Double, releaseOutside: Bool = false) {
        let s = slider(title)
        guard waitFor(s, 3) else { return report(stepName, ok: false, "slider \(title) not on screen") }
        let current = Double(s.normalizedSliderPosition)
        let from = s.coordinate(withNormalizedOffset: CGVector(dx: current, dy: 0.5))
        let to = s.coordinate(withNormalizedOffset: CGVector(dx: position, dy: releaseOutside ? 4.0 : 0.5))
        from.press(forDuration: 0.15, thenDragTo: to)
    }

    func adjustSlider(_ title: String, to position: Double) {
        let s = slider(title)
        guard waitFor(s, 3) else { return report(stepName, ok: false, "slider \(title) not on screen") }
        s.adjust(toNormalizedSliderPosition: CGFloat(position))
    }

    func tapSliderTrack(_ title: String, at position: Double) {
        let s = slider(title)
        guard waitFor(s, 3) else { return report(stepName, ok: false, "slider \(title) not on screen") }
        s.coordinate(withNormalizedOffset: CGVector(dx: position, dy: 0.5)).tap()
    }

    func toggle(_ label: String) {
        let t = app.switches[label].firstMatch
        if !t.waitForExistence(timeout: 1.5) {
            // An on/off button (Armed, beside the trigger) rather than a switch.
            let b = app.buttons[label].firstMatch
            guard waitFor(b, 2) else { return report(stepName, ok: false, "switch “\(label)” not on screen") }
            b.tap()
            return
        }
        // The switch itself is at the right end of the row.
        t.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    }

    /// The Colour or Shoot tab's More… card (less-used settings), opened and closed with its buttons.
    func openMore() {
        let b = app.buttons["more"].firstMatch
        guard waitFor(b, 3) else { return report(stepName, ok: false, "More… button not on screen") }
        b.tap()
        pause(1.0)
    }

    func closeMore() {
        let b = app.buttons["Done"].firstMatch
        guard waitFor(b, 3) else { return report(stepName, ok: false, "More… card's Done not on screen") }
        b.tap()
        pause(0.8)
    }

    func switchIsOn(_ label: String) -> Bool? {
        let t = app.switches[label].firstMatch
        guard t.exists else { return nil }
        return (t.value as? String) == "1"
    }

    func menu(_ item: String) {
        tap("menu")
        let i = app.buttons[item].firstMatch
        if waitFor(i, 3) { i.tap() } else {
            report(stepName, ok: false, "menu item “\(item)” not found")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
        }
        pause(0.5)
    }

    /// The visible picture's frame on screen (from the app's marker).
    var pictureFrame: CGRect {
        let e = app.descendants(matching: .any)["picture.visible"].firstMatch
        return e.exists ? e.frame : .zero
    }

    func point(_ p: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }

    /// A point of the visible picture (0...1 each way).
    func picturePoint(_ x: Double, _ y: Double) -> XCUICoordinate {
        let r = pictureFrame
        return point(CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y))
    }
}

/// Small seeded generator, so a random user session can be replayed exactly (SplitMix64).
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func nextUInt() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func next(in range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(nextUInt() % UInt64(range.count))
    }
    mutating func unit() -> Double { Double(nextUInt() % 10_000) / 10_000 }
}

extension XCUIApplication {
    /// The app's rows of choices (FitSegments, Build 7): XCUITest sees them as groups, not segmented controls, so they
    /// are found by the identifier their Picker had. Segments are buttons with the selected trait, as before.
    static let segmentRowIDs = ["panelTabs", "tapActionPicker", "exposureModePicker", "shutterLimitPicker", "colourViewPicker",
                                "hazePicker", "whiteBalancePicker", "triggerPicker", "luckyTargetPicker", "modePicker",
                                "timerPicker", "destinationPicker"]

    func segmentRow(_ id: String) -> XCUIElement { descendants(matching: .any).matching(identifier: id).firstMatch }

    /// Every row of choices on screen: the app's FitSegments rows and the system segmented controls left (Repeat sheet,
    /// review module).
    var allSegmentRows: [XCUIElement] {
        Self.segmentRowIDs.map(segmentRow).filter(\.exists) + segmentedControls.allElementsBoundByIndex
    }
}
