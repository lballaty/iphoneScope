//
// File: DigiScope/ControlPanel.swift
// Description: Shared control panel (Focus / Exposure / Colour / Zoom tabs + timer and shutter).
//              Used both on the camera phone and on the remote phone; it only reads a RemoteState
//              and sends RemoteCommands, so both screens behave identically.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import SwiftUI

struct ControlPanel: View {
    enum Tab: String, CaseIterable {
        case focus = "Focus"
        case exposure = "Exposure"
        case colour = "Colour"
        case zoom = "Zoom"
    }

    let state: RemoteState
    let send: (RemoteCommand) -> Void
    @Binding var timerSeconds: Int

    @AppStorage("panelTab") private var tab: Tab = .focus

    var body: some View {
        VStack(spacing: 10) {
            Picker("Panel", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            Group {
                switch tab {
                case .focus: focusPanel
                case .exposure: exposurePanel
                case .colour: colourPanel
                case .zoom: zoomPanel
                }
            }
            .frame(minHeight: 120, alignment: .top)

            shutterRow
        }
        .font(.subheadline)
    }

    // MARK: Focus

    private var focusPanel: some View {
        VStack(spacing: 10) {
            ValueSlider(title: "Focus", value: Double(state.lensPosition), range: 0...1,
                        label: { String(format: "%.3f", $0) }) {
                send(.setLensPosition(Float($0)))
            }
            HStack {
                Button("−") { nudgeLens(-0.002) }
                Button("+") { nudgeLens(0.002) }
                Button("∞") { send(.setLensPosition(1)) }
                Spacer()
                Button("AF centre") { send(.focusAndLockCentre) }
                Button("Auto") { send(.unlock) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func nudgeLens(_ delta: Float) {
        send(.setLensPosition(max(0, min(1, state.lensPosition + delta))))
    }

    // MARK: Exposure

    private var exposurePanel: some View {
        VStack(spacing: 10) {
            Picker("Exposure mode", selection: Binding(
                get: { state.isManualExposure },
                set: { manual in
                    send(manual ? .setManualExposure(duration: state.exposureDuration, iso: state.iso) : .autoExposure)
                }
            )) {
                Text("Auto").tag(false)
                Text("Manual").tag(true)
            }
            .pickerStyle(.segmented)

            if state.isManualExposure {
                // Shutter on a log scale: equal slider steps = equal stops.
                ValueSlider(title: "Shutter", value: shutterPosition(state.exposureDuration), range: 0...1,
                            label: { formatShutter(shutterDuration($0)) }) {
                    send(.setManualExposure(duration: shutterDuration($0), iso: nil))
                }
                ValueSlider(title: "ISO", value: Double(state.iso),
                            range: Double(state.minISO)...Double(max(state.maxISO, state.minISO + 1)),
                            label: { String(format: "%.0f", $0) }) {
                    send(.setManualExposure(duration: nil, iso: Float($0)))
                }
            } else {
                ValueSlider(title: "EV", value: Double(state.exposureBias), range: -3...3,
                            label: { String(format: "%+.1f", $0) }) {
                    send(.setExposureBias(Float($0)))
                }
                HStack {
                    Text("\(formatShutter(state.exposureDuration))  ISO \(Int(state.iso))")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Button("EV 0") { send(.setExposureBias(0)) }
                    Button(state.isExposureLocked ? "Unlock AE" : "Lock AE") { send(.toggleExposureLock) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private func shutterDuration(_ position: Double) -> Double {
        let lo = max(state.minDuration, 1e-6)
        let hi = max(state.maxDuration, lo * 1.01)
        return lo * pow(hi / lo, position)
    }

    private func shutterPosition(_ duration: Double) -> Double {
        let lo = max(state.minDuration, 1e-6)
        let hi = max(state.maxDuration, lo * 1.01)
        return log(max(duration, lo) / lo) / log(hi / lo)
    }

    // MARK: Colour

    private var colourPanel: some View {
        VStack(spacing: 10) {
            Picker("White balance", selection: Binding(
                get: { state.whiteBalance },
                set: { mode in
                    switch mode {
                    case .auto: send(.autoWhiteBalance)
                    case .locked: send(.lockWhiteBalance)
                    case .manual: send(.setWhiteBalance(temperature: state.temperature, tint: state.tint))
                    }
                }
            )) {
                ForEach(WhiteBalanceMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if state.whiteBalance == .manual {
                ValueSlider(title: "Temp", value: Double(state.temperature), range: 2500...10000,
                            label: { String(format: "%.0fK", $0) }) {
                    send(.setWhiteBalance(temperature: Float($0), tint: state.tint))
                }
                ValueSlider(title: "Tint", value: Double(state.tint), range: -100...100,
                            label: { String(format: "%+.0f", $0) }) {
                    send(.setWhiteBalance(temperature: state.temperature, tint: Float($0)))
                }
            } else {
                Text(String(format: "Measured: %.0fK, tint %+.0f", state.temperature, state.tint))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: Zoom

    private var zoomPanel: some View {
        VStack(spacing: 10) {
            ValueSlider(title: "Zoom", value: state.zoom, range: 1...max(state.maxZoom, 1.01),
                        label: { String(format: "%.1f×", $0) }) {
                send(.setZoom($0))
            }
            HStack {
                ForEach([1.0, 1.5, 2.0, 3.0, 4.0], id: \.self) { z in
                    Button(String(format: z == z.rounded() ? "%.0f×" : "%.1f×", z)) { send(.setZoom(z)) }
                }
                Spacer(minLength: 0)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    // MARK: Shutter

    // Shutter centred; timer picker on the left. ZStack so the row can never be wider than the screen.
    private var shutterRow: some View {
        ZStack {
            HStack {
                Picker("Timer", selection: $timerSeconds) {
                    Text("Off").tag(0)
                    Text("2s").tag(2)
                    Text("5s").tag(5)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 120)
                Spacer(minLength: 0)
            }
            Button {
                send(.shutter(delay: timerSeconds))
            } label: {
                ZStack {
                    Circle().strokeBorder(.white, lineWidth: 4)
                    Circle().fill(state.isCapturing ? Color.gray : Color.white).padding(6)
                    if let n = state.countdown {
                        Text("\(n)").font(.title.bold()).foregroundStyle(.black)
                    }
                }
                .frame(width: 72, height: 72)
            }
            .disabled(state.isCapturing || state.countdown != nil)
        }
        .frame(maxWidth: .infinity)
    }
}

func formatShutter(_ seconds: Double) -> String {
    if seconds >= 0.3 { return String(format: "%.1fs", seconds) }
    return "1/\(Int((1 / seconds).rounded()))"
}

/// Slider that keeps the finger's value while dragging, so delayed updates
/// (e.g. from the remote link) don't make it jump.
struct ValueSlider: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let label: (Double) -> String
    let onChange: (Double) -> Void

    @State private var local: Double?

    var body: some View {
        let shown = min(max(local ?? value, range.lowerBound), range.upperBound)
        HStack {
            Text(title).frame(width: 60, alignment: .leading)
            Slider(
                value: Binding(get: { shown }, set: { local = $0; onChange($0) }),
                in: range,
                onEditingChanged: { editing in
                    if !editing {
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 600_000_000)
                            local = nil
                        }
                    }
                }
            )
            Text(label(shown))
                .monospacedDigit()
                .frame(width: 64, alignment: .trailing)
        }
    }
}
