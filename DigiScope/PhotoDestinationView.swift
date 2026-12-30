//
// File: DigiScope/PhotoDestinationView.swift
// Description: "Save photos on" screens (Design/Photo-Destination.md): the sheet with the choice
//              (Camera phone / Remote / Both), the RAW and video switches with their sizes, and the
//              queue state; and the banner shown on both screens while items wait to send, after a
//              problem, when storage is getting low, or after a setup is loaded (reminder).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
// Created: 2026-12-11
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): no banner in the column above
//               the photo (it moved the photo): TransferReminder over the control panel, TransferStripLine in the strip
//               below the photo; fit checks per kind (reminder 2 lines, strip 1 line)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): every colour from the theme's roles (Design/Themes.md)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               Mac wording: this Mac, macOS, Open System Settings
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): the reminder is opaque (it was see-through over the configuration, operator 2026-12-30)
//               and waits while Settings or the More… card is open, then shows in its place over the panel's top edge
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
    /// The session name while it is typed; applied on Return, and when the sheet closes.
    @State private var sessionDraft = ""

    private var settings: TransferSettings { service.status.settings }

    private func commitSession() {
        let typed = sessionDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed != settings.sessionName else { return }
        set { $0.sessionName = typed }
    }

    /// How the next photo will be named (the mode part depends on the shot, so it is left out here).
    private var exampleName: String {
        PhotoNamePattern.name(date: Date(), session: sessionDraft, mode: nil, number: 1, test: false)
    }

    private func set(_ change: (inout TransferSettings) -> Void) {
        var s = settings
        change(&s)
        service.changeSettings(s, from: from)
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    FitSegments(title: "Save photos on", selection: Binding(get: { settings.destination },
                                                                            set: { d in set { $0.destination = d } }),
                                segments: PhotoDestination.allCases.map { FitSegment(value: $0, label: $0.shownName) },
                                identifier: "destinationPicker")
                    .disabled(!connected)
                } header: {
                    Text("Save photos on")
                } footer: {
                    Text(explanation)
                }
                Section {
                    TextField("Session name, e.g. Jupiter 17 Dec", text: $sessionDraft)
                        .accessibilityIdentifier("photos.sessionName")
                        .submitLabel(.done)
                        .autocorrectionDisabled()
                        .onSubmit { commitSession() }
                        .disabled(!connected)
                    Toggle("Put photos in albums", isOn: Binding(get: { settings.useAlbums }, set: { v in set { $0.useAlbums = v } }))
                        .accessibilityIdentifier("photos.useAlbums")
                        .disabled(!connected)
                } header: {
                    Text("Names and albums")
                } footer: {
                    Text("Photos and videos are named like \(exampleName), with the shooting mode before the number. The session name is also in each photo's caption, so searching Photos for it finds them. Albums: \(settings.useAlbums ? PhotoNamePattern.album(session: sessionDraft, test: false) : String(localized: "off")). iOS asks once for access to sort them into albums; Limited access is enough.")
                }
                if settings.destination != .cameraPhone {
                    Section {
                        Toggle(isOn: Binding(get: { settings.sendRaw }, set: { v in set { $0.sendRaw = v } })) {
                            VStack(alignment: .leading) {
                                Text("Send RAW too")
                                Text("About 10 MB more per photo").font(.caption).foregroundStyle(.themeDim)
                            }
                        }
                        Toggle(isOn: Binding(get: { settings.sendVideo }, set: { v in set { $0.sendVideo = v } })) {
                            VStack(alignment: .leading) {
                                Text("Send videos too")
                                Text("Tens of MB per minute").font(.caption).foregroundStyle(.themeDim)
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
                    if let sending = service.status.sending { Text("Sending \(sending)", comment: "The argument is e.g. photo 1 of 3") }
                    if service.isRemote { LocalAccessLine() }
                    // accessNote and storageWarning are in the camera phone's language already; problem is English on the link.
                    if let note = service.status.accessNote, !service.isRemote { Text(verbatim: note).foregroundStyle(.themeWarning) }
                    if let problem = service.status.problem { Text(TransferStatus.shownProblem(problem)).foregroundStyle(.themeError) }
                    if let warning = service.status.storageWarning { Text(verbatim: warning).foregroundStyle(.themeWarning) }
                    if !connected { Text("Not connected to the camera phone").foregroundStyle(.themeDim) }
                }
            }
            .navigationTitle("Save photos on")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .onAppear {
            sessionDraft = settings.sessionName
            CaptureDiagnostics.mark("transfer: settings opened (\(from)): \(settings.summary)")
        }
        .onDisappear { commitSession() }
    }

    private var explanation: LocalizedStringResource {
        switch settings.destination {
        case .cameraPhone:
            return "Photos are saved on the camera phone only. You can review them only on the camera phone; to review on the remote too, choose Both."
        case .remote:
            return "Photos go to the remote (the iPhone or iPad used as the remote) and are not kept on the camera phone. Each one is deleted from the camera phone only after the remote has checked it arrived intact and saved it. While no remote is connected they wait on the camera phone. You can review them only on the remote. Sending photos over Wi-Fi uses more battery on both devices."
        case .both:
            return "Photos are saved on the camera phone and a copy goes to the remote, checked on arrival. You can review them on either device. Sending the copies over Wi-Fi uses more battery on both devices."
        }
    }
}

/// Remote: the explanation shown before the system's Photos question, only after a user choice or at
/// pairing (operator, 2026-12-11: never because a photo arrived). Continue shows the system prompt.
struct PhotosPrePromptView: View {
    @ObservedObject var service = PhotoTransferService.shared

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.badge.plus").font(.system(size: 44)).foregroundStyle(.themeAction)
            Text("Save photos on this \(DeviceKind.shortName)")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text(DeviceKind.isMac
                 ? "Photos from the camera phone are saved here, so justScope needs permission to add them to this Mac's Photos library. To sort them into albums, macOS also asks for access to the library."
                 : "Photos from the camera phone are saved here, so justScope needs permission to add them to your Photos library. To sort them into albums, iOS also asks for access to the library; with Limited access justScope sees only the photos it saved.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.themeDim)
            Button("Continue") { service.continueFromPrePrompt() }
                .buttonStyle(.borderedProminent)
            Button("Not now") { service.notNowFromPrePrompt() }
            Text("Until then, photos wait on the camera phone.")
                .font(.caption)
                .foregroundStyle(.themeDim)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.themePanel)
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
                Text(note.shownText).lineLimit(2).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if note.allowButton {
                    Button("Allow…") { service.offerPrePrompt() }
                } else {
                    Button(DeviceKind.isMac ? "Open System Settings" : "Open Settings") { service.openSettings() }
                }
            }
            .font(.caption)
            .foregroundStyle(.themeWarning)
        }
    }
}

/// One line on both screens: reminder, storage warning, problem, or "N waiting to send".
/// Self-check (operator rule 2026-12-11 23:22): the storage warning was cut off on a 320 pt wide phone
/// (2026-12-11). Each banner text is logged once with the width it got; if it needs more than its 2 lines
/// even at the smallest allowed size (80 % of caption), an error-level line says so. Main thread.
enum BannerFitCheck {
    private static var checked: Set<String> = []

    /// Smallest text size of the strip line (as PhotoInfoStrip's messages); the reminder allows 0.8.
    static let stripScale: CGFloat = 0.7

    /// The reminder with its typed name shortened to “…” (the name may be cut on screen; the rest must fit). Any
    /// language's quotes: “…” (English, Portuguese), „…“ (German, Czech), «…» (Build 7 German run: „…“ was missed).
    static func withoutName(_ text: String) -> String {
        text.replacingOccurrences(of: "[“„«][^”“»]*[”“»]", with: "“…”", options: .regularExpression)
    }

    /// Lines the text needs at `width` pt, at the smallest size allowed (`scale` of caption).
    static func linesNeeded(_ text: String, width: CGFloat, scale: CGFloat = 0.8) -> Int {
        let base = UIFont.preferredFont(forTextStyle: .caption1)
        let font = base.withSize(base.pointSize * scale)
        let rect = (text as NSString).boundingRect(with: CGSize(width: max(width, 1), height: .greatestFiniteMagnitude),
                                                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                    attributes: [.font: font], context: nil)
        return Int(ceil(rect.height / font.lineHeight - 0.01))
    }

    static func check(_ text: String, width: CGFloat, lines allowed: Int, scale: CGFloat = 0.8, what: String) {
        guard width > 0, checked.insert("\(what)|\(text)|\(Int(width))").inserted else { return }
        let lines = linesNeeded(text, width: width, scale: scale)
        if lines > allowed {
            CaptureDiagnostics.mark("layout self-check FAILED: transfer banner (\(what)) needs \(lines) lines at \(Int(width)) pt (\(allowed) shown), cut off: \"\(text)\"")
        } else {
            CaptureDiagnostics.mark("transfer banner shown at \(Int(width)) pt (\(what), \(lines) line\(lines == 1 ? "" : "s")): \"\(text)\"")
        }
    }
}

/// After a configuration is loaded: where photos are saved, with Change and OK. Shown over the top edge of the
/// control panel (never in the column above the photo, where it moved and resized the photo: final Build 5 device
/// run 2026-12-15), until OK or Change. Two lines at most; a long configuration name is cut in the middle.
/// Opaque, and held back while Settings or the More… card is open (operator 2026-12-30, iPhone 13: it "weirdly overlaps
/// the configuration and is semi transparent"): it appears once they close, in the same place. When it shows at all is
/// TransferReminderRule's.
struct TransferReminder: View {
    @ObservedObject var service = PhotoTransferService.shared
    /// What is open over the panel now ("Settings", "More… card"), nil when nothing is: the reminder waits meanwhile.
    var heldBy: String? = nil
    var openSettings: () -> Void

    var body: some View {
        if service.status.reminder != nil, let heldBy {
            Color.clear.frame(width: 0, height: 0)
                .onAppear { CaptureDiagnostics.mark("transfer: reminder waits while \(heldBy) is open") }
        } else if let reminder = service.status.reminder {
            HStack(spacing: 8) {
                // In the camera phone's language already (PhotoTransferService.remindAfterSetupLoaded).
                Text(verbatim: reminder)
                    // 3 lines: a language ~40% longer than English needs them at 320 pt (Build 7 long-language run:
                    // 3 lines at 164 pt). It lies over the control panel, so it never moves the photo.
                    .lineLimit(3)
                    .truncationMode(.middle)
                    .minimumScaleFactor(0.8)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width in
                        // The fixed words must fit; a long typed name is cut in the middle on purpose.
                        BannerFitCheck.check(BannerFitCheck.withoutName(reminder), width: width, lines: 3, what: "reminder")
                    }
                Spacer(minLength: 4)
                Button("Change") {
                    service.dismissReminder()
                    openSettings()
                }
                Button("OK") { service.dismissReminder() }
            }
            .font(.caption)
            .padding(8)
            // Opaque: the Panel colour with the Action colour's edge, so nothing behind shows through.
            .background(.themePanel, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.themeAction, lineWidth: 1).allowsHitTesting(false))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("transferReminder")
        }
    }
}

/// The transfer line in the strip below the photo (PhotoInfoStrip), from PhotoTransferService.stripLine.
struct TransferStripLine: View {
    let text: LocalizedStringResource
    let level: PhotoTransferService.StripLevel
    var open: () -> Void

    /// Below this width the line gives way (hidden, logged) instead of showing a sliver: a warning in full text took
    /// the strip and left it 2–4 pt, so the text was cut to nothing (device suite 2026-12-16, Build 6, iPhone 12:
    /// "needs 17 lines at 3 pt"). The warning shrinks to its icon after a few seconds and the line comes back.
    static let minWidth: CGFloat = 60
    @State private var width: CGFloat = 0
    @State private var gaveWay = false

    var body: some View {
        Button(action: open) {
            Text(text)
                .font(.caption)
                // English fits one line (PhotoTransferTest); a longer language may wrap to a second line inside the
                // strip's fixed height (Build 7 long-language run: "Allow Photos on this iPhone" needed 2 at 215 pt).
                .lineLimit(2)
                .minimumScaleFactor(BannerFitCheck.stripScale)
                .foregroundStyle(level == .problem ? .themeError : level == .warning ? .themeWarning : .themeDim)
                .opacity(width > 0 && width < Self.minWidth ? 0 : 1)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { newWidth in
                    width = newWidth
                    if newWidth > 0, newWidth < Self.minWidth {
                        if !gaveWay {
                            gaveWay = true
                            CaptureDiagnostics.mark("transfer banner (strip) gives way: \(Int(newWidth)) pt left beside the warnings (under \(Int(Self.minWidth)) pt): \"\(text.english)\"")
                        }
                        return
                    }
                    gaveWay = false
                    // The text as shown (in the phone's language): a long translation must fit too.
                    BannerFitCheck.check(text.shown, width: newWidth, lines: 2, scale: BannerFitCheck.stripScale, what: "strip")
                }
        }
        .buttonStyle(.plain)
        .accessibilityHidden(width > 0 && width < Self.minWidth)
    }
}
