// File: Tools/MacConnector/Tests/LoopbackTests.swift
// Description: Mac loopback test of the connector (no phone, no app copy): a fake camera phone on the real
//              DigiScope/NWLink.swift (role camera, per-run test Bonjour type, so it never meets the
//              phones) answers commands the way the camera does and publishes its state; the connector joins it
//              as a remote and the MCP tools are called through MCPServer exactly as Claude would call them.
//              Checks: connect; answers identical to the App Intents' (same shared handlers); rate limit; a long
//              stack answered "started" and reported by camera_status; the preflight refusal ("needs
//              confirmation on the phone") with no shutter sent; a configuration found by a spoken name;
//              every command marked "Claude (Mac connector)"; read-only tools send no command; no camera or
//              connector ID in any log line. Run with Tools/MacConnector/test.sh.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 Assist integration): photo answers
//               from the camera's burst/stack settings, a Lucky camera's state decodes, the Build 5 preflight rule;
//               set_mode lucky refused without Lucky and set with it (worker-d03fd7-03); set_lucky_target refused
//               without Lucky and while capturing, set, already set (-04)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               answers name the Lucky target as whole picture / small bright object
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

var failures = 0

/// A plain grey JPEG of the given size (test picture).
func testJPEG(width: Int, height: Int, grey: CGFloat) -> Data {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(CGColor(gray: grey, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let out = NSMutableData()
    let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    return out as Data
}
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
    var frameAcks = 0

    /// The review after a photo: [length][overview JPEG][centre JPEG], as the camera's reviewPayload.
    static func reviewPayload() -> Data {
        let overview = testJPEG(width: 1280, height: 960, grey: 0.4), centre = testJPEG(width: 1024, height: 1024, grey: 0.6)
        var length = UInt32(overview.count).bigEndian
        var payload = Data(bytes: &length, count: 4)
        payload.append(overview)
        payload.append(centre)
        return payload
    }

    /// The camera's photo records (as ShotHistory keeps them): info, review, frame thumbnails.
    var shots: [(info: ShotInfo, review: Data, thumbs: [Data])] = []

    /// After a photo: its record (a stack gets 12 scored frames, the 9 best kept) and its review to the remote.
    func photoDone() {
        let s = state
        let number = s.shotsTaken ?? shots.count + 1
        var info = ShotInfo(number: number, time: "2026-12-12T09:00:0\(number)Z", mode: s.captureMode.rawValue, exposure: "auto",
                            shutterSeconds: s.exposureDuration, iso: s.iso, exposureBias: s.exposureBias, lensPosition: s.lensPosition,
                            focusLocked: s.isFocusLocked, whiteBalance: "auto", temperature: 5200, zoom: s.zoom, raw: false,
                            picture: "haze off", motionPeak: 0.012, moved: false, frames: nil, hasReview: true)
        var thumbs: [Data] = []
        if s.captureMode == .stack {
            let scores: [Float] = [900, 880, 300, 870, 860, 850, 200, 840, 830, 820, 810, 100]
            let kept = Set(scores.enumerated().sorted { $0.element > $1.element }.prefix(9).map(\.offset))
            info.frames = scores.enumerated().map { FrameInfo(frame: $0.offset + 1, score: $0.element, motionPeak: 0.01, kept: kept.contains($0.offset)) }
            thumbs = scores.map { _ in testJPEG(width: 320, height: 240, grey: 0.5) }
        }
        let review = Self.reviewPayload()
        shots.append((info, review, thumbs))
        if shots.count > 5 { shots.removeFirst() }
        state.lastShot = info
        link.send(message: Data([MessageKind.review.rawValue]) + review)
    }

    /// A shot request: [4-byte JSON length][ShotReply JSON][review], as RemoteLink answers it.
    func answerShot(_ body: Data) {
        let request = (try? JSONDecoder().decode(ShotRequest.self, from: body)) ?? ShotRequest(back: 0, frames: false)
        let index = shots.count - 1 - request.back
        var reply = ShotReply()
        var review = Data()
        if shots.indices.contains(index) {
            reply.info = shots[index].info
            review = shots[index].review
            if request.frames, !shots[index].thumbs.isEmpty { reply.frameThumbnails = shots[index].thumbs.map { $0.base64EncodedString() } }
        } else {
            reply.error = "Only the last \(shots.count) photos are kept on the camera phone."
        }
        let json = try! JSONEncoder().encode(reply)
        var length = UInt32(json.count).bigEndian
        var payload = Data(bytes: &length, count: 4)
        payload.append(json)
        payload.append(review)
        link.send(message: Data([MessageKind.shotReply.rawValue]) + payload)
    }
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
        line(60, "info", "shot 2 (Single) taken with picture haze off, detail 0", cap: "c9")
        line(59, "info", "capture 9 motion peak 0.012 rad/s", cap: "c9")
        line(58, "info", "save done: photos saved", cap: "c9")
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
        if data.first == MessageKind.shotRequest.rawValue {
            answerShot(Data(data.dropFirst()))
            return
        }
        if data.first == MessageKind.diagnosticsRequest.rawValue {
            let request = String(decoding: data.dropFirst(), as: UTF8.self)
            logRequests.append(request)
            let id = request.split(separator: "|").first.map(String.init) ?? ""
            let zip = Self.samplePackage()
            if logRequests.count == 1, let bytes = try? Data(contentsOf: zip) {
                // As the camera does for packages up to 2 MB: one message, [ID length][ID][zip].
                link.send(message: Data([MessageKind.diagnosticsFile.rawValue, UInt8(id.utf8.count)]) + Data(id.utf8) + bytes)
            } else {
                // Larger packages: the link's file channel.
                link.sendFile(at: zip, name: "camera-diagnostics-\(id).zip") { _ in }
            }
            return
        }
        guard data.first == MessageKind.packet.rawValue,
              let packet = try? JSONDecoder().decode(Packet.self, from: data.dropFirst()), let command = packet.command
        else { return }
        if command == .frameAck {
            frameAcks += 1
            link.send(message: Data([MessageKind.jpegFrame.rawValue]) + testJPEG(width: 540, height: 720, grey: 0.5))
            return
        }
        commands.append(command)
        sources.append(packet.source)
        switch command {
        case .setZoom(let z): state.zoom = max(1, min(state.maxZoom, z))
        case .setCaptureMode(let m): state.captureMode = m
        case .setLuckyTarget(let t): if !state.isCapturing { state.luckyTarget = t }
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
            later(seconds) { $0.state.isCapturing = false; $0.state.shotsTaken = ($0.state.shotsTaken ?? 0) + 1; $0.photoDone() }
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

/// A tool call returning images: its text, the decoded image bytes and their MIME types.
@MainActor
func callImages(_ server: MCPServer, _ id: Int, _ tool: String, _ args: [String: Any] = [:]) async -> (text: String, images: [Data], types: [String], isError: Bool) {
    try? await Task.sleep(nanoseconds: 150_000_000)
    let request: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": "tools/call", "params": ["name": tool, "arguments": args]]
    // Through JSON both ways, as a client receives it.
    guard let response = await server.handle(line: try! JSONSerialization.data(withJSONObject: request)),
          let wire = try? JSONSerialization.data(withJSONObject: response),
          let back = try? JSONSerialization.jsonObject(with: wire) as? [String: Any],
          let result = back["result"] as? [String: Any], let content = result["content"] as? [[String: Any]]
    else { return ("no result", [], [], true) }
    let text = content.first { $0["type"] as? String == "text" }?["text"] as? String ?? ""
    let images = content.filter { $0["type"] as? String == "image" }
    return (text, images.compactMap { ($0["data"] as? String).flatMap { Data(base64Encoded: $0) } },
            images.compactMap { $0["mimeType"] as? String }, result["isError"] as? Bool ?? true)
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
    LinkTuning.networkServiceType = ProcessInfo.processInfo.environment["JUSTSCOPE_LOOPBACK_TYPE"]
        ?? "_js" + UUID().uuidString.prefix(8).lowercased() + "._tcp"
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
    let noPhoto = await callImages(server, 30, "latest_photo", ["include_log": false])
    check(noPhoto.isError && noPhoto.text.contains("No photo since the connector connected") && noPhoto.images.isEmpty,
          "latest_photo before any photo says so", noPhoto.text)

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
    check(!r.isError && r.text.contains("justScope 1.0") && r.text.contains("710 lines") && r.text.contains("1 self-check lines"),
          "log_summary gives the summary and the counts", r.text)
    check(camera.logRequests.count == 1, "calls within 20 s reuse one package (\(camera.logRequests.count) requests)")
    // The first package came as one message (kind 5); a second one, as a larger package would, comes as a file.
    LogTools.forgetPackage()
    r = await call(server, 25, "log_summary")
    check(!r.isError && r.text.contains("710 lines") && camera.logRequests.count == 2,
          "log packages arrive both ways: as one message and as a file", r.text)
    check(!outputs.contains { $0.contains("Zebra Finch") } && outputs.contains { $0.contains("‹text ") },
          "no typed name in any log tool output (the second redaction guard)")
    check(!outputs.contains { $0.contains(cameraID) || $0.contains(connectorID) || $0.contains("iPhone13,2") },
          "no camera, connector or device ID in any log tool output")

    // Stage C: pictures as MCP image content. A Single photo after the stack, so the camera keeps two.
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    _ = await call(server, 40, "set_mode", ["mode": "single"])
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 41, "take_photo")
    check(!r.isError && r.text.hasPrefix("Photo taken"), "a Single photo for the picture tools", r.text)
    let photo = await callImages(server, 31, "latest_photo")
    let jpegs = photo.images.allSatisfy { $0.starts(with: [0xFF, 0xD8]) && $0.suffix(2) == Data([0xFF, 0xD9]) }
    let sizes = photo.images.compactMap { data -> String? in
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
        return "\(props[kCGImagePropertyPixelWidth] ?? 0)x\(props[kCGImagePropertyPixelHeight] ?? 0)"
    }
    check(!photo.isError && photo.images.count == 2 && jpegs && photo.types == ["image/jpeg", "image/jpeg"] && sizes == ["1280x960", "1024x1024"],
          "latest_photo returns the overview and the 100% centre as JPEG image content (\(sizes.joined(separator: ", ")))", photo.text)
    check(photo.text.hasPrefix("Photo 2, taken") && photo.text.contains("Taken with: photo 2 (Single)") && photo.text.contains("ISO 100")
            && photo.text.contains("motion peak 0.012") && photo.text.contains("shot 2 (Single) taken"),
          "latest_photo gives the settings the photo was taken with and its log lines", photo.text)
    let older = await callImages(server, 33, "latest_photo", ["back": 1, "include_log": false])
    check(!older.isError && older.images.count == 2 && older.text.contains("photo 1 (Stack)") && older.text.contains("12 frames, 9 kept"),
          "latest_photo back 1 gives the stack before it", older.text)
    let tooOld = await callImages(server, 34, "latest_photo", ["back": 3])
    check(tooOld.isError && tooOld.text.contains("Only the last 2 photos"), "latest_photo further back than kept says so", tooOld.text)
    let frames = await callImages(server, 35, "burst_or_stack_frames", ["back": 1])
    check(!frames.isError && frames.images.count == 12 && frames.text.contains("12 frames, 9 kept") && frames.text.contains("frame 3: score 300")
            && frames.text.contains("not kept"),
          "burst_or_stack_frames gives the 12 frame pictures with scores and which were kept", String(frames.text.prefix(200)))
    let single = await callImages(server, 36, "burst_or_stack_frames")
    check(single.isError && single.text.contains("not a burst or stack"), "burst_or_stack_frames on a Single photo says so", single.text)
    let acksBefore = camera.frameAcks
    let frame = await callImages(server, 32, "live_frame")
    check(!frame.isError && frame.images.count == 1 && frame.images[0].starts(with: [0xFF, 0xD8]) && camera.frameAcks == acksBefore + 1,
          "live_frame asks for one fresh frame and returns it", frame.text)
    check(!photo.text.contains(cameraID) && !photo.text.contains(connectorID) && !frame.text.contains(connectorID),
          "no ID in the picture tools' text")

    check(!camera.sources.isEmpty && camera.sources.allSatisfy { $0 == "Claude (Mac connector)" },
          "every command marked \"Claude (Mac connector)\" (\(camera.sources.count) commands)", "\(camera.sources)")
    let leaks = CaptureDiagnostics.lines.filter { $0.contains(cameraID) || $0.contains(connectorID) }
    check(leaks.isEmpty, "no camera or connector ID in \(CaptureDiagnostics.lines.count) log lines", leaks.joined(separator: " | "))

    // Build 5 (Assist on the Astro release, 2026-12-14): the camera's own burst and stack settings in the answer,
    // a Lucky camera's state still readable, and the Build 5 preflight rule.
    var b5 = camera.state
    b5.captureMode = .burst
    check(AssistantActions.takenText(b5) == "Burst taken (10 shots, the sharpest 3 kept); saving.",
          "burst answer from an older camera: 10 shots, 3 kept", AssistantActions.takenText(b5))
    b5.fastShooting = FastShootingState(burst: BurstSettings(shots: 20, keep: 5), fastShutter: false, shutterLimit: nil)
    check(AssistantActions.takenText(b5) == "Burst taken (20 shots, the sharpest 5 kept); saving.",
          "burst answer uses the camera's burst setting", AssistantActions.takenText(b5))
    b5.fastShooting?.burst = BurstSettings(shots: 15, keep: BurstSettings.keepAll)
    check(AssistantActions.takenText(b5) == "Burst taken (15 shots, all kept); saving.",
          "burst answer for keep all", AssistantActions.takenText(b5))
    b5.captureMode = .stack
    b5.stackFrames = 300
    check(AssistantActions.takenText(b5).hasPrefix("Stack taken (a long stack of up to 300 frames"),
          "stack answer uses the camera's stack frames", AssistantActions.takenText(b5))
    b5.captureMode = .lucky
    check(AssistantActions.takenText(b5).hasPrefix("Lucky photo taken"), "Lucky answer", AssistantActions.takenText(b5))
    var luckyJSON = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(camera.state)) as! [String: Any]
    luckyJSON["captureMode"] = "Lucky"
    luckyJSON["luckyTarget"] = "Moon"   // an app-only field: ignored by the mirror
    let decoded = try? JSONDecoder().decode(RemoteState.self, from: JSONSerialization.data(withJSONObject: luckyJSON))
    check(decoded?.captureMode == .lucky, "a camera in Lucky mode: its state still decodes on the connector")
    var hot = camera.state
    hot.warnings = [DeviceWarning(id: "thermal", level: .red, text: "Phone too hot")]
    hot.captureMode = .stack
    hot.isLongStacking = true
    check(hot.preflightQuestion(for: .shutter(delay: 0)) == nil, "a press during a long stack (stop) asks nothing")
    hot.isLongStacking = nil
    check(hot.preflightQuestion(for: .shutter(delay: 0)) != nil, "a hot stack start still asks")
    hot.captureMode = .lucky
    check(hot.preflightQuestion(for: .shutter(delay: 0)) != nil, "a hot Lucky start asks")

    // set_mode lucky (worker-d03fd7-03): refused by a camera without Lucky (no target in its state), with no
    // command sent; set on one that has it, the answer naming the target.
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    let sentBefore = camera.commands.count
    r = await call(server, 50, "set_mode", ["mode": "lucky"])
    check(r.isError && r.text.contains("no Lucky mode") && camera.commands.count == sentBefore,
          "set_mode lucky refused by a camera without Lucky, nothing sent", r.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 53, "set_lucky_target", ["target": "planet"])
    check(r.isError && r.text.contains("no Lucky mode") && camera.commands.count == sentBefore,
          "set_lucky_target refused by a camera without Lucky, nothing sent", r.text)
    camera.state.luckyTarget = .moon
    camera.publish()
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 51, "set_mode", ["mode": "lucky"])
    check(!r.isError && r.text.hasPrefix("Mode set to Lucky, target whole picture") && camera.state.captureMode == .lucky,
          "set_mode lucky on a camera with Lucky", r.text)
    // set_lucky_target (worker-d03fd7-04): set, already set, refused while a photo is being taken.
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 54, "set_lucky_target", ["target": "planet"])
    // Answers name the targets as on screen, never Moon or Planet (E30); the tool's values stay moon / planet.
    check(!r.isError && r.text == "Lucky target set to small bright object (was whole picture)." && camera.state.luckyTarget == .planet
          && camera.commands.last == .setLuckyTarget(.planet), "set_lucky_target planet", r.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 55, "set_lucky_target", ["target": "planet"])
    check(!r.isError && r.text == "Lucky target is already small bright object.", "set_lucky_target when already set", r.text)
    camera.state.isCapturing = true
    camera.publish()
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    let sentBusy = camera.commands.count
    r = await call(server, 56, "set_lucky_target", ["target": "moon"])
    check(r.isError && r.text.contains("photo is being taken") && camera.commands.count == sentBusy && camera.state.luckyTarget == .planet,
          "set_lucky_target refused while a photo is being taken, nothing sent", r.text)
    camera.state.isCapturing = false
    camera.publish()
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    r = await call(server, 57, "set_lucky_target", ["target": "moon"])
    check(!r.isError && r.text.hasPrefix("Lucky target set to whole picture (was small bright object).") && r.text.contains("used in Lucky mode")
          == (camera.state.captureMode != .lucky), "set_lucky_target back to moon", r.text)
    try? await Task.sleep(nanoseconds: 1_100_000_000)
    _ = await call(server, 52, "set_mode", ["mode": "single"])

    target.stop()
    camera.link.stop()
    print(failures == 0 ? "CONNECTOR LOOPBACK: PASS" : "CONNECTOR LOOPBACK: FAIL (\(failures))")
    exit(failures == 0 ? 0 : 1)
}

Task { @MainActor in await run() }
RunLoop.main.run()
