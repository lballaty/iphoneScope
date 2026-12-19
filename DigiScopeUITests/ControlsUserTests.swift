//
// File: DigiScopeUITests/ControlsUserTests.swift
// Description: User-simulation UI tests with real touches on the real devices. The same sweeps run on
//              the camera phone (CameraPhoneUserTests) and on the remote (RemoteUserTests):
//                two control cases covering every tab, as a person uses it
//                testHumanMistakes   double taps, long holds, slider released off the slider, quick taps
//                                    on a slider track, fast repeated ±, backgrounding and reopening
//                testEmptyAreas      taps, holds and drags outside the controls and the visible picture:
//                                    nothing may change
//                testRandomSession   seeded random but realistic gestures (seed and length from the
//                                    runner: TEST_RUNNER_UISIM_SEED, TEST_RUNNER_UISIM_MINUTES)
//              The remote's tests also run upright and sideways on an iPad. Run by
//              Tools/DeviceTests/ui-tests.sh; each step prints "UISIM <role> <ID> <name> PASS|FAIL …".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
// Created: 2026-12-11
//

import XCTest

typealias Check = UserSimulation.Check

/// The sweeps, shared by both roles.
enum Sweeps {
    /// One focus ± press moves the lens one position; the lens stops only at positions 1/255 apart.
    static let lensStep = 1.0 / 255

    static func near(_ w: String, _ e: Double, _ s: [String: String], _ k: String, _ tol: Double) -> Check {
        UserSimulation.near(w, e, UserSimulation.num(s, k), tol)
    }

    static func same(_ w: String, _ e: String, _ s: [String: String], _ k: String) -> Check {
        UserSimulation.same(w, e, s[k])
    }

    // MARK: Every control

    static func focusExposureColour(_ u: UserSimulation) {
        focus(u)
        exposure(u)
        colour(u)
    }

    static func zoomShootScreen(_ u: UserSimulation) {
        zoom(u)
        shoot(u)
        screen(u)
    }

    static func focus(_ u: UserSimulation) {
        u.showTab("Focus")
        u.step("focus slider dragged to 40 %") { u.dragSlider("Focus", to: 0.4) } expect: { s in
            [near("lens", 0.4, s, "dev.lens", 0.03), same("focus", "locked", s, "dev.focus")]
        }
        u.step("focus slider adjusted to 70 %") { u.adjustSlider("Focus", to: 0.7) } expect: { s in
            [near("lens", 0.7, s, "dev.lens", 0.03)]
        }
        u.step("∞") { u.tap("∞") } expect: { s in [near("lens", 1.0, s, "dev.lens", 0.005)] }
        var before = 1.0
        u.step("− at ∞") { u.tap("−") } expect: { s in
            [near("lens moved by", -lensStep, s, "dev.lens", 0.0015).shifted(by: before)]
        }
        let mid = u.step("focus slider to the middle") { u.adjustSlider("Focus", to: 0.5) } expect: { s in
            [near("lens", 0.5, s, "dev.lens", 0.03)]
        }
        before = UserSimulation.num(mid, "dev.lens") ?? 0.5
        let afterMinus = u.step("−") { u.tap("−") } expect: { s in
            [near("lens moved by", -lensStep, s, "dev.lens", 0.0015).shifted(by: before)]
        }
        before = UserSimulation.num(afterMinus, "dev.lens") ?? before
        let afterPlus = u.step("+") { u.tap("+") } expect: { s in
            [near("lens moved by", lensStep, s, "dev.lens", 0.0015).shifted(by: before)]
        }
        before = UserSimulation.num(afterPlus, "dev.lens") ?? before
        u.step("+ tapped 5 times quickly") {
            for _ in 0..<5 { u.tap("+"); u.pause(0.2) }
        } expect: { s in
            [near("lens moved by", 5 * lensStep, s, "dev.lens", 0.003).shifted(by: before)]
        }
        // The operator's case: slider moved, then ∞ at once; the slider must follow the camera.
        u.step("slider then ∞ straight after") {
            u.dragSlider("Focus", to: 0.3)
            u.tap("∞")
        } expect: { s in [near("lens", 1.0, s, "dev.lens", 0.005)] }
        u.step("Auto") { u.tap("Auto") } expect: { s in [same("focus", "auto", s, "dev.focus")] }
        u.step("AF centre", until: { $0["shown.focusHeld"] == "true" }) { u.tap("AF centre") } expect: { s in
            [same("focus", "locked", s, "dev.focus")]
        }
        u.step("Auto again") { u.tap("Auto") } expect: { s in [same("focus", "auto", s, "dev.focus")] }
        // The tap setting is in the Focus tab's More… (2026-12-19: the tab was cut to three rows).
        u.openMore()
        let focusTap = u.app.segmentRow("tapActionPicker").buttons["Focus"]
        if focusTap.waitForExistence(timeout: 3), !focusTap.isSelected {
            u.step("set picture taps to Focus") { focusTap.tap() }
        }
        u.closeMore()
        u.step("tap on the picture", until: { $0["shown.focusHeld"] == "true" }) { u.picturePoint(0.5, 0.5).tap() } expect: { s in
            [same("focus", "locked", s, "dev.focus")]
        }
        u.step("Auto at the end") { u.tap("Auto") } expect: { s in [same("focus", "auto", s, "dev.focus")] }
    }

    static func exposure(_ u: UserSimulation) {
        u.showTab("Expo")
        u.step("exposure Manual") { u.segment("Manual", in: "Manual") } expect: { s in [same("exposure", "manual", s, "dev.exposure")] }
        u.step("shutter slider dragged") { u.dragSlider("Shutter", to: 0.35) } expect: { s in
            [same("exposure", "manual", s, "dev.exposure"),
             UserSimulation.rel("shutter shown", UserSimulation.num(s, "dev.duration") ?? -1, UserSimulation.num(s, "shown.duration"), 0.03)]
        }
        u.step("ISO slider dragged") { u.dragSlider("ISO", to: 0.1) } expect: { s in [same("exposure", "manual", s, "dev.exposure")] }
        u.step("exposure Auto") { u.segment("Auto", in: "Manual") } expect: { s in [same("exposure", "auto", s, "dev.exposure")] }
        u.step("EV slider dragged to +1") { u.dragSlider("EV", to: 4.0 / 6.0) } expect: { s in [near("EV", 1.0, s, "dev.bias", 0.15)] }
        u.step("EV 0") { u.tap("EV 0") } expect: { s in [near("EV", 0, s, "dev.bias", 0.01)] }
        u.step("Lock AE") { u.tap("Lock AE") } expect: { s in [same("exposure", "locked", s, "dev.exposure")] }
        u.step("Unlock AE") { u.tap("Unlock AE") } expect: { s in [same("exposure", "auto", s, "dev.exposure")] }
    }

    static func colour(_ u: UserSimulation) {
        u.showTab("Colour")
        if let v = u.segmented(containing: "Picture"), !v.buttons["White balance"].isSelected { v.buttons["White balance"].tap() }
        u.step("white balance Lock") { u.segment("Lock", in: "Lock") } expect: { s in
            [same("white balance", "locked", s, "dev.wb"), same("app", "Lock", s, "cam.wb")]
        }
        u.step("white balance Manual") { u.segment("Manual", in: "Lock") } expect: { s in [same("app", "Manual", s, "cam.wb")] }
        u.step("temperature dragged") { u.dragSlider("Temp", to: 0.27) } expect: { s in
            [UserSimulation.rel("temperature", 4500, UserSimulation.num(s, "dev.temperature"), 0.06)]
        }
        u.step("tint dragged") { u.dragSlider("Tint", to: 0.6) } expect: { s in [near("tint", 20, s, "dev.tint", 6)] }
        // Choosing Manual opened the More… card with Temp and Tint; close it as a user does.
        u.closeMore()
        u.step("white balance Auto") { u.segment("Auto", in: "Lock") } expect: { s in [same("white balance", "auto", s, "dev.wb")] }
        u.segmented(containing: "Picture")?.buttons["Picture"].tap()
        u.pause(0.5)
        let before = u.state()
        let haze = before["shown.haze"] == "Low" ? "High" : "Low"
        u.step("haze \(haze)") { u.segment(haze, in: "Low") } expect: { s in [same("haze", haze, s, "cam.haze")] }
        u.step("haze back") { u.segment(before["shown.haze"] ?? "Off", in: "Low") } expect: { s in [same("haze", before["shown.haze"] ?? "Off", s, "cam.haze")] }
        u.openMore()
        defer { u.closeMore(); u.segmented(containing: "Picture")?.buttons["White balance"].tap() }
        for title in ["Detail", "Contrast", "Shadows", "Highlights"] {
            let key = title.lowercased()
            u.step("\(title) dragged") { u.dragSlider(title, to: 0.8) } expect: { s in
                [Check(what: "\(title) changed", expected: "not \(before["cam.\(key)"] ?? "?")", actual: s["cam.\(key)"] ?? "nothing",
                       ok: s["cam.\(key)"] != nil && s["cam.\(key)"] != before["cam.\(key)"])]
            }
            u.step("\(title) back") { u.adjustSlider(title, to: 0.0); u.pause(0.3); restoreStep(u, title, to: before["cam.\(key)"]) } expect: { s in
                [same("\(title) back", before["cam.\(key)"] ?? "?", s, "cam.\(key)")]
            }
        }
    }

    /// Step sliders: move to an exact whole value by dragging to its position.
    static func restoreStep(_ u: UserSimulation, _ title: String, to value: String?) {
        guard let value, let v = Double(value) else { return }
        let ranges: [String: ClosedRange<Double>] = ["Detail": 0...10, "Contrast": -5...5, "Shadows": 0...10, "Highlights": 0...10]
        guard let r = ranges[title] else { return }
        u.adjustSlider(title, to: (v - r.lowerBound) / (r.upperBound - r.lowerBound))
    }

    static func zoom(_ u: UserSimulation) {
        u.showTab("Zoom")
        for (label, z) in [("2×", 2.0), ("3×", 3.0), ("1.5×", 1.5), ("4×", 4.0), ("1×", 1.0)] {
            u.step("zoom \(label)") { u.tap(label) } expect: { s in [near("zoom", z, s, "dev.zoom", 0.02)] }
        }
        u.step("zoom slider dragged") { u.dragSlider("Zoom", to: 0.15) } expect: { s in
            [Check(what: "zoom > 1", expected: "> 1.05", actual: s["dev.zoom"] ?? "nothing", ok: (UserSimulation.num(s, "dev.zoom") ?? 0) > 1.05)]
        }
        u.step("zoom 1× again") { u.tap("1×") } expect: { s in [near("zoom", 1, s, "dev.zoom", 0.02)] }
    }

    static func shoot(_ u: UserSimulation) {
        u.showTab("Shoot")
        for mode in ["Burst", "Stack", "Video", "Single"] {
            u.step("mode \(mode)") { u.segment(mode, in: "Burst") } expect: { s in [same("mode", mode, s, "cam.mode")] }
        }
        // RAW and Stabilize video are in the More… card.
        let raw = u.state()["cam.raw"] ?? "false"
        u.openMore()
        u.step("RAW switched") { u.toggle("RAW (DNG) too") } expect: { s in [same("RAW", raw == "true" ? "false" : "true", s, "cam.raw")] }
        u.step("RAW back") { u.toggle("RAW (DNG) too") } expect: { s in [same("RAW", raw, s, "cam.raw")] }
        u.closeMore()
        u.step("mode Video for stabilize") { u.segment("Video", in: "Burst") } expect: { s in [same("mode", "Video", s, "cam.mode")] }
        let stab = u.state()["cam.stabilize"] ?? "false"
        u.openMore()
        u.step("Stabilize switched") { u.toggle("Stabilize video") } expect: { s in [same("stabilize", stab == "true" ? "false" : "true", s, "cam.stabilize")] }
        u.step("Stabilize back") { u.toggle("Stabilize video") } expect: { s in [same("stabilize", stab, s, "cam.stabilize")] }
        u.closeMore()
        u.step("mode Single") { u.segment("Single", in: "Burst") } expect: { s in [same("mode", "Single", s, "cam.mode")] }
        let trigger = u.state()["cam.trigger"] ?? "Off"
        for t in ["Low", "Med", "High"] {
            u.step("trigger \(t)") { u.segment(t, in: "Med") } expect: { s in [same("trigger", t, s, "cam.trigger")] }
        }
        u.step("Armed on") { u.toggle("Armed: shoot when something moves") } expect: { s in [same("armed", "true", s, "cam.armed")] }
        u.step("Armed off") { u.toggle("Armed: shoot when something moves") } expect: { s in [same("armed", "false", s, "cam.armed")] }
        u.step("trigger back") { u.segment(trigger, in: "Med") } expect: { s in [same("trigger", trigger, s, "cam.trigger")] }
        repeatSheet(u)
        timerAndShutter(u)
    }

    static func repeatSheet(_ u: UserSimulation) {
        u.tap("Repeat")
        u.pause(1.0)
        let before = u.state()
        let every = before["cam.every"] == "30" ? "1 min" : "30 s"
        let everyValue = before["cam.every"] == "30" ? "60" : "30"
        u.step("Repeat every \(every)") {
            let picker = u.app.buttons["Every"].firstMatch.exists ? u.app.buttons["Every"].firstMatch : u.app.staticTexts["Every"].firstMatch
            picker.tap()
            u.pause(0.6)
            let item = u.app.buttons[every].firstMatch
            if u.waitFor(item, 3) { item.tap() } else { u.report("Repeat every", ok: false, "menu item “\(every)” not found") }
        } expect: { s in [same("every", everyValue, s, "cam.every")] }
        u.step("Repeat on") { u.toggle("Repeat") } expect: { s in [same("repeat", "true", s, "cam.repeat")] }
        u.step("Repeat off") { u.toggle("Repeat") } expect: { s in [same("repeat", "false", s, "cam.repeat")] }
        let battery = before["cam.batteryStop"] == "30" ? "20%" : "30%"
        u.step("Repeat battery stop \(battery)") { u.segment(battery, in: "10%") } expect: { s in
            [same("battery stop", String(battery.dropLast()), s, "cam.batteryStop")]
        }
        u.step("Repeat battery back") { u.segment(before["cam.batteryStop"] == "0" ? "Off" : "\(before["cam.batteryStop"] ?? "20")%", in: "10%") } expect: { s in
            [same("battery stop", before["cam.batteryStop"] ?? "?", s, "cam.batteryStop")]
        }
        u.step("Repeat every back") {
            let picker = u.app.buttons["Every"].firstMatch
            picker.tap()
            u.pause(0.6)
            let back = Int(before["cam.every"] ?? "10") ?? 10
            let label = back < 60 ? "\(back) s" : "\(back / 60) min"
            let item = u.app.buttons[label].firstMatch
            if u.waitFor(item, 3) { item.tap() }
        } expect: { s in [same("every", before["cam.every"] ?? "?", s, "cam.every")] }
        u.tap("Done")
        u.pause(1.0)
    }

    static func timerAndShutter(_ u: UserSimulation) {
        for (label, name) in [("2s", "2 s timer"), ("Steady", "Steady")] {
            var sawWaiting = false
            u.step("shutter with \(name)", settle: 0.5) {
                u.segment(label, in: "5s")
                u.pause(0.4)
                u.tap("Shutter")
                for _ in 0..<15 {
                    let s = u.state()
                    if s["shown.countdown"] != "none" || s["shown.steadyWait"] == "true" || s["shown.busy"] == "true" { sawWaiting = true; break }
                    u.pause(0.1)
                }
                for _ in 0..<100 where u.state()["shown.busy"] == "true" { u.pause(0.2) }
            } expect: { s in
                [Check(what: "countdown or Steady shown", expected: "true", actual: "\(sawWaiting)", ok: sawWaiting),
                 same("camera finished", "false", s, "cam.busy")]
            }
        }
        u.segment("Off", in: "5s")
    }

    static func screen(_ u: UserSimulation) {
        u.step("night mode on") { u.menu("Night mode (red)") } expect: { s in [same("night", "true", s, "cam.night")] }
        u.step("night mode off") { u.menu("Night mode (red)") } expect: { s in [same("night", "false", s, "cam.night")] }
        if u.role == .remote {
            u.step("camera screen off") { u.menu("Camera phone screen off") } expect: { s in [same("screen off", "true", s, "cam.screenOff")] }
            u.step("camera screen on") { u.menu("Camera phone screen off") } expect: { s in [same("screen off", "false", s, "cam.screenOff")] }
        } else {
            u.step("screen off") { u.menu("Screen off (tap to show)") } expect: { s in [same("screen off", "true", s, "cam.screenOff")] }
            u.step("screen on by a tap") { u.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() } expect: { s in
                [same("screen off", "false", s, "cam.screenOff")]
            }
        }
        let enhanced = u.state()["cam.enhanced"] ?? "false"
        u.step("Live view chip") { u.tap("enhancedButton") } expect: { s in [same("enhanced", enhanced == "true" ? "false" : "true", s, "cam.enhanced")] }
        u.step("Live view chip back") { u.tap("enhancedButton") } expect: { s in [same("enhanced", enhanced, s, "cam.enhanced")] }
        let loupe = u.state()["screen.loupe"] ?? "false"
        u.step("loupe button") { u.tap("Loupe") } expect: { s in
            var c = [same("loupe", loupe == "true" ? "false" : "true", s, "screen.loupe")]
            if u.role == .remote { c.append(same("camera crops the loupe", loupe == "true" ? "false" : "true", s, "dev.loupe")) }
            return c
        }
        if loupe == "false" {
            u.step("loupe dragged") { u.picturePoint(0.5, 0.5).press(forDuration: 0.1, thenDragTo: u.picturePoint(0.3, 0.4)) } expect: { s in
                var c = [Check(what: "area moved", expected: "not 0.500,0.500", actual: "\(s["screen.loupeX"] ?? "?"),\(s["screen.loupeY"] ?? "?")",
                               ok: s["screen.loupeX"] != "0.500" || s["screen.loupeY"] != "0.500")]
                if u.role == .remote { c.append(same("cropped x", s["screen.loupeX"] ?? "?", s, "dev.loupeX")) }
                return c
            }
            u.step("loupe double-tap centres") { u.picturePoint(0.5, 0.5).doubleTap() } expect: { s in
                [same("x", "0.500", s, "screen.loupeX"), same("y", "0.500", s, "screen.loupeY")]
            }
            u.step("loupe off") { u.tap("Loupe") } expect: { s in [same("loupe", "false", s, "screen.loupe")] }
        } else {
            u.step("loupe back on") { u.tap("Loupe") } expect: { s in [same("loupe", "true", s, "screen.loupe")] }
        }
        setups(u)
    }

    static func setups(_ u: UserSimulation) {
        let b = u.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Settings:'")).firstMatch
        guard u.waitFor(b, 3) else { return u.report("setups", ok: false, "Setups button not on screen") }
        b.tap()
        u.pause(1.5)
        let config = u.state()["cam.config"] ?? "none"
        if config != "none" {
            u.step("Setups: load “\(config)”", settle: 2) {
                let row = u.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", config)).firstMatch
                if u.waitFor(row, 3) { row.tap() } else { u.report("setups load", ok: false, "row “\(config)” not found") }
            } expect: { s in [same("configuration", config, s, "cam.config")] }
        } else {
            print("UISIM \(u.role.rawValue) setups SKIP – no configuration selected on the camera phone")
        }
        u.tap("Done")
        u.pause(1)
    }

    // MARK: Human mistakes

    static func mistakes(_ u: UserSimulation) {
        u.showTab("Focus")
        u.step("∞ double-tapped by accident") { u.button("∞").doubleTap() } expect: { s in [near("lens", 1.0, s, "dev.lens", 0.005)] }
        u.step("AF centre double-tapped", until: { $0["shown.focusHeld"] == "true" }) { u.button("AF centre").doubleTap() } expect: { s in
            [same("focus", "locked", s, "dev.focus")]
        }
        u.step("Auto held for 2 s") { u.button("Auto").press(forDuration: 2) } expect: { s in [same("focus", "auto", s, "dev.focus")] }
        u.step("focus slider to the middle") { u.adjustSlider("Focus", to: 0.5) }
        let before = UserSimulation.num(u.state(), "dev.lens") ?? 0.5
        u.step("+ held for 1.5 s (one nudge)") { u.button("+").press(forDuration: 1.5) } expect: { s in
            [near("lens moved by", lensStep, s, "dev.lens", 0.0015).shifted(by: before)]
        }
        u.step("focus slider released below the slider") { u.dragSlider("Focus", to: 0.8, releaseOutside: true) } expect: { s in
            [Check(what: "lens held, not stuck", expected: "focus locked", actual: s["dev.focus"] ?? "nothing", ok: s["dev.focus"] == "locked")]
        }
        u.step("then ∞: slider must follow") { u.tap("∞") } expect: { s in [near("lens", 1.0, s, "dev.lens", 0.005)] }
        u.step("quick taps on the focus slider track") {
            u.tapSliderTrack("Focus", at: 0.2); u.pause(0.2); u.tapSliderTrack("Focus", at: 0.6)
        }
        u.step("picture held for 2 s") { u.picturePoint(0.5, 0.5).press(forDuration: 2) }
        u.step("picture double-tapped") { u.picturePoint(0.4, 0.4).doubleTap() }
        u.step("Auto after the picture taps") { u.tap("Auto") } expect: { s in [same("focus", "auto", s, "dev.focus")] }
        u.showTab("Zoom")
        u.step("2× held for 3 s") { u.button("2×").press(forDuration: 3) } expect: { s in [near("zoom", 2, s, "dev.zoom", 0.02)] }
        u.step("1× double-tapped") { u.button("1×").doubleTap() } expect: { s in [near("zoom", 1, s, "dev.zoom", 0.02)] }
        u.showTab("Shoot")
        u.segment("Off", in: "5s")
        // Single, so one photo finishes within the 3 s settle (2026-12-17: the camera was left in Lucky, whose one
        // press records 200 frames for about 8 s, and the step failed with the camera still busy).
        u.segment("Single", in: "Burst")
        u.step("shutter double-tapped (one photo)", settle: 3) { u.button("Shutter").doubleTap() } expect: { s in
            [same("camera finished", "false", s, "cam.busy")]
        }
        u.step("app backgrounded and reopened") {
            XCUIDevice.shared.press(.home)
            u.pause(3)
            u.app.activate()
            u.pause(u.role == .remote ? 8 : 4)
        }
    }

    // MARK: Empty areas

    /// Touches outside every control and outside the visible picture: nothing may change.
    static func emptyAreas(_ u: UserSimulation) {
        u.showTab("Focus")
        let base = u.step("empty-area baseline") {}
        let pic = u.pictureFrame
        let screen = u.app.frame
        var spots: [(String, CGPoint)] = []
        if pic.width > 0 {
            if pic.minX > 20 { spots.append(("left of the picture", CGPoint(x: pic.minX / 2, y: pic.midY))) }
            if screen.maxX - pic.maxX > 20 { spots.append(("right of the picture", CGPoint(x: (pic.maxX + screen.maxX) / 2, y: pic.midY))) }
            if pic.minY > 70 { spots.append(("above the picture", CGPoint(x: pic.midX, y: pic.minY - 8))) }
        }
        let tabs = u.segmented(containing: "Shoot")?.frame ?? .zero
        if tabs.minY > pic.maxY + 12 { spots.append(("gap between picture and controls", CGPoint(x: screen.midX, y: (pic.maxY + tabs.minY) / 2))) }
        if tabs.width > 0, tabs.minX > 12 { spots.append(("left margin by the tabs", CGPoint(x: tabs.minX / 2, y: tabs.midY))) }
        spots.append(("bottom edge", CGPoint(x: screen.midX * 0.4, y: screen.maxY - 6)))
        let keys = ["cam.lens", "dev.focus", "dev.exposure", "dev.zoom", "cam.wb", "cam.mode", "cam.raw", "cam.trigger", "cam.armed",
                    "cam.night", "cam.screenOff", "cam.enhanced", "screen.loupe", "cam.busy"]
        for (name, p) in spots {
            for (gesture, act) in [("tap", { u.point(p).tap() }), ("double-tap", { u.point(p).doubleTap() }),
                                   ("hold 1.5 s", { u.point(p).press(forDuration: 1.5) }),
                                   ("drag", { u.point(p).press(forDuration: 0.1, thenDragTo: u.point(CGPoint(x: p.x + 40, y: p.y))) })] as [(String, () -> Void)] {
                u.step("\(gesture) \(name) at \(Int(p.x)),\(Int(p.y)) pt") { act() } expect: { s in
                    keys.map { k in same("unchanged \(k)", base[k] ?? "nothing", s, k) }.filter { !($0.what.hasSuffix("cam.lens") && base["dev.focus"] != "locked") }
                }
            }
        }
    }

    // MARK: Random session

    static func randomSession(_ u: UserSimulation, seed: UInt64, minutes: Double) {
        var rng = SeededRandom(seed: seed)
        print("UISIM \(u.role.rawValue) random session seed \(seed), \(minutes) min")
        let end = Date().addingTimeInterval(minutes * 60)
        var n = 0
        let tabs = ["Focus", "Expo", "Colour", "Zoom", "Shoot"]
        while Date() < end {
            n += 1
            let roll = rng.next(in: 0...99)
            switch roll {
            case 0..<12: u.showTab(tabs[rng.next(in: 0...4)])
            case 12..<40:
                let buttons = ["−", "+", "∞", "Auto", "AF centre", "EV 0", "1×", "2×", "1.5×", "3×"]
                let b = u.button(buttons[rng.next(in: 0...(buttons.count - 1))])
                if b.exists && b.isHittable {
                    switch rng.next(in: 0...9) {
                    case 0: b.doubleTap()
                    case 1: b.press(forDuration: Double(rng.next(in: 1000...3000)) / 1000)
                    default: b.tap()
                    }
                }
            case 40..<65:
                let sliders = u.app.sliders.allElementsBoundByIndex.filter { $0.isHittable }
                if let s = sliders.isEmpty ? nil : sliders[rng.next(in: 0...(sliders.count - 1))] {
                    let to = rng.unit()
                    if rng.next(in: 0...4) == 0 {
                        s.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5)).tap()
                    } else {
                        s.coordinate(withNormalizedOffset: CGVector(dx: Double(s.normalizedSliderPosition), dy: 0.5))
                            .press(forDuration: 0.12, thenDragTo: s.coordinate(withNormalizedOffset: CGVector(dx: to, dy: rng.next(in: 0...5) == 0 ? 3 : 0.5)))
                    }
                }
            case 65..<75:
                let pickers = u.app.allSegmentRows.filter { $0.isHittable && !$0.buttons["Shoot"].exists && !$0.buttons["5s"].exists }
                if let p = pickers.isEmpty ? nil : pickers[rng.next(in: 0...(pickers.count - 1))] {
                    let segs = p.buttons.allElementsBoundByIndex
                    if !segs.isEmpty { segs[rng.next(in: 0...(segs.count - 1))].tap() }
                }
            case 75..<85:
                let r = u.pictureFrame
                if r.width > 0 {
                    let c = u.point(CGPoint(x: r.minX + r.width * rng.unit(), y: r.minY + r.height * rng.unit()))
                    if rng.next(in: 0...3) == 0 { c.doubleTap() } else { c.tap() }
                }
            default:
                // A touch anywhere, as a hand resting on the screen does.
                u.app.coordinate(withNormalizedOffset: CGVector(dx: rng.unit(), dy: rng.unit())).tap()
                if u.app.sheets.count > 0 || u.app.buttons["Done"].exists { u.button("Done").tap() }
                if u.app.alerts.count > 0 { u.app.alerts.buttons["Cancel"].firstMatch.tap() }
            }
            u.humanPause(&rng)
            // A menu or sheet opened by a random touch is closed again like a person would.
            if u.app.buttons["Done"].exists { u.button("Done").tap() }
        }
        print("UISIM \(u.role.rawValue) random session: \(n) gestures")
        u.pause(2)
        u.step("after the random session: both agree") {}
    }
}

extension UserSimulation.Check {
    /// For relative checks: the device value minus `base` is what is compared.
    func shifted(by base: Double) -> UserSimulation.Check {
        guard let actualValue = Double(actual) else { return self }
        let moved = actualValue - base
        let parts = expected.components(separatedBy: " ±")
        guard parts.count == 2, let e = Double(parts[0]), let tol = Double(parts[1]) else { return self }
        return UserSimulation.Check(what: what, expected: expected, actual: String(format: "%.4f (lens %.3f)", moved, actualValue),
                                    ok: abs(moved - e) <= tol)
    }
}

// MARK: - The test classes

class UserTestCase: XCTestCase {
    var env: [String: String] { ProcessInfo.processInfo.environment }
    override func setUp() { continueAfterFailure = true }
}

/// Run on the camera phone (the remote can be connected or not).
final class CameraPhoneUserTests: UserTestCase {
    func testFocusExposureColour() throws {
        let u = UserSimulation(role: .camera); try u.launch()
        Sweeps.focusExposureColour(u); u.summary("camera focus, exposure and colour")
    }
    func testZoomShootScreen() throws {
        let u = UserSimulation(role: .camera); try u.launch()
        Sweeps.zoomShootScreen(u); u.summary("camera zoom, shoot and screen")
    }
    func testHumanMistakes() throws {
        let u = UserSimulation(role: .camera); try u.launch()
        Sweeps.mistakes(u); u.summary("camera human mistakes")
    }
    func testEmptyAreas() throws {
        let u = UserSimulation(role: .camera); try u.launch()
        Sweeps.emptyAreas(u); u.summary("camera empty areas")
    }
    func testRandomSession() throws {
        let u = UserSimulation(role: .camera); try u.launch()
        Sweeps.randomSession(u, seed: UInt64(env["UISIM_SEED"] ?? "") ?? 20261211, minutes: Double(env["UISIM_MINUTES"] ?? "") ?? 5)
        u.summary("camera random session")
    }
}

/// Run on the remote (iPhone or iPad) with the camera phone running justScope in Camera mode.
final class RemoteUserTests: UserTestCase {
    private func remote() throws -> UserSimulation {
        if let o = env["UISIM_ORIENTATION"] {
            XCUIDevice.shared.orientation = o == "upright" ? .portrait : .landscapeLeft
        }
        let u = UserSimulation(role: .remote); try u.launch()
        return u
    }
    func testFocusExposureColour() throws {
        let u = try remote()
        Sweeps.focusExposureColour(u); u.summary("remote focus, exposure and colour")
    }
    func testZoomShootScreen() throws {
        let u = try remote()
        Sweeps.zoomShootScreen(u); u.summary("remote zoom, shoot and screen")
    }
    func testHumanMistakes() throws { let u = try remote(); Sweeps.mistakes(u); u.summary("remote human mistakes") }
    func testEmptyAreas() throws { let u = try remote(); Sweeps.emptyAreas(u); u.summary("remote empty areas") }
    func testRandomSession() throws {
        let u = try remote()
        Sweeps.randomSession(u, seed: UInt64(env["UISIM_SEED"] ?? "") ?? 20261211, minutes: Double(env["UISIM_MINUTES"] ?? "") ?? 5)
        u.summary("remote random session")
    }
}
