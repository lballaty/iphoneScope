//
// File: DigiScope/AssistantControl.swift
// Description: The assistant side of the command layer (build 5, AI assistants phase 1). Siri, Shortcuts
//              and Spotlight act through App Intents (AssistantIntents.swift); each intent calls one
//              handler here. A handler checks the camera's state, sends ordinary RemoteCommands (on the
//              camera phone straight to CameraModel.handle, on a remote over the link), waits until the
//              camera's state shows the change, and answers with what changed ("Zoom 4.0× (was 2.0×)").
//              Nothing here adds camera behaviour: the same commands as the on-screen controls.
//              Every request and its result is logged as asked by "Siri/Shortcuts" (always-on log, with
//              typed names hidden; see AssistantText.swift). No handler deletes anything or sends data off
//              the phones.
//              Cold start: when the request itself opened justScope, the camera gets longer to start (the
//              remote longer to reconnect), and the wait is logged. Long actions (a timer, Steady, a stack):
//              the answer comes within a few seconds ("started; I'll let you know"), and AssistantFollowUp
//              watches on, logs the outcome, posts a quiet notification and keeps it for the status answer.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-11
// Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-assist): cold start, long actions, typed names hidden in the log
//

import Foundation
import UIKit
import UserNotifications

/// A request the camera can't carry out, with the reason in the user's words.
struct AssistantError: Error, LocalizedError, CustomStringConvertible {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
    var description: String { message }
}

/// When the shutter fires: the same choices as the timer button.
enum AssistantDelay: Equatable {
    case now
    case whenSteady
    case seconds(Int)

    var shutterDelay: Int {
        switch self {
        case .now: return 0
        case .whenSteady: return CameraModel.steadyDelay
        case .seconds(let s): return max(0, s)
        }
    }

    var spoken: String {
        switch self {
        case .now: return "now"
        case .whenSteady: return "when steady"
        case .seconds(let s): return "after \(s) s"
        }
    }

    /// Longest wait before the picture is taken (a Steady wait gives up after 15 s).
    var maxWait: Double {
        switch self {
        case .now: return 0
        case .whenSteady: return 15
        case .seconds(let s): return Double(s)
        }
    }
}

/// Focus choices offered to assistants: the panel's Auto, AF centre and ∞ buttons.
enum AssistantFocus: String, CaseIterable {
    case auto
    case centre
    case infinity
}

/// Where assistant requests go: this phone's camera, or the camera phone through this remote.
@MainActor
final class AssistantBridge {
    static let shared = AssistantBridge()

    /// The source written in the logs for every assistant request.
    static let source = AssistantText.source

    /// How long a request waits for a camera: the app was already open; the request opened it on the
    /// camera phone (the camera starts in 1–3 s); or on a remote (it must also find and join the
    /// camera phone: 1–12 s on 2026-12-12, a silent nearby camera costing ~10 s).
    static let warmTimeout = 8.0
    static let coldCameraTimeout = 15.0
    static let coldRemoteTimeout = 25.0
    /// A request this soon after the process started counts as a cold start.
    static let coldStartWindow = 30.0

    /// When this app process started (kernel's record), to tell a cold start from an open app.
    static let processStart: Date = {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return Date() }
        let t = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000)
    }()

    private weak var camera: CameraModel?
    private weak var cameraLink: RemoteLink?
    private weak var remoteLink: RemoteLink?

    /// The camera screen is showing (camera phone).
    func attachCamera(_ camera: CameraModel, link: RemoteLink) {
        self.camera = camera
        cameraLink = link
        remoteLink = nil
        note("assistant: camera phone ready for Siri/Shortcuts")
        // Siri learns the saved configuration names ("Load <name> in justScope").
        JustScopeShortcuts.updateAppShortcutParameters()
    }

    /// The remote screen is showing (remote phone or iPad).
    func attachRemote(_ link: RemoteLink) {
        remoteLink = link
        camera = nil
        cameraLink = nil
        note("assistant: remote ready for Siri/Shortcuts (requests go to the camera phone over the link)")
    }

    /// A screen closed; only its own registration is removed (the next screen may have registered first).
    func detachCamera(_ camera: CameraModel) {
        if self.camera === camera { self.camera = nil; cameraLink = nil }
    }

    func detachRemote(_ link: RemoteLink) {
        if remoteLink === link { remoteLink = nil }
    }

    /// "camera phone" or "remote", for logs and answers.
    var phone: String {
        if camera != nil { return "camera phone" }
        if remoteLink != nil { return "remote" }
        return "no screen"
    }

    /// The camera's state as this phone has it now (nil: no camera available).
    var state: RemoteState? {
        if let camera {
            if case .running = camera.status { return camera.snapshot }
            return nil
        }
        if let remoteLink, remoteLink.connectedPeer != nil { return remoteLink.remoteState }
        return nil
    }

    /// The camera's latest readback (controls-test step check) as this phone has it (assistant sweep).
    var readback: ControlsReadback? {
        if let camera { return camera.controlsReadback }
        return remoteLink?.remoteState?.controlsReadback
    }

    /// Connection in words, for the status answer.
    var connection: String {
        if camera != nil {
            if let peer = cameraLink?.connectedPeer { return "remote \(peer) connected" }
            return "no remote connected"
        }
        if let remoteLink {
            if let peer = remoteLink.connectedPeer { return "connected to camera phone \(peer)" }
            if let busy = remoteLink.cameraBusyWith { return "camera phone is connected to another remote (\(busy))" }
            return "not connected to a camera phone"
        }
        return "justScope screen not open"
    }

    /// Carries out a command as the on-screen control would, marked as asked by Siri/Shortcuts.
    func send(_ command: RemoteCommand) {
        if let camera {
            camera.handle(command, from: Self.source)
        } else if let remoteLink {
            remoteLink.send(command, source: "\(Self.source) on the remote")
        }
    }

    /// Waits for a camera: the app may just have been opened by the request (the camera takes a
    /// moment to start, the remote a moment to reconnect).
    func ready(timeout asked: Double? = nil) async throws -> RemoteState {
        let start = Date()
        let appAge = start.timeIntervalSince(Self.processStart)
        // Cold start: the request opened justScope (the process is young, or no screen has shown yet).
        let cold = appAge < Self.coldStartWindow || (camera == nil && remoteLink == nil)
        let isRemote = remoteLink != nil || (camera == nil && (DeviceKind.isPad || UserDefaults.standard.bool(forKey: "isRemoteMode")))
        let timeout = asked ?? (cold ? (isRemote ? Self.coldRemoteTimeout : Self.coldCameraTimeout) : Self.warmTimeout)
        if let s = state {
            if cold { note(String(format: "assistant: cold start: camera ready at once (app started %.1f s before the request)", appAge)) }
            return s
        }
        while Date().timeIntervalSince(start) < timeout {
            if let s = state {
                note(String(format: "assistant: camera ready after %.1f s (%@; app started %.1f s before the request; on the %@)",
                            Date().timeIntervalSince(start), cold ? "cold start" : "app was open", appAge, phone))
                return s
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        note(String(format: "assistant: camera NOT ready after %.0f s (%@; app started %.1f s before the request; %@)",
                    timeout, cold ? "cold start" : "app was open", appAge, connection))
        if let camera {
            switch camera.status {
            case .denied: throw AssistantError("Camera access is off. Turn it on in Settings → justScope.")
            case .failed(let text): throw AssistantError("The camera isn't working: \(text)")
            default: throw AssistantError("The camera didn't start within \(Int(timeout)) seconds.")
            }
        }
        if remoteLink != nil { throw AssistantError("This remote isn't connected to a camera phone (\(connection)).") }
        throw AssistantError("Open justScope first: the camera or remote screen must be showing.")
    }

    /// Polls the camera's state until `done` holds or the time is up; returns the last state seen.
    func wait(_ timeout: Double, until done: (RemoteState) -> Bool) async -> (ok: Bool, state: RemoteState?) {
        let start = Date()
        var last = state
        repeat {
            if let s = state {
                last = s
                if done(s) { return (true, s) }
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        } while Date().timeIntervalSince(start) < timeout
        return (false, last)
    }

    /// One log line: always in the always-on log (typed names in curly quotes are hidden there, see
    /// AssistantText), and in the test-mode log when diagnostics are on.
    func note(_ text: String) {
        CaptureDiagnostics.mark(text)
    }

    /// Shows a short note on this phone's screen (camera phone: also mirrored to its remote).
    func showOnScreen(_ text: String) {
        camera?.show(text)
    }
}

/// The handlers behind every App Intent (and the in-app assistant sweep). Each returns what changed,
/// in words, or throws an AssistantError saying why nothing changed.
/// Long requests answered before they finished: watches the camera until done, then logs the outcome
/// with its time, posts a quiet notification and keeps it for the status answer. Notifications are
/// asked for as provisional (no permission prompt: they arrive quietly in Notification Center, and
/// show as a banner while justScope is open). Nothing is sent off the phone.
@MainActor
final class AssistantFollowUp: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AssistantFollowUp()

    struct Entry {
        var request: String
        var result: String
        var at: Date
    }

    /// A request still being watched, and the last request's outcome (this launch only).
    private(set) var pending: (request: String, since: Date)?
    private(set) var last: Entry?
    /// Follow-ups finished in this launch (the assistant sweep waits on it).
    private(set) var finished = 0

    private var bridge: AssistantBridge { .shared }

    func record(_ request: String, _ result: String) {
        last = Entry(request: request, result: result, at: Date())
    }

    func watch(request: String, timeout: Double, done: @escaping (RemoteState) -> Bool, success: String, failure: String) {
        let since = Date()
        pending = (request, since)
        bridge.note(String(format: "assistant: %@ answered before it finished; following up (up to %.0f s)", request, timeout))
        Task { @MainActor in
            let r = await self.bridge.wait(timeout, until: done)
            let text = r.ok ? success : failure
            let seconds = Date().timeIntervalSince(since)
            if self.pending?.since == since { self.pending = nil }
            self.last = Entry(request: request, result: text, at: Date())
            self.finished += 1
            let sent = await self.notify(text)
            self.bridge.note(String(format: "assistant: %@ follow-up after %.1f s: %@ (notification %@)",
                                    request, seconds, text, sent))
            self.bridge.showOnScreen("Siri: \(text)")
        }
    }

    /// "In progress: …" or "Last Siri request: … (2 min ago)", for the status answer.
    func statusText(now: Date = Date()) -> String? {
        if let p = pending {
            return "In progress: \(p.request), asked \(RepeatSettings.clock(Int(now.timeIntervalSince(p.since)))) ago."
        }
        guard let l = last else { return nil }
        let ago = Int(now.timeIntervalSince(l.at))
        return "Last Siri request: \(l.request) – \(l.result) (\(ago < 60 ? "\(ago) s" : "\(ago / 60) min") ago)."
    }

    /// Posts the outcome as a quiet notification; returns what happened, for the log.
    private func notify(_ text: String) async -> String {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .provisional])) ?? false
        let settings = await center.notificationSettings()
        guard granted || settings.authorizationStatus == .provisional || settings.authorizationStatus == .authorized else {
            return "not allowed (\(settings.authorizationStatus.rawValue))"
        }
        let content = UNMutableNotificationContent()
        content.title = "justScope"
        content.body = text
        do {
            try await center.add(UNNotificationRequest(identifier: "assistant-\(UUID().uuidString)", content: content, trigger: nil))
            return settings.authorizationStatus == .provisional ? "sent quietly" : "sent"
        } catch {
            return "failed: \(error.localizedDescription)"
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}

@MainActor
enum AssistantActions {
    private static var bridge: AssistantBridge { .shared }

    /// Runs one request with its log lines: asked, then the answer or the reason it failed.
    static func run(_ name: String, _ detail: String = "", _ body: () async throws -> String) async throws -> String {
        let asked = AssistantText.request(name, detail)
        bridge.note(AssistantText.askedLine(asked, phone: bridge.phone))
        do {
            let answer = try await body()
            bridge.note(AssistantText.doneLine(asked, answer: answer))
            if name != "status" { AssistantFollowUp.shared.record(asked, answer) }
            bridge.showOnScreen("Siri: \(answer)")
            return answer
        } catch {
            let reason = (error as? AssistantError)?.message ?? error.localizedDescription
            bridge.note(AssistantText.notDoneLine(asked, reason: reason))
            throw error
        }
    }

    // MARK: Status

    static func status() async throws -> String {
        try await run("status") {
            let s = try await bridge.ready()
            let text = statusText(s, connection: bridge.connection)
            if let follow = AssistantFollowUp.shared.statusText() { return text + " " + follow }
            return text
        }
    }

    /// The status answer: battery, heat, storage, connection, then the current settings.
    nonisolated static func statusText(_ s: RemoteState, connection: String) -> String {
        var parts: [String] = []
        parts.append("Battery \(s.batteryPercent.map { "\($0)%" } ?? "unknown")")
        let hot = s.warnings.first { $0.id == "thermal" }
        parts.append(hot.map { "Heat: \($0.text)" } ?? "Temperature normal")
        let storage = s.warnings.first { $0.id == "storage" }
        parts.append(storage.map { "Storage: \($0.text)" } ?? "Storage OK")
        parts.append(connection.prefix(1).uppercased() + connection.dropFirst())
        parts.append(settingsText(s))
        let activity = activityText(s)
        if !activity.isEmpty { parts.append(activity) }
        let others = s.warnings.filter { $0.id != "thermal" && $0.id != "storage" && $0.id != "battery" }
        if !others.isEmpty { parts.append("Warnings: " + others.map(\.text).joined(separator: "; ")) }
        return parts.joined(separator: ". ") + "."
    }

    nonisolated static func settingsText(_ s: RemoteState) -> String {
        var parts = ["Mode \(s.captureMode.rawValue)", String(format: "zoom %.1f×", s.zoom)]
        parts.append(s.isFocusLocked ? (s.lensPosition >= 0.99 ? "focus at infinity" : String(format: "focus locked (lens %.2f)", s.lensPosition))
                                     : "focus auto")
        if s.isManualExposure {
            parts.append("exposure manual \(shutterText(s.exposureDuration)) ISO \(Int(s.iso))")
        } else {
            parts.append(String(format: "exposure auto EV %+.1f%@", s.exposureBias, s.isExposureLocked ? " (locked)" : ""))
        }
        parts.append("white balance \(s.whiteBalance.rawValue.lowercased())")
        parts.append(s.isArmed ? "motion trigger armed (\(s.motionTrigger.rawValue))" : "motion trigger off")
        parts.append(s.repeatSettings.enabled ? "Repeat on, every \(s.repeatSettings.interval) s" : "Repeat off")
        if let config = s.setups?.selectedConfiguration {
            parts.append("configuration \(AssistantText.name(config))\(s.setups?.configurationChanged == true ? " (changed since loaded)" : "")")
        }
        if let framing = s.setups?.selectedFraming { parts.append("framing \(AssistantText.name(framing))") }
        return parts.joined(separator: ", ")
    }

    nonisolated static func activityText(_ s: RemoteState) -> String {
        if s.isRecording { return "Recording video, \(RepeatSettings.clock(s.recordingSeconds))" }
        if let text = s.repeatStatusText { return text }
        if s.countdown != nil { return "Timer counting down" }
        if s.isWaitingForSteady { return "Waiting for the phone to be steady" }
        if s.isCapturing { return "Taking a photo" }
        return ""
    }

    nonisolated static func shutterText(_ d: Double) -> String {
        d >= 1 ? String(format: "%.1f s", d) : String(format: "1/%.0f s", 1 / max(d, 1e-6))
    }

    // MARK: Shutter, video, Repeat

    /// Takes a photo in the current mode (Single, Burst or Stack), like the shutter button.
    /// `confirm` is asked the shutter's own preflight question (hot, battery, storage) and throws to cancel.
    static func takePhoto(_ delay: AssistantDelay, confirm: (String) async throws -> Void) async throws -> String {
        try await run("take photo", delay.spoken) {
            let s = try await bridge.ready()
            if s.isRecording { throw AssistantError("Recording video – say “Stop video” first.") }
            if s.isRepeating { throw AssistantError("Repeat is running – say “Stop Repeat” first.") }
            if s.captureMode == .video {
                throw AssistantError("The camera is in Video mode. Say “Start video”, or set the mode to Single first.")
            }
            if s.isBusy || (s.pendingSaves ?? 0) >= CameraModel.maxPendingSaves {
                throw AssistantError("The camera is busy (\(activityText(s).isEmpty ? "saving photos" : activityText(s))). Try again in a moment.")
            }
            let command = RemoteCommand.shutter(delay: delay.shutterDelay)
            if let question = s.preflightQuestion(for: command) {
                bridge.note("assistant: take photo preflight asked: \(question)")
                try await confirm(question)
                bridge.note("assistant: take photo preflight: started anyway")
            }
            let tracker = ShotTracker(before: s.shotsTaken)
            let taken: String
            switch s.captureMode {
            case .burst: taken = "Burst taken (\(CameraModel.burstCount) shots, the sharpest \(CameraModel.burstKeep) kept); saving."
            case .stack: taken = "Stack taken (\(CameraModel.stackCount) frames combined into one photo); saving."
            default: taken = "Photo taken\(s.rawEnabled ? " with RAW" : ""); saving."
            }
            bridge.send(command)
            // Siri is not held for a long photo (timer, Steady, a stack): after answerWithin seconds the
            // answer is "started", and the follow-up reports the outcome.
            let quick = await bridge.wait(answerWithin) { tracker.done($0) }
            if quick.ok { return taken }
            guard let now = quick.state, tracker.started(now) else {
                throw AssistantError("The camera didn't take the photo. \(quick.state?.message ?? "")".trimmingCharacters(in: .whitespaces))
            }
            let what = s.captureMode == .single ? "Photo" : s.captureMode.rawValue
            AssistantFollowUp.shared.watch(request: AssistantText.request("take photo", delay.spoken),
                                           timeout: delay.maxWait + 40, done: { tracker.done($0) },
                                           success: taken, failure: "\(what) not taken: the camera didn't finish it.")
            let when = now.countdown != nil ? " (timer running)" : (now.isWaitingForSteady ? " (waiting until the phone is steady)" : "")
            return "\(what) started\(when). I'll let you know when it's taken – or ask “justScope status”."
        }
    }

    /// How long a request may hold Siri before answering "started" (long photos).
    static let answerWithin = 5.0

    /// Whether the photo asked for has been taken: the camera's shot count went up (an older camera
    /// build has none: busy, then not busy).
    final class ShotTracker {
        let before: Int?
        private var sawBusy = false
        init(before: Int?) { self.before = before }

        func done(_ s: RemoteState) -> Bool {
            if let before, let after = s.shotsTaken { return after > before }
            if s.isBusy { sawBusy = true }
            return sawBusy && !s.isBusy
        }

        /// The camera is on it (timer, Steady wait, frames being taken or saved).
        func started(_ s: RemoteState) -> Bool {
            s.isBusy || s.countdown != nil || s.isWaitingForSteady || sawBusy
        }
    }

    static func startVideo(_ delay: AssistantDelay, confirm: (String) async throws -> Void) async throws -> String {
        try await run("start video", delay.spoken) {
            var s = try await bridge.ready()
            if s.isRecording { return "Already recording (\(RepeatSettings.clock(s.recordingSeconds)))." }
            if s.isRepeating { throw AssistantError("Repeat is running – say “Stop Repeat” first.") }
            if s.isBusy { throw AssistantError("The camera is busy (\(activityText(s))). Try again in a moment.") }
            let command = RemoteCommand.record(start: true, delay: delay.shutterDelay)
            if let question = s.preflightQuestion(for: command) {
                bridge.note("assistant: start video preflight asked: \(question)")
                try await confirm(question)
                bridge.note("assistant: start video preflight: started anyway")
            }
            var changed: [String] = []
            if s.captureMode != .video {
                let was = s.captureMode
                bridge.send(.setCaptureMode(.video))
                let r = await bridge.wait(3) { $0.captureMode == .video }
                guard r.ok, let now = r.state else { throw AssistantError("The camera didn't switch to Video mode.") }
                s = now
                changed.append("Mode set to Video (was \(was.rawValue))")
            }
            bridge.send(command)
            let r = await bridge.wait(delay.maxWait + 6) { $0.isRecording }
            guard r.ok else {
                throw AssistantError("Recording didn't start. \(r.state?.message ?? "")".trimmingCharacters(in: .whitespaces))
            }
            changed.append("Recording started")
            return changed.joined(separator: ". ") + "."
        }
    }

    static func stopVideo() async throws -> String {
        try await run("stop video") {
            let s = try await bridge.ready()
            guard s.isRecording else { return "Not recording – nothing to stop." }
            let length = s.recordingSeconds
            bridge.send(.record(start: false, delay: 0))
            let r = await bridge.wait(5) { !$0.isRecording }
            guard r.ok else { throw AssistantError("Recording didn't stop.") }
            return "Recording stopped after \(RepeatSettings.clock(max(length, r.state?.recordingSeconds ?? 0))); saving the video."
        }
    }

    static func startRepeat(_ delay: AssistantDelay, confirm: (String) async throws -> Void) async throws -> String {
        try await run("start Repeat", delay.spoken) {
            let s = try await bridge.ready()
            if s.isRepeating { return "Repeat is already running (\(s.repeatStatusText ?? "")).".replacingOccurrences(of: " ()", with: "") }
            if s.isRecording { throw AssistantError("Recording video – say “Stop video” first.") }
            if s.captureMode == .video { throw AssistantError("Repeat isn't available in Video mode. Set the mode to Single, Burst or Stack first.") }
            if s.isBusy { throw AssistantError("The camera is busy (\(activityText(s))). Try again in a moment.") }
            let command = RemoteCommand.repeatRun(start: true, delay: delay.shutterDelay)
            if let question = s.preflightQuestion(for: command) {
                bridge.note("assistant: start Repeat preflight asked: \(question)")
                try await confirm(question)
                bridge.note("assistant: start Repeat preflight: started anyway")
            }
            bridge.send(command)
            let r = await bridge.wait(3) { $0.isRepeating }
            guard r.ok else { throw AssistantError("Repeat didn't start. \(r.state?.message ?? "")".trimmingCharacters(in: .whitespaces)) }
            let rs = s.repeatSettings.clamped
            let limits = [rs.limitCount ? "\(rs.count) photos" : nil, rs.limitTime ? "\(rs.minutes) min" : nil]
                .compactMap { $0 }.joined(separator: " or ")
            var answer = "Repeat started: \(s.captureMode.rawValue) every \(rs.interval) s"
            if !limits.isEmpty { answer += ", stops after \(limits)" }
            if s.isArmed { answer += ". Motion trigger switched off" }
            return answer + "."
        }
    }

    static func stopRepeat() async throws -> String {
        try await run("stop Repeat") {
            let s = try await bridge.ready()
            guard s.isRepeating else { return "Repeat isn't running – nothing to stop." }
            let shots = s.repeatShots
            bridge.send(.repeatRun(start: false, delay: 0))
            let r = await bridge.wait(8) { !$0.isRepeating }
            guard r.ok else { return "Stopping Repeat after the photo in progress (\(shots) taken so far)." }
            return "Repeat stopped after \(r.state?.repeatShots ?? shots) photos."
        }
    }

    // MARK: Settings

    static func setMode(_ mode: CaptureMode) async throws -> String {
        try await run("set mode", mode.rawValue) {
            let s = try await bridge.ready()
            if s.captureMode == mode { return "Mode is already \(mode.rawValue)." }
            if s.isRecording || s.isRepeating {
                throw AssistantError("Not while \(s.isRecording ? "recording" : "Repeat is running") – stop it first.")
            }
            bridge.send(.setCaptureMode(mode))
            let r = await bridge.wait(3) { $0.captureMode == mode }
            guard r.ok else { throw AssistantError("The camera didn't change mode (still \(r.state?.captureMode.rawValue ?? "?")).") }
            return "Mode set to \(mode.rawValue) (was \(s.captureMode.rawValue))."
        }
    }

    static func setZoom(_ asked: Double) async throws -> String {
        try await run("set zoom", String(format: "%.2f×", asked)) {
            let s = try await bridge.ready()
            let target = max(1, min(s.maxZoom, asked))
            let note = asked > s.maxZoom ? String(format: " (the most is %.1f×)", s.maxZoom)
                     : (asked < 1 ? " (the least is 1×)" : "")
            if abs(s.zoom - target) < 0.01 { return String(format: "Zoom is already %.1f×%@.", target, note) }
            bridge.send(.setZoom(target))
            let r = await bridge.wait(3) { abs($0.zoom - target) < 0.05 }
            guard r.ok else { throw AssistantError(String(format: "The zoom didn't change (still %.1f×).", r.state?.zoom ?? s.zoom)) }
            return String(format: "Zoom %.1f× (was %.1f×)%@.", target, s.zoom, note)
        }
    }

    static func setFocus(_ focus: AssistantFocus) async throws -> String {
        try await run("set focus", focus.rawValue) {
            let s = try await bridge.ready()
            switch focus {
            case .auto:
                bridge.send(.unlock)
                let r = await bridge.wait(3) { !$0.isFocusLocked }
                guard r.ok else { throw AssistantError("Focus didn't go back to auto.") }
                return "Focus and exposure back to auto\(s.isFocusLocked ? String(format: " (focus was locked at lens %.2f)", s.lensPosition) : "")."
            case .centre:
                bridge.send(.focusAndLockCentre)
                // "Locked" follows the camera's focus mode: off while the single autofocus scan runs,
                // on again once it has settled. When focus was already locked (e.g. at infinity), the
                // answer must wait for that off-then-on, not take the old lock as the new one (device
                // test 2026-12-12 01:09, AC10/AR10: answered "locked" at once while the camera was
                // still scanning). The camera recovers a scan that never finishes after 6–12 s.
                var scanSeen = !s.isFocusLocked
                let started = await bridge.wait(3) { !$0.isFocusLocked }
                scanSeen = scanSeen || started.ok
                if !scanSeen {
                    bridge.note("assistant: set focus (centre): no autofocus scan seen within 3 s (focus stayed locked)")
                }
                let r = await bridge.wait(14) { $0.isFocusLocked }
                guard r.ok, let now = r.state else { throw AssistantError("Autofocus on the centre didn't lock.") }
                bridge.note(String(format: "assistant: set focus (centre): scan %@, locked at lens %.3f (was %@ %.3f)",
                                   scanSeen ? "seen" : "not seen", now.lensPosition,
                                   s.isFocusLocked ? "locked" : "auto", s.lensPosition))
                return String(format: "Focused on the centre and locked (lens %.2f).", now.lensPosition)
            case .infinity:
                bridge.send(.focusAtInfinity)
                let r = await bridge.wait(4) { $0.isFocusLocked && $0.lensPosition >= 0.98 }
                guard r.ok else { throw AssistantError(String(format: "Focus didn't reach infinity (lens %.2f).", r.state?.lensPosition ?? -1)) }
                return "Focus set to infinity and locked."
            }
        }
    }

    static func setAutoExposure() async throws -> String {
        try await run("set exposure", "auto, EV 0") {
            let s = try await bridge.ready()
            var changed: [String] = []
            if s.isManualExposure {
                bridge.send(.autoExposure)
                changed.append("manual exposure (\(shutterText(s.exposureDuration)) ISO \(Int(s.iso))) switched to auto")
            }
            if s.isExposureLocked && !s.isManualExposure {
                bridge.send(.toggleExposureLock)
                changed.append("exposure lock released")
            }
            if abs(s.exposureBias) > 0.001 {
                bridge.send(.setExposureBias(0))
                changed.append(String(format: "EV %+.1f set to 0", s.exposureBias))
            }
            if changed.isEmpty { return "Exposure is already auto at EV 0." }
            let r = await bridge.wait(3) { !$0.isManualExposure && !$0.isExposureLocked && abs($0.exposureBias) < 0.001 }
            guard r.ok else { throw AssistantError("Exposure didn't go back to auto at EV 0.") }
            return "Exposure auto: " + changed.joined(separator: ", ") + "."
        }
    }

    static func setExposureCompensation(_ asked: Double) async throws -> String {
        try await run("set exposure", String(format: "EV %+.1f", asked)) {
            let s = try await bridge.ready()
            let ev = Float((max(-3, min(3, asked)) * 10).rounded() / 10)
            var changed: [String] = []
            if s.isManualExposure {
                bridge.send(.autoExposure)
                changed.append("manual exposure switched to auto")
            }
            if abs(s.exposureBias - ev) < 0.001 && changed.isEmpty {
                return String(format: "Exposure compensation is already EV %+.1f.", ev)
            }
            bridge.send(.setExposureBias(ev))
            let r = await bridge.wait(3) { !$0.isManualExposure && abs($0.exposureBias - ev) < 0.001 }
            guard r.ok else { throw AssistantError("Exposure compensation didn't change.") }
            changed.append(String(format: "EV %+.1f (was %+.1f)%@", ev, s.exposureBias, abs(asked) > 3 ? ", the range is −3 to +3" : ""))
            return "Exposure: " + changed.joined(separator: ", ") + "."
        }
    }

    static func setArmed(_ on: Bool) async throws -> String {
        try await run(on ? "arm motion trigger" : "disarm motion trigger") {
            let s = try await bridge.ready()
            if s.isArmed == on { return on ? "The motion trigger is already armed (\(s.motionTrigger.rawValue))." : "The motion trigger is already off." }
            var changed: [String] = []
            if on {
                if s.isRecording { throw AssistantError("Recording video – say “Stop video” first.") }
                if s.motionTrigger == .off {
                    bridge.send(.setMotionTrigger(.medium))
                    changed.append("sensitivity set to Medium")
                }
                if s.isRepeating { changed.append("Repeat stopped") }
            }
            bridge.send(.setArmed(on))
            let r = await bridge.wait(3) { $0.isArmed == on }
            guard r.ok else { throw AssistantError("The motion trigger didn't \(on ? "arm" : "disarm").") }
            let head = on ? "Motion trigger armed: the camera shoots when something moves" : "Motion trigger off"
            return ([head] + changed).joined(separator: "; ") + "."
        }
    }

    // MARK: Setups

    static func loadConfiguration(_ name: String) async throws -> String {
        try await run("load configuration", AssistantText.name(name)) {
            let s = try await bridge.ready()
            guard let setups = s.setups else { throw AssistantError("The camera phone runs an older justScope without saved setups.") }
            guard let match = SetupNames.match(name, in: setups.configurations.map(\.name)) else {
                throw AssistantError("No configuration called \(AssistantText.name(name)). Saved: \(AssistantText.names(setups.configurations.map(\.name))).")
            }
            if s.isRecording || s.isRepeating || s.isBusy {
                throw AssistantError("Not loaded while the camera is busy (\(activityText(s))) – try again after it.")
            }
            bridge.send(.setups(.loadConfiguration(name: match)))
            let r = await bridge.wait(5) { $0.setups?.selectedConfiguration == match && $0.setups?.notice == nil }
            guard r.ok, let now = r.state else {
                throw AssistantError(r.state?.setups?.notice ?? "The configuration “\(match)” wasn't loaded.")
            }
            let summary = now.setups?.configurations.first { $0.name == match }?.summary ?? ""
            return "Configuration “\(match)” loaded\(summary.isEmpty ? "" : ": \(summary)")."
        }
    }

    static func selectFraming(_ name: String) async throws -> String {
        try await run("select framing", AssistantText.name(name)) {
            let s = try await bridge.ready()
            guard let setups = s.setups else { throw AssistantError("The camera phone runs an older justScope without saved setups.") }
            guard let match = SetupNames.match(name, in: setups.framings.map(\.name)) else {
                throw AssistantError("No framing called \(AssistantText.name(name)). Saved: \(AssistantText.names(setups.framings.map(\.name))).")
            }
            let framing = setups.framings.first { $0.name == match }
            if framing?.configuration != nil, s.isRecording || s.isRepeating || s.isBusy {
                throw AssistantError("Not while the camera is busy (\(activityText(s))) – try again after it.")
            }
            bridge.send(.setups(.selectFraming(name: match)))
            let r = await bridge.wait(5) { $0.setups?.selectedFraming == match }
            guard r.ok, let now = r.state else { throw AssistantError("The framing “\(match)” wasn't selected.") }
            guard let config = framing?.configuration else { return "Framing “\(match)” selected (it has no configuration; settings unchanged)." }
            if let notice = now.setups?.notice { return "Framing “\(match)” selected. \(notice)." }
            let loaded = await bridge.wait(4) { $0.setups?.selectedConfiguration == config }
            return loaded.ok ? "Framing “\(match)” selected; its configuration “\(config)” loaded."
                             : "Framing “\(match)” selected; its configuration “\(config)” was not loaded."
        }
    }
}
