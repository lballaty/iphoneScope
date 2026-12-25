//
// File: DigiScope/DiagnosticsNoteSheet.swift
// Description: The first step of "Send diagnostics" (operator 2026-12-17: "as simply as possible ... the contextual
//              information can be added by the user as text"). One screen: an optional "What happened?" box and
//              Send. The note goes into the package (note.txt) and into the Mail message. When Mail is not set
//              up on the device, the screen says where to send the file and offers Copy address, because the
//              share sheet that follows has no recipient. The always-on log records only the note's length,
//              never its words.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, feat/focusloupesendreport)
// Created: 2026-12-17
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the sheet in the theme (ThemedForm)
//

import SwiftUI
import UIKit

struct DiagnosticsNoteSheet: View {
    /// Mail is set up, so Send opens a ready message; otherwise the share sheet follows.
    var mailAvailable: Bool
    /// Test mode (-diagSendDiagnostics): the note to type and send by itself, unattended.
    var testNote: String?
    var send: (String) -> Void
    var cancel: () -> Void

    @State private var note = ""
    @State private var copied = false
    @FocusState private var editing: Bool

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    TextEditor(text: $note)
                        .frame(minHeight: 120)
                        .focused($editing)
                        .accessibilityIdentifier("diagnostics.note")
                        .accessibilityLabel(Text("What happened"))
                } header: {
                    Text("What happened, and roughly when? (optional)")
                } footer: {
                    Text("Your note and the app's log go to justScope support. No photos are included.")
                }
                if !mailAvailable {
                    Section {
                        Text("Mail is not set up on this device. Next, choose how to send the file, and send it to:")
                        Text(verbatim: DiagnosticsSupport.supportAddress)
                            .font(.body.monospaced())
                            .textSelection(.enabled)
                        Button(copied ? "Address copied" : "Copy address", systemImage: copied ? "checkmark" : "doc.on.doc") {
                            UIPasteboard.general.string = DiagnosticsSupport.supportAddress
                            copied = true
                            CaptureDiagnostics.mark("diagnostics: support address copied")
                        }
                        .accessibilityIdentifier("diagnostics.copyAddress")
                    }
                }
            }
            .navigationTitle(Text("Send diagnostics"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: cancel).accessibilityIdentifier("diagnostics.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") { send(note) }.accessibilityIdentifier("diagnostics.send")
                }
            }
        }
        .onAppear {
            editing = testNote == nil
            guard let testNote else { return }
            note = testNote
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                CaptureDiagnostics.mark("diagnostics: note screen sent by -diagSendDiagnostics (test)")
                send(note)
            }
        }
    }
}
