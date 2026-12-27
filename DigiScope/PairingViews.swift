//
// File: DigiScope/PairingViews.swift
// Description: The pairing screens (Design/Pairing.md; operator 2026-12-27: "a matching code showing on each at pairing
//              time should confirm"):
//              - PairingAllowCard: the camera phone's "Allow <remote> to control this camera?" card with the 4-digit code
//                in large digits, "Check that the remote shows the same code.", Deny and Allow. Shown above everything,
//                the mounting screen included (its two buttons take taps there).
//              - RemotePairingPanel: on the remote while not connected: the code while pairing ("Pairing with <camera>",
//                Cancel), "Checking the pairing…", why a camera refused, and the camera phones nearby with Pair/Connect.
//              - PairedPhonesSheet: ⋯ → About and diagnostics → Paired phones…: each paired device with Forget.
//              Every tap is logged (names only; the code never goes to the log). Accessibility identifiers for UI tests.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairing)
// Created: 2026-12-27
//

import SwiftUI

/// The code in large digits, the same look on both devices (spaced so 4 digits read at a glance, monospaced so the two
/// screens line up when held side by side).
struct PairingCodeText: View {
    let code: String
    var body: some View {
        Text(verbatim: code.map(String.init).joined(separator: " "))
            .font(.system(size: 52, weight: .bold, design: .monospaced))
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .accessibilityLabel(Text("Code \(code.map(String.init).joined(separator: " "))"))
            .accessibilityIdentifier("pairing.code")
    }
}

/// Camera phone: a remote asks to pair. Deny / Allow (Design/Pairing.md → Screens).
struct PairingAllowCard: View {
    let prompt: RemoteLink.PairingPrompt
    let answer: (Bool) -> Void

    var body: some View {
        ZStack {
            // The screen behind is dimmed with the theme's background, so the card stands out in every theme.
            Rectangle().fill(.themeBackground).opacity(0.7).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Allow \(prompt.peerName) to control this camera?")
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PairingCodeText(code: prompt.code)
                Text("Check that the remote shows the same code.")
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if prompt.answered {
                    ProgressView()
                    Text("Waiting for the remote…").font(.footnote).foregroundStyle(.themeDim)
                } else {
                    HStack(spacing: 12) {
                        Button(role: .cancel) { answer(false) } label: {
                            Text("Deny").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("pairing.deny")
                        Button { answer(true) } label: {
                            Text("Allow").bold().frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("pairing.allow")
                    }
                    .controlSize(.large)
                }
            }
            .padding(20)
            .frame(maxWidth: 420)
            .background(RoundedRectangle(cornerRadius: 18).fill(.themePanel))
            .foregroundStyle(.themeText)
            .padding(16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pairing.allowCard")
        .onAppear { CaptureDiagnostics.mark("pairing: Allow card shown for \(prompt.peerName) (camera phone)") }
    }
}

/// Remote, not connected: pairing, refusals and the camera phones nearby (Design/Pairing.md → Screens).
struct RemotePairingPanel: View {
    @ObservedObject var link: RemoteLink
    /// At most this many cameras are listed, paired ones first, so the panel fits a 320 x 693 pt phone.
    static let maxListed = 5

    var body: some View {
        VStack(spacing: 10) {
            if let prompt = link.pairingPrompt {
                VStack(spacing: 10) {
                    Text("Pairing with \(prompt.peerName)").font(.headline).multilineTextAlignment(.center)
                    PairingCodeText(code: prompt.code)
                    Text("Check that the camera phone shows the same code, then tap Allow there.")
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Cancel") { link.answerPairing(false, by: "the remote's Cancel") }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("pairing.cancel")
                }
                .padding(.horizontal)
            } else if let peer = link.checkingPairingWith {
                Text("Checking the pairing with \(peer)…").font(.headline).multilineTextAlignment(.center)
            } else {
                if let notice = link.pairingNotice {
                    Text(verbatim: Self.noticeText(notice))  // already in the phone's language (String(localized:))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.themeWarning)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal)
                        .accessibilityIdentifier("pairing.notice")
                }
                if !link.nearbyCameras.isEmpty {
                    nearbyList
                }
            }
        }
    }

    private var nearbyList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Camera phones nearby").font(.subheadline.bold())
            ForEach(link.nearbyCameras.prefix(Self.maxListed)) { camera in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: camera.name).lineLimit(1).minimumScaleFactor(0.8)
                        if camera.cameraID == nil {
                            Text("Needs a newer justScope to pair").font(.caption).foregroundStyle(.themeDim)
                        } else if camera.paired {
                            Text("Paired").font(.caption).foregroundStyle(.themeDim)
                        }
                    }
                    Spacer(minLength: 4)
                    if camera.cameraID != nil {
                        if camera.paired {
                            Button("Connect") { link.connect(to: camera) }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("pairing.connect.\(camera.name)")
                        } else {
                            Button("Pair") { link.pair(with: camera) }
                                .buttonStyle(.borderedProminent)
                                .accessibilityIdentifier("pairing.pair.\(camera.name)")
                        }
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 10)
                .background(RoundedRectangle(cornerRadius: 10).fill(.themeChip))
            }
        }
        .frame(maxWidth: 420)
        .padding(.horizontal)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pairing.nearby")
    }

    /// Why the last camera refused, in plain words (Design/Pairing.md → Remote: refused).
    static func noticeText(_ n: RemoteLink.PairingNotice) -> String {
        switch n.reason {
        case .notPaired: return String(localized: "\(n.peerName) is not paired with this remote. Tap Pair to pair them.")
        case .wrongKey: return String(localized: "\(n.peerName) was paired again or forgotten. Tap Pair to pair them again.")
        case .declined: return String(localized: "\(n.peerName) did not allow this remote.")
        case .busy: return String(localized: "\(n.peerName) is connected to another remote.")
        case .otherVersion: return String(localized: "\(n.peerName) runs a different version of justScope. Update justScope on both devices.")
        case .broken: return String(localized: "Pairing with \(n.peerName) failed. Try again.")
        case .noAnswer: return String(localized: "No answer from \(n.peerName). Try again, and keep justScope open on it.")
        }
    }
}

/// ⋯ → About and diagnostics → Paired phones…: the paired devices, each with Forget (Design/Pairing.md → Screens).
struct PairedPhonesSheet: View {
    @ObservedObject var link: RemoteLink
    /// Which screen opened it, for the log.
    var openedFrom: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Read again whenever a pairing is kept or forgotten (pairingsChanged).
        let _ = link.pairingsChanged
        let list = link.pairings
        NavigationStack {
            List {
                if list.isEmpty {
                    Text("No paired phones yet. A remote pairs with a camera phone the first time they connect: both show the same code, and the camera phone's Allow confirms it.")
                        .foregroundStyle(.themeDim)
                } else {
                    Section {
                        ForEach(list) { pairing in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: pairing.name)
                                    Text(pairing.role == "camera" ? "Camera phone, paired \(pairing.pairedAt.formatted(date: .abbreviated, time: .omitted))"
                                                                  : "Remote, paired \(pairing.pairedAt.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.caption).foregroundStyle(.themeDim)
                                }
                                Spacer()
                                Button("Forget", role: .destructive) {
                                    CaptureDiagnostics.mark("pairing: Forget tapped for \(pairing.name) (\(openedFrom))")
                                    link.forgetPairing(pairing)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("pairing.forget.\(pairing.name)")
                            }
                        }
                    } footer: {
                        Text("A forgotten phone has to pair again, with the code, before it can connect.")
                    }
                }
            }
            .navigationTitle("Paired phones")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("pairing.done")
                }
            }
        }
        .onAppear { CaptureDiagnostics.mark("pairing: Paired phones opened (\(openedFrom)), \(list.count) paired") }
    }
}
