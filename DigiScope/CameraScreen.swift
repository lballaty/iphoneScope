//
// File: DigiScope/CameraScreen.swift
// Description: Camera-phone screen: preview with focus loupe and grid, status badges, shared control panel,
//              and an Original/Enhanced chip that shows the live view with or without picture adjustments.
//              Volume buttons (and Bluetooth remote shutters that send volume-up) fire the shutter.
//              Also obeys commands from a second iPhone in Remote mode and mirrors its state back.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): loupe, grid and box within the photo; taps outside the photo ignored; layout log (worker-logging: Send diagnostics in the ⋯ menu)
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): focus aid badge in the loupe; loupe on/area given to the focus aid
// Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-assist): Siri/Shortcuts bridge; earlier by worker-fieldlink:
//               "Save photos on" menu item, sheet and banner
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 integration): Bright view chip in the release's strip
//               and full-screen row; Assist (feat/assist 8fa7610) merged onto the Astro release
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): no transfer banner above the
//               photo; its status in the strip, the reminder over the panel
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02): photo icon next
//               to the shutter opens the review module when "Save photos on" saves here (ReviewRouting.swift)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): loupe frame
//               and "Loupe 4×" label
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard): the More…
//               card's room (stacked under the picture) for the panel; "more on|off" in the layout log
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix): loupe
//               label left out when the photo is too narrow for it (LoupeMiniMap.labelFits)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): holds on the picture (AE/AF lock), last photo, Settings, ⋯; ⋯ → Appearance; the
//               theme's background and light/dark appearance
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): every colour from the theme's roles: chips over the picture, badges, tap box,
//               countdown, grid, link icon (Design/Themes.md)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
//               the drift arrow on the photo (DriftArrowView.swift); its switch in ⋯ → Screen and power
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): ⋯ → About and diagnostics → Send feedback (FeedbackSend.swift)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
//               mounting mode shows MountingScreen instead of this screen (sheets closed); every side-button capture event
//               logged with its phase and outcome (CameraModel.sideButtonEvent); "Side buttons take a photo" (Shoot → More…)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, presethold):
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery): keep-alive: battery re-read and state re-sent every 30 s while a remote is connected (E5)
//               the shutter's hold opens the preset list (panel and full screen), All settings… opens the Settings sheet
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): Settings and Appearance sheets presented with .equatable() (not redrawn per state change)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairing):
//               the pairing Allow card above everything (mounting screen included); ⋯ → About and diagnostics → Paired phones…
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): the preview stops drawing while the screen is dark
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): the panel gets the picture's size; its More… card is an overlay, the picture keeps its size
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): the Scope / No scope switch in the top bar (E23); No scope's drift arrow switch and level
//               line; the preset list after mounting (Q9)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): Scope focus indicator: the focus badge reads "∞" at infinity, the strip's chip
//               "Focus manual 0.83" / "Focus auto" puts it back with a tap
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fullscreengestures): full screen: drag up/down for exposure, sideways for shutter speed (FullScreenGestures.swift)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): ⋯ "Calibrate scope level" (Scope only) with its hold-still countdown overlay; the
//               tilt reading marked as the scope's when calibrated
//               feat/aspectratio): the photos' aspect-ratio mask over the live picture (AspectMaskView.swift)
//               feat/loglonger): "Problem logs kept (N) – send or delete" next to Send diagnostics while any are kept
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J6): volume up is the capture event's secondary action: a short press the shutter, a 0.5 s hold the
//               AE/AF lock (VolumeHoldCapture.swift); its setting below "Side buttons take a photo"
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): ⋯ → Screen and power → Zebra level (where the exposure warnings start marking)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a7ae900e54c0ea5b5): "Shutter sound" switch (ShutterSound.key), logged at launch and on change
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): the result building up over the live view, with its label and Stop and keep
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): the smart-suggestion chip on the photo and ⋯ → Screen and power → Suggestions
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): Photo/Video switch placed by PhotoVideoSwitchLayout (drift arrow lifted only when it is inside the photo); ⋯ → Screen and power → Picture aids; the focus aid no wider than the room beside the loupe box
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              build13 settings sheet fixes): the Settings sheet presented through QuietSheet, as on the remote (it was
//              rebuilt with every readout and the ⋯ action rows never showed)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate 2 fixes): the tip "!" is told when the level line is drawn, and keeps clear of it
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): the out-of-focus warning over the photo (FocusWarningView.swift);
//               (photo-save deadlock): ModeFlipProbe (test launches: mode switches during saves, savelock.sh)
//

import AVKit
import SwiftUI

struct CameraScreen: View {
    @StateObject private var camera = CameraModel()
    @ObservedObject var link: RemoteLink
    var switchToRemote: () -> Void
    @AppStorage("timerSeconds") private var timerSeconds = 2
    @AppStorage("showGrid") private var showGrid = true
    @AppStorage("exposureWarnings") private var exposureWarnings = false
    /// Where the exposure warnings start marking (ZebraLevel; this phone's own, 98 % = blown, as before).
    @AppStorage(ZebraLevel.key) private var zebraLevel = ZebraLevel.standard
    @State private var histogramHeight: CGFloat = 0
    /// The drift arrow on this phone's screen (DriftArrowView.swift; on by default).
    @AppStorage(DriftArrowSetting.key) private var driftArrow = true
    /// No scope's own drift arrow switch, off by default (E23 Q3: no sky drift to follow handheld; on for tripod nights).
    @AppStorage(ScopeAids.driftArrowKey(.noScope)) private var driftArrowNoScope = false
    /// No scope's level line (E23 Q4), on by default; this phone's own.
    @AppStorage(ScopeAids.levelIndicatorKey) private var levelLine = true
    /// The front/back tilt under the level line (ScopePitch, operator 2026-12-30), on by default; this phone's own.
    @AppStorage(ScopePitch.key) private var levelPitchOn = true
    /// The quick scope level calibration's countdown is showing (⋯ "Calibrate scope level", Scope only).
    @State private var calibratingScopeLevel = false
    /// The drift arrow's switch for the mode in use.
    private var driftArrowOn: Binding<Bool> { camera.scopeMode == .scope ? $driftArrow : $driftArrowNoScope }
    @AppStorage(Tips.enabledKey) private var tipsOn = true
    /// Smart suggestions (E29), this phone's switch: the rules run here, on the camera phone.
    @AppStorage(SmartSuggestions.enabledKey) private var suggestionsOn = true
    private var suggestionsBinding: Binding<Bool> {
        Binding(get: { suggestionsOn }, set: { on in
            suggestionsOn = on
            CameraModel.suggestionsSwitched(on, phone: "camera phone")
        })
    }
    /// Saved between launches (operator request 2026-12-10), as is full screen.
    @AppStorage("cameraLoupe") private var savedLoupe = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var scopeFocusSound = false
    @State private var scopeFocusHaptic = false
    private var localScopeFocus: ScopeFocusState? {
        camera.scopeFocus?.owner == .camera ? camera.scopeFocus : nil
    }
    private var loupe: Bool {
        get { localScopeFocus != nil || savedLoupe }
        nonmutating set { if localScopeFocus == nil { savedLoupe = newValue } }
    }
    private var loupeBinding: Binding<Bool> { Binding(get: { loupe }, set: { loupe = $0 }) }
    /// Where this phone's loupe looks (movable, 2026-12-11); saved when a move ends.
    @State private var loupeArea = LoupeArea(text: UserDefaults.standard.string(forKey: CameraScreen.loupeAreaKey) ?? "")
    static let loupeAreaKey = "cameraLoupeArea"
    /// Size of the live picture's area on screen, for the loupe's maths.
    @State private var previewSize = CGSize.zero
    /// For the layout log: the preview's place on screen, the screen and the control panel's height.
    @State private var previewOrigin = CGPoint.zero
    @State private var screenSize = CGSize.zero
    @State private var panelHeight: CGFloat = 0
    /// The panel's More… card is open (an overlay: the picture keeps its size, MoreCardSizing.swift, operator 2026-12-29).
    @State private var moreCardOpen = false
    /// The layout as it was before the changes not yet logged, and which change is the latest.
    @State private var layoutLogFrom: [String]?
    @State private var layoutLogToken = 0
    @AppStorage("panelTab") private var panelTab = "Focus"
    @State private var tapPoint: CGPoint?
    /// "Save photos on" (PhotoDestinationView.swift).
    @State private var showPhotoDestination = PhotoTransferService.diagOpenSheet
    /// About: version, build and build date (AppVersion.swift).
    @State private var showAbout = false
    /// ⋯ → About and diagnostics → Paired phones… (PairingViews.swift).
    @State private var showPairedPhones = false
    @ObservedObject private var transfer = PhotoTransferService.shared
    @AppStorage("cameraFullScreen") private var fullScreen = false
    /// Focus peaking on this phone's screen (per phone, like the grid; not in configurations).
    @AppStorage(FocusPeaking.defaultsKey) private var peaking = false
    /// Pre-flight question for a volume-button press that would start a video, stack or Repeat run.
    @State private var volumePreflight: (shownQuestion: LocalizedStringResource, command: RemoteCommand)?
    /// "Side buttons take a photo" (Shoot → More…; on by default, as before 2026-12-26). Off, the volume buttons and Camera
    /// Control are left to iOS: for a mount whose clamp presses them (the iPhone 13's unwanted photos, 2026-12-26).
    @AppStorage(MountingDefaults.sideButtonsKey) private var sideButtons = true
    /// "Hold volume up to lock focus and exposure" (J6; on by default). Off, volume up is the shutter as before.
    @AppStorage(VolumeHold.enabledKey) private var volumeHold = true
    @State private var volumeHoldTracker = VolumeHoldTracker()
    /// "Shutter sound" (Shoot → More…; on by default): off, photos are taken silently where iOS allows it (ShutterSound,
    /// release plan R4). Read by the camera for each photo; the switch shows only where iOS allows it.
    @AppStorage(ShutterSound.key) private var shutterSound = true
    @State private var showSetups = SetupsDiagnostics.openOnLaunch
    /// Build 6: the review module, from the photo icon next to the shutter.
    @State private var showReviewModule = false
    /// Press and hold on the last-photo slot: the newest justScope photo's menu (LastPhotoHold.swift).
    @StateObject private var lastPhotoHold = LastPhotoHoldModel()
    /// ⋯ → Appearance (AppearanceView.swift) and the theme in use (ThemeStore.swift).
    @State private var showAppearance = false
    @Environment(\.justScopeTheme) private var theme
    @ObservedObject private var themes = ThemeStore.shared

    /// Review is allowed on the camera phone when "Save photos on" saves here (Camera phone or Both).
    private var reviewAllowedHere: Bool {
        let s = transfer.status.settings
        return ReviewRouting.reviewAllowed(on: .cameraPhone, savesOnCamera: s.savesOnCamera, savesOnRemote: s.sendsToRemote(.photo))
    }

    var body: some View {
        content
            // No scope: icons and short labels turn with the phone's hold (HoldIconTurn.swift, Design/Phone-Hold.md).
            .environment(\.holdIconTurn, camera.iconTurn)
            .diagnosticsProgress()
            // Test launches: mode switches during saves (savelock.sh), and the test counter key tidied (PhotoNaming).
            .modifier(ModeFlipProbe(camera: camera))
            .modifier(ScopeFocusFeedback(reading: scenePhase == .active ? localScopeFocus?.reading : nil,
                                         sound: scopeFocusSound, haptic: scopeFocusHaptic))
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                JustTakenCheck.seedIfRequested()
                lastPhotoHold.show = { [weak model = camera] in model?.show($0) }
                camera.focusAid.setLocalLoupe(on: loupe, area: loupeArea)
                let model = camera
                link.onCommand = { [weak model] command, source in model?.handle(command, from: source ?? "remote") }
                let remoteLink = link
                camera.frameSink = { [weak remoteLink] jpeg in remoteLink?.sendFrame(jpeg) }
                camera.reviewSink = { [weak remoteLink] payload in remoteLink?.sendReview(payload) }
                // The remote's "Send diagnostics" asks for this phone's log too.
                link.diagnosticsProvider = { [weak model, weak remoteLink] in
                    guard let model else { return nil }
                    return await DiagnosticsSender.shared.packageForLink(
                        summary: model.diagnosticsSummary(connectedRemote: remoteLink?.connectedPeer))
                }
                camera.setExposureAnalysis(exposureWarnings)
                camera.setScopeFocusCameraArea(loupeArea)
                camera.setLocalEnhanced(showAdjusted, reason: "camera screen shown")
                if !camera.screenDark {
                    ScreenOffOverlay.restoreBrightness(reason: "app opened with the screen on")
                }
                ScreenOffOverlay.setPowerSaverDim(camera.fieldPowerSaver, reason: "camera screen shown")
                SharedPreview.setRendering(!camera.screenDark, session: camera.session, reason: "camera screen shown")
                LoupeSelfTest.runIfRequested()
                // -diagCameraControlsTest: the all-controls (or fast-shutter) sweep from this phone's
                // own controls. Was never called before 2026-12-11 21:40: the camera-side sweep did not run.
                startControlsTestIfRequested()
                // -diagAFHangTest: why single-shot autofocus sometimes never finishes (AFHangTest.swift).
                if CameraModel.afHangTestRequested {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak model] in
                        Task { @MainActor in await model?.runAFHangTest() }
                    }
                }
                if LoupeScriptTest.mode == "camera" {
                    // After the camera has started and the preview has its size.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { startLoupeScriptIfRequested() }
                }
                if loupe { LoupeLog.toggled(true, area: loupeArea, phone: "camera phone, restored") }
                if peaking { CaptureDiagnostics.mark("peaking on (camera phone, restored at launch)") }
                CaptureDiagnostics.mark("side buttons take a photo: \(sideButtons ? "on" : "off") (camera phone, at launch)")
                CaptureDiagnostics.mark("shutter sound: \(shutterSound ? "on" : "off") (camera phone, at launch; the switch shows once iOS says it may be off)")
                updatePeaking()
                CaptureDiagnostics.mark("camera screen: Enhanced chip \(camera.viewEnhanced ? "Enhanced" : "Original"), adjustments \(camera.picture.isNeutral ? "none" : "set"), hot pause \(camera.viewEnhancementPaused)")
                link.start(role: .camera)
                camera.start()
                // Siri/Shortcuts act on this camera while this screen shows (AssistantBridge.swift).
                AssistantBridge.shared.attachCamera(camera, link: link)
                AssistantSweep.startIfRequested(phone: "camera phone", prefix: "AC", delay: 6)
                Task { @MainActor in await model.runExposureProbeIfAsked() }
                // Diagnostics: -diagAutoExposure YES sets auto exposure at EV 0 (short shutter times) for
                // capture experiments. These are saved like a user's change, so use it only inside a
                // settings backup/restore. (The capture mode comes from -diagCaptureMode, which the
                // camera applies at start without saving it: main 22b383d.)
                if CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagAutoExposure") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak model] in
                        model?.handle(.autoExposure)
                        model?.handle(.setExposureBias(0))
                    }
                }
                DiagnosticsSender.autoSendIfRequested { sendDiagnostics() }
                DiagnosticsSender.autoViewIfRequested { viewDiagnostics() }
                FeedbackSender.autoStartIfRequested { FeedbackSender.shared.start(from: "camera phone") }
                model.runDarkSelfTestIfRequested()
                CaptureDiagnostics.scheduleAutoShoot(setZoom: { [weak model] z in model?.setZoom(CGFloat(z)) },
                                                     shoot: { [weak model] in
                                                         guard let model else { return }
                                                         // Same path as a shutter press (Repeat, video, photo).
                                                         model.handle(model.snapshot.shutterCommand(delay: CaptureDiagnostics.autoShootDelay))
                                                     })
            }
            .onDisappear {
                // The link is restarted (not stopped) by the next screen's start(role:),
                // since onDisappear can fire after the next screen's onAppear.
                link.onCommand = nil
                AssistantBridge.shared.detachCamera(camera)
                link.diagnosticsProvider = nil
                camera.frameSink = nil
                camera.reviewSink = nil
                camera.setStreaming(false)
                camera.setExposureAnalysis(false)
                camera.setLocalEnhanced(false, reason: "camera screen closed")
                camera.peakingRequest.withLock { $0 = nil }
                camera.stop()
            }
            .onChange(of: exposureWarnings) { _, on in
                camera.setExposureAnalysis(on)
            }
            .onChange(of: zebraLevel) { _, level in camera.setZebraLevel(level, source: "⋯ menu (camera phone)") }
            .onChange(of: driftArrow) { _, on in DriftArrowSetting.log(on, phone: "camera phone") }
            .onChange(of: driftArrowNoScope) { _, on in DriftArrowSetting.log(on, phone: "camera phone, No scope") }
            .onChange(of: levelLine) { _, on in
                // The camera works the line out only while it is on (review 2026-12-29: no work for a hidden line).
                camera.levelLineOn = on
                CaptureDiagnostics.mark("level line switched \(on ? "on" : "off") (camera phone)")
            }
            .onChange(of: levelPitchOn) { _, on in LevelIndicatorSetting.logPitch(on, phone: "camera phone") }
            .onChange(of: loupeArea) { _, area in
                camera.focusAid.setLocalLoupe(on: loupe, area: area)
                HitCheck.schedule(reason: "loupe moved")
            }
            .onChange(of: loupe) { _, on in
                camera.focusAid.setLocalLoupe(on: on, area: loupeArea)
                HitCheck.schedule(reason: on ? "loupe on" : "loupe off")
                tapPoint = nil
                LoupeLog.toggled(on, area: loupeArea, phone: "camera phone")
                updatePeaking()
            }
            .onChange(of: peaking) { _, on in
                CaptureDiagnostics.mark("peaking \(on ? "on" : "off") (camera phone\(loupe ? ", loupe" : ""))")
                updatePeaking()
            }
            .onChange(of: loupeArea) { _, area in
                updatePeaking()
                camera.setScopeFocusCameraArea(area)
            }
            .onChange(of: camera.nightMode) { _, _ in updatePeaking() }
            .onChange(of: camera.screenDark) { _, _ in updatePeaking() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { camera.stopScopeFocus(source: "camera backgrounded") }
            }
            .onChange(of: scopeFocusSound) { _, on in
                CaptureDiagnostics.mark("focus helper: sound \(on ? "on" : "off") (camera phone)")
            }
            .onChange(of: scopeFocusHaptic) { _, on in
                CaptureDiagnostics.mark("focus helper: haptic \(on ? "on" : "off") (camera phone)")
            }
            .onChange(of: showAdjusted) { _, on in
                camera.setLocalEnhanced(on, reason: "Enhanced chip, adjustments or phone temperature changed")
            }
            .onChange(of: camera.snapshot) { _, state in
                link.publish(state)
            }
            .onChange(of: camera.setups.configurations.map(\.name)) { _, _ in
                // Siri learns the configuration names for "Load <name> in justScope".
                JustScopeShortcuts.updateAppShortcutParameters()
            }
            .onChange(of: link.connectedPeer) { _, peer in
                camera.setStreaming(peer != nil)
                link.publish(camera.snapshot, force: true)
            }
            // Keep-alive while a remote is connected: the battery re-read and the state sent at least every
            // RemoteBattery.keepAliveSeconds, so the remote can tell a live reading from a stale one (E5).
            .task(id: link.connectedPeer) {
                guard link.connectedPeer != nil else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(RemoteBattery.keepAliveSeconds))
                    guard !Task.isCancelled, link.connectedPeer != nil else { return }
                    camera.updateBattery()
                    link.publish(camera.snapshot, force: true)
                }
            }
            // Every event is logged with its phase and outcome, and its shutter command names the side button as source
            // (the iPhone 13's unwanted photos read only "asked by camera phone", 2026-12-26).
            // Volume down and Camera Control are the primary action, volume up (and a clicker) the secondary one: a
            // short press of volume up stays the shutter, a 0.5 s hold toggles the AE/AF lock (J6, VolumeHoldCapture).
            .onCameraCaptureEvent(isEnabled: sideButtons, primaryAction: { event in
                sideButtonCaptureEvent(event)
            }, secondaryAction: { event in
                volumeUpCaptureEvent(event)
            })
            .onChange(of: sideButtons) { _, on in
                CaptureDiagnostics.mark("side buttons take a photo: \(on ? "on" : "off (volume buttons and Camera Control left to iOS)") (camera phone)")
            }
            .onChange(of: shutterSound) { _, on in
                CaptureDiagnostics.mark("shutter sound: \(on ? "on" : "off") (camera phone; iOS allows it off: \(camera.shutterSoundSwitchable))")
            }
            .onChange(of: camera.shutterSoundSwitchable) { _, allowed in
                CaptureDiagnostics.mark("shutter sound: switch \(allowed ? "shown" : "hidden (iOS requires the sound here)"), sound \(shutterSound ? "on" : "off")")
            }
            .onChange(of: camera.mounting.isOn) { _, on in
                guard on else { return }
                // Nothing of this screen stays over the mounting screen to take touches.
                let open = [showSetups ? "Settings" : nil, showPhotoDestination ? "Save photos on" : nil, showAbout ? "About" : nil,
                            showPairedPhones ? "Paired phones" : nil,
                            showAppearance ? "Appearance" : nil, showReviewModule ? "Review" : nil,
                            volumePreflight != nil ? "preflight question" : nil].compactMap { $0 }
                showSetups = false; showPhotoDestination = false; showAbout = false; showPairedPhones = false
                showAppearance = false; showReviewModule = false; volumePreflight = nil
                if !open.isEmpty { CaptureDiagnostics.mark("mounting: closed \(open.joined(separator: ", ")) (camera phone)") }
            }
            .alert(Text(volumePreflight?.shownQuestion ?? ""),
                   isPresented: Binding(get: { volumePreflight != nil }, set: { if !$0 { volumePreflight = nil } })) {
                Button("Start anyway") {
                    if let command = volumePreflight?.command { camera.handle(command, from: CaptureSource.sideButtonCommandSource) }
                    CaptureDiagnostics.mark("preflight: started anyway (volume button)")
                    volumePreflight = nil
                }
                Button("Cancel", role: .cancel) { volumePreflight = nil }
            } message: {
                Text("The phone may stop recording or fail to save.")
            }
            // QuietSheet, as on the remote: this screen is drawn again with its readouts (about 5 a second since 6db84be),
            // and a plain .sheet handed the open sheet a new view each time. Build 13 iPhone 12 runs 18:46 and 19:00:
            // "Settings sheet SELF-CHECK FAIL [SETTINGS_SHEET_REDRAWS]: drawn again 6 times a second with nothing
            // changed", the app never idled for the test. Updated only when what it shows changes; its own
            // SETTINGS_SHEET_UPDATES self-check counts the rest.
            .background(QuietSheet(isPresented: $showSetups,
                                   key: SheetKey(camera.snapshot.setups, SheetKey(camera.nightMode, timerSeconds)),
                                   name: "Settings sheet presentation", code: "SETTINGS_SHEET_UPDATES") {
                // .equatable(): not drawn again with every camera state change (SetupsSheet's comment).
                SetupsSheet(state: camera.snapshot.setups, nightMode: camera.nightMode, timer: timerSeconds) {
                    camera.handle(.setups($0))
                }
                .equatable()
            }.quiet())
            .sheet(isPresented: $showPhotoDestination) {
                PhotoDestinationSheet(from: "camera phone")
            }
            .modifier(LastPhotoHoldMenu(model: lastPhotoHold))
            .sheet(isPresented: $showAppearance) {
                // .equatable(): not drawn again with every camera state change (AppearanceSheet's comment).
                AppearanceSheet(night: camera.nightMode, phone: "camera phone") { t in
                    themes.choose(t.id, night: camera.nightMode, from: "camera phone",
                                  setNight: { camera.handle(.setNightMode($0)) })
                }
                .equatable()
            }
            .onChange(of: themes.library) { _, _ in
                // The remote follows this phone's theme: send the state now (a theme is not a camera change).
                link.publish(camera.snapshot, force: true)
            }
            .sheet(isPresented: $showAbout) {
                AboutView(openedFrom: "camera phone")
            }
            .sheet(isPresented: $showPairedPhones) {
                PairedPhonesSheet(link: link, openedFrom: "camera phone")
            }
            .fullScreenCover(isPresented: $showReviewModule) {
                ReviewRootView(device: .cameraPhone, onClose: { showReviewModule = false })
            }
            .onChange(of: link.unreadablePeer) { _, peer in
                // A remote on another app version: its buttons would seem to do nothing.
                if let peer { camera.show("Remote \(peer) runs a different version of justScope – update both") }
            }
            .onChange(of: showSetups) { _, open in
                CaptureDiagnostics.mark("setups sheet \(open ? "opened" : "closed") (camera phone)")
            }
    }

    private var content: some View {
        ZStack {
            // The theme's background (Standard and Night: black; Daylight: light grey). The live picture is never tinted.
            theme.roles.background.color.ignoresSafeArea()
            switch camera.status {
            case .starting:
                ProgressView().tint(theme.color(.text))
            case .denied:
                notice("Camera access is off.\nTurn it on in Settings → justScope.")
            case .failed(let text):
                // Already in the phone's language (CameraModel.fail).
                Text(verbatim: text).multilineTextAlignment(.center).foregroundStyle(.themeText).padding()
            case .running:
                // Boxed (AnyView), like the screen's large parts below: unboxed, the Debug build crashed on every
                // launch, its main-thread stack used up by the nested view (StackHeadroom.swift, 2026-12-19).
                if camera.mounting.isOn {
                    // Mounting mode (MountingScreen.swift): only the picture, the banner and the Done hold.
                    AnyView(MountingScreen(session: camera.session, screenDark: camera.screenDark) { how in
                        camera.handle(.setMounting(false), from: "camera phone (\(how))")
                        // E23 Q9: the current mode's preset list next (PresetListRequest); nothing chosen just closes it.
                        if !camera.mounting.isOn { PresetListRequest.ask(phone: "camera phone") }
                    })
                } else {
                    AnyView(cameraScreen)
                }
            }
        }
        .themeColorScheme()
        .statusBarHidden()
        .nightMode(camera.nightMode)
        // On the whole screen, mounting mode included (review 2026-12-27: on the camera screen only, a Screen off or the
        // power saver darkening during mounting never stopped the preview drawing).
        .onChange(of: camera.screenDark) { _, dark in
            SharedPreview.setRendering(!dark, session: camera.session, reason: dark ? "screen dark" : "screen on")
        }
        .overlay(alignment: .topLeading) {
            UITestBridge(prefix: "UC", readback: camera.controlsReadback, shown: camera.snapshot,
                         extra: "screen.loupe=\(loupe);screen.loupeX=\(String(format: "%.3f", loupeArea.x));screen.loupeY=\(String(format: "%.3f", loupeArea.y));screen.fullScreen=\(fullScreen)") { id, check in
                camera.handle(.controlsTestStep(id: id, check: check))
            }
        }
        .overlay {
            if camera.screenDark {
                ScreenOffOverlay(onWake: ControlProbe.action("Screen on") { camera.handle(.setScreenDark(false)) })
            }
        }
        // A remote asks to pair: above everything, the mounting screen and the dark screen included, so the phone can be
        // paired after it is on the scope (Design/Pairing.md → Mounting mode). Its two buttons take taps there.
        .overlay {
            if let prompt = link.pairingPrompt {
                PairingAllowCard(prompt: prompt) { allow in
                    link.answerPairing(allow, by: allow ? "the camera phone's Allow" : "the camera phone's Deny")
                }
            }
        }
        // Field power saver dims the screen while it is on (PowerSaverPolicy); the person's brightness comes back when
        // it is turned off and whenever the app leaves (iOS keeps an app's brightness after it closes).
        .onChange(of: camera.fieldPowerSaver) { _, on in
            ScreenOffOverlay.setPowerSaverDim(on, reason: on ? "power saver on" : "power saver off")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            ScreenOffOverlay.setPowerSaverDim(camera.fieldPowerSaver, active: false, reason: "app leaving")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            ScreenOffOverlay.setPowerSaverDim(camera.fieldPowerSaver, reason: "app back")
        }
    }

    /// A tap on the live preview: focus there (screen point, and the camera's own point).
    private func previewTap(_ point: CGPoint, _ devicePoint: CGPoint, _ screen: CGPoint? = nil) {
        // A touch from outside the preview's own (unscaled) frame must never get here: it belonged to another control
        // (field report 2026-12-15: with the loupe's 4x scale the preview took the top bar's and the panel's taps).
        let frame = CGRect(origin: previewOrigin, size: previewSize)
        if let screen, previewSize.width > 0, !frame.insetBy(dx: -1, dy: -1).contains(screen) {
            CaptureDiagnostics.mark(String(format: "touch reached the camera preview from outside it (%@): screen %.0f,%.0f over %@; preview frame %.0f,%.0f %.0fx%.0f pt",
                                           loupe ? "loupe x\(Int(LoupeArea.magnification))" : "no loupe",
                                           screen.x, screen.y, HitCheck.control(at: screen) ?? "no registered control",
                                           frame.minX, frame.minY, frame.width, frame.height), level: .error)
        }
        // Only the photo itself takes taps: in the margins beside or above it (normal and full
        // screen) a tap focused there and drew the focus box there (operator 2026-12-11 23:18).
        let r = LoupeView.pictureRect(in: previewSize)
        guard r.contains(point), !loupe else {
            let screenText = screen.map { String(format: ", screen %.0f,%.0f", $0.x, $0.y) } ?? ""
            CaptureDiagnostics.mark(String(format: "tap ignored: %@ (preview %.0f,%.0f pt%@; photo rect %.0f,%.0f %.0fx%.0f pt)",
                                           loupe ? "the loupe is on (the loupe's own surface takes taps on the photo)" : "in the margin beside the photo",
                                           point.x, point.y, screenText, r.minX, r.minY, r.width, r.height))
            return
        }
        CaptureDiagnostics.mark(String(format: "tap on the photo at %.0f,%.0f pt (photo rect %.0f,%.0f %.0fx%.0f pt): focus at photo point %.3f,%.3f",
                                       point.x, point.y, r.minX, r.minY, r.width, r.height,
                                       (point.x - r.minX) / r.width, (point.y - r.minY) / r.height))
        guard HoldCenter.shared.tapAllowed(.livePicture) else {
            CaptureDiagnostics.mark("tap on the photo swallowed: it ended a hold")
            return
        }
        tapPoint = point
        camera.tapToFocus(atDevicePoint: devicePoint)
    }

    /// A side-button capture event that takes a photo when it ends (volume down, Camera Control; volume up when its hold
    /// is off), logged with its phase and outcome; its shutter command names the side button as source.
    private func sideButtonCaptureEvent(_ event: AVCaptureEvent) {
        let phase: String
        switch event.phase {
        case .began: phase = "began"
        case .ended: phase = "ended"
        case .cancelled: phase = "cancelled"
        @unknown default: phase = "phase \(event.phase.rawValue)"
        }
        if let ask = camera.sideButtonEvent(phase: phase, ended: event.phase == .ended, timerSeconds: timerSeconds) {
            volumePreflight = (ask.question, ask.command)
        }
    }

    /// Volume up (J6, Design/Volume-Hold-Lock.md): with the hold on and mounting off, the press waits; a 0.5 s hold
    /// toggles the AE/AF lock, a shorter press takes the photo at its end, as before.
    private func volumeUpCaptureEvent(_ event: AVCaptureEvent) {
        switch event.phase {
        case .began:
            let armed = volumeHoldTracker.began(enabled: volumeHold, mounting: camera.mounting.isOn) { held in
                camera.volumeHoldToggleLock("held", heldSeconds: held)
            }
            if !armed { sideButtonCaptureEvent(event) }
        case .ended, .cancelled:
            guard let end = volumeHoldTracker.ended(cancelled: event.phase == .cancelled) else {
                sideButtonCaptureEvent(event)   // a press that did not wait for a hold: as before
                return
            }
            switch end.release {
            case .shutter:
                CaptureDiagnostics.mark(VolumeHold.logLine("released", heldSeconds: end.heldSeconds, outcome: "shutter"))
                sideButtonCaptureEvent(event)
            case .toggleLockLate:
                camera.volumeHoldToggleLock("released", heldSeconds: end.heldSeconds)
            case .nothingHoldDone:
                CaptureDiagnostics.mark(VolumeHold.logLine("released", heldSeconds: end.heldSeconds,
                                                           outcome: VolumeHold.Release.nothingHoldDone.rawValue))
            case nil:
                CaptureDiagnostics.mark(VolumeHold.logLine("cancelled", heldSeconds: end.heldSeconds, outcome: "nothing"))
            }
        @unknown default:
            sideButtonCaptureEvent(event)
        }
    }

    /// Press and hold on the live preview: AE/AF lock there (Design/Press-And-Hold.md). Only on the photo itself, and
    /// not with the loupe on (its own surface keeps drag, tap and double-tap).
    private func previewHold(_ point: CGPoint, _ devicePoint: CGPoint, _ screen: CGPoint? = nil) {
        let r = LoupeView.pictureRect(in: previewSize)
        guard r.contains(point), !loupe else {
            HoldCenter.log(.livePicture, String(format: "ignored: %@ (preview %.0f,%.0f pt)",
                                                loupe ? "the loupe is on" : "in the margin beside the photo", point.x, point.y))
            return
        }
        HoldCenter.shared.fired(.livePicture)
        tapPoint = point
        camera.lockAEAF(atDevicePoint: devicePoint)
    }

    /// All-controls device test (diagnostics only): this screen's gestures and the loupe area.
    private func registerProbe() {
        guard ControlProbe.active else { return }
        // A picture point (0...1 of the photo as shown); the preview shows the whole frame.
        ControlProbe.handler("Picture tap") { (p: CGPoint) in
            let r = LoupeView.pictureRect(in: previewSize)
            previewTap(CGPoint(x: r.minX + p.x * r.width, y: r.minY + p.y * r.height),
                       LoupeArea.devicePoint(fromPicturePoint: p))
        }
        // A tap anywhere on the preview space (0...1 of it), margins beside the photo included: as a
        // finger there; outside the photo it must be ignored (operator 2026-12-11 23:18).
        ControlProbe.handler("Screen tap") { (p: CGPoint) in
            let point = CGPoint(x: p.x * previewSize.width, y: p.y * previewSize.height)
            let r = LoupeView.pictureRect(in: previewSize)
            if loupe, r.contains(point) {
                loupeFocusTap(at: point)
            } else {
                let q = CGPoint(x: min(max((point.x - r.minX) / max(r.width, 1), 0), 1),
                                y: min(max((point.y - r.minY) / max(r.height, 1), 0), 1))
                previewTap(point, LoupeArea.devicePoint(fromPicturePoint: q))
            }
        }
        // Where the photo sits in that space (0...1), so the test taps only real margins.
        _ = ControlProbe.binding("Photo in screen", Binding(get: {
            Self.unitRect(LoupeView.pictureRect(in: previewSize), in: previewSize)
        }, set: { (_: CGRect) in }))
        // The test drags by a fraction of the picture; this phone's gesture works in points.
        ControlProbe.handler("Loupe drag") { (f: CGSize) in
            let r = LoupeView.pictureRect(in: previewSize)
            moveLoupe(by: CGSize(width: f.width * r.width, height: f.height * r.height))
        }
        _ = ControlProbe.action("Loupe drag end") { saveLoupeArea(how: "moved") }
        _ = ControlProbe.action("Loupe double-tap", centreLoupe)
        // A tap on the magnified picture, at a point of the loupe (0...1 of the photo's rectangle).
        ControlProbe.handler("Loupe tap") { (p: CGPoint) in
            let r = LoupeView.pictureRect(in: previewSize)
            loupeFocusTap(at: CGPoint(x: r.minX + p.x * r.width, y: r.minY + p.y * r.height))
        }
        _ = ControlProbe.binding("Loupe area", Binding(get: { loupeArea }, set: { loupeArea = $0 }))
        _ = ControlProbe.binding("Loupe on", Binding(get: { loupe }, set: { loupe = $0 }))
        // Full screen in and out, as its buttons set it (layout test).
        _ = ControlProbe.binding("Full screen", Binding(get: { fullScreen }, set: { fullScreen = $0 }))
    }

    /// A rectangle as fractions (0...1) of a space of the given size.
    static func unitRect(_ r: CGRect, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        return CGRect(x: r.minX / size.width, y: r.minY / size.height,
                      width: r.width / size.width, height: r.height / size.height)
    }

    /// Diagnostics: the all-controls test on this phone's own controls (-diagCameraControlsTest YES).
    private func startControlsTestIfRequested() {
        guard ControlsTest.cameraRequested else { return }
        CaptureDiagnostics.mark("controls test (camera phone): starts in 4 s, once the remote is linked")
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { startControlsTestWhenLinked(waited: 0) }
    }

    /// The remote checks every step's readback, so the test waits (up to 30 s) for it to be linked:
    /// launched together, the remote rejoined ~15 s after the test began and missed C01–C06
    /// (device pass 2026-12-12 02:50).
    private func startControlsTestWhenLinked(waited: Double) {
        if link.connectedPeer == nil, waited < 30 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { startControlsTestWhenLinked(waited: waited + 0.5) }
            return
        }
        CaptureDiagnostics.mark(link.connectedPeer != nil
            ? String(format: "controls test (camera phone): remote linked (%@) after %.1f s more; starting", link.connectedPeer ?? "", waited)
            : "controls test (camera phone): FAIL – no remote linked after 30 s; starting anyway (remote checks will be missing)")
        do {
            ControlsTest.startIfRequested(.init(
                phone: "camera phone", prefix: "C",
                shown: { camera.snapshot },
                mark: { id, check in camera.handle(.controlsTestStep(id: id, check: check)) },
                readback: { camera.controlsReadback },
                send: { camera.handle($0) },
                // Read through what the screen registered while drawing (a copy of the view
                // read outside its body can show stale values: device test 18:43, R70).
                loupeOn: { ControlProbe.entries["Loupe on"]?.get?() as? Bool ?? false },
                loupeArea: { ControlProbe.entries["Loupe area"]?.get?() as? LoupeArea ?? .centre },
                streamedLoupe: false,
                savedKeys: ["panelTab", "colourView", "timerSeconds", "cameraLoupe", Self.loupeAreaKey]),
                requested: true)
        }
    }

    /// What the "!" tips judge on this phone (Tips.swift).
    private var tipInputs: TipInputs {
        TipInputs(singleMode: camera.captureMode == .single, videoMode: camera.captureMode == .video,
                  mounting: camera.mounting.isOn, screenDark: camera.screenDark,
                  busy: camera.isCapturing || camera.isRepeating || camera.isRecording,
                  autoExposure: !camera.isManualExposure, iso: camera.iso,
                  meanBrightness: camera.tipLight?.mean,
                  clippedFraction: camera.tipLight?.clipped,
                  shaking: camera.shake == .shaking)
    }

    @ViewBuilder
    private var cameraScreen: some View {
        let _ = registerProbe()
        VStack(spacing: 0) {
            if !fullScreen {
                // Nothing else in this column: whatever appears here moves and resizes the photo (the transfer
                // banner did, final Build 5 device run 2026-12-15). Transfer status is in the strip below the photo.
                AnyView(topBar)
            }
            AnyView(ZStack {
                ZStack {
                    // While the screen is off the preview is not drawn at all (nobody sees it).
                    if camera.screenDark {
                        Color.black
                    } else {
                        CameraPreview(session: camera.session, onTap: previewTap, onHold: previewHold)
                    }
                    if showAdjusted {
                        AdjustedPreview(camera: camera).allowsHitTesting(false)
                    }
                    // Watch a long exposure build up (J18, LiveComposite.swift): the result so far over the live view,
                    // fitted as the live view is (both are the upright 4:3 picture).
                    if let composite = camera.liveComposite, !camera.screenDark {
                        Image(uiImage: composite.image)
                            .resizable()
                            .scaledToFit()
                            .allowsHitTesting(false)
                            .accessibilityIdentifier("liveComposite.picture")
                    }
                    // Inside the loupe's magnification, so the marks enlarge with the picture.
                    if peaking && !camera.screenDark {
                        PeakingOverlay(camera: camera).allowsHitTesting(false)
                    }
                    if exposureWarnings, let mask = camera.exposure?.clipMask {
                        ClipMaskView(mask: mask)
                    }
                }
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { previewSize = $0 }
                .uiTestPictureMarker(LoupeView.pictureRect(in: previewSize))
                // VoiceOver: the live picture's hold, at the centre (the hold itself is the preview's UIKit gesture).
                .accessibilityAction(named: Text("Lock focus and exposure")) {
                    HoldCenter.shared.fired(.livePicture, voiceOver: true)
                    camera.lockAEAF(atDevicePoint: CGPoint(x: 0.5, y: 0.5))
                }
                // Loupe: magnify the chosen area of the preview to judge focus (does not affect the photo).
                // While the loupe enlarges it, the preview takes no touches at all: mask and clip below hide the enlarged
                // part but do not limit where a UIKit view takes touches, so it lay invisibly over the top bar and the
                // panel and took their taps (field report 2026-12-15). The loupe's own surface covers the photo.
                .allowsHitTesting(!loupe)
                // Nor for accessibility: its enlarged frame lay over the top bar for VoiceOver and XCUITest too, so a
                // tap on Setups was moved to the button's uncovered edge and landed on the loupe button (iPhone SE
                // simulator, loupe bottom right, 2026-12-15). The loupe's own surface stands for the photo.
                .accessibilityHidden(loupe)
                .scaleEffect(loupe ? LoupeArea.magnification : 1,
                             anchor: loupe ? LoupeView.anchor(for: loupeArea, viewSize: previewSize) : .center)
                // The loupe shows only inside the photo's own rectangle, never over the margins or
                // the controls (operator 2026-12-11 23:16).
                .mask(alignment: .topLeading) {
                    let r = loupe ? LoupeView.pictureRect(in: previewSize) : CGRect(origin: .zero, size: previewSize)
                    Rectangle().frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                }
                .clipped()

                if loupe {
                    // Exactly over the photo. With the loupe on the preview takes no touches (see above), so taps
                    // in the margins go nowhere. Its tap locations are local, so offset to the preview's.
                    let r = LoupeView.pictureRect(in: previewSize)
                    LoupeTouchSurface(onDrag: moveLoupe(by:),
                                      onDragEnded: { saveLoupeArea(how: "moved") },
                                      onDoubleTap: centreLoupe,
                                      onTap: { loupeFocusTap(at: CGPoint(x: r.minX + $0.x, y: r.minY + $0.y)) })
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                }

                // Over the photo only, like on the remote (not over the margins beside it).
                if showGrid {
                    let r = LoupeView.pictureRect(in: previewSize)
                    GridOverlay()
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .allowsHitTesting(false)
                }
                // Photos' aspect ratio (AspectMaskView.swift): what a photo leaves out is shaded, the picture keeps its
                // size; not while the loupe magnifies, nor in Video (aspectMaskNow is nil there).
                if !loupe && !camera.screenDark {
                    // In Video mode the 16:9 video's part (Design/Video-Settings.md) is shaded the same way.
                    AspectMaskOverlay(crop: camera.aspectMaskNow?.sent ?? (camera.captureMode == .video ? camera.videoCrop : nil),
                                      pictureRect: LoupeView.pictureRect(in: previewSize),
                                      phone: "camera phone")
                }
                // Photo / Video switch (Design/Video-Settings.md): in the margin left of the photo, else its bottom left
                // (PhotoVideoSwitchLayout); not in full screen, under the loupe, with the screen off or while mounting.
                let switchRect = LoupeView.pictureRect(in: previewSize)
                let switchHidden = fullScreen || loupe || camera.screenDark || camera.mounting.isOn || localScopeFocus != nil
                let switchState = switchHidden ? nil : camera.snapshot
                let switchPlace = PhotoVideoSwitch.place(switchState, pictureRect: switchRect, hidden: false, phone: "camera phone")
                // The drift arrow (DriftArrowView.swift): bottom middle of the photo, above the full-screen buttons, and
                // above the switch when that is inside the photo (build 13 device run: they overlapped); never magnified
                // by the loupe.
                // Not while a smart-suggestion chip shows (build 13 device run: on a 249 pt photo the chip lifted over
                // the arrow reached the tilt reading in the middle): the chip is brief and asks for an answer; the arrow
                // comes back when it closes ("drift arrow off screen" / "on screen" lines).
                DriftArrowOverlay(reading: driftArrowOn.wrappedValue && !camera.screenDark && camera.suggestion == nil ? camera.driftArrow : nil,
                                  pictureRect: LoupeView.pictureRect(in: previewSize), containerSize: previewSize,
                                  bottomInset: fullScreen ? 96 : 8,
                                  lift: loupe ? DriftArrow.loupeLift(mapWidth: LoupeMiniMap.phoneWidth)
                                              : PhotoVideoSwitchLayout.driftLift(switchPlace),
                                  phone: "camera phone")
                if let switchPlace, let switchState {
                    PhotoVideoSwitch(state: switchState, phone: "camera phone", placement: switchPlace.placement) { camera.handle($0) }
                        .position(switchPlace.centre)
                }
                // No scope's level line (E23 Q4): across the middle of the photo; never magnified by the loupe.
                if levelLine && !camera.screenDark && !loupe {
                    // The tilt reading steps aside while a suggestion chip shows (a narrow chip reaches the photo's
                    // middle on a 320 pt phone: layout matrix 2027-01-01, "7° down" under the chip's text).
                    LevelIndicator(roll: camera.levelTilt, pitch: levelPitchOn && camera.suggestion == nil ? camera.levelPitch : nil,
                                   calibrated: camera.levelPitchCalibrated)
                        .position(x: LoupeView.pictureRect(in: previewSize).midX, y: LoupeView.pictureRect(in: previewSize).midY)
                }
                // The quick scope level calibration's countdown (⋯ "Calibrate scope level"): upper part of the photo,
                // clear of the level line in the middle.
                if calibratingScopeLevel {
                    let r = LoupeView.pictureRect(in: previewSize)
                    ScopeLevelCalibrationOverlay(phone: "camera phone",
                                                 finish: {
                                                     calibratingScopeLevel = false
                                                     camera.calibrateScopeLevel(from: "⋯ menu (camera phone)")
                                                 },
                                                 cancel: { calibratingScopeLevel = false })
                        .position(x: r.midX, y: r.minY + min(80, r.height / 4))
                }
                // J18: what is building up, frames and time, and Stop and keep; top middle of the photo.
                if let composite = camera.liveComposite, !camera.screenDark {
                    let r = LoupeView.pictureRect(in: previewSize)
                    LiveCompositeBadge(state: composite.state, started: composite.started) {
                        camera.stopAndKeepLiveComposite(source: "camera phone")
                    }
                    .frame(maxWidth: max(0, r.width - 16))
                    .fixedSize(horizontal: false, vertical: true)
                    .photoOverlay("live composite", userOpened: true)
                    .position(x: r.midX, y: r.minY + 56)
                }
                // The "!" tips (TipsView.swift, plan E16): top right of the photo.
                TipOverlay(inputs: tipInputs, pictureRect: LoupeView.pictureRect(in: previewSize),
                           histogramHeight: exposureWarnings && camera.exposure != nil ? histogramHeight : 0,
                           phone: "camera phone",
                           levelShown: levelLine && !camera.screenDark && !loupe)
                // Smart suggestions (SmartSuggestionsView.swift, plan E29): bottom centre of the photo; nothing changes
                // until its action is tapped. Not drawn while this phone's screen is off (the remote shows it then).
                // Above an inside Photo/Video switch (the drift arrow steps aside while a chip shows).
                let chipDriftShown = false   // the drift arrow steps aside while a chip shows (above)
                let chipLift = PhotoVideoSwitchLayout.chipLift(
                    driftShown: chipDriftShown,
                    driftLift: loupe ? DriftArrow.loupeLift(mapWidth: LoupeMiniMap.phoneWidth) : PhotoVideoSwitchLayout.driftLift(switchPlace),
                    switchResult: switchPlace)
                SuggestionOverlay(chip: camera.screenDark ? nil : camera.suggestion,
                                  pictureRect: LoupeView.pictureRect(in: previewSize),
                                  bottomInset: (fullScreen ? 96 : 8) + chipLift, phone: "camera phone") { chip, answer in
                    camera.handle(.suggestion(kind: chip.kind.rawValue, answer: answer.rawValue))
                }
                // Out-of-focus warning (FocusWarningView.swift, operator 2027-01-01): top middle of the photo, large; a tap
                // hides it until the picture is sharp again. Not while this phone's screen is off (the remote shows it).
                // One haptic only while the phone is not still (never shake a phone on a scope or tripod).
                FocusWarningOverlay(warning: camera.screenDark ? nil : camera.focusWarning,
                                    pictureRect: LoupeView.pictureRect(in: previewSize),
                                    topInset: fullScreen ? 40 : 8, phone: "camera phone",
                                    haptic: camera.shake != .still,
                                    onTap: { camera.handle(.dismissFocusWarning) },
                                    onDrawn: { camera.focusWarningWasDrawn(since: $0) })
                // Status row over the photo only in full screen (no room elsewhere): small, top left,
                // warnings as icons. Otherwise it is in the strip below the photo (operator 23:34).
                if fullScreen {
                    PictureStatusRow(state: camera.snapshot,
                                     onToggleEnhanced: { camera.handle(.setPreviewEnhanced(!camera.viewEnhanced)) },
                                     onDismissWarning: { camera.handle(.dismissWarning($0)) },
                                     overPhoto: true,
                                     onBrightOff: { camera.handle(.setViewBoost(0)) },
                                     onFocusInfinity: { camera.handle(.focusAtInfinity) })
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                if exposureWarnings, let analysis = camera.exposure {
                    VStack {
                        HStack {
                            Spacer()
                            HistogramView(analysis: analysis)
                                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { histogramHeight = $0 }
                                .photoOverlay("histogram", userOpened: true)
                        }
                        Spacer()
                    }
                    .padding(8)
                    .allowsHitTesting(false)
                }
                if fullScreen, let status = progressText {
                    Text(verbatim: status)
                        .font(.caption)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .foregroundStyle(.themeText)
                        .background(.themeChip, in: Capsule())
                        // Measured as the capsule itself, before the full-size frame: measured after it, the check
                        // logged "overlay ERROR: progress covers 100% of the photo" on every full-screen shot
                        // (iPhone 13 outdoors 2026-12-26, 8 times).
                        .photoOverlay("progress")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 6)
                        .allowsHitTesting(false)
                }
                if let tapPoint {
                    Rectangle()
                        .stroke(.themeOn, lineWidth: 1.5)
                        .frame(width: 70, height: 70)
                        .position(tapPoint)
                        .allowsHitTesting(false)
                        .photoOverlay("focus tap box", userOpened: true)
                }
                // Press and hold: the yellow lock label while the hold's AE/AF lock lasts (Design/Press-And-Hold.md).
                if let lock = camera.aeafLock?.label, !camera.screenDark {
                    // Measured as the label itself, before the full-size frame (as the message capsule).
                    AEAFLockLabel(text: lock)
                        .photoOverlay("AE/AF lock label", userOpened: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, fullScreen ? 30 : 6)
                        .allowsHitTesting(false)
                }
                if loupe {
                    // The position box in the photo's corner, small and see-through (it sat at the preview
                    // space's corner, over the margins: operator 23:15–23:16). No "LOUPE" banner: the
                    // magnifier button shows the loupe is on (operator 23:34).
                    let r = LoupeView.pictureRect(in: previewSize)
                    let mapW = LoupeMiniMap.phoneWidth, mapHeight = mapW * 4 / 3
                    // A frame round the photo and "Loupe 4×" over the box: the enlarged picture was taken for the
                    // whole one (on-scope test 2026-12-25).
                    LoupeFrame()
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                    LoupeMiniMap(area: loupeArea, phone: "camera phone",
                                 showsLabel: LoupeMiniMap.labelFits(photoWidth: r.width, mapWidth: mapW, inset: 6))
                        .position(x: r.minX + 6 + mapW / 2,
                                  y: min(r.maxY, previewSize.height - (fullScreen ? 88 : 0)) - 6 - mapHeight / 2)
                        .allowsHitTesting(false)
                    // Focus aid (build 5): sharpness of the loupe's area, best so far; tap to start the best again.
                    if let reading = camera.focusReading {
                        // No wider than the room right of the position box (Czech at 320 pt it lay over the box,
                        // build 13 layout matrix IOS-CAM-STATE-LOUPE): the badge then shows the numbers only.
                        FocusAidBadge(reading: reading) { camera.handle(.resetFocusBest) }
                            .frame(maxWidth: max(80, previewSize.width - 8 - (r.minX + 6 + mapW + 6)), alignment: .trailing)
                            .padding(.trailing, 8)
                            .padding(.bottom, (fullScreen ? 96 : 8) + 34)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                            .photoOverlay("focus aid", userOpened: true)
                    }
                }
                if let n = camera.countdown {
                    Text("\(n)")
                        .font(.system(size: 120, weight: .bold, design: .rounded))
                        .foregroundStyle(.themeText.opacity(0.85))
                        .allowsHitTesting(false)
                        .photoOverlay("countdown", userOpened: true)
                }
                // Messages: in the strip below the photo; over it only in full screen, small, at the top
                // edge, for the message's 2 s (operator 23:34).
                if fullScreen, let message = camera.message {
                    // Already in the phone's language (CameraModel.show).
                    Text(verbatim: message)
                        .font(.caption)
                        .lineLimit(1)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .foregroundStyle(.themeText)
                        .background(.themeChip, in: Capsule())
                        // Measured here, the capsule as seen: measured after the full-size frame
                        // below it read as covering 100% of the photo (device pass 02:54).
                        .photoOverlay("message")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 6)
                        .allowsHitTesting(false)
                }
                if fullScreen {
                    VStack {
                        Spacer()
                        FullScreenControls(state: camera.snapshot, loupe: loupeBinding, peaking: $peaking,
                                           onShutter: { camera.handle(camera.snapshot.shutterCommand(delay: timerSeconds)) },
                                           onExit: { fullScreen = false },
                                           onToggleEnhanced: { camera.handle(.setPreviewEnhanced(!camera.viewEnhanced)) },
                                           presets: camera.snapshot.setups.map { setups in
                                               ShutterPresets(setups: setups, phone: "camera phone",
                                                              load: { camera.handle(.setups(.loadConfiguration(name: $0))) },
                                                              allSettings: { showSetups = true })
                                           })
                            .photoOverlay("full-screen buttons", userOpened: true)
                    }
                }
            }
            // Two fingers zoom, three focus (PinchGestures.swift); outside the loupe's scale, over the whole picture area.
            .background(PinchControls(phone: "camera phone", current: { camera.snapshot }, send: { camera.handle($0) }))
            // Full screen: one finger up/down for exposure, sideways for shutter speed (FullScreenGestures.swift).
            .fullScreenExposureGestures(phone: "camera phone", enabled: fullScreen && !camera.mounting.isOn && !camera.screenDark,
                                        loupeOn: loupe, current: { camera.snapshot }, send: { camera.handle($0) })
            // The preview's place on screen, measured outside the loupe's 4× scale (measured inside it,
            // the place moved with the loupe's aim and went negative: device suite 2026-12-12 00:30).
            .onGeometryChange(for: CGPoint.self, of: { $0.frame(in: .global).origin }) { previewOrigin = $0 }
            // The scope focus helper's strip lies over the bottom of the photo, like the focus aid's reading: as a row
            // of its own it shrank and moved the photo whenever the helper started (device suite 2026-12-16, iPad
            // remote 628x838 -> 606x808; the layout check fails a photo that moves).
            .overlay(alignment: .bottom) {
                if let localScopeFocus {
                    ScopeFocusStrip(state: localScopeFocus,
                                    done: fullScreen || panelTab != "Focus" ? { camera.handle(.setScopeFocus(false)) } : nil)
                        .background(.themeChip)
                        .padding(.bottom, fullScreen ? 96 : 0)
                        .photoOverlay("focus helper", userOpened: true)
                }
            })
            if !fullScreen {
                // Status, warnings, the Enhanced button and messages: below the photo, never on it.
                AnyView(PhotoInfoStrip(state: camera.snapshot,
                               onToggleEnhanced: { camera.handle(.setPreviewEnhanced(!camera.viewEnhanced)) },
                               onDismissWarning: { camera.handle(.dismissWarning($0)) },
                               onBrightOff: { camera.handle(.setViewBoost(0)) },
                               onFocusInfinity: { camera.handle(.focusAtInfinity) },
                               text: camera.message ?? progressText,
                               transfer: transfer.stripLine,
                               onTransfer: { showPhotoDestination = true }))
                AnyView(ControlPanel(state: camera.snapshot, send: { camera.handle($0) }, timerSeconds: $timerSeconds,
                             onOpenReview: reviewAllowedHere ? { showReviewModule = true } : nil,
                             lastPhotoMenu: reviewAllowedHere ? { [lastPhotoHold] done in lastPhotoHold.rows(done) } : nil,
                             scopeFocusSound: $scopeFocusSound, scopeFocusHaptic: $scopeFocusHaptic,
                             sideButtons: $sideButtons,
                             shutterSound: ShutterSound.showsSwitch(supported: camera.shutterSoundSwitchable, cameraPhone: true) ? $shutterSound : nil,
                             // Hold the shutter: the preset list (PresetHold.swift).
                             presetPhone: "camera phone", onAllSettings: { showSetups = true },
                             // Under the picture: the More… card slides up over the panel and the picture's bottom, up
                             // to 45 % of a phone's height (55 % on an iPad or Mac); the picture keeps its size
                             // (operator 2026-12-29: it shrank "too tiny, which is useless").
                             moreRoom: .stacked(screenHeight: screenSize.height, large: DeviceKind.isPad || ProcessInfo.processInfo.isiOSAppOnMac),
                             previewSize: previewSize)
                    .overlay(alignment: .top) { TransferReminder(heldBy: reminderHeldBy) { showPhotoDestination = true } }
                    .padding(.horizontal)
                    .padding(.bottom)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { panelHeight = $0 }
                    .onPreferenceChange(MoreCardOpenKey.self) { moreCardOpen = $0 })
            }
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) {
            screenSize = $0
            LayoutLog.checkWidth(phone: "camera phone", width: $0.width, display: UIScreen.main.bounds.width)
        }
        .onChange(of: layoutKey) { old, _ in logLayoutWhenSettled(from: old) }
        .onChange(of: loupeKey) { _, _ in checkLoupeBox() }
    }

    // MARK: Layout and loupe checks (always-on log, LayoutLog in Loupe.swift)

    /// Where the photo is shown, in screen points.
    private var photoOnScreen: CGRect {
        LoupeView.pictureRect(in: previewSize).offsetBy(dx: previewOrigin.x, dy: previewOrigin.y)
    }

    /// What the layout is: one log line whenever any part changes (not per frame).
    private var layoutKey: [String] {
        let r = photoOnScreen
        return ["tab \(panelTab)", "full screen \(fullScreen ? "on" : "off")",
                String(format: "screen %.0fx%.0f", screenSize.width, screenSize.height),
                fullScreen ? "panel none" : String(format: "panel %.0f", panelHeight),
                "more \(moreCardOpen && !fullScreen ? "on" : "off")",
                String(format: "photo %.0f,%.0f %.0fx%.0f", r.minX, r.minY, r.width, r.height)]
    }

    /// One line per settled layout, 0.35 s after the last change: logged at the instant full screen
    /// flipped, the line still had the photo's old place and size (the preview is measured a moment
    /// later), and mid-change sizes were logged too (device pass 2026-12-12 02:54).
    private func logLayoutWhenSettled(from old: [String]) {
        if layoutLogFrom == nil { layoutLogFrom = old }
        layoutLogToken += 1
        let token = layoutLogToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            guard token == layoutLogToken, let from = layoutLogFrom else { return }
            layoutLogFrom = nil
            if from != layoutKey { logLayout(old: from, new: layoutKey) }
        }
    }

    private func logLayout(old: [String], new: [String]) {
        guard previewSize.width > 0 else { return }
        let changes = zip(old, new).filter { $0 != $1 }.map { "\($0.0) → \($0.1)" }
        LayoutLog.changed(phone: "camera phone", reason: changes.isEmpty ? "first layout" : changes.joined(separator: ", "),
                          context: Array(new.dropLast()), photo: photoOnScreen, loupeOn: loupe, area: loupeArea)
        checkLoupeBox()
    }

    /// What is open over the panel, so the "Photos are saved on" reminder waits until it closes (TransferReminder).
    private var reminderHeldBy: String? {
        showSetups ? "Settings" : moreCardOpen ? "More… card" : nil
    }

    private var loupeKey: String { "\(loupe) \(loupeArea.logText) \(layoutKey.joined())" }

    /// The loupe's position box (mini-map) must be inside the photo as shown (operator 23:15–23:16).
    private func checkLoupeBox() {
        guard loupe, previewSize.width > 0 else { return }
        let r = LoupeView.pictureRect(in: previewSize)
        let mapW = LoupeMiniMap.phoneWidth, mapH = mapW * 4 / 3
        let centre = CGPoint(x: r.minX + 6 + mapW / 2, y: min(r.maxY, previewSize.height - (fullScreen ? 88 : 0)) - 6 - mapH / 2)
        let box = CGRect(x: centre.x - mapW / 2 + previewOrigin.x, y: centre.y - mapH / 2 + previewOrigin.y, width: mapW, height: mapH)
        LayoutLog.loupeBox(phone: "camera phone", area: loupeArea, box: box, photo: photoOnScreen)
    }

    /// One row when it fits; on a narrow phone (320 pt with Display Zoom) the Setups button gets
    /// its own row below, so the current framing's name is never cut to nothing.
    /// The Scope / No scope switch (E23, ScopeModeSwitch.swift): two parts where there is room (iPad), one button on a
    /// phone; on the narrowest phones it starts the second row, beside Settings.
    private func modeSwitch(_ style: ScopeModeSwitch.Style) -> some View {
        ScopeModeSwitch(mode: camera.scopeMode, style: style, phone: "camera phone") { next in
            camera.handle(.setScopeMode(next.rawValue))
        }
    }

    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            topBarRow(withSetups: true, mode: .segmented)
            // Both parts as icons, the one on outlined (operator 2026-12-30), before the one-button forms.
            topBarRow(withSetups: true, mode: .pair)
            topBarRow(withSetups: true, mode: .compact)
            // A phone where the short name does not fit: the icon alone keeps the bar one row (the picture keeps its size).
            topBarRow(withSetups: true, mode: .icon)
            // The remote-connected icon goes to the second row too: in the first row it made the bar
            // 6 pt wider than a 320 pt phone once the iPad linked (self-check, device pass 2026-12-12 03:06).
            VStack(alignment: .leading, spacing: 4) {
                topBarRow(withSetups: false, mode: nil)
                HStack(spacing: 8) {
                    modeSwitch(.pair)
                    SetupsButton(state: camera.snapshot.setups, maxWidth: 170, timer: timerSeconds,
                                 action: ControlProbe.action("Setups") { showSetups = true },
                                 load: { camera.handle(.setups(.loadConfiguration(name: $0))) }, phone: "camera phone")
                        .equatable()
                    linkIcon
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical, 6)
    }

    /// The antenna in the theme's On colour while a remote is linked.
    @ViewBuilder
    private var linkIcon: some View {
        if let peer = link.connectedPeer {
            Image(systemName: "antenna.radiowaves.left.and.right")
                .foregroundStyle(.themeOn)
                .turnsWithHold()
                .accessibilityLabel("Remote connected: \(peer)")
        }
    }

    private func topBarRow(withSetups: Bool, mode: ScopeModeSwitch.Style?) -> some View {
        // The deepest point of the screen's drawing where it crashed (Debug build, 2026-12-19).
        let _ = StackHeadroom.note("camera top bar")
        return HStack(spacing: 8) {
            if let mode { modeSwitch(mode) }
            // MF while the focus is held by hand (or locked by AF centre or a tap); AF while it focuses by itself; "∞" in
            // Scope at infinity (ScopeFocusChip.topBarBadge).
            let focusBadge = ScopeFocusChip.topBarBadge(ScopeFocusRule.chip(scopeMode: camera.scopeMode.rawValue, mounting: camera.mounting.isOn,
                                                                      focusHelper: camera.scopeFocus != nil,
                                                                      locked: camera.isFocusLocked, lens: camera.lensPosition),
                                                  locked: camera.isFocusLocked)
            badge(focusBadge.text, on: focusBadge.on)
                .accessibilityLabel(focusBadge.shownSpoken)
            badge(camera.isManualExposure ? "M" : "AE", on: camera.isManualExposure || camera.isExposureLocked)
            badge("WB", on: camera.whiteBalance != .auto)
            if withSetups { linkIcon }
            Spacer(minLength: 4)
            if withSetups {
                SetupsButton(state: camera.snapshot.setups, timer: timerSeconds,
                             action: ControlProbe.action("Setups") { showSetups = true },
                             load: { camera.handle(.setups(.loadConfiguration(name: $0))) }, phone: "camera phone",
                             pin: { camera.handle(.setups(.pinConfiguration(name: $0, pinned: $1))) })
                    .equatable()
                    // Hold: the full Settings list, skipping the quick choice (Design/Press-And-Hold.md).
                    .holdAction(.settings, name: "All settings") {
                        HoldCenter.log(.settings, "full Settings list opened (camera phone)")
                        showSetups = true
                    }
                    .hitCheckTarget("Setups")
            }
            FullScreenButton { fullScreen = true }
                .turnsWithHold()
                .hitCheckTarget("Full screen")
            Button(action: ControlProbe.action("Loupe") { loupe.toggle() }) {
                Image(systemName: loupe ? "plus.magnifyingglass" : "magnifyingglass")
                    .turnsWithHold()
            }
            .buttonStyle(.bordered)
            .nightAwareTint(role: loupe ? .on : nil)
            .accessibilityLabel("Loupe")
            .accessibilityIdentifier("loupe")
            .hitCheckTarget("Loupe")
            // The focus helper holds the loupe on while it runs.
            .disabled(localScopeFocus != nil)
            // Made here, outside the menu, so the controls test finds them without opening it.
            // Night mode: one setting for both phones, held by the camera phone.
            let night = ControlProbe.binding("Night mode", Binding(get: { camera.nightMode },
                                                                   set: { camera.handle(.setNightMode($0)) }))
            let screenOff = ControlProbe.action("Screen off") { camera.handle(.setScreenDark(true)) }
            let bright = ControlProbe.binding("Bright view", Binding(get: { camera.viewBoost },
                                                                     set: { camera.handle(.setViewBoost($0)) }))
            let powerSaver = ControlProbe.binding("Field power saver", Binding(get: { camera.fieldPowerSaver },
                                                                              set: { camera.handle(.setFieldPowerSaver($0)) }))
            let powerMode = Binding(get: { camera.fieldPowerMode.tag },
                                    set: { FieldPowerMode(tag: $0).map { camera.handle(.setFieldPowerMode($0.rawValue)) } })
            // ⋯: a tap opens the menu, a hold switches Night only (HoldMenuButton.swift; SwiftUI's Menu opened on
            // touch-down, so a hold opened it too). Its rows are built when it opens, so a redraw never rebuilds an open
            // menu (StableMenu.swift's reason).
            HoldMenuButton(look: .symbol("ellipsis.circle"), identifier: "menu", label: String(localized: "More"),
                           hold: .more, holdName: String(localized: "Night on or off"), menuOnTap: true,
                           onHold: { toggleNightByHold() },
                           rows: { done in
                               let keptLogs = DiagnosticsLog.shared.keptCount
                               // Seven rows, two of them submenus, so the whole menu fits a 320 x 693 pt phone in
                               // Czech (thirteen rows ran past the bottom, build 9 device run; MenuGroups).
                               var screen: [HoldMenuItem] = [
                                   .action(String(localized: "Screen off (tap to show)"), image: "moon.zzz", perform: screenOff),
                                   .toggle(String(localized: "Field power saver"), isOn: powerSaver),
                                   FieldPowerModePicker.menuRow(mode: powerMode, threshold: camera.fieldPowerThreshold),
                               ]
                               if !camera.fieldPowerSaver { screen.append(BrightViewPicker.menuRow(stops: bright)) }
                               // What is drawn on the picture, one row deeper (MenuGroups.pictureAids): eleven rows ran past
                               // the bottom of a 320 x 693 pt phone (build 13 layout matrix, Czech two rows below the fold).
                               var aids: [HoldMenuItem] = [DriftArrowSetting.menuRow(isOn: driftArrowOn)]
                               // Where the exposure warnings start marking (Design/Zebras-And-Blinkies.md).
                               aids.append(ZebraLevelSetting.menuRow(level: $zebraLevel))
                               if ScopeAids.of(camera.scopeMode).levelIndicator {
                                   aids.append(LevelIndicatorSetting.menuRow(isOn: $levelLine))
                                   aids.append(LevelIndicatorSetting.pitchRow(isOn: $levelPitchOn, levelLine: levelLine))
                               }
                               aids.append(FlipMode.menuRow(selected: Binding(get: { camera.flipMode.index },
                                                                              set: { camera.setFlipMode(FlipMode.at($0)) })))
                               aids.append(TipsSetting.menuRow(isOn: $tipsOn))
                               // Smart suggestions (E29): the chip on the photo, so with the other picture aids.
                               aids.append(SuggestionsSetting.menuRow(isOn: suggestionsBinding))
                               screen.append(.submenu(MenuGroups.pictureAids, image: "square.on.square.dashed", aids))
                               // Scope only, first on the top level (operator 2026-12-30: "calibration should be quickly
                               // available from main menu"). Nine rows in Scope (thirteen ran past the bottom of a 320 x
                               // 693 pt phone in Czech, build 9): the layout matrix's "fits" check covers it on devices.
                               let calibrate: [HoldMenuItem] = ScopeLevelCalibration.offered(isScope: camera.scopeMode == .scope)
                                   ? [ScopeLevelCalibrationRow.menuRow {
                                       CaptureDiagnostics.mark(ScopeLevelCalibration.startedLogText(source: "the ⋯ menu (camera phone)"))
                                       calibratingScopeLevel = true
                                   }] : []
                               done(calibrate + [
                                   .toggle(String(localized: "Grid"), isOn: $showGrid),
                                   .toggle(String(localized: "Exposure warnings"), isOn: $exposureWarnings),
                                   // Night is a theme now (Design/Themes.md); this switch is its shortcut.
                                   .toggle(String(localized: "Night mode (red)"), isOn: night),
                                   .action(String(localized: "Appearance…"), image: "paintpalette", id: "menu.appearance") { showAppearance = true },
                                   .submenu(MenuGroups.screenAndPower, image: "battery.75percent", screen),
                                   .action(String(localized: "Save photos on: \(String(localized: transfer.status.settings.destination.shownName))"), image: "square.and.arrow.down.on.square") {
                                       showPhotoDestination = true
                                   },
                                   // On the top level (operator 2026-12-27: an iPhone left as remote "seems unable to
                                   // change that" while this row was inside About and diagnostics). Eight rows still fit
                                   // a 320 x 693 pt phone in Czech (thirteen did not, build 9).
                                   .action(String(localized: "Use this phone as remote"), image: "iphone.radiowaves.left.and.right",
                                           id: "menu.switchRole") {
                                       CaptureDiagnostics.mark("role: camera → remote (⋯ menu, camera phone)")
                                       switchToRemote()
                                   },
                                   // Kept problem logs (KeptLogs.swift): a row next to Send diagnostics, and the group's
                                   // icon turns to a warning sign, while any are kept (no extra top-level row).
                                   .submenu(MenuGroups.aboutAndDiagnostics, image: keptLogs > 0 ? "exclamationmark.triangle" : "info.circle", [
                                       .action(String(localized: "About justScope"), image: "info.circle") { showAbout = true },
                                       .action(String(localized: "Send diagnostics"), image: "stethoscope") { sendDiagnostics() },
                                   ] + (keptLogs > 0 ? [
                                       .action(String(localized: "Problem logs kept (\(keptLogs)) – send or delete"), image: "exclamationmark.triangle",
                                               id: "menu.keptLogs") { showKeptLogs() },
                                   ] : []) + [
                                       .action(String(localized: "Send feedback"), image: "envelope") { FeedbackSender.shared.start(from: "camera phone") },
                                       .action(String(localized: "View the log"), image: "doc.text.magnifyingglass") { viewDiagnostics() },
                                       .action(String(localized: "Paired phones…"), image: "lock.shield", id: "menu.pairedPhones") { showPairedPhones = true },
                                   ]),
                               ])
                           },
                           log: { CaptureDiagnostics.mark("⋯ \($0) (camera phone)") })
                .fixedSize()
                .turnsWithHold()
                .hitCheckTarget("Menu")
        }
        .padding(.horizontal)
        .holdHints([.livePicture, .settings, .more] + (reviewAllowedHere ? [.lastPhoto] : []))
    }

    /// The ⋯ hold: Night ↔ the theme before it (night mode on both phones, as the menu's switch).
    private func toggleNightByHold() {
        let on = !camera.nightMode
        HoldCenter.log(.more, "night \(on ? "on" : "off") (camera phone)")
        camera.handle(.setNightMode(on))
        if on {
            camera.show("Night on")
        } else {
            camera.show("Night off – \(themes.applied.shownName)")
        }
    }

    /// View the log: what Send diagnostics would send, readable before sending.
    private func viewDiagnostics() {
        let model = camera
        let remoteLink = link
        DiagnosticsSender.shared.view(summary: { model.diagnosticsSummary(connectedRemote: remoteLink.connectedPeer) })
    }

    /// Send diagnostics: this phone's log, MetricKit reports and a settings summary.
    private func sendDiagnostics() {
        let model = camera
        let remoteLink = link
        DiagnosticsSender.shared.send(summary: { model.diagnosticsSummary(connectedRemote: remoteLink.connectedPeer) })
    }

    /// "Problem logs kept (N) – send or delete": Send diagnostics, Delete or Keep (KeptLogs.swift).
    private func showKeptLogs() {
        let model = camera
        let remoteLink = link
        DiagnosticsSender.shared.showKeptChoices(from: "camera phone",
                                                 summary: { model.diagnosticsSummary(connectedRemote: remoteLink.connectedPeer) })
    }

    /// Loupe drag: the magnified picture follows the finger. On screen the picture is 4× its
    /// fitted size, so a drag across the fitted width moves the area a quarter of the frame.
    /// What the camera model should peak: nothing (off, or the screen is off), the whole picture, or the
    /// loupe's area at full resolution; with a dark rim in night mode.
    private func updatePeaking() {
        let request = peaking && !camera.screenDark
            ? CameraModel.PeakingRequest(crop: loupe ? loupeArea.pictureRect : nil, rim: camera.nightMode)
            : nil
        camera.peakingRequest.withLock { $0 = request }
    }

    private func moveLoupe(by delta: CGSize) {
        let r = LoupeView.pictureRect(in: previewSize)
        guard r.width > 0, r.height > 0 else { return }
        tapPoint = nil
        loupeArea = loupeArea.dragged(by: CGSize(width: delta.width / r.width, height: delta.height / r.height))
        LoupeLog.moving(loupeArea, phone: "camera phone")
    }

    private func saveLoupeArea(how: String) {
        UserDefaults.standard.set(loupeArea.text, forKey: Self.loupeAreaKey)
        LoupeLog.moved(loupeArea, phone: "camera phone", how: how)
    }

    /// A tap on the magnified picture focuses at the true frame position under the finger.
    /// Returns the picture point focused (nil off the picture).
    @discardableResult
    private func loupeFocusTap(at screen: CGPoint) -> CGPoint? {
        guard let p = LoupeView.picturePoint(fromScreen: screen, area: loupeArea, viewSize: previewSize) else {
            CaptureDiagnostics.mark(String(format: "loupe tap (camera phone) at %.0f,%.0f is off the picture (view %.0fx%.0f, area %@): ignored",
                                           screen.x, screen.y, previewSize.width, previewSize.height, loupeArea.logText))
            return nil
        }
        tapPoint = screen
        let onScreen = CGPoint(x: screen.x / max(previewSize.width, 1), y: screen.y / max(previewSize.height, 1))
        LoupeLog.focusTap(loupePoint: onScreen, picturePoint: p, area: loupeArea, phone: "camera phone")
        camera.tapToFocus(atDevicePoint: LoupeArea.devicePoint(fromPicturePoint: p))
        return p
    }

    private func centreLoupe() {
        tapPoint = nil
        loupeArea = .centre
        saveLoupeArea(how: "centred (double-tap)")
    }

    /// Diagnostics: the scripted loupe test (-diagLoupeScript camera), once the preview has a size.
    private func startLoupeScriptIfRequested() {
        let r = LoupeView.pictureRect(in: previewSize)
        guard r.width > 0 else {
            CaptureDiagnostics.mark("loupe script (camera phone): FAIL no preview size (\(previewSize))")
            return
        }
        LoupeScriptTest.runIfRequested(.init(
            phone: "camera phone",
            isLoupeOn: { loupe },
            setLoupe: { loupe = $0 },
            area: { loupeArea },
            setArea: { loupeArea = $0 },
            drag: { moveLoupe(by: $0) },
            dragEnded: { saveLoupeArea(how: "moved (script)") },
            doubleTap: { centreLoupe() },
            // A point of the loupe, which is the photo's own rectangle (as on the remote).
            tap: { p in loupeFocusTap(at: CGPoint(x: r.minX + p.x * r.width, y: r.minY + p.y * r.height)) },
            // Area moves by minus the drag over the fitted picture's size, divided by 4.
            stepForHundredth: CGSize(width: -0.04 * r.width, height: -0.04 * r.height),
            // The loupe shows exactly the area: a tap moves a quarter of its distance from the middle.
            tapScale: CGSize(width: 0.25, height: 0.25),
            savedKeys: ["cameraLoupe", Self.loupeAreaKey]), phone: "camera")
    }

    /// Whether this phone's live view is showing the adjusted picture.
    private var showAdjusted: Bool {
        // Not while the screen is off: nobody sees it, and it is the biggest power user.
        // Bright view (build 5) needs the drawn live view too, even with Original chosen.
        (camera.viewEnhanced && !camera.picture.isNeutral || camera.viewBoost > 0)
            && !camera.viewEnhancementPaused && !camera.screenDark && !camera.fieldPowerSaver
    }

    /// In the phone's language: it shares the strip with the messages, which are text already.
    private var progressText: String? {
        if camera.isWaitingForSteady { return String(localized: "Waiting until steady…") }
        return camera.snapshot.frameProgressText?.shown
    }

    private func badge(_ text: LocalizedStringResource, on: Bool) -> some View {
        Text(text)
            .font(.caption.bold())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(on ? .themeInk(on: .on) : .themeText)
            .background(on ? .themeOn : .themeChip, in: RoundedRectangle(cornerRadius: 4))
            .turnsWithHold()
    }

    private func notice(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .multilineTextAlignment(.center)
            .foregroundStyle(.themeText)
            .padding()
    }
}

/// Rule-of-thirds lines plus a centre crosshair for aiming through the scope.
struct GridOverlay: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            Path { p in
                for f in [1.0 / 3, 2.0 / 3] {
                    p.move(to: CGPoint(x: w * f, y: 0)); p.addLine(to: CGPoint(x: w * f, y: h))
                    p.move(to: CGPoint(x: 0, y: h * f)); p.addLine(to: CGPoint(x: w, y: h * f))
                }
            }
            .stroke(.themeText.opacity(0.25), lineWidth: 0.5)
            Path { p in
                p.move(to: CGPoint(x: w / 2 - 12, y: h / 2)); p.addLine(to: CGPoint(x: w / 2 + 12, y: h / 2))
                p.move(to: CGPoint(x: w / 2, y: h / 2 - 12)); p.addLine(to: CGPoint(x: w / 2, y: h / 2 + 12))
            }
            .stroke(.themeText.opacity(0.7), lineWidth: 1)
        }
    }
}
