//
// File: DigiScope/RemoteScreen.swift
// Description: Remote-control screen for a second iPhone. Shows the same control panel as the
//              camera phone, so focus, exposure, colour, zoom and shutter can be driven without
//              touching the scope.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import SwiftUI

struct RemoteScreen: View {
    @ObservedObject var link: RemoteLink
    var switchToCamera: () -> Void
    @AppStorage("remoteTimerSeconds") private var timerSeconds = 0

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("DigiScope Remote").font(.headline)
                Spacer()
                Button("Camera mode", action: switchToCamera).buttonStyle(.bordered)
            }

            if let state = link.remoteState, let peer = link.connectedPeer {
                Label("Connected to \(peer)", systemImage: "antenna.radiowaves.left.and.right")
                    .foregroundStyle(.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(status(state))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer()
                if let message = state.message {
                    Text(message).font(.footnote)
                }
                ControlPanel(state: state, send: { link.send($0) }, timerSeconds: $timerSeconds)
            } else {
                Spacer()
                ProgressView()
                Text("Looking for a phone in Camera mode…\nOpen DigiScope on the camera phone and keep both phones close.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding()
        .preferredColorScheme(.dark)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            link.start(role: .remote)
        }
    }

    private func status(_ s: RemoteState) -> String {
        let af = s.isFocusLocked ? "AF locked" : "AF auto"
        let ae = s.isManualExposure ? "Manual" : (s.isExposureLocked ? "AE locked" : "AE auto")
        return "\(af) · \(ae) \(formatShutter(s.exposureDuration)) ISO \(Int(s.iso)) · WB \(s.whiteBalance.rawValue) \(Int(s.temperature))K"
    }
}
