//
// File: DigiScope/ControlsTest.swift
// Description: Diagnostics-only all-controls test on real devices. Every control on the screen under
//              test (control panel tabs, loupe, night mode, screen off, Enhanced chip, picture tap,
//              Setups, Repeat sheet, timer and shutter) registers the very closure it holds in
//              ControlProbe while it is on screen, and each slider the value it shows. The test
//              switches tabs like a user, calls those closures (sliders through their own drag path)
//              and after every step checks:
//                (a) the camera applied it, from the camera's own readback (the capture device itself,
//                    plus the camera app's state at that moment);
//                (b) what the screen under test shows (its state and each visible slider) equals the
//                    camera's readback within tolerance, within 1 s;
//                (c) the step ID is in the log of the phone that executes it (the remote sends each
//                    step's begin and check to the camera phone, which logs them with the ID).
//              Launch with -diagCapture YES and
//                -diagRemoteControlsTest YES   on the remote (runs once a camera phone is connected)
//                -diagCameraControlsTest YES   on the camera phone (its own controls, no remote needed)
//              Writes "controls test <ID> PASS|FAIL|SKIP ..." lines and a summary; puts the screen's own
//              saved keys and the camera's non-device settings back at the end. Takes 2 photos (timer
//              and Steady shutter steps).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
// Created: 2026-12-11
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): Lucky mode and target, focus aid reading and reset
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): setups-load loads the test's
//               own configuration, never the user's; -diagShutterPreCapture runs the 8-press step with pre-capture on;
//               focus-aid-reading asks the camera to log its reading
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-06): autofocus steps read back
//               once the lens has held for 0.5 s (waitForStillLens)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): overlay walk chooses Manual focus before ∞ (shown in Manual only); the put-back no
//               longer saves the field power saver's dark screen as the user's screen-off choice
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): the layout walk compares the photo's frame with the More… card open too (an overlay)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a3417d015d3a76998, regression 2): margin taps check the lens only with the focus locked
//               (continuous autofocus moves it by itself); readback wait 10 s with slow readbacks logged and timed on the
//               camera phone; fast-adjustment-same-instant waits for Off to show before its presses
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate3): shutter-timer-steady also passes when Steady is met at once and the photo is taken (R80)
//

import SwiftUI

// MARK: - Probe

extension EnvironmentValues {
    /// True inside the control panel's invisible sizing copies: their sliders don't register.
    @Entry var controlProbeOff: Bool = false
}

/// Where on-screen controls register what they do, while a controls test runs (diagnostics only).
enum ControlProbe {
    static let active = CaptureDiagnostics.isEnabled
        && (UserDefaults.standard.bool(forKey: "diagRemoteControlsTest") || UserDefaults.standard.bool(forKey: "diagCameraControlsTest"))

    struct Entry {
        var scope: String
        var enabled: Bool
        var action: (() -> Void)?
        var get: (() -> Any)?
        var set: ((Any) -> Void)?
        var handler: ((Any) -> Void)?
    }

    struct SliderEntry {
        var shown: Double
        var drag: (Double) -> Void
        var end: () -> Void
    }

    /// Scope of the control panel's invisible sizing copies (one panel height for every tab):
    /// they register nothing, so the tests only ever reach the controls on screen.
    static let sizingScope = "sizing"

    /// Where this screen shows the photo (screen points), as last logged by LayoutLog.changed.
    static var photoFrame: CGRect = .zero

    private(set) static var entries: [String: Entry] = [:]
    private(set) static var sliders: [String: SliderEntry] = [:]

    /// With diagnostics on, every use of a control is logged by name (operator 2026-12-11: touches
    /// "outside the actual controls … can make odd things happen" – the log says what acted).
    private static let logUse = CaptureDiagnostics.isEnabled

    /// A button's action: registers it, and logs each press when diagnostics are on.
    static func action(_ name: String, scope: String = "screen", enabled: Bool = true,
                       _ body: @escaping () -> Void) -> () -> Void {
        let used: () -> Void = logUse ? {
            CaptureDiagnostics.mark("touch: button “\(name)” pressed")
            body()
        } : body
        if active && scope != sizingScope { entries[name] = Entry(scope: scope, enabled: enabled, action: used) }
        return used
    }

    /// A picker's or toggle's binding: registers it, and logs each change when diagnostics are on.
    static func binding<T>(_ name: String, scope: String = "screen", enabled: Bool = true,
                           _ binding: Binding<T>) -> Binding<T> {
        let used = logUse ? Binding<T>(get: { binding.wrappedValue }, set: { v in
            CaptureDiagnostics.mark("touch: “\(name)” set to \(v)")
            binding.wrappedValue = v
        }) : binding
        if active && scope != sizingScope {
            entries[name] = Entry(scope: scope, enabled: enabled, get: { used.wrappedValue },
                                  set: { if let v = $0 as? T { used.wrappedValue = v } })
        }
        return used
    }

    /// A gesture with an argument (picture tap, loupe drag).
    static func handler<T>(_ name: String, _ body: @escaping (T) -> Void) {
        guard active else { return }
        entries[name] = Entry(scope: "screen", enabled: true, handler: { if let v = $0 as? T { body(v) } })
    }

    /// A slider: the value it shows, and its own drag path (value under the finger, drag end).
    static func slider(_ title: String, shown: Double, drag: @escaping (Double) -> Void, end: @escaping () -> Void) {
        guard active else { return }
        sliders[title] = SliderEntry(shown: shown, drag: drag, end: end)
    }

    /// Forget the control panel's registrations before switching tab (they come back when drawn).
    /// A slider leaving the screen (the More… card closed): its entry goes, so a test never reads a
    /// slider that is no longer shown (R32 read the closed card's values, 2026-12-12 00:2x).
    static func forgetSlider(_ title: String) {
        sliders[title] = nil
    }

    static func forgetPanel() {
        entries = entries.filter { $0.value.scope != "panel" }
        sliders = [:]
    }
}

// MARK: - Camera readback

/// What the camera itself is set to at a test step's check: the capture device, the stream loupe as
/// cropped, and the camera app's whole state (JSON) at the same moment.
struct ControlsReadback: Codable, Equatable {
    var step: String
    var zoom: Double
    var lens: Float
    var focus: String
    var exposure: String
    var duration: Double
    var iso: Float
    var bias: Float
    var whiteBalance: String
    var temperature: Float
    var tint: Float
    var streamLoupeOn: Bool
    var streamLoupeX: Double
    var streamLoupeY: Double
    var app: Data

    var appState: RemoteState? { try? JSONDecoder().decode(RemoteState.self, from: app) }
}

extension CameraModel {
    /// A controls-test step from the remote or this phone's own test: log its ID; on a check, read
    /// the camera back into the state (the remote reads it from there).
    func controlsTestStep(_ id: String, check: Bool, source: String) {
        guard check else {
            CaptureDiagnostics.mark("controls test step \(id) begin (asked by \(source))")
            return
        }
        // Timed (always on): a readback that took seconds (regression 2, R11: 3.2 s, iPhone 12 hot after RAW photos) says
        // which queue held it, the camera's (session queue) or the live frames' (frame queue).
        let asked = CACurrentMediaTime()
        deviceReadback { text, d in
            let cameraRead = CACurrentMediaTime()
            self.streamLoupeReadback { on, area in
                var app = self.snapshot
                app.controlsReadback = nil
                let data = (try? JSONEncoder().encode(app)) ?? Data()
                let done = CACurrentMediaTime()
                let timing = ControlsTest.readbackTiming(cameraMs: (cameraRead - asked) * 1000, frameMs: (done - cameraRead) * 1000)
                CaptureDiagnostics.mark("controls test step \(id) readback (asked by \(source)): \(text); app: \(ControlsTest.appSummary(app)); stream loupe \(on ? "on" : "off") at \(area.logText); \(timing)")
                self.controlsReadback = ControlsReadback(
                    step: id, zoom: d?.zoom ?? 0, lens: d?.lens ?? -1, focus: d.map { $0.focusLocked ? "locked" : "auto" } ?? "no camera",
                    exposure: d?.exposure ?? "no camera", duration: d?.duration ?? 0, iso: d?.iso ?? 0, bias: d?.bias ?? 0,
                    whiteBalance: d?.whiteBalance ?? "no camera", temperature: d?.temperature ?? 0, tint: d?.tint ?? 0,
                    streamLoupeOn: on, streamLoupeX: area.x, streamLoupeY: area.y, app: data)
            }
        }
    }
}

// MARK: - Test

@MainActor
final class ControlsTest {
    /// What the screen under test gives the test.
    struct Driver {
        var phone: String
        /// Step ID prefix: R (remote) or C (camera phone).
        var prefix: String
        /// The state the screen shows (remote: what it received; camera phone: its own).
        var shown: () -> RemoteState?
        /// Sends a step's begin (false) or check (true) to the phone that executes the controls.
        var mark: (String, Bool) -> Void
        /// The camera's latest readback as this screen has it.
        var readback: () -> ControlsReadback?
        /// Direct commands, used only to put things back at the end.
        var send: (RemoteCommand) -> Void
        /// The loupe as this screen holds it.
        var loupeOn: () -> Bool
        var loupeArea: () -> LoupeArea
        /// The remote's loupe is cropped by the camera (stream); the camera phone's is local.
        var streamedLoupe: Bool
        /// This screen's saved keys, put back exactly as found (absent ones removed).
        var savedKeys: [String]
    }

    struct Check {
        var what: String
        var expected: String
        var actual: String
        var ok: Bool
    }

    struct Ctx {
        var rb: ControlsReadback
        var cam: RemoteState?
        var shown: RemoteState?
        var prev: ControlsReadback?
        var slider: (String) -> Double?
    }

    static var remoteRequested: Bool { ControlProbe.active && UserDefaults.standard.bool(forKey: "diagRemoteControlsTest") }
    static var cameraRequested: Bool { ControlProbe.active && UserDefaults.standard.bool(forKey: "diagCameraControlsTest") }
    /// -diagShutterTest YES (with either controls-test flag): only the fast-shutter sweep.
    static var shutterOnly: Bool { UserDefaults.standard.bool(forKey: "diagShutterTest") }
    /// -diagShutterGiveUp YES (with -diagShutterTest; the camera phone launched with -diagGiveUpCapture 3):
    /// only the 8-press Single step, expecting one photo given up and the rest saved.
    static var giveUpRun: Bool { shutterOnly && UserDefaults.standard.bool(forKey: "diagShutterGiveUp") }
    /// -diagShutterPreCapture YES (with -diagShutterTest; the camera phone launched with -preCaptureSeconds 1):
    /// only the 8-press Single step, expecting every press taken and no live frame saved twice (build 5).
    static var preCaptureRun: Bool { shutterOnly && UserDefaults.standard.bool(forKey: "diagShutterPreCapture") }
    /// -diagLayoutOnly YES (with a controls-test flag): only the overlay walk (Tools/DeviceTests/overlays.sh).
    static var layoutOnly: Bool { UserDefaults.standard.bool(forKey: "diagLayoutOnly") }
    /// -diagScopeFocusOnly YES with either controls-test flag.
    static var scopeFocusOnly: Bool { UserDefaults.standard.bool(forKey: "diagScopeFocusOnly") }
    /// -diagTapSettingsOnly YES with either controls-test flag.
    static var tapSettingsOnly: Bool { UserDefaults.standard.bool(forKey: "diagTapSettingsOnly") }
    private static var started = false

    static func startIfRequested(_ driver: Driver, requested: Bool) {
        guard requested, !started else { return }
        started = true
        let test = ControlsTest(driver)
        Task { @MainActor in await test.run() }
    }

    private let d: Driver
    private var number = 0
    private var prev: ControlsReadback?
    private var passed = 0
    private var failed: [String] = []
    private var skipped: [String] = []

    private init(_ driver: Driver) { d = driver }

    private func log(_ text: String) { CaptureDiagnostics.mark("controls test (\(d.phone)): \(text)") }

    private func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    // MARK: Controls, as a finger would use them

    private func entry(_ name: String) async -> ControlProbe.Entry? {
        for _ in 0..<20 {
            if let e = ControlProbe.entries[name] { return e }
            await sleep(0.1)
        }
        return nil
    }

    /// Taps a button; returns an error text if it isn't on screen or is disabled.
    private func tap(_ name: String) async -> String? {
        guard let e = await entry(name), let action = e.action else { return "control “\(name)” not on screen" }
        guard e.enabled else { return "control “\(name)” is disabled on screen" }
        log("tap “\(name)”")
        action()
        return nil
    }

    private func choose<T>(_ name: String, _ value: T) async -> String? {
        guard let e = await entry(name), let set = e.set else { return "control “\(name)” not on screen" }
        guard e.enabled else { return "control “\(name)” is disabled on screen" }
        log("set “\(name)” to \(value)")
        set(value)
        return nil
    }

    private func value(_ name: String) -> Any? { ControlProbe.entries[name]?.get?() }

    private func loadConfigurationThroughSettings(_ name: String) async -> String? {
        if let error = await gesture("Scroll to configuration", name) { return error }
        return await tap("Load \(name)")
    }

    private func gesture<T>(_ name: String, _ arg: T) async -> String? {
        guard let e = await entry(name), let h = e.handler else { return "gesture “\(name)” not on screen" }
        log("gesture “\(name)” \(arg)")
        h(arg)
        return nil
    }

    /// Drags a slider through the values (as a finger would, 15 a second), then lets go.
    private func drag(_ title: String, to values: [Double]) async -> String? {
        var s: ControlProbe.SliderEntry?
        for _ in 0..<20 {
            s = ControlProbe.sliders[title]
            if s != nil { break }
            await sleep(0.1)
        }
        guard let s else { return "slider “\(title)” not on screen" }
        log("drag slider “\(title)” through \(values.map { String(format: "%.3f", $0) }.joined(separator: ", "))")
        for v in values {
            s.drag(v)
            await sleep(1.0 / 15)
        }
        s.end()
        return nil
    }

    private func showTab(_ tab: ControlPanel.Tab) async -> String? {
        if let current = value("Panel") as? ControlPanel.Tab, current == tab {
            log("no change: tab \(tab.rawValue) already shown")
            return nil
        }
        ControlProbe.forgetPanel()
        let err = await choose("Panel", tab)
        await sleep(0.4)
        return err
    }

    /// The Colour or Shoot tab's More… card, opened and closed with its buttons.
    private func openMore() async {
        _ = await tap("More")
        await sleep(1.2)
    }

    private func closeMore() async {
        _ = await tap("More done")
        await sleep(1.0)
    }

    /// The Tap setting, in the Focus tab's More… since 2026-12-19 (the tab was cut to three rows): opened, chosen, closed,
    /// so the tab's own controls (the Focus slider, AF centre) are on screen again for the next step.
    private func chooseTap(_ choice: TapAction) async -> String? {
        await openMore()
        let err = await choose("Tap", choice)
        await closeMore()
        return err
    }

    /// Waits for the Colour tab's view switch to be registered (just after a tab change it may not be yet),
    /// then switches without clearing the registrations: clearing needed a later redraw to bring them
    /// back, and an idle camera phone may not redraw for seconds (C22–C31, C80 "not on screen",
    /// device pass 2026-12-12 00:2x; the remote redraws with every picture). The two views' controls
    /// have different names, so nothing stale can be mistaken for a control on screen.
    private func showColourView(_ view: ControlPanel.ColourView) async -> String? {
        guard let e = await entry("Colour view") else { return "control “Colour view” not on screen" }
        if let current = e.get?() as? ControlPanel.ColourView, current == view {
            log("no change: Colour view \(view.rawValue) already shown")
            return nil
        }
        let err = await choose("Colour view", view)
        await sleep(0.4)
        return err
    }

    // MARK: Checks

    private static func near(_ what: String, _ expected: Double, _ actual: Double, _ tol: Double, _ fmt: String = "%.3f") -> Check {
        Check(what: what, expected: String(format: fmt, expected) + String(format: " ±" + fmt, tol),
              actual: String(format: fmt, actual), ok: abs(expected - actual) <= tol)
    }

    private static func rel(_ what: String, _ expected: Double, _ actual: Double, _ fraction: Double) -> Check {
        Check(what: what, expected: String(format: "%.5g ±%.0f%%", expected, fraction * 100),
              actual: String(format: "%.5g", actual), ok: abs(expected - actual) <= abs(expected) * fraction + 1e-9)
    }

    private static func same<T: Equatable>(_ what: String, _ expected: T, _ actual: T?) -> Check {
        Check(what: what, expected: "\(expected)", actual: actual.map { "\($0)" } ?? "nothing", ok: actual == expected)
    }

    /// (b), every step: what the screen shows agrees with the camera's readback. Values that drift
    /// by themselves (auto focus, auto exposure, auto white balance) only when they are held.
    private func agreement(_ c: Ctx) -> [Check] {
        guard let cam = c.cam else { return [Check(what: "camera app state in readback", expected: "present", actual: "missing", ok: false)] }
        guard let s = c.shown else { return [Check(what: "state on screen", expected: "present", actual: "missing", ok: false)] }
        var out: [Check] = [
            Self.same("shown focus held", cam.isFocusLocked, s.isFocusLocked),
            Self.same("shown manual exposure", cam.isManualExposure, s.isManualExposure),
            Self.same("shown AE lock", cam.isExposureLocked, s.isExposureLocked),
            Self.same("shown white balance", cam.whiteBalance, s.whiteBalance),
            Self.near("shown zoom", cam.zoom, s.zoom, 0.02, "%.2f"),
            Self.near("shown EV", Double(cam.exposureBias), Double(s.exposureBias), 0.05, "%.2f"),
            Self.same("shown mode", cam.captureMode, s.captureMode),
            Self.same("shown RAW", cam.rawEnabled, s.rawEnabled),
            Self.same("shown stabilize", cam.stabilizeVideo, s.stabilizeVideo),
            Self.same("shown trigger", cam.motionTrigger, s.motionTrigger),
            Self.same("shown armed", cam.isArmed, s.isArmed),
            Self.same("shown picture", cam.picture, s.picture),
            Self.same("shown repeat", cam.repeatSettings, s.repeatSettings),
            Self.same("shown night mode", cam.nightMode, s.nightMode),
            Self.same("shown screen off", cam.screenDark, s.screenDark),
            Self.same("shown Enhanced", cam.viewEnhanced, s.viewEnhanced),
            Self.near("camera app zoom vs device", c.rb.zoom, cam.zoom, 0.02, "%.2f"),
            Self.near("camera app EV vs device", Double(c.rb.bias), Double(cam.exposureBias), 0.05, "%.2f"),
        ]
        // The shown focus is the real lens position (it stops only at positions 1/255 apart):
        // after ±, ∞, a slider release or a load, both screens show exactly where the lens is.
        // Was ±0.006 (more than one position), which let "asked, not reached" pass (2026-12-11 21:24).
        if cam.isFocusLocked {
            out.append(Self.near("shown lens = real lens", Double(c.rb.lens), Double(s.lensPosition), 0.0005, "%.4f"))
            out.append(Self.near("camera app lens = real lens", Double(c.rb.lens), Double(cam.lensPosition), 0.0005, "%.4f"))
            if let shown = c.slider("Focus") { out.append(Self.near("Focus slider shows real lens", Double(c.rb.lens), shown, 0.0005, "%.4f")) }
        }
        if cam.isManualExposure || cam.isExposureLocked {
            out.append(Self.rel("shown shutter", c.rb.duration, s.exposureDuration, 0.03))
            out.append(Self.rel("shown ISO", Double(c.rb.iso), Double(s.iso), 0.03))
        }
        if cam.isManualExposure, let shown = c.slider("ISO") {
            out.append(Self.rel("ISO slider shows", Double(c.rb.iso), shown, 0.03))
        }
        if !cam.isManualExposure, let shown = c.slider("EV") {
            out.append(Self.near("EV slider shows", Double(c.rb.bias), shown, 0.05, "%.2f"))
        }
        if let shown = c.slider("Zoom") { out.append(Self.near("Zoom slider shows", c.rb.zoom, shown, 0.02, "%.2f")) }
        if cam.whiteBalance == .manual {
            out.append(Self.rel("shown temperature", Double(c.rb.temperature), Double(s.temperature), 0.02))
            out.append(Self.near("shown tint", Double(c.rb.tint), Double(s.tint), 2, "%.1f"))
            if let shown = c.slider("Temp") { out.append(Self.rel("Temp slider shows", Double(c.rb.temperature), shown, 0.02)) }
            if let shown = c.slider("Tint") { out.append(Self.near("Tint slider shows", Double(c.rb.tint), shown, 2, "%.1f")) }
        }
        let p = cam.picture
        for (title, v) in [("Detail", p.detail), ("Contrast", p.contrast), ("Shadows", p.shadows), ("Highlights", p.highlights)] {
            if let shown = c.slider(title) { out.append(Self.near("\(title) slider shows", Double(v), shown, 0.5, "%.1f")) }
        }
        if d.streamedLoupe {
            out.append(Self.same("camera crops the loupe", d.loupeOn(), c.rb.streamLoupeOn))
            if d.loupeOn() {
                out.append(Self.near("loupe x as cropped", d.loupeArea().x, c.rb.streamLoupeX, 0.002))
                out.append(Self.near("loupe y as cropped", d.loupeArea().y, c.rb.streamLoupeY, 0.002))
            }
        }
        return out
    }

    // MARK: Steps

    /// Waits (at most 4 s) until the shown lens position has not changed for 0.5 s; logs how long it took.
    private func waitForStillLens(_ id: String) async {
        let start = Date()
        var last = d.shown()?.lensPosition
        var stillSince = Date()
        var moves = 0
        while Date().timeIntervalSince(start) < 4 {
            await sleep(0.1)
            let now = d.shown()?.lensPosition
            if let now, let was = last, abs(now - was) > 0.0005 {
                moves += 1
                stillSince = Date()
            }
            last = now
            if Date().timeIntervalSince(stillSince) >= 0.5 {
                log(String(format: "step %@ lens still for 0.5 s after %.1f s (%d moves seen)", id, Date().timeIntervalSince(start), moves))
                return
            }
        }
        log(String(format: "step %@ lens still moving after 4.0 s (%d moves seen): reading back anyway", id, moves))
    }

    /// How long a step waits for the camera's readback, and over how long the wait is logged as slow.
    static let readbackWait: Double = 10
    static let slowReadback: Double = 2

    /// One step: begin mark on both phones, the action, settle, the camera's readback, then the
    /// checks (expectations + agreement), retried for up to 1 s for the screen to catch up.
    private func step(_ name: String, settle: Double = 1.0,
                      until: ((RemoteState) -> Bool)? = nil, maxWait: Double = 8,
                      _ action: () async -> String?,
                      expect: @escaping (Ctx) -> [Check] = { _ in [] }) async {
        number += 1
        let id = String(format: "%@%02d-%@", d.prefix, number, name)
        log("step \(id) begin")
        d.mark(id, false)
        await sleep(0.2)
        if let err = await action() {
            if err.hasPrefix("SKIP") {
                skipped.append(id)
                log("step \(id) \(err)")
            } else {
                failed.append(id)
                log("step \(id) FAIL – \(err)")
            }
            return
        }
        // The camera applies lens, exposure and white-balance changes at a frame boundary: with
        // long exposures (1 s indoors at night) that is up to two frames later. Device test
        // 2026-12-11 18:43: at 1/1 s the lens reached each asked position 1–2 s after the command.
        let frame = d.shown()?.exposureDuration ?? 0
        await sleep(max(settle, 2 * frame + 0.3))
        if let until {
            let start = Date()
            while Date().timeIntervalSince(start) < maxWait {
                if let s = d.shown(), until(s) { break }
                await sleep(0.1)
            }
            log(String(format: "step %@ waited %.1f s for the camera", id, Date().timeIntervalSince(start)))
            // After an autofocus the camera can report "locked" while the lens is still moving: in near darkness
            // a single-shot scan ran 1.4 s after the lock (iPhone 12, final Build 5 device run 2026-12-15, C29:
            // readback at 0.749 mid-scan, settled 0.757). Read back once the lens has held for 0.5 s.
            if d.shown()?.isFocusLocked == true { await waitForStillLens(id) }
        }
        d.mark(id, true)
        // Up to readbackWait s. Was 4 s: in regression 2 (2026-12-31, iPhone 12 "thermal serious" right after four
        // Single + RAW photos, CPU 114 %) the camera answered R11 in 5.7 s (its main thread 0.8 s late taking the request,
        // 3.2 s reading the camera back, 1.7 s on the link), so the step FAILED with "no readback within 4 s" although the
        // camera had applied the change. A readback slower than 2 s is logged with its time (always on).
        var rb: ControlsReadback?
        let asked = Date()
        while Date().timeIntervalSince(asked) < Self.readbackWait {
            if let r = d.readback(), r.step == id { rb = r; break }
            await sleep(0.1)
        }
        let waited = Date().timeIntervalSince(asked)
        guard let rb else {
            failed.append(id)
            log(String(format: "step %@ FAIL – no readback from the camera within %.0f s (last readback: %@)",
                       id, Self.readbackWait, d.readback()?.step ?? "none"))
            return
        }
        if waited > Self.slowReadback {
            log(String(format: "step %@ slow readback: the camera answered after %.1f s (over %.0f s; see its readback line's timing)",
                       id, waited, Self.slowReadback))
        }
        let cam = rb.appState
        let shownAt = Date()
        var checks: [Check] = []
        repeat {
            let ctx = Ctx(rb: rb, cam: cam, shown: d.shown(), prev: prev,
                          slider: { ControlProbe.sliders[$0]?.shown })
            checks = expect(ctx) + agreement(ctx)
            if checks.allSatisfy(\.ok) { break }
            await sleep(0.1)
        } while Date().timeIntervalSince(shownAt) < 1.0
        prev = rb
        let bad = checks.filter { !$0.ok }
        if bad.isEmpty {
            passed += 1
            log("step \(id) PASS (\(checks.count) checks; camera: lens \(String(format: "%.3f", rb.lens)) \(rb.focus), exposure \(rb.exposure), zoom \(String(format: "%.2f", rb.zoom)))")
        } else {
            failed.append(id)
            log("step \(id) FAIL – " + bad.map { "\($0.what): expected \($0.expected), got \($0.actual)" }.joined(separator: "; "))
        }
    }

    // MARK: The sweep

    func run() async {
        log("start; step IDs \(d.prefix)NN-name, executed on the camera phone")
        let found = LoupeScriptTest.snapshotKeys(d.savedKeys)
        guard let initial = d.shown() else {
            log("FAIL – no state to start from")
            return
        }
        let initialTimer = value("Timer") as? Int

        if Self.scopeFocusOnly {
            await scopeFocusSteps()
        } else if Self.layoutOnly {
            await overlaySteps()
        } else if Self.tapSettingsOnly {
            await tapSettingSteps(initial)
        } else if Self.shutterOnly {
            await fastShutterSteps(initial)
            if !Self.giveUpRun { await tapSettingSteps(initial) }
        } else {
            await focusSteps()
            await scopeFocusSteps()
            await exposureSteps()
            await colourSteps()
            await zoomSteps()
            await shootSteps(initial)
            await screenSteps(initial)
            await layoutSteps()
        }

        // Put back what the test changed that is not a device setting (those are restored by the
        // settings test's restore): picture, Repeat, mode, RAW, stabilize, trigger, night mode,
        // screen, Enhanced, zoom, timer, the loupe.
        log("putting back: \(Self.appSummary(initial))")
        if let t = initialTimer { _ = await choose("Timer", t) }
        if !Self.scopeFocusOnly {
            d.send(.setArmed(false))
            d.send(.setPicture(initial.picture))
            d.send(.setRepeat(initial.repeatSettings))
            d.send(.setCaptureMode(initial.captureMode))
            if initial.captureMode == .single { d.send(.setRaw(initial.rawEnabled)) }
            if initial.captureMode == .video { d.send(.setStabilizeVideo(initial.stabilizeVideo)) }
            d.send(.setMotionTrigger(initial.motionTrigger))
            d.send(.setNightMode(initial.nightMode))
            // The shown screen-off is the saved choice OR the field power saver's (with a remote): put back only a
            // choice. Build 7 device run 2026-12-25: the simulated 15% battery turned the saver on, and sending its
            // dark screen back saved "screen off" as the user's choice (camera dark for the UI tests that followed).
            if initial.fieldPowerSaver == true {
                log("screen off not put back: it was the field power saver's, not a saved choice")
            } else {
                d.send(.setScreenDark(initial.screenDark))
            }
            d.send(.setPreviewEnhanced(initial.viewEnhanced))
            d.send(.setZoom(initial.zoom))
        }
        log("saved keys: \(LoupeScriptTest.restoreKeys(found))")
        await sleep(1.5)
        if let now = d.shown() { log("after putting back: \(Self.appSummary(now))") }
        let total = passed + failed.count
        log("summary: \(total) steps, \(passed) PASS, \(failed.count) FAIL, \(skipped.count) SKIP" +
            (failed.isEmpty ? "" : "; failed: " + failed.joined(separator: ", ")) +
            (skipped.isEmpty ? "" : "; skipped: " + skipped.joined(separator: ", ")))
        log(failed.isEmpty ? "RESULT PASS" : "RESULT FAIL")
        d.mark("\(d.prefix)-end", false)
    }

    private func scopeFocusSteps() async {
        _ = await showTab(.focus)
        let owner: ScopeFocusOwner = d.streamedLoupe ? .remote : .camera
        let wasLoupeOn = d.loupeOn()
        await step("scope-focus-auto-before") { await self.choose("Focus mode", false) } expect: { c in
            [Self.same("autofocus", "auto", c.rb.focus)]
        }
        await step("scope-focus-start", until: { $0.scopeFocus?.reading != nil }) {
            await self.tap("Scope focus")
        } expect: { c in
            [Self.same("owner shown", owner, c.shown?.scopeFocus?.owner),
             Self.same("lens locked", "locked", c.rb.focus),
             Self.same("scope reading", true, c.cam?.scopeFocus?.reading != nil),
             Self.same("loupe forced on", true, self.d.loupeOn()),
             Self.same("sound defaults off", false, self.value("Scope focus Sound") as? Bool),
             Self.same("haptic defaults off", false, self.value("Scope focus Haptic") as? Bool)]
        }
        await step("scope-focus-done", until: { $0.scopeFocus == nil }) {
            await self.tap("Scope focus Done")
        } expect: { c in
            [Self.same("autofocus restored", "auto", c.rb.focus),
             Self.same("helper cleared", true, c.shown?.scopeFocus == nil),
             Self.same("loupe restored", wasLoupeOn, self.d.loupeOn())]
        }
        await step("scope-focus-manual-before") {
            // The slider is shown in Manual (the Focus mode switch, 2026-12-18), as a user would choose first.
            if let err = await self.choose("Focus mode", true) { return err }
            await self.sleep(0.5)
            return await self.drag("Focus", to: [0.4, 0.5])
        } expect: { c in
            [Self.same("manual focus", "locked", c.rb.focus),
             Self.near("lens", 0.5, Double(c.rb.lens), 0.01)]
        }
        await step("scope-focus-start-manual", until: { $0.scopeFocus?.reading != nil }) {
            await self.tap("Scope focus")
        } expect: { c in
            [Self.same("owner shown", owner, c.shown?.scopeFocus?.owner),
             Self.same("lens locked", "locked", c.rb.focus),
             Self.near("lens held", Double(c.prev?.lens ?? -1), Double(c.rb.lens), 0.0005)]
        }
        await step("scope-focus-done-manual", until: { $0.scopeFocus == nil }) {
            await self.tap("Scope focus Done")
        } expect: { c in
            [Self.same("manual focus restored", "locked", c.rb.focus),
             Self.near("lens restored", Double(c.prev?.lens ?? -1), Double(c.rb.lens), 0.0005),
             Self.same("loupe restored", wasLoupeOn, self.d.loupeOn())]
        }
        d.send(.setScopeFocus(false))
        if !Self.scopeFocusOnly { _ = await choose("Focus mode", false) }
    }

    private func focusSteps() async {
        _ = await showTab(.focus)
        // The focus slider and − / + / ∞ are shown in Manual (the Focus mode switch, 2026-12-18).
        await step("focus-manual") { await self.choose("Focus mode", true) } expect: { c in
            [Self.same("focus", "locked", c.rb.focus), Self.same("camera app focus held", true, c.cam?.isFocusLocked)]
        }
        await step("focus-slider") { await self.drag("Focus", to: [0.30, 0.34, 0.38, 0.40]) } expect: { c in
            [Self.near("lens", 0.40, Double(c.rb.lens), 0.01), Self.same("focus", "locked", c.rb.focus)]
        }
        await step("focus-infinity") { await self.tap("Focus ∞") } expect: { c in
            [Self.near("lens", 1.0, Double(c.rb.lens), 0.01), Self.same("focus", "locked", c.rb.focus)]
        }
        // At ∞ one "−" must move the lens one position (1/255). Operator: "± don't do stuff"; a
        // 0.002 step used to round back to where the lens was.
        let one = Double(1 / ControlPanel.lensPositions)
        await step("focus-minus-at-infinity") { await self.tap("Focus −") } expect: { c in
            [Self.near("lens moved by", -one, Double(c.rb.lens - (c.prev?.lens ?? 0)), 0.0015, "%.4f")]
        }
        await step("focus-mid") { await self.drag("Focus", to: [0.6, 0.55, 0.5]) } expect: { c in
            [Self.near("lens", 0.5, Double(c.rb.lens), 0.01)]
        }
        await step("focus-minus") { await self.tap("Focus −") } expect: { c in
            [Self.near("lens moved by", -one, Double(c.rb.lens - (c.prev?.lens ?? 0)), 0.0015, "%.4f")]
        }
        await step("focus-plus") { await self.tap("Focus +") } expect: { c in
            [Self.near("lens moved by", one, Double(c.rb.lens - (c.prev?.lens ?? 0)), 0.0015, "%.4f")]
        }
        // Two quick taps, as a user nudging focus does (0.3 s apart).
        await step("focus-minus-twice") {
            if let err = await self.tap("Focus −") { return err }
            await self.sleep(0.3)
            return await self.tap("Focus −")
        } expect: { c in
            [Self.near("lens moved by", -2 * one, Double(c.rb.lens - (c.prev?.lens ?? 0)), 0.0015, "%.4f")]
        }
        // The operator's case: slider moved, then ∞ straight after; the slider must follow.
        await step("focus-slider-then-infinity") {
            if let err = await self.drag("Focus", to: [0.5, 0.55, 0.6]) { return err }
            await self.sleep(0.2)
            return await self.tap("Focus ∞")
        } expect: { c in
            [Self.near("lens", 1.0, Double(c.rb.lens), 0.01)]
        }
        await step("focus-auto") { await self.choose("Focus mode", false) } expect: { c in
            [Self.same("focus", "auto", c.rb.focus), Self.same("camera app focus held", false, c.cam?.isFocusLocked)]
        }
        // Autofocus in a dark scene takes several frames (3.9 s at 1/5 s, 18:43); wait for the lock.
        await step("focus-af-centre", until: { $0.isFocusLocked }) { await self.tap("AF centre") } expect: { c in
            [Self.same("focus", "locked", c.rb.focus), Self.same("camera app focus held", true, c.cam?.isFocusLocked)]
        }
        await step("focus-auto-again") { await self.choose("Focus mode", false) } expect: { c in
            [Self.same("focus", "auto", c.rb.focus)]
        }
        // A tap focuses only with Tap = Focus + exposure (the settings test's set B leaves "Exposure
        // only", and this sweep runs after it: C12/R12 failed 2026-12-12 00:2x).
        if d.shown()?.tapAction != nil { _ = await chooseTap(TapAction.focusAndExposure) }
        await step("focus-picture-tap", until: { $0.isFocusLocked }) { await self.gesture("Picture tap", CGPoint(x: 0.5, y: 0.5)) } expect: { c in
            [Self.same("focus", "locked", c.rb.focus), Self.same("camera app focus held", true, c.cam?.isFocusLocked)]
        }
        await step("focus-auto-end") { await self.choose("Focus mode", false) } expect: { c in
            [Self.same("focus", "auto", c.rb.focus)]
        }
    }

    private func exposureSteps() async {
        _ = await showTab(.exposure)
        await step("expo-manual") { await self.choose("Exposure mode", true) } expect: { c in
            [Self.same("exposure", "manual", c.rb.exposure), Self.same("camera app manual", true, c.cam?.isManualExposure)]
        }
        var shutterAsked = 0.0
        await step("expo-shutter") {
            guard let s = self.d.shown() else { return "no state" }
            // Same log scale as the slider: position 0.35 of the camera's shutter range.
            let lo = max(s.minDuration, 1e-6), hi = max(s.maxDuration, lo * 1.01)
            shutterAsked = lo * pow(hi / lo, 0.35)
            return await self.drag("Shutter", to: [0.30, 0.33, 0.35])
        } expect: { c in
            [Self.rel("shutter", shutterAsked, c.rb.duration, 0.05), Self.same("exposure", "manual", c.rb.exposure)]
        }
        var isoAsked = 0.0
        await step("expo-iso") {
            guard let s = self.d.shown() else { return "no state" }
            isoAsked = Double(s.minISO) + (Double(s.maxISO) - Double(s.minISO)) * 0.1
            return await self.drag("ISO", to: [isoAsked * 0.9, isoAsked])
        } expect: { c in
            [Self.rel("ISO", isoAsked, Double(c.rb.iso), 0.03), Self.rel("shutter kept", shutterAsked, c.rb.duration, 0.05)]
        }
        await step("expo-auto") { await self.choose("Exposure mode", false) } expect: { c in
            [Self.same("exposure", "auto", c.rb.exposure), Self.same("camera app manual", false, c.cam?.isManualExposure)]
        }
        await step("expo-ev") { await self.drag("EV", to: [0.5, 0.8, 1.0]) } expect: { c in
            [Self.near("EV", 1.0, Double(c.rb.bias), 0.06, "%.2f")]
        }
        await step("expo-ev-0") { await self.tap("EV 0") } expect: { c in
            [Self.near("EV", 0, Double(c.rb.bias), 0.01, "%.2f")]
        }
        await step("expo-lock-ae") { await self.tap("AE lock") } expect: { c in
            [Self.same("exposure", "locked", c.rb.exposure), Self.same("camera app AE lock", true, c.cam?.isExposureLocked)]
        }
        await step("expo-unlock-ae") { await self.tap("AE lock") } expect: { c in
            [Self.same("exposure", "auto", c.rb.exposure), Self.same("camera app AE lock", false, c.cam?.isExposureLocked)]
        }
    }

    private func colourSteps() async {
        _ = await showTab(.colour)
        _ = await showColourView(.whiteBalance)
        await step("wb-lock") { await self.choose("White balance", WhiteBalanceMode.locked) } expect: { c in
            [Self.same("white balance", "locked", c.rb.whiteBalance), Self.same("camera app white balance", .locked, c.cam?.whiteBalance)]
        }
        // Choosing Manual opens the More… card with Temp and Tint (operator 2026-12-11 23:14).
        await step("wb-manual") { await self.choose("White balance", WhiteBalanceMode.manual) } expect: { c in
            [Self.same("white balance", "locked", c.rb.whiteBalance), Self.same("camera app white balance", .manual, c.cam?.whiteBalance)]
        }
        await sleep(1.2)
        await step("wb-temperature") { await self.drag("Temp", to: [4800, 4600, 4500]) } expect: { c in
            [Self.rel("temperature", 4500, Double(c.rb.temperature), 0.03)]
        }
        await step("wb-tint") { await self.drag("Tint", to: [5, 10, 15]) } expect: { c in
            [Self.near("tint", 15, Double(c.rb.tint), 3, "%.1f"), Self.rel("temperature kept", 4500, Double(c.rb.temperature), 0.03)]
        }
        await closeMore()
        await step("wb-auto") { await self.choose("White balance", WhiteBalanceMode.auto) } expect: { c in
            [Self.same("white balance", "auto", c.rb.whiteBalance), Self.same("camera app white balance", .auto, c.cam?.whiteBalance)]
        }
        _ = await showColourView(.picture)
        let start = d.shown()?.picture ?? PictureSettings()
        let haze: HazeLevel = start.haze == .low ? .high : .low
        await step("picture-haze") { await self.choose("Haze", haze) } expect: { c in
            [Self.same("haze", haze, c.cam?.picture.haze)]
        }
        // Detail, Contrast, Shadows and Highlights are in the More… card.
        await openMore()
        let detail = start.detail == PictureSettings.detailRange.upperBound ? start.detail - 1 : start.detail + 1
        await step("picture-detail") { await self.drag("Detail", to: [Double(detail)]) } expect: { c in
            [Self.same("detail", detail, c.cam?.picture.detail)]
        }
        let contrast = start.contrast == PictureSettings.contrastRange.upperBound ? start.contrast - 1 : start.contrast + 1
        await step("picture-contrast") { await self.drag("Contrast", to: [Double(contrast)]) } expect: { c in
            [Self.same("contrast", contrast, c.cam?.picture.contrast)]
        }
        let shadows = start.shadows == PictureSettings.shadowsRange.upperBound ? start.shadows - 1 : start.shadows + 1
        await step("picture-shadows") { await self.drag("Shadows", to: [Double(shadows)]) } expect: { c in
            [Self.same("shadows", shadows, c.cam?.picture.shadows)]
        }
        let highlights = start.highlights == PictureSettings.highlightsRange.upperBound ? start.highlights - 1 : start.highlights + 1
        await step("picture-highlights") { await self.drag("Highlights", to: [Double(highlights)]) } expect: { c in
            [Self.same("highlights", highlights, c.cam?.picture.highlights)]
        }
        await closeMore()
        await step("picture-back") {
            self.d.send(.setPicture(start))
            return nil
        } expect: { c in
            [Self.same("picture", start, c.cam?.picture)]
        }
        _ = await showColourView(.whiteBalance)
    }

    private func zoomSteps() async {
        _ = await showTab(.zoom)
        await step("zoom-slider") { await self.drag("Zoom", to: [1.5, 2.0, 2.5]) } expect: { c in
            [Self.near("zoom", 2.5, c.rb.zoom, 0.05, "%.2f")]
        }
        for (label, z) in [("1×", 1.0), ("1.5×", 1.5), ("2×", 2.0), ("3×", 3.0), ("4×", 4.0), ("1×", 1.0)] {
            await step("zoom-\(label)") { await self.tap("Zoom \(label)") } expect: { c in
                [Self.near("zoom", z, c.rb.zoom, 0.02, "%.2f")]
            }
        }
    }

    private func shootSteps(_ initial: RemoteState) async {
        _ = await showTab(.shoot)
        for mode in [CaptureMode.burst, .stack, .video, .single] {
            await step("mode-\(mode.rawValue.lowercased())") { await self.choose("Mode", mode) } expect: { c in
                [Self.same("mode", mode, c.cam?.captureMode)]
            }
        }
        // Long stacks (build 5): Stack's Frames choice (in the More… card), 50 and back to the count found.
        if let found = initial.stackFrames {
            await step("mode-stack-for-frames") { await self.choose("Mode", CaptureMode.stack) } expect: { c in
                [Self.same("mode", .stack, c.cam?.captureMode)]
            }
            await openMore()
            let other = found == 50 ? 100 : 50
            for n in [other, found] {
                await step("stack-frames-\(n)") { await self.choose("Stack frames", n) } expect: { c in
                    [Self.same("stack frames", n, c.cam?.stackFrames)]
                }
            }
            await closeMore()
        } else {
            await step("stack-frames") { "SKIP – the camera phone's build has no long stacks" }
        }
        // Lucky (build 5): the mode, then its Moon / Planet target both ways, back to the target found.
        if initial.luckyTarget != nil {
            await step("mode-lucky") { await self.choose("Mode", CaptureMode.lucky) } expect: { c in
                [Self.same("mode", .lucky, c.cam?.captureMode)]
            }
            // The target is in the More… card.
            await openMore()
            let found = initial.luckyTarget ?? .moon
            let other: LuckyImaging.Target = found == .moon ? .planet : .moon
            for t in [other, found] {
                await step("lucky-target-\(t.rawValue.lowercased())") { await self.choose("Lucky target", t) } expect: { c in
                    [Self.same("Lucky target", t, c.cam?.luckyTarget)]
                }
            }
            await closeMore()
            await step("mode-single-after-lucky") { await self.choose("Mode", CaptureMode.single) } expect: { c in
                [Self.same("mode", .single, c.cam?.captureMode)]
            }
        } else {
            await step("mode-lucky") { "SKIP – the camera phone's build has no Lucky mode" }
        }
        // RAW and Stabilize video are in the More… card.
        if d.shown()?.rawSupported == true {
            let raw = !(d.shown()?.rawEnabled ?? false)
            await openMore()
            await step("raw-\(raw ? "on" : "off")") { await self.choose("RAW", raw) } expect: { c in
                [Self.same("RAW", raw, c.cam?.rawEnabled)]
            }
            await step("raw-\(raw ? "off" : "on")") { await self.choose("RAW", !raw) } expect: { c in
                [Self.same("RAW", !raw, c.cam?.rawEnabled)]
            }
            await closeMore()
        } else {
            await step("raw") { "SKIP – this camera has no RAW" }
        }
        await step("mode-video-for-stabilize") { await self.choose("Mode", CaptureMode.video) } expect: { c in
            [Self.same("mode", .video, c.cam?.captureMode)]
        }
        let stab = !(d.shown()?.stabilizeVideo ?? false)
        await openMore()
        // Build 13: a camera phone with video settings shows a Video settings row instead of the Stabilize video switch
        // (Design/Video-Settings.md; device run 2026-12-31: C61/C62 "Stabilize video" not on screen). Its stabilisation
        // is then set through the same command the switch and older remotes send.
        let hasVideoSettings = d.shown()?.videoSettings != nil
        func setStab(_ on: Bool) async -> String? {
            if hasVideoSettings {
                log("stabilize \(on ? "on" : "off") through the stabilize command (the switch is the Video settings sheet's choice now)")
                d.send(.setStabilizeVideo(on))
                await sleep(1.0)
                return nil
            }
            return await choose("Stabilize video", on)
        }
        await step("stabilize-\(stab ? "on" : "off")") { await setStab(stab) } expect: { c in
            [Self.same("stabilize", stab, c.cam?.stabilizeVideo)]
        }
        await step("stabilize-\(stab ? "off" : "on")") { await setStab(!stab) } expect: { c in
            [Self.same("stabilize", !stab, c.cam?.stabilizeVideo)]
        }
        await closeMore()
        await step("mode-single") { await self.choose("Mode", CaptureMode.single) } expect: { c in
            [Self.same("mode", .single, c.cam?.captureMode)]
        }
        for s in [MotionSensitivity.low, .medium, .high, .off] {
            await step("trigger-\(s.rawValue.lowercased())") { await self.choose("Trigger", s) } expect: { c in
                [Self.same("trigger", s, c.cam?.motionTrigger)]
            }
        }
        // With the trigger Off the Armed switch is greyed out: a finger can't turn it on.
        await step("armed-greyed-while-trigger-off") {
            guard let e = await self.entry("Armed") else { return "control “Armed” not on screen" }
            if e.enabled { return "Armed can be switched on while the trigger is Off" }
            self.log("no change: Armed is greyed out (checked, not pressed)")
            return nil
        } expect: { c in
            [Self.same("armed", false, c.cam?.isArmed)]
        }
        await step("trigger-high-for-armed") { await self.choose("Trigger", MotionSensitivity.high) } expect: { c in
            [Self.same("trigger", .high, c.cam?.motionTrigger)]
        }
        await step("armed-on") { await self.choose("Armed", true) } expect: { c in
            [Self.same("armed", true, c.cam?.isArmed)]
        }
        await step("armed-off") { await self.choose("Armed", false) } expect: { c in
            [Self.same("armed", false, c.cam?.isArmed)]
        }
        await step("trigger-back") { await self.choose("Trigger", initial.motionTrigger) } expect: { c in
            [Self.same("trigger", initial.motionTrigger, c.cam?.motionTrigger)]
        }
        await repeatSteps(initial)
        await shutterSteps()
    }

    private func repeatSteps(_ initial: RemoteState) async {
        if let err = await tap("Repeat") {
            await step("repeat-sheet") { err }
            return
        }
        await sleep(1.0)
        let r = initial.repeatSettings
        let every = r.interval == 30 ? 60 : 30
        await step("repeat-every") { await self.choose("Repeat every", every) } expect: { c in
            [Self.same("repeat every", every, c.cam?.repeatSettings.interval)]
        }
        let battery = r.batteryStop == 30 ? 20 : 30
        await step("repeat-battery-stop") { await self.choose("Repeat battery stop", battery) } expect: { c in
            [Self.same("repeat battery stop", battery, c.cam?.repeatSettings.batteryStop)]
        }
        await step("repeat-timelapse") { await self.choose("Repeat timelapse", !r.timelapse) } expect: { c in
            [Self.same("repeat timelapse", !r.timelapse, c.cam?.repeatSettings.timelapse)]
        }
        // Star trails (build 5): on, then off; the found settings are sent back below.
        if initial.stackFrames != nil {
            let trails = r.trails != true
            await step("repeat-star-trails") { await self.choose("Repeat star trails", trails) } expect: { c in
                [Self.same("repeat star trails", trails, c.cam?.repeatSettings.trails == true)]
            }
        }
        await step("repeat-on") { await self.choose("Repeat on", true) } expect: { c in
            [Self.same("repeat on", true, c.cam?.repeatSettings.enabled), Self.same("not running", false, c.cam?.isRepeating)]
        }
        await step("repeat-back") { await self.choose("Repeat on", false) } expect: { c in
            [Self.same("repeat on", false, c.cam?.repeatSettings.enabled)]
        }
        d.send(.setRepeat(r))
        _ = await tap("Repeat done")
        await sleep(1.0)
    }

    /// Timer and Steady: the shutter as the button sends it (one photo each).
    private func shutterSteps() async {
        for (name, timer) in [("timer-2s", 2), ("timer-steady", CameraModel.steadyDelay)] {
            var sawWaiting = false
            var tookPhoto = false
            await step("shutter-\(name)", settle: 0.5) {
                if let err = await self.choose("Timer", timer) { return err }
                await self.sleep(0.5)
                let shotsBefore = self.d.shown()?.shotsTaken
                if let err = await self.tap("Shutter") { return err }
                // The countdown (or the Steady hand) must show here within ~3 s. Steady on a phone already still fires at
                // once ("steady: waited 0.0 s") and the photo can be over before a state reaches the remote (gate round 3
                // 14:51:22, R80: capture ~0.3 s while a 979 KB photo review went to the iPad): a photo taken counts then.
                for _ in 0..<30 {
                    if let s = self.d.shown() {
                        if s.countdown != nil || s.isWaitingForSteady || s.isCapturing { sawWaiting = true; break }
                        if let before = shotsBefore, let now = s.shotsTaken, now > before { tookPhoto = true; break }
                    }
                    await self.sleep(0.1)
                }
                // Then the photo: wait until the camera is no longer busy (at most 20 s).
                for _ in 0..<200 {
                    if let s = self.d.shown(), !s.isBusy { break }
                    await self.sleep(0.1)
                }
                return nil
            } expect: { c in
                [timer == CameraModel.steadyDelay
                    ? Self.same("Steady shown, or its photo taken at once (phone already still)", true, sawWaiting || tookPhoto)
                    : Self.same("countdown shown after the press", true, sawWaiting),
                 Self.same("camera finished", false, c.cam?.isBusy)]
            }
        }
    }

    // MARK: Fast shutter (build 3, lead ADDITION 2026-12-11 21:30)

    /// Presses the shutter `taps` times as fast as a finger can: again as soon as the button is
    /// no longer greyed. Logs the tap times and taps per second. Returns an error text, or nil.
    private func fastTaps(_ id: String, _ taps: Int, between: (Int) async -> Void = { _ in }) async -> String? {
        var times: [Double] = []
        let start = Date()
        for i in 1...taps {
            let waitStart = Date()
            var e = ControlProbe.entries["Shutter"]
            while e?.enabled != true, Date().timeIntervalSince(waitStart) < 20 {
                await sleep(0.02)
                e = ControlProbe.entries["Shutter"]
            }
            guard let e, e.enabled, let press = e.action else {
                return "shutter still greyed 20 s after press \(i - 1)"
            }
            press()
            times.append(Date().timeIntervalSince(start))
            // The finger lifts; the button shows greyed until the camera has the picture.
            await sleep(0.05)
            if i < taps { await between(i) }
        }
        let span = (times.last ?? 0) - (times.first ?? 0)
        log(String(format: "fast shutter %@: %d presses in %.2f s (%.1f presses/s); press times %@", id, taps, span,
                   span > 0 ? Double(taps - 1) / span : 0, times.map { String(format: "%.2f", $0) }.joined(separator: " ")))
        return nil
    }

    /// One fast-shutter step: presses, then waits until every photo is saved (≤ 90 s).
    /// `lossExpected`: the lost-photo run (-diagGiveUpCapture), where the "Photo not saved" warning is the point.
    /// `presses`: instead of tapping the button `taps` times, does this (commands sent back to back, as the link delivers them).
    private func fastShots(_ name: String, taps: Int, shots: Int, lossExpected: Bool = false,
                           between: @escaping (Int) async -> Void = { _ in },
                           presses: (() async -> String?)? = nil,
                           expect more: @escaping (Ctx) -> [Check] = { _ in [] }) async {
        var before = 0
        // A lost photo (not delivered, RAW failed, save failed) shows as the sticky "Photo not saved"
        // warning (id "save"): clear an older one first, so one now belongs to this step. The step
        // used to count pictures taken only and PASSed with photos lost (lead's run 2026-12-11 23:44:
        // C10 one RAW failed, C12 two Singles never delivered).
        d.send(.dismissWarning("save"))
        await sleep(0.5)
        // Judged once every save has finished (nothing waiting), not before.
        await step(name, settle: 1.0, until: {
            ($0.shotsTaken ?? 0) - before >= shots && !$0.isBusy && !$0.isRepeating && ($0.pendingSaves ?? 0) == 0
        }, maxWait: 90) {
            before = self.d.shown()?.shotsTaken ?? 0
            if let presses { return await presses() }
            return await self.fastTaps(name, taps, between: between)
        } expect: { c in
            let lost = c.cam?.warnings.first { $0.id == "save" }
            var checks = [Self.same("pictures taken", shots, (c.cam?.shotsTaken ?? 0) - before),
                          Self.same("photos still being saved", 0, c.cam?.pendingSaves)]
            if !lossExpected {
                checks.append(Check(what: "no photo lost", expected: "no “Photo not saved” warning",
                                    actual: lost?.text ?? "none", ok: lost == nil))
            }
            return checks + more(c)
        }
    }

    /// Single ×8, Burst ×2, Single + RAW at 1× ×4, an adjustment changed between two shots, and a
    /// short Repeat run with its timelapse. Counts in the camera's log are checked by
    /// Tools/DeviceTests/check-shutter-logs.py (pressed, ignored with reason, saved, RAW, order).
    private func fastShutterSteps(_ initial: RemoteState) async {
        log("fast shutter sweep: photos are added to Photos (listed in the log for clean-up)")
        _ = await showTab(.colour)
        _ = await showColourView(.picture)
        await step("shutter-setup-picture-neutral") { await self.choose("Haze", HazeLevel.off) } expect: { c in
            [Self.same("haze", .off, c.cam?.picture.haze)]
        }
        _ = await showTab(.zoom)
        await step("shutter-setup-zoom-1x") { await self.tap("Zoom 1×") } expect: { c in
            [Self.near("zoom", 1.0, c.rb.zoom, 0.01, "%.2f")]
        }
        _ = await showTab(.shoot)
        _ = await choose("Timer", 0)
        await step("shutter-setup-single") { await self.choose("Mode", CaptureMode.single) } expect: { c in
            [Self.same("mode", .single, c.cam?.captureMode)]
        }
        let raw = d.shown()?.rawSupported == true
        if raw {
            await openMore()
            await step("shutter-setup-raw-off") { await self.choose("RAW", false) } expect: { c in
                [Self.same("RAW", false, c.cam?.rawEnabled)]
            }
            await closeMore()
        }
        if Self.giveUpRun {
            // The camera phone runs with -diagGiveUpCapture 3: the 3rd photo is "never delivered".
            // Expected: all 8 presses taken (the shutter never sticks), nothing left waiting, and
            // the sticky "Photo not saved" warning on the camera and on this screen.
            await fastShots("fast-single-8-give-up", taps: 8, shots: 8, lossExpected: true) { c in
                [Self.same("“Photo not saved” warning on the camera", true, c.cam?.warnings.contains { $0.id == "save" }),
                 Self.same("“Photo not saved” warning on this screen", true, c.shown?.warnings.contains { $0.id == "save" })]
            }
            log("dismissing the test's “Photo not saved” warning")
            d.send(.dismissWarning("save"))
            await sleep(1.0)
            return
        }
        if Self.preCaptureRun {
            // The camera phone runs with -preCaptureSeconds 1: each press also saves the live frames before it.
            // Photo presses never wait (df1315b), with pre-capture on too (Astro device run 2026-12-14: 7 of 8
            // refused). check-shutter-logs.py checks the frames are saved once each.
            await fastShots("fast-single-8-precapture", taps: 8, shots: 8)
            return
        }
        await fastShots("fast-single-8", taps: 8, shots: 8)

        await step("shutter-setup-burst") { await self.choose("Mode", CaptureMode.burst) } expect: { c in
            [Self.same("mode", .burst, c.cam?.captureMode)]
        }
        await fastShots("fast-burst-twice", taps: 2, shots: 2)

        await step("shutter-setup-single-again") { await self.choose("Mode", CaptureMode.single) } expect: { c in
            [Self.same("mode", .single, c.cam?.captureMode)]
        }
        if raw {
            await openMore()
            await step("shutter-setup-raw-on") { await self.choose("RAW", true) } expect: { c in
                [Self.same("RAW", true, c.cam?.rawEnabled)]
            }
            await closeMore()
            await fastShots("fast-raw-4", taps: 4, shots: 4)
            await openMore()
            await step("shutter-setup-raw-off-again") { await self.choose("RAW", false) } expect: { c in
                [Self.same("RAW", false, c.cam?.rawEnabled)]
            }
            await closeMore()
        } else {
            await step("fast-raw-4") { "SKIP – this camera has no RAW" }
        }

        // Haze changed to High between two fast shots: the first photo keeps Off, the second High.
        _ = await showTab(.colour)
        _ = await showColourView(.picture)
        await fastShots("fast-adjustment-between", taps: 2, shots: 2, between: { _ in
            _ = await self.choose("Haze", HazeLevel.high)
        }) { c in [Self.same("haze now", .high, c.cam?.picture.haze)] }
        // The same with no time between: shutter, haze High, shutter sent back to back. The remote's commands arrive so
        // (build 13 night run, R12: 4 ms apart, and both photos were taken with High, the first task having run after the
        // change). The first photo must keep Off (check-shutter-logs.py: "fast-adjustment-same-instant").
        _ = await choose("Haze", HazeLevel.off)
        await fastShots("fast-adjustment-same-instant", taps: 2, shots: 2, presses: {
            // The remote shows the camera's state, so Off shows once the camera has sent it back: wait for it (≤ 8 s).
            // Checked at once, 0.5 s after Off was sent, it still showed High (regression 2, 2026-12-31, R13 on a hot
            // iPhone 12: the round trip took over 1 s), and the step FAILED before any press.
            let asked = Date()
            while self.d.shown()?.picture.haze != .off, Date().timeIntervalSince(asked) < 8 { await self.sleep(0.1) }
            self.log(String(format: "fast shutter fast-adjustment-same-instant: haze %@ shown %.1f s after Off was asked",
                            self.d.shown()?.picture.haze.rawValue ?? "unknown", Date().timeIntervalSince(asked)))
            guard let now = self.d.shown()?.picture, now.haze == .off else { return "haze is not Off before the presses (8 s after it was asked)" }
            var high = now
            high.haze = .high
            self.d.send(.shutter(delay: 0))
            self.d.send(.setPicture(high))
            self.d.send(.shutter(delay: 0))
            self.log("fast shutter fast-adjustment-same-instant: shutter, haze High, shutter sent back to back")
            return nil
        }) { c in [Self.same("haze now", .high, c.cam?.picture.haze)] }
        _ = await choose("Haze", initial.picture.haze)

        // A short Repeat run (3 shots, 1 s apart, timelapse on): it must finish with its timelapse.
        _ = await showTab(.shoot)
        var r = initial.repeatSettings
        r.enabled = true
        r.interval = 1
        r.limitCount = true
        r.count = 3
        r.limitTime = false
        r.timelapse = true
        d.send(.setRepeat(r))
        await sleep(1.0)
        var started = false
        d.send(.dismissWarning("save"))
        await sleep(0.5)
        await step("repeat-3-with-timelapse", settle: 2.0,
                   until: { !$0.isRepeating && !$0.isBusy && ($0.pendingSaves ?? 0) == 0 }, maxWait: 60) {
            if let err = await self.tap("Shutter") { return err }
            for _ in 0..<30 {
                if self.d.shown()?.isRepeating == true { started = true; break }
                await self.sleep(0.1)
            }
            return started ? nil : "the Repeat run did not start within 3 s"
        } expect: { c in
            let lost = c.cam?.warnings.first { $0.id == "save" }
            return [Self.same("run finished", false, c.cam?.isRepeating),
                    Check(what: "no photo lost", expected: "no “Photo not saved” warning", actual: lost?.text ?? "none", ok: lost == nil)]
        }
    }

    // MARK: Tap setting (build 3, lead ADDITION 2026-12-11 22:05)

    /// Each Tap choice with a tap on the picture and on the loupe: focus and exposure move only as
    /// chosen; manual focus never moves; "Exposure only" with manual exposure changes nothing; a
    /// configuration saved with "Focus only" brings it back on load. (Relaunch: settings test.)
    private func tapSettingSteps(_ initial: RemoteState) async {
        guard initial.tapAction != nil else {
            await step("tap-setting") { "SKIP – the camera phone has no Tap setting (older build)" }
            return
        }
        _ = await showTab(.exposure)
        await step("tap-setup-expo-auto") { await self.choose("Exposure mode", false) } expect: { c in
            [Self.same("manual exposure", false, c.cam?.isManualExposure)]
        }
        _ = await showTab(.focus)
        let moved: Set<String> = ["locked", "auto once"]
        let choices: [(TapAction, String)] = [(.focusOnly, "focus-only"), (.exposureOnly, "expo-only"), (.focusAndExposure, "focus-and-expo")]
        for (choice, label) in choices {
            await step("tap-choose-\(label)") { await self.chooseTap(choice) } expect: { c in
                [Self.same("tap setting", choice, c.cam?.tapAction)]
            }
            for (gesture, place) in [("Picture tap", "picture"), ("Loupe tap", "loupe")] {
                await step("tap-reset-auto-\(label)-\(place)") { self.d.send(.unlock); return nil } expect: { c in
                    [Self.same("focus", "auto", c.rb.focus), Self.same("exposure", "auto", c.rb.exposure)]
                }
                if place == "loupe" { _ = await choose("Loupe on", true); await sleep(0.5) }
                let focuses = choice != .exposureOnly
                await step("tap-\(place)-\(label)", settle: 1.5, until: focuses ? { $0.isFocusLocked } : nil) {
                    await self.gesture(gesture, CGPoint(x: 0.35, y: 0.4))
                } expect: { c in
                    let exposure = Check(what: "exposure", expected: choice == .focusOnly ? "auto (untouched)" : "set at the tap",
                                         actual: c.rb.exposure,
                                         ok: choice == .focusOnly ? c.rb.exposure == "auto" : moved.contains(c.rb.exposure))
                    return [Self.same("focus", focuses ? "locked" : "auto", c.rb.focus), exposure]
                }
                if place == "loupe" { _ = await choose("Loupe on", false); await sleep(0.5) }
            }
        }
        // Manual focus (slider) never moves on a tap, whatever the choice.
        await step("tap-setup-manual-focus") { await self.drag("Focus", to: [0.45, 0.5]) } expect: { c in
            [Self.same("focus", "locked", c.rb.focus)]
        }
        for (choice, label) in choices {
            _ = await chooseTap(choice)
            await sleep(0.5)
            await step("tap-manual-focus-kept-\(label)", settle: 1.5) {
                await self.gesture("Picture tap", CGPoint(x: 0.3, y: 0.7))
            } expect: { c in
                [Self.near("lens unchanged", Double(c.prev?.lens ?? -1), Double(c.rb.lens), 0.0005, "%.4f"),
                 Self.same("focus", "locked", c.rb.focus)]
            }
        }
        // "Exposure only" with manual exposure: a message, nothing changes.
        _ = await chooseTap(TapAction.exposureOnly)
        _ = await showTab(.exposure)
        await step("tap-setup-expo-manual") { await self.choose("Exposure mode", true) } expect: { c in
            [Self.same("exposure", "manual", c.rb.exposure)]
        }
        await step("tap-expo-only-manual-exposure", settle: 1.5) {
            await self.gesture("Picture tap", CGPoint(x: 0.6, y: 0.3))
        } expect: { c in
            [Self.same("exposure", "manual", c.rb.exposure),
             Self.rel("shutter time unchanged", c.prev?.duration ?? -1, c.rb.duration, 0.01),
             Self.rel("ISO unchanged", Double(c.prev?.iso ?? -1), Double(c.rb.iso), 0.01)]
        }
        await step("tap-setup-expo-back-auto") { await self.choose("Exposure mode", false) } expect: { c in
            [Self.same("manual exposure", false, c.cam?.isManualExposure)]
        }
        // A configuration saved with "Focus only" brings it back on load.
        _ = await showTab(.focus)
        await step("tap-choose-focus-only-for-configuration") { await self.chooseTap(TapAction.focusOnly) } expect: { c in
            [Self.same("tap setting", .focusOnly, c.cam?.tapAction)]
        }
        let name = "Tap test \(UUID().uuidString.prefix(8))"
        log("saving configuration “\(name)” with Tap = Focus only (deleted afterwards)")
        d.send(.setups(.saveConfigurationAsNew(name: name)))
        await sleep(1.5)
        await step("tap-choose-focus-and-expo-before-load") { await self.chooseTap(TapAction.focusAndExposure) } expect: { c in
            [Self.same("tap setting", .focusAndExposure, c.cam?.tapAction)]
        }
        if let err = await tap("Setups") {
            await step("tap-configuration-load") { err }
        } else {
            await sleep(1.5)
            await step("tap-configuration-load", settle: 2.0) { await self.loadConfigurationThroughSettings(name) } expect: { c in
                [Self.same("tap setting from the configuration", .focusOnly, c.cam?.tapAction)]
            }
            _ = await tap("Setups done")
            await sleep(1.0)
        }
        log("deleting the test's configuration “\(name)”; Tap back to \(initial.tapAction?.rawValue ?? "-")")
        d.send(.setups(.deleteConfiguration(name: name)))
        if let t = initial.tapAction { _ = await chooseTap(t) }
        d.send(.unlock)
    }

    // MARK: Overlays (operator 2026-12-11 23:34–23:36)

    /// What is drawn over the photo, with the camera phone's simulated warnings on (overlays.sh): a
    /// picture adjustment so the Enhanced button shows, a message, then the layout walk (every tab,
    /// More…, edge taps, full screen with a message over the photo). The oracle is the always-on
    /// "overlays on the photo" and "overlay ERROR" lines (check-layout-logs.py --expect …).
    private func overlaySteps() async {
        _ = await showTab(.colour)
        _ = await showColourView(.picture)
        await step("overlay-setup-haze-low") { await self.choose("Haze", HazeLevel.low) } expect: { c in
            [Self.same("haze", .low, c.cam?.picture.haze)]
        }
        _ = await showTab(.focus)
        // Tap = Focus + exposure, so the tap below gives its message (set B leaves "Exposure only").
        if d.shown()?.tapAction != nil { _ = await chooseTap(TapAction.focusAndExposure) }
        // A message: a tap on the photo with manual focus says "Manual focus kept…". ∞ is shown in Manual only (the
        // Focus mode switch, 2026-12-18; build 7 device run 2026-12-25: "control “Focus ∞” not on screen"), so Manual
        // is chosen first, as a user would.
        await step("overlay-setup-manual-focus") {
            if let err = await self.choose("Focus mode", true) { return err }
            return await self.tap("Focus ∞")
        } expect: { c in
            [Self.same("focus", "locked", c.rb.focus)]
        }
        await step("overlay-message") { await self.gesture("Picture tap", CGPoint(x: 0.5, y: 0.5)) } expect: { _ in [] }
        await layoutSteps()
        // A message over the photo in full screen (the only place it may be on the photo, small).
        _ = await choose("Full screen", true)
        await sleep(1.0)
        await step("overlay-message-full-screen") { await self.gesture("Picture tap", CGPoint(x: 0.4, y: 0.6)) } expect: { _ in [] }
        await sleep(2.5)
        _ = await choose("Full screen", false)
        await sleep(1.0)
    }

    // MARK: Layout (operator 2026-12-11 23:10–23:18)

    /// The photo keeps one size on every tab and Colour view and with the More… card open or closed;
    /// the loupe's aim (area in the photo) and, on the remote, the camera's crop never move with the
    /// layout, full screen included. The always-on log lines ("layout (…)", "loupe check (…)") are
    /// checked by Tools/DeviceTests/check-layout-logs.py.
    private func layoutSteps() async {
        _ = await showTab(.focus)
        _ = await choose("Loupe on", true)
        await sleep(1.0)
        // Aim away from the middle the way a finger does (a drag), so it is the user's aim.
        if let err = await gesture("Loupe drag", CGSize(width: 0.8, height: -0.8)) {
            await step("layout-setup-loupe") { err }
            return
        }
        _ = await tap("Loupe drag end")
        await sleep(1.0)
        let aim = value("Loupe area") as? LoupeArea
        let frame = ControlProbe.photoFrame
        log("layout: photo frame \(LayoutLog.rectText(frame)), loupe aim \(aim?.logText ?? "none")")
        var crop: (Double, Double)?
        func same(_ c: Ctx, frameToo: Bool = true) -> [Check] {
            let now = ControlProbe.photoFrame
            var out = [Self.same("loupe aim", aim?.logText, (self.value("Loupe area") as? LoupeArea)?.logText)]
            if frameToo {
                out.append(Check(what: "photo frame", expected: LayoutLog.rectText(frame), actual: LayoutLog.rectText(now),
                                 ok: abs(now.minX - frame.minX) < 0.6 && abs(now.minY - frame.minY) < 0.6
                                     && abs(now.width - frame.width) < 0.6 && abs(now.height - frame.height) < 0.6))
            }
            if self.d.streamedLoupe, c.rb.streamLoupeOn {
                if let crop {
                    out.append(Self.near("camera crop x", crop.0, c.rb.streamLoupeX, 0.0005, "%.4f"))
                    out.append(Self.near("camera crop y", crop.1, c.rb.streamLoupeY, 0.0005, "%.4f"))
                } else {
                    crop = (c.rb.streamLoupeX, c.rb.streamLoupeY)
                }
            }
            return out
        }
        for tab in ControlPanel.Tab.allCases {
            await step("layout-tab-\(tab.rawValue.lowercased())") { await self.showTab(tab) } expect: { c in same(c) }
            if tab == .colour {
                for view in ControlPanel.ColourView.allCases {
                    await step("layout-colour-\(view == .picture ? "picture" : "wb")") { await self.showColourView(view) } expect: { c in same(c) }
                    // The More… card is an overlay (MoreCardSizing, operator 2026-12-29: the picture had shrunk "too
                    // tiny"), so the photo's frame must be the same with the card open; "more-closed" checks it again.
                    await step("layout-colour-more-open") { _ = await self.tap("More"); await self.sleep(1.2); return nil } expect: { c in same(c) }
                    await step("layout-colour-more-closed") { _ = await self.tap("More done"); await self.sleep(1.0); return nil } expect: { c in same(c) }
                }
            }
            if tab == .shoot {
                await step("layout-shoot-more-open") { _ = await self.tap("More"); await self.sleep(1.2); return nil } expect: { c in same(c) }
                await step("layout-shoot-more-closed") { _ = await self.tap("More done"); await self.sleep(1.0); return nil } expect: { c in same(c) }
            }
        }
        // Taps in the margins beside the photo change nothing (operator 23:18); "tap ignored:
        // outside the photo" is counted by check-layout-logs.py. Each tap goes to the middle of a
        // real margin, read from where the screen put the photo: where the photo reaches an edge
        // there is no margin, and a tap there is a real tap on the photo (with Tap = Focus it
        // refocused: device pass 2026-12-12 02:53, R92/R93, C92/C93). Such an edge is a SKIP.
        func marginTaps(_ name: String, frameToo: Bool) async {
            for label in ["left", "right", "top", "bottom"] {
                await step("layout-\(name)-tap-\(label)-edge", settle: 1.0) {
                    guard let r = self.value("Photo in screen") as? CGRect, r.width > 0 else {
                        return "control “Photo in screen” not on screen"
                    }
                    let margin: CGFloat, p: CGPoint
                    switch label {
                    case "left": margin = r.minX; p = CGPoint(x: r.minX / 2, y: r.midY)
                    case "right": margin = 1 - r.maxX; p = CGPoint(x: (r.maxX + 1) / 2, y: r.midY)
                    case "top": margin = r.minY; p = CGPoint(x: r.midX, y: r.minY / 2)
                    default: margin = 1 - r.maxY; p = CGPoint(x: r.midX, y: (r.maxY + 1) / 2)
                    }
                    if margin < 0.02 {
                        return String(format: "SKIP – no margin at the %@: the photo reaches it (photo at %.3f,%.3f %.3fx%.3f of the screen)",
                                      label, r.minX, r.minY, r.width, r.height)
                    }
                    return await self.gesture("Screen tap", p)
                } expect: { c in
                    same(c, frameToo: frameToo) + Self.marginTapFocusChecks(c)
                }
            }
        }
        await marginTaps("normal", frameToo: true)
        // Full screen changes the photo's size by design; the aim and the crop must not move.
        await step("layout-full-screen-on") { await self.choose("Full screen", true) } expect: { c in same(c, frameToo: false) }
        await marginTaps("full-screen", frameToo: false)
        await step("layout-full-screen-off") { await self.choose("Full screen", false) } expect: { c in same(c) }
        // Back to the middle as a user does (double-tap), then off.
        _ = await tap("Loupe double-tap")
        await sleep(0.5)
        _ = await choose("Loupe on", false)
        _ = await showTab(.focus)
    }

    /// What a tap in a margin (an ignored tap) must leave alone of the focus. With the focus locked the lens must not move.
    /// With continuous autofocus the camera moves the lens by itself, so the lens is no measure: the tap must leave the
    /// focus in continuous autofocus (a tap that focused would lock it). Regression 2 (2026-12-31, iPhone 12, C119): the
    /// tap was logged "tap ignored", yet the step failed on "lens unchanged: expected 0.7686, got 0.7725" with focus
    /// auto; at the next step the lens was back at 0.769.
    static func marginTapFocusChecks(_ c: Ctx) -> [Check] {
        if c.prev?.focus == "locked" {
            return [near("lens unchanged", Double(c.prev?.lens ?? -1), Double(c.rb.lens), 0.0005, "%.4f"),
                    same("focus", "locked", c.rb.focus)]
        }
        let drift = String(format: "%.4f -> %.4f, continuous autofocus moves it by itself", c.prev?.lens ?? -1, c.rb.lens)
        return [Check(what: "focus stays in continuous autofocus (lens \(drift))", expected: c.prev?.focus ?? "auto",
                      actual: c.rb.focus, ok: c.rb.focus == (c.prev?.focus ?? "auto"))]
    }

    private func screenSteps(_ initial: RemoteState) async {
        await step("night-on") { await self.choose("Night mode", true) } expect: { c in
            [Self.same("night mode", true, c.cam?.nightMode)]
        }
        await step("night-off") { await self.choose("Night mode", false) } expect: { c in
            [Self.same("night mode", false, c.cam?.nightMode)]
        }
        // Bright view (build 5): +3 stops, the chip turns it off, then back to what was found.
        if let found = initial.viewBoost {
            await step("bright-view-3") { await self.choose("Bright view", 3) } expect: { c in
                [Self.same("bright view", 3, c.cam?.viewBoost)]
            }
            await step("bright-view-chip-off") { await self.tap("Bright view chip") } expect: { c in
                [Self.same("bright view", 0, c.cam?.viewBoost)]
            }
            if found != 0 {
                await step("bright-view-back") { await self.choose("Bright view", found) } expect: { c in
                    [Self.same("bright view", found, c.cam?.viewBoost)]
                }
            }
        } else {
            await step("bright-view") { "SKIP – the camera phone's build has no Bright view" }
        }
        await step("screen-off") {
            if self.value("Screen off") != nil { return await self.choose("Screen off", true) }
            return await self.tap("Screen off")
        } expect: { c in
            [Self.same("screen off", true, c.cam?.screenDark)]
        }
        await step("screen-on") {
            if self.value("Screen off") != nil { return await self.choose("Screen off", false) }
            return await self.tap("Screen on")
        } expect: { c in
            [Self.same("screen off", false, c.cam?.screenDark)]
        }
        let enhanced = d.shown()?.viewEnhanced ?? false
        await step("live-view-\(enhanced ? "original" : "enhanced")") {
            if self.d.shown()?.viewEnhancementPaused == true { return "SKIP – Enhanced paused (phone hot)" }
            return await self.tap("Live view")
        } expect: { c in
            [Self.same("Enhanced", !enhanced, c.cam?.viewEnhanced)]
        }
        await step("live-view-back") {
            if self.d.shown()?.viewEnhancementPaused == true { return "SKIP – Enhanced paused (phone hot)" }
            return await self.tap("Live view")
        } expect: { c in
            [Self.same("Enhanced", enhanced, c.cam?.viewEnhanced)]
        }
        if value("Field power saver") != nil, let before = d.shown(), before.fieldPowerSaver == false {
            await step("field-power-saver-on") { await self.choose("Field power saver", true) } expect: { c in
                let checks = [Self.same("power saver", true, c.cam?.fieldPowerSaver),
                              Self.same("Enhanced", false, c.cam?.viewEnhanced),
                              Self.same("Bright view", 0, c.cam?.viewBoost),
                              Self.same("capture mode", before.captureMode, c.cam?.captureMode),
                              Self.same("picture settings", before.picture, c.cam?.picture)]
                return self.d.prefix == "C" ? checks : checks + [Self.same("screen off", true, c.cam?.screenDark)]
            }
            await step("field-power-saver-off") { await self.choose("Field power saver", false) } expect: { c in
                [Self.same("power saver", false, c.cam?.fieldPowerSaver),
                 Self.same("screen off", before.screenDark, c.cam?.screenDark),
                 Self.same("Enhanced", before.viewEnhanced, c.cam?.viewEnhanced),
                 Self.same("Bright view", before.viewBoost, c.cam?.viewBoost)]
            }
        }
        await loupeSteps()
        await setupsSteps(initial)
    }

    private func loupeSteps() async {
        let wasOn = d.loupeOn()
        let wasArea = d.loupeArea()
        if !wasOn {
            await step("loupe-on") { await self.tap("Loupe") } expect: { [self] _ in [Self.same("loupe on", true, d.loupeOn())] }
        }
        await step("loupe-move") {
            if let err = await self.gesture("Loupe drag", CGSize(width: 0.4, height: 0.2)) { return err }
            return await self.tap("Loupe drag end")
        } expect: { [self] _ in
            [Self.same("area moved", true, d.loupeArea() != wasArea)]
        }
        await step("loupe-centre") { await self.tap("Loupe double-tap") } expect: { [self] _ in
            [Self.same("area", LoupeArea.centre, d.loupeArea())]
        }
        // Focus aid (build 5): a reading while the loupe is open, the number's reset, none once it closes.
        if d.shown()?.focusReading != nil || ControlProbe.entries["Focus aid reset"] != nil {
            // The camera logs the reading it shows (logFocusReading), so the step has a camera-phone line for what
            // was carried out (Astro device run 2026-12-14: C85 had none; readings are otherwise logged every 5 s).
            await step("focus-aid-reading") { [self] in d.send(.logFocusReading); return nil } expect: { c in
                [Self.same("focus aid reading shown", true, c.cam?.focusReading != nil)]
            }
            await step("focus-aid-reset") { await self.tap("Focus aid reset") } expect: { c in
                [Self.same("focus aid reading after reset", true, c.cam?.focusReading != nil)]
            }
        } else {
            await step("focus-aid-reading") { "SKIP – the camera phone's build has no focus aid" }
        }
        await step("loupe-off") { await self.tap("Loupe") } expect: { [self] c in
            [Self.same("loupe on", false, d.loupeOn()), Self.same("focus aid reading cleared", true, c.cam?.focusReading == nil)]
        }
        // Back as found: the area (as a drag end saves and sends it), then on/off.
        if wasArea != d.loupeArea(), let e = ControlProbe.entries["Loupe area"], let set = e.set {
            set(wasArea)
            _ = await tap("Loupe drag end")
        }
        if wasOn { _ = await tap("Loupe") }
        await sleep(0.5)
        log("loupe back to \(d.loupeOn() ? "on" : "off") at \(d.loupeArea().logText) (found \(wasOn ? "on" : "off") at \(wasArea.logText))")
    }

    private func setupsSteps(_ initial: RemoteState) async {
        // The test loads its own configuration, saved from the settings as they are now, so loading it changes
        // nothing, and deletes it after. It never loads one of the user's: on the Astro device run (2026-12-14)
        // it loaded the user's "Action", whose pre-capture and high-speed burst stayed on for the shutter test
        // that followed (7 of 8 presses refused). The settings test's restore also puts the user's setups back.
        guard initial.setups != nil else {
            await step("setups-load") { "SKIP – the camera phone's build has no setups" }
            return
        }
        let name = "Controls test \(UUID().uuidString.prefix(8))"
        log("saving the current settings as “\(name)” to load (loading it changes nothing), deleted afterwards; the user's configurations are not loaded")
        d.send(.setups(.saveConfigurationAsNew(name: name)))
        await sleep(1.5)
        defer {
            log("deleting the test's configuration “\(name)”")
            d.send(.setups(.deleteConfiguration(name: name)))
        }
        if let err = await tap("Setups") {
            await step("setups-load") { err }
            return
        }
        await sleep(1.5)
        await step("setups-load", settle: 2.0) { await self.loadConfigurationThroughSettings(name) } expect: { c in
            [Self.same("configuration selected", name, c.cam?.setups?.selectedConfiguration),
             Self.same("configuration unchanged after load", false, c.cam?.setups?.configurationChanged)]
        }
        _ = await tap("Setups done")
        await sleep(1.0)
    }

    /// How long a readback took on the camera phone, for the end of its readback line: "read in N ms (camera N ms, live
    /// frames N ms)", with "SLOW" in front when the whole took over 1 s (regression 2, R11: 3.2 s on a hot iPhone 12).
    nonisolated static func readbackTiming(cameraMs: Double, frameMs: Double) -> String {
        let total = cameraMs + frameMs
        return String(format: "%@read in %.0f ms (camera %.0f ms, live frames %.0f ms)", total > 1000 ? "SLOW " : "",
                      total, cameraMs, frameMs)
    }

    /// The camera's non-device settings in one line (logged with each readback).
    nonisolated static func appSummary(_ s: RemoteState) -> String {
        let p = s.picture
        return "mode \(s.captureMode.rawValue), RAW \(s.rawEnabled ? "on" : "off"), stabilize \(s.stabilizeVideo ? "on" : "off"), trigger \(s.motionTrigger.rawValue)\(s.isArmed ? " armed" : ""), picture haze \(p.haze.rawValue) detail \(p.detail) contrast \(p.contrast) shadows \(p.shadows) highlights \(p.highlights), repeat \(s.repeatSettings.enabled ? "on" : "off") every \(s.repeatSettings.interval) s battery \(s.repeatSettings.batteryStop)% timelapse \(s.repeatSettings.timelapse ? "on" : "off"), night \(s.nightMode ? "on" : "off"), screen \(s.screenDark ? "off" : "on"), live view \(s.viewEnhanced ? "Enhanced" : "Original"), configuration \(s.setups?.selectedConfiguration ?? "none")\(s.setups?.configurationChanged == true ? " (changed)" : "")"
    }
}
