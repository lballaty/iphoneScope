//
// File: DigiScope/Connector/ConnectorHost.swift
// Description: Starts the local connector in the app (Design/Mac-Local-Connector.md §2):
//              - On a Mac (Mac Catalyst) the app listens on the app-group socket for the helper an assistant
//                starts (justscope-mcp). Without an app-group container (unsigned builds; the App Groups capability
//                comes with signing) it logs that it is not listening and why. Test switch:
//                -diagConnectorSocket <path> listens at that path instead.
//              - On iPhone and iPad nothing starts, except the simulator self-test (-diagConnectorSelfTest YES,
//                review UI tests only): the three read tools and the refusal paths run in-process through the same
//                ConnectorServer against the real PhotoKit source, each step logged, and the result shown in a
//                small label ("connector.selfTest") for the UI test.
//              Stop switch (UserDefaults "connectorStopped"): every call is refused; its control in the app comes
//              with the approval sheet.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
//

import Photos
import SwiftUI

@MainActor
enum ConnectorHost {
    private(set) static var host: ConnectorSocketHost?

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    static func makeServer() -> ConnectorServer {
        ConnectorServer(runner: ConnectorReviewRunner(source: ConnectorPhotoKitSource(), appVersion: appVersion),
                        appVersion: appVersion,
                        stopped: { UserDefaults.standard.bool(forKey: "connectorStopped") },
                        log: { CaptureDiagnostics.mark($0) })
    }

    /// Called once when the review module is the root screen.
    static func startIfAvailable() {
        guard host == nil else { return }
        let testPath = UserDefaults.standard.string(forKey: "diagConnectorSocket")
        guard DeviceKind.isMac || testPath != nil else { return }
        guard let path = testPath ?? ConnectorSocket.defaultPath() else {
            CaptureDiagnostics.mark("connector: not listening: no app-group container for \(ConnectorSocket.appGroup() ?? "no bundle id") (App Groups comes with a signed build)", level: .warning)
            return
        }
        let server = makeServer()
        let h = ConnectorSocketHost(path: path, server: server, log: { text in
            Task { @MainActor in CaptureDiagnostics.mark(text) }
        })
        do {
            try h.start()
            host = h
        } catch {
            CaptureDiagnostics.mark("connector: not listening: \(error)", level: .error)
        }
    }
}

/// The simulator self-test (-diagConnectorSelfTest YES): real PhotoKit, the same server and policy.
@MainActor
final class ConnectorSelfTest: ObservableObject {
    static let shared = ConnectorSelfTest()
    static var requested: Bool { UserDefaults.standard.bool(forKey: "diagConnectorSelfTest") }
    @Published private(set) var summary = "connector self-test: waiting for Photos access"
    private var started = false

    func runIfRequested() {
        guard Self.requested, !started else { return }
        started = true
        Task { await run() }
    }

    private func run() async {
        // The review module asks for Photos access when it opens; the UI test answers the prompt.
        for _ in 0..<120 {
            let a = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            if a == .authorized || a == .limited { break }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        let server = ConnectorHost.makeServer()
        let legacy = ConnectorSession(), modern = ConnectorSession()
        let meta: [String: Any] = [ConnectorServer.versionKey: "2026-07-28", ConnectorServer.clientInfoKey: ["name": "justscope-selftest-check"]]
        var passed = 0, total = 0
        var firstPhoto: String?

        func send(_ body: [String: Any], _ session: ConnectorSession) async -> [String: Any] {
            let line = ConnectorServer.encode(body)
            guard let reply = await server.handle(line: line, session: session), let data = reply.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
            return object
        }
        func check(_ name: String, _ ok: Bool, _ detail: String) {
            total += 1
            if ok { passed += 1 }
            CaptureDiagnostics.mark("connector self-test: \(name) \(ok ? "PASS" : "FAIL") \(detail)", level: ok ? nil : .error)
        }
        func call(_ id: Int, _ tool: String, _ args: [String: Any], _ session: ConnectorSession, modernMeta: Bool) async -> [String: Any] {
            var params: [String: Any] = ["name": tool, "arguments": args]
            if modernMeta { params["_meta"] = meta }
            return await send(["jsonrpc": "2.0", "id": id, "method": "tools/call", "params": params], session)
        }
        func result(_ r: [String: Any]) -> [String: Any] { r["result"] as? [String: Any] ?? [:] }
        func structured(_ r: [String: Any]) -> [String: Any] { result(r)["structuredContent"] as? [String: Any] ?? [:] }

        let ini = await send(["jsonrpc": "2.0", "id": 1, "method": "initialize",
                              "params": ["protocolVersion": "2025-11-25", "clientInfo": ["name": "justscope-selftest-check"], "capabilities": [:]]], legacy)
        check("initialize (handshake era)", result(ini)["protocolVersion"] as? String == "2025-11-25", "")

        let status = await call(2, "review_status", [:], legacy, modernMeta: false)
        let counts = structured(status)["counts"] as? [String: Any]
        check("review_status", result(status)["isError"] as? Bool == false && counts != nil,
              "access \(structured(status)["photosAccess"] ?? "?"), all \(counts?["all"] ?? "?")")

        let list = await call(3, "list_recent_photos", ["source": "all", "limit": 5], modern, modernMeta: true)
        let photos = structured(list)["photos"] as? [[String: Any]] ?? []
        firstPhoto = photos.first?["id"] as? String
        check("list_recent_photos (modern era)", result(list)["isError"] as? Bool == false && !photos.isEmpty,
              "\(photos.count) photo(s) of \(structured(list)["total"] ?? "?")")

        let record = await call(4, "get_setup_record", ["photo": firstPhoto ?? "none"], legacy, modernMeta: false)
        check("get_setup_record", result(record)["isError"] as? Bool == false && structured(record)["hasSetupRecord"] != nil,
              "setup record \(structured(record)["hasSetupRecord"] ?? "?"), \((structured(record)["fields"] as? [String: Any])?.count ?? 0) field(s)")

        let missing = await call(5, "get_setup_record", ["photo": "not-a-photo"], modern, modernMeta: true)
        check("unknown photo id", structured(missing)["error"] as? String == "photo_not_found", "")

        let delete = await call(6, "delete_photo", ["photo": firstPhoto ?? "none"], modern, modernMeta: true)
        check("delete refused", structured(delete)["error"] as? String == "not_for_assistants", "")

        summary = "connector self-test: \(passed == total ? "PASS" : "FAIL") \(passed)/\(total)"
        CaptureDiagnostics.mark(summary, level: passed == total ? nil : .error)
    }
}

/// The self-test's result for the UI test (shown only with -diagConnectorSelfTest YES).
struct ConnectorSelfTestLabel: View {
    @ObservedObject var test = ConnectorSelfTest.shared
    var body: some View {
        Text(test.summary)
            .font(.caption2)
            .padding(4)
            .background(.thinMaterial)
            .accessibilityIdentifier("connector.selfTest")
            .allowsHitTesting(false)
    }
}
