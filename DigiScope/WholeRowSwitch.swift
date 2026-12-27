//
// File: DigiScope/WholeRowSwitch.swift
// Description: The control panel's switches (More… card and tabs): a tap anywhere on the row turns the switch on or
//              off, the knob included. Build 10 device run (iPhone 12, iOS 26.6.2, 2026-12-27): a tap on the knob of a
//              switch that was ON (iOS 26's Liquid Glass knob, _UILiquidLensView) was ignored about one time in three
//              (15 of 42 knob taps did nothing, 42 of 42 taps on the track worked; the touch ended normally, nothing
//              of ours cancelled it). The row is now a plain Button that flips the value; the native switch is drawn
//              inside it for its look only and takes no touches, so the knob cannot start a drag that eats the tap.
//              VoiceOver and UI tests still see a switch (accessibilityRepresentation). Dragging the knob no longer
//              toggles; a tap does.
//              Logged: "switch row tapped: now on" (followed by the probe's "touch: “RAW” set to true" where named).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 knob taps)
// Created: 2026-12-27
//

import SwiftUI

struct WholeRowSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.$isOn
        Button {
            let now = !isOn.wrappedValue
            CaptureDiagnostics.mark("switch row tapped: now \(now ? "on" : "off")")
            isOn.wrappedValue = now
        } label: {
            HStack {
                configuration.label
                Spacer(minLength: 8)
                // Look only: the row's Button takes every touch (the knob tap was lost on iOS 26).
                Toggle("", isOn: isOn)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}

extension ToggleStyle where Self == WholeRowSwitchStyle {
    /// A switch whose whole row, knob included, turns it on or off with one tap (WholeRowSwitchStyle).
    static var wholeRow: WholeRowSwitchStyle { WholeRowSwitchStyle() }
}
