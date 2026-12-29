//
// File: DigiScope/AssistantSweep.swift
// Description: Diagnostics-only device test of the Siri/Shortcuts handlers (AssistantControl.swift), like
//              the all-controls sweep: it runs each intent's handler on this phone, as Siri would, then
//              asks the camera to read itself back (the capture device and the camera app's state, the
//              same readback as the controls test) and checks the change really happened. Also checks
//              the refusals (a photo while recording, an unknown configuration) and, with
//              -diagAssistantSweepPreflight YES (camera phone launched with -diagFakeThermal critical),
//              that a photo, video or Repeat start asks the shutter's question and starts nothing when
//              the answer is Cancel.
//              Launch with -diagCapture YES -diagAssistantSweep YES on the camera phone (handlers act on
//              it directly) or on the remote (handlers act through the link; runs once connected).
//              Step IDs AC01-… (camera phone) / AR01-… (remote); the camera phone logs each step's begin
//              and readback with the ID. Writes "assistant sweep (<phone>): step … PASS|FAIL|SKIP …",
//              a summary and "RESULT PASS|FAIL". Takes 1 photo and a 2-second video; puts the mode,
//              zoom, exposure compensation, focus and motion trigger back at the end (the device
//              scripts restore the saved settings as well).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): the mode steps include Lucky
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-04): Lucky target steps; target put back
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30): the
//               Lucky target answer is checked for the shown name (whole picture, small bright object)
//

import Foundation

/// Diagnostics only (-diagCapture YES -diagAssistantColdStart YES): a Siri request the moment the app
/// starts, before any screen has shown, as when Siri opens a closed justScope. Runs status and a zoom
/// change (put back after), and logs how long the camera took to be ready:
/// "assistant cold start test (<phone>): RESULT PASS|FAIL …".
@MainActor
enum AssistantColdStartTest {
    static func runIfRequested() {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagAssistantColdStart") else { return }
        let phone = DeviceKind.isPad || UserDefaults.standard.bool(forKey: "isRemoteMode") ? "remote" : "camera phone"
        func log(_ text: String) { CaptureDiagnostics.mark("assistant cold start test (\(phone)): \(text)") }
        log(String(format: "request sent %.1f s after the app started", Date().timeIntervalSince(AssistantBridge.processStart)))
        Task { @MainActor in
            let t = Date()
            do {
                let status = try await AssistantActions.status()
                let first = Date().timeIntervalSince(t)
                let was = AssistantBridge.shared.state?.zoom ?? 1
                let target = abs(was - 1.5) < 0.05 ? 2.0 : 1.5
                let zoom = try await AssistantActions.setZoom(target)
                let now = AssistantBridge.shared.state?.zoom ?? 0
                _ = try? await AssistantActions.setZoom(was)
                let ok = status.contains("Battery") && abs(now - target) < 0.05
                log(String(format: "RESULT %@ – first answer after %.1f s; status: %@; zoom: %@ (camera has %.2f)",
                           ok ? "PASS" : "FAIL", first, status.prefix(60).description, zoom, now))
            } catch {
                log(String(format: "RESULT FAIL – after %.1f s: %@", Date().timeIntervalSince(t),
                           (error as? AssistantError)?.message ?? "\(error)"))
            }
        }
    }
}

@MainActor
final class AssistantSweep {
    static var requested: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagAssistantSweep")
    }
    static var preflightRun: Bool { UserDefaults.standard.bool(forKey: "diagAssistantSweepPreflight") }
    private static var started = false

    /// Starts once, after `delay` seconds (the camera or the link needs a moment).
    static func startIfRequested(phone: String, prefix: String, delay: Double) {
        guard requested, !started else { return }
        started = true
        CaptureDiagnostics.mark("assistant sweep (\(phone)): starts in \(Int(delay)) s")
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let sweep = AssistantSweep(phone: phone, prefix: prefix)
            Task { @MainActor in await sweep.run() }
        }
    }

    private let phone: String
    private let prefix: String
    private var number = 0
    private var passed = 0
    private var failed: [String] = []
    private var skipped: [String] = []
    private let bridge = AssistantBridge.shared

    private init(phone: String, prefix: String) {
        self.phone = phone
        self.prefix = prefix
    }

    private func log(_ text: String) { CaptureDiagnostics.mark("assistant sweep (\(phone)): \(text)") }

    private func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    /// The camera's own readback for a step: asked with the step's ID, read from this phone's copy of
    /// the camera state (camera phone: its own; remote: the state it received).
    private func readback(_ id: String) async -> ControlsReadback? {
        bridge.send(.controlsTestStep(id: id, check: true))
        for _ in 0..<50 {
            if let r = bridge.readback, r.step == id { return r }
            await sleep(0.1)
        }
        return nil
    }

    typealias Expect = (_ answer: String, _ rb: ControlsReadback, _ cam: RemoteState?) -> [String]

    /// One step: begin mark, the handler (as Siri runs it), the camera's readback, then the checks.
    /// `refusal` true: the handler must throw (the reason must contain `expectError`).
    private func step(_ name: String, refusal: Bool = false, expectError: String = "",
                      _ handler: () async throws -> String, expect: Expect = { _, _, _ in [] }) async {
        number += 1
        let id = String(format: "%@%02d-%@", prefix, number, name)
        log("step \(id) begin")
        bridge.send(.controlsTestStep(id: id, check: false))
        await sleep(0.2)
        var answer = ""
        do {
            answer = try await handler()
            if refusal {
                failed.append(id)
                log("step \(id) FAIL – expected a refusal, got: \(answer)")
                return
            }
        } catch {
            let reason = (error as? AssistantError)?.message ?? "\(error)"
            if !refusal {
                failed.append(id)
                log("step \(id) FAIL – handler refused: \(reason)")
                return
            }
            if !expectError.isEmpty && !reason.contains(expectError) {
                failed.append(id)
                log("step \(id) FAIL – refusal reason \"\(reason)\" lacks \"\(expectError)\"")
                return
            }
            answer = "refused: \(reason)"
        }
        // Lens and exposure changes land at a frame boundary (up to 2 frames at long exposures).
        await sleep(max(0.6, 2 * (bridge.state?.exposureDuration ?? 0) + 0.3))
        guard let rb = await readback(id) else {
            failed.append(id)
            log("step \(id) FAIL – no readback from the camera within 5 s (answer was: \(answer))")
            return
        }
        let problems = expect(answer, rb, rb.appState)
        if problems.isEmpty {
            passed += 1
            log("step \(id) PASS – answer: \(answer); camera: zoom \(String(format: "%.2f", rb.zoom)), focus \(rb.focus) lens \(String(format: "%.3f", rb.lens)), exposure \(rb.exposure) bias \(String(format: "%+.1f", rb.bias))")
        } else {
            failed.append(id)
            log("step \(id) FAIL – " + problems.joined(separator: "; ") + " (answer: \(answer))")
        }
    }

    private func skip(_ name: String, _ why: String) {
        number += 1
        let id = String(format: "%@%02d-%@", prefix, number, name)
        skipped.append(id)
        log("step \(id) SKIP – \(why)")
    }

    // MARK: Checks

    private static func check(_ ok: Bool, _ what: @autoclosure () -> String) -> [String] { ok ? [] : [what()] }

    private static func near(_ what: String, _ expected: Double, _ actual: Double, _ tol: Double) -> [String] {
        check(abs(expected - actual) <= tol, String(format: "%@: expected %.3f, camera has %.3f", what, expected, actual))
    }

    // MARK: The sweep

    func run() async {
        guard let initial = try? await bridge.ready(timeout: 15) else {
            log("FAIL – no camera to test (\(bridge.connection))")
            log("RESULT FAIL")
            return
        }
        log("start on the \(bridge.phone); step IDs \(prefix)NN-name, readback by the camera phone; initial: \(AssistantActions.settingsText(initial))")
        if Self.preflightRun {
            await preflightSteps(initial)
        } else {
            await mainSteps(initial)
        }
        await putBack(initial)
        let total = passed + failed.count
        log("summary: \(total) steps, \(passed) PASS, \(failed.count) FAIL, \(skipped.count) SKIP" +
            (failed.isEmpty ? "" : "; failed: " + failed.joined(separator: ", ")) +
            (skipped.isEmpty ? "" : "; skipped: " + skipped.joined(separator: ", ")))
        log(failed.isEmpty ? "RESULT PASS" : "RESULT FAIL")
        bridge.send(.controlsTestStep(id: "\(prefix)-end", check: false))
    }

    private let accept: (String) async throws -> Void = { question in
        CaptureDiagnostics.mark("assistant sweep: preflight question \"\(question)\" answered Start anyway")
    }

    private func mainSteps(_ initial: RemoteState) async {
        // Read-only status first: must name battery, heat, storage, connection and settings.
        await step("status", AssistantActions.status) { a, _, cam in
            ["Battery", "Temperature", "Storage", "Mode"].flatMap { word in
                Self.check(a.contains(word) || (word == "Temperature" && a.contains("Heat")) || (word == "Storage" && a.contains("Storage")),
                           "status answer lacks \(word)")
            } + Self.check(cam != nil, "no app state in the readback")
        }

        // Mode: each (Lucky since build 5), then Single.
        for mode in [CaptureMode.burst, .stack, .video, .lucky, .single] {
            await step("mode-\(mode.rawValue.lowercased())", { try await AssistantActions.setMode(mode) }) { a, _, cam in
                Self.check(cam?.captureMode == mode, "mode: expected \(mode.rawValue), camera has \(cam?.captureMode.rawValue ?? "?")")
                + Self.check(a.contains(mode.rawValue), "answer doesn't name \(mode.rawValue)")
            }
        }

        // Lucky target (build 5): each, checked against the camera's readback; the found one is put back at the end.
        if initial.luckyTarget != nil {
            for target in [LuckyImaging.Target.planet, .moon] {
                await step("lucky-\(target.rawValue.lowercased())", { try await AssistantActions.setLuckyTarget(target) }) { a, _, cam in
                    Self.check(cam?.luckyTarget == target, "Lucky target: expected \(target.rawValue), camera has \(cam?.luckyTarget?.rawValue ?? "?")")
                    + Self.check(a.contains(target.spoken), "answer doesn't name \(target.spoken)")
                }
            }
        }

        // Zoom: a value, past the most (clamped and said so), back to 1×.
        await step("zoom-2", { try await AssistantActions.setZoom(2) }) { _, rb, cam in
            Self.near("camera zoom", 2, rb.zoom, 0.05) + Self.near("app zoom", 2, cam?.zoom ?? 0, 0.05)
        }
        let maxZoom = bridge.state?.maxZoom ?? initial.maxZoom
        await step("zoom-over-max", { try await AssistantActions.setZoom(maxZoom + 5) }) { a, rb, _ in
            Self.near("camera zoom (clamped)", maxZoom, rb.zoom, 0.1) + Self.check(a.contains("the most"), "answer doesn't say the zoom was limited")
        }
        await step("zoom-1", { try await AssistantActions.setZoom(1) }) { _, rb, _ in Self.near("camera zoom", 1, rb.zoom, 0.05) }

        // Focus: infinity, AF centre, auto.
        await step("focus-infinity", { try await AssistantActions.setFocus(.infinity) }) { _, rb, cam in
            Self.check(rb.focus == "locked", "focus: expected locked, camera has \(rb.focus)")
            + Self.check(rb.lens >= 0.97, String(format: "lens: expected ≥ 0.97, camera has %.3f", rb.lens))
            + Self.check(cam?.isFocusLocked == true, "app doesn't show focus locked")
        }
        await step("focus-centre", { try await AssistantActions.setFocus(.centre) }) { _, rb, _ in
            Self.check(rb.focus == "locked", "focus: expected locked after AF centre, camera has \(rb.focus)")
        }
        await step("focus-auto", { try await AssistantActions.setFocus(.auto) }) { _, rb, cam in
            Self.check(rb.focus == "auto", "focus: expected auto, camera has \(rb.focus)")
            + Self.check(cam?.isFocusLocked == false, "app still shows focus locked")
        }

        // Exposure: +1, −0.5, auto (EV 0).
        for ev in [1.0, -0.5] {
            await step(String(format: "ev%+.1f", ev), { try await AssistantActions.setExposureCompensation(ev) }) { _, rb, cam in
                Self.near("camera bias", ev, Double(rb.bias), 0.05)
                + Self.check(rb.exposure != "manual", "camera exposure is manual")
                + Self.check(cam?.isManualExposure == false, "app shows manual exposure")
            }
        }
        await step("exposure-auto", AssistantActions.setAutoExposure) { _, rb, _ in
            Self.near("camera bias", 0, Double(rb.bias), 0.05) + Self.check(rb.exposure == "auto", "camera exposure: expected auto, has \(rb.exposure)")
        }

        // Motion trigger on and off.
        await step("trigger-arm", { try await AssistantActions.setArmed(true) }) { _, _, cam in
            Self.check(cam?.isArmed == true, "app doesn't show the trigger armed")
        }
        await step("trigger-disarm", { try await AssistantActions.setArmed(false) }) { _, _, cam in
            Self.check(cam?.isArmed == false, "app still shows the trigger armed")
        }

        // Repeat: start with a 10 s timer and stop before the first shot (no photo).
        await step("repeat-start", { try await AssistantActions.startRepeat(.seconds(10), confirm: self.accept) }) { _, _, cam in
            Self.check(cam?.isRepeating == true, "app doesn't show Repeat running")
        }
        await step("repeat-stop", AssistantActions.stopRepeat) { _, _, cam in
            Self.check(cam?.isRepeating == false, "app still shows Repeat running")
        }

        // One photo (Single), counted by the camera.
        let shotsBefore = bridge.state?.shotsTaken
        await step("photo", { try await AssistantActions.takePhoto(.now, confirm: self.accept) }) { _, _, cam in
            guard let before = shotsBefore, let after = cam?.shotsTaken else { return [] }
            return Self.check(after > before, "shots taken: expected more than \(before), camera has \(after)")
        }
        // Wait for the save so the video below isn't refused as busy.
        _ = await bridge.wait(20) { !$0.isBusy }

        // A long photo (Stack after a 5 s timer): Siri gets "started" within answerWithin seconds, not
        // after the whole stack; the follow-up then reports it taken, and the status answer says so.
        _ = try? await AssistantActions.setMode(.stack)
        let longShotsBefore = bridge.state?.shotsTaken
        let followUpsBefore = AssistantFollowUp.shared.finished
        var answeredIn = 0.0
        await step("photo-long-answer", {
            let t = Date()
            let a = try await AssistantActions.takePhoto(.seconds(5), confirm: self.accept)
            answeredIn = Date().timeIntervalSince(t)
            return a
        }) { a, _, _ in
            Self.check(a.contains("I'll let you know"), "answer doesn't say it follows up")
            + Self.check(answeredIn <= AssistantActions.answerWithin + 2, String(format: "answer took %.1f s", answeredIn))
        }
        await step("photo-long-followup", {
            let r = await self.bridge.wait(60) { _ in AssistantFollowUp.shared.finished > followUpsBefore }
            guard r.ok else { throw AssistantError("no follow-up within 60 s") }
            return AssistantFollowUp.shared.last?.result ?? ""
        }) { a, _, cam in
            Self.check(a.contains("Stack taken"), "follow-up says \"\(a)\"")
            + { guard let before = longShotsBefore, let after = cam?.shotsTaken else { return [] }
                return Self.check(after > before, "shots taken: expected more than \(before), camera has \(after)") }()
        }
        await step("status-after-long", AssistantActions.status) { a, _, _ in
            Self.check(a.contains("Last Siri request") && a.contains("Stack taken"), "status doesn't report the follow-up")
        }
        _ = await bridge.wait(30) { !$0.isBusy }
        _ = try? await AssistantActions.setMode(.single)

        // Video: start (switches to Video), a photo is refused while recording, stop.
        await step("video-start", { try await AssistantActions.startVideo(.now, confirm: self.accept) }) { a, _, cam in
            Self.check(cam?.isRecording == true, "app doesn't show recording") + Self.check(cam?.captureMode == .video, "mode isn't Video")
            + Self.check(a.contains("Recording started"), "answer doesn't say recording started")
        }
        await step("photo-while-recording", refusal: true, expectError: "Recording video",
                   { try await AssistantActions.takePhoto(.now, confirm: self.accept) }) { _, _, cam in
            Self.check(cam?.isRecording == true, "recording stopped by a refused photo")
        }
        await sleep(2)
        await step("video-stop", AssistantActions.stopVideo) { _, _, cam in
            Self.check(cam?.isRecording == false, "app still shows recording")
        }
        _ = await bridge.wait(10) { !$0.isBusy }

        // Setups: an unknown name is refused with the saved names; a real one loads.
        await step("config-unknown", refusal: true, expectError: "No configuration called",
                   { try await AssistantActions.loadConfiguration("zz no such configuration zz") }) { _, _, _ in [] }
        // A phone with no saved setups gets a test configuration and framing, deleted again at the
        // end (device test 2026-12-12 01:09: the iPhone 12 had none, so both steps were skipped).
        await makeTestSetupsIfNone()
        let setups = bridge.state?.setups
        if let name = setups?.selectedConfiguration ?? setups?.configurations.first?.name {
            await step("config-load", { try await AssistantActions.loadConfiguration(name) }) { _, _, cam in
                Self.check(cam?.setups?.selectedConfiguration == name, "selected configuration: expected \(name), camera has \(cam?.setups?.selectedConfiguration ?? "none")")
            }
            // Spoken names differ in case and spacing: the same configuration must still be found.
            let spoken = name.uppercased()
            await step("config-load-spoken-case", { try await AssistantActions.loadConfiguration(spoken) }) { _, _, cam in
                Self.check(cam?.setups?.selectedConfiguration == name, "\"\(spoken)\" didn't load \(name)")
            }
        } else {
            skip("config-load", "no saved configuration on the camera phone")
        }
        if let framing = setups?.selectedFraming ?? setups?.framings.first?.name {
            await step("framing-select", { try await AssistantActions.selectFraming(framing) }) { _, _, cam in
                Self.check(cam?.setups?.selectedFraming == framing, "selected framing: expected \(framing), camera has \(cam?.setups?.selectedFraming ?? "none")")
            }
        } else {
            skip("framing-select", "no saved framing on the camera phone")
        }
    }

    /// With a red warning faked on the camera phone: each start asks the shutter's question, and
    /// Cancel starts nothing.
    private func preflightSteps(_ initial: RemoteState) async {
        let blocking = initial.warnings.first { $0.level == .red && DeviceWarning.preflightKinds.contains($0.id) }
        guard blocking != nil else {
            skip("preflight", "no red heat, battery or storage warning (launch the camera phone with -diagFakeThermal critical)")
            return
        }
        var asked: [String] = []
        let cancel: (String) async throws -> Void = { question in
            asked.append(question)
            CaptureDiagnostics.mark("assistant sweep: preflight question \"\(question)\" answered Cancel")
            throw AssistantError("cancelled at the preflight question")
        }
        _ = try? await AssistantActions.setMode(.stack)
        let shotsBefore = bridge.state?.shotsTaken
        await step("preflight-stack-photo", refusal: true, expectError: "cancelled",
                   { try await AssistantActions.takePhoto(.now, confirm: cancel) }) { _, _, cam in
            Self.check(asked.count == 1, "the preflight question wasn't asked")
            + Self.check(cam?.shotsTaken == shotsBefore && cam?.isBusy == false, "a photo was started")
        }
        await step("preflight-video", refusal: true, expectError: "cancelled",
                   { try await AssistantActions.startVideo(.now, confirm: cancel) }) { _, _, cam in
            Self.check(asked.count == 2, "the preflight question wasn't asked")
            + Self.check(cam?.isRecording == false, "recording started")
        }
        await step("preflight-repeat", refusal: true, expectError: "cancelled",
                   { try await AssistantActions.startRepeat(.now, confirm: cancel) }) { _, _, cam in
            Self.check(asked.count == 3, "the preflight question wasn't asked")
            + Self.check(cam?.isRepeating == false, "Repeat started")
        }
        // A Single photo is not a long capture: no question, as with the shutter button.
        _ = try? await AssistantActions.setMode(.single)
        await step("preflight-single-no-question", { try await AssistantActions.takePhoto(.now, confirm: cancel) }) { _, _, _ in
            Self.check(asked.count == 3, "a question was asked for a Single photo")
        }
    }

    static let testConfiguration = "Siri test"
    static let testFraming = "Siri test framing"
    private var createdConfiguration = false
    private var createdFraming = false

    /// Diagnostics only: a configuration (the current settings) and a framing linked to it, when the
    /// camera phone has none. Made with the Setups commands directly (no assistant action saves or
    /// deletes setups); removed in putBack.
    private func makeTestSetupsIfNone() async {
        guard let setups = bridge.state?.setups else { return }
        if setups.configurations.isEmpty {
            bridge.send(.setups(.saveConfigurationAsNew(name: Self.testConfiguration)))
            createdConfiguration = await bridge.wait(3) { $0.setups?.hasConfiguration(Self.testConfiguration) == true }.ok
            log("test configuration \"\(Self.testConfiguration)\" \(createdConfiguration ? "made" : "NOT made")")
        }
        if setups.framings.isEmpty, let config = bridge.state?.setups?.configurations.first?.name {
            bridge.send(.setups(.saveFraming(original: nil, framing: Framing(name: Self.testFraming, configuration: config))))
            createdFraming = await bridge.wait(3) { $0.setups?.framings.contains { $0.name == Self.testFraming } == true }.ok
            log("test framing \"\(Self.testFraming)\" \(createdFraming ? "made" : "NOT made")")
        }
    }

    /// The settings the sweep changed, back as found (the user's saved settings are also restored
    /// by the device scripts' settings backup).
    private func putBack(_ initial: RemoteState) async {
        _ = await bridge.wait(15) { !$0.isBusy && !$0.isRecording && !$0.isRepeating }
        if createdFraming {
            bridge.send(.setups(.deleteFraming(name: Self.testFraming)))
            let gone = await bridge.wait(3) { $0.setups?.framings.contains { $0.name == Self.testFraming } == false }.ok
            log("test framing \(gone ? "deleted" : "NOT deleted")")
        }
        if createdConfiguration {
            bridge.send(.setups(.deleteConfiguration(name: Self.testConfiguration)))
            let gone = await bridge.wait(3) { $0.setups?.hasConfiguration(Self.testConfiguration) == false }.ok
            log("test configuration \(gone ? "deleted" : "NOT deleted")")
        }
        log("putting back: \(AssistantActions.settingsText(initial))")
        bridge.send(.setArmed(false))
        bridge.send(.setMotionTrigger(initial.motionTrigger))
        bridge.send(.setCaptureMode(initial.captureMode))
        if let target = initial.luckyTarget { bridge.send(.setLuckyTarget(target)) }
        bridge.send(.setZoom(initial.zoom))
        if initial.isManualExposure {
            bridge.send(.setManualExposure(duration: initial.exposureDuration, iso: initial.iso))
        } else {
            bridge.send(.autoExposure)
            bridge.send(.setExposureBias(initial.exposureBias))
        }
        if initial.isFocusLocked {
            bridge.send(.setLensPosition(initial.lensPosition))
        } else {
            bridge.send(.unlock)
        }
        await sleep(1.5)
        if let now = bridge.state { log("after putting back: \(AssistantActions.settingsText(now))") }
    }
}
