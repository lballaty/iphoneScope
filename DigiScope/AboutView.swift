//
// File: DigiScope/AboutView.swift
// Description: The About sheet (operator 2026-12-16: "there is no about for the app so I can't check to see what
//              version I have"): version, build number and build date (AppVersion.swift). Opened from "About
//              justScope" in the ⋯ menu of the camera phone and the remote (iPhone and iPad), and from the app menu on
//              the Mac. Opening it logs "about opened (<where>): 1.0 (5), built …", as a warning when the build has no
//              date stamp. Checked by DigiScopeUITests/AboutTests.swift.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-16)
// Created: 2026-12-16
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): colours from the theme's roles (Design/Themes.md)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): Mac Help → Send feedback; the About hint names Send feedback too
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               publisherlink): "by SearchingFool Publishing" is a link to the publisher's applications page (PublisherLinks.swift)
//

import SwiftUI

/// Opens the About sheet from the Mac's app menu (the screens' ⋯ menus use their own state).
final class AboutPresenter: ObservableObject {
    static let shared = AboutPresenter()
    @Published var isShown = false
}

#if targetEnvironment(macCatalyst)
/// The Mac's "About justScope" item: the same sheet as on iPhone and iPad, with the build date the system panel lacks.
struct AboutCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About justScope") { AboutPresenter.shared.isShown = true }
        }
        // Help → Send diagnostics (2026-12-17): the Mac had no way to send its log.
        CommandGroup(after: .help) {
            Button("Send diagnostics") {
                DiagnosticsSender.shared.send(summary: { DiagnosticsSender.baseSummary() + "Opened from: Mac Help menu\n" })
            }
            // Help → Send feedback (build 10): an idea, a problem or praise by e-mail, no log attached.
            Button("Send feedback") { FeedbackSender.shared.start(from: "Mac Help menu") }
        }
    }
}
#endif

/// What to read out when asked "which version do you have?".
struct AboutView: View {
    /// Which screen opened it, for the log: "camera phone", "remote", "iPad remote", "Mac".
    var openedFrom: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    private let info = AppVersion.current

    /// Opens the publisher's page in the system browser and logs the screen only (no personal data).
    private func openPublisherPage() {
        let screen = "About, \(openedFrom)"
        guard let url = PublisherLinks.appsPage else {
            CaptureDiagnostics.mark("publisher page address invalid (\(screen))", level: .error)
            return
        }
        CaptureDiagnostics.mark(PublisherLinks.logText(screen: screen), level: .info)
        openURL(url) { accepted in
            if !accepted { CaptureDiagnostics.mark("publisher page did not open (\(screen))", level: .warning) }
        }
    }

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    VStack(spacing: 6) {
                        Image(systemName: "scope").font(.system(size: 44)).foregroundStyle(.tint)
                        Text(verbatim: "justScope").font(.title2.bold())
                        // The publisher's applications page (PublisherLinks.swift), in the default browser on the Mac.
                        Button {
                            openPublisherPage()
                        } label: {
                            Text("by SearchingFool Publishing").font(.subheadline).underline()
                                .foregroundStyle(.themeAction)
                                .multilineTextAlignment(.center)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("SearchingFool Publishing, opens the website"))
                        .accessibilityAddTraits(.isLink)
                        .accessibilityIdentifier("about.publisher")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                Section {
                    LabeledContent("Version") { Text(verbatim: info.version).accessibilityIdentifier("about.version") }
                    LabeledContent("Build") { Text(verbatim: info.build).accessibilityIdentifier("about.build") }
                    LabeledContent("Built") {
                        if let date = info.buildDate {
                            Text(verbatim: date).accessibilityIdentifier("about.date")
                        } else {
                            Text("Unknown").accessibilityIdentifier("about.date")
                        }
                    }
                    LabeledContent("Revision") {
                        if let revision = info.revision {
                            Text(verbatim: revision).accessibilityIdentifier("about.revision")
                        } else {
                            Text("Unknown").accessibilityIdentifier("about.revision")
                        }
                    }
                }
                Section {
                    NavigationLink("Release Notes") {
                        ReleaseNotesView()
                    }
                    .accessibilityIdentifier("about.releaseNotes")
                    Text("Quote the version, build and revision when reporting a problem. Send diagnostics and Send feedback in the ⋯ menu include them.")
                        .font(.footnote).foregroundStyle(.themeDim)
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("about.done")
                }
            }
        }
        .onAppear {
            CaptureDiagnostics.mark("about opened (\(openedFrom)): \(info.logText)",
                                    level: info.buildDate == nil ? .warning : .info)
        }
    }
}

private struct ReleaseNotesView: View {
    var body: some View {
        ThemedList {
            if ReleaseNotes.history.isEmpty {
                Text("Release notes are unavailable.")
            }
            ForEach(ReleaseNotes.history) { release in
                Section {
                    ForEach(release.changes.indices, id: \.self) { index in
                        Text(verbatim: release.changes[index])
                            .accessibilityIdentifier("releaseNotes.\(release.build).\(index)")
                    }
                } header: {
                    Text(verbatim: release.id)
                }
            }
        }
        .navigationTitle("Release Notes")
    }
}
