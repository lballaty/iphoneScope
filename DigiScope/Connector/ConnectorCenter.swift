//
// File: DigiScope/Connector/ConnectorCenter.swift
// Description: The app's one place for the local connector (Design/Mac-Local-Connector.md §2, §4.2), shared by the
//              connector screen, the approval card and the review screen:
//              - On / off ("connectorEnabled"): OFF until the person turns it on (ConnectorSwitch, operator
//                2026-12-27); on a Mac the app listens on the app-group socket only while on. The state says why it
//                isn't listening (off, not a Mac, no app group in this build, or the socket failed). "connectorUsed"
//                is set when an assistant's request arrives or setup text is copied.
//              - Stop ("connectorStopped"): refuses every call at once (ConnectorPolicy), answers every waiting
//                approval as refused, survives a relaunch, and is undone with Resume. Logged.
//              - The last 20 calls (time, assistant, tool, decision; no photo ids), from ConnectorServer.onCall.
//              - The approval queue (60 s per request; -diagConnectorApprovalSeconds N in tests), shown one at a
//                time by ConnectorApprovalView.
//              - The review screen's hooks: show a photo (open_photo), reload after a change, open this screen.
//              Test switches (UI tests only): -diagConnectorScreen YES opens the screen at launch;
//              -diagConnectorApprovalDemo YES puts two revert_edit requests to the user through the real server.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06)
// Created: 2026-12-15
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               assistants-off-by-default): off until turned on, the start reason logged, use recorded; listening
//               through ConnectorListenGate
//

import Foundation
import Photos
import SwiftUI

/// Why the app is or isn't listening for assistants.
enum ConnectorListenState: Equatable {
    case listening
    case off
    /// iPhone and iPad: assistants connect on a Mac only (v1).
    case notMac
    /// No app-group container: an unsigned build (the App Groups capability comes with signing).
    case noAppGroup
    case failed(String)
}

@MainActor
final class ConnectorCenter: ObservableObject {
    static let shared = ConnectorCenter()

    static let enabledKey = ConnectorSwitch.enabledKey
    static let stoppedKey = "connectorStopped"

    @Published private(set) var enabled: Bool
    @Published private(set) var stopped: Bool
    @Published private(set) var state = ConnectorListenState.notMac
    @Published private(set) var recent: [ConnectorCallRecord] = []
    @Published private(set) var approval: ConnectorApprovalRequest?
    @Published private(set) var approvalWaiting = 0
    @Published private(set) var approvalDeadline: Date?
    /// The connector screen is shown.
    @Published var showScreen = false
    /// A photo the review screen should show (open_photo); the review screen clears it.
    @Published var openPhotoID: String?
    /// Counts changes made by assistants; the review screen reloads when it changes.
    @Published private(set) var libraryChanges = 0
    /// The approval demo's answers (UI tests).
    @Published private(set) var demoResult = ""

    let approvals: ConnectorApprovalQueue
    /// Why Assistants started on or off this launch (logged once at start).
    private let startReason: String
    private var gate: ConnectorListenGate<ConnectorSocketHost>?

    /// Stop as the server reads it, from any thread. Kept here rather than read back from UserDefaults, where a
    /// launch argument for the same key would hide a Stop pressed during that launch.
    nonisolated private static let stopLock = NSLock()
    nonisolated(unsafe) private static var stoppedNow = false
    nonisolated static var isStopped: Bool {
        get { stopLock.lock(); defer { stopLock.unlock() }; return stoppedNow }
        set { stopLock.lock(); stoppedNow = newValue; stopLock.unlock() }
    }
    private var recentCalls = ConnectorRecentCalls()

    private init() {
        let d = UserDefaults.standard
        let start = ConnectorSwitch.initial(d)
        enabled = start.on
        startReason = start.reason
        let wasStopped = d.bool(forKey: Self.stoppedKey)
        stopped = wasStopped
        Self.isStopped = wasStopped
        let seconds = d.double(forKey: "diagConnectorApprovalSeconds")
        approvals = ConnectorApprovalQueue(timeout: seconds > 0 ? seconds : 60, log: { text in
            Task { @MainActor in CaptureDiagnostics.mark(text) }
        })
        approvals.onChange = { [weak self] in
            Task { @MainActor in self?.refreshApproval() }
        }
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    /// Where the helper is inside the app (the signed Mac app; see Design/Mac-Local-Connector.md §2.3).
    var helperPath: String {
        Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/justscope-mcp").path
    }
    var helperInstalled: Bool { FileManager.default.isExecutableFile(atPath: helperPath) }

    func makeServer() -> ConnectorServer {
        let runner = ConnectorReviewRunner(source: ConnectorPhotoKitSource(), appVersion: Self.appVersion,
                                           approver: { [approvals] request in await approvals.ask(request) })
        let server = ConnectorServer(toolSet: ConnectorReviewToolSet(), runner: runner, appVersion: Self.appVersion,
                                     stopped: { ConnectorCenter.isStopped },
                                     log: { text in Task { @MainActor in CaptureDiagnostics.mark(text) } })
        server.onCall = { [weak self] record in
            Task { @MainActor in self?.add(record) }
        }
        return server
    }

    // MARK: Listening

    /// Called once when the review module is the root screen.
    func startIfAvailable() {
        if UserDefaults.standard.bool(forKey: "diagConnectorScreen") { showScreen = true }
        if UserDefaults.standard.bool(forKey: "diagConnectorApprovalDemo") { runApprovalDemo() }
        if stopped { CaptureDiagnostics.mark("connector: assistants stopped (from an earlier run); Resume on the connector screen") }
        if DeviceKind.isMac { CaptureDiagnostics.mark("connector: Assistants \(startReason)") }
        listen()
    }

    private func listen() {
        guard gate?.isListening != true else { return }
        let testPath = UserDefaults.standard.string(forKey: "diagConnectorSocket")
        guard DeviceKind.isMac || testPath != nil else { state = .notMac; return }
        guard enabled else {
            state = .off
            CaptureDiagnostics.mark("connector: off; not listening (no program on this Mac can reach justScope until Assistants is turned on)")
            return
        }
        guard let path = testPath ?? ConnectorSocket.defaultPath() else {
            state = .noAppGroup
            CaptureDiagnostics.mark("connector: not listening: no app-group container for \(ConnectorSocket.appGroup() ?? "no bundle id") (App Groups comes with a signed build)", level: .warning)
            return
        }
        let server = makeServer()
        let g = ConnectorListenGate(makeHost: {
            ConnectorSocketHost(path: path, server: server, log: { text in
                Task { @MainActor in CaptureDiagnostics.mark(text) }
            })
        }, start: { try $0.start() }, stop: { $0.stop() })
        do {
            try g.apply(on: true)
            gate = g
            state = .listening
        } catch {
            state = .failed("\(error)")
            CaptureDiagnostics.mark("connector: not listening: \(error)", level: .error)
        }
    }

    func setEnabled(_ on: Bool, from place: String = "the Assistants switch") {
        guard on != enabled else { return }
        enabled = on
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        CaptureDiagnostics.mark("connector: Assistants turned \(on ? "on" : "off") from \(place)")
        if on {
            listen()
        } else {
            try? gate?.apply(on: false)
            gate = nil
            approvals.stopAll()
            if state == .listening || DeviceKind.isMac { state = .off }
        }
    }

    // MARK: Stop

    func stop() {
        stopped = true
        Self.isStopped = true
        UserDefaults.standard.set(true, forKey: Self.stoppedKey)
        let refused = approvals.stopAll()
        CaptureDiagnostics.mark("connector: Stop pressed: every assistant call refused from now on, \(refused) waiting approval(s) refused; kept after a relaunch")
    }

    func resume() {
        stopped = false
        Self.isStopped = false
        UserDefaults.standard.set(false, forKey: Self.stoppedKey)
        CaptureDiagnostics.mark("connector: Resume pressed: assistant calls allowed again")
    }

    // MARK: Approvals

    func answer(allowed: Bool) {
        guard let r = approval else { return }
        approvals.answer(id: r.id, allowed: allowed)
    }

    private func refreshApproval() {
        approval = approvals.current
        approvalWaiting = approvals.waiting
        approvalDeadline = approvals.currentDeadline
    }

    // MARK: Review screen hooks

    func requestOpen(_ id: String) { openPhotoID = id }
    func libraryChanged() { libraryChanges += 1 }

    func openScreen(from place: String) {
        showScreen = true
        CaptureDiagnostics.mark("connector: screen opened from \(place)")
    }

    private func add(_ record: ConnectorCallRecord) {
        recentCalls.add(record)
        recent = recentCalls.items
        noteUsed("an assistant's request reached the app")
    }

    /// Records that Assistants was set up or used, once (ConnectorSwitch keeps such a person's Assistants on).
    func noteUsed(_ why: String) {
        let d = UserDefaults.standard
        guard !d.bool(forKey: ConnectorSwitch.usedKey) else { return }
        d.set(true, forKey: ConnectorSwitch.usedKey)
        CaptureDiagnostics.mark("connector: Assistants marked as used (\(why))")
    }

    // MARK: UI-test demo

    /// Two revert_edit requests through the real server and queue, on the newest photo (UI tests only).
    private func runApprovalDemo() {
        let server = makeServer()
        Task {
            for _ in 0..<120 {
                let a = PHPhotoLibrary.authorizationStatus(for: .readWrite)
                if a == .authorized || a == .limited { break }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            let session = ConnectorSession()
            let meta: [String: Any] = [ConnectorServer.versionKey: "2026-07-28", ConnectorServer.clientInfoKey: ["name": "claude-ai"]]
            let list = await server.handle(line: ConnectorServer.encode(["jsonrpc": "2.0", "id": 1, "method": "tools/call",
                "params": ["name": "list_recent_photos", "arguments": ["source": "all", "limit": 1], "_meta": meta]]), session: session)
            let photos = ((Self.object(list)["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["photos"] as? [[String: Any]]
            guard let id = photos?.first?["id"] as? String else { demoResult = "demo: no photo"; return }
            async let first = server.handle(line: ConnectorServer.encode(["jsonrpc": "2.0", "id": 2, "method": "tools/call",
                "params": ["name": "revert_edit", "arguments": ["photo": id], "_meta": meta]]), session: session)
            try? await Task.sleep(nanoseconds: 300_000_000)
            async let second = server.handle(line: ConnectorServer.encode(["jsonrpc": "2.0", "id": 3, "method": "tools/call",
                "params": ["name": "revert_edit", "arguments": ["photo": id], "_meta": meta]]), session: ConnectorSession())
            let answers = await [first, second].map { line -> String in
                let o = Self.object(line)
                return ((o["result"] as? [String: Any])?["_meta"] as? [String: Any])?[ConnectorServer.decisionKey] as? String ?? "none"
            }
            demoResult = "demo: " + answers.joined(separator: ", ")
            CaptureDiagnostics.mark("connector approval demo: \(answers.joined(separator: ", "))")
        }
    }

    private static func object(_ line: String?) -> [String: Any] {
        guard let line, let d = line.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }
}
