//
// File: Tools/LocalConnector/Helper/main.swift
// Description: justscope-mcp, the helper an assistant on the Mac starts (Claude Desktop, ChatGPT, Antigravity, Gemini
//              CLI, Claude Code; Design/Mac-Local-Connector.md §2). It holds no tools and no policy of its own: each
//              MCP message from standard input goes unchanged to the running justScope app over the app-group
//              socket, and the app's answer comes back on standard output. When the app is not open it answers
//              itself through the same ConnectorServer and policy with a stand-in runner, so the client still
//              connects and lists the tools, a refused tool is refused the same way, and every tool call fails
//              at once with app_not_running ("justScope isn't open on this Mac. Open it, then ask again.").
//              It tries the app again on every message; when the app opens mid-session the handshake
//              (initialize) is replayed to it first. When the app quits mid-session it falls back the same way.
//              Logs go to standard error ("justscope-mcp: …"; the assistants keep them, e.g.
//              ~/Library/Logs/Claude/mcp-server-justscope.log). Exits when standard input closes.
//              Socket path: $JUSTSCOPE_CONNECTOR_SOCKET (tests), else the app-group container (signed builds).
//              Build: Tools/LocalConnector/build-helper.sh [output]. Signing and embedding in the app wait for the
//              Mac's registration (the helper gets its own App Sandbox and the app group, without
//              com.apple.security.inherit, which traps when a process that is not sandboxed starts it).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
//

import Foundation

signal(SIGPIPE, SIG_IGN)
setvbuf(stdout, nil, _IOLBF, 0)

func note(_ text: String) {
    FileHandle.standardError.write(Data("justscope-mcp: \(text)\n".utf8))
}

let socketPath: String? = ProcessInfo.processInfo.environment["JUSTSCOPE_CONNECTOR_SOCKET"] ?? ConnectorSocket.defaultPath()
/// How long to wait for the app's answer (an approval in the app can take up to 60 s).
let appAnswerSeconds = 90

var appFD: Int32?
var appReader: ConnectorLineReader?
var initializeLine: String?
var lastProblem = ""

func connectToApp() -> Bool {
    guard let path = socketPath else {
        if lastProblem != "no_path" { note("app not running: no app-group container (unsigned helper and no JUSTSCOPE_CONNECTOR_SOCKET)") }
        lastProblem = "no_path"
        return false
    }
    do {
        let fd = try ConnectorSocket.connect(path: path)
        ConnectorSocket.setReadTimeout(fd, seconds: appAnswerSeconds)
        appFD = fd
        appReader = ConnectorLineReader(fd: fd)
        lastProblem = ""
        note("connected to justScope")
        return true
    } catch let e as ConnectorSocketError {
        if lastProblem != e.code { note("app not running (\(e.code): \(e.detail))") }
        lastProblem = e.code
        return false
    } catch {
        return false
    }
}

func dropApp(_ why: String) {
    if let fd = appFD { close(fd) }
    appFD = nil
    appReader = nil
    note("justScope connection closed: \(why)")
}

/// A message expects an answer unless it is a well-formed notification (an object with a method and no id).
func expectsAnswer(_ line: String) -> Bool {
    guard let data = line.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any] else { return true }
    return object["id"] != nil || object["method"] == nil
}

/// Sends one message to the app; the answer, nil for a notification. Throws when the app has gone.
struct AppGone: Error {}
func viaApp(_ line: String) throws -> String? {
    guard let fd = appFD, let reader = appReader else { throw AppGone() }
    guard ConnectorSocket.writeLine(fd, line) else { throw AppGone() }
    guard expectsAnswer(line) else { return nil }
    guard let answer = reader.next() else { throw AppGone() }
    return answer
}

let localServer = ConnectorServer(toolSet: ConnectorReviewToolSet(), runner: ConnectorAppNotRunningRunner(), appVersion: "helper", log: { note($0) })
let localSession = ConnectorSession()
let input = ConnectorLineReader(fd: STDIN_FILENO)
note("started (socket \(socketPath.map { "\($0.utf8.count) bytes" } ?? "none"))")
_ = connectToApp()

while let line = input.next() {
    if line.isEmpty { continue }
    if line.contains("\"initialize\""), let d = line.data(using: .utf8),
       let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], o["method"] as? String == "initialize" {
        initializeLine = line
    }
    if appFD == nil, connectToApp(), let ini = initializeLine, ini != line {
        // The app opened after the handshake: give it the handshake first, and drop its answer.
        if (try? viaApp(ini)) == nil { dropApp("no answer to the replayed initialize") } else { note("initialize replayed to justScope") }
    }
    var answer: String?
    var answered = false
    if appFD != nil {
        do {
            answer = try viaApp(line)
            answered = true
        } catch {
            dropApp("justScope quit or did not answer")
        }
    }
    if !answered {
        answer = await localServer.handle(line: line, session: localSession)
    }
    if let answer {
        print(answer)
    }
}
note("standard input closed, exiting")
if let fd = appFD { close(fd) }
exit(0)
