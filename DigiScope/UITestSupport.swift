//
// File: DigiScope/UITestSupport.swift
// Description: Diagnostics-only bridge for the user-simulation UI tests (DigiScopeUITests), present only
//              when the app is launched with -diagCapture YES -diagUITest YES. A visible
//              strip inset from the screen's corner holds:
//                diag.mark   button: starts the next test step (ID UC<n> on the camera phone, UR<n> on the
//                            remote) and writes it to the log of the phone that executes the controls
//                diag.check  button: asks the camera to read itself back for that step
//                diag.state  element whose label is "key=value;…": the camera's readback for the last
//                            checked step and what this screen shows, so a UI test can compare them
//              Also marks where the visible picture is ("picture.visible"), so tests can tap inside it
//              and in the bars around it. Nothing here changes how a control behaves.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
// Created: 2026-12-11
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): -diagPutBackKeys "found":
//               saved keys the found state did not have are removed (removeKeysNotFound)
// Last Updated: 2026-12-16 by Claude Opus 5.5 (iphonescope worker-3e75cc, 2026-12-16-worker-3e75cc-03): diag.state carries
//               "hit.small=" (HitCheck's tap-area size check)
// Last Updated: 2026-12-17 by Claude Opus 5.5 (iphonescope-worker-stabilize session): the strip has its own small window
//               above sheets and the screen-off cover (UITestBridgeModel), so steps after the Repeat sheet can run
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): shown.aeafLock and shown.pinned for the press-and-hold tests
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the diagnostics test strip on the theme's chip
//

import SwiftUI
import UIKit

enum UITestSupport {
    static let enabled = CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagUITest")

    /// The screens' own saved choices (tabs, timer, loupe, full screen, grid, warnings): UI tests change
    /// them like a user does; the device suite puts them back with -diagPutBackKeys.
    static let screenKeys = ["panelTab", "colourView", "timerSeconds", "remoteTimerSeconds", "cameraLoupe", "remoteLoupe",
                             "cameraLoupeArea", "remoteLoupeArea", "cameraFullScreen", "remoteFullScreen", "showGrid",
                             "exposureWarnings", "nightMode",
                             // The remote's last camera (LinkAttempts.swift LastCamera), written on connecting.
                             "linkLastCamera"]

    /// Diagnostics: -diagPutBackKeys '<JSON {"present": {key: value}, "absent": [key]}>' sets the screen
    /// keys back exactly as found (absent ones removed), before any screen reads them. Only screenKeys.
    static func putBackKeysIfRequested() {
        // Read from the launch arguments, not UserDefaults: UserDefaults drops an argument value that
        // looks like a property list but isn't one (JSON starting with "{"), so this put-back never ran
        // (device suite 2026-12-11 21:39: camera panelTab left on Shoot; reproduced on the Mac).
        let args = ProcessInfo.processInfo.arguments
        guard CaptureDiagnostics.isEnabled, let i = args.firstIndex(of: "-diagPutBackKeys") else { return }
        guard i + 1 < args.count else {
            CaptureDiagnostics.mark("put back keys: FAIL – -diagPutBackKeys has no value")
            return
        }
        let text = args[i + 1]
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            CaptureDiagnostics.mark("put back keys: FAIL – could not read \(text.prefix(80))")
            return
        }
        let defaults = UserDefaults.standard
        var done: [String] = []
        for (key, value) in json["present"] as? [String: Any] ?? [:] where screenKeys.contains(key) {
            defaults.set(value, forKey: key)
            done.append("\(key)=\(value)")
        }
        for key in json["absent"] as? [String] ?? [] where screenKeys.contains(key) {
            defaults.removeObject(forKey: key)
            done.append("\(key) removed")
        }
        CaptureDiagnostics.mark("put back keys: \(done.sorted().joined(separator: ", "))")
        if let found = json["found"] as? [String] {
            foundKeys = Set(found)
            removeKeysNotFound(when: "at launch")
        }
    }

    /// Every key of the preferences as the device suite found them (-diagPutBackKeys "found"); nil without one.
    private(set) static var foundKeys: Set<String>?
    /// Keys the found-state diff leaves alone (run-all.sh), so the put-back does too.
    static func ignoredByFoundState(_ key: String) -> Bool {
        key.hasPrefix("diag") || key == "isRemoteMode" || key == "AppleLanguages"
    }

    /// Removes every saved key the found state did not have: keys a run created (Astro device run 2026-12-14:
    /// viewBoost and remoteTimerLoadApplied were left behind, as only known keys were put back). Run at launch
    /// and again after the camera's settings restore, whose setters write their keys (SettingsPersistenceTest).
    static func removeKeysNotFound(when: String) {
        guard let found = foundKeys, let domain = Bundle.main.bundleIdentifier else { return }
        let defaults = UserDefaults.standard
        let saved = defaults.persistentDomain(forName: domain) ?? [:]
        let extra = saved.keys.filter { !found.contains($0) && !ignoredByFoundState($0) }.sorted()
        for key in extra { defaults.removeObject(forKey: key) }
        CaptureDiagnostics.mark("put back keys: \(when), \(extra.isEmpty ? "no key the run created" : "removed keys not in the found state: \(extra.joined(separator: ", "))")")
    }

    /// "key=value;…" of what a screen shows (or the camera app's own state).
    static func keyValues(_ s: RemoteState, prefix p: String) -> String {
        let r = s.repeatSettings, pic = s.picture
        let items: [(String, String)] = [
            ("lens", String(format: "%.3f", s.lensPosition)), ("focusHeld", "\(s.isFocusLocked)"),
            ("manual", "\(s.isManualExposure)"), ("aeLock", "\(s.isExposureLocked)"),
            ("duration", String(format: "%.6f", s.exposureDuration)), ("iso", String(format: "%.0f", s.iso)),
            ("bias", String(format: "%.2f", s.exposureBias)), ("wb", s.whiteBalance.rawValue),
            ("temperature", String(format: "%.0f", s.temperature)), ("tint", String(format: "%.1f", s.tint)),
            ("zoom", String(format: "%.2f", s.zoom)), ("mode", s.captureMode.rawValue), ("raw", "\(s.rawEnabled)"),
            ("stabilize", "\(s.stabilizeVideo)"), ("trigger", s.motionTrigger.rawValue), ("armed", "\(s.isArmed)"),
            ("haze", pic.haze.rawValue), ("detail", "\(pic.detail)"), ("contrast", "\(pic.contrast)"),
            ("shadows", "\(pic.shadows)"), ("highlights", "\(pic.highlights)"),
            ("repeat", "\(r.enabled)"), ("every", "\(r.interval)"), ("batteryStop", "\(r.batteryStop)"),
            ("timelapse", "\(r.timelapse)"), ("night", "\(s.nightMode)"), ("screenOff", "\(s.screenDark)"),
            ("enhanced", "\(s.viewEnhanced)"), ("busy", "\(s.isBusy)"), ("recording", "\(s.isRecording)"),
            ("countdown", s.countdown.map { "\($0)" } ?? "none"), ("steadyWait", "\(s.isWaitingForSteady)"),
            ("config", s.setups?.selectedConfiguration ?? "none"),
            // The Settings button's quick choice in order, "|" between names (QuickSettingsUserTests).
            ("quick", s.setups?.quick.map { $0.joined(separator: "|") } ?? "none"),
            // Press and hold (HoldsThemesUserTests): the hold's AE/AF lock and the quick choice's pins.
            ("aeafLock", s.aeafLock ?? "none"),
            ("pinned", s.setups?.pinned.map { $0.joined(separator: "|") } ?? "none"),
            // Themes: the camera phone's theme for Night off (Night itself is "night").
            ("theme", s.theme?.id ?? "none"),
        ]
        return items.map { "\(p)\($0.0)=\($0.1)" }.joined(separator: ";")
    }

    static func keyValues(_ rb: ControlsReadback) -> String {
        var out = [
            "step=\(rb.step)", String(format: "dev.lens=%.3f", rb.lens), "dev.focus=\(rb.focus)",
            "dev.exposure=\(rb.exposure)", String(format: "dev.duration=%.6f", rb.duration),
            String(format: "dev.iso=%.0f", rb.iso), String(format: "dev.bias=%.2f", rb.bias),
            "dev.wb=\(rb.whiteBalance)", String(format: "dev.temperature=%.0f", rb.temperature),
            String(format: "dev.tint=%.1f", rb.tint), String(format: "dev.zoom=%.2f", rb.zoom),
            "dev.loupe=\(rb.streamLoupeOn)", String(format: "dev.loupeX=%.3f", rb.streamLoupeX),
            String(format: "dev.loupeY=%.3f", rb.streamLoupeY),
        ].joined(separator: ";")
        if let app = rb.appState { out += ";" + keyValues(app, prefix: "cam.") }
        return out
    }
}

/// The corner strip (see the file header). Shown only in UI-test launches. Placed in a screen, it hands its
/// facts to UITestBridgeModel; the strip itself lives in its own small window above everything else
/// (2026-12-17: in the screen it sat under the Repeat sheet and the screen-off cover, so every step after
/// them failed with "the UI-test bridge did not advance").
struct UITestBridge: View {
    /// "UC" on the camera phone, "UR" on the remote.
    let prefix: String
    let readback: ControlsReadback?
    let shown: RemoteState?
    /// Extra screen facts ("key=value;…"), e.g. the loupe on/off and area of this screen.
    var extra: String = ""
    let mark: (String, Bool) -> Void

    private var facts: String {
        var parts: [String] = []
        if let readback { parts.append(UITestSupport.keyValues(readback)) }
        if let shown { parts.append(UITestSupport.keyValues(shown, prefix: "shown.")) }
        if !extra.isEmpty { parts.append(extra) }
        return parts.joined(separator: ";")
    }

    var body: some View {
        if UITestSupport.enabled {
            Color.clear.frame(width: 0, height: 0)
                .onAppear { UITestBridgeModel.shared.update(prefix: prefix, facts: facts, mark: mark) }
                .onChange(of: facts) { _, f in UITestBridgeModel.shared.update(prefix: prefix, facts: f, mark: mark) }
        }
    }
}

/// What the strip shows and does; fed by the screen's UITestBridge.
@MainActor
final class UITestBridgeModel: ObservableObject {
    static let shared = UITestBridgeModel()
    @Published private(set) var prefix = "UC"
    @Published private(set) var facts = ""
    @Published var step = 0
    private(set) var mark: (String, Bool) -> Void = { _, _ in }
    private var window: UIWindow?

    var id: String { "\(prefix)\(step)" }

    func update(prefix: String, facts: String, mark: @escaping (String, Bool) -> Void) {
        self.prefix = prefix
        self.facts = facts
        self.mark = mark
        if window == nil { install() }
    }

    /// A window just big enough for the strip, at the top left, above sheets, alerts and covers.
    private func install() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            CaptureDiagnostics.mark("ui test bridge: no window scene to show the strip in", level: .error)
            return
        }
        let inset = scene.keyWindow?.safeAreaInsets ?? .zero
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.frame = CGRect(x: inset.left, y: inset.top, width: 112, height: 60)
        let host = UIHostingController(rootView: UITestBridgeStrip(model: self))
        host.view.backgroundColor = .clear
        w.rootViewController = host
        w.isHidden = false
        window = w
        CaptureDiagnostics.mark("ui test bridge: strip shown in its own window at \(Int(w.frame.minX)),\(Int(w.frame.minY))")
    }
}

private struct UITestBridgeStrip: View {
    @ObservedObject var model: UITestBridgeModel

    var body: some View {
        HStack(spacing: 0) {
            Button {
                model.step += 1
                CaptureDiagnostics.mark("ui test step \(model.id) begin")
                model.mark(model.id, false)
            } label: {
                Label("Mark test step", systemImage: "flag")
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("diag.mark")
            Button {
                CaptureDiagnostics.mark("ui test step \(model.id) check")
                model.mark(model.id, true)
            } label: {
                Label("Check test step", systemImage: "checkmark")
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("diag.check")
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel(stateText)  // l10n-exempt: test readback for the UI tests, never shown
                .accessibilityIdentifier("diag.state")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.themeText)
        .background(.themeChip, in: Capsule())
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var stateText: String {
        var parts = ["current=\(model.id)"]
        if !model.facts.isEmpty { parts.append(model.facts) }
        // HitCheck's size check: the controls held to 44 × 44 pt that are smaller ("none" when all reach it).
        let small = HitCheckReport.shared.undersized
        parts.append("hit.small=\(small.isEmpty ? "none" : small.joined(separator: ","))")
        return parts.joined(separator: ";")
    }
}

extension View {
    /// Marks the visible picture's frame for UI tests (no hit testing, no drawing).
    @ViewBuilder
    func uiTestPictureMarker(_ rect: CGRect) -> some View {
        if UITestSupport.enabled {
            overlay(alignment: .topLeading) {
                Color.clear
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .accessibilityElement()
                    .accessibilityLabel("Visible picture")
                    .accessibilityIdentifier("picture.visible")
                    .allowsHitTesting(false)
            }
        } else {
            self
        }
    }
}
