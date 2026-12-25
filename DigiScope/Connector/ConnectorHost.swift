//
// File: DigiScope/Connector/ConnectorHost.swift
// Description: Starts the local connector with the review module (ConnectorHost.startIfAvailable, called from
//              ContentView; the state, the socket and Stop live in ConnectorCenter.swift), and the simulator self-test
//              (-diagConnectorSelfTest YES, review UI tests only): every tool and the refusal paths run in-process
//              through the same ConnectorServer and policy against the real PhotoKit code, each step logged, and the
//              result shown in a small label ("connector.selfTest") for the UI test. The self-test edits the oldest
//              of the newest five photos and then reverts it by answering its own approval, so the library is left
//              as it was found (flag and reject are set back too).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): listening moved
//               to ConnectorCenter; the self-test also covers open_photo, flag_photo, reject_photo, apply_edit and
//               revert_edit (through the real approval queue)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the test labels on the theme's chip (Design/Themes.md)
//

import Photos
import SwiftUI

@MainActor
enum ConnectorHost {
    /// Called once when the review module is the root screen.
    static func startIfAvailable() { ConnectorCenter.shared.startIfAvailable() }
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
        let center = ConnectorCenter.shared
        let server = center.makeServer()
        let legacy = ConnectorSession(), modern = ConnectorSession()
        let meta: [String: Any] = [ConnectorServer.versionKey: "2026-07-28", ConnectorServer.clientInfoKey: ["name": "justscope-selftest-check"]]
        var passed = 0, total = 0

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
        func photo(_ r: [String: Any]) -> [String: Any] { structured(r)["photo"] as? [String: Any] ?? [:] }
        func decision(_ r: [String: Any]) -> String { (result(r)["_meta"] as? [String: Any])?[ConnectorServer.decisionKey] as? String ?? "none" }

        let ini = await send(["jsonrpc": "2.0", "id": 1, "method": "initialize",
                              "params": ["protocolVersion": "2025-11-25", "clientInfo": ["name": "justscope-selftest-check"], "capabilities": [:]]], legacy)
        check("initialize (handshake era)", result(ini)["protocolVersion"] as? String == "2025-11-25", "")

        let status = await call(2, "review_status", [:], legacy, modernMeta: false)
        let counts = structured(status)["counts"] as? [String: Any]
        check("review_status", result(status)["isError"] as? Bool == false && counts != nil,
              "access \(structured(status)["photosAccess"] ?? "?"), all \(counts?["all"] ?? "?")")

        let list = await call(3, "list_recent_photos", ["source": "all", "limit": 5], modern, modernMeta: true)
        let photos = structured(list)["photos"] as? [[String: Any]] ?? []
        let newest = photos.first?["id"] as? String ?? "none"
        let target = photos.last?["id"] as? String ?? "none"
        check("list_recent_photos (modern era)", result(list)["isError"] as? Bool == false && !photos.isEmpty,
              "\(photos.count) photo(s) of \(structured(list)["total"] ?? "?")")

        let record = await call(4, "get_setup_record", ["photo": newest], legacy, modernMeta: false)
        check("get_setup_record", result(record)["isError"] as? Bool == false && structured(record)["hasSetupRecord"] != nil,
              "setup record \(structured(record)["hasSetupRecord"] ?? "?"), \((structured(record)["fields"] as? [String: Any])?.count ?? 0) field(s)")

        let missing = await call(5, "get_setup_record", ["photo": "not-a-photo"], modern, modernMeta: true)
        check("unknown photo id", structured(missing)["error"] as? String == "photo_not_found", "")

        let delete = await call(6, "delete_photo", ["photo": newest], modern, modernMeta: true)
        check("delete refused", structured(delete)["error"] as? String == "not_for_assistants", "")

        // The reversible tools, each set back afterwards.
        let open = await call(7, "open_photo", ["photo": target], modern, modernMeta: true)
        check("open_photo", structured(open)["shown"] as? Bool == true, "")
        let wasFlagged = photos.last?["flagged"] as? Bool ?? false
        let flag = await call(8, "flag_photo", ["photo": target, "flagged": !wasFlagged], legacy, modernMeta: false)
        let unflag = await call(9, "flag_photo", ["photo": target, "flagged": wasFlagged], modern, modernMeta: true)
        check("flag_photo and back", photo(flag)["flagged"] as? Bool == !wasFlagged && photo(unflag)["flagged"] as? Bool == wasFlagged,
              "\(wasFlagged) -> \(!wasFlagged) -> \(wasFlagged)")
        let reject = await call(10, "reject_photo", ["photo": target, "rejected": true], modern, modernMeta: true)
        let keep = await call(11, "reject_photo", ["photo": target, "rejected": false], legacy, modernMeta: false)
        check("reject_photo and back", photo(reject)["rejected"] as? Bool == true && photo(keep)["rejected"] as? Bool == false, "")
        let edit = await call(12, "apply_edit", ["photo": target, "exposure_ev": 0.3], modern, modernMeta: true)
        check("apply_edit (exposure 0.3 EV, saved in Photos)", photo(edit)["edited"] as? Bool == true && decision(edit) == "ran",
              "\(structured(edit)["edits"] ?? structured(edit)["error"] ?? "?")")
        // revert_edit asks: answer the real approval queue as the user would.
        Task { @MainActor in
            for _ in 0..<100 {
                if center.approval != nil { center.answer(allowed: true); return }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        let revert = await call(13, "revert_edit", ["photo": target], legacy, modernMeta: false)
        check("revert_edit (asked, allowed)", decision(revert) == "asked:allowed" && photo(revert)["edited"] as? Bool == false,
              "\(decision(revert)) \(structured(revert)["error"] ?? "")")

        summary = "connector self-test: \(passed == total ? "PASS" : "FAIL") \(passed)/\(total)"
        CaptureDiagnostics.mark(summary, level: passed == total ? nil : .error)
    }
}

/// The approval demo's answers for the UI test (shown only with -diagConnectorApprovalDemo YES).
struct ConnectorDemoLabel: View {
    @ObservedObject var center = ConnectorCenter.shared
    var body: some View {
        Text(verbatim: center.demoResult.isEmpty ? "demo: waiting" : center.demoResult)
            .font(.caption2)
            .padding(4)
            .foregroundStyle(.themeText)
            .background(.themeChip)
            .accessibilityIdentifier("connector.demoResult")
            .allowsHitTesting(false)
    }
}

/// The self-test's result for the UI test (shown only with -diagConnectorSelfTest YES).
struct ConnectorSelfTestLabel: View {
    @ObservedObject var test = ConnectorSelfTest.shared
    var body: some View {
        Text(verbatim: test.summary)
            .font(.caption2)
            .padding(4)
            .foregroundStyle(.themeText)
            .background(.themeChip)
            .accessibilityIdentifier("connector.selfTest")
            .allowsHitTesting(false)
    }
}
