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
//               build7-devicefix): fieldPowerThreshold put back as found
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): cameraScreenDark can be put back (UI tests start with the screen on); on iPad the
//               strip sits at the bottom left, placed again after a rotation
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): the strip's readout carries local.capturesStarted/Ended and local.thermal
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix2): diag.set text field sets a slider through its own drag path ("<title>=<position>"),
//               logged as "ui test step <ID> slider … set to …"; the strip window is 140 pt wide for it
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): shown.aeafLock and shown.pinned for the press-and-hold tests
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the diagnostics test strip on the theme's chip
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//               named diag.set commands: "wbcheck" (white-balance self-check on the real camera) and "raise:<token>"
//               (a deliberate exception for the crash-logging test); holdHintsShown.v1 put back as found
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
//               driftArrow (the drift arrow's switch) put back as found
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): diag.set "strip:away" / "strip:home" move the strip to the other end of the screen and back,
//               for a tap on an app control it covers (the Send feedback screen's Cancel on the iPhone); the put-back log line
//               no longer prints linkLastCamera's value (a link identifier)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 regression fixes): mountingMode.on / mountingMode.by put back as found (or removed)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): the strip kept inside the safe area of every window (strip:away on the iPhone Air simulator
//               put its field in the home indicator's band); self-check TEST_STRIP_OUTSIDE
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               test strip contents): the strip's contents ignore the safe area inside its own window (they were drawn
//               46–62 pt below it); TEST_STRIP_OUTSIDE also compares the diag.set field's frame with the window's
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               strip and keyboard): the strip moves above the keyboard while it is up and dismisses it on Return (the
//               keyboard covered diag.check on the upright iPad remote, whose screen ignores the keyboard)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): the E23 keys (scopeMode, driftArrow.noScope, levelIndicator) may be put back
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): levelPitch (the front/back tilt switch) is put back after tests
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 regression fixes): the keys the scripts ask to put back (side buttons, suggestions, last photo
//               mode, video settings, Stabilize video); a refused key is logged as a FAIL instead of skipped silently
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 iPad run fixes): shown./cam.enhancedPaused, the camera phone's hot pause of the enhanced view
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 EV check): meterBias, the metering correction the camera gets on top of the person's EV
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate3): liveIso / liveDuration, the slow shutter's live view (J3), for the ISO comparison
// Last Updated: 2027-01-02 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a0add3608fcd21a60): scopeMode (Scope / No scope) in the readout, for the remote tests' check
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
                             "linkLastCamera",
                             // Field power saver's battery level (More… card): UI tests choose it like a user; the
                             // build 7 device run (2026-12-25) left the camera's 30 at 15 (found-state FAIL).
                             "fieldPowerThreshold",
                             // Camera phone's screen off: the user-simulation tests start with it on (UserSimulation
                             // launch), and overlays.sh puts it back after its sweeps; build 7 device run (2026-12-25):
                             // saved on by the overlays part, the first UI test's tab tap hit the dark cover.
                             "cameraScreenDark",
                             // The press-and-hold one-time hints already shown (PressAndHold.swift): UI tests show more of
                             // them; build 9 iPhone 13 run (2026-12-26 00:09): found "slider,tab", left with six (found-state FAIL).
                             "holdHintsShown.v1",
                             // The drift arrow's switch (⋯ → Screen and power): the drift arrow device test turns it off.
                             "driftArrow",
                             // Mounting mode (MountingDefaults): saved on survives launches, so a part that leaves it on
                             // blocks every later camera test (build 10 regression 2026-12-26: "camera screen never
                             // appeared"); run-all.sh's mounting_left_on removes them, and the final put-back too.
                             "mountingMode.on", "mountingMode.by",
                             // Scope / No scope (E23): the layout matrix starts in Scope (scopeMode removed) and walks No
                             // scope; No scope's own drift arrow and level line switches, and the front/back tilt's (2026-12-30).
                             "scopeMode", "driftArrow.noScope", "levelIndicator", "levelPitch",
                             // Keys the device scripts asked for and the app skipped without a word (build 13
                             // suggestions run 2026-12-31: suggestionsTurnedOff left behind, "put back keys: " empty):
                             // "Side buttons take a photo" (lib.sh putback_json), Smart suggestions' switch and its
                             // turned-off list (suggestions.sh), the Photo / Video switch's last photo mode, the video
                             // settings and the older Stabilize video switch (videosettings.sh, suggestions.sh).
                             // Tools/DeviceTests/check-putback-keys.py fails a script key missing here.
                             // (Written out, so the check can read them; MountingDefaults.sideButtonsKey,
                             // SmartSuggestions.enabledKey / offKey, VideoSettings.key, CameraModel's stabilizeKey.)
                             "sideButtonsShutter", "suggestionsEnabled", "suggestionsTurnedOff",
                             "lastPhotoMode", "videoSettings", "stabilizeVideo"]

    /// Diagnostics: -diagPutBackKeys '<JSON {"present": {key: value}, "absent": [key]}>' sets the screen
    /// Put-back keys whose values are link identifiers: never logged.
    static let identifierKeys: Set<String> = ["linkLastCamera"]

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
        // Every key asked for that is not allowed is said so (build 13 suggestions run 2026-12-31: skipped silently, the
        // line read "put back keys: " and suggestionsTurnedOff stayed behind).
        let asked = Array((json["present"] as? [String: Any] ?? [:]).keys) + (json["absent"] as? [String] ?? [])
        let refused = Set(asked.filter { !screenKeys.contains($0) }).sorted()
        if !refused.isEmpty {
            CaptureDiagnostics.mark("put back keys: FAIL – not allowed: \(refused.joined(separator: ", ")) (UITestSupport.screenKeys)", level: .error)
        }
        for (key, value) in json["present"] as? [String: Any] ?? [:] where screenKeys.contains(key) {
            defaults.set(value, forKey: key)
            // A link identifier is never written to the log (link.sh "no-ids"): linkLastCamera holds the camera's link
            // ID after its name, and this line printed it (build 9 iPad Air run 2026-12-26: link-mc-no-ids FAIL, 3
            // occurrences, all in this line on the camera phone).
            done.append(Self.identifierKeys.contains(key) ? "\(key) put back (a link identifier: value not logged)" : "\(key)=\(value)")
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
            // A slow manual shutter (J3): the camera runs the live view at its own shutter and ISO while the photo's are
            // shown, so the camera's ISO is compared with these (build 13 gate round 3: "shown ISO: expected 2999, got
            // 800" with Night scene's 1/4 s ISO 800 and the live view at 1/15 s ISO 2999). "none" when not split.
            ("liveIso", s.slowShutter.flatMap { abs($0.liveDuration - s.exposureDuration) > 1e-6 ? String(format: "%.0f", $0.liveISO) : nil } ?? "none"),
            ("liveDuration", s.slowShutter.flatMap { abs($0.liveDuration - s.exposureDuration) > 1e-6 ? String(format: "%.6f", $0.liveDuration) : nil } ?? "none"),
            ("bias", String(format: "%.2f", s.exposureBias)), ("wb", s.whiteBalance.rawValue),
            // The app's metering correction (eyepiece ring or metering mode) the camera gets on top of the person's EV:
            // the camera's own bias is bias + meterBias (CameraModel.setExposureBias; build 13 run 19:51, UC26: camera
            // 0.55 = shown -0.25 + correction 0.8).
            ("meterBias", String(format: "%.2f", s.meteringCorrection ?? 0)),
            ("temperature", String(format: "%.0f", s.temperature)), ("tint", String(format: "%.1f", s.tint)),
            ("zoom", String(format: "%.2f", s.zoom)), ("mode", s.captureMode.rawValue), ("raw", "\(s.rawEnabled)"),
            ("stabilize", "\(s.stabilizeVideo)"), ("trigger", s.motionTrigger.rawValue), ("armed", "\(s.isArmed)"),
            ("haze", pic.haze.rawValue), ("detail", "\(pic.detail)"), ("contrast", "\(pic.contrast)"),
            ("shadows", "\(pic.shadows)"), ("highlights", "\(pic.highlights)"),
            ("repeat", "\(r.enabled)"), ("every", "\(r.interval)"), ("batteryStop", "\(r.batteryStop)"),
            ("timelapse", "\(r.timelapse)"), ("night", "\(s.nightMode)"), ("screenOff", "\(s.screenDark)"),
            ("enhanced", "\(s.viewEnhanced)"),
            // The camera phone's own hot pause of the enhanced view (the Live view chip is disabled by design then):
            // on the remote "cam.enhancedPaused" is what the camera phone says, not the iPad's heat (iPad run
            // 2026-12-31: the chip was judged by the iPad's "nominal" while the iPhone 12 was serious).
            ("enhancedPaused", "\(s.viewEnhancementPaused)"),
            ("busy", "\(s.isBusy)"), ("recording", "\(s.isRecording)"),
            ("countdown", s.countdown.map { "\($0)" } ?? "none"), ("steadyWait", "\(s.isWaitingForSteady)"),
            ("config", s.setups?.selectedConfiguration ?? "none"),
            // Scope / No scope (E23): the remote user tests need Scope (∞, 2×/3×, a lockable lens) and check it first
            // (iPad Air run 2027-01-01: the camera was left in No scope by the camera's Setups step, "Load Portrait").
            ("scopeMode", s.shownScopeMode.rawValue),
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
        // This phone's own capture counts (meaningful on the camera phone): UC32 "shutter with Steady".
        parts.append("local.capturesStarted=\(CaptureDiagnostics.capturesStarted);local.capturesEnded=\(CaptureDiagnostics.capturesEnded)")
        // This phone's heat as the app sees it (simulated heat included): the Live view chip is disabled by design while
        // the camera phone is serious or critical (UC37).
        let heat = CaptureDiagnostics.fakeThermal ?? ProcessInfo.processInfo.thermalState
        let heatName = [.nominal: "nominal", .fair: "fair", .serious: "serious", .critical: "critical"][heat] ?? "unknown"
        parts.append("local.thermal=\(heatName)")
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
    /// "strip:away": the strip at the other end of the screen (iPhone: bottom left; iPad: top left) until "strip:home".
    /// On the iPhone the strip's top-left place covers a sheet's Cancel: the layout matrix's tap on the Send feedback
    /// screen's Cancel landed on the strip, the screen stayed open, and every later entry was SKIP (iPhone 12 run
    /// 2026-12-26, touch trace "tap 28,24 on _UIHostingView<UITestBridgeStrip>").
    private var movedAway = false
    /// The diag.set field's frame in the strip window's coordinates, as last laid out (UITestBridgeStrip).
    private var fieldInWindow = CGRect.null
    /// The last TEST_STRIP_OUTSIDE field message logged, so a layout pass repeating it does not log it again.
    private var lastFieldMessage: String?
    /// The keyboard's frame in the strip window's scene coordinates while it is up; nil when it is down.
    private var keyboardFrame: CGRect?

    var id: String { "\(prefix)\(step)" }

    /// Sliders on screen, by English title: their range and their own drag path (ValueSlider registers them). The UI
    /// tests set a slider's value through it (diag.set), not with a finger: iOS 26's sliders throw the thumb on past
    /// the finger, and neither corrected drags nor XCUITest's adjust settled on a value (camera-only runs 2026-12-25
    /// 15:44 and 16:42: Focus asked 0.4 ended 0.149 after 4 adjusts, EV +1 ended at 0.0).
    struct SliderPath {
        var range: ClosedRange<Double>
        var drag: (Double) -> Void
        var end: () -> Void
    }
    private(set) var sliders: [String: SliderPath] = [:]
    /// What the test typed into diag.set: "<slider title>=<position 0...1>".
    @Published var command = ""

    func registerSlider(_ name: String, range: ClosedRange<Double>, drag: @escaping (Double) -> Void, end: @escaping () -> Void) {
        sliders[name] = SliderPath(range: range, drag: drag, end: end)
    }

    func forgetSlider(_ name: String) { sliders[name] = nil }

    /// Named test commands typed into diag.set (UI-test launches only; this strip exists only then): "wbcheck" (the
    /// camera's white-balance self-check, CameraModel) and "raise:<token>" (built in, below).
    private(set) var commands: [String: () -> Void] = [:]

    func registerCommand(_ name: String, _ run: @escaping () -> Void) { commands[name] = run }

    /// A named command's verdict ("wbcheck" → "PASS"/"FAIL"), shown in diag.state as test.<name>=<verdict>.
    @Published var testResults: [String: String] = [:]

    /// "raise:<token>": raises an Objective-C exception on purpose, so the crash-logging test can check that the
    /// uncaught-exception record (DiagnosticsLog.installExceptionHandler) is written and named by the next launch's
    /// "previous session … ended UNEXPECTEDLY" line. The app ends; UITestSupport.enabled guards it (-diagCapture YES
    /// and -diagUITest YES), so no normal launch can reach it.
    private func raiseForCrashLogTest(_ token: String) {
        guard UITestSupport.enabled else { return }
        CaptureDiagnostics.mark("ui test step \(id) raising a test exception (\(token)): the app ends now on purpose", level: .warning)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSException(name: NSExceptionName("JustScopeUITestException"),
                        reason: "crash-log test \(token) (UI test only)", userInfo: nil).raise()
        }
    }

    /// Runs diag.set's command through the slider's own drag path (drag to the value, then end), logs what was set,
    /// and gives the keyboard and key status back to the app's own window. Named commands (above) run instead.
    func applyCommand() {
        let text = command.trimmingCharacters(in: .whitespacesAndNewlines)
        command = ""
        let parts = text.split(separator: "=", maxSplits: 1).map(String.init)
        if let run = commands[text] {
            CaptureDiagnostics.mark("ui test step \(id) command \(text)")
            run()
        } else if text == "strip:away" || text == "strip:home" {
            movedAway = text == "strip:away"
            CaptureDiagnostics.mark("ui test step \(id) command \(text): the strip moves \(movedAway ? "away from its usual place" : "back to its usual place")")
            place()
        } else if text.hasPrefix("raise:") {
            raiseForCrashLogTest(String(text.dropFirst("raise:".count)))
        } else if parts.count == 2, let position = Double(parts[1]), let s = sliders[parts[0]] {
            let p = min(max(position, 0), 1)
            let v = s.range.lowerBound + p * (s.range.upperBound - s.range.lowerBound)
            s.drag(v)
            s.end()
            CaptureDiagnostics.mark(String(format: "ui test step %@ slider %@ set to %.4f of its travel (value %.4g)", id, parts[0], p, v))
        } else {
            CaptureDiagnostics.mark("ui test step \(id) slider set FAIL – \"\(text)\" (on screen: \(sliders.keys.sorted().joined(separator: ", ")))",
                                    level: .error)
        }
        if let w = window, let scene = w.windowScene {
            // The keyboard goes once the value is in (Return submits: no Check press needed). The field's focus alone did
            // not always take it down, and the screens ignore the keyboard, so it covered the strip's Check button on the
            // upright iPad remote (2026-12-27, "diag.check covered for 10 s at (52, 1296)").
            w.endEditing(true)
            scene.windows.filter { $0 !== w }.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }?.makeKey()
            CaptureDiagnostics.mark("ui test step \(id) diag.set submitted (Return): keyboard dismissed\(keyboardFrame == nil ? "" : ", strip above it until it goes")")
        }
    }

    func update(prefix: String, facts: String, mark: @escaping (String, Bool) -> Void) {
        self.prefix = prefix
        self.facts = facts
        self.mark = mark
        if window == nil { install() }
    }

    /// A window just big enough for the strip, above sheets, alerts and covers: at the top left on iPhone, at the bottom
    /// left on iPad (see place()).
    private func install() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            CaptureDiagnostics.mark("ui test bridge: no window scene to show the strip in", level: .error)
            return
        }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        let host = UIHostingController(rootView: UITestBridgeStrip(model: self))
        // The window is already placed inside the safe area (place()); the hosting view must not add the screen's insets
        // (or the keyboard's) again inside it. iPhone Air simulator 2026-12-27: window at y 818–878, its diag.set field
        // drawn at y 879.7–892; at the top, controls at 114–158 in a window at 68–128.
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        w.rootViewController = host
        window = w
        place()
        w.isHidden = false
        // A bottom-left strip must follow the screen's new height after a rotation.
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                MainActor.assumeIsolated { UITestBridgeModel.shared.place() }
            }
        }
        // The screens ignore the keyboard (RemoteScreen since 7cb4046), so the strip itself moves above it while it is up
        // and back when it goes (place()).
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { note in
            let screenFrame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
            MainActor.assumeIsolated { UITestBridgeModel.shared.keyboardMoved(to: screenFrame) }
        }
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { UITestBridgeModel.shared.keyboardMoved(to: nil) }
        }
    }

    /// The keyboard's new frame (screen coordinates; nil or off screen: down), converted to the strip window's scene
    /// coordinates; the strip is placed again when it changes.
    fileprivate func keyboardMoved(to screenFrame: CGRect?) {
        guard let w = window, let scene = w.windowScene else { return }
        var frame: CGRect?
        if let screenFrame, screenFrame.height > 0 {
            let inScene = scene.screen.coordinateSpace.convert(screenFrame, to: scene.coordinateSpace)
            frame = inScene.intersects(scene.coordinateSpace.bounds) ? inScene : nil
        }
        guard frame != keyboardFrame else { return }
        keyboardFrame = frame
        CaptureDiagnostics.mark("ui test bridge: keyboard \(frame.map { "up, top at y \(Int($0.minY)), \(Int($0.height)) pt tall" } ?? "down"): strip placed again")
        place()
    }

    /// iPhone: the top left, inside the safe area. iPad: the bottom left, just above the home indicator. Build 7 device
    /// run 2026-12-25: at the iPad's top-left corner (0,32) the strip was never hittable (the iPadOS window controls and
    /// an AssistiveTouch button sat over it), so no tap reached it and every remote test ran 0 steps.
    ///
    /// The safe area is the largest inset any of the scene's other windows reports, side by side: the largest window
    /// alone could be a full-screen system window (the text effects or keyboard window) reporting no insets, which put
    /// the strip moved to the bottom ("strip:away") into the home indicator's band on the iPhone Air simulator (its
    /// field at y 879.7–892 of 912 pt), where XCUITest could not reach it to send "strip:home" (2026-12-27). The strip
    /// is then kept inside the screen's safe rectangle, and a strip that still does not fit is logged as an error
    /// [TEST_STRIP_OUTSIDE].
    fileprivate func place() {
        guard let w = window, let scene = w.windowScene else { return }
        // The app's own window (the largest other one) gives the screen size; not this one.
        let others = scene.windows.filter { $0 !== w }
        let main = others.filter { $0.windowLevel == .normal }.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
            ?? others.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
        let bounds = main?.frame ?? scene.coordinateSpace.bounds
        let inset = others.reduce(main?.safeAreaInsets ?? .zero) { a, o in
            UIEdgeInsets(top: max(a.top, o.safeAreaInsets.top), left: max(a.left, o.safeAreaInsets.left),
                         bottom: max(a.bottom, o.safeAreaInsets.bottom), right: max(a.right, o.safeAreaInsets.right))
        }
        let safe = bounds.inset(by: inset)
        let size = CGSize(width: 140, height: 60)
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        let bottom = pad != movedAway
        let origin = bottom ? CGPoint(x: safe.minX, y: safe.maxY - size.height) : CGPoint(x: safe.minX, y: safe.minY)
        let usual = CGRect(origin: origin, size: size)
        // With the keyboard up the strip sits just above it (the screens ignore the keyboard, so it would cover the
        // strip's Check button: upright iPad remote 2026-12-27, "diag.check covered for 10 s at (52, 1296)").
        let frame = TestStripLayout.avoidingKeyboard(usual, keyboard: keyboardFrame, safeTop: safe.minY)
        guard frame != w.frame else { checkField(); return }
        w.frame = frame
        let where_ = frame == usual ? (bottom ? "bottom left" : "top left")
            : "moved above the keyboard (top \(Int(keyboardFrame?.minY ?? 0))) from \(bottom ? "the bottom left" : "the top left")"
        CaptureDiagnostics.mark("ui test bridge: strip shown in its own window at \(Int(frame.minX)),\(Int(frame.minY))"
                                + " (\(where_) of \(Int(bounds.width))x\(Int(bounds.height)),"
                                + " safe area insets \(Int(inset.top)),\(Int(inset.left)),\(Int(inset.bottom)),\(Int(inset.right)))")
        // Self-check: the whole strip (its buttons and the diag.set field) inside the screen's safe rectangle.
        if !safe.insetBy(dx: -0.5, dy: -0.5).contains(frame) {
            CaptureDiagnostics.mark("ui test bridge SELF-CHECK FAIL [TEST_STRIP_OUTSIDE]: strip \(Int(frame.minX)),\(Int(frame.minY))"
                                    + " \(Int(frame.width))x\(Int(frame.height)) not inside the safe area \(Int(safe.minX)),\(Int(safe.minY))"
                                    + " \(Int(safe.width))x\(Int(safe.height)): the UI tests may not reach its field", level: .error)
        }
        checkField()
    }

    /// The strip reports where its diag.set field was laid out (in its window's coordinates).
    fileprivate func fieldLaidOut(_ rect: CGRect) {
        fieldInWindow = rect
        checkField()
    }

    /// Self-check: the diag.set field (in screen coordinates) inside the strip's own window. A window placed correctly
    /// with its contents drawn below it (the hosting view adding the safe area again, 2026-12-27) is logged as an error
    /// [TEST_STRIP_OUTSIDE]; the same message is logged once until the layout changes.
    private func checkField() {
        guard let w = window, !fieldInWindow.isNull else { return }
        let field = TestStripLayout.screenRect(fieldInWindow, windowFrame: w.frame)
        let message = TestStripLayout.outsideMessage(field: field, windowFrame: w.frame)
        guard message != lastFieldMessage else { return }
        lastFieldMessage = message
        if let message {
            CaptureDiagnostics.mark("ui test bridge SELF-CHECK FAIL [TEST_STRIP_OUTSIDE]: \(message)"
                                    + " (hosting view safe area insets \(Int(w.rootViewController?.view.safeAreaInsets.top ?? -1)),"
                                    + "\(Int(w.rootViewController?.view.safeAreaInsets.bottom ?? -1)))", level: .error)
        }
    }
}

private struct UITestBridgeStrip: View {
    @ObservedObject var model: UITestBridgeModel
    @FocusState private var typing: Bool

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
            // Slider values for the UI tests: "<title>=<position>" typed here and returned (see applyCommand).
            TextField(String("set"), text: $model.command)  // l10n-exempt: test input for the UI tests
                .accessibilityIdentifier("diag.set")
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .keyboardType(.asciiCapable)
                .focused($typing)
                // Where the field is drawn, for the TEST_STRIP_OUTSIDE self-check (.global is the window's coordinates).
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.fieldLaidOut($0) }
                .onSubmit {
                    typing = false
                    model.applyCommand()
                }
                .font(.system(size: 9))
                .frame(width: 28, height: 44)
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
        // How the previous launch ended, as the always-on log reported it (crash-logging test, CrashLoggingTests).
        let previousEnd = DiagnosticsLog.shared.previousSessionEnd.replacingOccurrences(of: ";", with: ",")
        parts.append("log.previousEnd=\(previousEnd)")
        for (name, verdict) in model.testResults.sorted(by: { $0.key < $1.key }) { parts.append("test.\(name)=\(verdict)") }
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
