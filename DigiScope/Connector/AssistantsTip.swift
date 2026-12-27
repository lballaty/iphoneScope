//
// File: DigiScope/Connector/AssistantsTip.swift
// Description: The one-time Assistants tip in Review on the Mac (operator 2026-12-27: Assistants is off by default,
//              "but it should be clear to the user that it is available and how to turn it on"): "New: let an AI
//              assistant help sort your photos – ⋯ → Assistants…", in the hold hints' chip style, at the bottom so it
//              never covers a hold hint. Shown once, 3 s after Review opens, only while Assistants is off; tapping it
//              opens the Assistants screen, ✕ dismisses it; it hides itself after 15 s. Shown, opened and dismissed
//              are logged. Mac Catalyst only: on iPhone and iPad the modifier does nothing.
//              Test switch: -diagResetAssistantsTip YES shows it again.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, assistants-off-by-default)
// Created: 2026-12-27
//

import SwiftUI

extension View {
    /// The one-time Assistants tip (Mac only).
    @ViewBuilder func assistantsTip() -> some View {
        #if targetEnvironment(macCatalyst)
        modifier(AssistantsTipModifier())
        #else
        self
        #endif
    }
}

#if targetEnvironment(macCatalyst)
struct AssistantsTipModifier: ViewModifier {
    static let shownKey = "assistantsTipShown"
    @ObservedObject private var connector = ConnectorCenter.shared
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if visible {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles").accessibilityHidden(true)
                        Button {
                            hide("opened the Assistants screen")
                            connector.openScreen(from: "the Assistants tip")
                        } label: {
                            Text("New: let an AI assistant help sort your photos – ⋯ → Assistants…",
                                 comment: "One-time tip in Review on the Mac. ⋯ is the More menu; Assistants… is its item.")
                                .font(.footnote)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("assistants.tip")
                        Spacer(minLength: 0)
                        Button { hide("dismissed") } label: {
                            Image(systemName: "xmark").font(.footnote.weight(.semibold)).frame(width: 30, height: 30)
                        }
                        .accessibilityLabel(Text("Dismiss"))
                        .accessibilityIdentifier("assistants.tip.dismiss")
                    }
                    .padding(.leading, 12).padding(.vertical, 4).padding(.trailing, 4)
                    .background(.themeChip, in: RoundedRectangle(cornerRadius: 10))
                    .frame(maxWidth: 520)
                    .padding(.horizontal, 8).padding(.bottom, 8)
                    .accessibilityElement(children: .contain)
                    .transition(.opacity)
                }
            }
            .task { await offer() }
    }

    private func offer() async {
        let d = UserDefaults.standard
        if d.bool(forKey: "diagResetAssistantsTip") { d.set(false, forKey: Self.shownKey) }
        guard !d.bool(forKey: Self.shownKey), !connector.enabled else { return }
        try? await Task.sleep(for: .seconds(3))
        guard !Task.isCancelled, !connector.enabled, !d.bool(forKey: Self.shownKey) else { return }
        d.set(true, forKey: Self.shownKey)
        withAnimation { visible = true }
        CaptureDiagnostics.mark("connector: Assistants tip shown (Assistants is off)")
        try? await Task.sleep(for: .seconds(15))
        if visible { hide("hid itself after 15 s") }
    }

    private func hide(_ how: String) {
        guard visible else { return }
        withAnimation { visible = false }
        CaptureDiagnostics.mark("connector: Assistants tip \(how)")
    }
}
#endif
