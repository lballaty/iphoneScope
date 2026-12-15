//
// File: DigiScope/AssistantBridge.swift
// Description: The phone side of the assistant handlers (AssistantControl.swift, which is UIKit-free and also
//              compiled into the Mac connector). AssistantBridge is where Siri/Shortcuts requests go on a
//              phone: the camera screen's CameraModel, or the camera phone through this remote's link. It
//              waits for a camera (longer on a cold start, with the wait logged), sends commands marked
//              "Siri/Shortcuts" and reads the camera's state. AssistantPlatform gives the handlers this
//              target, the quiet notification for long requests, and the camera's numbers (CameraModel's
//              own constants, so nothing is copied on the phone).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12 (moved out of AssistantControl.swift for the Mac connector)
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 Assist integration): no fixed burst
//               numbers (Build 4 made them settings; the answer reads them from the camera's state)
//

import Foundation
import UIKit
import UserNotifications

/// What the shared handlers use on a phone.
@MainActor
enum AssistantPlatform {
    static var target: any AssistantTarget { AssistantBridge.shared }
    /// "Siri" on the phone screens' notes ("Siri: Zoom 2.0×").
    static let speaker = "Siri"

    static func notify(_ text: String) async -> String {
        await AssistantNotifier.shared.notify(text)
    }
}

/// The camera's numbers the handlers mention, from CameraModel itself.
enum AssistantCamera {
    static let steadyDelay = CameraModel.steadyDelay
    static let stackCount = CameraModel.stackCount
    static let maxPendingSaves = CameraModel.maxPendingSaves
}

/// Quiet notifications for requests answered before they finished. Asked for as provisional (no
/// permission prompt: they arrive quietly in Notification Center, and show as a banner while justScope
/// is open). Nothing is sent off the phone.
@MainActor
final class AssistantNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AssistantNotifier()

    /// Posts the text; returns what happened, for the log.
    func notify(_ text: String) async -> String {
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

/// Where assistant requests go: this phone's camera, or the camera phone through this remote.
@MainActor
final class AssistantBridge: AssistantTarget {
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
        camera?.show(verbatim: text)  // The assistant's own English text (assistant texts are not translated yet)
    }
}
