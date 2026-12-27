// File: DigiScope/RemoteBatteryRings.swift
// Description: The remote's two battery rings on its top bar (E5, Development plan "Later": battery levels on the
//              remote): the Scope phone's percentage, from the camera phone's state, and the Remote's own (iPhone,
//              iPad, or a Mac with a battery; a Mac without one shows only the Scope phone ring). Each ring has its
//              caption and one VoiceOver label naming the device. The scope phone's ring shows a dash and an empty
//              ring when the reading is unavailable (not connected, none sent, or no state for RemoteBattery.staleAfter
//              seconds); it is re-checked every few seconds, so a stale reading turns into a dash without a new message.
//              Fixed sizes: the rings are always there, so nothing on the screen moves when a reading appears or goes.
//              Logs each change of what the rings show, with the values and the state's age.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery, E5)
// Created: 2026-12-27

import SwiftUI

struct RemoteBatteryRings: View {
    @ObservedObject var link: RemoteLink
    /// The remote's own reading (OwnBatteryMonitor); nil: no Remote ring (a Mac without a battery).
    let own: RemoteBattery.Reading?

    var body: some View {
        // Re-evaluated every 5 s as well as on every state, so a state that stops arriving turns into "unavailable".
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            let age = link.stateAgeSeconds
            let scope = RemoteBattery.scope(connected: link.connectedPeer != nil && link.remoteState != nil,
                                            percent: link.remoteState?.batteryPercent, ageSeconds: age)
            HStack(spacing: 4) {
                BatteryRing(device: .scope, reading: scope)
                if let own { BatteryRing(device: .remote, reading: own) }
            }
            .onChange(of: RemoteBattery.logKey(scope: scope, own: own), initial: true) { _, _ in
                CaptureDiagnostics.mark(RemoteBattery.logText(scope: scope, ageSeconds: age, own: own))
            }
        }
    }
}

private struct BatteryRing: View {
    let device: RemoteBattery.Device
    let reading: RemoteBattery.Reading

    private var tint: ThemeStyle {
        switch RemoteBattery.tone(reading) {
        case .critical: return .themeError
        case .low: return .themeWarning
        case .normal: return .themeText
        case .unavailable: return .themeDim
        }
    }

    var body: some View {
        VStack(spacing: 1) {
            ZStack {
                Circle().stroke(.themeDim.opacity(0.4), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: RemoteBattery.fraction(reading))
                    .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: RemoteBattery.ringText(reading))
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(reading.percent == nil ? .themeDim : .themeText)
            }
            .frame(width: 26, height: 26)
            Text(verbatim: RemoteBattery.caption(device))
                .font(.system(size: 9, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.themeDim)
        }
        .frame(width: 46)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: RemoteBattery.spokenText(device, reading)))
        .accessibilityIdentifier("remote.battery.\(device.rawValue)")
    }
}
