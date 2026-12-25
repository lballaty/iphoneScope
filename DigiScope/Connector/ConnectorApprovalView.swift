//
// File: DigiScope/Connector/ConnectorApprovalView.swift
// Description: The approval card (Design/Mac-Local-Connector.md §4.2): when an assistant asks for something that
//              always needs the user (revert_edit), justScope shows which assistant, what it wants to do and to which
//              photo (when it was taken, its size), with Allow and Don't allow. No answer before the countdown ends
//              counts as Don't allow. Requests that arrive meanwhile wait and are shown one at a time ("N more
//              waiting"). "Stop all assistants" refuses this one and every waiting one, and keeps assistants stopped.
//              Drawn over the whole app, so it is never hidden behind another screen; fits 320 × 693 pt, an iPad and
//              a Mac window. Every text is translatable.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06)
// Created: 2026-12-15
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): colours from the theme's roles (Design/Themes.md)
//

import SwiftUI

struct ConnectorApprovalView: View {
    @ObservedObject private var center = ConnectorCenter.shared

    var body: some View {
        if let request = center.approval {
            ZStack {
                Rectangle().fill(.themeBackground.opacity(0.5)).ignoresSafeArea()
                card(request)
                    .frame(maxWidth: 420)
                    .padding(16)
            }
            .transition(.opacity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("connector.approval")
        }
    }

    private func card(_ r: ConnectorApprovalRequest) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                // Translated where it is made (String(localized:)), so shown as it is.
                Text(verbatim: Self.question(r))
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("connector.approval.question")
            } icon: {
                Image(systemName: "hand.raised.fill").foregroundStyle(.themeWarning)
            }
            Text(verbatim: Self.photoText(r))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("connector.approval.photo")
            Text(verbatim: Self.consequence(r))
                .font(.footnote)
                .foregroundStyle(.themeDim)
                .fixedSize(horizontal: false, vertical: true)
            if let deadline = center.approvalDeadline {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int(deadline.timeIntervalSince(context.date).rounded(.up)))
                    Text("No answer in \(left) s counts as Don't allow.", comment: "Countdown on the assistant approval card.")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.themeDim)
                }
            }
            if center.approvalWaiting > 0 {
                Text("\(center.approvalWaiting) more waiting after this one.", comment: "Approval card: other assistant requests queued behind this one.")
                    .font(.footnote)
                    .accessibilityIdentifier("connector.approval.waiting")
            }
            HStack(spacing: 12) {
                Button {
                    center.answer(allowed: false)
                } label: {
                    Text("Don't allow", comment: "Approval card button: refuse the assistant's request.").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("connector.deny")
                Button {
                    center.answer(allowed: true)
                } label: {
                    Text("Allow", comment: "Approval card button: let the assistant do it.").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("connector.allow")
            }
            Button(role: .destructive) {
                center.stop()
            } label: {
                Text("Stop all assistants", comment: "Approval card: refuse this and every waiting request, and stop assistants.")
                    .font(.footnote)
            }
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("connector.approval.stop")
        }
        .padding(16)
        .background(.themePanel, in: .rect(cornerRadius: 16))
        .shadow(radius: 8)
    }

    static func question(_ r: ConnectorApprovalRequest) -> String {
        switch r.tool {
        case "revert_edit":
            return String(localized: "Allow \(r.client) to revert this photo to its original?",
                          comment: "Approval card question. The placeholder is an assistant's name, e.g. Claude or ChatGPT.")
        default:
            return String(localized: "Allow \(r.client) to change this photo?",
                          comment: "Approval card question. The placeholder is an assistant's name, e.g. Claude or ChatGPT.")
        }
    }

    static func consequence(_ r: ConnectorApprovalRequest) -> String {
        switch r.tool {
        case "revert_edit":
            return String(localized: "Every edit on this photo is removed and it goes back to the original in Photos.",
                          comment: "Approval card: what reverting does.")
        default:
            return String(localized: "The photo is changed in Photos.", comment: "Approval card: what the change does.")
        }
    }

    static func photoText(_ r: ConnectorApprovalRequest) -> String {
        let size = "\(r.photoWidth) × \(r.photoHeight)"
        if let taken = r.photoTaken {
            let when = taken.formatted(date: .abbreviated, time: .shortened)
            return String(localized: "Photo taken \(when), \(size) pixels",
                          comment: "Approval card: which photo. First placeholder: date and time; second: width × height.")
        }
        return String(localized: "Photo of \(size) pixels, date unknown", comment: "Approval card: which photo, when its date is unknown.")
    }
}
