//
// File: DigiScope/PressAndHoldViews.swift
// Description: The press-and-hold shortcuts on screen (Design/Press-And-Hold.md; rules in PressAndHold.swift):
//              `.holdAction` adds a 0.5 s hold with a light haptic tick and the same action as a named VoiceOver
//              action; HoldCenter swallows the tap that ends a hold, logs `hold.<name>` with the result, and shows
//              each hold's one-time hint ("Tip: hold … to …", once per hold, dismissable; controller 2026-12-25:
//              every hold shows a visible hint once so it can be found without the manual).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-25
// Last Updated By: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes):
//               the AE/AF LOCK label (part 2: live picture, last photo, Settings, quick choice, ⋯)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): lock label text black or white on On; hint on the theme's chip
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter hold's hint
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 J1): Review's hint names ⋯ → Select photos as well as the hold
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 leftovers): holdHints(_:inset:) puts the line above the content (Review's grid), not over it
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate4): a hold on a touch delivered late is judged by the touch's own times ([HOLD_LATE_TAP])
// Last Updated: 2027-01-02 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a0add3608fcd21a60): recognized(lateTap:) runs the control's tap when a UIKit recogniser
//               cancelled it (the ⋯ button)
//

import SwiftUI
import UIKit

@MainActor
final class HoldCenter: ObservableObject {
    static let shared = HoldCenter()

    /// The hint on screen now (one at a time).
    @Published private(set) var hint: HoldAction?
    private var hints = HoldHints(stored: UserDefaults.standard.string(forKey: HoldHints.storageKey))
    private var gate = HoldTapGate()
    private var hideTask: Task<Void, Never>?

    /// A hold triggered: haptic tick, the tap that ends it is swallowed, logged. `key` tells two controls of the same
    /// hold apart (the Focus tab from the Exposure tab).
    func fired(_ a: HoldAction, key: String? = nil, voiceOver: Bool = false) {
        if !voiceOver { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        gate.fired(key ?? a.rawValue, at: Date())
        Self.log(a, "triggered by \(voiceOver ? "VoiceOver action" : "hold")\(key.map { " on \($0)" } ?? "")")
        // Found without the hint: it need not be shown any more.
        if hints.markShown(a) { save() }
        if hint == a { dismissHint() }
    }

    /// Holds recognised on a touch the busy main thread delivered late, waiting for its queued release (LateHoldRule).
    private var pending: [String: (HoldAction, () -> Void)] = [:]

    /// SwiftUI recognised a hold: acted on at once, unless the touch reached the app late (main thread busy), when its
    /// own timestamps decide (build 13 gate round 4: a 58 ms tap handled 2.8 s late opened the preset list).
    /// `lateTap`: what the control's tap does, run when the hold turns out to be a late tap whose own tap the recogniser
    /// cancelled (a UIKit long press cancels the button's touch: the ⋯ button, HoldMenuUIButton). Nil for SwiftUI, whose
    /// Button still gets its tap.
    func recognized(_ a: HoldAction, key: String? = nil, lateTap: (() -> Void)? = nil, perform: @escaping () -> Void) {
        let k = key ?? a.rawValue
        guard let t = TouchTrace.lastTouch else { fired(a, key: key); perform(); return }
        switch LateHoldRule.judge(down: t.down, delivered: t.delivered, up: t.up, now: ProcessInfo.processInfo.systemUptime) {
        case .hold:
            pending[k] = nil
            fired(a, key: key)
            perform()
        case .tap:
            pending[k] = nil
            Self.log(a, String(format: "not a hold: a tap delivered %.0f ms late (main thread busy), held %.0f ms by its own times%@ [HOLD_LATE_TAP]",
                               (t.delivered - t.down) * 1000, ((t.up ?? t.down) - t.down) * 1000,
                               lateTap == nil ? "" : "; acted on as the tap"), level: .warning)
            lateTap?()
        case .undecided:
            pending[k] = (a, perform)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                guard let self, self.pending[k] != nil else { return }
                self.recognized(a, key: key, lateTap: lateTap, perform: perform)
            }
        }
    }

    /// Whether a tap should act (false for the release that ends a hold).
    func tapAllowed(_ a: HoldAction, key: String? = nil) -> Bool {
        let k = key ?? a.rawValue
        // A late hold still waiting for this release: its timestamps decide now, before the tap acts.
        if let (action, perform) = pending[k] {
            recognized(action, key: key, perform: perform)
        }
        return gate.tapAllowed(k, at: Date())
    }

    /// `hold.<name>: <result>` in the always-on log (counts and values only).
    nonisolated static func log(_ a: HoldAction, _ result: String, level: DiagLevel? = nil) {
        CaptureDiagnostics.mark("\(a.logName): \(result)", level: level)
    }

    /// Shows the first hint not yet shown among the holds possible on this screen.
    func offerHint(among possible: [HoldAction]) {
        guard hint == nil, let a = hints.next(among: possible) else { return }
        hints.markShown(a)
        save()
        hint = a
        Self.log(a, "hint shown")
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            self?.hint = nil
        }
    }

    func dismissHint() {
        if let h = hint { Self.log(h, "hint dismissed") }
        hint = nil
        hideTask?.cancel()
    }

    /// Test mode: show every hint again (device suite, -diagResetHoldHints YES).
    func resetHints() {
        hints = HoldHints()
        save()
        CaptureDiagnostics.mark("hold hints reset (all shown again)")
    }

    private func save() { UserDefaults.standard.set(hints.stored, forKey: HoldHints.storageKey) }

    /// The hint's text.
    static func shownText(_ a: HoldAction) -> LocalizedStringResource {
        switch a {
        case .reviewSelect: return "Tip: hold a photo, or use ⋯ → Select photos, to choose several."
        case .reviewDetails: return "Tip: hold the photo to see how it was taken."
        case .livePicture: return "Tip: hold the picture to lock focus and exposure there."
        case .lastPhoto: return "Tip: hold the last photo to delete, flag, reject or share it."
        case .tab: return "Tip: hold a tab to set it back to automatic."
        case .slider: return "Tip: hold a slider's name to set it back to its default."
        case .zoomOne: return "Tip: hold 1× to fit the eyepiece."
        case .settings: return "Tip: hold Settings to open all settings."
        case .quickPin: return "Tip: hold a setting here to pin or unpin it."
        case .more: return "Tip: hold ⋯ to turn Night mode on or off."
        case .presets: return "Tip: hold the shutter to load a preset."
        }
    }
}

extension EnvironmentValues {
    /// The control panel's reset for a slider hold (step, the slider's English name); nil: sliders take no hold.
    @Entry var holdReset: ((HoldResetStep, String) -> Void)? = nil
}

struct HoldModifier: ViewModifier {
    let action: HoldAction
    let key: String?
    let name: LocalizedStringResource
    let enabled: Bool
    let perform: () -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if enabled {
            content
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: HoldTiming.minimumDuration).onEnded { _ in
                        // Judged by the touch's own times when it reached the app late (LateHoldRule).
                        HoldCenter.shared.recognized(action, key: key, perform: perform)
                    })
                .accessibilityAction(named: Text(name)) {
                    HoldCenter.shared.fired(action, key: key, voiceOver: true)
                    perform()
                }
        } else {
            content
        }
    }
}

extension View {
    /// A 0.5 s hold doing `perform` (haptic, logged, also a VoiceOver action named `name`). A Button's own tap must
    /// check `HoldCenter.shared.tapAllowed(action, key:)` so the release after a hold does not also tap.
    func holdAction(_ action: HoldAction, key: String? = nil, name: LocalizedStringResource, enabled: Bool = true,
                    perform: @escaping () -> Void) -> some View {
        modifier(HoldModifier(action: action, key: key, name: name, enabled: enabled, perform: perform))
    }

    /// The one-time hint of the first hold possible here that has not been shown, as a line at the top. `inset`: the line
    /// takes room above the content rather than lying over it (Review's grid: it covered the first row on the iPhone, as
    /// Android's covered the last, build 13 layout matrix 2026-12-31).
    func holdHints(_ possible: [HoldAction], inset: Bool = false) -> some View {
        modifier(HoldHintModifier(possible: possible, inset: inset))
    }
}

/// The yellow "AE/AF LOCK" label over the live picture while a hold's lock lasts (both phones). Not translated, as in
/// Apple's Camera app; VoiceOver reads it in words.
struct AEAFLockLabel: View {
    let text: String
    var body: some View {
        // The theme's "On" colour (Standard: yellow #FFCC00; Design/Themes.md), black or white text on it.
        Text(verbatim: text)
            .font(.caption.weight(.bold))
            .foregroundStyle(.themeInk(on: .on))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(.themeOn, in: RoundedRectangle(cornerRadius: 4))
            .accessibilityLabel(Text("Focus and exposure locked"))
            .accessibilityIdentifier("hold.aeafLock")
    }
}

struct HoldHintModifier: ViewModifier {
    let possible: [HoldAction]
    /// true: the line takes room at the top (a scroll view's content starts below it) instead of lying over it.
    var inset = false
    @ObservedObject private var center = HoldCenter.shared

    func body(content: Content) -> some View {
        Group {
            if inset {
                content.safeAreaInset(edge: .top, spacing: 0) { line }
            } else {
                content.overlay(alignment: .top) { line }
            }
        }
        .onAppear { center.offerHint(among: possible) }
        .onChange(of: center.hint) { _, h in
            if inset, let h, possible.contains(h) {
                HoldCenter.log(h, "hint shown above the content (the content starts below it, nothing covered)")
            }
        }
    }

    @ViewBuilder private var line: some View {
                if let h = center.hint, possible.contains(h) {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.tap").accessibilityHidden(true)
                        Text(HoldCenter.shownText(h)).font(.footnote).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button { center.dismissHint() } label: {
                            Image(systemName: "xmark").font(.footnote.weight(.semibold)).frame(width: 30, height: 30)
                        }
                        .accessibilityLabel(Text("Dismiss"))
                        .accessibilityIdentifier("hold.hint.dismiss")
                    }
                    .padding(.leading, 12).padding(.vertical, 4).padding(.trailing, 4)
                    .background(.themeChip, in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 8).padding(.top, 4)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("hold.hint")
                    .transition(.opacity)
                }
    }
}
