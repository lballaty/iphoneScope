//
// File: DigiScope/Overlays.swift
// Description: Shared on-screen overlays: brightness histogram with blown-highlight warning,
//              the red night mode that keeps eyes adapted to the dark, and the status row at the
//              top left of the live picture (shake dot, Enhanced/Original chip, Repeat progress).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-10 by Claude Opus 5.5 (iphonescope lead-7fdc9f): shake dot, REC and ARMED labels in the status row; Repeat progress line
//

import SwiftUI

/// Top-left row over the live picture, the same on the camera and the remote phone.
struct PictureStatusRow: View {
    let state: RemoteState
    /// Sets Enhanced/Original for both phones (sends .setPreviewEnhanced on either phone).
    let onSetEnhanced: (Bool) -> Void
    /// Close a dismissible warning (sends .dismissWarning on either phone).
    var onDismissWarning: (String) -> Void = { _ in }
    /// This phone's own warnings (the remote's battery), after the camera phone's.
    var ownWarnings: [DeviceWarning] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let warnings = state.warnings + ownWarnings
            if !warnings.isEmpty {
                WarningStrip(warnings: warnings, onDismiss: onDismissWarning)
            }
            HStack(spacing: 6) {
                ShakeDot(level: state.shake)
                if state.isRecording {
                    RecordingLabel(seconds: state.recordingSeconds)
                }
                if state.isArmed {
                    // PAUSED while the phone or the whole picture is moving: the trigger ignores
                    // that and starts afresh once things are still.
                    let paused = state.triggerStatus != .watching
                    Text(paused ? "PAUSED" : "ARMED")
                        .font(.caption.bold())
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .foregroundStyle(.black)
                        .background(paused ? Color.orange : Color.yellow, in: Capsule())
                        .accessibilityLabel(paused
                            ? (state.triggerStatus == .pausedPhoneMoving
                               ? "Motion trigger paused: phone moving"
                               : "Motion trigger paused: whole picture moved")
                            : "Motion trigger armed")
                }
                if !state.picture.isNeutral {
                    EnhancedViewChip(enhanced: state.viewEnhanced, paused: state.viewEnhancementPaused,
                                     onSet: onSetEnhanced)
                }
            }
            // Own line: "Repeat 3 of 30 · next 0:07 · 82%" doesn't fit beside the chips at 320 pt.
            if let text = state.repeatStatusText {
                RepeatLabel(text: text)
            }
        }
    }
}

/// What to do about a warning, opened by tapping it (battery: ways to slow the drain).
struct TipsBox: View {
    let tips: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(tips, id: \.self) { tip in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("•")
                    Text(tip).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.white)
        .padding(8)
        .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Tips: " + tips.joined(separator: " "))
    }
}

/// Device warnings at the top of the live picture: amber or red lines, at most two shown, then
/// "+n more". Dismissible ones (save failed, skipped video frames) have a close button; ones
/// with tips (battery) open them when tapped.
struct WarningStrip: View {
    let warnings: [DeviceWarning]
    let onDismiss: (String) -> Void
    @State private var expanded = false
    /// The warning whose tips are open (tap the warning to open or close them).
    @State private var openTips: String?

    private static let visible = 2

    var body: some View {
        let shown = expanded ? warnings : Array(warnings.prefix(Self.visible))
        VStack(alignment: .leading, spacing: 4) {
            ForEach(shown) { warning in
                line(warning)
            }
            if warnings.count > Self.visible {
                Button {
                    expanded.toggle()
                } label: {
                    Text(expanded ? "Show less" : "+\(warnings.count - Self.visible) more")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .foregroundStyle(.white)
                        .background(Color.black.opacity(0.6), in: Capsule())
                }
                .accessibilityLabel(expanded ? "Show fewer warnings" : "\(warnings.count - Self.visible) more warnings")
            }
        }
    }

    @ViewBuilder
    private func line(_ warning: DeviceWarning) -> some View {
        if let tips = warning.tips, !tips.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    openTips = openTips == warning.id ? nil : warning.id
                    CaptureDiagnostics.mark("warning tips \(openTips == warning.id ? "opened" : "closed"): \(warning.id)")
                } label: {
                    bar(warning, hasTips: true)
                }
                .buttonStyle(.plain)
                .accessibilityHint(openTips == warning.id ? "Hides the tips" : "Shows tips")
                if openTips == warning.id {
                    TipsBox(tips: tips)
                }
            }
        } else {
            bar(warning, hasTips: false)
        }
    }

    private func bar(_ warning: DeviceWarning, hasTips: Bool) -> some View {
        let red = warning.level == .red
        return HStack(spacing: 6) {
            Image(systemName: warning.symbol)
                .accessibilityHidden(true)
            // Two lines: the hot-phone warning explains that the Enhanced view is off.
            Text(warning.text)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            if hasTips {
                Image(systemName: openTips == warning.id ? "chevron.up.circle" : "info.circle")
                    .accessibilityHidden(true)
            }
            if warning.dismissible {
                Button {
                    onDismiss(warning.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Dismiss warning")
            }
        }
        .font(.caption.bold())
        .padding(.leading, 8)
        .padding(.trailing, warning.dismissible ? 2 : 8)
        .padding(.vertical, warning.dismissible ? 1 : 5)
        .foregroundStyle(red ? Color.white : Color.black)
        .background(red ? Color.red : Color.orange, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(red ? "Warning" : "Caution"): \(warning.text)")
    }
}

/// Blue "Repeat 3 of 30 · next 0:07 · 82%" while a Repeat run is going.
struct RepeatLabel: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "repeat")
            .font(.caption.bold().monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(.white)
            .background(Color.blue, in: Capsule())
    }
}

/// Red "REC 0:12" while a video is recording.
struct RecordingLabel: View {
    let seconds: Int

    var body: some View {
        Text(String(format: "● REC %d:%02d", seconds / 60, seconds % 60))
            .font(.caption.bold().monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(.white)
            .background(Color.red, in: Capsule())
            .accessibilityLabel("Recording, \(seconds / 60) minutes \(seconds % 60) seconds")
    }
}

/// Shake meter: green = still, amber = settling, red = shaking.
struct ShakeDot: View {
    let level: ShakeLevel

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 14, height: 14)
            .overlay(Circle().stroke(.black.opacity(0.6), lineWidth: 1))
            .padding(6)
            .background(.black.opacity(0.45), in: Circle())
            .accessibilityElement()
            .accessibilityLabel("Steadiness")
            .accessibilityValue(label)
    }

    private var color: Color {
        switch level {
        case .still: return .green
        case .settling: return .orange
        case .shaking: return .red
        }
    }

    private var label: String {
        switch level {
        case .still: return "Still"
        case .settling: return "Settling"
        case .shaking: return "Shaking"
        }
    }
}

/// Small brightness histogram (dark on the left, bright on the right).
struct HistogramView: View {
    let analysis: ExposureAnalysis

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            GeometryReader { geo in
                let bins = analysis.histogram
                let w = geo.size.width / CGFloat(max(bins.count, 1))
                Path { p in
                    for (i, value) in bins.enumerated() {
                        let h = geo.size.height * CGFloat(value)
                        p.addRect(CGRect(x: CGFloat(i) * w, y: geo.size.height - h, width: max(w - 0.5, 0.5), height: h))
                    }
                }
                .fill(Color.white.opacity(0.85))
                // The last bin turns red when highlights are blown.
                if analysis.clippedFraction > 0.002 {
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: max(w, 3), height: geo.size.height)
                        .position(x: geo.size.width - max(w, 3) / 2, y: geo.size.height / 2)
                }
            }
            .frame(width: 120, height: 44)
            if analysis.clippedFraction > 0.002 {
                Text(String(format: "Blown %.1f%%", analysis.clippedFraction * 100))
                    .font(.caption2.bold())
                    .foregroundStyle(.red)
            }
        }
        .padding(6)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Red, semi-transparent marks over blown highlights. Same aspect as the picture underneath.
struct ClipMaskView: View {
    let mask: CGImage

    var body: some View {
        Image(decorative: mask, scale: 1)
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .allowsHitTesting(false)
    }
}

extension View {
    /// Night mode: everything shown in dim red, so eyes stay adapted to the dark.
    func nightMode(_ on: Bool) -> some View {
        overlay {
            if on {
                ZStack {
                    Color.red.blendMode(.multiply)
                    Color.black.opacity(0.35)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        }
    }
}

/// Covers the camera phone's screen while it is switched off (operator, 2026-12-10: black out the
/// camera phone while the remote is used, to save battery, but easy to bring back when re-aiming).
/// Black at the lowest brightness; a dim hint shows for a few seconds; a tap anywhere wakes it.
/// The phone never locks (that would stop the camera), so this is how its screen goes dark.
struct ScreenOffOverlay: View {
    let onWake: () -> Void
    @State private var showHint = true
    /// Brightness before going dark, put back on waking or when the app leaves the screen.
    @State private var savedBrightness: CGFloat?

    var body: some View {
        Color.black
            .ignoresSafeArea()
            .overlay {
                if showHint {
                    Text("Screen off to save battery\nTap to show")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { onWake() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Screen off to save battery")
            .accessibilityHint("Double-tap to show the camera screen")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onWake() }
            .onAppear {
                dim()
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { showHint = false }
            }
            .onDisappear { restore() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                restore()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                dim()
            }
    }

    /// The user's brightness is kept in settings, not only in memory: iOS keeps an app's
    /// brightness after the app closes, so a dark screen closed without waking left the iPhone 12
    /// at brightness 0 with the original value lost (2026-12-10). The first dimming stores it; it
    /// is put back on waking, leaving the app, or the next launch's wake.
    private static let brightnessKey = "brightnessBeforeDark"

    private func dim() {
        guard let screen = currentScreen else { return }
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.brightnessKey) == nil {
            defaults.set(Double(screen.brightness), forKey: Self.brightnessKey)
        }
        let saved = defaults.double(forKey: Self.brightnessKey)
        savedBrightness = CGFloat(saved)
        screen.brightness = 0
        CaptureDiagnostics.mark(String(format: "screen dark: brightness -> 0 (user's %.2f kept)", saved))
    }

    private func restore() {
        savedBrightness = nil
        Self.restoreBrightness(reason: "screen on")
    }

    /// Puts back the user's stored brightness, if any. Also called when the camera screen opens
    /// with the screen on, for a dark screen the app was closed from without waking.
    static func restoreBrightness(reason: String) {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: brightnessKey) != nil, let screen = currentScreen else { return }
        let saved = defaults.double(forKey: brightnessKey)
        screen.brightness = CGFloat(saved)
        defaults.removeObject(forKey: brightnessKey)
        CaptureDiagnostics.mark(String(format: "screen dark: brightness back to %.2f (%@)", saved, reason))
    }

    private var currentScreen: UIScreen? { Self.currentScreen }

    private static var currentScreen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }
}
