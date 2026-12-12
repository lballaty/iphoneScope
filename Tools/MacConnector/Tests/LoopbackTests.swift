// File: Tools/MacConnector/Tests/LoopbackTests.swift
// Description: Mac loopback test of the connector (no phone, no app copy): a fake camera phone on the real
//              DigiScope/NWLink.swift (role camera, test-only Bonjour type _dscope-mcp._tcp, so it never meets the
//              phones) answers commands the way the camera does and publishes its state; the connector joins it
//              as a remote and the MCP tools are called through MCPServer exactly as Claude would call them.
//              Checks: connect; answers identical to the App Intents' (same shared handlers); rate limit; a long
//              stack answered "started" and reported by camera_status; the preflight refusal ("needs
//              confirmation on the phone") with no shutter sent; a configuration found by a spoken name;
//              every command marked "Claude (Mac connector)"; read-only tools send no command; no camera or
//              connector ID in any log line. Run with Tools/MacConnector/test.sh.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String, _ detail: @autoclosure () -> String = "") {
    print("\(ok ? "PASS" : "FAIL") \(what)\(ok ? "" : " – " + detail())")
    if !ok { failures += 1 }
}

let cameraID = "camtest01", connectorID = "remtest01"

@MainActor
final class FakeCamera {
    var state = RemoteState(
        lensPosition: 0.5, isFocusLocked: false, isManualExposure: false, isExposureLocked: false, exposureBias: 0,
        exposureDuration: 1.0 / 250, iso: 100, whiteBalance: .auto, zoom: 1, maxZoom: 10, rawEnabled: false,
        captureMode: .single, isRecording: false, recordingSeconds: 0, motionTrigger: .off, isArmed: false,
        repeatSettings: RepeatSettings(), isRepeating: false, repeatShots: 0, repeatNextIn: nil, repeatElapsed: 0,
        batteryPercent: 80, countdown: nil, isWaitingForSteady: false, isCapturing: false, message: nil, warnings: [],
        setups: SetupsState(configurations: [.init(name: "Moon", summary: "zoom 3.00, focus locked")],
                            framings: [Framing(name: "Tree", configuration: "Moon")],
                            selectedFraming: nil, selectedConfiguration: nil, configurationChanged: false, notice: nil),
        pendingSaves: 0, shotsTaken: 0, diagnosticsSupported: true)
    var commands: [RemoteCommand] = []
    var sources: [String?] = []
    /// Log requests received ("<id>|<reason>").
    var logRequests: [String] = []
    let link = NWLink(role: .camera, name: "Test Camera", installID: cameraID, attempts: LinkAttemptLog(side: "camera"))

    func start() {
        link.onConnected = { [weak self] _, _ in MainActor.assumeIsolated { self?.publish() } }
        link.onMessage = { [weak self] data, _ in DispatchQueue.main.async { self?.received(data) } }
        link.busyMessage = { busy in
            try? Data([MessageKind.packet.rawValue]) + JSONEncoder().encode(Packet(busyWith: busy))
        }
        link.start()
    }

    func publish() {
        guard let body = try? JSONEncoder().encode(Packet(state: state)) else { return }
        link.send(message: Data([MessageKind.packet.rawValue]) + body)
    }

    private func later(_ seconds: Double, _ body: @escaping @MainActor (FakeCamera) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated { if let self { body(self); self.publish() } }
        }
    }

    /// A Send-diagnostics-like package: summary.txt and app-log.jsonl in a folder, zipped by ditto.
    static func samplePackage() -> URL {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("loopback-diag-\(UUID().uuidString.prefix(6))")
        let folder = dir.appendingPathComponent("justScope-diagnostics")
        try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var lines: [String] = []
        func line(_ secondsAgo: Double, _ level: String, _ event: String, cap: String? = nil) {
            var e: [String: Any] = ["t": f.string(from: Date().addingTimeInterval(-secondsAgo)), "lvl": level, "ev": event,
                                    "src": "Test.swift:1", "sess": "s1", "seq": lines.count + 1, "app": "1.0", "dev": "iPhone13,2",
                                    "ios": "26.2", "role": "camera"]
            if let cap { e["cap"] = cap }
            lines.append(String(data: try! JSONSerialization.data(withJSONObject: e, options: [.sortedKeys]), encoding: .utf8)!)
        }
        for i in 0..<700 { line(900 - Double(i), "info", "load: cpu \(i % 40)%") }
        line(300, "info", "shutter pressed (mode Single, delay 0, 0 saving)", cap: "c7")
        line(299, "info", "save queued: 1 photo", cap: "c7")
        line(298, "info", "save done: photos saved", cap: "c7")
        line(200, "error", "log self-check: save line without a capture ID: photos saved (from Test.swift:9)")
        line(150, "error", "photo save FAILED: no Photos access", cap: "c8")
        line(120, "info", "setups: configuration “Zebra Finch Hide 7” loaded")   // a typed name that leaked
        line(100, "info", "shutter ignored: previous picture still being taken")
        try! lines.joined(separator: "\n").write(to: folder.appendingPathComponent("app-log.jsonl"), atomically: true, encoding: .utf8)
        try! "justScope 1.0 · camera phone · session s1\nWarnings: none\nConfiguration “Zebra Finch Hide 7”".write(
            to: folder.appendingPathComponent("summary.txt"), atomically: true, encoding: .utf8)
        let zip = dir.appendingPathComponent("package.zip")
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--keepParent", folder.path, zip.path]
        try! ditto.run()
        ditto.waitUntilExit()
        return zip
    }

    private func received(_ data: Data) {
        if data.first == MessageKind.diagnosticsRequest.rawValue {
            let request = String(decoding: data.dropFirst(), as: UTF8.self)
            logRequests.append(request)
            let id = request.split(separator: "|").first.map(String.init) ?? ""
            link.sendFile(at: Self.samplePackage(), name: "camera-diagnostics-\(id).zip") { _ in }
            return
        }
        guard data.first == MessageKind.packet.rawValue,
              let packet = try? JSONDecoder().decode(Packet.self, from: data.dropFirst()), let command = packet.command
        else { return }
        if command == .frameAck { return }
        commands.append(command)
        sources.append(packet.source)
        switch command {
        case .setZoom(let z): state.zoom = max(1, min(state.maxZoom, z))
        case .setCaptureMode(let m): state.captureMode = m
        case .focusAtInfinity: state.isFocusLocked = true; state.lensPosition = 1
        case .focusAndLockCentre:
            state.isFocusLocked = false
            later(0.5) { $0.state.isFocusLocked = true; $0.state.lensPosition = 0.62 }
        case .unlock: state.isFocusLocked = false
        case .autoExposure: state.isManualExposure = false
        case .setExposureBias(let b): state.exposureBias = b
        case .toggleExposureLock: state.isExposureLocked.toggle()
        case .shutter:
            state.isCapturing = true
            let seconds = state.captureMode == .stack ? 7.0 : 0.6
            later(seconds) { $0.state.isCapturing = false; $0.state.shotsTaken = ($0.state.shotsTaken ?? 0) + 1 }
        case .record(let start, _): state.isRecording = start
        case .repeatRun(let start, _): state.isRepeating = start
        case .setMotionTrigger(let s): state.motionTrigger = s
        case .setArmed(let on): state.isArmed = on && state.motionTrigger != .off
        case .setups(.loadConfiguration(let name)): state.setups?.selectedConfiguration = name
        case .setups(.selectFraming(let name)): state.setups?.selectedFraming = name
        case .frameAck: break
        }
        publish()
    }
}

@MainActor
func call(_ server: MCPServer, _ id: Int, _ tool: String, _ args: [String: Any] = [:]) async -> (text: String, isError: Bool) {
    try? await Task.sleep(nanoseconds: 150_000_000)   // reads: at most ten a second
    let request: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": "tools/call", "params": ["name": tool, "arguments": args]]
    let line = try! JSONSerialization.data(withJSONObject: request)
    guard let response = await server.handle(line: line) else { return ("no response", true) }
    if let error = response["error"] as? [String: Any] { return ("error: \(error["message"] ?? "")", true) }
    let result = response["result"] as? [String: Any] ?? [:]
    let text = ((result["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
    return (text, result["isError"] as? Bool ?? true)
}

@MainActor
func run() async {
    LinkTuning.networkServiceType = "_dscope-mcp._tcp"
    CaptureDiagnostics.echo = false
    let camera = FakeCamera()
    camera.start()
    let target = ConnectorTarget.shared
    let server = MCPServer { _ in }
    server.onClient = { target.setClient($0) }
    let initLine = try! JSONSerialization.data(withJSONObject: [
        "jsonrpc": "2.0", "id": 0, "method": "initialize",
        "params": ["protocolVersion": "2025-06-18", "clientInfo": ["name": "claude-ai", "version": "1"], "capabilities": [:]]])
    let initResponse = await server.handle(line: initLine)
    check((initResponse?["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-06-18", "initialize answers the client's protocol version")
    target.start(installID: connectorID)

    let t0 = Date()
    var status = await call(server, 1, "camera_status")
    check(!status.isError && status.text.contains("Battery 80%") && status.text.contains("connected to camera phone Test Camera"),
          String(format: "connected and camera_status read in %.1f s", Date().timeIntervalSince(t0)), status.text)
    check(camera.commands.isEmpty, "camera_status sent no command")

    var r = await call(server, 2, "set_zoom", ["zoom": 3])
    check(!r.isError && r.text == "Zoom 3.0× (was 1.0×).", "set_zoom answers like the App Intent", r.text)
    r = await call(server, 3, "set_mode", ["mode": "stack"])
    check(r.isError && r.text.contains("Too many requests"), "a second action within 1 s is refused (rate limit)", r.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 4, "set_mode", ["mode": "stack"])
    check(!r.isError && r.text == "Mode set to Stack (was Single).", "set_mode", r.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 5, "set_focus", ["focus": "infinity"])
    check(!r.isError && r.text == "Focus set to infinity and locked.", "set_focus infinity", r.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 6, "set_focus", ["focus": "centre"])
    check(!r.isError && r.text.contains("Focused on the centre and locked (lens 0.62)"), "set_focus centre waits for the new lock", r.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)

    // A long stack: answered "started" within about 5 s, the outcome in camera_status afterwards.
    let shotStart = Date()
    r = await call(server, 7, "take_photo", ["when": "now"])
    let answeredIn = Date().timeIntervalSince(shotStart)
    check(!r.isError && r.text.contains("Stack started") && answeredIn < 7, String(format: "take_photo (stack) answered \"started\" in %.1f s", answeredIn), r.text)
    try? await Task.sleep(nanoseconds: 4_000_000_000)
    status = await call(server, 8, "camera_status")
    check(status.text.contains("Last Mac connector request: take photo (now) – Stack taken"), "camera_status reports the stack taken", status.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)

    // Preflight: the camera phone is too hot; a stack is not started and the answer says why.
    camera.state.warnings = [DeviceWarning(id: "thermal", level: .red, text: "Phone too hot")]
    camera.publish()
    try? await Task.sleep(nanoseconds: 500_000_000)
    let shutters = camera.commands.filter { if case .shutter = $0 { return true }; return false }.count
    r = await call(server, 9, "take_photo")
    let shuttersAfter = camera.commands.filter { if case .shutter = $0 { return true }; return false }.count
    check(r.isError && r.text.contains("Needs confirmation on the phone") && r.text.contains("Phone too hot"),
          "preflight: stack refused with the phone's question", r.text)
    check(shuttersAfter == shutters, "preflight: no shutter sent")
    camera.state.warnings = []
    camera.publish()
    try? await Task.sleep(nanoseconds: 1_100_000_000)

    r = await call(server, 10, "load_configuration", ["configuration": "moon"])
    check(!r.isError && r.text.hasPrefix("Configuration “Moon” loaded"), "load_configuration by a spoken name", r.text)
    r = await call(server, 11, "list_setups")
    check(!r.isError && r.text.contains("“Moon”: zoom 3.00") && r.text.contains("“Tree” → configuration “Moon”"), "list_setups", r.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 12, "set_zoom", [:])
    check(r.isError && r.text.contains("Missing"), "a missing argument is reported", r.text)
    r = await call(server, 13, "delete_photos")
    check(r.isError && r.text.contains("Unknown tool"), "no such tool as delete_photos", r.text)

    // Stage B: the log tools over the camera's package.
    var outputs: [String] = []
    r = await call(server, 20, "health_check", ["minutes": 30])
    outputs.append(r.text)
    check(!r.isError && r.text.contains("self-check failures") && r.text.contains("not saved") && r.text.contains("shutter presses ignored"),
          "health_check reports the planted self-check failure, the lost photo and the ignored press", r.text)
    check(camera.logRequests.count == 1 && camera.logRequests[0].hasSuffix("|Mac connector health_check last 30 min"),
          "the camera was asked once, with the reason it logs", "\(camera.logRequests)")
    r = await call(server, 21, "log_errors", ["minutes": 60, "context": 1])
    outputs.append(r.text)
    check(!r.isError && r.text.contains("» ") && r.text.contains("log self-check") && r.text.contains("photo save FAILED"),
          "log_errors lists the problems with context", r.text)
    r = await call(server, 22, "log_search", ["capture": "c7"])
    outputs.append(r.text)
    check(!r.isError && r.text.hasPrefix("3 lines of capture c7") && !r.text.contains("c8"), "log_search follows one capture", r.text)
    r = await call(server, 23, "log_since", ["minutes": 60, "limit": 999])
    outputs.append(r.text)
    check(!r.isError && r.text.contains("the newest 500 shown") && r.text.split(separator: "\n").count == 501,
          "log_since is capped at 500 lines", String(r.text.prefix(80)))
    r = await call(server, 24, "log_summary")
    outputs.append(r.text)
    check(!r.isError && r.text.contains("justScope 1.0") && r.text.contains("707 lines") && r.text.contains("1 self-check lines"),
          "log_summary gives the summary and the counts", r.text)
    check(camera.logRequests.count == 1, "calls within 20 s reuse one package (\(camera.logRequests.count) requests)")
    check(!outputs.contains { $0.contains("Zebra Finch") } && outputs.contains { $0.contains("‹text ") },
          "no typed name in any log tool output (the second redaction guard)")
    check(!outputs.contains { $0.contains(cameraID) || $0.contains(connectorID) || $0.contains("iPhone13,2") },
          "no camera, connector or device ID in any log tool output")

    check(!camera.sources.isEmpty && camera.sources.allSatisfy { $0 == "Claude (Mac connector)" },
          "every command marked \"Claude (Mac connector)\" (\(camera.sources.count) commands)", "\(camera.sources)")
    let leaks = CaptureDiagnostics.lines.filter { $0.contains(cameraID) || $0.contains(connectorID) }
    check(leaks.isEmpty, "no camera or connector ID in \(CaptureDiagnostics.lines.count) log lines", leaks.joined(separator: " | "))

    target.stop()
    camera.link.stop()
    print(failures == 0 ? "CONNECTOR LOOPBACK: PASS" : "CONNECTOR LOOPBACK: FAIL (\(failures))")
    exit(failures == 0 ? 0 : 1)
}

Task { @MainActor in await run() }
RunLoop.main.run()
