//
// File: DigiScope/BrightViewControls.swift
// Description: Bright view's controls on both phones: the choice in the ⋯ menu (Off, +1 … +4 stops) and the
//              "Bright +N" chip in the status row while it is on, so nobody judges exposure from a brightened
//              picture. Tapping the chip turns Bright view off. Both go through RemoteCommand.setViewBoost, so the
//              camera phone logs who changed it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the Bright view chip in the theme's Action colour (Design/Themes.md)
//

import SwiftUI

/// "Bright view" submenu: Off, +1 … +4 stops.
struct BrightViewPicker: View {
    let stops: Binding<Int>

    var body: some View {
        Picker(selection: stops) {
            ForEach(Array(BrightView.range), id: \.self) { s in
                if s == 0 {
                    Text("Off", comment: "Bright view: off").tag(s)
                } else {
                    Text("+\(s) stops", comment: "Bright view: screen brightened by this many stops (plural)").tag(s)
                }
            }
        } label: {
            Label("Bright view (screen only)", systemImage: "sun.max")
        }
        .pickerStyle(.menu)
    }

    /// The ⋯ menu's row (HoldMenuButton): the same submenu.
    static func menuRow(stops: Binding<Int>) -> HoldMenuItem {
        .choice(String(localized: "Bright view (screen only)"), image: "sun.max",
                options: BrightView.range.map { s in
                    (s == 0 ? String(localized: "Off", comment: "Bright view: off")
                            : String(localized: "+\(s) stops", comment: "Bright view: screen brightened by this many stops (plural)"), s)
                },
                selected: stops)
    }
}

/// Shown in the status row while Bright view is on; tap to turn it off.
struct BrightViewChip: View {
    let stops: Int
    let onOff: () -> Void

    var body: some View {
        Button(action: ControlProbe.action("Bright view chip", onOff)) {
            Label { Text(BrightView.shownLabel(stops)) } icon: { Image(systemName: "sun.max.fill") }
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8).padding(.vertical, 5)
                .foregroundStyle(.themeInk(on: .action))
                .background(.themeAction, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Bright view \(BrightView.shownLabel(stops)), screen only. Tap to turn off"))
    }
}
