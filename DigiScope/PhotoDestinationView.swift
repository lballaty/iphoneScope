//
// File: DigiScope/PhotoDestinationView.swift
// Description: "Save photos on" screens (Design/Photo-Destination.md): the sheet with the choice
//              (Camera phone / Remote / Both), the RAW and video switches with their sizes, and the
//              queue state; and the banner shown on both screens while items wait to send, after a
//              problem, when storage is getting low, or after a setup is loaded (reminder).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
// Created: 2026-12-11
//

import SwiftUI

/// The setting, from the camera phone or the remote. On the remote it is sent to the camera phone,
/// which holds it.
struct PhotoDestinationSheet: View {
    @ObservedObject var service = PhotoTransferService.shared
    /// "camera phone" or "remote", for the log.
    let from: String
    var connected: Bool = true
    @Environment(\.dismiss) private var dismiss

    private var settings: TransferSettings { service.status.settings }

    private func set(_ change: (inout TransferSettings) -> Void) {
        var s = settings
        change(&s)
        service.changeSettings(s, from: from)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Save photos on", selection: Binding(get: { settings.destination },
                                                                set: { d in set { $0.destination = d } })) {
                        ForEach(PhotoDestination.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!connected)
                } header: {
                    Text("Save photos on")
                } footer: {
                    Text(explanation)
                }
                if settings.destination != .cameraPhone {
                    Section {
                        Toggle(isOn: Binding(get: { settings.sendRaw }, set: { v in set { $0.sendRaw = v } })) {
                            VStack(alignment: .leading) {
                                Text("Send RAW too")
                                Text("About 10 MB more per photo").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Toggle(isOn: Binding(get: { settings.sendVideo }, set: { v in set { $0.sendVideo = v } })) {
                            VStack(alignment: .leading) {
                                Text("Send videos too")
                                Text("Tens of MB per minute").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        Text("Also send")
                    } footer: {
                        Text("Photos, stacks and bursts are always sent (each about 1–6 MB). Anything not sent stays on the camera phone.")
                    }
                }
                Section("Now") {
                    Text(service.status.waitingText ?? "Nothing waiting to send")
                    if let sending = service.status.sending { Text("Sending \(sending)") }
                    if let problem = service.status.problem { Text(problem).foregroundStyle(.red) }
                    if let warning = service.status.storageWarning { Text(warning).foregroundStyle(.orange) }
                    if !connected { Text("Not connected to the camera phone").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Save photos on")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .onAppear { CaptureDiagnostics.mark("transfer: settings opened (\(from)): \(settings.summary)") }
    }

    private var explanation: String {
        switch settings.destination {
        case .cameraPhone:
            return "Photos are saved on the camera phone only, as before."
        case .remote:
            return "Photos go to the remote (the iPhone or iPad used as the remote) and are not kept on the camera phone. Each one is deleted from the camera phone only after the remote has checked it arrived intact and saved it. While no remote is connected they wait on the camera phone."
        case .both:
            return "Photos are saved on the camera phone and a copy goes to the remote, checked on arrival."
        }
    }
}

/// One line on both screens: reminder, storage warning, problem, or "N waiting to send".
struct TransferBanner: View {
    @ObservedObject var service = PhotoTransferService.shared
    var openSettings: () -> Void

    var body: some View {
        let status = service.status
        if let reminder = status.reminder {
            HStack(spacing: 8) {
                Text(reminder).lineLimit(2).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Button("Change", action: openSettings)
                Button("OK") { service.dismissReminder() }
            }
            .font(.caption)
            .padding(8)
            .background(Color.blue.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal)
        } else if let text = status.storageWarning ?? status.problem ?? status.waitingText {
            Button(action: openSettings) {
                Text(status.sending.map { "\(text) · sending \($0)" } ?? text)
                    .font(.caption)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(status.storageWarning != nil ? .orange : status.problem != nil ? .red : .secondary)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
        }
    }
}
