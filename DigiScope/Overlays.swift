//
// File: DigiScope/Overlays.swift
// Description: Shared on-screen overlays: brightness histogram with blown-highlight warning,
//              the red night mode that keeps eyes adapted to the dark, and the status row at the
//              top left of the live picture (shake dot, Enhanced/Original chip, Repeat progress).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): status row, warnings and messages in a strip below the photo; on it only in full screen (icons); overlay reports
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): Bright view chip in the status row
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 integration): Bright view chip with the other chips, in the strip and in full screen
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): the "Save photos on" line in the strip
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): chips, warnings, histogram and steadiness dot in the theme's roles; under the night
//               filter the screens draw with Night's roles (Design/Themes.md)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               warnings keep their full text on the Mac remote, as on the iPad
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): the Scope focus chip ("Focus manual 0.83" / "Focus auto", a tap = Focus ∞) with
//               the other chips, on the camera phone and the remotes (ScopeFocusRule.chip)
//

import SwiftUI

struct FieldPowerThresholdPicker: View {
    @Binding var percent: Int

    var body: some View {
        Picker("Auto power saver at", selection: $percent) {
            Text("Off").tag(0)
            ForEach(CameraModel.fieldPowerThresholds.dropFirst(), id: \.self) { value in
                Text(verbatim: (Double(value) / 100).formatted(.percent)).tag(value)
            }
        }
    }

    /// The ⋯ menu's row: one submenu showing the chosen value. Inline, its eight values made the Czech menu run past
    /// the bottom of a 320 x 693 pt phone ("40 %" half hidden, build 9 device run).
    static func menuRow(percent: Binding<Int>) -> HoldMenuItem {
        .choice(String(localized: "Auto power saver at"), image: "battery.25percent",
                options: CameraModel.fieldPowerThresholds.map { value in
                    (value == 0 ? String(localized: "Off") : (Double(value) / 100).formatted(.percent), value)
                },
                selected: percent)
    }
}

/// The Field power saver setting (build 11): Off / Automatic (the default) / Always on, one ⋯ menu row that opens the
/// three choices. Automatic names its level ("Automatic (50 % or less)"); Low Power Mode on battery turns it on too.
/// Replaces "Auto power saver at" for a camera phone on build 11 or later (FieldPowerThresholdPicker stays for an older one).
enum FieldPowerModePicker {
    static func title(_ mode: FieldPowerMode, threshold: Int) -> String {
        switch mode {
        case .off: String(localized: "Off")
        case .automatic: String(localized: "Automatic (\((Double(threshold) / 100).formatted(.percent)) or less)",
                                comment: "Field power saver setting: on by itself on battery at or below this charge, or in Low Power Mode")
        case .alwaysOn: String(localized: "Always on", comment: "Field power saver setting")
        }
    }

    static func menuRow(mode: Binding<Int>, threshold: Int) -> HoldMenuItem {
        .choice(String(localized: "Power saver setting", comment: "⋯ menu: Field power saver Off / Automatic / Always on"),
                image: "battery.25percent",
                options: FieldPowerMode.allCases.map { (title($0, threshold: threshold), $0.tag) },
                selected: mode)
    }
}

/// The status row (warnings, shake dot, REC, ARMED, Enhanced/Original chip, Repeat progress), the same
/// on the camera and the remote phone. Normally it sits in the strip **below** the photo, one line
/// (`inline`), so nothing covers the photo (operator 2026-12-11 23:34–23:35). In full screen, where there
/// is no room outside the photo, it sits at the photo's top left with warnings as icons only (tap one
/// to read it) and without the Enhanced chip, which moves to the full-screen button row.
struct PictureStatusRow: View {
    let state: RemoteState
    /// Sets Enhanced/Original for both phones (sends .setPreviewEnhanced on either phone).
    let onToggleEnhanced: () -> Void
    /// Close a dismissible warning (sends .dismissWarning on either phone).
    var onDismissWarning: (String) -> Void = { _ in }
    /// This phone's own warnings (the remote's battery), after the camera phone's.
    var ownWarnings: [DeviceWarning] = []
    /// One line, for the strip below the photo.
    var inline = false
    /// Full screen, over the photo: warnings as icons only, no Enhanced chip.
    var overPhoto = false
    /// Turns Bright view off (sends .setViewBoost(0) on either phone).
    var onBrightOff: () -> Void = {}
    /// Scope focus back to infinity (sends .focusAtInfinity on either phone).
    var onFocusInfinity: () -> Void = {}

    var body: some View {
        let warnings = state.warnings + ownWarnings
        if inline {
            HStack(spacing: 6) {
                if !warnings.isEmpty {
                    WarningStrip(warnings: warnings, onDismiss: onDismissWarning, inline: true)
                }
                chips(showEnhanced: true)
                if let text = state.repeatStatus {
                    RepeatLabel(text: text).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if !warnings.isEmpty {
                    WarningStrip(warnings: warnings, onDismiss: onDismissWarning, iconsOnly: overPhoto)
                }
                HStack(spacing: 6) { chips(showEnhanced: !overPhoto) }
                    .photoOverlay("status (shake, REC, ARMED)")
                // Own line: "Repeat 3 of 30 · next 0:07 · 82%" doesn't fit beside the chips at 320 pt.
                if let text = state.repeatStatus {
                    RepeatLabel(text: text).photoOverlay("Repeat progress")
                }
            }
        }
    }

    @ViewBuilder
    private func chips(showEnhanced: Bool) -> some View {
        ShakeDot(level: state.shake)
        if state.isRecording {
            RecordingLabel(seconds: state.recordingSeconds)
            // Sound level while recording with sound (Design/Video-Settings.md).
            if let level = state.audioLevel {
                AudioLevelBar(dBFS: level)
            }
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
                .foregroundStyle(.themeInk(on: paused ? .warning : .on))
                .background(paused ? .themeWarning : .themeOn, in: Capsule())
                .accessibilityLabel(paused
                    ? (state.triggerStatus == .pausedPhoneMoving
                       ? "Motion trigger paused: phone moving"
                       : "Motion trigger paused: whole picture moved")
                    : "Motion trigger armed")
        }
        if state.fieldPowerSaver == true {
            Image(systemName: "leaf.fill")
                .accessibilityLabel("Field power saver")
                .accessibilityIdentifier("fieldPowerSaver.active")
        } else if showEnhanced && !state.picture.isNeutral {
            EnhancedViewChip(enhanced: state.viewEnhanced, paused: state.viewEnhancementPaused,
                             onToggle: onToggleEnhanced)
                .photoOverlay("Enhanced chip")
        }
        // Bright view (build 5): shown wherever the chips are, so a brightened live picture is never
        // mistaken for the photo; tap turns it off.
        if let stops = state.viewBoost, stops > 0 {
            BrightViewChip(stops: stops, onOff: onBrightOff)
                .photoOverlay("Bright view chip", userOpened: true)
        }
        // Scope focus not at infinity (operator 2026-12-30): said here on both screens, a tap puts it back.
        if let chip = ScopeFocusChip.chip(state), chip != .infinity {
            ScopeFocusChip(chip: chip, onInfinity: onFocusInfinity)
                .photoOverlay("Scope focus chip", userOpened: true)
        }
    }
}

/// The strip between the photo and the control panel: the status row on the left, the latest message
/// or progress on the right. Always the same height, so the photo keeps one size.
struct PhotoInfoStrip: View {
    let state: RemoteState
    let onToggleEnhanced: () -> Void
    var onDismissWarning: (String) -> Void = { _ in }
    var ownWarnings: [DeviceWarning] = []
    var onBrightOff: () -> Void = {}
    var onFocusInfinity: () -> Void = {}
    /// A message ("Saved to Photos", …) or progress ("Combining…"), if any.
    var text: String?
    /// "Save photos on" status (PhotoTransferService.stripLine), shown when there is no message; a tap opens the
    /// setting. Here, below the photo, it never moves the photo (it did from the column above, 2026-12-15).
    var transfer: (text: LocalizedStringResource, level: PhotoTransferService.StripLevel)? = nil
    var onTransfer: () -> Void = {}

    static let height: CGFloat = 30

    var body: some View {
        // Exactly the width it is offered, never more: with several warnings in full text and a
        // message the row was wider than the phone and pushed the whole camera screen past both
        // edges (344–575 pt on a 320 pt phone, device pass 2026-12-12 02:54). What does not fit is
        // cut off at the strip's edge; the message gives way first.
        GeometryReader { geo in
            HStack(spacing: 6) {
                PictureStatusRow(state: state, onToggleEnhanced: onToggleEnhanced, onDismissWarning: onDismissWarning,
                                 ownWarnings: ownWarnings, inline: true, onBrightOff: onBrightOff, onFocusInfinity: onFocusInfinity)
                    .layoutPriority(1)
                Spacer(minLength: 4)
                if let text {
                    // Already in the phone's language (CameraModel.show).
                    Text(verbatim: text)
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(.themeDim)
                        .photoOverlay("message")
                } else if let transfer {
                    TransferStripLine(text: transfer.text, level: transfer.level, open: onTransfer)
                }
            }
            .padding(.horizontal, 8)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
            .clipped()
        }
        .frame(height: Self.height)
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
                    // Already in the camera phone's language (DeviceWarning).
                    Text(verbatim: tip).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.themeText)
        .padding(8)
        .background(.themeChip, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Tips: \(tips.joined(separator: " "))", comment: "VoiceOver: the tips of a warning"))
    }
}

/// Device warnings at the top of the live picture. A new warning (or one that changes level,
/// e.g. amber to red) shows its full text for a few seconds, then shrinks to a small coloured
/// icon so it never hides the picture (operator 2026-12-11: on the iPhone the warning lines
/// overlapped the view through the scope and made it "almost unviewable"; "we can't restrict
/// usability, just to send a notification"). Tap an icon to read the text again; it shrinks
/// again after the same time. Dismissible ones (save failed, skipped video frames) keep their
/// close button; ones with tips (battery) open them when the text is tapped, and stay open while
/// the tips are being read. Each device decides on its own what is open.
struct WarningStrip: View {
    let warnings: [DeviceWarning]
    let onDismiss: (String) -> Void
    /// One line (the strip below the photo): full texts and icons side by side, text on one line.
    var inline = false
    /// Over the photo (full screen): a new warning shows as its icon only; tap it to read the text.
    var iconsOnly = false
    /// Warnings showing their full text; the rest are icons.
    @State private var open: Set<String> = []
    /// id and level of every warning already shown in full, so only a new warning or a change
    /// of level shows the text again (not every battery percent).
    @State private var announced: Set<String> = []
    /// Per warning, the latest showing; an older timer must not shrink a newer showing.
    @State private var showing: [String: Int] = [:]
    /// The warning whose tips are open (tap the warning to open or close them).
    @State private var openTips: String?

    private static let fullTextSeconds: UInt64 = 6

    var body: some View {
        let full = warnings.filter { open.contains($0.id) }
        let compact = warnings.filter { !open.contains($0.id) }
        Group {
            if inline {
                HStack(spacing: 4) {
                    ForEach(full) { warning in
                        line(warning).photoOverlay("warning \(warning.id)")
                    }
                    ForEach(compact) { warning in
                        icon(warning).photoOverlay("warning \(warning.id) icon")
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(full) { warning in
                        // Opened by a tap on its icon (full screen): user-opened.
                        line(warning).photoOverlay("warning \(warning.id)", userOpened: iconsOnly)
                    }
                    if !compact.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(compact) { warning in
                                icon(warning).photoOverlay("warning \(warning.id) icon")
                            }
                        }
                    }
                }
            }
        }
        .onAppear { announce(warnings) }
        .onChange(of: warnings.map(Self.key)) { _, _ in announce(warnings) }
    }

    private static func key(_ warning: DeviceWarning) -> String { "\(warning.id)|\(warning.level)" }

    /// Shows new warnings (and ones whose level changed) in full; forgets ones that went away,
    /// so they show in full again if they come back.
    private func announce(_ list: [DeviceWarning]) {
        let current = Set(list.map(Self.key))
        announced.formIntersection(current)
        open.formIntersection(Set(list.map(\.id)))
        for warning in list where !announced.contains(Self.key(warning)) {
            announced.insert(Self.key(warning))
            // Over the photo (full screen) a new warning stays an icon: its text would cover the photo.
            if iconsOnly {
                CaptureDiagnostics.mark("warning shown as an icon over the photo (full screen): \(warning.id)")
            } else {
                show(warning.id, reason: "new \(warning.level)")
            }
        }
    }

    /// Full text now; on a phone, back to an icon after fullTextSeconds (unless its tips are
    /// open). On the iPad the text stays: it has room, and hides little of the picture (operator:
    /// "on a bigger screen it is no big deal but on a phone it's a problem").
    private func show(_ id: String, reason: String) {
        open.insert(id)
        let token = (showing[id] ?? 0) + 1
        showing[id] = token
        CaptureDiagnostics.mark("warning shown in full (\(reason)): \(id)")
        guard !DeviceKind.isLargeRemote else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.fullTextSeconds * 1_000_000_000)
            guard showing[id] == token, openTips != id, open.contains(id) else { return }
            open.remove(id)
            CaptureDiagnostics.mark("warning shrunk to an icon: \(id)")
        }
    }

    private func shrink(_ id: String) {
        guard open.remove(id) != nil else { return }
        showing[id] = (showing[id] ?? 0) + 1
        if openTips == id { openTips = nil }
        CaptureDiagnostics.mark("warning shrunk to an icon (tapped): \(id)")
    }

    /// Small coloured icon in place of the text; tap to read it.
    private func icon(_ warning: DeviceWarning) -> some View {
        let red = warning.level == .red
        return Button {
            show(warning.id, reason: "tapped")
        } label: {
            Image(systemName: warning.symbol)
                .font(.caption.bold())
                .frame(width: 30, height: 24)
                .foregroundStyle(.themeInk(on: red ? .error : .warning))
                .background(red ? .themeError : .themeWarning, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(red ? Text("Warning: \(warning.text)", comment: "VoiceOver: a red warning")
                                : Text("Caution: \(warning.text)", comment: "VoiceOver: an amber warning"))
        .accessibilityHint("Shows the warning text")
    }

    @ViewBuilder
    private func line(_ warning: DeviceWarning) -> some View {
        if let tips = warning.tips, !tips.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    if openTips == warning.id {
                        openTips = nil
                        CaptureDiagnostics.mark("warning tips closed: \(warning.id)")
                        show(warning.id, reason: "tips closed")
                    } else {
                        openTips = warning.id
                        CaptureDiagnostics.mark("warning tips opened: \(warning.id)")
                    }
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
            Button {
                shrink(warning.id)
            } label: {
                bar(warning, hasTips: false)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shrinks the warning to an icon")
        }
    }

    private func bar(_ warning: DeviceWarning, hasTips: Bool) -> some View {
        let red = warning.level == .red
        return HStack(spacing: 6) {
            Image(systemName: warning.symbol)
                .accessibilityHidden(true)
            // Two lines: the hot-phone warning explains that the Enhanced view is off.
            Text(verbatim: warning.text)
                .lineLimit(inline ? 1 : 2)
                .minimumScaleFactor(inline ? 0.6 : 0.7)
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
        .foregroundStyle(.themeInk(on: red ? .error : .warning))
        .background(red ? .themeError : .themeWarning, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(red ? Text("Warning: \(warning.text)", comment: "VoiceOver: a red warning")
                                : Text("Caution: \(warning.text)", comment: "VoiceOver: an amber warning"))
    }
}

/// Blue "Repeat 3 of 30 · next 0:07 · 82%" while a Repeat run is going.
/// Scope focus away from infinity (operator 2026-12-30: "focus should be on infinite in scope mode by default"): "Focus
/// manual 0.83" or "Focus auto" in the warning colour; a tap puts the focus back at infinity. At infinity the top bar's
/// focus badge reads "∞" instead (ScopeFocusChip.topBarBadge).
struct ScopeFocusChip: View {
    let chip: ScopeFocusRule.Chip
    let onInfinity: () -> Void

    /// The indicator for a camera phone's state (nil: not in Scope, an older camera phone, mounting, the focus assistant).
    static func chip(_ s: RemoteState) -> ScopeFocusRule.Chip? {
        ScopeFocusRule.chip(scopeMode: s.scopeMode, mounting: s.mounting == true, focusHelper: s.scopeFocus != nil,
                            locked: s.isFocusLocked, lens: s.lensPosition)
    }

    /// The top bar's focus badge: its text, whether it is highlighted, and what VoiceOver reads.
    struct TopBarBadge {
        var text: LocalizedStringResource
        var on: Bool
        var shownSpoken: LocalizedStringResource
    }

    /// "∞" in Scope at infinity (read "Focus ∞"), otherwise MF / AF as before; highlighted when held off infinity.
    static func topBarBadge(_ chip: ScopeFocusRule.Chip?, locked: Bool) -> TopBarBadge {
        switch chip {
        case .infinity?: return TopBarBadge(text: "∞", on: false, shownSpoken: "Focus ∞")
        case .manual?: return TopBarBadge(text: "MF", on: true, shownSpoken: "MF")
        case .auto?: return TopBarBadge(text: "AF", on: true, shownSpoken: "AF")
        case nil: return TopBarBadge(text: locked ? "MF" : "AF", on: locked, shownSpoken: locked ? "MF" : "AF")
        }
    }

    private var label: LocalizedStringResource {
        switch chip {
        case .manual(let lens): return "Focus manual \(ShownNumber.fixed(Double(lens), decimals: 2))"
        case .auto: return "Focus auto"
        case .infinity: return "Focus ∞"
        }
    }

    var body: some View {
        Button(action: ControlProbe.action("Scope focus chip", onInfinity)) {
            HStack(spacing: 4) {
                Text(label)
                Text(verbatim: "→ ∞")
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(.themeInk(on: .warning))
            .background(.themeWarning, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityHint(Text("Back to focus at infinity"))
        .accessibilityIdentifier("scopeFocusChip")
    }
}

struct RepeatLabel: View {
    let text: LocalizedStringResource

    var body: some View {
        Label(text, systemImage: "repeat")
            .font(.caption.bold().monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(.themeInk(on: .action))
            .background(.themeAction, in: Capsule())
    }
}

/// Red "REC 0:12" while a video is recording.
struct RecordingLabel: View {
    let seconds: Int

    var body: some View {
        Text("● REC \(String(format: "%d:%02d", seconds / 60, seconds % 60))", comment: "Recording a video: minutes and seconds")
            .font(.caption.bold().monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(.themeInk(on: .error))
            .background(.themeError, in: Capsule())
            .accessibilityLabel("Recording, \(seconds / 60) minutes \(seconds % 60) seconds")
    }
}

/// Shake meter in the theme: Text colour = still, Warning = settling, Error = shaking.
struct ShakeDot: View {
    let level: ShakeLevel

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 14, height: 14)
            .overlay(Circle().stroke(.themeBackground.opacity(0.6), lineWidth: 1))
            .padding(6)
            .background(.themeChip, in: Circle())
            .accessibilityElement()
            .accessibilityLabel("Steadiness")
            .accessibilityValue(label)
    }

    private var color: ThemeStyle {
        switch level {
        case .still: return .themeText
        case .settling: return .themeWarning
        case .shaking: return .themeError
        }
    }

    private var label: Text {
        switch level {
        case .still: return Text("Still", comment: "Steadiness of the phone")
        case .settling: return Text("Settling", comment: "Steadiness of the phone")
        case .shaking: return Text("Shaking", comment: "Steadiness of the phone")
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
                .fill(.themeText.opacity(0.85))
                // The last bin turns the Error colour when highlights are blown.
                if analysis.clippedFraction > 0.002 {
                    Rectangle()
                        .fill(.themeError)
                        .frame(width: max(w, 3), height: geo.size.height)
                        .position(x: geo.size.width - max(w, 3) / 2, y: geo.size.height / 2)
                }
            }
            .frame(width: 120, height: 44)
            if analysis.clippedFraction > 0.002 {
                Text("Blown \(ShownNumber.fixed(Double(analysis.clippedFraction) * 100, decimals: 1))%", comment: "Share of the picture that is overexposed")
                    .font(.caption2.bold())
                    .foregroundStyle(.themeError)
            }
        }
        .padding(6)
        .background(.themeChip, in: RoundedRectangle(cornerRadius: 6))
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
    /// Controls are tinted white while it is on: the system's blue under the red multiply came out black, so the ⋯
    /// button (where night mode is switched off) and every tinted control disappeared (operator 2026-12-19: "the
    /// three dots are invisible in nightmode"). White under the filter shows as clear red.
    /// Under the filter the screens draw with the Night theme's roles (red on black, Design/Themes.md), so a light
    /// theme (Daylight) never turns into a bright red screen, and Night's dim text and warnings keep their contrast.
    func nightMode(_ on: Bool) -> some View { modifier(NightModeFilter(on: on)) }
}

private struct NightModeFilter: ViewModifier {
    let on: Bool
    @Environment(\.justScopeTheme) private var theme

    func body(content: Content) -> some View {
        content
            .tint(on ? NightFilter.controlTint : nil)
            .environment(\.nightModeOn, on)
            .environment(\.justScopeTheme, on ? ThemeCatalog.night : theme)
            .overlay {
                if on {
                    ZStack {
                        NightFilter.red.blendMode(.multiply)
                        NightFilter.dim
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }
            }
    }
}

/// The night filter's own colours: the filter itself, not a theme role (the Night theme's roles are what it filters).
enum NightFilter {
    /// Multiplied over everything: only red passes.
    static let red = Color(red: 1, green: 0, blue: 0)
    /// Then darkened by a third, for dark-adapted eyes.
    static let dim = Color(red: 0, green: 0, blue: 0).opacity(0.35)
    /// Controls under the filter: white, which shows as clear red (the system blue came out black, 2026-12-19).
    static let controlTint = Color(red: 1, green: 1, blue: 1)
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
        Self.darkShown = true
        screen.brightness = 0
        CaptureDiagnostics.mark(String(format: "screen dark: brightness -> 0 (user's %.2f kept)", saved))
    }

    private func restore() {
        savedBrightness = nil
        Self.darkShown = false
        Self.restoreBrightness(reason: "screen on")
    }

    /// Puts back the user's stored brightness, if any. Also called when the camera screen opens
    /// with the screen on, for a dark screen the app was closed from without waking.
    static func restoreBrightness(reason: String) {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: brightnessKey) != nil, let screen = currentScreen else { return }
        let saved = defaults.double(forKey: brightnessKey)
        // Field power saver still on: back to its dimmed level, and the person's own brightness stays stored.
        if powerSaverDim {
            let dimmed = PowerSaverPolicy.dimmedBrightness(user: CGFloat(saved))
            screen.brightness = dimmed
            CaptureDiagnostics.mark(String(format: "screen brightness %.2f, dimmed by the power saver (user's %.2f kept) (%@)", dimmed, saved, reason))
            return
        }
        screen.brightness = CGFloat(saved)
        defaults.removeObject(forKey: brightnessKey)
        CaptureDiagnostics.mark(String(format: "screen dark: brightness back to %.2f (%@)", saved, reason))
    }

    private var currentScreen: UIScreen? { Self.currentScreen }

    /// The dark screen is showing (brightness 0).
    private static var darkShown = false
    /// Field power saver dims the screen (PowerSaverPolicy.dimmedBrightness), sharing the stored brightness above.
    private(set) static var powerSaverDim = false

    /// Field power saver on or off, or the app leaving (`active` false) or coming back: dims the screen to the power
    /// saver's level, or puts the person's brightness back. iOS keeps an app's brightness after it closes, so the
    /// brightness is put back whenever the app leaves and dimmed again when it returns.
    static func setPowerSaverDim(_ on: Bool, active: Bool = true, reason: String) {
        let want = on && active
        guard want != powerSaverDim else { return }
        powerSaverDim = want
        guard let screen = currentScreen else { return }
        if want {
            let defaults = UserDefaults.standard
            if defaults.object(forKey: brightnessKey) == nil {
                defaults.set(Double(screen.brightness), forKey: brightnessKey)
            }
            guard !darkShown else { return }
            restoreBrightness(reason: reason)
        } else if !darkShown {
            restoreBrightness(reason: reason)
        }
    }

    private static var currentScreen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }
}

private struct NightModeOnKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Set by .nightMode(_:) for everything under it.
    var nightModeOn: Bool {
        get { self[NightModeOnKey.self] }
        set { self[NightModeOnKey.self] = newValue }
    }
}

/// A control's own colour when it has one (on: yellow, red …); otherwise, in night mode, white like every other control.
/// `.tint(nil)` brought back the system blue, which the night filter turns black (Loupe and Peaking were invisible in
/// night mode, screenshot 2026-12-19).
private struct NightAwareTint: ViewModifier {
    let color: Color?
    @Environment(\.nightModeOn) private var night
    func body(content: Content) -> some View {
        content.tint(color ?? (night ? NightFilter.controlTint : nil))
    }
}

/// The same with a theme role (On for a control that is on), taken from the theme in use.
private struct NightAwareRoleTint: ViewModifier {
    let role: ThemeRoles.Role?
    @Environment(\.justScopeTheme) private var theme
    func body(content: Content) -> some View {
        content.modifier(NightAwareTint(color: role.map { theme.color($0) }))
    }
}

extension View {
    func nightAwareTint(_ color: Color?) -> some View { modifier(NightAwareTint(color: color)) }
    /// A control's tint from a theme role when it has one (`loupe ? .on : nil`); otherwise the normal tint.
    func nightAwareTint(role: ThemeRoles.Role?) -> some View { modifier(NightAwareRoleTint(role: role)) }
}
