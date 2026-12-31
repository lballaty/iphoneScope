//
// File: DigiScope/ScopeModeSwitch.swift
// Description: The Scope / No scope switch in the top bar (plan E23, Design/Scope-Modes.md §7) and No scope's level line
//              (Q4), on the camera phone, the iPhone and iPad remote and the Mac remote:
//                - ScopeModeSwitch: two parts (Scope | No scope) where there is room (iPad, Mac), one button with the
//                  current mode's icon and short name elsewhere (a tap switches); VoiceOver reads "Mode: Scope", hint
//                  "Double-tap to switch to No scope". Each phone sends the same command (setScopeMode), so the camera
//                  phone decides, logs and may refuse (mounting, a run in progress).
//                - LevelIndicator: a thin horizon line over the picture, turned by the camera phone's tilt (0.5° steps,
//                  drawn only when it changes), in the theme's On colour within 1° of level; it takes no touches.
//              The mode and lens names on screen (ScopeMode.shownName, shownShortName; ScopeLens.Kind.shownName).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopemode)
// Created: 2026-12-29
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode review fixes): the level line turned by the roll (along the horizon sideways too);
//               ScopeAidsOnScreen (what is drawn, for the camera's self-check)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): the part that is on outlined in green (ThemeGood) and read as selected, a two-icon form
//               for phones; the front/back tilt reading under the level line (ScopePitch) with its own ⋯ switch; the
//               level line's "level" colour is the same green
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): the tilt reading marked "cal." and read "Scope pointing …" when it is the scope's
//               elevation; ScopeLevelCalibrationRow (the ⋯ row) and ScopeLevelCalibrationOverlay (hold-still countdown)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): the tilt reading 18 pt below the level line (was 24), clear of a suggestion chip
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
//

import SwiftUI

extension ScopeMode {
    var shownName: LocalizedStringResource {
        switch self {
        case .scope: LocalizedStringResource("Scope", comment: "Mode switch: the phone on a spotting scope or telescope (Czech: Dalekohled)")
        case .noScope: LocalizedStringResource("No scope", comment: "Mode switch: the phone used as a camera without a scope (Czech: Bez dalekohledu)")
        }
    }

    /// The one-button form on narrow phones.
    var shownShortName: LocalizedStringResource {
        switch self {
        case .scope: LocalizedStringResource("scope.short", defaultValue: "Scope", comment: "Mode switch on a narrow phone, short form of Scope (Czech: Dalek.)")
        case .noScope: LocalizedStringResource("noScope.short", defaultValue: "No scope", comment: "Mode switch on a narrow phone, short form of No scope (Czech: Bez)")
        }
    }

    var symbol: String { self == .scope ? "binoculars" : "camera" }
}

extension ScopeLens.Kind {
    var shownName: LocalizedStringResource {
        switch self {
        case .ultraWide: LocalizedStringResource("Ultra wide", comment: "The phone's ultra wide (0.5×) camera lens")
        case .wide: LocalizedStringResource("Wide (main)", comment: "The phone's main (1×) camera lens")
        case .telephoto: LocalizedStringResource("Telephoto", comment: "The phone's telephoto (2×, 3× or 5×) camera lens")
        }
    }
}

struct ScopeModeSwitch: View {
    /// segmented: two parts with icon and name (iPad, Mac); pair: two parts, the icons alone (a phone where both fit);
    /// compact: one button, icon and short name; icon: one button, the icon alone, so a phone's top bar stays one row
    /// where nothing wider fits (VoiceOver still reads the mode).
    /// The part that is on (or the one button, which shows the mode that is on) has a green outline (ThemeGood; operator
    /// 2026-12-30: "highlight the outline of the button that is on with a green line so it is clear that one is active")
    /// and VoiceOver reads it as selected.
    enum Style { case segmented, pair, compact, icon }

    /// The outline's width and corner (the bordered button's own shape is set to the same corner).
    static let outlineWidth: CGFloat = 2
    static let corner: CGFloat = 8

    let mode: ScopeMode
    let style: Style
    /// "camera phone" or "remote", for the log.
    let phone: String
    var enabled = true
    let onSwitch: (ScopeMode) -> Void

    var body: some View {
        switch style {
        case .segmented: parts(withNames: true)
        case .pair: parts(withNames: false)
        case .compact: compact(iconOnly: false)
        case .icon: compact(iconOnly: true)
        }
    }

    private func choose(_ next: ScopeMode, how: String) {
        guard next != mode else { return }
        CaptureDiagnostics.mark("scope mode: \(next.rawValue) asked on the \(phone) (\(how)), was \(mode.rawValue)")
        onSwitch(next)
    }

    private var outline: some View {
        RoundedRectangle(cornerRadius: Self.corner).strokeBorder(.themeGood, lineWidth: Self.outlineWidth)
            .allowsHitTesting(false)
    }

    private func compact(iconOnly: Bool) -> some View {
        Button {
            choose(mode.other, how: iconOnly ? "mode icon" : "mode button")
        } label: {
            if iconOnly {
                Image(systemName: mode.symbol)
            } else {
                Label {
                    Text(mode.shownShortName).lineLimit(1)
                } icon: {
                    Image(systemName: mode.symbol)
                }
                .font(.footnote.weight(.semibold))
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: Self.corner))
        .nightAwareTint(role: mode == .noScope ? .on : nil)
        // The one button shows the mode that is on: outlined like the part that is on in the two-part forms.
        .overlay { outline }
        .fixedSize()
        .disabled(!enabled)
        .accessibilityLabel(Text("Mode: \(String(localized: mode.shownName))", comment: "VoiceOver: the Scope / No scope switch and the mode in use"))
        .accessibilityHint(Text("Double-tap to switch to \(String(localized: mode.other.shownName))", comment: "VoiceOver hint of the Scope / No scope switch"))
        .accessibilityAddTraits(.isSelected)
        .accessibilityIdentifier("scopeMode")
        .hitCheckTarget("Mode")
    }

    private func parts(withNames: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(ScopeMode.allCases, id: \.self) { m in
                Button {
                    choose(m, how: withNames ? "two-part switch" : "two-icon switch")
                } label: {
                    Group {
                        if withNames {
                            Label {
                                Text(m.shownName).lineLimit(1)
                            } icon: {
                                Image(systemName: m.symbol)
                            }
                            .font(.footnote.weight(m == mode ? .semibold : .regular))
                            .padding(.horizontal, 10)
                        } else {
                            Image(systemName: m.symbol)
                                .font(.footnote.weight(m == mode ? .semibold : .regular))
                                .padding(.horizontal, 2)
                        }
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: Self.corner))
                .nightAwareTint(role: m == mode ? .on : nil)
                .overlay { if m == mode { outline } }
                .accessibilityLabel(Text(m.shownName))
                .accessibilityAddTraits(m == mode ? .isSelected : [])
                .accessibilityIdentifier("scopeMode.\(m.rawValue)")
            }
        }
        .fixedSize()
        .disabled(!enabled)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Mode: \(String(localized: mode.shownName))", comment: "VoiceOver: the Scope / No scope switch and the mode in use"))
        .hitCheckTarget("Mode")
    }
}

/// The ⋯ menu's switches for the level line and the front/back tilt under it (Screen and power; No scope only).
enum LevelIndicatorSetting {
    static func menuRow(isOn: Binding<Bool>) -> HoldMenuItem {
        .toggle(String(localized: "Level line", comment: "⋯ menu switch (No scope mode): a line over the picture showing whether the phone is held level"),
                image: "level", isOn: isOn)
    }

    /// The front/back tilt's own switch (ScopePitch, on by default); greyed while the level line is off, which hides both.
    static func pitchRow(isOn: Binding<Bool>, levelLine: Bool) -> HoldMenuItem {
        .toggle(String(localized: "Front/back tilt", comment: "⋯ menu switch (No scope mode): under the level line, how far the camera points up or down"),
                image: "arrow.up.and.down", isOn: isOn, disabled: !levelLine)
    }

    static func logPitch(_ on: Bool, phone: String) {
        CaptureDiagnostics.mark("front/back tilt switched \(on ? "on" : "off") (\(phone))")
    }
}

/// The ⋯ menu's quick scope level calibration row (Scope only, on the top level of both phones' menus; operator
/// 2026-12-30: "calibration should be quickly available from main menu"). ScopeLevelCalibration has the rules.
enum ScopeLevelCalibrationRow {
    static func menuRow(perform: @escaping () -> Void) -> HoldMenuItem {
        .action(String(localized: "Calibrate scope level",
                       comment: "⋯ menu (Scope mode): point the scope level, hold still 3 s, and the front/back tilt then shows the scope's own elevation (Czech: Kalibrovat náklon dalekohledu)"),
                image: "scope", id: ScopeLevelCalibration.menuID, perform: perform)
    }
}

/// The hold-still countdown of the quick scope level calibration: one line of instruction, 3 – 2 – 1, Cancel. When the
/// countdown ends `finish` runs (the camera phone calibrates from its last second of readings; the remote sends the
/// calibrateAim command). Closing it early is logged as cancelled.
struct ScopeLevelCalibrationOverlay: View {
    /// "camera phone" or "remote", for the log.
    let phone: String
    let finish: () -> Void
    let cancel: () -> Void
    @State private var left = ScopeLevelCalibration.holdSeconds
    @State private var done = false

    var body: some View {
        VStack(spacing: 6) {
            Text("Point the scope level (or at a distant point at eye height) and hold still",
                 comment: "Quick scope level calibration (⋯ menu, Scope): the one-line instruction shown during the 3-second countdown")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: "\(left)")
                .font(.title2.weight(.semibold).monospacedDigit())
                .accessibilityLabel(Text("\(left) seconds", comment: "VoiceOver: the scope level calibration's countdown"))
            Button {
                guard !done else { return }
                done = true
                CaptureDiagnostics.mark(ScopeLevelCalibration.cancelledLogText(source: phone))
                cancel()
            } label: {
                Text("Cancel")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("scopeLevelCalibration.cancel")
        }
        .foregroundStyle(.themeText)
        .padding(12)
        .frame(maxWidth: 300)
        .background(.themeChip, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scopeLevelCalibration")
        .task {
            for n in ScopeLevelCalibration.countdown {
                left = n
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled || done { return }
            }
            guard !done else { return }
            done = true
            finish()
        }
        .onDisappear {
            guard !done else { return }
            done = true
            CaptureDiagnostics.mark(ScopeLevelCalibration.cancelledLogText(source: "\(phone), closed"))
        }
    }
}

/// No scope's level line (E23 Q4): turned by minus the phone's roll, so it lies along the real horizon whether the phone
/// is held upright or sideways (the app's screen is portrait-only, so held sideways the horizon runs up the screen).
/// Review 2026-12-29: it was turned by the tilt from the nearest quarter turn, which drew it across the horizon sideways.
/// Under it, not turned, the front/back tilt (ScopePitch, operator 2026-12-30): an arrow and "4.5° up" / "4.5° down",
/// or "Level" within 1°. Both are green when level (ThemeGood, as the Scope / No scope outline).
struct LevelIndicator: View {
    /// The phone's roll in degrees (ScopeLevel.updated: 0 upright and level, ±90 sideways), nil: not shown.
    let roll: Double?
    /// The camera's elevation in degrees (ScopePitch.updated, + up), nil: the tilt reading is not shown (its switch is
    /// off, or an older camera phone sends none).
    var pitch: Double? = nil
    /// The pitch is the scope's own elevation (Scope, calibrated: feat/scopelevelcal), not the phone camera's.
    var calibrated = false

    var body: some View {
        if let roll {
            let level = ScopeLevel.isLevel(roll)
            HStack(spacing: 18) {
                Capsule().frame(width: 46, height: level ? 3 : 2)
                Circle().stroke(lineWidth: 1.5).frame(width: 10, height: 10)
                Capsule().frame(width: 46, height: level ? 3 : 2)
            }
            .foregroundStyle(level ? .themeGood : .themeText)
            .opacity(level ? 0.95 : 0.75)
            .rotationEffect(.degrees(-roll))
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(level ? Text("Level", comment: "VoiceOver: No scope's level line, the phone is held level")
                                      : Text("Tilted \(ShownNumber.upTo(abs(ScopeLevel.tilt(rollDeg: roll)), decimals: 1))°", comment: "VoiceOver: No scope's level line, how far the phone is tilted"))
            .accessibilityIdentifier("levelIndicator")
            // Just below the line's middle, over the line when the phone is held sideways (the chip keeps it readable).
            // 18 pt down (was 24): its top still clears the 10 pt circle, and its bottom clears a smart-suggestion chip at
            // the bottom of a 249 pt photo (320 pt phone, panel open; build 13 layout matrix: levelPitch × suggestion.chip).
            .overlay { if let pitch { PitchReading(pitch: pitch, calibrated: calibrated).offset(y: 18) } }
        } else if let pitch {
            // The phone lies nearly flat (no line: it spun, audit D6, Design/Phone-Hold.md): the tilt reading alone, in
            // the same place.
            PitchReading(pitch: pitch, calibrated: calibrated).offset(y: 18)
        }
    }
}

/// The front/back tilt under the level line: never turned with it, small, on a chip so it reads over any picture.
struct PitchReading: View {
    let pitch: Double
    /// The scope's own elevation (a scope level calibration in Scope): marked "cal." and read as the scope's.
    var calibrated = false

    var body: some View {
        let level = ScopePitch.isLevel(pitch)
        let amount = ShownNumber.upTo(abs(pitch), decimals: 1)
        HStack(spacing: 3) {
            Image(systemName: level ? "equal" : pitch > 0 ? "arrow.up" : "arrow.down")
                .font(.caption2.weight(.bold))
            Group {
                if level {
                    // Its own key: the level line's "Level" is Czech "Vodováha", this one "Vodorovně".
                    Text(LocalizedStringResource("pitch.level", defaultValue: "Level",
                                                 comment: "Front/back tilt under the level line (No scope): the camera points level (Czech: Vodorovně)"))
                } else if pitch > 0 {
                    Text("\(amount)° up", comment: "Front/back tilt under the level line (No scope): the camera points this many degrees up")
                } else {
                    Text("\(amount)° down", comment: "Front/back tilt under the level line (No scope): the camera points this many degrees down")
                }
            }
            .font(.caption2.weight(level ? .semibold : .regular).monospacedDigit())
            .lineLimit(1)
            if calibrated {
                Text("cal.", comment: "Front/back tilt under the level line (Scope): a small mark that the reading is the scope's own elevation after a scope level calibration (Czech: kal.)")
                    .font(.system(size: 9, weight: .semibold))
                    .opacity(0.8)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(level ? .themeGood : .themeText)
        .padding(.horizontal, 5)
        .padding(.vertical, 1)
        .background(.themeChip, in: RoundedRectangle(cornerRadius: 4))
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(calibrated
                            ? (level ? Text("Scope pointing level", comment: "VoiceOver: the front/back tilt after a scope level calibration, the scope points level")
                               : pitch > 0 ? Text("Scope pointing \(amount)° up", comment: "VoiceOver: the front/back tilt after a scope level calibration, the scope points this many degrees up")
                                           : Text("Scope pointing \(amount)° down", comment: "VoiceOver: the front/back tilt after a scope level calibration, the scope points this many degrees down"))
                            : (level ? Text("Camera pointing level", comment: "VoiceOver: No scope's front/back tilt, the camera points level")
                               : pitch > 0 ? Text("Camera pointing \(amount)° up", comment: "VoiceOver: No scope's front/back tilt, degrees up")
                                           : Text("Camera pointing \(amount)° down", comment: "VoiceOver: No scope's front/back tilt, degrees down")))
        .accessibilityIdentifier("levelPitch")
    }
}

/// The scope aids as actually drawn (E23 self-check; review 2026-12-29: the check must look at what is on screen, not
/// ask the same rule that decides it). Each live Fit to eyepiece and scope focus assistant button counts itself while it
/// is on screen. Main thread only.
enum ScopeAidsOnScreen {
    enum Aid: Hashable { case fitToEyepiece, scopeFocusAssistant }
    private static var counts: [Aid: Int] = [:]

    static func count(_ aid: Aid) -> Int { counts[aid] ?? 0 }
    fileprivate static func change(_ aid: Aid, by d: Int) { counts[aid] = max(0, count(aid) + d) }
}

private struct ScopeAidOnScreenModifier: ViewModifier {
    let aid: ScopeAidsOnScreen.Aid
    let counted: Bool
    /// Whether this view added itself, so it takes away exactly what it added even if `counted` changed meanwhile.
    @State private var added = false

    func body(content: Content) -> some View {
        content
            .onAppear { update(counted) }
            .onChange(of: counted) { _, now in update(now) }
            .onDisappear { update(false) }
    }

    private func update(_ want: Bool) {
        guard want != added else { return }
        ScopeAidsOnScreen.change(aid, by: want ? 1 : -1)
        added = want
    }
}

extension View {
    /// Counts this view as a drawn scope aid while `counted` (ScopeAidsOnScreen).
    func scopeAidOnScreen(_ aid: ScopeAidsOnScreen.Aid, counted: Bool) -> some View {
        modifier(ScopeAidOnScreenModifier(aid: aid, counted: counted))
    }
}
