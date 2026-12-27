//
// File: DigiScope/Connector/ConnectorScreen.swift
// Description: The assistants screen (Design/Mac-Local-Connector.md §2.3), reached from the review module's More menu
//              and the Photo menu's "Assistants…" command on the Mac:
//              - the state: listening, or not listening and why (off, not a Mac, no app group in this build, failed);
//              - On / off, and a Stop button that refuses every assistant request at once and survives a relaunch
//                (Resume undoes it);
//              - the setup text to copy for Claude Desktop, ChatGPT for Mac, Antigravity, Gemini CLI and Claude Code.
//                Copy only: justScope never writes another app's settings;
//              - the last 20 requests: time, assistant, tool and what was decided.
//              Fits a 320 pt Display Zoom phone, an iPad and a Mac window. Every text is translatable (string
//              literals and String(localized:)); snippets, tool names and assistants' names are shown verbatim.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06)
// Created: 2026-12-15
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               assistants-off-by-default): "What an assistant can do" first, with Turn on while off; copying
//               setup text records Assistants as used
//

import SwiftUI
import UIKit

/// How one assistant is set up: the steps in words and the text to copy.
struct ConnectorSetupText: Identifiable {
    let id: String
    /// The assistant's product name (not translated).
    let name: String
    let steps: String
    let snippet: String

    static func all(helper: String) -> [ConnectorSetupText] {
        let quoted = helper.contains(" ") ? "\"\(helper)\"" : helper
        return [
            ConnectorSetupText(
                id: "claudeDesktop", name: "Claude Desktop",
                steps: String(localized: "In Claude, choose Settings, then Developer, then Edit Config. Add this to the file (inside \"mcpServers\" if it already has one), save it, then quit Claude and open it again.",
                              comment: "Connector setup steps for Claude Desktop. Settings, Developer and Edit Config are Claude's own menu names, in English."),
                snippet: "{\n  \"mcpServers\": {\n    \"justscope\": {\n      \"command\": \"\(helper)\"\n    }\n  }\n}"),
            ConnectorSetupText(
                id: "chatgpt", name: "ChatGPT for Mac",
                steps: String(localized: "In ChatGPT, open Settings, then MCP servers, then Add server. Choose STDIO, paste this as the command, save, then choose Restart.",
                              comment: "Connector setup steps for the ChatGPT Mac app. Settings, MCP servers, Add server, STDIO and Restart are ChatGPT's own names, in English."),
                snippet: helper),
            ConnectorSetupText(
                id: "antigravity", name: "Antigravity",
                steps: String(localized: "Run this in Terminal. Or, in Antigravity, open Customizations, then Installed, then MCP Servers, and add a server with this command.",
                              comment: "Connector setup steps for Google Antigravity. Customizations, Installed and MCP Servers are Antigravity's own names, in English."),
                snippet: "agy mcp add justscope -- \(quoted)"),
            ConnectorSetupText(
                id: "geminiCLI", name: "Gemini CLI",
                steps: String(localized: "Add this to the file .gemini/settings.json in your home folder (inside \"mcpServers\" if it already has one), then start Gemini CLI again.",
                              comment: "Connector setup steps for Gemini CLI. The file name is not translated."),
                snippet: "{\n  \"mcpServers\": {\n    \"justscope\": {\n      \"command\": \"\(helper)\"\n    }\n  }\n}"),
            ConnectorSetupText(
                id: "claudeCode", name: "Claude Code",
                steps: String(localized: "Run this in Terminal.", comment: "Connector setup step for Claude Code."),
                snippet: "claude mcp add justscope -- \(quoted)"),
        ]
    }
}

struct ConnectorScreen: View {
    @ObservedObject private var center = ConnectorCenter.shared
    @State private var copied: String?

    var body: some View {
        ThemedList {
            #if targetEnvironment(macCatalyst)
            aboutSection
            #endif
            statusSection
            setupSection
            recentSection
        }
        .navigationTitle(Text("Assistants", comment: "Title of the screen where assistants (Claude, ChatGPT…) are connected to justScope."))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("connector.screen")
        .onAppear { CaptureDiagnostics.mark("connector: screen shown (\(stateLog), \(center.stopped ? "stopped" : "not stopped"), \(center.recent.count) recent request(s))") }
    }

    // MARK: What Assistants is, and Turn on

    #if targetEnvironment(macCatalyst)
    /// What an assistant can and can't do, in plain words, and a clear Turn on while it is off (operator 2026-12-27:
    /// off by default, but clear that it is available and how to turn it on).
    private var aboutSection: some View {
        Section {
            Text("With Assistants on, an AI assistant app on this Mac (such as Claude Desktop or ChatGPT for Mac) can help you sort your photos. It can see your photo list and how each photo was taken, open a photo here, flag or reject photos, and apply edits. It can't see the pictures themselves or where they were taken, and it can never delete, share or send a photo. Undoing an edit always asks you first. Nothing leaves this Mac unless the assistant app sends it on, and that app's own privacy policy then applies.",
                 comment: "Assistants screen: what an assistant can and can't do. Claude Desktop and ChatGPT for Mac are product names.")
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("connector.about")
            if !center.enabled {
                Text("Assistants is off until you turn it on.", comment: "Assistants screen, while Assistants is off.")
                    .font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("connector.offNote")
                Button {
                    center.setEnabled(true, from: "the Turn on button")
                } label: {
                    Label { Text("Turn on Assistants", comment: "Button on the Assistants screen while it is off.") } icon: { Image(systemName: "power") }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("connector.turnOn")
                Text("Then set up your assistant app with the steps below.", comment: "Assistants screen, under Turn on.")
                    .font(.footnote)
                    .foregroundStyle(.themeDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("What an assistant can do", comment: "Section header on the Assistants screen.")
        }
    }
    #endif

    // MARK: Status, on/off, Stop

    private var statusSection: some View {
        Section {
            // stateText, setup.steps and decisionText are translated where they are made (String(localized:)).
            Label { Text(verbatim: stateText).fixedSize(horizontal: false, vertical: true) } icon: {
                Image(systemName: center.state == .listening ? "dot.radiowaves.left.and.right" : "pause.circle")
                    .foregroundStyle(center.state == .listening ? .themeOn : .themeDim)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("connector.state")

            Toggle(isOn: Binding(get: { center.enabled }, set: { center.setEnabled($0) })) {
                Text("Let assistants on this Mac use justScope", comment: "Switch on the assistants screen.")
            }
            .accessibilityIdentifier("connector.enabled")

            if center.stopped {
                Text("Stopped: every assistant request is refused until you resume.", comment: "Shown on the assistants screen after Stop was pressed.")
                    .foregroundStyle(.themeError)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("connector.stoppedNote")
                Button {
                    center.resume()
                } label: {
                    Label { Text("Resume", comment: "Button: let assistants use justScope again after Stop.") } icon: { Image(systemName: "play.circle") }
                }
                .accessibilityIdentifier("connector.resume")
            } else {
                Button(role: .destructive) {
                    center.stop()
                } label: {
                    Label { Text("Stop all assistants now", comment: "Button: refuse every assistant request at once.") } icon: { Image(systemName: "stop.circle.fill") }
                }
                .accessibilityIdentifier("connector.stop")
            }
        } header: {
            Text("Status", comment: "Section header on the assistants screen.")
        } footer: {
            Text("Deleting, sharing and sending photos are never available to assistants. Reverting an edit always asks you here first.",
                 comment: "Footer under the assistants screen's status.")
        }
    }

    private var stateText: String {
        switch center.state {
        case .listening:
            return String(localized: "Listening: assistants on this Mac can reach justScope.", comment: "Assistants screen state.")
        case .off:
            return String(localized: "Off: assistants can't reach justScope.", comment: "Assistants screen state.")
        case .notMac:
            return String(localized: "Not listening: assistants connect to justScope on a Mac.", comment: "Assistants screen state on iPhone and iPad.")
        case .noAppGroup:
            return String(localized: "Not listening: this build can't share a folder with its helper. That comes with the signed Mac app.",
                          comment: "Assistants screen state in an unsigned build (no App Group).")
        case .failed(let detail):
            return String(localized: "Not listening: \(detail)", comment: "Assistants screen state when listening failed; the detail is technical.")
        }
    }

    private var stateLog: String {
        switch center.state {
        case .listening: return "listening"
        case .off: return "off"
        case .notMac: return "not a Mac"
        case .noAppGroup: return "no app group"
        case .failed(let d): return "failed: \(d)"
        }
    }

    // MARK: Setup text

    private var setupSection: some View {
        Section {
            if !center.helperInstalled {
                Text("This build doesn't contain the helper yet. It comes with the signed Mac app; until then these steps won't connect.",
                     comment: "Note on the assistants screen when the helper program is missing.")
                    .font(.footnote)
                    .foregroundStyle(.themeWarning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("connector.noHelper")
            }
            ForEach(ConnectorSetupText.all(helper: center.helperPath)) { setup in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: setup.steps)
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: setup.snippet)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .padding(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.themeText.opacity(0.12), in: .rect(cornerRadius: 6))
                            .accessibilityIdentifier("connector.snippet.\(setup.id)")
                        Button {
                            UIPasteboard.general.string = setup.snippet
                            copied = setup.id
                            CaptureDiagnostics.mark("connector: setup text copied for \(setup.name) (\(setup.snippet.count) characters)")
                            center.noteUsed("setup text copied")
                        } label: {
                            Label {
                                copied == setup.id ? Text("Copied", comment: "Shown after the setup text was copied.")
                                                   : Text("Copy", comment: "Button: copy the setup text.")
                            } icon: { Image(systemName: copied == setup.id ? "checkmark" : "doc.on.doc") }
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("connector.copy.\(setup.id)")
                    }
                    .padding(.vertical, 4)
                } label: {
                    Text(verbatim: setup.name)
                        .accessibilityIdentifier("connector.setup.\(setup.id)")
                }
            }
        } header: {
            Text("Set up an assistant", comment: "Section header on the assistants screen.")
        } footer: {
            Text("justScope only gives you the text to copy. It never changes another app's settings.",
                 comment: "Footer under the setup steps on the assistants screen.")
        }
    }

    // MARK: Recent requests

    private var recentSection: some View {
        Section {
            if center.recent.isEmpty {
                Text("No requests yet.", comment: "Assistants screen: no assistant has asked anything yet.")
                    .foregroundStyle(.themeDim)
                    .accessibilityIdentifier("connector.recent.empty")
            } else {
                ForEach(Array(center.recent.enumerated()), id: \.offset) { index, r in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(verbatim: r.tool).font(.callout.monospaced())
                            Spacer(minLength: 4)
                            Text(r.time, style: .time).font(.caption).foregroundStyle(.themeDim) // l10n-exempt: a clock time, formatted by the system in the phone's language
                        }
                        HStack {
                            Text(verbatim: r.client).font(.caption)
                            Text(verbatim: "·").font(.caption).foregroundStyle(.themeDim)
                            Text(verbatim: Self.decisionText(r)).font(.caption).foregroundStyle(Self.isRefused(r) ? .themeError : .themeDim)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("connector.recent.\(index)")
                }
            }
        } header: {
            Text("Last requests", comment: "Section header: the last 20 assistant requests.")
        }
    }

    static func isRefused(_ r: ConnectorCallRecord) -> Bool { r.decision.hasPrefix("refused") || r.result.hasPrefix("error") }

    /// What was decided, in the user's words.
    static func decisionText(_ r: ConnectorCallRecord) -> String {
        switch r.decision {
        case "ran":
            return r.result == "ok" ? String(localized: "Done", comment: "Assistant request result: done.")
                                    : String(localized: "Failed", comment: "Assistant request result: allowed but failed.")
        case "asked:allowed":
            return r.result == "ok" ? String(localized: "Allowed by you", comment: "Assistant request result: you allowed it.")
                                    : String(localized: "Allowed, but failed", comment: "Assistant request result.")
        case "asked:refused": return String(localized: "Not allowed by you", comment: "Assistant request result: you chose Don't allow.")
        case "asked:timeout": return String(localized: "No answer: not done", comment: "Assistant request result: the question timed out.")
        case "asked:stopped", "refused:stopped": return String(localized: "Refused: stopped", comment: "Assistant request result: refused because of Stop.")
        case "refused:not_for_assistants": return String(localized: "Refused: not for assistants", comment: "Assistant request result: delete, share or send.")
        case "refused:bad_arguments": return String(localized: "Refused: bad request", comment: "Assistant request result.")
        case "refused:unknown_tool": return String(localized: "Refused: unknown request", comment: "Assistant request result.")
        default: return String(localized: "Refused", comment: "Assistant request result.")
        }
    }
}
