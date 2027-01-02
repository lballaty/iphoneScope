//
// File: DigiScope/RemoteScreen.swift
// Description: Remote-control screen for a second iPhone or an iPad: the camera phone's live picture
//              (tap to focus, loupe, grid, Original/Enhanced) plus the same control panel as the
//              camera phone, so the phone on the scope never has to be touched. On iPad the
//              picture uses the large screen and the controls keep a readable width.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): layout context for the always-on layout log; full screen for the layout test (worker-logging: Send diagnostics in the ⋯ menu)
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): focus aid badge in the loupe; tap sends resetFocusBest
// Last Updated: 2026-12-12 by Claude Opus 5.5 (iphonescope worker-assist): Siri/Shortcuts bridge; earlier by worker-fieldlink:
//               "Connecting to … attempt N"; "Save photos on" menu item, sheet and banner
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 integration): focus aid and Bright view chip with the release's below-the-photo strip
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): no transfer banner above the
//               photo; its status in the strip, the reminder over the panel
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review): photo icon opens the review module when "Save photos on"
//               saves here; the quick sharpness check stays, inside the module and on its own otherwise (ReviewRouting.swift)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard): the More…
//               card's room for the panel (the side column's free height on the iPad sideways, stacked otherwise);
//               "more on|off" in the layout log
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): holds on the picture, thumbnail, Settings and ⋯ act on the camera phone; follows the
//               camera phone's theme; ⋯ → Appearance
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): every colour from the theme's roles (Design/Themes.md)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               the Mac as the remote: wide layout in its window, Mac texts, ⋯ → Review, the Remote menu's keys,
//               "Local network access is off" when looking for cameras cannot start
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               device evidence): with Save photos on Remote the last-photo hold acts on this device's own copy (the
//               camera keeps none; its newest photo was an older one)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
//               the drift arrow on the remote's picture (the camera phone's measurement, this device's own switch in
//               ⋯ → Screen and power)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): ⋯ → About and diagnostics → Send feedback (FeedbackSend.swift)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): every sheet page-sized on the iPad (roomySheet), the Photos explanation too; the
//               connected camera's label is remote.camera (the device tests check the bench's own camera)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, presethold):
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebattery): the Scope phone and Remote battery rings on the top bar (E5)
//               the shutter's hold opens the preset list (panel and full screen), All settings… opens the Settings sheet
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 regression fixes): the keyboard no longer resizes the screen (it flipped the upright iPad to the
//               wide layout and closed the More… card); a layout flip on a squeezed screen is logged as an error
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): Settings and Appearance sheets presented with .equatable() (not redrawn per live picture)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 run 4b Every menu): Settings and Appearance sheets presented through QuietSheet
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairing):
//               pairing: the code panel while pairing, the camera phones nearby with Pair / Connect, refusals; Paired phones…
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): only the picture's reader follows the live picture (E21); the screen's redraw self-check
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): the picture's size measured and given to the panel; stacked, its More… card is an
//               overlay and the picture keeps its size
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): the Scope / No scope switch mirrors the camera phone's mode (E23); No scope's drift arrow
//               switch (off by default) and level line
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/focusstreamrate): peaking shown, tab and full-screen changes tell the live-picture rate requester
//               (peaking keeps the full rate; a local touch counts as use); ⋯ → Screen and power → "Save battery:
//               slower live picture when idle" (IdleSlowdown, operator 2026-12-30)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/lightremotehint): the once-per-session Light remote focusing hint over the live picture
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): Scope focus indicator: the focus badge reads "∞" at infinity, the strip's chip
//               "Focus manual 0.83" / "Focus auto" puts it back with a tap
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fullscreengestures): full screen: drag up/down for exposure, sideways for shutter speed (FullScreenGestures.swift)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): ⋯ "Calibrate scope level" (camera phone in Scope that takes the calibrateAim
//               command): the countdown here, then calibrateAim (no bearing, elevation 0); the tilt marked when calibrated
//               feat/aspectratio): the camera phone's aspect-ratio mask on the picture (RemoteState.aspectCrop)
//               feat/loglonger): "Problem logs kept (N) – send or delete" next to Send diagnostics while any are kept
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): ⋯ → Screen and power → Zebra level (this phone's marking of the live picture)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): the camera phone's run building up: label and Stop and keep over the picture
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): the remote's Suggestions switch (hides the chip here) and the chip's answers sent to the camera phone
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): Photo/Video switch placed by PhotoVideoSwitchLayout; ⋯ → Screen and power → Picture aids
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate 2 fixes): the picture is told when the level line is drawn (the tip "!" keeps clear of it)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): the camera phone's out-of-focus warning over the picture; a tap sends
//               dismissFocusWarning
//

import SwiftUI

struct RemoteScreen: View {
    @ObservedObject var link: RemoteLink
    var switchToCamera: () -> Void
    @AppStorage("remoteTimerSeconds") private var timerSeconds = 0
    /// The last configuration timer applied here (so a reconnect doesn't apply it again).
    @AppStorage("remoteTimerLoadApplied") private var appliedTimerLoad = ""
    @AppStorage("showGrid") private var showGrid = true
    @AppStorage("exposureWarnings") private var exposureWarnings = false
    /// Where the exposure warnings start marking (ZebraLevel; this phone's own, read by RemoteLink's analysis).
    @AppStorage(ZebraLevel.key) private var zebraLevel = ZebraLevel.standard
    @State private var histogramHeight: CGFloat = 0
    /// The drift arrow on this device's screen (DriftArrowView.swift; on by default; the camera phone measures it).
    @AppStorage(DriftArrowSetting.key) private var driftArrow = true
    /// No scope's own drift arrow switch on this device, off by default (E23 Q3), and the level line (Q4), on.
    @AppStorage(ScopeAids.driftArrowKey(.noScope)) private var driftArrowNoScope = false
    @AppStorage(ScopeAids.levelIndicatorKey) private var levelLine = true
    /// The front/back tilt under the level line (ScopePitch), on by default; this device's own.
    @AppStorage(ScopePitch.key) private var levelPitchOn = true
    /// The quick scope level calibration's countdown is showing here (⋯ "Calibrate scope level").
    @State private var calibratingScopeLevel = false
    /// The drift arrow's switch for the camera phone's mode.
    private var driftArrowOn: Binding<Bool> {
        link.remoteState?.shownScopeMode == .noScope ? $driftArrowNoScope : $driftArrow
    }
    @AppStorage(Tips.enabledKey) private var tipsOn = true
    /// Smart suggestions (E29) on this remote: off hides the camera phone's chip here (the rules run on the camera phone).
    @AppStorage(SmartSuggestions.enabledKey) private var suggestionsOn = true
    /// Last night-mode setting seen from the camera phone (or set here), for when no camera is
    /// connected. While connected the camera phone's setting rules, shared by both phones.
    @AppStorage("nightMode") private var localNightMode = false
    private var nightMode: Bool { link.remoteState?.nightMode ?? localNightMode }
    /// ⋯ → Appearance, and the theme in use (the camera phone's while connected; ThemeStore.swift).
    @State private var showAppearance = false
    /// The Mac keys test runs once per launch (-diagMacKeysTest), also when its ⌘1 step opens this screen again.
    @MainActor private static var macKeysTestStarted = false
    @Environment(\.justScopeTheme) private var theme
    @ObservedObject private var themes = ThemeStore.shared
    /// Saved between launches (operator request 2026-12-10). Full screen is not: it is left
    /// whenever the camera connection changes, so the remote is never stuck without its top bar.
    /// Focus peaking on this phone's live picture, computed here from the received frames (per phone).
    @AppStorage(FocusPeaking.defaultsKey) private var peaking = false
    /// Not observed (E21, review 2026-12-27): its marks go into link.live, which only the picture's reader observes.
    @State private var remotePeaking = RemotePeaking()
    /// Redraw self-check (E21, SheetRedrawMeter): the screen is redrawn when the camera's state or this screen's own
    /// settings change, no longer with every live picture; more than 3 a second with nothing changed for 3 s is an error.
    @State private var screenRedraws = SheetRedrawMeter(name: "Remote screen", code: "REMOTE_SCREEN_REDRAWS")
    /// The loupe as chosen; the scope focus helper holds it on while it runs here (`loupe` below).
    @AppStorage("remoteLoupe") private var savedLoupe = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var scopeFocusSound = false
    @State private var scopeFocusHaptic = false
    private var localScopeFocus: ScopeFocusState? {
        let state = link.remoteState?.scopeFocus
        return link.connectedPeer != nil && state?.owner == .remote ? state : nil
    }
    private var loupe: Bool {
        get { localScopeFocus != nil || savedLoupe }
        nonmutating set { if localScopeFocus == nil { savedLoupe = newValue } }
    }
    private var loupeBinding: Binding<Bool> { Binding(get: { loupe }, set: { loupe = $0 }) }
    /// Where this remote's loupe looks (movable, 2026-12-11); saved when a move ends, sent on connect.
    @State private var loupeArea = LoupeArea(text: UserDefaults.standard.string(forKey: RemoteScreen.loupeAreaKey) ?? "")
    static let loupeAreaKey = "remoteLoupeArea"
    /// Short note on the picture (the camera phone can't move its loupe), cleared after a few seconds.
    @State private var loupeNotice: String?
    /// Press and hold on the last-photo thumbnail: its menu (LastPhotoHold.swift) opens the delete question or Share.
    @State private var confirmLastPhotoDelete = false
    @State private var lastPhotoShare: ShareImageItem?
    /// The same hold when the camera keeps no copy (Save photos on: Remote): the menu acts on this device's own copy,
    /// as on a camera phone (LastPhotoRules.remoteActsHere).
    @StateObject private var lastPhotoHere = LastPhotoHoldModel()
    @State private var showReview = false
    /// Build 6: the review module, from the photo icon next to the shutter.
    @State private var showReviewModule = false
    @State private var showSetups = false
    /// "Save photos on" (PhotoDestinationView.swift); the setting is held by the camera phone.
    @State private var showPhotoDestination = PhotoTransferService.diagOpenSheet
    /// About: version, build and build date (AppVersion.swift).
    @State private var showAbout = false
    /// ⋯ → About and diagnostics → Paired phones… (PairingViews.swift).
    @State private var showPairedPhones = false
    @ObservedObject private var transfer = PhotoTransferService.shared
    /// Full screen as chosen, saved between launches (operator, 2026-12-10).
    @AppStorage("remoteFullScreen") private var fullScreenChoice = false
    /// For the layout log: the open tab, the control panel's height and the screen.
    @AppStorage("panelTab") private var panelTab = "Focus"
    @State private var panelHeight: CGFloat = 0
    @State private var screenSize = CGSize.zero
    /// iPad sideways: the top bar's and the column badges' heights, for the room the controls column gives the panel
    /// (the More… card may take its free height). Measured from parts the card never changes: measuring the free space
    /// below the panel instead could latch an oversized card (its own height fed back into its room).
    @State private var topBarHeight: CGFloat = 0
    @State private var columnBadgesHeight: CGFloat = 0
    /// The panel's More… card is open (an overlay when stacked, in the column when wide; the picture keeps its size
    /// either way: MoreCardSizing.swift, operator 2026-12-29).
    @State private var moreCardOpen = false
    /// The live picture's size (points), for the More… card's open and close lines and its self-check.
    @State private var previewSize = CGSize.zero
    /// Full screen only while a camera is connected: without one the remote keeps its top bar,
    /// so it can never be stuck without it. The choice resumes when the camera reconnects.
    private var fullScreen: Bool { fullScreenChoice && link.connectedPeer != nil && link.remoteState != nil }
    /// This phone's own battery (the camera phone's warnings come with its state).
    @StateObject private var battery = OwnBatteryMonitor()

    var body: some View {
        let _ = screenRedraws.note("\(link.stateSerial)|\(link.connectedPeer ?? "")|\(link.hasFrame)|\(fullScreen)|\(loupe)|\(peaking)|\(exposureWarnings)|\(nightMode)")
        GeometryReader { geo in
            // iPad on its side: picture on the left, controls on the right (operator,
            // 2026-12-10: both orientations on the iPad). Upright: picture above the controls.
            // The Mac remote's window too (Mac remote, 2026-12-25: upright, it stacked a small picture above the panel).
            let wide = DeviceKind.isLargeRemote && geo.size.width > geo.size.height
            layout(wide: wide, width: geo.size.width)
                // Which layout is on screen, so a report about the iPad sideways or upright can be
                // matched to it (and the loupe's picture size with it).
                .onChange(of: wide, initial: true) { _, isWide in
                    let line = RemoteLayoutLog.flip(wide: isWide, width: geo.size.width, height: geo.size.height)
                    CaptureDiagnostics.mark(line.text, level: line.ok ? .info : .error)
                }
                .onChange(of: geo.size, initial: true) { _, size in screenSize = size }
        }
        // The keyboard never resizes this screen. Build 10 regression (iPad Air upright, 2026-12-27 00:21): a keyboard
        // (the UI test strip's field) squeezed it to 954x25 pt, which is wider than tall, so the layout flipped to wide
        // and back; the control panel was rebuilt, the More… card closed, and the Temperature slider in it was gone
        // (UR26 "slider.Temp" not found). The screen itself has no text field; sheets have their own keyboard room.
        .ignoresSafeArea(.keyboard)
    }

    @ViewBuilder
    private func layout(wide: Bool, width: CGFloat) -> some View {
        let _ = registerProbe()
        VStack(spacing: 8) {
            if !fullScreen {
                // Nothing else in this column: whatever appears here moves and resizes the photo (the transfer
                // banner did, final Build 5 device run 2026-12-15). Transfer status is in the strip below the photo.
                // The large parts are boxed (AnyView): unboxed, the camera screen's Debug build used up the main
                // thread's stack on launch (StackHeadroom.swift, 2026-12-19); this screen is built the same way.
                AnyView(topBar)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { topBarHeight = $0 }
            }
            if let state = link.remoteState, link.connectedPeer != nil {
                if wide && !fullScreen {
                    HStack(alignment: .top, spacing: 12) {
                        AnyView(picture(state))
                        VStack(spacing: 8) {
                            badges(state)
                                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { columnBadgesHeight = $0 }
                            // The More… card may take the column's free height below the panel; the picture on the
                            // left never changes (operator 2026-12-25: a tiny scrolling box on the iPad Pro).
                            AnyView(controlPanel(state, room: .column(panelRoom: columnPanelRoom, otherParts: 0)))
                            Spacer(minLength: 0)
                        }
                        .frame(width: min(480, width * 0.4))
                    }
                    .padding(.horizontal, 8)
                } else {
                    AnyView(picture(state))
                    if !fullScreen {
                        badges(state)
                            .padReadableWidth()
                        // The More… card slides up over the panel and the picture's bottom; the picture keeps its size.
                        AnyView(controlPanel(state, room: .stacked(screenHeight: screenSize.height,
                                                                   large: DeviceKind.isLargeRemote || ProcessInfo.processInfo.isiOSAppOnMac)))
                            .padding(.horizontal)
                            .padReadableWidth()
                    }
                }
            } else if link.pairingPrompt != nil {
                // Pairing: only the code and its line, so it fits a 320 x 693 pt phone (Design/Pairing.md → Screens).
                Spacer()
                RemotePairingPanel(link: link)
                Spacer()
            } else {
                Spacer()
                ProgressView()
                if let other = link.unreadablePeer {
                    // Connected, but its messages can't be read: the phones run different versions.
                    Text("Connected to \(other), but it runs a different version of justScope.\nUpdate justScope on both devices.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.themeWarning)
                        .padding(.horizontal)
                }
                if let other = link.cameraBusyWith {
                    // The camera phone takes one remote at a time and has turned this one away.
                    Text("The camera phone is connected to another remote (\(other)).\nClose justScope there, or switch it to camera, to use this \(DeviceKind.isMac ? "Mac" : DeviceKind.isPad ? "iPad" : "phone").")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.themeWarning)
                        .padding(.horizontal)
                }
                if link.unreadablePeer == nil, link.cameraBusyWith == nil, let peer = link.connectingTo {
                    // Found the camera phone and connecting: say so, with the attempt number, so a
                    // slow connection without a shared Wi-Fi network is not a silent spinner.
                    Text(link.connectAttempt > 1
                         ? "Connecting to \(peer)… attempt \(link.connectAttempt)"
                         : "Connecting to \(peer)…")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text("Without a shared Wi-Fi network this can take a few seconds.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.themeDim)
                        .padding(.horizontal)
                } else if link.unreadablePeer == nil, let code = link.lookingFailedCode {
                    // Looking for cameras could not start (Mac as-is check 2026-12-25: error -72008, a silent spinner).
                    Text("Local network access is off for justScope")
                        .font(.headline)
                        .foregroundStyle(.themeWarning)
                        .multilineTextAlignment(.center)
                    Text(DeviceKind.isMac
                         ? "Turn it on in System Settings > Privacy & Security > Local Network > justScope, then quit and reopen justScope."
                         : "Turn it on in Settings > Privacy & Security > Local Network > justScope, then reopen justScope.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.themeDim)
                        .padding(.horizontal)
                    Text("Error \(code)")
                        .font(.caption)
                        .foregroundStyle(.themeDim)
                } else if link.unreadablePeer == nil {
                    Text(DeviceKind.isMac
                         ? "Looking for an iPhone in Camera mode…\nOpen justScope on the camera iPhone and keep it close to this Mac, with Wi-Fi and Bluetooth on."
                         : DeviceKind.isPad
                         ? "Looking for a phone in Camera mode…\nOpen justScope on the camera phone and keep it close to this iPad, with Wi-Fi and Bluetooth on."
                         : "Looking for a phone in Camera mode…\nOpen justScope on the camera phone and keep both phones close, with Wi-Fi and Bluetooth on.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.themeDim)
                        .padding()
                }
                // Checking a pairing, why a camera refused, and the camera phones nearby with Pair / Connect.
                RemotePairingPanel(link: link)
                if !DeviceKind.isPad, !DeviceKind.isMac {
                    // The way out for an iPhone that opened as remote by accident: the app keeps its last role, and
                    // the only switch was deep in the ⋯ menu (operator 2026-12-27).
                    Button { switchRole(from: "waiting screen") } label: {
                        Label("Use this phone as camera instead", systemImage: "camera")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("remote.switchToCamera")
                    .padding(.top, 8)
                }
                Spacer()
            }
        }
        .padding(.bottom, fullScreen ? 0 : 8)
        .overlay(alignment: .topLeading) {
            UITestBridge(prefix: "UR", readback: link.remoteState?.controlsReadback, shown: link.remoteState,
                         extra: "screen.loupe=\(loupe);screen.loupeX=\(String(format: "%.3f", loupeArea.x));screen.loupeY=\(String(format: "%.3f", loupeArea.y));screen.fullScreen=\(fullScreen)") { id, check in
                link.send(.controlsTestStep(id: id, check: check))
            }
        }
        .background(theme.roles.background.color.ignoresSafeArea())
        .diagnosticsProgress()
        .themeColorScheme()
        .statusBarHidden()
        .nightMode(nightMode)
        // QuietSheet: this screen is drawn again with every live picture, and a .sheet here handed the open sheet a
        // new view each time (QuietSheet's comment, build 10 run 4b). .equatable(): its own body only on a change.
        .background(QuietSheet(isPresented: $showSetups, key: SheetKey(link.remoteState?.setups, SheetKey(nightMode, timerSeconds)),
                               name: "Settings sheet presentation", code: "SETTINGS_SHEET_UPDATES") {
            SetupsSheet(state: link.remoteState?.setups, nightMode: nightMode, timer: timerSeconds) { link.send(.setups($0)) }
                .equatable()
                .roomySheet()
        }.quiet())
        .onChange(of: link.remoteState?.setups?.timerLoad) { _, load in
            // A configuration loaded from this phone carries a timer: set this phone's, once per load.
            guard let load, load.id != appliedTimerLoad else { return }
            appliedTimerLoad = load.id
            let was = timerSeconds
            timerSeconds = load.seconds
            CaptureDiagnostics.mark("setups: timer \(CameraConfiguration.timerLabel(load.seconds)) set on the remote by a loaded configuration (was \(CameraConfiguration.timerLabel(was)))")
        }
        .sheet(isPresented: $showPairedPhones) {
            PairedPhonesSheet(link: link, openedFrom: DeviceKind.isMac ? "Mac remote" : DeviceKind.isPad ? "iPad remote" : "remote")
                .roomySheet()
        }
        .sheet(isPresented: $showAbout) {
            AboutView(openedFrom: DeviceKind.isMac ? "Mac remote" : DeviceKind.isPad ? "iPad remote" : "remote")
                .roomySheet()
        }
        .sheet(isPresented: $showPhotoDestination) {
            PhotoDestinationSheet(from: "remote", connected: link.connectedPeer != nil)
                // Choosing Remote/Both inside the sheet offers the explanation there.
                .sheet(isPresented: $transfer.showPhotosPrePrompt) { PhotosPrePromptView().roomySheet() }
                .roomySheet()
        }
        // At pairing, or after "Allow…" in the warning line: the explanation before the system prompt.
        .sheet(isPresented: Binding(get: { transfer.showPhotosPrePrompt && !showPhotoDestination },
                                    set: { if !$0 { transfer.showPhotosPrePrompt = false } })) {
            PhotosPrePromptView()
                .roomySheet()
        }
        .onChange(of: showSetups) { _, open in
            CaptureDiagnostics.mark("setups sheet \(open ? "opened" : "closed") (remote)")
        }
        // Peaking follows the live picture through its store (E21), not through a screen redraw per picture.
        .onChange(of: peaking) { _, on in
            CaptureDiagnostics.mark("peaking \(on ? "on" : "off") (remote\(loupe ? ", loupe" : ""))")
            if !on { remotePeaking.clear() }
            syncPeaking()
        }
        .onChange(of: nightMode) { _, _ in syncPeaking() }
        // Touches that send nothing to the camera phone still mean someone is at the remote (field log 2026-12-29: tab
        // changes and full screen did not count, the picture fell to 4 then 1 a second meanwhile).
        .onChange(of: panelTab) { _, tab in link.streamRater.noteLocalTouch("tab \(tab)") }
        .onChange(of: fullScreenChoice) { _, on in link.streamRater.noteLocalTouch("full screen \(on ? "on" : "off")") }
        .onAppear {
            if peaking { CaptureDiagnostics.mark("peaking on (remote, restored at launch)") }
            syncPeaking()
        }
        .onDisappear { screenRedraws.closed() }
        .onChange(of: link.connectedPeer) { _, peer in
            // The sheet shows the camera phone's lists; without a camera there is nothing to show.
            if peer == nil, showSetups {
                showSetups = false
                CaptureDiagnostics.mark("setups sheet closed: camera phone disconnected")
            }
        }
        .modifier(RemoteLastPhotoMenu(confirmDelete: $confirmLastPhotoDelete, shareImage: $lastPhotoShare) { sendLastPhoto($0) })
        .modifier(LastPhotoHoldMenu(model: lastPhotoHere))
        .sheet(isPresented: $showReview) {
            if let review = link.review {
                ReviewView(review: review, nightMode: nightMode)
                    .roomySheet()
            }
        }
        .fullScreenCover(isPresented: $showReviewModule) {
            ReviewRootView(device: .remote, onClose: { showReviewModule = false },
                           quickCheck: ReviewRouting.moduleOffersQuickCheck(on: .remote, hasLastPhoto: link.review != nil)
                               ? link.review.map { AnyView(ReviewView(review: $0, nightMode: nightMode)) } : nil)
        }
        // Review covers the live picture: none is asked for while it is open (battery package review 2026-12-27).
        .onChange(of: showReviewModule) { _, covered in link.streamRater.setPictureCovered(covered) }
        // The Mac's Remote menu and its keys (MacRemote.swift): Space shutter, L loupe, ←/→ fine focus, ⇧⌘F full screen,
        // Escape closes a sheet. Unavailable while a sheet is open or no camera is connected.
        .macRemoteActions(macActions)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            link.exposureAnalysisEnabled = exposureWarnings
            link.start(role: .remote)
            battery.start()
            // Siri/Shortcuts on this remote act on the camera phone through the link (AssistantControl.swift).
            AssistantBridge.shared.attachRemote(link)
            DiagnosticsSender.autoSendIfRequested { sendDiagnostics() }
            DiagnosticsSender.autoViewIfRequested { viewDiagnostics() }
            FeedbackSender.autoStartIfRequested { FeedbackSender.shared.start(from: "remote") }
            LoupeSelfTest.runIfRequested()
            if loupe { LoupeLog.toggled(true, area: loupeArea, phone: "remote, restored") }
            SetupsRemoteTest.startIfRequested(link: link)
            if SetupsDiagnostics.openOnLaunch {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { showSetups = true }
            }
            if CaptureDiagnostics.fakeRemote {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    let sampleCamera = CameraModel()
                    if SetupsTest.phase == "sample" { sampleCamera.setupsTestSample() }
                    let frame = Self.sampleFrame()
                    link.injectDiagnosticsSample(state: sampleCamera.snapshot, frame: frame, peer: "Sample camera")
                    // The sample camera carries out the commands (no capture device: its readback says
                    // "no camera"), and its new state is shown, as a camera phone's would be.
                    link.diagnosticsLoopback = { [weak link] command in
                        sampleCamera.handle(command, from: "remote (sample camera)")
                        for delay in [0.15, 0.6, 1.2] {
                            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                                link?.injectDiagnosticsSample(state: sampleCamera.snapshot, frame: frame, peer: "Sample camera")
                            }
                        }
                    }
                }
            }
        }
        .onDisappear {
            AssistantBridge.shared.detachRemote(link)
            if localScopeFocus != nil { link.send(.setScopeFocus(false)) }
            link.exposureAnalysisEnabled = false
            battery.stop()
        }
        .onChange(of: exposureWarnings) { _, on in link.exposureAnalysisEnabled = on }
        .onChange(of: driftArrow) { _, on in DriftArrowSetting.log(on, phone: "remote") }
        .onChange(of: driftArrowNoScope) { _, on in DriftArrowSetting.log(on, phone: "remote, No scope") }
        .onChange(of: levelLine) { _, on in CaptureDiagnostics.mark("level line switched \(on ? "on" : "off") (remote)") }
        .onChange(of: levelPitchOn) { _, on in LevelIndicatorSetting.logPitch(on, phone: "remote") }
        .modifier(ScopeFocusFeedback(reading: scenePhase == .active ? localScopeFocus?.reading : nil,
                                     sound: scopeFocusSound, haptic: scopeFocusHaptic))
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, localScopeFocus != nil { link.send(.setScopeFocus(false)) }
        }
        .onChange(of: scopeFocusSound) { _, on in
            CaptureDiagnostics.mark("focus helper: sound \(on ? "on" : "off") (remote)")
        }
        .onChange(of: scopeFocusHaptic) { _, on in
            CaptureDiagnostics.mark("focus helper: haptic \(on ? "on" : "off") (remote)")
        }
        .onChange(of: loupe) { _, on in
            LoupeLog.toggled(on, area: loupeArea, phone: "remote")
            sendLoupe()
            if on { noteIfCameraCannotMoveLoupe() }
        }
        .onChange(of: link.remoteState.map { $0.loupeAreaSupported == true }) { _, known in
            // The camera's first state tells whether it takes the area (nil until a state has
            // arrived): send the loupe now, once, in the form that camera reads. Sending the plain
            // on/off before the state was known showed the centre for a moment on every reconnect
            // (device test 2026-12-11, 16:21:01: centre crop, then the saved area).
            guard known != nil, link.connectedPeer != nil else { return }
            CaptureDiagnostics.mark("remote: camera phone \(cameraTakesLoupeArea ? "takes" : "does NOT take (older build)") the loupe area")
            sendLoupe()
            startControlsTestIfRequested()
            AssistantSweep.startIfRequested(phone: "remote", prefix: "AR", delay: 3)
            if cameraTakesLoupeArea {
                startLoupeScriptIfRequested()
            } else if loupe {
                noteIfCameraCannotMoveLoupe()
            }
        }
        .onChange(of: link.remoteState.flatMap { $0.isFocusLocked ? $0.lensPosition : nil }) { _, lens in
            // Asked/reached pair on this side too: "link sent setLensPosition(asked)" above, and
            // here the lens position the camera reports reaching (shown on this screen). A step that
            // did not move the lens shows as no new line (2026-12-11: focus ± did nothing).
            guard let lens else { return }
            CaptureDiagnostics.mark(String(format: "remote shows focus locked at lens %.4f (as the camera reports it)", lens))
        }
        .onChange(of: link.remoteState?.nightMode) { _, on in
            if let on { localNightMode = on }
        }
        // The remote follows the connected camera phone's theme (Design/Themes.md); its own again when disconnected.
        .onChange(of: link.connectedPeer == nil ? nil : link.remoteState?.theme, initial: true) { _, t in
            themes.follow(t)
        }
        // QuietSheet: not updated with every live picture (QuietSheet's comment). .equatable(): AppearanceSheet's comment.
        .background(QuietSheet(isPresented: $showAppearance, key: nightMode,
                               name: "Appearance sheet presentation", code: "APPEARANCE_SHEET_UPDATES") {
            AppearanceSheet(night: nightMode, phone: "remote") { t in chooseTheme(t) }
                .equatable()
                .roomySheet()
        }.quiet())
        .onChange(of: link.remoteState != nil && link.connectedPeer != nil) { _, ready in
            if ready, !Self.macKeysTestStarted {
                Self.macKeysTestStarted = true
                runMacKeysTestIfRequested()
            }
        }
        .onChange(of: link.connectedPeer) { _, peer in
            // A fresh connection starts without loupe on the camera side, so this remote's saved
            // choice is sent once the camera's state has said which form it reads (handler above).
            // Only if that state is already here is it sent now. Enhanced/Original is the camera
            // phone's, shared by both.
            if peer != nil, link.remoteState != nil {
                sendLoupe()
            }
        }
    }

    /// iPad sideways: the height the panel may take in the controls column: the screen less the top bar, the badges,
    /// the spacing (8 pt between each part) and the bottom padding (8 pt).
    private var columnPanelRoom: CGFloat {
        guard screenSize.height > 0, columnBadgesHeight > 0 else { return 0 }
        return screenSize.height - (fullScreen ? 0 : topBarHeight + 8) - 8 - columnBadgesHeight - 8 - 8
    }

    private func controlPanel(_ state: RemoteState, room: MoreCardSizing.Room) -> some View {
        ControlPanel(state: state, send: { link.send($0) }, timerSeconds: $timerSeconds,
                     reviewThumbnail: link.review?.overview,
                     onShowReview: { openPhotoIcon() },
                     onOpenReview: iconAction == .module ? { openPhotoIcon() } : nil,
                     lastPhotoMenu: link.connectedPeer != nil ? { done in lastPhotoMenu(done) } : nil,
                     scopeFocusOwner: .remote, scopeFocusSound: $scopeFocusSound, scopeFocusHaptic: $scopeFocusHaptic,
                     // Hold the shutter: the camera phone's preset list (PresetHold.swift), loaded there.
                     presetPhone: link.connectedPeer != nil ? "remote" : nil, onAllSettings: { showSetups = true },
                     moreRoom: room, previewSize: previewSize)
        .overlay(alignment: .top) {
            // Waits while Settings or the More… card is open (TransferReminder).
            TransferReminder(heldBy: showSetups ? "Settings" : moreCardOpen ? "More… card" : nil) { showPhotoDestination = true }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { panelHeight = $0 }
        .onPreferenceChange(MoreCardOpenKey.self) { moreCardOpen = $0 }
    }

    /// What the photo icon next to the shutter does here (ReviewRouting.swift; the setting is the camera phone's).
    private var iconAction: ReviewRouting.IconAction {
        let s = transfer.status.settings
        return ReviewRouting.iconAction(on: .remote, savesOnCamera: s.savesOnCamera, savesOnRemote: s.sendsToRemote(.photo),
                                        hasLastPhoto: link.review != nil)
    }

    private func openPhotoIcon() {
        let action = iconAction
        CaptureDiagnostics.mark("review: photo icon on the remote: \(action), Save photos on \(transfer.status.settings.destination.rawValue)")
        switch action {
        case .module: showReviewModule = true
        case .quickCheck: showReview = true
        case .hidden: break
        }
    }

    /// For the always-on layout log (RemotePreview logs one line when any part changes).
    private var layoutContext: [String] {
        ["tab \(panelTab)", "full screen \(fullScreen ? "on" : "off")",
         String(format: "screen %.0fx%.0f", screenSize.width, screenSize.height),
         fullScreen ? "panel none" : String(format: "panel %.0f", panelHeight),
         "more \(moreCardOpen && !fullScreen ? "on" : "off")"]
    }

    /// The live picture with its overlays (status, messages, countdown, histogram, full-screen controls).
    private func picture(_ state: RemoteState) -> some View {
        VStack(spacing: 0) {
            pictureWithOverlays(state)
                // For the More… card's open and close lines: the picture must keep this size (operator 2026-12-29).
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { previewSize = $0 }
                // The scope focus helper's strip lies over the bottom of the photo, like the focus aid's reading: as a
                // row of its own it shrank and moved the photo whenever the helper started (device suite 2026-12-16,
                // iPad 628x838 -> 606x808; the layout check fails a photo that moves).
                .overlay(alignment: .bottom) {
                    if let localScopeFocus {
                        ScopeFocusStrip(state: localScopeFocus,
                                        done: fullScreen || panelTab != "Focus" ? { link.send(.setScopeFocus(false)) } : nil)
                            .background(.themeChip)
                            .padding(.bottom, fullScreen ? 96 : 0)
                            .photoOverlay("focus helper", userOpened: true)
                    }
                }
            // Status, warnings, the Enhanced button and messages: below the photo, never on it
            // (operator 2026-12-11 23:34–23:36). In full screen there is no room: see the overlays.
            if !fullScreen {
                PhotoInfoStrip(state: state,
                               onToggleEnhanced: toggleEnhanced,
                               onDismissWarning: { link.send(.dismissWarning($0)) },
                               ownWarnings: battery.warning.map { [$0] } ?? [],
                               onBrightOff: { link.send(.setViewBoost(0)) },
                               onFocusInfinity: { link.send(.focusAtInfinity) },
                               text: loupeNotice ?? state.message ?? (state.countdown == nil ? progressText(state) : nil),
                               transfer: link.connectedPeer != nil ? transfer.stripLine : nil,
                               onTransfer: { showPhotoDestination = true })
            }
        }
    }

    private func toggleEnhanced() {
        guard let state = link.remoteState, !state.viewEnhancementPaused, state.fieldPowerSaver != true else { return }
        link.send(.setPreviewEnhanced(!state.viewEnhanced))
    }

    /// Focus peaking on the remote: the live picture's store hands each picture to it while it is on (main).
    private func syncPeaking() {
        let rim = nightMode
        link.live.peaking = peaking ? { [remotePeaking] picture in remotePeaking.frame(picture, rim: rim) } : nil
        remotePeaking.onMarks = { [weak live = link.live] marks in live?.setPeakMarks(marks) }
        // Peaking shown: someone is focusing, so the full live rate however long since a touch (feat/focusstreamrate).
        link.streamRater.setPeakingShown(peaking)
    }

    /// Use the camera's grid readings. Older peers can still use the remote's optional histogram.
    private func remoteTipInputs(_ s: RemoteState, exposure: ExposureAnalysis?) -> TipInputs {
        TipInputs(singleMode: s.captureMode == .single, videoMode: s.captureMode == .video, mounting: s.mounting == true,
                  // The camera phone may turn its own screen off while the remote stays lit.
                  // The person looking at this remote still needs its tips.
                  screenDark: false, busy: s.isCapturing || s.isRepeating || s.isRecording,
                  autoExposure: !s.isManualExposure, iso: s.iso,
                  meanBrightness: s.tipMean ?? exposure.flatMap { Tips.meanBrightness(histogram: $0.histogram) },
                  clippedFraction: s.tipClipped ?? exposure.map { Double($0.clippedFraction) },
                  shaking: s.shake == .shaking)
    }

    /// The Photo / Video switch is not shown over the picture now (full screen, loupe, mounting, the focus helper).
    private func photoVideoSwitchHidden(_ state: RemoteState) -> Bool {
        fullScreen || loupe || state.mounting == true || state.scopeFocus != nil
    }

    private func pictureWithOverlays(_ state: RemoteState) -> some View {
        // Only this reader follows the live picture (E21): a new picture redraws the picture and its marks, not the screen.
        LiveFrameReader(store: link.live) { image, exposure in
        RemotePreview(image: image, showGrid: showGrid, loupeArea: loupe ? shownLoupeArea : nil,
                      savedLoupeArea: loupeArea,
                      clipMask: exposureWarnings ? exposure?.clipMask : nil,
                      peakMarks: peaking ? link.live.peakMarks : nil,
                      bottomInset: fullScreen ? 96 : 8,
                      onMoveLoupe: moveLoupe(by:),
                      onLoupeDragEnded: { loupeMoveEnded(how: "moved") },
                      onCentreLoupe: centreLoupe,
                      onTap: pictureTap,
                      onHold: link.connectedPeer != nil ? pictureHold : nil,
                      aeafLabel: link.remoteState?.aeafLock.flatMap(HoldLockPlan.init(rawValue:))?.label,
                      driftArrow: driftArrowOn.wrappedValue ? state.driftArrow : nil,
                      photoVideoSwitchShown: link.connectedPeer != nil && state.videoSettings != nil && !photoVideoSwitchHidden(state),
                      tipInputs: link.connectedPeer != nil ? remoteTipInputs(state, exposure: exposure) : nil,
                      histogramHeight: exposureWarnings && exposure != nil ? histogramHeight : 0,
                      levelShown: levelLine && !loupe,
                      layoutContext: layoutContext,
                      // Photos' aspect ratio, or in Video mode the 16:9 video's part (Design/Video-Settings.md).
                      aspectCrop: link.connectedPeer != nil && !loupe ? (state.aspectCrop ?? state.videoCrop) : nil,
                      suggestion: link.connectedPeer != nil && suggestionsOn ? state.suggestion : nil,
                      onSuggestion: { chip, answer in link.send(.suggestion(kind: chip.kind.rawValue, answer: answer.rawValue)) },
                      // No scope: the picture upright for the camera phone's hold (Design/Phone-Hold.md item 7).
                      pictureTurn: link.connectedPeer != nil ? PhoneHold.pictureTurn(hold: state.hold) : 0)
            // No scope's level line (E23 Q4), from the camera phone's tilt; this device's own switch; not over the loupe.
            // Turned with the picture when the camera phone is held sideways (the line follows the scene's horizon).
            .overlay {
                if levelLine && !loupe {
                    let turn = link.connectedPeer != nil ? PhoneHold.pictureTurn(hold: state.hold) : 0
                    // The tilt reading steps aside while a suggestion chip shows here (as on the camera phone).
                    let chipShown = link.connectedPeer != nil && suggestionsOn && state.suggestion != nil
                    LevelIndicator(roll: state.levelTilt.map { $0 - Double(turn) }, pitch: levelPitchOn && !chipShown ? state.levelPitch : nil,
                                   calibrated: state.levelPitchCalibrated == true)
                }
            }
        }
        // J18 (LiveComposite.swift): the camera phone's run building up; the picture is then that result. Stop and keep
        // ends the run there and saves what has built up.
        .overlay(alignment: .top) {
            if link.connectedPeer != nil, let composite = state.liveComposite {
                LiveCompositeBadge(state: composite, started: nil) { link.send(.stopAndKeep) }
                    .photoOverlay("live composite", userOpened: true)
                    .padding(.top, fullScreen ? 28 : 12)
            }
        }
        // The quick scope level calibration's countdown here (⋯ "Calibrate scope level"); at its end the camera phone
        // calibrates from its last second of readings (the existing calibrateAim command, no bearing, elevation 0).
        .overlay(alignment: .top) {
            if calibratingScopeLevel {
                ScopeLevelCalibrationOverlay(phone: "remote",
                                             finish: {
                                                 calibratingScopeLevel = false
                                                 CaptureDiagnostics.mark("scope level calibration: countdown done, calibrateAim (level) sent to the camera phone (remote)")
                                                 link.send(.setups(.calibrateAim(bearingDeg: nil, elevationDeg: 0)))
                                             },
                                             cancel: { calibratingScopeLevel = false })
                    .padding(.top, 60)
            }
        }
        // Photo / Video switch (Design/Video-Settings.md): bottom left of the picture, as on the camera phone; outside the
        // live-picture reader, so it is not redrawn with every picture.
        .overlay {
            GeometryReader { geo in
                let rect = LoupeView.pictureRect(in: geo.size)
                if link.connectedPeer != nil,
                   let place = PhotoVideoSwitch.place(state, pictureRect: rect, hidden: photoVideoSwitchHidden(state), phone: "remote") {
                    PhotoVideoSwitch(state: state, phone: "remote", placement: place.placement) { link.send($0) }
                        .position(place.centre)
                }
            }
        }
        // Out-of-focus warning (FocusWarningView.swift, operator 2027-01-01): the camera phone's, top middle of the
        // picture, large; a tap hides it on both (the camera phone decides). One haptic here when it appears.
        .overlay {
            GeometryReader { geo in
                FocusWarningOverlay(warning: link.connectedPeer != nil ? state.focusWarning : nil,
                                    pictureRect: LoupeView.pictureRect(in: geo.size),
                                    topInset: fullScreen ? 40 : 8, phone: "remote", haptic: true,
                                    onTap: { link.send(.dismissFocusWarning) })
            }
        }
        // Two fingers zoom, three focus (PinchGestures.swift), sent to the camera phone like the sliders.
        .background(PinchControls(phone: "remote", current: { link.remoteState }, send: { link.send($0) }))
        // Full screen: one finger up/down for exposure, sideways for shutter speed (FullScreenGestures.swift).
        .fullScreenExposureGestures(phone: "remote", enabled: fullScreen && state.mounting != true,
                                    loupeOn: loupe, current: { link.remoteState }, send: { link.send($0) })
        // Light remote while focusing: once per session, follow the focus number or the camera phone (feat/lightremotehint).
        .lightRemoteHint(light: LightRemote.isOn, connected: link.connectedPeer != nil, peaking: peaking, loupe: loupe,
                         focusHelper: state.scopeFocus != nil)
        .overlay(alignment: .top) {
            // Full screen only: one line, small, at the top edge (the camera's messages last 2 s).
            if fullScreen, let text = loupeNotice ?? state.message {
                // Already in a phone's language (the camera phone's messages; the loupe notice below).
                Text(verbatim: text)
                    .font(.caption)
                    .lineLimit(1)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .foregroundStyle(.themeText)
                    .background(.themeChip, in: Capsule())
                    .padding(.top, 6)
                    .allowsHitTesting(false)
                    .photoOverlay("message")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            // Focus aid (build 5): the camera phone measures this remote's loupe area; tap to start the best again.
            if loupe, let reading = state.focusReading {
                FocusAidBadge(reading: reading) { link.send(.resetFocusBest) }
                    .padding(.trailing, 8)
                    .padding(.bottom, (fullScreen ? 96 : 8) + 34)
                    .photoOverlay("focus aid", userOpened: true)
            }
        }
        .overlay {
            if let n = state.countdown {
                Text("\(n)")
                    .font(.system(size: 100, weight: .bold, design: .rounded))
                    .foregroundStyle(.themeText.opacity(0.85))
                    .allowsHitTesting(false)
                    .photoOverlay("countdown", userOpened: true)
            } else if fullScreen, let status = progressText(state) {
                Text(verbatim: status)
                    .font(.caption)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .foregroundStyle(.themeText)
                    .background(.themeChip, in: Capsule())
                    // Measured as the capsule itself, before the full-height frame (as on the camera phone).
                    .photoOverlay("progress")
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 30)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topLeading) {
            if fullScreen {
                PictureStatusRow(state: state,
                                 onToggleEnhanced: toggleEnhanced,
                                 onDismissWarning: { link.send(.dismissWarning($0)) },
                                 ownWarnings: battery.warning.map { [$0] } ?? [],
                                 overPhoto: true,
                                 onBrightOff: { link.send(.setViewBoost(0)) },
                                 onFocusInfinity: { link.send(.focusAtInfinity) })
                    .padding(6)
            }
        }
        .overlay(alignment: .topTrailing) {
            if exposureWarnings {
                LiveFrameReader(store: link.live) { _, exposure in
                    if let analysis = exposure {
                        HistogramView(analysis: analysis)
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { histogramHeight = $0 }
                            .padding(8)
                            .allowsHitTesting(false)
                            .photoOverlay("histogram", userOpened: true)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if fullScreen {
                FullScreenControls(state: state, loupe: loupeBinding, peaking: $peaking,
                                   onShutter: { link.send(state.shutterCommand(delay: timerSeconds)) },
                                   onExit: { fullScreenChoice = false },
                                   onToggleEnhanced: toggleEnhanced,
                                   presets: link.connectedPeer == nil ? nil : state.setups.map { setups in
                                       ShutterPresets(setups: setups, phone: "remote",
                                                      load: { link.send(.setups(.loadConfiguration(name: $0))) },
                                                      allSettings: { showSetups = true })
                                   })
                    .photoOverlay("full-screen buttons", userOpened: true)
            }
        }
    }

    /// A tap on the live picture (0...1 of the picture): focus there, or through the loupe.
    private func pictureTap(_ p: CGPoint) {
        guard loupe else { return link.send(.focusAt(x: p.x, y: p.y)) }
        _ = loupeFocusTap(p)
    }

    /// All-controls device test (diagnostics only): the screen's own gestures and the loupe area.
    private func registerProbe() {
        guard ControlProbe.active else { return }
        ControlProbe.handler("Picture tap", pictureTap)
        // With the loupe on, the picture's tap is the loupe's (a point of the magnified area).
        ControlProbe.handler("Loupe tap", pictureTap)
        ControlProbe.handler("Loupe drag") { (f: CGSize) in moveLoupe(by: f) }
        _ = ControlProbe.action("Loupe drag end") { loupeMoveEnded(how: "moved") }
        _ = ControlProbe.action("Loupe double-tap", centreLoupe)
        _ = ControlProbe.binding("Loupe area", Binding(get: { loupeArea }, set: { loupeArea = $0 }))
        _ = ControlProbe.binding("Loupe on", Binding(get: { loupe }, set: { loupe = $0 }))
        // Full screen in and out, as its buttons set it (layout test).
        _ = ControlProbe.binding("Full screen", Binding(get: { fullScreenChoice }, set: { fullScreenChoice = $0 }))
    }

    /// Diagnostics: the all-controls test driven from this remote (-diagRemoteControlsTest YES).
    private func startControlsTestIfRequested() {
        guard ControlsTest.remoteRequested else { return }
        CaptureDiagnostics.mark("controls test (remote): starts in 3 s")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            ControlsTest.startIfRequested(.init(
                phone: "remote", prefix: "R",
                shown: { link.remoteState },
                mark: { id, check in link.send(.controlsTestStep(id: id, check: check)) },
                readback: { link.remoteState?.controlsReadback },
                send: { link.send($0) },
                // Read through what the screen registered while drawing: a copy of this view
                // read here showed the loupe off while it was on (device test 18:43, R70).
                loupeOn: { ControlProbe.entries["Loupe on"]?.get?() as? Bool ?? false },
                loupeArea: { ControlProbe.entries["Loupe area"]?.get?() as? LoupeArea ?? .centre },
                streamedLoupe: cameraTakesLoupeArea,
                savedKeys: ["panelTab", "colourView", "remoteTimerSeconds", "remoteLoupe", Self.loupeAreaKey, "nightMode"]),
                requested: true)
        }
    }

    /// One row when it fits; on a narrow phone the Setups button (current framing) gets its own
    /// row below, as on the camera phone.
    /// The Scope / No scope switch (E23, ScopeModeSwitch.swift), mirroring the camera phone's mode; shown only when the
    /// camera phone has modes (an older one sends no scopeMode). Two parts on the iPad and the Mac, one button on a phone.
    @ViewBuilder
    private func modeSwitch(_ style: ScopeModeSwitch.Style) -> some View {
        if let raw = link.remoteState?.scopeMode, link.connectedPeer != nil {
            ScopeModeSwitch(mode: ScopeMode.from(raw), style: style, phone: "remote") { next in
                link.send(.setScopeMode(next.rawValue))
            }
        }
    }

    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            topBarRow(withSetups: true, mode: .segmented)
            // Both parts as icons, the one on outlined (operator 2026-12-30), before the one-button forms.
            topBarRow(withSetups: true, mode: .pair)
            topBarRow(withSetups: true, mode: .compact)
            // A phone where the short name does not fit: the icon alone keeps the bar one row.
            topBarRow(withSetups: true, mode: .icon)
            VStack(alignment: .leading, spacing: 4) {
                topBarRow(withSetups: false, mode: nil)
                HStack(spacing: 8) {
                    modeSwitch(.pair)
                    setupsButton(maxWidth: link.remoteState?.scopeMode == nil ? 280 : 180)
                    Spacer(minLength: 4)
                    batteryRings
                }
                .padding(.horizontal)
            }
        }
        .padding(.top, 6)
    }

    /// The Scope phone and Remote battery rings (RemoteBatteryRings.swift, E5): on the one-row bar beside Settings, on
    /// a narrow phone in the second row with it. Always shown (a dash when unavailable), so the bar never changes height.
    private var batteryRings: some View {
        RemoteBatteryRings(link: link, own: battery.reading)
    }

    private func setupsButton(maxWidth: CGFloat) -> some View {
        SetupsButton(state: link.remoteState?.setups, maxWidth: maxWidth, timer: timerSeconds,
                     action: ControlProbe.action("Setups", enabled: link.connectedPeer != nil && link.remoteState != nil) { showSetups = true },
                     load: link.connectedPeer == nil ? nil : { link.send(.setups(.loadConfiguration(name: $0))) }, phone: "remote",
                     pin: link.connectedPeer == nil ? nil : { link.send(.setups(.pinConfiguration(name: $0, pinned: $1))) })
            .equatable()
            .disabled(link.connectedPeer == nil || link.remoteState == nil)
            // Hold: the full Settings list (Design/Press-And-Hold.md).
            .holdAction(.settings, name: "All settings", enabled: link.connectedPeer != nil && link.remoteState != nil) {
                HoldCenter.log(.settings, "full Settings list opened (remote)")
                showSetups = true
            }
    }

    private func topBarRow(withSetups: Bool, mode: ScopeModeSwitch.Style?) -> some View {
        let _ = StackHeadroom.note("remote top bar")
        return HStack(spacing: 8) {
            if let mode { modeSwitch(mode) }
            if let peer = link.connectedPeer {
                // Which camera this remote drives, by model (a simulator says so).
                Label("Camera: \(peer)", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(peer.hasPrefix("Simulator") ? .themeWarning : .themeOn)
                    // The device tests check that the remote drives the bench's own camera phone (iPad Air run
                    // 2026-12-26: it joined another worker's iPhone 13 in camera mode, and took a photo on it).
                    .accessibilityIdentifier("remote.camera")
            } else {
                Text("justScope Remote").font(.headline)
            }
            Spacer(minLength: 4)
            if withSetups {
                batteryRings
                setupsButton(maxWidth: DeviceKind.isLargeRemote ? 260 : 120)
            }
            FullScreenButton { fullScreenChoice = true }
                .disabled(link.connectedPeer == nil)
            Button(action: ControlProbe.action("Loupe", enabled: link.connectedPeer != nil) { loupe.toggle() }) {
                Image(systemName: loupe ? "plus.magnifyingglass" : "magnifyingglass")
            }
            .buttonStyle(.bordered)
            .nightAwareTint(role: loupe ? .on : nil)
            .disabled(link.connectedPeer == nil)
            .accessibilityLabel("Loupe")
            .accessibilityIdentifier("loupe")
            .disabled(localScopeFocus != nil)
            // Made here, outside the menu, so the controls test finds them without opening it.
            let night = ControlProbe.binding("Night mode", Binding(get: { nightMode }, set: { on in
                localNightMode = on
                link.send(.setNightMode(on))
            }))
            let screenOff = link.remoteState.map { state in
                ControlProbe.binding("Screen off", enabled: link.connectedPeer != nil,
                                     Binding(get: { state.screenDark }, set: { link.send(.setScreenDark($0)) }))
            }
            let bright = link.remoteState?.viewBoost.map { stops in
                ControlProbe.binding("Bright view", enabled: link.connectedPeer != nil,
                                     Binding(get: { stops }, set: { link.send(.setViewBoost($0)) }))
            }
            let powerSaver = link.remoteState?.fieldPowerSaver.map { on in
                ControlProbe.binding("Field power saver", enabled: link.connectedPeer != nil,
                                     Binding(get: { on }, set: { link.send(.setFieldPowerSaver($0)) }))
            }
            let savesPower = link.remoteState?.fieldPowerSaver == true
            // A camera on build 11 or later sends its setting (Off / Automatic / Always on); an older one only its
            // "Auto power saver at" level.
            let powerMode = link.remoteState?.fieldPowerMode.flatMap(FieldPowerMode.init(rawValue:)).map { mode in
                Binding(get: { mode.tag }, set: { FieldPowerMode(tag: $0).map { link.send(.setFieldPowerMode($0.rawValue)) } })
            }
            let powerThreshold = link.remoteState?.fieldPowerThreshold.map { threshold in
                Binding(get: { threshold }, set: { link.send(.setFieldPowerThreshold($0)) })
            }
            // ⋯: a tap opens the menu, a hold switches Night on both phones only (HoldMenuButton.swift; SwiftUI's Menu
            // opened on touch-down, so a hold opened it too). Rows built when it opens (StableMenu.swift's reason).
            let connected = link.connectedPeer != nil
            HoldMenuButton(look: .symbol("ellipsis.circle"), identifier: "menu", label: String(localized: "More"),
                           hold: .more, holdName: String(localized: "Night on or off"), menuOnTap: true,
                           onHold: { toggleNightByHold() },
                           rows: { done in
                               // As on the camera phone: seven rows at most, two of them submenus (MenuGroups).
                               // Scope only, first (operator 2026-12-30), and only from a camera phone that takes the
                               // calibrateAim command (its Setups state has aimCalibrated).
                               var rows: [HoldMenuItem] = []
                               if connected, ScopeLevelCalibration.offered(isScope: link.remoteState?.shownScopeMode == .scope),
                                  link.remoteState?.setups?.aimCalibrated != nil {
                                   rows.append(ScopeLevelCalibrationRow.menuRow {
                                       CaptureDiagnostics.mark(ScopeLevelCalibration.startedLogText(source: "the ⋯ menu (remote)"))
                                       calibratingScopeLevel = true
                                   })
                               }
                               rows += [
                                   .toggle(String(localized: "Grid"), isOn: $showGrid),
                                   .toggle(String(localized: "Exposure warnings"), isOn: $exposureWarnings),
                                   // Night is a theme now (Design/Themes.md); this switch is its shortcut.
                                   .toggle(String(localized: "Night mode (red)"), isOn: night),
                                   .action(String(localized: "Appearance…"), image: "paintpalette", id: "menu.appearance") { showAppearance = true },
                               ]
                               var screen: [HoldMenuItem] = []
                               if let screenOff, connected {
                                   screen.append(.toggle(String(localized: "Camera phone screen off"), isOn: screenOff, disabled: savesPower))
                               }
                               if let powerSaver, connected { screen.append(.toggle(String(localized: "Field power saver"), isOn: powerSaver)) }
                               if let powerMode, connected {
                                   screen.append(FieldPowerModePicker.menuRow(mode: powerMode,
                                                                              threshold: link.remoteState?.fieldPowerThreshold.flatMap { $0 > 0 ? $0 : nil }
                                                                                  ?? PowerSaverPolicy.automaticThreshold))
                               } else if let powerThreshold, connected {
                                   screen.append(FieldPowerThresholdPicker.menuRow(percent: powerThreshold))
                               }
                               if let bright, connected, !savesPower { screen.append(BrightViewPicker.menuRow(stops: bright)) }
                               // What is drawn on the picture, one row deeper (MenuGroups.pictureAids), as on the camera phone.
                               var aids: [HoldMenuItem] = []
                               if connected, link.remoteState?.driftArrowSupported == true {
                                   aids.append(DriftArrowSetting.menuRow(isOn: driftArrowOn))
                                   // Where the exposure warnings start marking (Design/Zebras-And-Blinkies.md).
                                   aids.append(ZebraLevelSetting.menuRow(level: Binding(get: { zebraLevel }, set: { l in
                                       zebraLevel = l
                                       CaptureDiagnostics.mark("zebras: level \(l) % (marked from \(ZebraLevel.threshold(l)) of 255) (asked by ⋯ menu (remote)) [ZEBRA]")
                                   })))
                               }
                               // Both modes (operator 2026-12-30); a camera phone before that sends no tilt in Scope, so no switch for nothing.
                               if connected, link.remoteState?.shownScopeMode == .noScope || link.remoteState?.levelTilt != nil {
                                   aids.append(LevelIndicatorSetting.menuRow(isOn: $levelLine))
                                   if link.remoteState?.levelPitch != nil || !levelPitchOn {
                                       aids.append(LevelIndicatorSetting.pitchRow(isOn: $levelPitchOn, levelLine: levelLine))
                                   }
                               }
                               if connected { aids.append(TipsSetting.menuRow(isOn: $tipsOn)) }
                               // Smart suggestions (E29): this remote's switch only hides the camera phone's chip here;
                               // with the other picture aids.
                               if connected {
                                   aids.append(SuggestionsSetting.menuRow(isOn: Binding(get: { suggestionsOn }, set: { on in
                                       suggestionsOn = on
                                       CaptureDiagnostics.mark("smart suggestions switched \(on ? "on" : "off") (remote; hides or shows the camera phone's chip here)")
                                   })))
                               }
                               if !aids.isEmpty { screen.append(.submenu(MenuGroups.pictureAids, image: "square.on.square.dashed", aids)) }
                               // Older phones as the remote (E6): fewer live pictures, less work on both phones.
                               screen.append(.toggle(String(localized: "Light remote (older phones)",
                                                            comment: "Remote ⋯ menu, Screen and power: fewer live pictures a second for an older remote phone"),
                                                     isOn: Binding(get: { LightRemote.isOn }, set: { LightRemote.set($0) })))
                               // Operator 2026-12-30: the live-picture slowdown can be turned off (always the full rate).
                               screen.append(.toggle(String(localized: "Save battery: slower live picture when idle",
                                                            comment: "Remote ⋯ menu, Screen and power: on (default), the remote asks for fewer live pictures while nobody uses it and the picture is still; off, always the full rate"),
                                                     isOn: Binding(get: { IdleSlowdown.isOn },
                                                                   set: { IdleSlowdown.set($0); link.streamRater.idleSlowdownChanged() })))
                               if !screen.isEmpty { rows.append(.submenu(MenuGroups.screenAndPower, image: "battery.75percent", screen)) }
                               if screenOff != nil, connected {
                                   rows.append(.action(String(localized: "Save photos on: \(String(localized: transfer.status.settings.destination.shownName))"),
                                                       image: "square.and.arrow.down.on.square") { showPhotoDestination = true })
                               }
                               let keptLogs = DiagnosticsLog.shared.keptCount
                               var about: [HoldMenuItem] = [
                                   .action(String(localized: "About justScope"), image: "info.circle") { showAbout = true },
                                   .action(String(localized: "Send diagnostics"), image: "stethoscope") { sendDiagnostics() },
                               ]
                               // Kept problem logs (KeptLogs.swift), as on the camera phone.
                               if keptLogs > 0 {
                                   about.append(.action(String(localized: "Problem logs kept (\(keptLogs)) – send or delete"),
                                                        image: "exclamationmark.triangle", id: "menu.keptLogs") { showKeptLogs() })
                               }
                               about += [
                                   .action(String(localized: "Send feedback"), image: "envelope") { FeedbackSender.shared.start(from: "remote") },
                                   .action(String(localized: "View the log"), image: "doc.text.magnifyingglass") { viewDiagnostics() },
                                   .action(String(localized: "Paired phones…"), image: "lock.shield", id: "menu.pairedPhones") { showPairedPhones = true },
                               ]
                               // An iPad is the remote only; a Mac switches to Review (MacRemote.swift), never to its
                               // camera: on the Mac that row stays on the top level (its window has room).
                               if DeviceKind.isMac {
                                   rows.append(.action(String(localized: "Review and edit photos"), image: "photo.on.rectangle.angled",
                                                       id: "menu.macReview") { switchToCamera() })
                               } else if !DeviceKind.isPad {
                                   // On the top level, not inside About and diagnostics (operator 2026-12-27: an iPhone
                                   // left as remote "seems unable to change that").
                                   rows.append(.action(String(localized: "Use this phone as camera"), image: "camera",
                                                       id: "menu.switchRole") { switchRole(from: "⋯ menu") })
                               }
                               rows.append(.submenu(MenuGroups.aboutAndDiagnostics, image: keptLogs > 0 ? "exclamationmark.triangle" : "info.circle", about))
                               done(rows)
                           },
                           log: { CaptureDiagnostics.mark("⋯ \($0) (remote)") })
                .fixedSize()
        }
        .padding(.horizontal)
        .holdHints([.livePicture, .settings, .more, .lastPhoto])
    }

    /// This iPhone becomes the camera phone (remembered as its role), logged with where it was asked from.
    private func switchRole(from source: String) {
        CaptureDiagnostics.mark("role: remote → camera (\(source)\(link.connectedPeer == nil ? ", not connected" : ", was connected"))")
        switchToCamera()
    }

    /// Any sheet or cover open on this screen (the Mac menu's keys then wait, except Escape).
    private var anySheetOpen: Bool {
        showSetups || showAbout || showPairedPhones || showPhotoDestination || showReview || showReviewModule || showAppearance
            || transfer.showPhotosPrePrompt
    }

    /// The Mac's Remote menu actions (nil disables an item). Each key press is logged by the menu with its action;
    /// what it does is logged here with the values sent.
    private var macActions: MacRemoteActions {
        guard DeviceKind.isMac else { return MacRemoteActions() }
        var a = MacRemoteActions()
        a.loupeOn = loupe
        a.fullScreenOn = fullScreenChoice
        if anySheetOpen {
            a.closeSheet = { closeAllSheets(from: "Escape") }
            return a
        }
        guard link.connectedPeer != nil, let state = link.remoteState else { return a }
        a.shutter = {
            let command = state.shutterCommand(delay: timerSeconds)
            CaptureDiagnostics.mark("Mac key: shutter (Space) → \(command), timer \(timerSeconds) s")
            link.send(command)
        }
        if localScopeFocus == nil { a.loupe = { loupe.toggle() } }
        a.focusCloser = { macNudgeFocus(-1) }
        a.focusFarther = { macNudgeFocus(1) }
        a.fullScreen = {
            fullScreenChoice.toggle()
            CaptureDiagnostics.mark("Mac key: full-screen picture \(fullScreenChoice ? "on" : "off") (⇧⌘F)")
        }
        return a
    }

    /// Mac test (-diagCapture YES -diagMacKeysTest YES): once connected, presses each Remote-menu key in turn through the
    /// same actions the menu calls (keys cannot be typed into a locked Mac), logging each with whether it was available:
    /// L, → → ←, L, ⇧⌘F twice, Escape on the About sheet, Space (one photo), then ⌘2 Review and ⌘1 Remote.
    private func runMacKeysTestIfRequested() {
        guard DeviceKind.isMac, CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagMacKeysTest") else { return }
        let steps: [(String, (MacRemoteActions) -> (() -> Void)?)] = [
            ("L (loupe on)", { $0.loupe }), ("→ (focus farther)", { $0.focusFarther }), ("→ (focus farther)", { $0.focusFarther }),
            ("← (focus closer)", { $0.focusCloser }), ("L (loupe off)", { $0.loupe }), ("⇧⌘F (full screen on)", { $0.fullScreen }),
            ("⇧⌘F (full screen off)", { $0.fullScreen }), ("About sheet opened by the test", { _ in { showAbout = true } }),
            ("Escape (close sheet)", { $0.closeSheet }), ("Space (shutter)", { $0.shutter }),
            // View › Review then Remote (⌘2, ⌘1): the link stops in Review and the remote reconnects.
            ("⌘2 (Review)", { _ in { MacMode.shared.choose(.review, from: "the View menu (keys test)") } }),
            ("⌘1 (Remote)", { _ in { MacMode.shared.choose(.remote, from: "the View menu (keys test)") } }),
        ]
        CaptureDiagnostics.mark("Mac keys test: starts in 4 s (\(steps.count) steps)")
        for (i, step) in steps.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4 + Double(i) * 2.5) {
                if let action = step.1(macActions) {
                    CaptureDiagnostics.mark("Mac keys test: step \(i + 1) \(step.0)")
                    action()
                } else {
                    CaptureDiagnostics.mark("Mac keys test FAILED: step \(i + 1) \(step.0) not available (connected \(link.connectedPeer != nil), sheet open \(anySheetOpen))", level: .error)
                }
                if i == steps.count - 1 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        CaptureDiagnostics.mark("Mac keys test: done (loupe \(loupe ? "on" : "off"), full screen \(fullScreenChoice ? "on" : "off"), sheet open \(anySheetOpen))")
                    }
                }
            }
        }
    }

    /// ← / →: one lens position closer or farther (the control panel's −/+ rule, MacRemoteRules.swift FocusNudge).
    private func macNudgeFocus(_ steps: Int) {
        guard let lens = link.remoteState?.lensPosition else { return }
        let step = FocusNudge.step(lens: lens, steps: steps)
        CaptureDiagnostics.mark(String(format: "Mac key: focus %@ (%@): lens %.4f (position %d of 255) → position %d, asking %.4f",
                                       steps < 0 ? "closer" : "farther", steps < 0 ? "←" : "→", lens, step.current, step.target, step.asked))
        link.send(.setLensPosition(step.asked))
    }

    /// Escape on the Mac: closes whatever sheet is open on this screen.
    private func closeAllSheets(from: String) {
        let open = [("Setups", showSetups), ("About", showAbout), ("Save photos on", showPhotoDestination), ("last photo", showReview),
                    ("review", showReviewModule), ("Appearance", showAppearance)]
            .filter(\.1).map(\.0)
        CaptureDiagnostics.mark("Mac key: \(from) closes \(open.joined(separator: ", "))")
        showSetups = false; showAbout = false; showPhotoDestination = false; showReview = false
        showReviewModule = false; showAppearance = false
        // The Photos explanation is a question (Continue / Not now): Escape leaves it to the user's answer.
    }

    /// View the log: this phone's log and summary, readable before sending.
    private func viewDiagnostics() {
        let remoteLink = link
        DiagnosticsSender.shared.view(summary: { remoteLink.diagnosticsSummary() })
    }

    /// Send diagnostics: this phone's log, and the camera phone's when one is connected.
    private func sendDiagnostics() {
        let remoteLink = link
        var cameraLog: (@MainActor () async -> (url: URL?, note: String))?
        if remoteLink.connectedPeer != nil {
            cameraLog = { await remoteLink.requestCameraDiagnostics() }
        }
        DiagnosticsSender.shared.send(summary: { remoteLink.diagnosticsSummary() }, cameraLog: cameraLog)
    }

    /// "Problem logs kept (N) – send or delete": Send diagnostics (with the camera phone's log when connected), Delete
    /// or Keep (KeptLogs.swift). This deletes the remote's own kept logs; the camera phone's stay there.
    private func showKeptLogs() {
        let remoteLink = link
        var cameraLog: (@MainActor () async -> (url: URL?, note: String))?
        if remoteLink.connectedPeer != nil {
            cameraLog = { await remoteLink.requestCameraDiagnostics() }
        }
        DiagnosticsSender.shared.showKeptChoices(from: "remote", summary: { remoteLink.diagnosticsSummary() }, cameraLog: cameraLog)
    }

    /// Diagnostics sample picture with a slight width variation like the live JPEG stream.
    private static func sampleFrame() -> UIImage {
        let size = CGSize(width: 1136, height: 1504)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let d = size.width * 0.8
            let circle = CGRect(x: (size.width - d) / 2, y: (size.height - d) / 2, width: d, height: d)
            UIColor(red: 0.35, green: 0.55, blue: 0.35, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: circle)
            UIColor(red: 0.8, green: 0.4, blue: 0.25, alpha: 1).setFill()
            context.cgContext.fill(CGRect(x: circle.midX - d * 0.2, y: circle.midY - d * 0.15, width: d * 0.4, height: d * 0.2))
        }
    }

    // MARK: - Loupe

    /// The camera phone's build takes a loupe area (its state says so; older builds send nothing).
    /// -diagLoupeOldCamera YES treats it as an older build, for testing what the user sees then.
    private var cameraTakesLoupeArea: Bool {
        link.remoteState?.loupeAreaSupported == true
            && !(CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagLoupeOldCamera"))
    }

    /// Loupe tap: focus at the true frame position under the finger (p: 0...1 of the loupe picture,
    /// which is a quarter of the frame each way around the area). Returns the point sent.
    private func loupeFocusTap(_ p: CGPoint) -> CGPoint {
        let area = shownLoupeArea
        let frame = area.framePoint(fromLoupePoint: p)
        LoupeLog.focusTap(loupePoint: p, picturePoint: frame, area: area, phone: "remote")
        link.send(.focusAt(x: frame.x, y: frame.y))
        return frame
    }

    private func centreLoupe() {
        guard cameraTakesLoupeArea else { return noteIfCameraCannotMoveLoupe() }
        loupeArea = .centre
        loupeMoveEnded(how: "centred (double-tap)")
    }

    /// Diagnostics: the scripted loupe test (-diagLoupeScript remote|remote-hold), once the
    /// connected camera phone takes the area.
    private func startLoupeScriptIfRequested() {
        guard cameraTakesLoupeArea else { return }
        LoupeScriptTest.runIfRequested(.init(
            phone: "remote",
            isLoupeOn: { loupe },
            setLoupe: { loupe = $0 },
            area: { loupeArea },
            setArea: { loupeArea = $0 },
            drag: { moveLoupe(by: $0) },
            dragEnded: { loupeMoveEnded(how: "moved (script)") },
            doubleTap: { centreLoupe() },
            tap: { loupeFocusTap($0) },
            // Area moves by minus a quarter of the drag fraction.
            stepForHundredth: CGSize(width: -0.04, height: -0.04),
            // The remote's loupe picture is the crop itself: a tap moves a quarter of its fraction.
            tapScale: CGSize(width: 0.25, height: 0.25),
            savedKeys: ["remoteLoupe", Self.loupeAreaKey]), phone: "remote")
    }

    /// The area the camera actually crops: the chosen one, or the centre for an older camera phone.
    private var shownLoupeArea: LoupeArea { cameraTakesLoupeArea ? loupeArea : .centre }

    /// Tells the camera phone the loupe's on/off and area, in the form its build reads.
    private func sendLoupe() {
        guard link.connectedPeer != nil else { return }
        if cameraTakesLoupeArea {
            link.send(.setPreviewLoupeArea(on: loupe, x: loupeArea.x, y: loupeArea.y))
        } else {
            // Read by every build (centre only); also sent before the camera's first state arrives.
            link.send(.setPreviewLoupe(loupe))
        }
    }

    /// Drag on the loupe picture (fraction of the shown picture): the picture follows the finger.
    private func moveLoupe(by fraction: CGSize) {
        guard cameraTakesLoupeArea else { return noteIfCameraCannotMoveLoupe() }
        let moved = loupeArea.dragged(by: fraction)
        guard moved != loupeArea else { return }
        loupeArea = moved
        LoupeLog.moving(moved, phone: "remote")
        link.send(.moveLoupe(x: moved.x, y: moved.y))
    }

    /// A drag ended or the loupe was centred: save the area and send it as a full command, so the
    /// camera phone has the final place even if a slider update was dropped.
    private func loupeMoveEnded(how: String) {
        guard cameraTakesLoupeArea else { return }
        UserDefaults.standard.set(loupeArea.text, forKey: Self.loupeAreaKey)
        LoupeLog.moved(loupeArea, phone: "remote", how: how)
        sendLoupe()
    }

    /// A short note in the message strip for 3 s (this phone's own; the camera phone's messages come with its state).
    private func remoteNote(_ text: LocalizedStringResource) {
        let shown = String(localized: text)
        CaptureDiagnostics.mark("remote note: \(text.english)")
        loupeNotice = shown
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if loupeNotice == shown { loupeNotice = nil }
        }
    }

    // MARK: - Press and hold (Design/Press-And-Hold.md): the same holds act on the camera phone

    /// Hold on the live picture (0...1 of what is shown): AE/AF lock there on the camera phone.
    private func pictureHold(_ p: CGPoint) {
        guard link.remoteState?.aeafLockSupported == true else {
            HoldCenter.log(.livePicture, "not sent: the camera phone's build has no AE/AF lock hold", level: .warning)
            return remoteNote("The camera phone needs a newer justScope for this hold – update both")
        }
        HoldCenter.shared.fired(.livePicture)
        let frame = loupe ? shownLoupeArea.framePoint(fromLoupePoint: p) : p
        HoldCenter.log(.livePicture, String(format: "sent to the camera phone at %.3f,%.3f%@", frame.x, frame.y, loupe ? " (through the loupe)" : ""))
        link.send(.lockAEAFAt(x: frame.x, y: frame.y))
    }

    /// Hold ⋯: Night on or off on both phones (as the menu's switch).
    private func toggleNightByHold() {
        let on = !nightMode
        HoldCenter.log(.more, "night \(on ? "on" : "off") (remote)")
        localNightMode = on
        link.send(.setNightMode(on))
        if on {
            remoteNote("Night on")
        } else {
            remoteNote("Night off – \(themes.applied.shownName)")
        }
    }

    /// Appearance on the remote: this phone keeps the choice (for when no camera phone is connected) and, when the
    /// camera phone has themes, sends it there, so both phones show it (Night through night mode, as the switch).
    private func chooseTheme(_ t: ThemeDefinition) {
        let cameraHasThemes = link.connectedPeer != nil && link.remoteState?.theme != nil
        themes.choose(t.id, night: nightMode, from: "remote", setNight: { on in
            localNightMode = on
            if link.connectedPeer != nil { link.send(.setNightMode(on)) }
        })
        if cameraHasThemes, !t.isNight {
            link.send(.setTheme(t))
        } else if link.connectedPeer != nil, !t.isNight {
            remoteNote("The camera phone needs a newer justScope to share themes – this phone only")
        }
    }

    /// Hold on the last-photo thumbnail: the menu's rows. While the camera keeps its photos, Delete / Flag / Reject go
    /// to the camera phone (Share here); with Save photos on Remote the camera keeps none, so the menu acts on this
    /// device's own copy, the photo the slot shows (LastPhotoRules.remoteActsHere; Mac remote device run 2026-12-26).
    private func lastPhotoMenu(_ done: @escaping ([HoldMenuItem]) -> Void) {
        let destination = transfer.status.settings.destination
        if LastPhotoRules.remoteActsHere(cameraKeepsPhotos: destination != .remote) {
            HoldCenter.log(.lastPhoto, "menu acts on this device's copy (Save photos on \(destination.rawValue): the camera phone keeps none)")
            lastPhotoHere.show = { [self] text in remoteNote(text) }
            lastPhotoHere.rows(done)
        } else {
            HoldCenter.log(.lastPhoto, "menu acts on the camera phone's newest photo (Save photos on \(destination.rawValue))")
            done(lastPhotoMenuRows())
        }
    }

    /// The camera phone's rows (Delete / Flag / Reject sent over the link, Share of this device's copy).
    private func lastPhotoMenuRows() -> [HoldMenuItem] {
        guard link.remoteState?.lastPhotoActionsSupported == true else {
            HoldCenter.log(.lastPhoto, "not offered: the camera phone's build has no last-photo actions", level: .warning)
            remoteNote("The camera phone needs a newer justScope for this hold – update both")
            return [.action(String(localized: "The camera phone needs a newer justScope for this hold – update both"), disabled: true) {}]
        }
        return RemoteLastPhotoMenu.rows(image: link.review?.overview, send: { sendLastPhoto($0) },
                                        confirmDelete: $confirmLastPhotoDelete, shareImage: $lastPhotoShare)
    }

    private func sendLastPhoto(_ action: LastPhotoAction) {
        HoldCenter.log(.lastPhoto, "\(action.rawValue) sent to the camera phone")
        link.send(.lastPhoto(action))
    }

    /// The connected camera phone runs an older build: say so on the picture (and in the log).
    private func noteIfCameraCannotMoveLoupe() {
        guard link.remoteState != nil, !cameraTakesLoupeArea, loupeNotice == nil else { return }
        let text = String(localized: "The camera phone has an older version of justScope: its loupe shows the centre only.\nUpdate justScope on both devices to move it.")
        CaptureDiagnostics.mark("remote: loupe area not available – camera phone on an older build (centre only)")
        loupeNotice = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if loupeNotice == text { loupeNotice = nil }
        }
    }

    /// In this phone's language: it shares the strip with the camera phone's messages, which are text already.
    private func progressText(_ s: RemoteState) -> String? {
        if s.isWaitingForSteady { return String(localized: "Waiting until steady…") }
        return s.frameProgressText?.shown
    }

    private func badges(_ s: RemoteState) -> some View {
        HStack(spacing: 8) {
            // MF while the focus is held by hand (or locked by AF centre or a tap); AF while it focuses by itself; "∞" in
            // Scope at infinity (ScopeFocusChip.topBarBadge).
            let focusBadge = ScopeFocusChip.topBarBadge(ScopeFocusChip.chip(s), locked: s.isFocusLocked)
            badge(focusBadge.text, on: focusBadge.on)
                .accessibilityLabel(focusBadge.shownSpoken)
            badge(s.isManualExposure ? "M" : "AE", on: s.isManualExposure || s.isExposureLocked)
            badge("WB", on: s.whiteBalance != .auto)
            // Whole numbers without a thousands separator (5500K, ISO 1600), as before.
            Text("\(formatShutter(s.exposureDuration))  ISO \(String(Int(s.iso)))  \(String(Int(s.temperature)))K")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.themeDim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.horizontal)
    }

    private func badge(_ text: LocalizedStringResource, on: Bool) -> some View {
        Text(text)
            .font(.caption.bold())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(on ? .themeInk(on: .on) : .themeText)
            .background(on ? .themeOn : .themeChip, in: RoundedRectangle(cornerRadius: 4))
    }
}
