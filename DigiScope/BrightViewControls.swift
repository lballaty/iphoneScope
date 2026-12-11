//
// File: DigiScope/BrightViewControls.swift
// Description: Bright view's controls on both phones: the choice in the ⋯ menu (Off, +1 … +4 stops) and the
//              "Bright +N" chip in the status row while it is on, so nobody judges exposure from a brightened
//              picture. Tapping the chip turns Bright view off. Both go through RemoteCommand.setViewBoost, so the
//              camera phone logs who changed it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
//

import SwiftUI

/// "Bright view" submenu: Off, +1 … +4 stops.
struct BrightViewPicker: View {
    let stops: Binding<Int>

    var body: some View {
        Picker(selection: stops) {
            ForEach(Array(BrightView.range), id: \.self) { s in
                Text(s == 0 ? "Off" : "+\(s) stop\(s == 1 ? "" : "s")").tag(s)
            }
        } label: {
            Label("Bright view (screen only)", systemImage: "sun.max")
        }
        .pickerStyle(.menu)
    }
}

/// Shown in the status row while Bright view is on; tap to turn it off.
struct BrightViewChip: View {
    let stops: Int
    let onOff: () -> Void

    var body: some View {
        Button(action: ControlProbe.action("Bright view chip", onOff)) {
            Label(BrightView.label(stops) ?? "", systemImage: "sun.max.fill")
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8).padding(.vertical, 5)
                .foregroundStyle(.black)
                .background(Color.cyan, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Bright view \(BrightView.label(stops) ?? "off"), screen only. Tap to turn off")
    }
}
