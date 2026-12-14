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
                    if service.isRemote { LocalAccessLine() }
                    if let note = service.status.accessNote, !service.isRemote { Text(note).foregroundStyle(.orange) }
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

/// Remote: the explanation shown before the system's Photos question, only after a user choice or at
/// pairing (operator, 2026-12-11: never because a photo arrived). Continue shows the system prompt.
struct PhotosPrePromptView: View {
    @ObservedObject var service = PhotoTransferService.shared

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.badge.plus").font(.system(size: 44)).foregroundStyle(.blue)
            Text("Save photos on this \(DeviceKind.isPad ? "iPad" : "iPhone")")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text("Photos from the camera phone are saved here, so justScope needs permission to add them to your Photos library. It can only add photos; it can't see your library.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Continue") { service.continueFromPrePrompt() }
                .buttonStyle(.borderedProminent)
            Button("Not now") { service.notNowFromPrePrompt() }
            Text("Until then, photos wait on the camera phone.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        // Large too: half of a 693 pt screen (Display Zoom) is tight with larger text.
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled()
    }
}

/// Remote: "N waiting on the camera phone – allow …" with Allow… or Open Settings.
struct LocalAccessLine: View {
    @ObservedObject var service = PhotoTransferService.shared

    var body: some View {
        if let note = service.localAccessNote {
            HStack(spacing: 8) {
                Text(note.text).lineLimit(2).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if note.allowButton {
                    Button("Allow…") { service.offerPrePrompt() }
                } else {
                    Button("Open Settings") { service.openSettings() }
                }
            }
            .font(.caption)
            .foregroundStyle(.orange)
        }
    }
}

/// One line on both screens: reminder, storage warning, problem, or "N waiting to send".
/// Self-check (operator rule 2026-12-11 23:22): the storage warning was cut off on a 320 pt wide phone
/// (2026-12-11). Each banner text is logged once with the width it got; if it needs more than its 2 lines
/// even at the smallest allowed size (80 % of caption), an error-level line says so. Main thread.
enum BannerFitCheck {
    private static var checked: Set<String> = []

    /// Lines the text needs at `width` pt, at the smallest size the banner allows.
    static func linesNeeded(_ text: String, width: CGFloat) -> Int {
        let base = UIFont.preferredFont(forTextStyle: .caption1)
        let font = base.withSize(base.pointSize * 0.8)
        let rect = (text as NSString).boundingRect(with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude),
                                                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                    attributes: [.font: font], context: nil)
        return Int(ceil(rect.height / font.lineHeight - 0.01))
    }

    static func check(_ text: String, width: CGFloat) {
        guard width > 0, checked.insert("\(text)|\(Int(width))").inserted else { return }
        let lines = linesNeeded(text, width: width)
        if lines > 2 {
            CaptureDiagnostics.mark("layout self-check FAILED: transfer banner needs \(lines) lines at \(Int(width)) pt (2 shown), cut off: \"\(text)\"")
        } else {
            CaptureDiagnostics.mark("transfer banner shown at \(Int(width)) pt (\(lines) line\(lines == 1 ? "" : "s")): \"\(text)\"")
        }
    }
}

struct TransferBanner: View {
    @ObservedObject var service = PhotoTransferService.shared
    var openSettings: () -> Void

    var body: some View {
        let status = service.status
        if service.isRemote, service.localAccessNote != nil, status.reminder == nil {
            // This device may not add photos yet: its own line, with the way to fix it.
            LocalAccessLine().padding(.horizontal)
        } else if let reminder = status.reminder {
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
        } else if let text = status.storageWarning ?? status.accessNote ?? status.problem ?? status.waitingText {
            let shown = status.sending.map { "\(text) · sending \($0)" } ?? text
            Button(action: openSettings) {
                Text(shown)
                    .font(.caption)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(status.storageWarning != nil || status.accessNote != nil ? .orange : status.problem != nil ? .red : .secondary)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width in
                        BannerFitCheck.check(shown, width: width)
                    }
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
        }
    }
}
