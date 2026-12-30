//
// File: DigiScope/LightRemoteHintView.swift
// Description: The remote's once-per-session focusing hint for Light remote (feat/lightremotehint; rule in
//              LightRemote.swift, LightRemoteHint): with Light remote on and peaking, the loupe or the focus helper on,
//              a line at the top of the picture, in the one-time hints' style (theme chip, footnote, a dismiss button):
//              "Light remote: the live picture is 4 a second. For focusing, follow the focus number (it updates at full
//              speed) or look at the camera phone's screen." Shown once per app session, dismissable, gone by itself
//              after 20 s. Always-on log: shown (with the aids on), dismissed, gone after 20 s.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/lightremotehint)
// Created: 2026-12-30
//

import SwiftUI

/// Main: whether the hint has been shown in this app session.
@MainActor
enum LightRemoteHintSession {
    static var shown = false
}

struct LightRemoteHintModifier: ViewModifier {
    let light: Bool
    let connected: Bool
    let peaking: Bool
    let loupe: Bool
    let focusHelper: Bool

    @State private var visible = false
    @State private var hideTask: Task<Void, Never>?

    private var wanted: Bool {
        LightRemoteHint.shouldShow(light: light, connected: connected, peaking: peaking, loupe: loupe,
                                   focusHelper: focusHelper, shownThisSession: LightRemoteHintSession.shown)
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if visible {
                    HStack(spacing: 8) {
                        Image(systemName: "scope").accessibilityHidden(true)
                        Text("Light remote: the live picture is 4 a second. For focusing, follow the focus number (it updates at full speed) or look at the camera phone's screen.",
                             comment: "Remote, once per session: Light remote is on while peaking, the loupe or the focus helper is on")
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button { hide("dismissed") } label: {
                            Image(systemName: "xmark").font(.footnote.weight(.semibold)).frame(width: 30, height: 30)
                        }
                        .accessibilityLabel(Text("Dismiss"))
                        .accessibilityIdentifier("lightRemote.hint.dismiss")
                    }
                    .padding(.leading, 12).padding(.vertical, 4).padding(.trailing, 4)
                    .foregroundStyle(.themeText)
                    .background(.themeChip, in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 8).padding(.top, 4)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("lightRemote.hint")
                    .transition(.opacity)
                }
            }
            .onAppear { offer() }
            .onChange(of: wanted) { _, _ in offer() }
    }

    private func offer() {
        guard wanted, !visible else { return }
        LightRemoteHintSession.shown = true
        visible = true
        CaptureDiagnostics.mark("light remote hint shown (remote; on: \(LightRemoteHint.aidsText(peaking: peaking, loupe: loupe, focusHelper: focusHelper)))")
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(LightRemoteHint.showSeconds))
            guard !Task.isCancelled else { return }
            hide("gone after \(Int(LightRemoteHint.showSeconds)) s")
        }
    }

    private func hide(_ how: String) {
        guard visible else { return }
        visible = false
        hideTask?.cancel()
        CaptureDiagnostics.mark("light remote hint \(how) (remote)")
    }
}

extension View {
    /// The once-per-session Light remote focusing hint over the live picture.
    func lightRemoteHint(light: Bool, connected: Bool, peaking: Bool, loupe: Bool, focusHelper: Bool) -> some View {
        modifier(LightRemoteHintModifier(light: light, connected: connected, peaking: peaking, loupe: loupe, focusHelper: focusHelper))
    }
}
