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
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): screen on and English at launch, strip taps reported, main-window coordinates, tabs
//               waited for, slider drags corrected and scrolled into view, Settings via the quick choice, guarded touches
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): slider drags start on the thumb, slow with a hold, adjust() corrected too; ⋯ menu
//               scrolled to its lower items; loupe touches on the loupe view
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): slider corrections subtract the measured overshoot and never drag too short to
//               register; the strip waits out a notification banner before a step fails
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix2): setSlider sets a value directly through the test strip's diag.set (the slider's own
//               drag path) and logs the value the app applied; adjustSlider uses it. Drag-and-correct stays for the human-mistake drags.
//               Taps, segments, tabs, sliders and the More… card wait out a notification banner (waitUncovered).
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//               sendCommand types a named test command into diag.set (CrashLoggingTests)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
//               "Drift arrow" (Šipka pohybu) is a row of ⋯ → Screen and power
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): the drift arrow, zebra level, level line, tilt, Flip picture and Tips are in
//               ⋯ → Screen and power → Picture aids (menuSubmenus' parent)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): Send feedback is a row of About and diagnostics (menuSubmenus)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): LINK_PREFER_CAMERA: the remote pins the bench's camera and a "bench camera" step
//               fails if it drives another
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a, J14): shutterLimitPicker is a menu now, not a row of segments
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 iPad run fixes): wakeScreenIfDark for the random session
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate3): a slow manual shutter compares the camera's ISO with the live view's, the screen with the
//               photo's (gate round 3: "shown ISO: expected 2999, got 800" with Night scene's 1/4 s ISO 800)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate4): the app's own tip card / preset list closed before a covered control; the camera read
//               again once after a mismatch; the EV check no longer takes the metering correction off twice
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
        // Labels follow the phone's language: the tests find controls by their English names (build 7 device run
        // 2026-12-25: the iPad ran in Czech, and "Settings:" never appeared).
        // The camera phone starts with its screen on: a screen-off left saved by an earlier part (build 7 device run
        // 2026-12-25: the overlays part's put-back saved it on) put the dark cover over the panel, and the first tab tap
        // pressed "Screen on". Written once as the app's own saved setting (-diagPutBackKeys, before any screen reads
        // it), not as "-cameraScreenDark NO", which would outrank the test's own screen-off step for the whole run.
        let screenOn = role == .camera && !extra.contains("-diagPutBackKeys")
            ? ["-diagPutBackKeys", #"{"present":{"cameraScreenDark":false}}"#] : []
        // LINK_PREFER_CAMERA (runner; holds-remote.sh: the bench camera's model, "iPhone 12"): the remote tries that camera
        // first, and the run fails if it drives any other (iPad Air run 2026-12-26: another worker's iPhone 13 was in
        // camera mode on the same link name; the remote joined it and the hold test's photo was taken on it).
        let bench = fake || role != .remote ? nil : ProcessInfo.processInfo.environment["LINK_PREFER_CAMERA"].flatMap { $0.isEmpty ? nil : $0 }
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-isRemoteMode", role == .remote ? "YES" : "NO"] + screenOn + (fake ? ["-diagFakeRemote", "YES"] : [])
            + (bench.map { ["-diagLinkPreferCamera", $0] } ?? []) + extra
        app.launch()
        if role == .remote {
            // The remote shows its controls once the camera phone is connected and has sent its state.
            let panel = app.segmentRow("panelTabs")
            let connected = waitFor(panel, 45) || waitFor(app.buttons["Focus"], 5)
            _ = try XCTUnwrap(connected ? true : nil, "The remote never showed its controls. A connected camera is required.")
            if let bench {
                let shown = app.descendants(matching: .any)["remote.camera"].firstMatch
                let label = shown.waitForExistence(timeout: 5) ? shown.label : ""
                report("bench camera", ok: label.hasSuffix(bench),
                       label.isEmpty ? "the remote shows no connected camera (remote.camera)" : "the remote drives “\(label)”, the bench camera is \(bench)")
                _ = try XCTUnwrap(label.hasSuffix(bench) ? true : nil, "The remote is connected to another camera phone, not the bench's \(bench)")
            }
        } else {
            _ = waitFor(app.buttons["Shutter"], 20)
        }
        sleep(2)
        // A strip that cannot be tapped means no step can run: say why, in the line the runner summarises (build 7
        // device run 2026-12-25: every remote test ended with "0 steps", the strip covered at the iPad's top-left corner).
        if let why = stripProblem() {
            report("bridge", ok: false, "strip tap not delivered: \(why)")
        }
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
        guard e.waitForExistence(timeout: 3) else { return false }
        // A system notification banner can cover the strip for a few seconds: waited out, not failed at once (camera-only
        // run 2026-12-25 15:14: a Facebook "likes your reel" banner over the strip in the screen recording, and three
        // Repeat-sheet steps failed with "the bridge did not advance" within 2.5 s).
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: e)
        if !e.isHittable {
            guard XCTWaiter.wait(for: [hittable], timeout: 10) == .completed else {
                print("UISIM \(role.rawValue) strip: \(id) covered for 10 s at \(e.frame) (a notification banner? Do Not Disturb on the test phones avoids it)")
                return false
            }
            print("UISIM \(role.rawValue) strip: \(id) was covered for a moment (notification banner?); tapped once uncovered")
        }
        e.tap()
        return true
    }

    /// Why a tap on the strip would not reach it (nil: it can be tapped).
    private func stripProblem() -> String? {
        let mark = app.buttons["diag.mark"].firstMatch
        guard mark.waitForExistence(timeout: 3) else { return "the strip's diag.mark button is not on screen" }
        guard mark.isHittable else {
            return "diag.mark at \(mark.frame) is covered (not hittable; e.g. iPadOS window controls or an AssistiveTouch button over it)"
        }
        guard state()["current"] != nil else { return "the strip's diag.state is not readable" }
        return nil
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
        // The camera itself can be a moment behind the app (gate round 4, UC27: the eyepiece ring's metering correction
        // -0.3 EV was set at 17:43:09, the readback at 17:43:10 still had the camera's bias 0.0, the camera moved 0.3 s
        // later). One fresh readback of the camera, then the same 1 s; a screen that stays wrong still fails.
        if !checks.allSatisfy(\.ok), tapBridge("diag.check") {
            pause(1.5)
            print("UISIM \(role.rawValue) \(id) \(name): camera read again after a mismatch (\(checks.filter { !$0.ok }.map(\.what).joined(separator: ", ")))")
            let again = Date()
            repeat {
                s = state()
                checks = expect(s) + agreement(s)
                if checks.allSatisfy(\.ok) { break }
                pause(0.2)
            } while Date().timeIntervalSince(again) < 1.0
        }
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
        // Manual exposure retains the user's compensation for the next Auto session. In auto exposure the camera's own
        // bias is the person's EV plus the app's metering correction (cam.meterBias, eyepiece ring or metering mode), so
        // that is taken off before comparing with what the screen shows (build 13 run 19:51: camera 0.55, shown -0.25,
        // correction +0.8; UC26/UC32/UC34 FAILed on a correct screen while the correction was on).
        if s["cam.manual"] == "true" {
            if let b = Self.num(s, "cam.bias") { out.append(Self.near("shown EV", b, Self.num(s, "shown.bias"), 0.06)) }
        } else if let b = Self.num(s, "dev.bias") {
            // The camera's readback already takes the metering correction off (CameraModel.deviceReadback: "the person's
            // EV only", d.exposureTargetBias - meterBias), so dev.bias is compared as it is. Taking cam.meterBias off again
            // failed every step while a correction was on (gate round 4 UC27, rerun UC2/UC6/UC7/UC8: camera -0.25, shown
            // -0.25, correction -0.3, "expected 0.05"). The correction can change between the camera's bias and the
            // readback (build 13 run 19:51: camera 0.55, shown -0.25, correction +0.8), so that one offset is accepted too.
            let meter = Self.num(s, "cam.meterBias") ?? 0
            let shown = Self.num(s, "shown.bias")
            let direct = Self.near("shown EV", b, shown, 0.06)
            if direct.ok || meter == 0 {
                out.append(direct)
            } else {
                let raced = Self.near(String(format: "shown EV (camera %.2f; with the metering correction %+.1f counted on the camera's side)", b, meter),
                                      b - meter, shown, 0.06)
                out.append(raced.ok ? raced : direct)
            }
        }
        if s["cam.focusHeld"] == "true", let lens = Self.num(s, "dev.lens") {
            out.append(Self.near("shown lens", lens, Self.num(s, "shown.lens"), 0.006))
            if let label = onScreenNumber("value.Focus") { out.append(Self.near("Focus value on screen", lens, label, 0.006)) }
        }
        if s["cam.manual"] == "true" || s["cam.aeLock"] == "true", let iso = Self.num(s, "dev.iso") {
            if s["cam.manual"] == "true", let live = Self.num(s, "shown.liveIso") {
                // A slow manual shutter (J3): the camera runs the live view at its own ISO; the screen shows the photo's
                // ISO (the app's own, cam.iso). Build 13 gate round 3: Night scene's 1/4 s ISO 800, live view ISO 2999.
                out.append(Self.rel("shown live-view ISO (slow shutter)", iso, live, 0.03))
                if let photo = Self.num(s, "cam.iso") {
                    out.append(Self.rel("shown photo ISO (slow shutter)", photo, Self.num(s, "shown.iso"), 0.03))
                    if let label = onScreenNumber("value.ISO") { out.append(Self.rel("ISO value on screen (the photo's)", photo, label, 0.03)) }
                }
            } else {
                out.append(Self.rel("shown ISO", iso, Self.num(s, "shown.iso"), 0.03))
                if s["cam.manual"] == "true", let label = onScreenNumber("value.ISO") { out.append(Self.rel("ISO value on screen", iso, label, 0.03)) }
            }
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

    /// A control inside the app's window that is not hittable is covered, usually by a system notification banner that
    /// leaves after a few seconds (camera-only run 2026-12-25 15:14: a "likes your reel" banner over the strip). Wait for
    /// it (up to `timeout`) before the touch, so the touch is not lost on the banner; logged either way. A control
    /// outside the window (scrolled away) returns at once: scrolling, not waiting, brings it. Do Not Disturb on the
    /// test phones avoids banners altogether (Tools/DeviceTests/README.md).
    @discardableResult
    func waitUncovered(_ e: XCUIElement, _ what: String, timeout: Double = 8) -> Bool {
        guard e.exists, !e.isHittable else { return true }
        let window = app.windows.firstMatch.frame
        guard !window.isEmpty, window.insetBy(dx: -1, dy: -1).contains(e.frame) else { return true }
        // The app's own popovers a step may have opened (a random tap on the tip badge, a shutter hold's preset list):
        // closed first, said by name (build 13 gate round 4: the tip card and the preset list covered the panel tabs,
        // "tab Colour / tab Focus not selected 3 s after the tap").
        if closeAppCover(over: what), e.isHittable { return true }
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: e)
        if XCTWaiter.wait(for: [hittable], timeout: timeout) == .completed {
            print("UISIM \(role.rawValue) \(what) was covered for a moment (notification banner?); touched once uncovered")
            return true
        }
        print("UISIM \(role.rawValue) \(what) at \(e.frame) covered for \(Int(timeout)) s (a notification banner? Do Not Disturb on the test phones avoids it); touched anyway")
        return false
    }

    /// Closes an open tip card (its OK) or preset list (a tap outside it); true when one was closed.
    @discardableResult
    func closeAppCover(over what: String) -> Bool {
        let ok = app.buttons["tip.ok"].firstMatch
        if ok.exists && ok.isHittable {
            ok.tap(); pause(0.8)
            print("UISIM \(role.rawValue) \(what): the tip card was open over it; closed with OK")
            return true
        }
        let list = app.descendants(matching: .any)["presets.list"].firstMatch
        if list.exists {
            let f = list.frame, screen = app.frame
            let point = f.minY - screen.minY >= 40 ? CGVector(dx: screen.width / 2, dy: max(20, f.minY - screen.minY - 20))
                                                   : CGVector(dx: (f.minX - screen.minX) / 2, dy: f.midY - screen.minY)
            app.coordinate(withNormalizedOffset: .zero).withOffset(point).tap(); pause(0.8)
            print("UISIM \(role.rawValue) \(what): the preset list was open over it; closed by a tap outside it")
            return true
        }
        return false
    }

    func tap(_ label: String) {
        let b = button(label)
        guard waitFor(b, 3) else { return report(stepName, ok: false, "button “\(label)” not on screen") }
        // The test strip over the button: moved away for the touch and back after it. Sideways iPad Pro remote, build 10
        // run 8 (2026-12-27, UR37): the Live view chip (48,967 28×28) sat under the strip at the bottom left, the touch
        // went to the strip, the chip never changed, and UR37 failed ("enhanced: expected true, got false").
        let strip = stripFrame
        if !strip.isNull, strip.width > 0, b.frame.intersects(strip) {
            print("UISIM \(role.rawValue) strip: button “\(label)” at \(Int(b.frame.minX)),\(Int(b.frame.minY)) is under the test strip "
                  + "\(Int(strip.minX)),\(Int(strip.minY)) \(Int(strip.width))x\(Int(strip.height)); strip moved away for the touch")
            sendCommand("strip:away")
            pause(0.6)
            b.tap()
            pause(0.4)
            sendCommand("strip:home")
            pause(0.6)
            return
        }
        waitUncovered(b, "button “\(label)”")
        b.tap()
    }

    /// A double tap on a button; FAIL (the test goes on) when it is not on screen. XCUITest's own doubleTap on a
    /// missing button aborts the whole test (build 7 device run 2026-12-25: HumanMistakes stopped at "AF centre").
    func doubleTap(_ label: String) {
        let b = button(label)
        if waitFor(b, 3) { waitUncovered(b, "button “\(label)”"); b.doubleTap() } else { report(stepName, ok: false, "button “\(label)” not on screen (double tap)") }
    }

    /// A long press on a button; FAIL (the test goes on) when it is not on screen.
    func press(_ label: String, for seconds: Double) {
        let b = button(label)
        if waitFor(b, 3) { waitUncovered(b, "button “\(label)”"); b.press(forDuration: seconds) } else { report(stepName, ok: false, "button “\(label)” not on screen (hold \(seconds) s)") }
    }

    /// The Focus tab's Auto | Manual switch (commits 470a70e, 5bee8c0): "AF centre" is shown only in Auto, and
    /// "−", "+" and "∞" only in Manual, so a person chooses the mode first.
    func focusMode(_ mode: String) {
        let row = app.segmentRow("focusModePicker")
        guard waitFor(row, 3) else { return report("focus mode \(mode)", ok: false, "Focus mode switch (focusModePicker) not on screen") }
        let b = row.buttons[mode]
        guard b.exists else { return report("focus mode \(mode)", ok: false, "Focus mode switch has no “\(mode)”") }
        if b.isSelected { return }
        b.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: b)
        if XCTWaiter.wait(for: [selected], timeout: 3) != .completed {
            report("focus mode \(mode)", ok: false, "Focus mode “\(mode)” not selected 3 s after the tap")
        }
    }

    /// The segmented control that has a segment called `member`.
    func segmented(containing member: String) -> XCUIElement? {
        for c in app.allSegmentRows where c.buttons[member].exists { return c }
        return nil
    }

    func segment(_ label: String, in member: String) {
        guard let c = segmented(containing: member) else { return report(stepName, ok: false, "segmented control with “\(member)” not on screen") }
        let b = c.buttons[label]
        waitUncovered(b, "segment “\(label)”")
        let before = b.frame
        b.tap()
        // The segment must end selected. Upright iPad Pro remote, build 10 run 9 (2026-12-27, UR28): the tap meant for
        // "20%" landed at 512,1037, the app set 30 (the row had moved under the finger after the frames were read), and
        // the step failed "battery stop: expected 20, got 30". Not selected 1.5 s later: logged with both frames and
        // touched once more at its current place.
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: b)
        if XCTWaiter.wait(for: [selected], timeout: 1.5) != .completed, b.exists {
            print("UISIM \(role.rawValue) segment “\(label)” not selected 1.5 s after the touch (frame then \(before), now \(b.frame)); touched again")
            pause(0.4)
            b.tap()
        }
    }

    /// Wakes a dark screen (the screen-off cover's "Screen on" button), as a person does before touching anything else,
    /// and logs it. The random session calls it before each gesture: its random touches can darken the screen on purpose
    /// (iPad run 2026-12-31, ui-camera-RandomSession: a touch landed on the Power saver suggestion's button, the power
    /// saver darkened the camera phone's screen while the remote watched, and the next "Colour" tab touch woke the
    /// screen instead: "tab Colour not selected 3 s after the tap"). The scripted sweeps do not call it: there a cover
    /// still fails the step. A cover that stays after the touch is logged; the next step's own check then decides.
    func wakeScreenIfDark(before what: String) {
        let wake = app.buttons["Screen on"].firstMatch
        guard wake.exists, wake.isHittable else { return }
        let s = state()
        print("UISIM \(role.rawValue) screen dark before \(what) (shown.screenOff=\(s["shown.screenOff"] ?? "?")); "
              + "woken with “Screen on” first, as a person does")
        wake.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: wake)
        if XCTWaiter.wait(for: [gone], timeout: 3) != .completed {
            print("UISIM \(role.rawValue) screen still dark 3 s after “Screen on” before \(what)")
        }
        pause(0.4)
    }

    /// Shows a panel tab and waits until it is selected; FAIL with the reason when it is not (build 7 device run
    /// 2026-12-25: the tap went to the screen-off cover and every later step ran on the wrong tab, unreported).
    @discardableResult
    func showTab(_ name: String) -> Bool {
        let row = app.segmentRow("panelTabs")
        guard waitFor(row, 3), row.buttons["Shoot"].exists else {
            report("tab \(name)", ok: false, "tab bar not on screen\(app.buttons["Screen on"].exists ? " (the screen-off cover is up)" : "")")
            return false
        }
        let b = row.buttons[name]
        guard b.exists else {
            report("tab \(name)", ok: false, "tab bar has no “\(name)”")
            return false
        }
        if b.isSelected { return true }
        waitUncovered(b, "tab “\(name)”")
        b.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: b)
        guard XCTWaiter.wait(for: [selected], timeout: 3) == .completed else {
            let cover = app.buttons["Screen on"].exists ? "; the screen-off cover is up" : ""
            report("tab \(name)", ok: false, "tab \(name) not selected 3 s after the tap (hittable \(b.isHittable)\(cover))")
            return false
        }
        pause(0.3)
        return true
    }

    func slider(_ title: String) -> XCUIElement { app.sliders["slider.\(title)"].firstMatch }

    /// How close (0...1 of the slider) a drag must bring the thumb before the step's own checks judge the camera.
    static let sliderTolerance = 0.015

    /// Drag the slider's thumb with a finger from where it is to a position (0...1 of its travel). iOS 26 sliders moved
    /// about twice as far as the finger (build 7 device run 2026-12-25: EV wanted 1 got 1.97, Tint wanted 20 got 47.4,
    /// Shutter wanted 0.35 got 0.188). The finger is put on the thumb, moves slowly and rests before lifting, so the
    /// Liquid Glass thumb is not thrown on; the value is then read and corrected with further real drags toward the
    /// target, as a person does, using the gain the last drag showed. The step's checks keep their tolerances.
    func dragSlider(_ title: String, to position: Double, releaseOutside: Bool = false) {
        let s = slider(title)
        guard waitFor(s, 3) else { return report(stepName, ok: false, "slider \(title) not on screen") }
        // A slider in the More… card can sit below the fold, under the panel's shutter (UC31 "Detail" drag landed on
        // the shutter): scroll it fully into view first.
        guard reveal(s, in: app.scrollViews.containing(.slider, identifier: "slider.\(title)").firstMatch, what: "slider \(title)") else { return }
        let from = Double(s.normalizedSliderPosition)
        dragThumb(s, from: from, to: position, releaseOutside: releaseOutside)
        // Released off the slider on purpose (a human mistake): what that leaves is the point of the step.
        if releaseOutside { return }
        correct(s, title, to: position, from: from, aim: position)
    }

    /// After a first move from `from` toward `aim`: up to 5 further drags until the slider is within sliderTolerance of
    /// `position`; every one is logged. What the iOS 26 slider does with a slow, held drag (camera-only run 2026-12-25
    /// 15:06-15:09, touch trace against the app's "slider … drag ended at" lines):
    ///  - the thumb lands a roughly fixed distance beyond the finger in the direction of the move (Shadows: 121, 45, 14
    ///    and 10 pt finger moves each ended about 19-23 pt further), so a correction subtracts that overshoot (measured
    ///    from the last drag) instead of scaling by a gain;
    ///  - a move under about 10 pt is taken as a tap and changes nothing (Temp and Tint: three 5-8 pt corrections, value
    ///    unchanged), so a correction smaller than that first moves the thumb away and then comes back with one long drag.
    private func correct(_ s: XCUIElement, _ title: String, to position: Double, from start: Double, aim first: Double) {
        let w = Double(s.frame.width)
        let travel = max(w - 2 * min(14, w / 4), 1)
        let minMove = 14 / travel                    // the shortest drag the slider takes as a drag (normalized)
        var from = start
        var aim = first
        var overshoot = 0.0                          // how far beyond the finger the thumb lands (normalized)
        for attempt in 1...5 {
            // The slider holds the finger's value up to 0.6 s, then shows the camera's.
            pause(0.8)
            let now = Double(s.normalizedSliderPosition)
            let asked = aim - from, moved = now - from
            if abs(asked) >= minMove, moved * asked > 0 {
                overshoot = min(max(abs(moved) - abs(asked), -0.15), 0.3)
            }
            let off = position - now
            if abs(off) <= Self.sliderTolerance { return }
            let direction = off > 0 ? 1.0 : -1.0
            let finger = off - direction * overshoot
            from = now
            if finger * direction >= minMove {
                aim = min(max(now + finger, 0), 1)
                print(String(format: "UISIM %@ slider %@: wanted %.3f, at %.3f after drag %d (overshoot %.3f); dragging to %.3f",
                             role.rawValue, title, position, now, attempt, overshoot, aim))
            } else {
                // Too short to register: away from the target first (toward the other end when there is no room).
                let away = max(2 * minMove, 0.12)
                var back = now - direction * away
                if back < 0 || back > 1 { back = min(max(now + direction * (abs(off) + away), 0), 1) }
                aim = back
                print(String(format: "UISIM %@ slider %@: wanted %.3f, at %.3f after drag %d; %.3f is too short to drag, moving away to %.3f first",
                             role.rawValue, title, position, now, attempt, abs(off), aim))
            }
            dragThumb(s, from: now, to: aim, releaseOutside: false)
        }
        pause(0.8)
        print(String(format: "UISIM %@ slider %@: wanted %.3f, at %.3f after 5 corrections", role.rawValue, title, position,
                     Double(s.normalizedSliderPosition)))
    }

    /// Where the thumb's centre is for a slider position: the thumb travels inside the slider's frame, inset by about
    /// its half width. Build 7 device run 2026-12-25 13:48 (FocusExposureColour UC2): with the lens at ∞ the finger went
    /// down at the frame's right edge, 232,471, outside the slider (the touch trace names the camera's capture view), so
    /// four drags moved nothing.
    private func thumbOffset(_ s: XCUIElement, _ position: Double) -> Double {
        let w = Double(s.frame.width)
        guard w > 0 else { return position }
        let inset = min(14, w / 4)
        return (inset + min(max(position, 0), 1) * (w - 2 * inset)) / w
    }

    private func dragThumb(_ s: XCUIElement, from: Double, to: Double, releaseOutside: Bool) {
        let start = s.coordinate(withNormalizedOffset: CGVector(dx: thumbOffset(s, from), dy: 0.5))
        if releaseOutside {
            // The human mistake as before: dragged and lifted well below the slider.
            start.press(forDuration: 0.15, thenDragTo: s.coordinate(withNormalizedOffset: CGVector(dx: thumbOffset(s, to), dy: 4.0)))
            return
        }
        // Slowly, and held still before lifting: a quick lift threw the thumb on (gains 0.8 to 3.2 for similar drags,
        // build 7 device run 2026-12-25 13:48, UC10 and UC17).
        let end = s.coordinate(withNormalizedOffset: CGVector(dx: thumbOffset(s, to), dy: 0.5))
        start.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// Scrolls `container` (a scroll view or a sheet's list) until `e` is wholly inside it and hittable, with slow
    /// finger drags near its left edge (on row titles, never on a slider or switch). FAIL with the reason if not.
    @discardableResult
    func reveal(_ e: XCUIElement, in container: XCUIElement, what: String, swipes: Int = 6) -> Bool {
        // The frame first, hittability only for an element wholly in view: asking isHittable of a row scrolled out of a
        // sheet's list raises an error instead of returning false (build 10 run 9, sideways iPad Pro remote, UR30: "Failed
        // to determine hittability of "10 s" Button: Activation point invalid", after the battery rows had scrolled the
        // Every rows above the top).
        func shown() -> Bool {
            guard e.exists else { return false }
            let f = e.frame
            guard !f.isEmpty, f.width > 0, f.height > 0 else { return false }
            if container.exists, !container.frame.insetBy(dx: -1, dy: -1).contains(f) { return false }
            return e.isHittable
        }
        // Shown, and no longer moving: a list still settling after a drag (or after a row above it changed) moves the
        // element between reading its frame and the touch (run 9, UR28). Up to 2 s for two equal frames 0.25 s apart.
        func settled() -> Bool {
            var last = e.frame
            for _ in 0..<8 {
                pause(0.25)
                let now = e.frame
                if now == last { return true }
                last = now
            }
            print("UISIM \(role.rawValue) \(what) still moving 2 s after it came into view (now \(last)); touched anyway")
            return true
        }
        if shown() { return settled() }
        guard container.exists else {
            report(stepName, ok: false, "\(what) not reachable: \(e.exists ? "at \(e.frame), not hittable" : "not on screen"), and no scroll view to bring it into view")
            return false
        }
        // Toward the element when its place is known; otherwise content up first (usually below the fold), then back
        // down past where it started.
        for i in 0..<(swipes * 3) {
            let up: Bool
            if e.exists, e.frame.minY < container.frame.minY { up = false } else if e.exists, e.frame.maxY > container.frame.maxY { up = true } else { up = i < swipes }
            let low = container.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.78))
            let high = container.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.38))
            (up ? low : high).press(forDuration: 0.05, thenDragTo: up ? high : low, withVelocity: .slow, thenHoldForDuration: 0.1)
            pause(0.3)
            if shown() { return settled() }
        }
        report(stepName, ok: false, "\(what) could not be scrolled fully into view (\(e.exists ? "at \(e.frame)" : "not on screen"), container \(container.frame))")
        return false
    }

    func adjustSlider(_ title: String, to position: Double) { setSlider(title, to: position) }

    /// Sets a slider to a position (0...1 of its travel) directly, not with a finger (lead's decision 2026-12-25): the
    /// value is typed into the test strip's diag.set ("<title>=<position>"), and the app runs it through the slider's own
    /// drag path (UITestBridgeModel.applyCommand, logged "ui test step … slider … set to …"). Neither finger drags with
    /// corrections (camera-only run 15:44: UC2 Focus 0.698 for 0.4, UC20 EV 0.962 for 0.667, UC34 Contrast one step
    /// high) nor XCUITest's adjust (16:42: Focus 0.149 for 0.4 after 4 adjusts, EV 0.497, Temp 0) settled on iOS 26's
    /// sliders, which throw the thumb on past the finger. The position the slider then shows and its value label are
    /// logged; the step's own checks verify the camera applied the value and the screen agrees. Finger drags on sliders
    /// stay in HumanMistakes and the zoom step. `verify: false` returns straight after (∞ right after the slider).
    func setSlider(_ title: String, to position: Double, verify: Bool = true) {
        let s = slider(title)
        guard waitFor(s, 3) else { return report(stepName, ok: false, "slider \(title) not on screen") }
        let field = app.textFields["diag.set"].firstMatch
        guard waitFor(field, 3) else { return report(stepName, ok: false, "the test strip's diag.set field is not on screen") }
        waitUncovered(field, "the strip's diag.set")
        field.tap()
        field.typeText(String(format: "%@=%.4f\n", title, position))
        // The keyboard goes once the value is applied.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.keyboards.firstMatch)
        if XCTWaiter.wait(for: [gone], timeout: 3) != .completed {
            print("UISIM \(role.rawValue) slider \(title): the keyboard was still up 3 s after setting it")
        }
        if !verify { return }
        // The slider holds the set value up to 0.6 s, then shows the camera's.
        pause(0.8)
        let now = Double(s.normalizedSliderPosition)
        print(String(format: "UISIM %@ slider %@: set to %.3f through the test strip: slider at %.3f, value shown \"%@\"%@",
                     role.rawValue, title, position, now, (s.value as? String) ?? "?",
                     abs(position - now) <= Self.sliderTolerance ? "" : " (the camera's value differs from the one set)"))
    }

    /// Types a named test command into the strip's diag.set ("wbcheck", "raise:<token>"; UITestBridgeModel.commands in
    /// the app, UI-test launches only). False (and a FAIL) when the field is not on screen.
    @discardableResult
    func sendCommand(_ text: String) -> Bool {
        let field = app.textFields["diag.set"].firstMatch
        guard waitFor(field, 3) else {
            report(stepName.isEmpty ? "command \(text)" : stepName, ok: false, "the test strip's diag.set field is not on screen")
            return false
        }
        waitUncovered(field, "the strip's diag.set")
        field.tap()
        field.typeText(text + "\n")
        print("UISIM \(role.rawValue) command \(text) typed into the test strip")
        return true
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
        // The switch itself is at the right end of the row. On a switch that is ON this is its knob: the regression
        // case for iOS 26 ignoring knob taps (build 10, UC14/UC16; fixed by WholeRowSwitch.swift), so keep 0.95.
        t.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    }

    /// The Colour or Shoot tab's More… card (less-used settings), opened and closed with its buttons.
    func openMore() {
        let b = app.buttons["more"].firstMatch
        guard waitFor(b, 3) else { return report(stepName, ok: false, "More… button not on screen") }
        waitUncovered(b, "More… button")
        b.tap()
        pause(1.0)
    }

    func closeMore() {
        let b = app.buttons["Done"].firstMatch
        guard waitFor(b, 3) else { return report(stepName, ok: false, "More… card's Done not on screen") }
        waitUncovered(b, "More… card's Done")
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
        // A row behind one of the ⋯ menu's submenus: open it first (MenuGroups, build9-fixes).
        if XCUIApplication.menuSubmenus.contains(where: { $0.rows.contains(item) }) {
            if let row = app.menuRow(item) { row.tap() } else {
                report(stepName, ok: false, "menu item “\(item)” not found in its submenu")
                app.closeMenuTap()
            }
            pause(0.5)
            return
        }
        let i = app.buttons[item].firstMatch
        // The ⋯ menu is taller than the iPhone 12's screen since the field power saver rows (commit 3d966a3); its lower
        // items exist only once scrolled into view (build 7 device run 2026-12-25 14:00: "Screen off (tap to show)" not
        // found). Scrolled with a swipe on the menu's own list, as a person does.
        var found = waitFor(i, 2) && i.isHittable
        var swipes = 0
        while !found, swipes < 4 {
            let list = app.menuList
            guard list.exists else { break }
            list.swipeUp()
            swipes += 1
            pause(0.4)
            found = i.exists && i.isHittable
        }
        if found || waitFor(i, 1) { i.tap() } else {
            report(stepName, ok: false, "menu item “\(item)” not found")
            // Closed by a touch at the top of the main window, never by app.coordinate: that is relative to the
            // test-step strip's window and pressed the strip (build 7 device run 2026-12-25).
            app.closeMenuTap()
        }
        pause(0.5)
    }

    /// Opens the Settings sheet as a person does now; FAIL with the reason if it does not open.
    @discardableResult
    func openSettingsSheet() -> Bool {
        if let why = app.openSettingsSheet() {
            report(stepName, ok: false, why)
            return false
        }
        return true
    }

    /// The visible picture's frame on screen (from the app's marker).
    var pictureFrame: CGRect {
        let e = app.descendants(matching: .any)["picture.visible"].firstMatch
        return e.exists ? e.frame : .zero
    }

    // MARK: Screen geometry

    /// The screen: the app's main window. Not app.frame: since the test-step strip has its own window (2026-12-17),
    /// XCUITest reports that small window as the app's frame (build 7 device run 2026-12-25: 0,39 112×60), so every
    /// screen-relative touch landed on the strip.
    var screenFrame: CGRect { app.mainWindow.frame }

    /// The test-step strip's window: no user-simulation touch may land there.
    var stripFrame: CGRect { app.testStripFrame }

    /// A point on screen, in the same coordinates as element frames.
    func point(_ p: CGPoint) -> XCUICoordinate {
        let w = app.mainWindow
        let origin = w.frame.origin
        return w.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x - origin.x, dy: p.y - origin.y))
    }

    /// A point on screen as fractions of its width and height.
    func screenPoint(_ x: Double, _ y: Double) -> XCUICoordinate {
        app.mainWindow.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    /// Frames of everything a touch could operate (buttons, sliders, switches, rows of choices…) grown by `margin`,
    /// plus the strip's window: an "empty" touch must be outside all of them. One accessibility snapshot.
    func controlFrames(margin: CGFloat = 10) -> [CGRect] {
        let types: Set<XCUIElement.ElementType> = [.button, .slider, .switch, .toggle, .segmentedControl, .textField,
                                                   .secureTextField, .stepper, .picker, .pickerWheel, .link, .popUpButton,
                                                   .menuButton, .menuItem, .tab, .radioButton, .checkBox, .cell]
        let rows = Set(XCUIApplication.segmentRowIDs + ["focusModePicker"])
        var out: [CGRect] = []
        func walk(_ s: XCUIElementSnapshot) {
            if (types.contains(s.elementType) || rows.contains(s.identifier)), s.frame.width > 0, s.frame.height > 0 {
                out.append(s.frame.insetBy(dx: -margin, dy: -margin))
            }
            s.children.forEach(walk)
        }
        if let root = try? app.snapshot() { walk(root) }
        let strip = stripFrame
        if strip.width > 0 { out.append(strip.insetBy(dx: -margin, dy: -margin)) }
        return out
    }

    /// With the loupe on: the on-screen loupe view ("Loupe picture"), where a person touches to move or centre the
    /// loupe. Not picture.visible, which is then the whole enlarged picture, mostly off screen: after the loupe was
    /// moved, its middle was at 0,59, on the test-step strip (build 7 device run 2026-12-25 14:01, UC41: the double
    /// tap pressed the strip twice). Falls back to the picture without a loupe view.
    func loupeViewPoint(_ x: Double, _ y: Double) -> XCUICoordinate {
        let view = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Loupe picture")).firstMatch
        guard view.exists, view.frame.width > 0 else { return picturePoint(x, y) }
        let r = view.frame
        return point(CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y))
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
    static let segmentRowIDs = ["panelTabs", "tapActionPicker", "exposureModePicker", "colourViewPicker",
                                "hazePicker", "whiteBalancePicker", "triggerPicker", "luckyTargetPicker", "modePicker",
                                "timerPicker", "destinationPicker"]

    func segmentRow(_ id: String) -> XCUIElement { descendants(matching: .any).matching(identifier: id).firstMatch }

    /// The ⋯ menu's submenus (DigiScope/HoldMenuButton.swift MenuGroups, build9-fixes) and the rows behind each, in
    /// English and Czech: the top level is Grid, Exposure warnings, Night mode, Appearance…, Screen and power ›,
    /// Save photos on, Use this phone as camera/remote, About and diagnostics ›, so the whole menu fits a 320 x 693 pt
    /// phone. The role switch moved to the top level on 2026-12-27 (operator: it could not be found in About).
    /// Picture aids is a submenu inside Screen and power (build 13 regression fix, 2026-12-31): `parent` names the group
    /// opened first.
    static let menuSubmenus: [(group: [String], rows: [String], parent: [String]?)] = [
        (["Screen and power", "Displej a napájení"],
         ["Screen off (tap to show)", "Field power saver", "Camera phone screen off", "Power saver setting", "Bright view (screen only)",
          "Displej vypnutý (klepnutím zobrazíte)", "Úspora energie v terénu", "Displej iPhonu s kamerou vypnutý", "Nastavení úspory energie"], nil),
        (["Picture aids", "Pomůcky v obraze"],
         ["Drift arrow", "Zebra level", "Level line", "Front/back tilt", "Flip picture", "Tips", "Suggestions",
          "Šipka pohybu", "Úroveň zeber"], ["Screen and power", "Displej a napájení"]),
        (["About and diagnostics", "O aplikaci a diagnostika"],
         ["About justScope", "Send diagnostics", "Send feedback", "View the log",
          "O aplikaci justScope", "Odeslat diagnostiku", "Odeslat zpětnou vazbu", "Zobrazit protokol"], nil),
    ]

    /// The ⋯ menu's top row, proof that it is open (Grid; Mřížka in Czech).
    var menuTopRow: XCUIElement { buttons.matching(NSPredicate(format: "label IN %@", ["Grid", "Mřížka"])).firstMatch }

    /// With the ⋯ menu open: the row `label`, after opening the submenu that holds it; nil when it is not there.
    func menuRow(_ label: String, timeout: TimeInterval = 3) -> XCUIElement? {
        let row = buttons[label].firstMatch
        if let sub = Self.menuSubmenus.first(where: { $0.rows.contains(label) }) {
            if let parent = sub.parent {
                let outer = buttons.matching(NSPredicate(format: "label IN %@", parent)).firstMatch
                let inner = buttons.matching(NSPredicate(format: "label IN %@", sub.group)).firstMatch
                guard outer.waitForExistence(timeout: timeout) || inner.exists else { return nil }
                if !inner.exists && !row.exists { outer.tap() }
            }
            let group = buttons.matching(NSPredicate(format: "label IN %@", sub.group)).firstMatch
            guard group.waitForExistence(timeout: timeout) else { return nil }
            if !row.exists { group.tap() }
        }
        return row.waitForExistence(timeout: timeout) ? row : nil
    }

    /// Every row of choices on screen: the app's FitSegments rows and the system segmented controls left (Repeat sheet,
    /// review module).
    var allSegmentRows: [XCUIElement] {
        Self.segmentRowIDs.map(segmentRow).filter(\.exists) + segmentedControls.allElementsBoundByIndex
    }

    /// The app's main window: the largest. XCUIApplication.frame (and coordinate(withNormalizedOffset:)) is the
    /// test-step strip's own small window in a UI-test launch (build 7 device run 2026-12-25: 0,39 112×60).
    var mainWindow: XCUIElement {
        let all = windows.allElementsBoundByIndex
        return all.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) ?? windows.firstMatch
    }

    /// The test-step strip's window (zero when there is no strip): the smallest window holding its buttons, or the
    /// buttons themselves with the capsule's padding when no such window is reported.
    var testStripFrame: CGRect {
        let mark = buttons["diag.mark"].firstMatch
        guard mark.exists else { return .zero }
        let check = buttons["diag.check"].firstMatch
        let strip = check.exists ? mark.frame.union(check.frame) : mark.frame
        let centre = CGPoint(x: strip.midX, y: strip.midY)
        let main = mainWindow.frame
        let holding = windows.allElementsBoundByIndex.map(\.frame)
            .filter { $0.contains(centre) && $0.width * $0.height < main.width * main.height / 2 }
        return holding.min(by: { $0.width * $0.height < $1.width * $1.height }) ?? strip.insetBy(dx: -8, dy: -8)
    }

    /// The open ⋯ menu's scrolling list: the list holding any of its items (top or bottom ones, whichever exist).
    var menuList: XCUIElement {
        let items = ["About justScope", "Grid", "Exposure warnings", "Night mode (red)", "Field power saver",
                     "Send diagnostics", "View the log", "Use this phone as remote"]
        let has = NSPredicate(format: "label IN %@", items)
        let lists = collectionViews.containing(has)
        return lists.firstMatch.exists ? lists.firstMatch : scrollViews.containing(has).firstMatch
    }

    /// Closes an open menu with a touch at the top middle of the main window (above the menus, clear of the strip), and
    /// waits until it is really gone (closeMenu).
    func closeMenuTap() {
        if let why = closeMenu() { print("UISIM menu: \(why)") }
    }

    /// Any ⋯ menu row on screen: the top level or a submenu (English or Czech).
    var menuShown: Bool {
        menuTopRow.exists
            || buttons.matching(NSPredicate(format: "label IN %@", Self.menuSubmenus.flatMap(\.rows))).firstMatch.exists
    }

    /// Closes an open ⋯ menu (or one of its submenus) and waits until its rows are gone and the ⋯ button is back, up to
    /// `timeout` seconds; when it is still open, one more touch at another empty spot, then the same wait. Nil when it
    /// closed (or none was open), else why not; each wait that runs out is logged. Was one touch and a fixed 0.6 s: on
    /// the iPhone 17 Pro and Pro Max simulators, with the Mac's load at 35–55, the menu was still open after 0.6 s and
    /// every later menu, sheet and state entry of the layout matrix failed or was skipped (2026-12-27).
    /// The touches land only while a menu is open, so the menu takes them (a touch outside an open menu only closes it):
    /// first the top middle of the main window (above the menu, clear of the strip), then the left edge at mid-height
    /// (the menu opens from the ⋯ button at the right; the strip is at the top or bottom left).
    @discardableResult
    func closeMenu(timeout: TimeInterval = 6) -> String? {
        guard menuShown else { return nil }
        let spots: [(name: String, offset: CGVector)] = [("top middle", CGVector(dx: 0.5, dy: 0.02)),
                                                          ("left edge, mid-height", CGVector(dx: 0.03, dy: 0.5))]
        let started = Date()
        for (i, spot) in spots.enumerated() {
            let window = mainWindow
            window.coordinate(withNormalizedOffset: spot.offset).tap()
            let end = Date().addingTimeInterval(timeout)
            repeat {
                if !menuShown, buttons["menu"].firstMatch.exists {
                    if i > 0 {
                        print(String(format: "UISIM menu: closed by the second touch (%@) %.1f s after the first", spot.name,
                                     Date().timeIntervalSince(started)))
                    }
                    return nil
                }
                Thread.sleep(forTimeInterval: 0.25)
            } while Date() < end
            print("UISIM menu: still open \(Int(timeout)) s after a touch at the \(spot.name) of the main window "
                  + "\(Int(window.frame.width))x\(Int(window.frame.height)) pt")
        }
        return "the ⋯ menu stayed open after touches at the top middle and the left edge (\(Int(Date().timeIntervalSince(started))) s)"
    }

    /// Taps the top bar's "Settings: …" button and opens the Settings sheet; nil when it opened, else why not.
    func openSettingsSheet() -> String? {
        let b = buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings:")).firstMatch
        guard b.waitForExistence(timeout: 3) else { return "Settings button (“Settings: …”) not on screen" }
        b.tap()
        return settingsSheetAfterTap()
    }

    /// After a tap on the Settings button: since the quick choice (SetupsView.swift SetupsButton, operator 2026-12-19)
    /// the button opens a menu of saved settings whenever there are any, and the sheet is its "All settings…" item.
    func settingsSheetAfterTap(timeout: TimeInterval = 4) -> String? {
        let sheet = navigationBars["Settings"]
        let all = buttons["All settings…"].firstMatch
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if sheet.exists { return nil }
            if all.exists {
                all.tap()
                return sheet.waitForExistence(timeout: timeout) ? nil : "“All settings…” chosen, but the Settings sheet did not open"
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return "neither the Settings sheet nor the quick choice's “All settings…” appeared after the Settings tap"
    }
}
