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
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): Repeat sheet's "Every, …" picker and scrolled battery row, Focus mode chosen before
//               AF centre and ±, Settings via the quick choice, empty spots clear of every control and the strip,
//               random and screen-on touches in main-window coordinates and never on the strip
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): loupe drag and double tap on the loupe view; a heat-disabled Live view chip is a FAIL
//               with that reason
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): Steady passes when the shot is taken at once (capture counts); the Live view chip
//               disabled while the camera phone reports serious/critical heat is the by-design PASS
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix2): focus, exposure and colour sliders set directly (setSlider) and the applied value
//               checked, not dragged and corrected (UC2, UC20, UC34 failed on drag corrections that never settled)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): repeat guard (Sweeps.repeatOff) at the start of HumanMistakes and the timer/shutter sweep,
//               at the end of ZoomShootScreen and in its tearDown; Mac check RepeatGuard keeps it there
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/onesession): RemoteUserTests test…_sideways / test…_upright (OneSessionVariants.swift), so ui-tests.sh
//               runs both orientations in one XCTest session
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 iPad run fixes): the remote judges a disabled Live view chip by the camera phone's hot pause
//               (cam.enhancedPaused), not the iPad's heat; the random session wakes a dark screen before each gesture
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 upload-gate fixes): the Settings sheet's configuration row, its ⋯ and Load are scrolled into
//               view before the touch (row “Moon” was below the fold of the 17-configuration list)
// Last Updated: 2027-01-02 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a0add3608fcd21a60): the remote user tests first check that the camera phone is in Scope
//               ("camera phone in Scope"), as they are written for it; the Setups step switches the mode back after
//               loading a configuration of the other mode (modeBack) and closes the "Photos are saved on" reminder
//               over the tab row (closeTransferReminder), also at each remote test's start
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
        repeatOff(u, "end of zoom, shoot and screen")
    }

    /// Turns Repeat off when an earlier step or test left it on, and logs what it found and did ("UISIM <role> repeat
    /// guard (<when>) …"). Build 10 regression: one failed "Repeat off" step in ZoomShootScreen left Repeat on, the
    /// shutter then read "Start repeat", and HumanMistakes failed "button “Shutter” not on screen". Run at the start of
    /// every sweep that presses the shutter by name, at the end of ZoomShootScreen and in tearDown.
    static func repeatOff(_ u: UserSimulation, _ when: String) {
        let who = "UISIM \(u.role.rawValue) repeat guard (\(when))"
        guard u.app.state == .runningForeground else { return print("\(who): app not in the foreground, nothing checked") }
        func shutterLabel() -> String { ["Stop repeat", "Start repeat", "Shutter"].first { u.button($0).exists } ?? "none" }
        let s = u.state(), label = shutterLabel()
        let found = "Repeat \(s["cam.repeat"] ?? "?"), shutter reads “\(label)”"
        guard s["cam.repeat"] == "true" || label == "Start repeat" || label == "Stop repeat" else {
            return print("\(who): \(found); nothing to do")
        }
        print("\(who): found \(found); turning Repeat off")
        var done: [String] = []
        if label == "Stop repeat" { u.button("Stop repeat").tap(); u.pause(1.5); done.append("stopped the running repeat") }
        // A sheet or the More… card left open covers the panel.
        if u.button("Done").exists, u.button("Done").isHittable { u.button("Done").tap(); u.pause(1.0); done.append("closed an open sheet") }
        u.showTab("Shoot")
        // The Repeat button is disabled in Video mode.
        if u.button("Repeat").exists, !u.button("Repeat").isEnabled { u.segment("Single", in: "Burst"); done.append("mode Single") }
        u.tap("Repeat")
        u.pause(1.0)
        if u.switchIsOn("Repeat") != false { u.toggle("Repeat"); u.pause(1.0); done.append("switched Repeat off in its sheet") }
        u.tap("Done")
        u.pause(1.0)
        let after = u.state()["cam.repeat"] ?? "?", nowLabel = shutterLabel()
        u.report("repeat guard (\(when))", ok: after != "true" && nowLabel != "Start repeat" && nowLabel != "Stop repeat",
                 "found \(found); did: \(done.isEmpty ? "opened the Repeat sheet" : done.joined(separator: ", ")); now Repeat \(after), shutter reads “\(nowLabel)”")
    }

    static func focus(_ u: UserSimulation) {
        u.showTab("Focus")
        // Sliders in these sweeps are set directly (UserSimulation.setSlider) and the camera's value checked; finger drags
        // on sliders stay in HumanMistakes (released off the slider) and the zoom slider.
        u.step("focus slider set to 40 %") { u.setSlider("Focus", to: 0.4) } expect: { s in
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
            u.setSlider("Focus", to: 0.3, verify: false)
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
        u.step("shutter slider set") { u.setSlider("Shutter", to: 0.35) } expect: { s in
            [same("exposure", "manual", s, "dev.exposure"),
             UserSimulation.rel("shutter shown", UserSimulation.num(s, "dev.duration") ?? -1, UserSimulation.num(s, "shown.duration"), 0.03)]
        }
        u.step("ISO slider set") { u.setSlider("ISO", to: 0.1) } expect: { s in [same("exposure", "manual", s, "dev.exposure")] }
        u.step("exposure Auto") { u.segment("Auto", in: "Manual") } expect: { s in [same("exposure", "auto", s, "dev.exposure")] }
        u.step("EV slider set to +1") { u.setSlider("EV", to: 4.0 / 6.0) } expect: { s in [near("EV", 1.0, s, "dev.bias", 0.15)] }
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
        u.step("temperature set") { u.setSlider("Temp", to: 0.27) } expect: { s in
            [UserSimulation.rel("temperature", 4500, UserSimulation.num(s, "dev.temperature"), 0.06)]
        }
        u.step("tint set") { u.setSlider("Tint", to: 0.6) } expect: { s in [near("tint", 20, s, "dev.tint", 6)] }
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
            u.step("\(title) set") { u.setSlider(title, to: 0.8) } expect: { s in
                [Check(what: "\(title) changed", expected: "not \(before["cam.\(key)"] ?? "?")", actual: s["cam.\(key)"] ?? "nothing",
                       ok: s["cam.\(key)"] != nil && s["cam.\(key)"] != before["cam.\(key)"])]
            }
            u.step("\(title) back") { restoreStep(u, title, to: before["cam.\(key)"]) } expect: { s in
                [same("\(title) back", before["cam.\(key)"] ?? "?", s, "cam.\(key)")]
            }
        }
    }

    /// Step sliders: set to an exact whole value's position.
    static func restoreStep(_ u: UserSimulation, _ title: String, to value: String?) {
        guard let value, let v = Double(value) else { return }
        let ranges: [String: ClosedRange<Double>] = ["Detail": 0...10, "Contrast": -5...5, "Shadows": 0...10, "Highlights": 0...10]
        guard let r = ranges[title] else { return }
        u.setSlider(title, to: (v - r.lowerBound) / (r.upperBound - r.lowerBound))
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
        if u.app.buttons["videoSettingsRow"].firstMatch.exists || u.app.descendants(matching: .any)["videoSettingsRow"].firstMatch.exists {
            // Build 13 (Design/Video-Settings.md): the Stabilize video switch became the Video settings sheet's
            // Stabilisation choice (device run 2026-12-31: "switch “Stabilize video” not on screen").
            func stabilisation(_ choice: String) {
                // By coordinate, like the switch it replaced: inside the More… card iOS reports the row "not hittable"
                // (device run 2026-12-31 06:35, a plain tap() failed the whole test and left the phone in Video mode).
                let row = u.app.descendants(matching: .any)["videoSettingsRow"].firstMatch
                guard row.exists else { return u.report("Stabilisation \(choice)", ok: false, "Video settings row not on screen") }
                row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                let picker = u.app.descendants(matching: .any)["videoStabilisationPicker"].firstMatch
                guard picker.waitForExistence(timeout: 5) else { return u.report("Stabilisation \(choice)", ok: false, "Video settings sheet did not open") }
                let segment = picker.buttons[choice].firstMatch
                if segment.exists { segment.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
                else { u.report("Stabilisation \(choice)", ok: false, "Stabilisation “\(choice)” not offered") }
                u.pause(1)
                let done = u.app.navigationBars.buttons["Done"].firstMatch
                if done.exists { done.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
                u.pause(1)
            }
            u.step("Stabilize switched") { stabilisation(stab == "true" ? "Off" : "Standard") } expect: { s in
                [same("stabilize", stab == "true" ? "false" : "true", s, "cam.stabilize")]
            }
            u.step("Stabilize back") { stabilisation(stab == "true" ? "Standard" : "Off") } expect: { s in [same("stabilize", stab, s, "cam.stabilize")] }
        } else {
            u.step("Stabilize switched") { u.toggle("Stabilize video") } expect: { s in [same("stabilize", stab == "true" ? "false" : "true", s, "cam.stabilize")] }
            u.step("Stabilize back") { u.toggle("Stabilize video") } expect: { s in [same("stabilize", stab, s, "cam.stabilize")] }
        }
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
        u.step("Repeat every \(every)") { chooseEvery(u, every) } expect: { s in [same("every", everyValue, s, "cam.every")] }
        u.step("Repeat on") { u.toggle("Repeat") } expect: { s in [same("repeat", "true", s, "cam.repeat")] }
        u.step("Repeat off") { u.toggle("Repeat") } expect: { s in [same("repeat", "false", s, "cam.repeat")] }
        let battery = before["cam.batteryStop"] == "30" ? "20%" : "30%"
        // "Stop at battery" is below the fold of the sheet on the iPhone 12 (build 7 device run 2026-12-25: "segmented
        // control with 10% not on screen"): scrolled into view as a person would.
        u.step("Repeat battery stop \(battery)") {
            if u.reveal(u.app.buttons["10%"].firstMatch, in: u.app.collectionViews.firstMatch, what: "Repeat sheet's Stop at battery") {
                u.segment(battery, in: "10%")
            }
        } expect: { s in
            [same("battery stop", String(battery.dropLast()), s, "cam.batteryStop")]
        }
        u.step("Repeat battery back") {
            if u.reveal(u.app.buttons["10%"].firstMatch, in: u.app.collectionViews.firstMatch, what: "Repeat sheet's Stop at battery") {
                u.segment(before["cam.batteryStop"] == "0" ? "Off" : "\(before["cam.batteryStop"] ?? "20")%", in: "10%")
            }
        } expect: { s in
            [same("battery stop", before["cam.batteryStop"] ?? "?", s, "cam.batteryStop")]
        }
        let back = Int(before["cam.every"] ?? "10") ?? 10
        u.step("Repeat every back") { chooseEvery(u, back < 60 ? "\(back) s" : "\(back / 60) min") } expect: { s in
            [same("every", before["cam.every"] ?? "?", s, "cam.every")]
        }
        u.tap("Done")
        u.pause(1.0)
    }

    /// The Repeat sheet's "Every" picker: a pop-up button labelled with its value ("Every, 1 min" since build 7; build 7
    /// device run 2026-12-25: app.buttons["Every"] found only the section title), scrolled into view, then the choice.
    /// Since build 10 run 8 (2026-12-27) the choices are rows in the sheet's Every section (no pop-up menu, which
    /// stalled the iPad remote): the row is scrolled into view and touched.
    static func chooseEvery(_ u: UserSimulation, _ item: String) {
        let types = [XCUIElement.ElementType.button, .cell].map { Int($0.rawValue) }
        let row = u.app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ AND elementType IN %@", item, types)).firstMatch
        guard u.reveal(row, in: u.app.collectionViews.firstMatch, what: "Repeat sheet's Every row “\(item)”") else { return }
        row.tap()
        u.pause(0.6)
        print("UISIM \(u.role.rawValue) Repeat every: touched the row “\(item)” (selected: \(row.isSelected))")
    }

    static func timerAndShutter(_ u: UserSimulation) {
        repeatOff(u, "before the timer and Steady shutter")
        for (label, name) in [("2s", "2 s timer"), ("Steady", "Steady")] {
            var sawWaiting = false
            // Captures ended on this phone before and after the tap (hidden readout, local.capturesEnded; camera role).
            var endedBefore = -1, endedAfter = -1
            u.step("shutter with \(name)", settle: 0.5) {
                u.segment(label, in: "5s")
                u.pause(0.4)
                endedBefore = Int(u.state()["local.capturesEnded"] ?? "") ?? -1
                u.tap("Shutter")
                for _ in 0..<15 {
                    let s = u.state()
                    if s["shown.countdown"] != "none" || s["shown.steadyWait"] == "true" || s["shown.busy"] == "true" { sawWaiting = true; break }
                    u.pause(0.1)
                }
                for _ in 0..<100 where u.state()["shown.busy"] == "true" { u.pause(0.2) }
                for _ in 0..<15 {
                    endedAfter = Int(u.state()["local.capturesEnded"] ?? "") ?? -1
                    if endedBefore >= 0, endedAfter > endedBefore { break }
                    u.pause(0.2)
                }
            } expect: { s in
                // Steady shoots at once when the phone is still (about 180 ms on the iPhone 12, build 7 device run
                // 2026-12-25): its wait may be too short to see, so a shot taken counts. The timer must be seen. On
                // the remote the counts are the remote's own (no capture there): the wait must be seen.
                let counted = u.role == .camera && endedBefore >= 0
                let shot = counted && endedAfter == endedBefore + 1
                var checks = [Check(what: name == "Steady" && counted ? "Steady wait shown or the shot taken at once" : "countdown or Steady shown",
                                    expected: "true", actual: "waiting seen \(sawWaiting), shot \(shot)",
                                    ok: sawWaiting || (name == "Steady" && shot)),
                              same("camera finished", "false", s, "cam.busy")]
                if counted {
                    checks.append(Check(what: "one shot taken", expected: "\(endedBefore + 1) captures ended",
                                        actual: "\(endedAfter) captures ended", ok: shot))
                }
                return checks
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
            // The middle of the main window (app.coordinate is the strip's window, build 7 device run 2026-12-25).
            u.step("screen on by a tap") { u.screenPoint(0.5, 0.5).tap() } expect: { s in
                [same("screen off", "false", s, "cam.screenOff")]
            }
        }
        let enhanced = u.state()["cam.enhanced"] ?? "false"
        let chip = u.button("enhancedButton")
        if u.waitFor(chip, 3), !chip.isEnabled {
            // The app pauses the enhanced view while the camera phone is hot and disables the chip (build 7 device run
            // 2026-12-25 14:01: "thermal state: serious", "Enhanced view off, paused, phone hot"): the chip cannot be
            // tested then. Still a FAIL, with that reason, not a pass.
            // By design while the camera phone is serious or critical (lead decision 2026-12-25): a PASS only when the
            // camera phone says so; disabled at any other heat is a FAIL. On the camera phone that is its own heat
            // (local.thermal); on the remote it is the camera phone's own report of its hot pause (shown.enhancedPaused,
            // the link state the chip itself is drawn from, else cam.enhancedPaused from its readback): the remote's
            // local.thermal is the iPad's heat (iPad run 2026-12-31: "chip disabled … while thermal is nominal" on the
            // iPad, with the iPhone 12 logging "thermal serious -> enhanced views PAUSED").
            let s = u.state()
            let heat = s["local.thermal"] ?? "unknown"
            let cameraPaused = s["shown.enhancedPaused"] ?? s["cam.enhancedPaused"] ?? "unknown"
            let hot = u.role == .camera ? (heat == "serious" || heat == "critical") : cameraPaused == "true"
            let whose = u.role == .camera ? "camera phone thermal \(heat)"
                                          : "camera phone reports its hot pause \(cameraPaused) (this remote's thermal \(heat))"
            u.report("Live view chip", ok: hot, hot
                     ? "chip disabled by design (“\(chip.label)”), \(whose): toggle not available while hot"
                     : "chip disabled (“\(chip.label)”), \(whose): not the by-design hot pause")
        } else {
            u.step("Live view chip") { u.tap("enhancedButton") } expect: { s in [same("enhanced", enhanced == "true" ? "false" : "true", s, "cam.enhanced")] }
            u.step("Live view chip back") { u.tap("enhancedButton") } expect: { s in [same("enhanced", enhanced, s, "cam.enhanced")] }
        }
        let loupe = u.state()["screen.loupe"] ?? "false"
        u.step("loupe button") { u.tap("Loupe") } expect: { s in
            var c = [same("loupe", loupe == "true" ? "false" : "true", s, "screen.loupe")]
            if u.role == .remote { c.append(same("camera crops the loupe", loupe == "true" ? "false" : "true", s, "dev.loupe")) }
            return c
        }
        if loupe == "false" {
            // On the loupe view on screen (UserSimulation.loupeViewPoint): the enlarged picture's middle can sit on the
            // test-step strip (build 7 device run 2026-12-25 14:01, UC41).
            u.step("loupe dragged") { u.loupeViewPoint(0.5, 0.5).press(forDuration: 0.1, thenDragTo: u.loupeViewPoint(0.3, 0.4)) } expect: { s in
                var c = [Check(what: "area moved", expected: "not 0.500,0.500", actual: "\(s["screen.loupeX"] ?? "?"),\(s["screen.loupeY"] ?? "?")",
                               ok: s["screen.loupeX"] != "0.500" || s["screen.loupeY"] != "0.500")]
                if u.role == .remote { c.append(same("cropped x", s["screen.loupeX"] ?? "?", s, "dev.loupeX")) }
                return c
            }
            u.step("loupe double-tap centres") { u.loupeViewPoint(0.5, 0.5).doubleTap() } expect: { s in
                [same("x", "0.500", s, "screen.loupeX"), same("y", "0.500", s, "screen.loupeY")]
            }
            u.step("loupe off") { u.tap("Loupe") } expect: { s in [same("loupe", "false", s, "screen.loupe")] }
        } else {
            u.step("loupe back on") { u.tap("Loupe") } expect: { s in [same("loupe", "true", s, "screen.loupe")] }
        }
        setups(u)
    }

    /// A screenshot of the device kept in the result bundle (exported with xcresulttool), with a log line naming it.
    static func keepScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        XCTContext.runActivity(named: "screenshot: \(name)") { $0.add(shot) }
        print("UISIM screenshot kept: \(name)")
    }

    static func setups(_ u: UserSimulation) {
        // With saved settings the button opens the quick choice; the sheet is its "All settings…" (SetupsView.swift).
        // The mode before any load, put back at the end (modeBack).
        let startMode = scopeMode(u)
        if let why = u.app.openSettingsSheet() { return u.report("setups", ok: false, why) }
        u.pause(1.5)
        var config = u.state()["cam.config"] ?? "none"
        var rowLabel = config
        if config == "none" {
            // Nothing in use (a run whose earlier parts loaded none): take the list's last configuration, the one
            // furthest below the fold, so the scrolling below is always exercised (17:19 rerun: "setups SKIP" left the
            // Moon fix untested). Its name from the ⋯ identifier, its shown name from the ⋯ label. The sheet is then
            // closed and opened again, so it starts at the top. The run's settings restore puts the found state back.
            // Small slow drags (40 % of the list), noting every configuration ⋯ seen, until they have been passed: a lazy
            // list drops rows that are off screen, so at the very end (the location rows, 18:31 run: "0 config.more.*
            // buttons" after ten swipes) the configurations are no longer in the tree.
            let list = u.app.collectionViews.firstMatch
            var seen: [(name: String, shown: String)] = []
            let prefix = "More for configuration "
            for _ in 0..<30 {
                let mores = u.app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "config.more.")).allElementsBoundByIndex
                let now = mores.filter(\.exists).map { e in
                    (name: String(e.identifier.dropFirst("config.more.".count)),
                     shown: e.label.hasPrefix(prefix) ? String(e.label.dropFirst(prefix.count)) : String(e.identifier.dropFirst("config.more.".count)))
                }
                for c in now where !seen.contains(where: { $0.name == c.name }) { seen.append(c) }
                if !seen.isEmpty, now.isEmpty { break }   // scrolled past the configurations
                list.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.78))
                    .press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.38)),
                           withVelocity: .slow, thenHoldForDuration: 0.1)
                u.pause(0.3)
            }
            print("UISIM \(u.role.rawValue) setups: scrolling down the sheet, \(seen.count) configurations seen: "
                  + seen.map(\.name).joined(separator: ", "))
            if seen.isEmpty {
                // What the sheet's list does expose, so a missing identifier or a different label is visible in the log.
                print("UISIM \(u.role.rawValue) setups: list contents: \(list.debugDescription.prefix(4000))")
            }
            if let last = seen.last {
                config = last.name
                rowLabel = last.shown
                print("UISIM \(u.role.rawValue) setups: no configuration in use; using the list's last of \(seen.count), “\(config)” (row “\(rowLabel)”)")
                u.tap("Done")
                u.pause(1)
                if let why = u.app.openSettingsSheet() { return u.report("setups", ok: false, "reopening the sheet: \(why)") }
                u.pause(1.5)
            }
        }
        if config != "none" {
            // The sheet is a long list (start-up procedure, In use, Framings, then both modes' configurations: 17 on the
            // test phones), so the chosen configuration's row is usually below the fold, and a lazy list has no element
            // for it until it is scrolled to. Scroll it into view first (build 13 iPhone 12 full run 2026-12-31 16:35 and
            // regression run 08:43: "row “Moon” not found" / "row “Birds and wildlife” not found" and "⋯ … not found"
            // while the app's log showed "setups sheet opened" and the configuration in use; the row was off screen).
            let sheetList = u.app.collectionViews.firstMatch
            u.step("Setups: load “\(config)”", settle: 2) {
                let row = u.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", rowLabel)).firstMatch
                guard u.reveal(row, in: sheetList, what: "Settings sheet row “\(config)”", swipes: 10) else { return }
                print("UISIM \(u.role.rawValue) setups: row “\(config)” in view at \(row.frame) (list \(sheetList.frame))")
                row.tap()
            } expect: { s in [same("configuration", config, s, "cam.config")] }
            // The ⋯ actions are rows in the sheet, not a pop-up menu (a menu in a sheet over the live picture stalled the
            // remote: build 10 run 8, the Repeat sheet's "Every"). Open them and load from the Load row.
            u.step("Setups: ⋯ then Load for “\(config)”", settle: 2) {
                // Loading a configuration of the other mode (Portrait is No scope) closed the sheet about 3 s later (18:46
                // run: "setups sheet closed (camera phone)" with no touch on it, then "⋯ not reachable … no scroll view").
                // Open it again, logged, rather than look for the ⋯ on the camera screen.
                if !u.app.navigationBars["Settings"].exists {
                    print("UISIM \(u.role.rawValue) setups: the Settings sheet closed after loading “\(config)”; opening it again for ⋯ → Load")
                    if let why = u.app.openSettingsSheet() { return u.report("setups ⋯", ok: false, "reopening the sheet: \(why)") }
                    u.pause(1.5)
                }
                let more = u.app.buttons["config.more.\(config)"].firstMatch
                guard u.reveal(more, in: sheetList, what: "⋯ for “\(config)”", swipes: 10) else { return }
                print("UISIM \(u.role.rawValue) setups: ⋯ for “\(config)” in view at \(more.frame)")
                more.tap()
                u.pause(1.5)
                // What the screen shows after ⋯, kept in the result bundle: drawn rows vs rows only missing from the
                // accessibility tree (19:13 run: "configuration actions shown for Portrait", no Load row found).
                Sweeps.keepScreenshot("setups after ⋯ for \(config)")
                let load = u.app.buttons["config.action.load.\(config)"].firstMatch
                // The actions open under the row, so near the bottom of the screen the Load row can be below the fold.
                // Up to 8 s: the sheet is redrawn about 6 times a second while it is open (its own self-check, 18:46 run:
                // "SETTINGS_SHEET_REDRAWS … the app never idles"), which slows the test's snapshots; 3 s was not enough
                // at 19:00 although the app logged "configuration actions shown for Portrait".
                guard u.waitFor(load, 8) else {
                    // Every button in the sheet, compactly (a full tree dump was cut off before the row at 19:13).
                    let shown = sheetList.buttons.allElementsBoundByIndex.prefix(60).map { b in
                        "[\(b.identifier.isEmpty ? "-" : b.identifier) “\(b.label.prefix(30))” y\(Int(b.frame.minY))]"
                    }
                    print("UISIM \(u.role.rawValue) setups: no config.action.load.\(config) after ⋯; sheet buttons: \(shown.joined(separator: " "))")
                    Sweeps.keepScreenshot("setups Load row missing for \(config)")
                    return u.report("setups ⋯ Load", ok: false, "Load row not shown after ⋯")
                }
                guard u.reveal(load, in: sheetList, what: "Load row for “\(config)”") else { return }
                load.tap()
            } expect: { s in [same("configuration", config, s, "cam.config")] }
        } else {
            print("UISIM \(u.role.rawValue) setups SKIP – no configuration selected on the camera phone")
        }
        u.pause(1)
        if u.app.navigationBars["Settings"].exists { u.tap("Done") }
        else { print("UISIM \(u.role.rawValue) setups: the Settings sheet had already closed (after the load); no Done to tap") }
        u.pause(1)
        closeTransferReminder(u, after: "the load")
        modeBack(u, to: startMode)
    }

    /// "Photos are saved on: … – right for …?" (TransferReminder): shown after a configuration loads with a remote
    /// connected, kept by the camera phone until OK, and drawn over the panel's tab row. Closed with OK, as a person does
    /// (run 2027-01-02 12:22:05: the camera showed it after the remote's sideways Setups step loaded “Portrait”; the
    /// relaunched upright test's first tap, on the Zoom tab at 581,1114, landed on the card: "tab Zoom not selected 3 s
    /// after the tap (hittable true)", and every zoom step after it failed). LayoutMatrixUITests closes it the same way.
    static func closeTransferReminder(_ u: UserSimulation, after what: String) {
        let reminder = u.app.descendants(matching: .any)["transferReminder"].firstMatch
        guard reminder.waitForExistence(timeout: 2) else { return }
        let ok = reminder.buttons["OK"].exists ? reminder.buttons["OK"].firstMatch : u.app.buttons["OK"].firstMatch
        if ok.exists { ok.tap() }
        let gone = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: reminder)],
                                  timeout: 3) == .completed
        print("UISIM \(u.role.rawValue) transfer reminder after \(what): closed with OK (\(gone ? "gone" : "STILL SHOWN"))")
        if !gone { u.report("transfer reminder closed", ok: false, "“Photos are saved on” still over the panel 3 s after OK") }
    }

    /// The camera phone's Scope / No scope mode as this screen shows it (the camera's own readback when not shown).
    static func scopeMode(_ u: UserSimulation) -> String {
        let s = u.state()
        return s["shown.scopeMode"] ?? s["cam.scopeMode"] ?? "nothing"
    }

    /// Loading a configuration of the other mode (the list's last, “Portrait”, is No scope) switches the camera phone's mode,
    /// and the mode is saved: every later test then ran in No scope (iPad Air run 2027-01-01, the camera's Setups step; and
    /// the run of 2027-01-02 10:59, the remote's sideways Setups step left the upright ZoomShootScreen in No scope: "camera
    /// phone in Scope FAIL", zoom 2×/3× "not on screen"). Switched back with the Scope / No scope switch (two parts on a wide
    /// screen, one button on a phone), as a person would, and checked on both phones.
    static func modeBack(_ u: UserSimulation, to mode: String) {
        let now = scopeMode(u)
        guard mode != "nothing", now != mode else { return }
        print("UISIM \(u.role.rawValue) setups: the load switched the camera phone's mode \(mode) -> \(now); switching back")
        u.step("mode back to \(mode == "scope" ? "Scope" : "No scope") after the load", settle: 2.5) {
            let part = u.app.buttons["scopeMode.\(mode)"].firstMatch
            let one = u.app.buttons["scopeMode"].firstMatch
            if part.exists {
                // A part not selected after a touch is touched again near its far end (LayoutMatrix tapModePart: the
                // iPad's AssistiveTouch button lay over the Scope part's middle).
                part.tap()
                if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: part)],
                                  timeout: 3) != .completed {
                    print("UISIM \(u.role.rawValue) setups: “scopeMode.\(mode)” not selected 3 s after a touch; touching its far end")
                    part.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
                }
            } else if one.exists {
                one.tap()
            } else {
                u.report("mode back after the load", ok: false, "no Scope / No scope switch on screen (scopeMode.\(mode) or scopeMode)")
            }
        } expect: { s in
            [same("shown mode", mode, s, "shown.scopeMode"), same("camera mode", mode, s, "cam.scopeMode")]
        }
    }

    // MARK: Human mistakes

    static func mistakes(_ u: UserSimulation) {
        repeatOff(u, "start of human mistakes")
        u.showTab("Focus")
        // ∞, − and + are shown in Manual focus only, AF centre in Auto only (Focus mode switch, commits 470a70e and
        // 5bee8c0; build 7 device run 2026-12-25: the AF centre double tap aborted the test): the mode is chosen first.
        u.focusMode("Manual")
        u.step("∞ double-tapped by accident") { u.doubleTap("∞") } expect: { s in [near("lens", 1.0, s, "dev.lens", 0.005)] }
        u.focusMode("Auto")
        u.step("AF centre double-tapped", until: { $0["shown.focusHeld"] == "true" }) { u.doubleTap("AF centre") } expect: { s in
            [same("focus", "locked", s, "dev.focus")]
        }
        u.step("Auto held for 2 s") { u.press("Auto", for: 2) } expect: { s in [same("focus", "auto", s, "dev.focus")] }
        u.step("focus slider to the middle") { u.adjustSlider("Focus", to: 0.5) }
        u.focusMode("Manual")
        let before = UserSimulation.num(u.state(), "dev.lens") ?? 0.5
        u.step("+ held for 1.5 s (one nudge)") { u.press("+", for: 1.5) } expect: { s in
            [near("lens moved by", lensStep, s, "dev.lens", 0.0015).shifted(by: before)]
        }
        u.step("focus slider released below the slider") { u.dragSlider("Focus", to: 0.8, releaseOutside: true) } expect: { s in
            [Check(what: "lens held, not stuck", expected: "focus locked", actual: s["dev.focus"] ?? "nothing", ok: s["dev.focus"] == "locked")]
        }
        u.focusMode("Manual")
        u.step("then ∞: slider must follow") { u.tap("∞") } expect: { s in [near("lens", 1.0, s, "dev.lens", 0.005)] }
        u.step("quick taps on the focus slider track") {
            u.tapSliderTrack("Focus", at: 0.2); u.pause(0.2); u.tapSliderTrack("Focus", at: 0.6)
        }
        u.step("picture held for 2 s") { u.picturePoint(0.5, 0.5).press(forDuration: 2) }
        u.step("picture double-tapped") { u.picturePoint(0.4, 0.4).doubleTap() }
        u.step("Auto after the picture taps") { u.tap("Auto") } expect: { s in [same("focus", "auto", s, "dev.focus")] }
        u.showTab("Zoom")
        u.step("2× held for 3 s") { u.press("2×", for: 3) } expect: { s in [near("zoom", 2, s, "dev.zoom", 0.02)] }
        u.step("1× double-tapped") { u.doubleTap("1×") } expect: { s in [near("zoom", 1, s, "dev.zoom", 0.02)] }
        u.showTab("Shoot")
        u.segment("Off", in: "5s")
        // Single, so one photo finishes within the 3 s settle (2026-12-17: the camera was left in Lucky, whose one
        // press records 200 frames for about 8 s, and the step failed with the camera still busy).
        u.segment("Single", in: "Burst")
        u.step("shutter double-tapped (one photo)", settle: 3) { u.doubleTap("Shutter") } expect: { s in
            [same("camera finished", "false", s, "cam.busy")]
        }
        // Focus locked at ∞ must still be at ∞ after the app has been in the background: iOS moves the lens while the
        // camera is paused (iPhone 13 outdoors 2026-12-26: 1.000 → 0.592, 0.694 → 0.404) and the app must put it back.
        u.showTab("Focus")
        u.focusMode("Manual")
        u.step("∞ before going to the background") { u.tap("∞") } expect: { s in [near("lens", 1.0, s, "dev.lens", 0.005)] }
        u.step("app backgrounded and reopened", settle: u.role == .remote ? 8 : 4) {
            XCUIDevice.shared.press(.home)
            u.pause(3)
            u.app.activate()
        } expect: { s in
            [near("lens still at ∞ after the background", 1.0, s, "dev.lens", 0.005),
             same("focus still locked after the background", "locked", s, "dev.focus")]
        }
    }

    // MARK: Empty areas

    /// Touches outside every control and outside the visible picture: nothing may change.
    static func emptyAreas(_ u: UserSimulation) {
        u.showTab("Focus")
        let base = u.step("empty-area baseline") {}
        let pic = u.pictureFrame
        // The main window, not app.frame (the strip's window; build 7 device run 2026-12-25: "bottom edge at 22,93").
        let screen = u.screenFrame
        // A spot is empty only outside every control (grown by 10 pt) and the strip (build 7 device run 2026-12-25:
        // "above the picture" at 160,110 was the Settings quick-choice button, and the double tap there loaded the
        // "Action" configuration). Each area tries a few points; the first clear one is used.
        let blocked = u.controlFrames()
        func clear(_ p: CGPoint) -> Bool {
            screen.insetBy(dx: 4, dy: 4).contains(p) && !(pic.width > 0 && pic.contains(p)) && !blocked.contains { $0.contains(p) }
        }
        var areas: [(String, [CGPoint])] = []
        if pic.width > 0 {
            let ys = [pic.midY, pic.minY + pic.height * 0.25, pic.maxY - pic.height * 0.25]
            if pic.minX > 20 { areas.append(("left of the picture", ys.map { CGPoint(x: pic.minX / 2, y: $0) })) }
            if screen.maxX - pic.maxX > 20 { areas.append(("right of the picture", ys.map { CGPoint(x: (pic.maxX + screen.maxX) / 2, y: $0) })) }
            if pic.minY > 70 {
                areas.append(("above the picture", [pic.midX, pic.minX + pic.width * 0.25, pic.maxX - pic.width * 0.25].map { CGPoint(x: $0, y: pic.minY - 8) }))
            }
        }
        let tabs = u.app.segmentRow("panelTabs").exists ? u.app.segmentRow("panelTabs").frame : .zero
        if tabs.minY > pic.maxY + 12 {
            areas.append(("gap between picture and controls", [0.5, 0.2, 0.8].map { CGPoint(x: screen.minX + screen.width * $0, y: (pic.maxY + tabs.minY) / 2) }))
        }
        if tabs.width > 0, tabs.minX > 12 { areas.append(("left margin by the tabs", [CGPoint(x: tabs.minX / 2, y: tabs.midY)])) }
        areas.append(("bottom edge", [0.2, 0.5, 0.75].map { CGPoint(x: screen.minX + screen.width * $0, y: screen.maxY - 6) }))
        var spots: [(String, CGPoint)] = []
        for (name, candidates) in areas {
            if let p = candidates.first(where: clear) {
                spots.append((name, p))
                print("UISIM \(u.role.rawValue) empty spot \(name): \(Int(p.x)),\(Int(p.y)) pt (screen \(screen), picture \(pic), strip \(u.stripFrame))")
            } else {
                print("UISIM \(u.role.rawValue) empty spot \(name): none clear of the controls among \(candidates.map { "\(Int($0.x)),\(Int($0.y))" })")
            }
        }
        if spots.isEmpty { u.report("empty areas", ok: false, "no spot clear of every control on this screen (screen \(screen), picture \(pic))") }
        let keys = ["cam.lens", "dev.focus", "dev.exposure", "dev.zoom", "cam.wb", "cam.mode", "cam.raw", "cam.trigger", "cam.armed",
                    "cam.night", "cam.screenOff", "cam.enhanced", "screen.loupe", "cam.busy"]
        for (name, p) in spots {
            // Dragged 40 pt along the screen, toward its middle.
            let end = CGPoint(x: p.x + (p.x + 40 < screen.maxX - 4 ? 40 : -40), y: p.y)
            for (gesture, act) in [("tap", { u.point(p).tap() }), ("double-tap", { u.point(p).doubleTap() }),
                                   ("hold 1.5 s", { u.point(p).press(forDuration: 1.5) }),
                                   ("drag", { u.point(p).press(forDuration: 0.1, thenDragTo: u.point(end)) })] as [(String, () -> Void)] {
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
        // No random touch on the test-step strip (build 7 device run 2026-12-25: they landed there, as app.coordinate
        // is the strip's window): such a touch is skipped and logged.
        let strip = u.stripFrame.insetBy(dx: -6, dy: -6)
        var skipped = 0
        func touch(_ p: CGPoint, double: Bool) {
            if strip.contains(p) {
                skipped += 1
                print("UISIM \(u.role.rawValue) random touch at \(Int(p.x)),\(Int(p.y)) pt skipped: on the test-step strip \(strip)")
                return
            }
            if double { u.point(p).doubleTap() } else { u.point(p).tap() }
        }
        while Date() < end {
            n += 1
            // A random touch may have darkened the screen on purpose (the Power saver suggestion's button, iPad run
            // 2026-12-31): a person wakes it before the next gesture (UserSimulation.wakeScreenIfDark, logged).
            u.wakeScreenIfDark(before: "random gesture \(n)")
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
                    let p = CGPoint(x: r.minX + r.width * rng.unit(), y: r.minY + r.height * rng.unit())
                    touch(p, double: rng.next(in: 0...3) == 0)
                }
            default:
                // A touch anywhere on the screen (the main window), as a hand resting on the screen does.
                let s = u.screenFrame
                touch(CGPoint(x: s.minX + s.width * rng.unit(), y: s.minY + s.height * rng.unit()), double: false)
                // Only what is there is touched: a missing button would abort the whole session.
                let done = u.button("Done")
                if done.exists, done.isHittable { done.tap() }
                let cancel = u.app.alerts.buttons["Cancel"].firstMatch
                if cancel.exists { cancel.tap() }
            }
            u.humanPause(&rng)
            // A menu or sheet opened by a random touch is closed again like a person would.
            let done = u.button("Done")
            if done.exists, done.isHittable { done.tap() }
        }
        print("UISIM \(u.role.rawValue) random session: \(n) gestures, \(skipped) touches on the strip skipped")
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
    /// The runner's environment, with the test method's own orientation on top (OneSessionVariants.swift).
    var env: [String: String] { OneSessionVariant.environment(forTestName: name) }
    override func setUp() { continueAfterFailure = true }
    /// The simulation of a test that must not leave Repeat on (ZoomShootScreen): tearDown turns it off, also when the
    /// test stopped early, so the next test starts with the plain shutter.
    var repeatGuarded: UserSimulation?
    override func tearDown() {
        if let u = repeatGuarded { Sweeps.repeatOff(u, "tearDown of \(name)") }
        repeatGuarded = nil
        super.tearDown()
    }
}

/// Run on the camera phone (the remote can be connected or not).
final class CameraPhoneUserTests: UserTestCase {
    func testFocusExposureColour() throws {
        let u = UserSimulation(role: .camera); try u.launch()
        Sweeps.focusExposureColour(u); u.summary("camera focus, exposure and colour")
    }
    func testZoomShootScreen() throws {
        let u = UserSimulation(role: .camera); try u.launch(); repeatGuarded = u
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
        // These tests are written for Scope (∞, − and + on a lockable lens; zoom 1.5×/2×/3×/4×). In No scope the panel
        // has lens buttons instead and the virtual camera refuses a locked lens, so every focus and zoom step fails for
        // a reason that is not the remote's (iPad Air run 2027-01-01: the camera's Setups step loaded “Portrait”, a No
        // scope configuration, and the camera logged "focus set to lens 0.4 refused: this camera can't lock a lens
        // position" for each remote step). One FAIL naming the mode, from the baseline readback (shown.scopeMode: what
        // the remote got over the link; cam.scopeMode: the camera phone's own readback).
        // A reminder the camera phone still holds from an earlier load (it waits for OK) lies over the tab row.
        Sweeps.closeTransferReminder(u, after: "the launch")
        let s = u.state()
        let shownMode = s["shown.scopeMode"] ?? "nothing", cameraMode = s["cam.scopeMode"] ?? "nothing"
        print("UISIM remote camera phone mode at the start: shown \(shownMode), camera's readback \(cameraMode)")
        let inScope = shownMode == "scope" && cameraMode == "scope"
        u.report("camera phone in Scope", ok: inScope, "the remote shows \(shownMode), the camera phone reads back \(cameraMode)"
                 + (inScope ? "" : ": these tests need Scope (ui-tests.sh puts it back before the remote session; did an "
                    + "earlier test leave it in No scope?)"))
        return u
    }
    func testFocusExposureColour() throws {
        let u = try remote()
        Sweeps.focusExposureColour(u); u.summary("remote focus, exposure and colour")
    }
    func testZoomShootScreen() throws {
        let u = try remote(); repeatGuarded = u
        Sweeps.zoomShootScreen(u); u.summary("remote zoom, shoot and screen")
    }
    func testHumanMistakes() throws { let u = try remote(); Sweeps.mistakes(u); u.summary("remote human mistakes") }
    func testEmptyAreas() throws { let u = try remote(); Sweeps.emptyAreas(u); u.summary("remote empty areas") }
    func testRandomSession() throws {
        let u = try remote()
        Sweeps.randomSession(u, seed: UInt64(env["UISIM_SEED"] ?? "") ?? 20261211, minutes: Double(env["UISIM_MINUTES"] ?? "") ?? 5)
        u.summary("remote random session")
    }

    // One XCTest session per device (Tools/DeviceTests/ONE-SESSION.md): each orientation as its own test, so ui-tests.sh
    // lists them all in one test-without-building run and iOS turns automation on once.
    func testFocusExposureColour_sideways() throws { try testFocusExposureColour() }
    func testZoomShootScreen_sideways() throws { try testZoomShootScreen() }
    func testHumanMistakes_sideways() throws { try testHumanMistakes() }
    func testEmptyAreas_sideways() throws { try testEmptyAreas() }
    func testFocusExposureColour_upright() throws { try testFocusExposureColour() }
    func testZoomShootScreen_upright() throws { try testZoomShootScreen() }
    func testHumanMistakes_upright() throws { try testHumanMistakes() }
    func testEmptyAreas_upright() throws { try testEmptyAreas() }
    func testRandomSession_sideways() throws { try testRandomSession() }
}
