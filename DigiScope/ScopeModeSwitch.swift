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
    /// segmented: two parts (iPad, Mac); compact: one button, icon and short name; icon: one button, the icon alone, so a
    /// phone's top bar stays one row where the short name does not fit (VoiceOver still reads the mode).
    enum Style { case segmented, compact, icon }

    let mode: ScopeMode
    let style: Style
    /// "camera phone" or "remote", for the log.
    let phone: String
    var enabled = true
    let onSwitch: (ScopeMode) -> Void

    var body: some View {
        switch style {
        case .segmented: segmented
        case .compact: compact(iconOnly: false)
        case .icon: compact(iconOnly: true)
        }
    }

    private func choose(_ next: ScopeMode, how: String) {
        guard next != mode else { return }
        CaptureDiagnostics.mark("scope mode: \(next.rawValue) asked on the \(phone) (\(how)), was \(mode.rawValue)")
        onSwitch(next)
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
        .nightAwareTint(role: mode == .noScope ? .on : nil)
        .fixedSize()
        .disabled(!enabled)
        .accessibilityLabel(Text("Mode: \(String(localized: mode.shownName))", comment: "VoiceOver: the Scope / No scope switch and the mode in use"))
        .accessibilityHint(Text("Double-tap to switch to \(String(localized: mode.other.shownName))", comment: "VoiceOver hint of the Scope / No scope switch"))
        .accessibilityIdentifier("scopeMode")
        .hitCheckTarget("Mode")
    }

    private var segmented: some View {
        HStack(spacing: 2) {
            ForEach(ScopeMode.allCases, id: \.self) { m in
                Button {
                    choose(m, how: "two-part switch")
                } label: {
                    Label {
                        Text(m.shownName).lineLimit(1)
                    } icon: {
                        Image(systemName: m.symbol)
                    }
                    .font(.footnote.weight(m == mode ? .semibold : .regular))
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                .nightAwareTint(role: m == mode ? .on : nil)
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

/// The ⋯ menu's switch for the level line (Screen and power; No scope only).
enum LevelIndicatorSetting {
    static func menuRow(isOn: Binding<Bool>) -> HoldMenuItem {
        .toggle(String(localized: "Level line", comment: "⋯ menu switch (No scope mode): a line over the picture showing whether the phone is held level"),
                image: "level", isOn: isOn)
    }
}

/// No scope's level line (E23 Q4): turned by minus the phone's roll, so it lies along the real horizon whether the phone
/// is held upright or sideways (the app's screen is portrait-only, so held sideways the horizon runs up the screen).
/// Review 2026-12-29: it was turned by the tilt from the nearest quarter turn, which drew it across the horizon sideways.
struct LevelIndicator: View {
    /// The phone's roll in degrees (ScopeLevel.updated: 0 upright and level, ±90 sideways), nil: not shown.
    let roll: Double?

    var body: some View {
        if let roll {
            let level = ScopeLevel.isLevel(roll)
            HStack(spacing: 18) {
                Capsule().frame(width: 46, height: level ? 3 : 2)
                Circle().stroke(lineWidth: 1.5).frame(width: 10, height: 10)
                Capsule().frame(width: 46, height: level ? 3 : 2)
            }
            .foregroundStyle(level ? .themeOn : .themeText)
            .opacity(level ? 0.95 : 0.75)
            .rotationEffect(.degrees(-roll))
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(level ? Text("Level", comment: "VoiceOver: No scope's level line, the phone is held level")
                                      : Text("Tilted \(ShownNumber.upTo(abs(ScopeLevel.tilt(rollDeg: roll)), decimals: 1))°", comment: "VoiceOver: No scope's level line, how far the phone is tilted"))
            .accessibilityIdentifier("levelIndicator")
        }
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
