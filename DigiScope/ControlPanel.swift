//
// File: DigiScope/ControlPanel.swift
// Description: Shared control panel (Focus / Exposure / Colour / Zoom / Shoot tabs + timer and shutter),
//              plus the shutter button, the full-screen controls and the Original/Enhanced chip used
//              on both screens. The Colour tab has two views: White balance, and Picture (haze,
//              detail, contrast, shadows, highlights). The Shoot tab's Repeat row opens RepeatPanel
//              (interval, stop limits, battery stop, timelapse).
//              Used both on the camera phone and on the remote phone; it only reads a RemoteState
//              and sends RemoteCommands, so both screens behave identically.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): one panel height on every tab; Colour and Shoot short, less-used settings in a More… card
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-astro): Lucky mode and its Moon/Planet target; Mode label gives way at 320 pt
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, Build 5 integration): Lucky target, Stack frames and dark frames in the Shoot tab's More… card, so the panel keeps one height
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review): review icon next to the shutter where review is allowed
// Last Updated: 2026-12-16 by Claude Opus 5.5 (iphonescope worker-3e75cc, 2026-12-16-worker-3e75cc-02): the Shoot tab's More… becomes a
//               "…" symbol when its text would leave the mode labels below the 75 % floor (long test language, larger text)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): Fit to
//               eyepiece always shown (with a ring it names its zoom); hint names where the black is and the control
//               (turn or slide), measured on the operator's adapter
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard): the More…
//               card grows to its content within the room the screen gives it (MoreCardSizing.swift; it was a tiny
//               scrolling box on the iPad), logs its heights on open and a "layout self-check FAILED" when cut while it fits
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix2):
//               ValueSlider registers its drag path with the UI-test strip (UI-test launches only), so tests set values
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-review-hold): press and hold (Design/Press-And-Hold.md): a tab back to automatic (Focus, Expo,
//               Colour), a slider's name back to its default, 1× to Fit to eyepiece; the same commands, so the remote's
//               holds act on the camera phone; one-time hints and a short message
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): hold on the last-photo slot (onHoldLastPhoto)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): every colour from the theme's roles (Design/Themes.md): dim text, On for on/locked,
//               the shutter in Text/Error, full-screen buttons on chips; the Repeat sheet in the theme
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//               the More… page is an accessibility container, so Done keeps its "more.done" identifier
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): the Repeat sheet page-sized on the iPad (roomySheet)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, presethold):
//               a hold on the shutter opens the preset list (PresetHold.swift); its release takes no photo
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
//               Mounting button at the start of the shutter row; while mounting the row is the banner and Done, the tabs
//               are disabled and the shutter shows a lock (MountingScreen.swift); "Side buttons take a photo" (Shoot More…)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 regression fixes): ValueSlider's value on one line (a wrapped "1/2499" grew the panel and the photo)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 Repeat idle): RepeatPanel Equatable, drawn only when its values change; redraw self-check
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 run 4b Every menu): the Repeat sheet presented through QuietSheet
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): the panel's menus (Stack frames, Dark frames, Burst Keep, Pre-capture) in StableMenu; the
//               Repeat sheet's self-check is the shared SheetRedrawMeter
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): stacked, the More… card slides up over the panel and the picture's bottom instead of
//               growing inside the panel (operator 2026-12-29: the picture shrank "too tiny"); the panel and the picture
//               keep their sizes; closed by Done, a tap outside or a swipe down; open/close lines with the picture's
//               and the card's sizes and a self-check when the picture changes size (MoreCardSizing.swift)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               Lucky target Whole picture / Small bright object with a hint line under it; the note names no target
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): Scope / No scope (E23): No scope's Zoom tab has the lens buttons (0.5× 1× tele), the
//               slider from the lowest lens and the lens in use instead of Fit to eyepiece; the scope focus assistant is
//               Scope only (showsFitToEyepiece / showsScopeFocusAssistant, also the camera's self-check)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): Shoot → More… → Aspect ratio (photos only; Eyepiece square in Scope)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J6): Shoot → More… → "Hold volume up to lock focus and exposure" under "Side buttons take a photo"
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J7): Colour → More… → "Light" menu: Auto, Daylight, Cloudy, Shade, Tungsten, Fluorescent (WhiteBalancePreset)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): Expo → metering menu beside EV; Shoot → More… → Bracket and Step (Single)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a7ae900e54c0ea5b5): Shoot → More… → Shutter sound (camera phone, where iOS allows it off)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb, J16/J17): No scope's Macro button (Focus tab) and Autofocus range (its More…)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and sharpest from before the press (J11, PreRoll.swift)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              build13 gate2 cpu): the hidden sizing copies drawn from a sizing key (live readings held still) and only
//              when it changes (PanelSizingTabs, PanelSizing.swift; iOS CPU use report 2027-01-01 on the iPhone 12)
//

import SwiftUI

struct ControlPanel: View {
    enum Tab: String, CaseIterable {
        case focus = "Focus"
        case exposure = "Expo"
        case colour = "Colour"
        case zoom = "Zoom"
        case shoot = "Shoot"

        /// The tab's name on screen (the raw value is saved and logged, and stays English).
        var shownName: LocalizedStringResource {
            switch self {
            case .focus: LocalizedStringResource("Focus", comment: "Control panel tab")
            case .exposure: LocalizedStringResource("Expo", comment: "Control panel tab: exposure (short, five tabs share the width)")
            case .colour: LocalizedStringResource("Colour", comment: "Control panel tab")
            case .zoom: LocalizedStringResource("Zoom", comment: "Control panel tab")
            case .shoot: LocalizedStringResource("Shoot", comment: "Control panel tab: shooting settings")
            }
        }
    }

    /// `var` only so the invisible sizing copies can measure other states (manual exposure, video, …).
    var state: RemoteState
    let send: (RemoteCommand) -> Void
    @Binding var timerSeconds: Int
    /// Remote only: thumbnail of the last photo, shown next to the shutter.
    var reviewThumbnail: UIImage? = nil
    var onShowReview: (() -> Void)? = nil
    /// Build 6: opens the review module (a photos symbol in the same slot when there is no thumbnail).
    /// Nil where review is not allowed (ReviewRouting.swift), so the slot stays empty there.
    var onOpenReview: (() -> Void)? = nil
    /// Press and hold on the last-photo slot: Delete / Flag / Reject / Share for the newest justScope photo
    /// (LastPhotoHold.swift): the menu's rows, asked for when the hold opens it (HoldMenuButton). Nil: no hold there.
    var lastPhotoMenu: ((@escaping ([HoldMenuItem]) -> Void) -> Void)? = nil
    /// Scope focus helper (FocusHelperUI.swift): which phone runs it, and its sound and vibration switches.
    var scopeFocusOwner: ScopeFocusOwner = .camera
    var scopeFocusSound: Binding<Bool> = .constant(false)
    var scopeFocusHaptic: Binding<Bool> = .constant(false)
    /// Camera phone only: "Side buttons take a photo" in the Shoot tab's More… card (nil on the remote: it has none).
    var sideButtons: Binding<Bool>? = nil
    /// "Hold volume up to lock focus and exposure" (J6, VolumeHold.swift), shown under "Side buttons take a photo".
    @AppStorage(VolumeHold.enabledKey) private var volumeHold = true
    /// Camera phone only, where iOS allows it: "Shutter sound" in the Shoot tab's More… card (ShutterSound; nil elsewhere).
    var shutterSound: Binding<Bool>? = nil
    /// The shutter's hold (PresetHold.swift): "camera phone" or "remote" for its log; nil: no hold on the shutter.
    var presetPhone: String? = nil
    /// Opens the full Settings screen (the preset list's All settings…).
    var onAllSettings: (() -> Void)? = nil

    @AppStorage("panelTab") private var tab: Tab = .focus
    /// Focus peaking on this phone's live picture (per phone; the screens act on it).
    @AppStorage(FocusPeaking.defaultsKey) private var peaking = false

    enum ColourView: String, CaseIterable {
        case whiteBalance = "White balance"
        case picture = "Picture"

        var shownName: LocalizedStringResource {
            switch self {
            case .whiteBalance: LocalizedStringResource("White balance", comment: "Colour tab view")
            case .picture: LocalizedStringResource("Picture", comment: "Colour tab view: detail, contrast, shadows, highlights")
            }
        }
    }

    @AppStorage("colourView") private var colourView: ColourView = .whiteBalance
    /// Diagnostics launch argument -diagShowRepeatPanel YES opens it at start (layout checks).
    @State private var showRepeat = CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagShowRepeatPanel")
    /// The Video settings sheet (Shoot → More… in Video mode; Design/Video-Settings.md).
    @State private var showVideoSettings = CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagShowVideoSettings")
    /// The More… card of the Colour or Shoot tab, and how it was last closed (for the log).
    /// Diagnostics launch argument -diagShowMoreCard YES opens it at start (screenshots, layout checks).
    @State private var showMore = CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagShowMoreCard")
    @State private var moreClosedBy = "swipe or tap outside"
    @State private var rawNotice: LocalizedStringResource?
    /// The tab area's height (the tallest tab): the More… card is never smaller than this.
    @State private var tabAreaHeight: CGFloat = 200
    /// The More… card's room (MoreCardSizing.swift), from the screen: stacked under the picture, or in a side column.
    var moreRoom: MoreCardSizing.Room = .unknown
    /// The live picture's size on this screen (points), for the card's open and close lines and its self-check: the
    /// picture must keep its size while the card is open (operator 2026-12-29). Zero where the screen does not say.
    var previewSize: CGSize = .zero
    /// The card is drawn over the bottom of the screen (stacked layout), not inside a side column.
    private var moreOverlay: Bool { moreRoom.isOverlay }
    /// The overlay card's frame round its page: the drag handle (5 pt and 6 pt below it) and 10 pt padding top and bottom.
    private var moreChrome: CGFloat { moreOverlay ? 5 + 6 + 2 * 10 : 0 }
    /// The More… content's natural height (title row, spacing and settings, and the overlay's frame), measured while
    /// the card is open.
    private var moreNatural: CGFloat { moreContentHeight > 0 ? moreTitleHeight + 8 + moreContentHeight + moreChrome : 0 }
    /// The whole panel's height and the tab area's (tab or card) height: the rest is the tab row, shutter row and spacing.
    @State private var panelTotalHeight: CGFloat = 0
    @State private var tabZoneHeight: CGFloat = 0
    /// The More… card's layout line, logged once per open and again only when it changes (self-check below).
    @State private var moreCheckToken = 0
    @State private var lastMoreLine = ""
    /// The picture's size just before the card opened (nil: open from the start), and whether this opening's
    /// "More… card open …" line has been logged.
    @State private var previewBeforeMore: CGSize?
    @State private var moreOpenLogged = false
    /// The panel's width, for the overlay card and its tap-outside area.
    @State private var panelWidth: CGFloat = 0
    /// The short line after a hold ("Focus set to automatic"), and which one is showing.
    @State private var holdMessage: LocalizedStringResource?
    @State private var holdMessageToken = 0
    /// When this phone's mounting Done was tapped (remote): the preset list opens once mounting is off (E23 Q9).
    @State private var mountingDoneAt: Date?

    var body: some View {
        // The readouts this drawing shows, for the camera's once-a-second freshness check ([READOUT_LAG],
        // ReadoutLag.swift): the visible panel only, never the sizing copies (they hold live readings still).
        let _ = sizingCopy ? () : ShownReadouts.shared.note(iso: state.iso, duration: state.exposureDuration,
                                                             lens: state.lensPosition, temperature: state.temperature)
        VStack(spacing: 10) {
            // ControlProbe: each control registers the closure it holds, for the all-controls
            // device test (diagnostics only; does nothing otherwise).
            FitSegments(title: "Panel", selection: ControlProbe.binding("Panel", $tab),
                        segments: Tab.allCases.map { FitSegment(value: $0, label: $0.shownName) }, identifier: "panelTabs",
                        // Each tab registers for HitCheck (the loupe once covered them, 2026-12-15); not the sizing copies.
                        hitCheckSuffix: sizingCopy ? nil : "tab",
                        // Hold a tab: that tab back to automatic (Focus, Expo, Colour; Design/Press-And-Hold.md).
                        onHold: sizingCopy ? nil : { resetTab($0) },
                        canHold: { HoldReset.steps(tab: $0.rawValue, exposureLocked: false, scopeFocusOn: false) != nil })
                .overlay(alignment: .top) {
                    if let holdMessage {
                        Text(holdMessage)
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .foregroundStyle(.themeText)
                            .background(.themeChip, in: Capsule())
                            .offset(y: -34)
                            .accessibilityIdentifier("hold.message")
                            .allowsHitTesting(false)
                    }
                }
                .disabled(mounting)

            // One height for every tab (operator 2026-12-11 23:10: the picture changed size with the
            // tab, so the loupe box, tap mapping and grid moved): hidden copies of all tabs, both
            // Colour views included, size the area to the tallest; the open tab sits at its top.
            ZStack(alignment: .top) {
                // Drawn again only when the sizing key changes (build 13 gate CPU report: the ~20 hidden copies were
                // rebuilt with every camera update; PanelSizing.swift).
                PanelSizingTabs(panel: self, key: sizingKey)
                    .equatable()
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { tabAreaHeight = $0 }
                if showMore && !sizingCopy && !moreOverlay {
                    // Side column: the More… settings take the tab's place and the column's free height below the
                    // panel; the picture beside the column does not change. In the stacked layout the card is an
                    // overlay instead (moreOverlayCard below): growing here shrank the picture (operator 2026-12-29).
                    morePage(height: moreCardHeight)
                } else {
                    Group {
                        switch tab {
                        case .focus: focusPanel
                        case .exposure: exposurePanel
                        case .colour: colourPanel(colourView)
                        case .zoom: zoomPanel
                        case .shoot: shootPanel
                        }
                    }
                }
            }
            // Every switch in the tabs and the More… card: one tap anywhere on its row, knob included (iOS 26 ignored
            // about one knob tap in three on an ON switch, build 10 run 2026-12-27; WholeRowSwitch.swift).
            .toggleStyle(.wholeRow)
            .frame(minHeight: 120, alignment: .top)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { tabZoneHeight = $0 }
            // Mounting mode (remote): the camera phone refuses these anyway; disabled so nothing seems to work and not.
            .disabled(mounting)
            .opacity(mounting ? 0.4 : 1)

            if mounting {
                MountingRemoteRow {
                    mountingDoneAt = Date()
                    send(.setMounting(false))
                }
            } else {
                shutterRow
            }
        }
        .font(.subheadline)
        // On screen or not, for the readout freshness check (full screen hides the panel).
        .onAppear { if !sizingCopy { ShownReadouts.shared.onScreen += 1 } }
        .onDisappear { if !sizingCopy { ShownReadouts.shared.onScreen = max(0, ShownReadouts.shared.onScreen - 1) } }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { panelTotalHeight = $0.height; panelWidth = $0.width }
        // Under the overlay card the panel is covered: hidden from VoiceOver and UI tests, so they meet the card only.
        .accessibilityHidden(showMore && moreOverlay && !sizingCopy)
        // Stacked layout: the More… card slides up over the bottom of the screen (operator 2026-12-29: "it opens not
        // as an overlap slide out but it reduces the display image too tiny"). An overlay takes no room, so the panel
        // keeps its height and the live picture its size.
        .overlay(alignment: .bottom) {
            ZStack(alignment: .bottom) {
                if showMore && moreOverlay && !sizingCopy {
                    moreOverlayCard
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: showMore)
        }
        // The screens log it in their layout lines; the picture must be the same with the card open or closed.
        .preference(key: MoreCardOpenKey.self, value: showMore && !sizingCopy)
        .environment(\.holdReset, sizingCopy ? nil : { step, name in resetSlider(step, name) })
        .holdHints(sizingCopy ? [] : panelHolds)
        // Always take the panel's full height; the live picture above gives way instead. Without
        // this, on a 320 x 693 pt screen (iPhone 12, Display Zoom) the Shoot tab was squeezed and
        // its note drew over the timer and shutter row.
        .fixedSize(horizontal: false, vertical: true)
        // QuietSheet: the panel is drawn again with every live picture on the remote, and a .sheet here handed the
        // open Repeat sheet a new view each time; its open Every menu kept the app from going idle (QuietSheet's
        // comment, build 10 run 4b). .equatable(): its own body only when the settings or the lock change.
        .background(QuietSheet(isPresented: $showRepeat, key: SheetKey(state.repeatSettings, state.isRepeating),
                               name: "Repeat sheet presentation", code: "REPEAT_SHEET_UPDATES") {
            RepeatPanel(settings: state.repeatSettings, locked: state.isRepeating, send: send)
                .equatable()
                .roomySheet()
        }.quiet())
        // Video settings (Design/Video-Settings.md), quiet for the same reason as the Repeat sheet.
        .background(QuietSheet(isPresented: $showVideoSettings,
                               key: SheetKey(SheetKey(state.videoSettings, state.videoOffered), SheetKey(state.isRecording, state.scopeMode)),
                               name: "Video settings sheet presentation", code: "VIDEO_SETTINGS_SHEET_UPDATES") {
            VideoSettingsPanel(settings: state.videoSettings ?? VideoSettings(), offered: state.videoOffered,
                               locked: state.isRecording, scopeMode: state.scopeMode, send: send)
                .equatable()
                .roomySheet()
        }.quiet())
        // The card belongs to the tab it was opened on. The open tab is saved; it changed on both devices in a
        // test session with no record of why (2026-12-11), so every change is logged.
        .onChange(of: tab) { old, new in
            CaptureDiagnostics.mark("panel tab \(old.rawValue) → \(new.rawValue)")
            if showMore { moreClosedBy = "tab changed" }
            showMore = false
        }
        .onChange(of: showMore) { _, open in
            if !open {
                CaptureDiagnostics.mark(MoreCardSizing.closeLine(tab: tab.rawValue, closedBy: moreClosedBy, preview: previewSize))
                previewBeforeMore = nil
            }
            moreOpenLogged = false
            lastMoreLine = ""
            checkMoreCardSoon()
        }
        .onChange(of: moreCheckKey) { _, _ in checkMoreCardSoon() }
        // E23 Q9: this remote's Done ended mounting: its preset list opens next (PresetListRequest).
        .onChange(of: state.mounting) { _, now in
            guard now != true, let at = mountingDoneAt, Date().timeIntervalSince(at) < 6, let presetPhone else { return }
            mountingDoneAt = nil
            PresetListRequest.ask(phone: presetPhone)
        }
        .onAppear { checkMoreCardSoon() }  // -diagShowMoreCard opens it at launch
    }

    /// The camera phone is in mounting mode (shown on the remote; the camera phone itself shows MountingScreen).
    private var mounting: Bool { state.mounting == true && !sizingCopy }

    // MARK: Press and hold (Design/Press-And-Hold.md)

    /// The holds this panel offers now, for the one-time hints.
    private var panelHolds: [HoldAction] {
        var holds: [HoldAction] = [.tab, .slider]
        if tab == .zoom && canFitToEyepiece { holds.append(.zoomOne) }
        if shutterPresets != nil && !mounting { holds.append(.presets) }
        return holds
    }

    /// The shutter's hold: the camera phone's lists and the quick choice's load command (nil: no hold).
    private var shutterPresets: ShutterPresets? {
        guard let presetPhone, !sizingCopy, let setups = state.setups else { return nil }
        return ShutterPresets(setups: setups, phone: presetPhone, load: { send(.setups(.loadConfiguration(name: $0))) },
                              allSettings: onAllSettings)
    }

    private var canFitToEyepiece: Bool { Self.showsFitToEyepiece(state) }

    // MARK: Scope / No scope (E23, ScopeMode.swift): one rule for both phones, also read by the camera's self-check

    /// Fit to eyepiece (button and the 1× hold): Scope only, as before (with a ring seen, or a camera phone that answers
    /// without one).
    static func showsFitToEyepiece(_ s: RemoteState) -> Bool {
        ScopeAids.of(s.shownScopeMode).fitToEyepiece && (s.eyepieceRing != nil || s.fitToEyepieceSupported == true)
    }

    /// The scope focus assistant's button: Scope only (a running one still shows its Done).
    static func showsScopeFocusAssistant(_ s: RemoteState) -> Bool {
        s.scopeFocusSupported == true && (ScopeAids.of(s.shownScopeMode).scopeFocusAssistant || s.scopeFocus != nil)
    }

    /// The Zoom tab's buttons: No scope's lens buttons (0.5× 1× tele) when the camera phone has several lenses, else the
    /// scope's digital steps.
    static func zoomButtons(_ s: RemoteState) -> [Double] {
        if s.shownScopeMode == .noScope, let lenses = s.lensZooms, !lenses.isEmpty { return lenses }
        return [1.0, 1.5, 2.0, 3.0, 4.0]
    }

    /// Hold on a tab: that tab back to automatic. The same commands as its buttons, so the remote's hold does the
    /// same on the camera phone.
    private func resetTab(_ t: Tab) {
        guard let steps = HoldReset.steps(tab: t.rawValue, exposureLocked: state.isExposureLocked,
                                          scopeFocusOn: state.scopeFocus != nil) else { return }
        steps.forEach(perform)
        HoldCenter.log(.tab, "\(t.rawValue) tab reset: \(steps.count) step(s)")
        switch t {
        case .focus: showHoldMessage("Focus set to automatic")
        case .exposure: showHoldMessage("Exposure set to automatic")
        case .colour: showHoldMessage("Colour set to automatic")
        case .zoom, .shoot: break
        }
    }

    /// Hold on a slider's name: back to its default.
    private func resetSlider(_ step: HoldResetStep, _ name: String) {
        perform(step)
        HoldCenter.log(.slider, "\(name) back to default (\(step))")
        showHoldMessage("Back to default")
    }

    private func perform(_ step: HoldResetStep) {
        switch step {
        case .autoFocus: send(focusAuto)
        case .scopeFocusOff: send(.setScopeFocus(false))
        case .unlockExposure: if state.isExposureLocked { send(.toggleExposureLock) }
        case .autoExposure: send(.autoExposure)
        case .exposureBiasZero: send(.setExposureBias(0))
        // An older camera phone has no Slowest setting (no fastShooting in its state).
        case .shutterLimitAny: if state.fastShooting != nil { send(.setShutterLimit(nil)) }
        case .autoWhiteBalance: send(.autoWhiteBalance)
        case .pictureDefaults: if state.picture != PictureSettings() { send(.setPicture(PictureSettings())) }
        case .pictureField(let name):
            var p = state.picture
            let d = PictureSettings()
            switch name {
            case "Detail": p.detail = d.detail
            case "Contrast": p.contrast = d.contrast
            case "Shadows": p.shadows = d.shadows
            case "Highlights": p.highlights = d.highlights
            case "Edge protection": p.edgeProtection = d.edgeProtection
            default: break
            }
            if p != state.picture { send(.setPicture(p)) }
        }
    }

    private func showHoldMessage(_ text: LocalizedStringResource) {
        holdMessage = text
        holdMessageToken += 1
        let token = holdMessageToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if holdMessageToken == token { holdMessage = nil } }
    }

    // MARK: More… card

    /// The Colour and Shoot tabs' less-used settings, in a card over the lower part of the screen,
    /// so the panel keeps one height (operator 2026-12-11 23:14). Same card on both phones and the iPad.
    private var moreButton: some View { moreButton(compact: false) }
    /// The compact More… is logged once per launch (main thread).
    private static var loggedCompactMore = false

    /// More…; `compact` shows a "…" symbol instead of the text, for a row that needs the room (the Shoot tab's mode
    /// row in a long language or at a larger text size). Same action, VoiceOver label and identifier.
    private func moreButton(compact: Bool) -> some View {
        Button(action: ControlProbe.action("More", scope: probeScope) { openMore("More… button") }) {
            HStack(spacing: 3) {
                if compact {
                    // In a Text, so the button keeps the text button's height.
                    Text(Image(systemName: "ellipsis"))  // l10n-exempt: a symbol, no words (VoiceOver reads "More settings")
                } else {
                    Text("More…")
                }
                // A setting inside is not at its default: never forgotten because it is hidden.
                if hiddenChange != nil {
                    Circle().fill(.themeOn).frame(width: 6, height: 6)
                }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .fixedSize()
        .accessibilityLabel("More settings")
        .accessibilityValue(hiddenChanges.map(\.shown).joined(separator: ", "))
        .accessibilityIdentifier("more")
        // Takes taps over at least 44 × 44 pt without growing the row (both forms are 28 pt tall, the symbol about
        // 30 pt wide), leaving 1 pt of the gap to the row's left (6 pt beside the symbol, 8 pt beside the text);
        // HitCheck's size check holds it to that.
        .minimumTapArea(compact ? "More… symbol" : "More…", leadingRoom: compact ? 5 : 7, enabled: !sizingCopy)
    }

    /// What in this tab's card is not at its default (nil: nothing), for the mark (VoiceOver) and the log.
    private var hiddenChanges: [LocalizedStringResource] {
        var changed: [LocalizedStringResource] = []
        switch tab {
        case .shoot:
            if state.rawEnabled { changed.append("RAW on") }
            if !state.stabilizeVideo { changed.append("video stabilizing off") }
            if let fast = state.fastShooting {
                if fast.fastShutter { changed.append("fast shutter on") }
                if fast.burst != .standard { changed.append("burst size or keep count changed") }
                if fast.highSpeedBurst == true { changed.append("high-speed burst on") }
                if (fast.preCaptureSeconds ?? 0) > 0 { changed.append("pre-capture on") }
            }
            if let frames = state.stackFrames, frames != CameraModel.stackCount { changed.append("stack frames \(frames)") }
            if state.darkFrame != nil { changed.append("dark frames kept") }
            if let target = state.luckyTarget, target != .moon { changed.append("Lucky target \(target.shownName)") }
            if state.bracket?.isOn == true { changed.append("exposure bracketing on") }
            if state.bracket?.isFocusOn == true { changed.append("focus bracketing on") }
        case .focus:
            switch state.tapAction {
            case .focusOnly: changed.append("tap sets focus only")
            case .exposureOnly: changed.append("tap sets exposure only")
            default: break
            }
        case .colour:
            if state.whiteBalance == .manual { changed.append("manual white balance") }
            let p = state.picture
            if p.detail != 0 || p.contrast != 0 || p.shadows != 0 || p.highlights != 0 { changed.append("picture adjustments") }
        default:
            break
        }
        return changed
    }

    /// The same, in English for the log.
    private var hiddenChange: String? {
        let changed = hiddenChanges
        return changed.isEmpty ? nil : changed.map(\.english).joined(separator: ", ")
    }

    private func openMore(_ source: String) {
        guard !sizingCopy, !showMore else { return }
        CaptureDiagnostics.mark("More… card opened on the \(tab.rawValue) tab (\(source))\(hiddenChange.map { "; not at default: \($0)" } ?? "")")
        moreClosedBy = "unknown"
        // The picture's size now, before the card: it must be the same once the card is open (openLine's self-check).
        previewBeforeMore = previewSize.width > 0 ? previewSize : nil
        showMore = true
    }

    /// Closes the card, saying how (Done, a tap outside it, a swipe down) for the close line.
    private func closeMore(_ how: String) {
        guard showMore else { return }
        moreClosedBy = how
        showMore = false
    }

    /// The card's room with this panel's own measured parts filled in (the column case needs them).
    private var effectiveMoreRoom: MoreCardSizing.Room {
        if case let .column(room, _) = moreRoom {
            let other = panelTotalHeight - tabZoneHeight
            return room > 0 && panelTotalHeight > 0 && tabZoneHeight > 0 ? .column(panelRoom: room, otherParts: max(0, other)) : .unknown
        }
        return moreRoom
    }

    /// What the card is never smaller than: the whole panel it covers (overlay), or the tallest tab (side column).
    private var moreFloor: CGFloat { moreOverlay && panelTotalHeight > 0 ? panelTotalHeight : tabAreaHeight }

    private var moreLimit: CGFloat { MoreCardSizing.limit(effectiveMoreRoom, tabArea: moreFloor) }

    /// The card's height: its content, within the limit, never below what it covers (MoreCardSizing.swift).
    private var moreCardHeight: CGFloat {
        guard moreNatural > 0 else { return moreFloor }
        return MoreCardSizing.height(natural: moreNatural, tabArea: moreFloor, limit: moreLimit)
    }

    /// What the self-check looks at, rounded to whole points (a change re-runs it).
    private var moreCheckKey: [Int] {
        [showMore ? 1 : 0, Int(moreNatural.rounded()), Int(moreCardHeight.rounded()), Int(moreLimit.rounded())]
    }

    /// One line per open card, 0.6 s after it settles: content, card and limit heights and whether it scrolls; an
    /// error "layout self-check FAILED: More… card …" when the content fits the limit but is cut all the same.
    private func checkMoreCardSoon() {
        guard showMore, !sizingCopy else { return }
        moreCheckToken += 1
        let token = moreCheckToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard token == moreCheckToken, showMore, moreNatural > 0 else { return }
            if !moreOpenLogged {
                // Once per opening: the picture's size (it must be the one from before the card) and the card's.
                moreOpenLogged = true
                let cardSize = CGSize(width: moreOverlay ? panelWidth + 16 : panelWidth, height: moreCardHeight)
                let cover = moreOverlay ? MoreCardSizing.pictureCover(card: moreCardHeight, panel: panelTotalHeight) : 0
                let open = MoreCardSizing.openLine(tab: tab.rawValue, phone: scopeFocusOwner == .remote ? "remote" : "camera phone",
                                                   overlay: moreOverlay, preview: previewSize, before: previewBeforeMore,
                                                   card: cardSize, cover: cover)
                CaptureDiagnostics.mark(open.text, level: open.failed ? .error : nil)
            }
            let result = MoreCardSizing.checkLine(tab: tab.rawValue, phone: scopeFocusOwner == .remote ? "remote" : "camera phone",
                                                  natural: moreNatural, card: moreCardHeight, limit: moreLimit,
                                                  room: effectiveMoreRoom)
            guard result.text != lastMoreLine else { return }
            lastMoreLine = result.text
            CaptureDiagnostics.mark(result.text, level: result.failed ? .error : nil)
        }
    }

    /// The stacked layout's card: slides up over the bottom of the screen, its bottom edge on the panel's, covering the
    /// panel and only as much of the picture as its content needs (MoreCardSizing.swift, operator 2026-12-29). The
    /// Panel colour at the over-the-picture opacity (Design/Themes.md), a drag handle, closed by Done, a swipe down
    /// on its top, or a tap (or swipe) anywhere outside it.
    private var moreOverlayCard: some View {
        let width = panelWidth + 16
        return ZStack(alignment: .bottom) {
            // Outside the card: a tap or a swipe there closes it (the picture takes no tap while the card is open, so
            // a tap meant to close the card never also refocuses). Reaches the screen's top and both sides (the panel
            // is narrower than the screen: side padding, and 560 pt on an iPad); what lies beyond the screen is unseen.
            Color.clear
                .contentShape(Rectangle())
                .frame(width: moreOutsideWidth, height: moreOutsideHeight)
                .gesture(DragGesture(minimumDistance: 0).onEnded { drag in
                    closeMore(drag.translation.height > 40 ? "swipe down" : "tap outside")
                })
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Capsule()
                    .fill(.themeDim)
                    .frame(width: 36, height: 5)
                    .accessibilityHidden(true)
                morePage(height: moreCardHeight - moreChrome)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(width: width, height: moreCardHeight, alignment: .top)
            .background(.themeChip, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(.themeDim.opacity(0.35), lineWidth: 0.5))
            // A swipe down on the handle or the title row closes it (the sliders below keep their own drags).
            .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { drag in
                if drag.startLocation.y < 10 + 5 + 6 + moreTitleHeight + 8, drag.translation.height > 40 {
                    closeMore("swipe down")
                }
            })
            .accessibilityAction(.escape) { closeMore("VoiceOver escape") }
        }
        .frame(width: moreOutsideWidth, height: moreOutsideHeight, alignment: .bottom)
    }

    /// The tap-outside area's width: twice the screen's largest side, centred on the panel, so it reaches both edges.
    private var moreOutsideWidth: CGFloat { max(2 * max(moreOutsideHeight, panelWidth), panelWidth + 48) }

    /// The tap-outside area's height: up to the screen's top (stacked room), or a generous height before it is known.
    private var moreOutsideHeight: CGFloat {
        if case let .stacked(h, _) = moreRoom, h > 0 { return max(h, moreCardHeight) }
        return max(1000, moreCardHeight)
    }

    /// The More… settings: the title row with Done stays put. The card grows to its content within the room the
    /// screen gives it (MoreCardSizing.swift, operator 2026-12-25: a tiny scrolling box on the iPad); only content
    /// taller than that scrolls. `height`: the page's own height (the overlay card's less its frame).
    private func morePage(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            moreTitleRow
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { moreTitleHeight = $0 }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch tab {
                    case .shoot: shootMore
                    case .focus: focusMore
                    default: colourMore
                    }
                }
                .padding(.bottom, 4)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { moreContentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .font(.subheadline)
        .frame(height: max(0, height), alignment: .top)
        // A container: without .contain the page's identifier replaced its children's, so Done was "more.page" and
        // never "more.done" (iPhone 12 layout matrix 2026-12-26: "More… did not open its page" while it was open).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("more.page")
    }

    @State private var moreTitleHeight: CGFloat = 0
    @State private var moreContentHeight: CGFloat = 0

    private var moreTitleRow: some View {
        HStack {
            Text(tab == .shoot ? "More shooting settings" : tab == .focus ? "More focus settings" : "More colour settings")
                .font(.headline)
            Spacer()
            Button("Done", action: ControlProbe.action("More done", scope: probeScope) { closeMore("Done") })
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .accessibilityIdentifier("more.done")  // UI tests find it in any language
        }
    }

    /// A copy of this panel used only to measure the tabs: it registers nothing with the test probe
    /// and is invisible, untouchable and hidden from VoiceOver.
    /// (Internal, not private, so the screens' memberwise initializer stays usable; never set by them.)
    var sizingCopy = false
    private var probeScope: String { sizingCopy ? ControlProbe.sizingScope : "panel" }

    /// What the hidden sizing copies are drawn from: the state with its live readings held still, and the inputs
    /// besides the state that the tabs' rows depend on. Equal keys: the copies are not drawn again (PanelSizingTabs).
    struct SizingKey: Equatable {
        var state: RemoteState
        var owner: ScopeFocusOwner
        var sideButtons: Bool
        var shutterSound: Bool
    }

    var sizingKey: SizingKey {
        SizingKey(state: Self.sizingState(state), owner: scopeFocusOwner, sideButtons: sideButtons != nil, shutterSound: shutterSound != nil)
    }

    /// The state with the values that change while shooting held still: camera readouts (focus, shutter, ISO, EV, white
    /// balance), counters and progress (nil or not kept), and readings no tab shows. None of them adds or removes a row:
    /// their texts are one line (ValueSlider's value, the auto exposure readout, the white balance line all lineLimit(1)).
    /// Zoom is kept to the tenth the RAW note shows ("At 2.5× …"). Build 13 gate CPU report (PanelSizing.swift): the
    /// copies were drawn again with each of these; a new live field reaching the key shows as the [PANEL_SIZING]
    /// self-check error, naming the field.
    static func sizingState(_ s: RemoteState) -> RemoteState {
        var k = s
        k.lensPosition = 0.5
        k.exposureDuration = 1.0 / 60
        k.iso = 100
        k.exposureBias = 0
        k.temperature = 5000
        k.tint = 0
        k.zoom = (s.zoom * 10).rounded() / 10
        k.recordingSeconds = 0
        k.repeatShots = 0
        k.repeatNextIn = s.repeatNextIn.map { _ in 0 }
        k.repeatElapsed = 0
        k.batteryPercent = s.batteryPercent.map { _ in 50 }
        k.countdown = s.countdown.map { _ in 1 }
        k.burstProgress = s.burstProgress.map { _ in 1 }
        k.darkProgress = s.darkProgress.map { _ in 1 }
        k.pendingSaves = s.pendingSaves.map { _ in 0 }
        k.shotsTaken = s.shotsTaken.map { _ in 0 }
        k.message = nil
        k.warnings = []
        k.focusReading = nil
        k.driftArrow = nil
        k.levelTilt = nil
        k.levelPitch = nil
        k.tipMean = nil
        k.tipClipped = nil
        k.audioLevel = nil
        k.lastShot = nil
        k.controlsReadback = nil
        k.suggestion = nil
        k.liveComposite = nil
        k.setups = nil
        k.scopeFocus?.reading = nil
        k.scopeFocus?.awaitingFrames = false
        // Hand shake and the trigger's watch state change with every movement of the phone and no tab reads them
        // (gate round 4 rerun, 18:31:28: [PANEL_SIZING] self-check FAIL, "4 times a second … last change: shake").
        k.shake = .still
        k.triggerStatus = .watching
        // The slow shutter's live view and countdown (first device run of this fix, 2027-01-01 12:43: [PANEL_SIZING]
        // "changed: slowShutter" about once a second during a Long exposure). The tabs read only deviceMaxDuration,
        // isoAuto and isoCeiling.
        k.slowShutter?.liveDuration = 1.0 / 15
        k.slowShutter?.liveISO = 100
        // Not read by any tab, set or not (second run: still "changed: slowShutter" 45 times, these turning on and off
        // with each frame).
        k.slowShutter?.liveDarkerStops = nil
        k.slowShutter?.autoISOShortStops = nil
        k.slowShutter?.exposingSeconds = nil
        k.slowShutter?.longExposureFrames = nil
        return k
    }

    /// The hidden copies drawn from a sizing state (PanelSizingTabs).
    fileprivate func sizingTabs(from s: RemoteState) -> some View {
        var p = self
        p.state = s
        return p.tallestTab
    }

    /// Every tab laid over each other, invisible: as tall as the tallest. Each tab in every state that
    /// changes its rows (auto/manual exposure, auto/manual white balance, Picture view, each capture
    /// mode), so switching any of them never moves the picture either.
    private var tallestTab: some View {
        func copy(_ change: (inout RemoteState) -> Void = { _ in }) -> ControlPanel {
            var c = self
            c.sizingCopy = true
            change(&c.state)
            return c
        }
        return ZStack(alignment: .top) {
            copy { $0.scopeFocus = nil; $0.isFocusLocked = false }.focusPanel.tabHeight("Focus auto")
            copy { $0.scopeFocus = nil; $0.isFocusLocked = true }.focusPanel.tabHeight("Focus manual")
            copy { $0.isManualExposure = false }.exposurePanel.tabHeight("Expo auto")
            copy { $0.isManualExposure = true }.exposurePanel.tabHeight("Expo manual")
            copy { $0.whiteBalance = .auto }.colourPanel(.whiteBalance).tabHeight("Colour WB auto")
            copy { $0.whiteBalance = .manual }.colourPanel(.whiteBalance).tabHeight("Colour WB manual")
            copy().colourPanel(.picture).tabHeight("Colour picture")
            copy().zoomPanel.tabHeight("Zoom")
            copy { $0.eyepieceRing = EyepieceRingInfo(fitZoom: 5.5, offsetX: 0.1, offsetY: 0, meteringCorrection: -1) }
                .zoomPanel.tabHeight("Zoom with ring")
            ForEach(CaptureMode.allCases, id: \.self) { mode in
                copy { $0.captureMode = mode }.shootPanel.tabHeight("Shoot \(mode.rawValue)")
            }
        }
        .hidden()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .environment(\.controlProbeOff, true)
    }

    // MARK: Focus

    /// Three rows at most, like the other tabs (operator 2026-12-18: the picture got "smaller and smaller"; the Focus
    /// tab had five rows, 190 pt on the iPhone 12, and every tab takes the tallest tab's height). The tap setting is in
    /// More…, peaking shares the assistant's row.
    private var focusPanel: some View {
        VStack(spacing: 10) {
            if state.scopeFocus == nil {
                phoneFocusControls
            }
            focusBottomRow
        }
    }

    /// Focus mode, as on the Exposure tab (operator 2026-12-18: "it is not clear how manual focus works … I don't see any
    /// setting to manual"). Manual = the lens held where it is (also after AF centre or a tap that locks); Auto =
    /// continuous autofocus. Auto leaves exposure alone on a camera phone that can (focusAutoOnly).
    private var focusAuto: RemoteCommand { state.focusAutoOnly == true ? .autoFocusOnly : .unlock }

    private var phoneFocusControls: some View {
        VStack(spacing: 10) {
            // Shown in both modes (same height either way: the panel is as tall as its tallest tab, and every added row
            // shrinks the picture, operator 2026-12-18). In Auto it follows the lens; moving it switches to Manual.
            ValueSlider(title: "Focus", value: Double(state.lensPosition), range: 0...1,
                        label: { ShownNumber.fixed($0, decimals: 3) }) {
                send(.setLensPosition(Float($0)))
            }
            HStack {
                FitSegments(title: "Focus mode", selection: ControlProbe.binding("Focus mode", scope: probeScope, Binding(
                    get: { state.isFocusLocked },
                    set: { manual in
                        // Manual holds the lens where it is now (no jump); the slider and buttons then move it.
                        send(manual ? .setLensPosition(state.lensPosition) : focusAuto)
                    }
                )), segments: [FitSegment(value: false, label: "Auto"), FitSegment(value: true, label: "Manual")],
                   identifier: "focusModePicker")
                .fixedSize()
                Spacer(minLength: 4)
                if state.isFocusLocked {
                    Button("−", action: ControlProbe.action("Focus −", scope: probeScope) { nudgeLens(-1) })
                    Button("+", action: ControlProbe.action("Focus +", scope: probeScope) { nudgeLens(1) })
                    Button("∞", action: ControlProbe.action("Focus ∞", scope: probeScope) { send(.setLensPosition(1)) })
                } else {
                    Button("AF centre", action: ControlProbe.action("AF centre", scope: probeScope) { send(.focusAndLockCentre) })
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    /// The tap setting (Focus tab's More…). Hidden for a camera phone on an older build, which can't take it.
    @ViewBuilder
    private var focusMore: some View {
        if let tap = state.tapAction {
            VStack(alignment: .leading, spacing: 6) {
                Text("A tap on the picture sets").font(.caption).foregroundStyle(.themeDim)
                FitSegments(title: "Tap sets", selection: ControlProbe.binding("Tap", scope: probeScope,
                                                                               Binding(get: { tap }, set: { send(.setTapAction($0)) })),
                            segments: [FitSegment(value: TapAction.focusAndExposure, label: "Focus + expo"),
                                       FitSegment(value: TapAction.focusOnly, label: "Focus"),
                                       FitSegment(value: TapAction.exposureOnly, label: "Expo")],
                            identifier: "tapActionPicker")
            }
        }
        // The autofocus range and what Macro does on this camera phone (J16/J17): No scope only.
        if let macro = state.macro, ScopeMode.from(state.scopeMode) == .noScope {
            VStack(alignment: .leading, spacing: 6) {
                Text("Autofocus range", comment: "No scope: limit autofocus to near or far subjects").font(.caption).foregroundStyle(.themeDim)
                FitSegments(title: "Autofocus range", selection: ControlProbe.binding("Focus range", scope: probeScope, Binding(
                    get: { FocusRange.from(macro.focusRange) }, set: { send(.setFocusRange($0.rawValue)) })),
                            segments: [FitSegment(value: FocusRange.full, label: LocalizedStringResource("Full", comment: "Autofocus range: no limit")),
                                       FitSegment(value: FocusRange.near, label: LocalizedStringResource("Near", comment: "Autofocus range: close subjects only")),
                                       FitSegment(value: FocusRange.far, label: LocalizedStringResource("Far", comment: "Autofocus range: distant subjects only"))],
                            identifier: "focusRangePicker")
                Group {
                    if !macro.focusRangeSupported {
                        Text("Not offered by this camera: autofocus searches the full range.")
                    } else if macro.on {
                        Text("Macro uses Near while it is on.")
                    } else {
                        Text("Far keeps autofocus off branches in front of a bird. The iPhone takes it as a hint.")
                    }
                }
                .font(.caption)
                .foregroundStyle(.themeDim)
                .fixedSize(horizontal: false, vertical: true)
                Text(macro.plan == MacroRules.Plan.ultraWide.rawValue
                     ? LocalizedStringResource("Macro uses the ultra wide lens at close focus, cropped to the 1x picture.")
                     : LocalizedStringResource("Macro: closest focus of the main lens (this phone has no macro lens)"))
                    .font(.caption)
                    .foregroundStyle(.themeDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        Text("Peaking outlines the sharpest edges in red, on this screen only; photos are not changed.")
            .font(.caption)
            .foregroundStyle(.themeDim)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The scope focus assistant, peaking and More… in one row; while the assistant runs, its Done, Sound and Vibrate.
    private var focusBottomRow: some View {
        HStack {
            let active = state.scopeFocus != nil
            // Scope only (E23: hidden in No scope; a running one keeps its Done).
            if Self.showsScopeFocusAssistant(state) {
                // Named in full (operator 2026-12-18: "Scope focus" alone did not say it is an assistant).
                Button(active ? "Done" : "Scope focus assistant",
                       action: ControlProbe.action(active ? "Scope focus Done" : "Scope focus", scope: probeScope) {
                    send(.setScopeFocus(!active))
                })
                .buttonStyle(.bordered)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier(active ? "scopeFocusDone" : "scopeFocusStart")
                // Counted as drawn for the camera's E23 self-check (not the invisible sizing copies).
                .scopeAidOnScreen(.scopeFocusAssistant, counted: !sizingCopy && !active)
            }
            // Macro (J16, Design/Macro.md): No scope only, in the assistant's place. Hidden for a camera phone on an older
            // build (no macro in its state).
            if !active, let macro = state.macro, ScopeMode.from(state.scopeMode) == .noScope {
                Button(action: ControlProbe.action("Macro", scope: probeScope) { send(.setMacro(!macro.on)) }) {
                    Label(String(localized: "Macro", comment: "No scope: close-up switch (the ultra wide lens at close focus, or the main lens at its closest focus)"),
                          systemImage: "camera.macro")
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .nightAwareTint(role: macro.on ? .on : nil)
                .fixedSize()
                .accessibilityIdentifier("macroButton")
                .accessibilityValue(macro.on ? Text("On") : Text("Off"))
            }
            if !active {
                // View only: outlines the sharpest edges on this phone's live picture, never in the photo (explained
                // in More…).
                Button { peaking.toggle() } label: {
                    Label("Peaking", systemImage: peaking ? "scope" : "circle.dashed")
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .nightAwareTint(role: peaking ? .on : nil)
                .fixedSize()
                .accessibilityIdentifier("peakingButton")
                .accessibilityValue(peaking ? "on" : "off")
            }
            Spacer(minLength: 0)
            if !active {
                moreButton(compact: true)
            }
            if state.scopeFocus?.owner == scopeFocusOwner {
                // Each switch is a button carrying its own name and icon, lit when on (operator 2026-12-18: the
                // switches' labels sat apart from their switches, so it was unclear which was which).
                Toggle(isOn: ControlProbe.binding("Scope focus Sound", scope: probeScope, scopeFocusSound)) {
                    Label("Sound", systemImage: scopeFocusSound.wrappedValue ? "speaker.wave.2.fill" : "speaker.slash")
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("scopeFocusSound")
                Toggle(isOn: ControlProbe.binding("Scope focus Haptic", scope: probeScope, scopeFocusHaptic)) {
                    Label("Vibrate", systemImage: scopeFocusHaptic.wrappedValue ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("scopeFocusHaptic")
            }
        }
        .font(.caption)
        .controlSize(.small)
    }

    /// The lens only stops at positions 1/255 apart and goes to the next one at or above what is
    /// asked (iPhone 12, measured 2026-12-11: asked 0.500 → 0.502, 0.735 → 0.737). A smaller step
    /// (it was 0.002) rounds back to where the lens is, so "−" never moved it. ± therefore moves one
    /// whole position from the lens's real position (the shown value), and asks a quarter-position
    /// below the target so the round-up lands on it.
    static let lensPositions: Float = 255

    private func nudgeLens(_ steps: Int) {
        let n = Self.lensPositions
        let current = Int((state.lensPosition * n).rounded())
        let target = max(0, min(Int(n), current + steps))
        let asked = max(0, (Float(target) - 0.25) / n)
        CaptureDiagnostics.mark(String(format: "focus %@: lens %.4f (position %d of %d) → position %d, asking %.4f",
                                       steps < 0 ? "−" : "+", state.lensPosition, current, Int(n), target, asked))
        send(.setLensPosition(asked))
    }

    // MARK: Exposure

    /// Three rows at most (operator 2026-12-18, the picture shrinking): in Auto the mode switch shares its row with the
    /// values the camera chose and EV 0 / AE lock.
    private var exposurePanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                FitSegments(title: "Exposure mode", selection: ControlProbe.binding("Exposure mode", scope: probeScope, Binding(
                    get: { state.isManualExposure },
                    set: { manual in
                        send(manual ? .setManualExposure(duration: state.exposureDuration, iso: state.iso) : .autoExposure)
                    }
                )), segments: [FitSegment(value: false, label: "Auto"), FitSegment(value: true, label: "Manual")],
                   identifier: "exposureModePicker")
                .fixedSize()
                if !state.isManualExposure {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: formatShutter(state.exposureDuration))
                        Text("ISO \(String(Int(state.iso)))")
                    }
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.themeDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 0)
                // ISO Auto and its ceiling (J14): manual exposure with ISO chosen from the light. Hidden for a camera
                // phone on an older build (no slowShutter in its state).
                if state.isManualExposure, let slow = state.slowShutter {
                    Button(action: ControlProbe.action("ISO Auto", scope: probeScope) { send(.setISOAuto(!slow.isoAuto)) }) {
                        Text("ISO Auto", comment: "Manual exposure: ISO chosen automatically from the light (shutter priority)")
                            .lineLimit(1)
                    }
                    .nightAwareTint(role: slow.isoAuto ? .on : nil)
                    .accessibilityValue(slow.isoAuto ? Text("On") : Text("Off"))
                    if slow.isoAuto {
                        StableMenu(key: "iso ceiling \(slow.isoCeiling) \(probeScope)") {
                            Picker("ISO ceiling", selection: ControlProbe.binding("ISO ceiling", scope: probeScope, Binding(
                                get: { SlowShutterRules.isoCeilings.firstIndex { $0 == slow.ceiling } ?? 2 },
                                set: { send(.setISOCeiling(SlowShutterRules.isoCeilings[$0])) }))) {
                                ForEach(SlowShutterRules.isoCeilings.indices, id: \.self) { i in
                                    if let c = SlowShutterRules.isoCeilings[i] {
                                        Text("≤ \(String(Int(c)))", comment: "ISO Auto's ceiling: the highest ISO it may choose, for example ≤ 1600").tag(i)
                                    } else {
                                        Text("≤ Max", comment: "ISO Auto's ceiling: up to the camera's highest ISO").tag(i)
                                    }
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .fixedSize()
                        }
                        .stable()
                    }
                }
                if !state.isManualExposure {
                    Button("EV 0", action: ControlProbe.action("EV 0", scope: probeScope) { send(.setExposureBias(0)) })
                    // The lock as a symbol with "AE": the words did not fit this row on a 320 pt phone. One Text, so the
                    // button has EV 0's shape (as a Label it showed the symbol only and became a round button beside
                    // EV 0's rounded rectangle, operator 2026-12-19).
                    Button(action: ControlProbe.action("AE lock", scope: probeScope) { send(.toggleExposureLock) }) {
                        Text("\(Image(systemName: state.isExposureLocked ? "lock.fill" : "lock.open")) AE")
                    }
                    .nightAwareTint(role: state.isExposureLocked ? .on : nil)
                    .accessibilityLabel(state.isExposureLocked ? "Unlock AE" : "Lock AE")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if state.isManualExposure {
                // Shutter on a log scale: equal slider steps = equal stops.
                ValueSlider(title: "Shutter", value: shutterPosition(state.exposureDuration), range: 0...1,
                            label: { shutterLabel(shutterDuration($0)) }) {
                    send(.setManualExposure(duration: shutterDuration($0), iso: nil))
                }
                if state.slowShutter?.isoAuto == true {
                    // ISO Auto: the camera picks ISO; the compensation is what it aims at.
                    ValueSlider(title: "EV", value: Double(state.exposureBias), range: -3...3,
                                label: { ShownNumber.signed($0, decimals: 1) }) {
                        send(.setExposureBias(Float($0)))
                    }
                } else {
                    ValueSlider(title: "ISO", value: Double(state.iso),
                                range: Double(state.minISO)...Double(max(state.maxISO, state.minISO + 1)),
                                label: { ShownNumber.fixed($0, decimals: 0) }) {
                        send(.setManualExposure(duration: nil, iso: Float($0)))
                    }
                }
            } else {
                HStack(spacing: 6) {
                    ValueSlider(title: "EV", value: Double(state.exposureBias), range: -3...3,
                                label: { ShownNumber.signed($0, decimals: 1) }) {
                        send(.setExposureBias(Float($0)))
                    }
                    // Metering (Design/Metering.md), beside the compensation it works with: a symbol button, so the
                    // row keeps its width on a 320 pt phone. Hidden for a camera phone on an older build.
                    if let raw = state.metering { meteringMenu(MeteringMode.from(raw)) }
                }
                // Hidden for a camera phone on an older build, which can't take the setting.
                if let fast = state.fastShooting {
                    HStack {
                        Text("Slowest").font(.caption).foregroundStyle(.themeDim)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        // Nine choices (1/15 … 1/2000, J14): a menu, as segments they do not fit a 320 pt row. A camera
                        // phone's own limit outside the list (an older build's) still shows as the nearest.
                        StableMenu(key: "slowest \(String(describing: fast.shutterLimit)) \(probeScope)") {
                            Picker("Slowest auto shutter", selection: ControlProbe.binding("Slowest auto shutter", scope: probeScope, Binding(
                                get: { ShutterLimit.choiceIndex(fast.shutterLimit) },
                                set: { send(.setShutterLimit(ShutterLimit.choices[$0])) }))) {
                                ForEach(ShutterLimit.choices.indices, id: \.self) { i in
                                    if let limit = ShutterLimit.choices[i] {
                                        Text(verbatim: ShutterLimit.label(limit)).tag(i)
                                    } else {
                                        Text("Any", comment: "Slowest auto shutter: no limit").tag(i)
                                    }
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .fixedSize()
                            .accessibilityIdentifier("shutterLimitPicker")
                        }
                        .stable()
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    /// The metering choice as a menu behind Apple's metering symbol (Design/Metering.md): Whole picture (in Scope the
    /// image inside the eyepiece circle), Centre-weighted, Spot (at the tap point), Protect highlights.
    private func meteringMenu(_ current: MeteringMode) -> some View {
        StableMenu(key: "metering \(current.rawValue) \(state.scopeMode ?? "scope") \(probeScope)") {
            Menu {
                Picker("Metering", selection: ControlProbe.binding("Metering", scope: probeScope,
                                                                   Binding(get: { current },
                                                                           set: { send(.setMetering($0.rawValue)) }))) {
                    ForEach(MeteringMode.allCases, id: \.self) { mode in
                        Label { Text(mode.shownName) } icon: { Image(systemName: mode.symbol) }
                            .tag(mode)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: current.symbol)
                    .font(.body)
                    .frame(width: 30, height: 28)
                    .contentShape(Rectangle())
            }
            .nightAwareTint(role: current == .whole ? nil : .on)
            .accessibilityLabel(Text("Metering"))
            .accessibilityValue(Text(current.shownName))
            .accessibilityIdentifier("meteringMenu")
        }
        .stable()
    }

    /// The manual shutter's value as the slider shows it, honest about the live view (J3): "1 s · live 1/15",
    /// "8 s · 8 × 1 s" (a Long exposure), with ISO Auto's chosen ISO.
    private func shutterLabel(_ d: Double) -> String {
        var text = formatShutter(d)
        if let slow = state.slowShutter, state.captureMode != .video {
            switch FullScreenGestureRules.liveNote(duration: d, deviceMax: slow.deviceMaxDuration, video: false) {
            case .none: break
            case .split:
                text += " · " + String(localized: "live 1/15", comment: "Manual shutter label: the live picture stays at 1/15 s while the photo uses the slower shutter")
            case .longExposure(let frames, let frame):
                text += " · \(frames) × \(SlowShutterRules.secondsText(frame)) s"
            }
            if slow.isoAuto { text += " · ISO \(Int(state.iso))" }
        }
        return text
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

    private func colourPanel(_ view: ColourView) -> some View {
        VStack(spacing: 10) {
            FitSegments(title: "Colour view", selection: ControlProbe.binding("Colour view", scope: probeScope, $colourView),
                        segments: ColourView.allCases.map { FitSegment(value: $0, label: $0.shownName) }, identifier: "colourViewPicker")

            switch view {
            case .whiteBalance: whiteBalanceView
            case .picture: pictureView
            }
        }
    }

    /// Picture adjustments: applied to saved photos, and to a live view set to Enhanced.
    private var pictureView: some View {
        let p = state.picture
        func update(_ change: (inout PictureSettings) -> Void) {
            var next = p
            change(&next)
            if next != p { send(.setPicture(next)) }
        }
        return VStack(spacing: 6) {
            HStack {
                Text("Haze").frame(width: 76, alignment: .leading)
                FitSegments(title: "Haze", selection: ControlProbe.binding("Haze", scope: probeScope,
                                                                           Binding(get: { p.haze }, set: { level in update { $0.haze = level } })),
                            segments: HazeLevel.allCases.map { FitSegment(value: $0, label: $0.shownName) }, identifier: "hazePicker")
            }
            HStack(spacing: 8) {
                Text("Detail \(p.detail) · Contrast \(p.contrast > 0 ? "+" : "")\(p.contrast) · Shadows \(p.shadows) · Highlights \(p.highlights)")
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(.themeDim)
                    .frame(maxWidth: .infinity, alignment: .leading)
                moreButton
            }
        }
    }

    /// Slider in whole steps (sends only when the step changes).
    private func stepSlider(_ title: LocalizedStringResource, _ value: Int, _ range: ClosedRange<Int>, signed: Bool,
                            onChange: @escaping (Int) -> Void) -> some View {
        ValueSlider(title: title, value: Double(value),
                    range: Double(range.lowerBound)...Double(range.upperBound),
                    label: { v in
                        let n = Int(v.rounded())
                        return signed && n > 0 ? "+\(n)" : "\(n)"
                    },
                    titleWidth: 76, labelWidth: 30) { v in
            onChange(Int(v.rounded()))
        }
    }

    private var whiteBalanceView: some View {
        VStack(spacing: 10) {
            FitSegments(title: "White balance", selection: ControlProbe.binding("White balance", scope: probeScope, Binding(
                get: { state.whiteBalance },
                set: { mode in
                    switch mode {
                    case .auto: send(.autoWhiteBalance)
                    case .locked: send(.lockWhiteBalance)
                    case .manual:
                        send(.setWhiteBalance(temperature: state.temperature, tint: state.tint))
                        // Manual is set with the Temp and Tint sliders, which are in the card.
                        openMore("Manual white balance chosen")
                    }
                }
            )), segments: WhiteBalanceMode.allCases.map { FitSegment(value: $0, label: $0.shownName) },
               identifier: "whiteBalancePicker")

            HStack(spacing: 8) {
                let kelvin = ShownNumber.fixed(Double(state.temperature), decimals: 0)
                let tint = ShownNumber.signed(Double(state.tint), decimals: 0)
                Text(state.whiteBalance == .manual ? "Set: \(kelvin)K, tint \(tint)" : "Measured: \(kelvin)K, tint \(tint)",
                     comment: "White balance now: colour temperature in kelvin, and tint")
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.themeDim)
                    .frame(maxWidth: .infinity, alignment: .leading)
                moreButton
            }
        }
    }

    /// White-balance presets beside the Temp slider (plan J7, WhiteBalancePreset.swift): one menu, so six names fit
    /// 320 pt in any language. Auto sends auto white balance; the others Manual at the preset's kelvin, tint 0, which the
    /// camera phone and every remote already send and save. The label reads the preset back from mode, kelvin and tint.
    private var whiteBalancePresetRow: some View {
        let current = WhiteBalancePreset.matching(auto: state.whiteBalance == .auto, manual: state.whiteBalance == .manual,
                                                  temperature: state.temperature, tint: state.tint)
        let label: String = current.map { String(localized: $0.shownName) }
            ?? (state.whiteBalance == .locked ? String(localized: WhiteBalanceMode.locked.shownName)
                : String(localized: "Custom", comment: "White balance preset menu: Temp or Tint set by hand, no preset"))
        return HStack(spacing: 8) {
            // "Light", not "Preset": the app's Presets are the shutter hold's configurations (Czech-Glossary.md).
            Text("Light", comment: "White balance: the preset menu's name (Daylight, Cloudy …): the kind of light")
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: 60, alignment: .leading)
            // Not rebuilt while open on the panel's per-picture redraws (StableMenu; stackRow's comment).
            StableMenu(key: "white balance preset \(label)") {
            Menu {
                ForEach(WhiteBalancePreset.allCases, id: \.self) { p in
                    Button {
                        if let k = p.kelvin {
                            send(.setWhiteBalance(temperature: k, tint: WhiteBalancePreset.tint))
                        } else {
                            send(.autoWhiteBalance)
                        }
                    } label: {
                        if let k = p.kelvin {
                            Text(verbatim: "\(String(localized: p.shownName)) · \(Int(k)) K")
                        } else {
                            Text(p.shownName)
                        }
                    }
                    .accessibilityIdentifier("whiteBalancePreset.\(p.rawValue)")
                }
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: label).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("whiteBalancePreset")
            }
            .stable()
        }
    }

    /// The Colour tab's sliders, in the More… card: Temp and Tint (Manual white balance), then the
    /// picture adjustments other than Haze.
    private var colourMore: some View {
        let p = state.picture
        func update(_ change: (inout PictureSettings) -> Void) {
            var next = p
            change(&next)
            if next != p { send(.setPicture(next)) }
        }
        let manual = state.whiteBalance == .manual
        return VStack(alignment: .leading, spacing: 8) {
            whiteBalancePresetRow
            Text(manual ? "White balance (Manual)" : "White balance: choose Manual to set these")
                .font(.caption).foregroundStyle(.themeDim)
            ValueSlider(title: "Temp", value: Double(state.temperature), range: 2500...10000,
                        label: { "\(ShownNumber.fixed($0, decimals: 0))K" }) {
                send(.setWhiteBalance(temperature: Float($0), tint: state.tint))
            }
            .disabled(!manual)
            ValueSlider(title: "Tint", value: Double(state.tint), range: -100...100,
                        label: { ShownNumber.signed($0, decimals: 0) }) {
                send(.setWhiteBalance(temperature: state.temperature, tint: Float($0)))
            }
            .disabled(!manual)
            Text("Picture adjustments (saved photos, and the Enhanced live view)")
                .font(.caption).foregroundStyle(.themeDim)
                .padding(.top, 4)
            stepSlider("Detail", p.detail, PictureSettings.detailRange, signed: false) { v in update { $0.detail = v } }
            ValueSlider(title: "Edge protection", value: Double(p.edgeProtectionStrength),
                        range: 0...Double(PictureSettings.edgeProtectionRange.upperBound),
                        label: { $0.rounded() == 0 ? "Off" : String(Int($0.rounded())) },
                        titleWidth: 96, labelWidth: 30) { v in
                let strength = Int(v.rounded())
                update { $0.edgeProtection = strength == 0 ? nil : strength }
            }
            stepSlider("Contrast", p.contrast, PictureSettings.contrastRange, signed: true) { v in update { $0.contrast = v } }
            stepSlider("Shadows", p.shadows, PictureSettings.shadowsRange, signed: false) { v in update { $0.shadows = v } }
            stepSlider("Highlights", p.highlights, PictureSettings.highlightsRange, signed: false) { v in update { $0.highlights = v } }
        }
    }

    // MARK: Zoom

    private var zoomPanel: some View {
        VStack(spacing: 10) {
            // From the lowest lens (0.5× with an ultra wide in No scope, E23) to the app's limit.
            let low = min(state.minZoom ?? 1, 1)
            ValueSlider(title: "Zoom", value: state.zoom, range: low...max(state.maxZoom, low + 0.01),
                        label: { "\(ShownNumber.fixed($0, decimals: 1))×" }) {
                send(.setZoom($0))
            }
            HStack {
                ForEach(Self.zoomButtons(state), id: \.self) { z in
                    let label = String(format: z == z.rounded() ? "%.0f×" : "%.1f×", z)
                    Button(action: ControlProbe.action("Zoom \(label)", scope: probeScope) {
                        // The release that ends the 1× hold is not also a tap to 1×.
                        if z == 1, canFitToEyepiece, !HoldCenter.shared.tapAllowed(.zoomOne) { return }
                        send(.setZoom(z))
                    }) {
                        Text(verbatim: "\(ShownNumber.upTo(z, decimals: 1))×")
                    }
                    // No scope: the lens in use is lit (E23).
                    .nightAwareTint(role: state.lensZooms != nil && state.shownScopeMode == .noScope && abs(state.zoom - z) < 0.05 ? .on : nil)
                    .accessibilityIdentifier(state.shownScopeMode == .noScope && state.lensZooms != nil ? "lens.\(label)" : "zoom.\(label)")
                    // Hold 1×: Fit to eyepiece (the camera phone says "No eyepiece ring seen" when there is none).
                    .holdAction(.zoomOne, name: "Fit to eyepiece", enabled: z == 1 && canFitToEyepiece && !sizingCopy) {
                        send(.fitZoomToEyepiece)
                        HoldCenter.log(.zoomOne, "fit to eyepiece sent, ring \(state.eyepieceRing == nil ? "not seen" : "seen")")
                    }
                }
                Spacer(minLength: 0)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            // The eyepiece's black ring (EyepieceRing.swift): one tap zooms just far enough to crop it away. Always shown
            // (as on Android; on-scope test 2026-12-25: at 60× it was hidden while the ring was not found, and the
            // operator had to guess with the slider); with a ring seen it shows the zoom it will set, without one the
            // tap says "No eyepiece ring seen". A circle well off the frame's centre needs extra zoom: the hint says
            // which way to move the phone on the adapter instead. An older camera phone: shown only with a ring.
            // Scope only (E23): No scope shows the lens in use in its place, so the tab keeps its height.
            if state.shownScopeMode == .noScope {
                HStack {
                    Label {
                        Text("Lens: \(String(localized: ScopeLens.Kind(rawValue: state.activeLens ?? "")?.shownName ?? ScopeLens.Kind.wide.shownName))",
                             comment: "Zoom tab in No scope mode: the camera lens in use now (ultra wide, wide, telephoto)")
                    } icon: {
                        Image(systemName: "camera.aperture")
                    }
                    .font(.caption)
                    .foregroundStyle(.themeDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier("activeLens")
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 28)
            } else if Self.showsFitToEyepiece(state) {
                HStack {
                    Button(action: ControlProbe.action("Fit to eyepiece", scope: probeScope) { send(.fitZoomToEyepiece) }) {
                        Group {
                            if let ring = state.eyepieceRing {
                                Label("Fit to eyepiece (\(ShownNumber.fixed(ring.fitZoom, decimals: 1))×)", systemImage: "circle.dashed.inset.filled")
                            } else {
                                Label("Fit to eyepiece", systemImage: "circle.dashed.inset.filled")
                            }
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    }
                    .accessibilityIdentifier("fitToEyepiece")
                    .scopeAidOnScreen(.fitToEyepiece, counted: !sizingCopy)
                    Spacer(minLength: 4)
                    if let ring = state.eyepieceRing {
                        if let hint = Self.ringHint(ring) {
                            Text(hint).font(.caption2).foregroundStyle(.themeDim)
                                .lineLimit(2).minimumScaleFactor(0.7)
                        }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    /// Where the circle sits when it is off the frame's centre enough to cost zoom (over 5% of the frame height). Which
    /// way the phone must move depends on the optics and is not yet measured (scope session planned), so the hint names
    /// the side and asks for re-centring rather than a direction.
    /// Measured on the operator's adapter (test plan step 2.4, 2026-12-25): turning the phone clockwise moves the round
    /// image right on the screen, so black on the left asks for a turn anticlockwise. Which way to slide the phone for
    /// black at the top or bottom is not measured yet, so those name the slide only. Upright-screen directions (the
    /// finder reads the portrait picture as shown). Same words as Android; logged by CameraModel.ringMeasured.
    /// Flip picture (FlipMode): the ring is measured on the flipped frames, so the side named is the side shown; the
    /// turn is chosen on the camera's own picture, because the turn moves the real image (Mirror and Turned round swap
    /// left and right, so "black on the left" then asks for a clockwise turn).
    static func ringHint(_ ring: EyepieceRingInfo) -> LocalizedStringResource? {
        let flip = ring.flipMode
        guard let shown = EyepieceRing.side(offsetX: ring.offsetX, offsetY: ring.offsetY) else { return nil }
        let turnClockwise = flip.physicalSide(ofShown: shown) == .blackRight
        switch shown {
        case .blackLeft:
            return turnClockwise ? "Black on the left: turn the phone a little clockwise"
                                 : "Black on the left: turn the phone a little anticlockwise"
        case .blackRight:
            return turnClockwise ? "Black on the right: turn the phone a little clockwise"
                                 : "Black on the right: turn the phone a little anticlockwise"
        case .blackTop: return "Black at the top: slide the phone in the adapter"
        case .blackBottom: return "Black at the bottom: slide the phone in the adapter"
        }
    }

    // MARK: Shoot (capture options)

    private var shootPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Three rows, like Focus, Expo and Zoom, so the picture keeps one size on every tab
            // (operator 2026-12-11 23:14). RAW, Stabilize video, Lucky's target, Stack's frames and
            // dark frames, and the mode notes are under More….
            // More… as text when the mode labels still fit beside it at the 75 % floor (FitSegments' ideal width is
            // that least width); otherwise as a "…" symbol. The long test language broke every mode label mid-word
            // beside the text (136 FAILED lines at 320 pt, 2026-12-15).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    modePicker
                    moreButton
                }
                HStack(spacing: 6) {
                    modePicker
                    moreButton(compact: true)
                        .onAppear {
                            guard !Self.loggedCompactMore else { return }
                            Self.loggedCompactMore = true  // once per launch: the row appears on every tab switch
                            CaptureDiagnostics.mark("layout: Shoot tab More… shown as a symbol, the mode labels need the room (language \(Locale.preferredLanguages.first ?? "?"))")
                        }
                }
            }
            repeatRow
            HStack(spacing: 8) {
                Text("Trigger")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 48, alignment: .leading)
                FitSegments(title: "Motion trigger", selection: ControlProbe.binding("Trigger", scope: probeScope,
                                                                                     Binding(get: { state.motionTrigger },
                                                                                             set: { send(.setMotionTrigger($0)) })),
                            segments: MotionSensitivity.allCases.map { FitSegment(value: $0, label: $0.shownName) },
                            identifier: "triggerPicker")
                // Armed: an on/off button (lit when on) so it fits beside the trigger at 320 pt.
                Toggle(isOn: ControlProbe.binding("Armed", scope: probeScope, enabled: state.motionTrigger != .off,
                                                  Binding(get: { state.isArmed }, set: { send(.setArmed($0)) }))) {
                    Text("Armed").lineLimit(1)
                }
                .toggleStyle(.button)
                .controlSize(.small)
                .disabled(state.motionTrigger == .off)
                .accessibilityLabel("Armed: shoot when something moves")
            }
        }
    }

    /// The Shoot tab's less-used settings, in the More… card.
    private var shootMore: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Build 5: Lucky's target and Stack's frame count and dark frames, for the mode chosen.
            if state.captureMode == .lucky {
                luckyTargetRow
            } else if state.captureMode == .stack, state.darkFramesSupported == true {
                stackRow
            }
            if let reason = rawUnavailableReason {
                Button(action: ControlProbe.action("RAW unavailable: \(reason.english)", scope: probeScope) {
                    rawNotice = reason
                }) {
                    HStack {
                        Text("RAW (DNG) too")
                        Spacer()
                        Image(systemName: "info.circle").accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue("Unavailable")
                .accessibilityHint("Shows why RAW is unavailable")
            } else {
                Toggle(isOn: ControlProbe.binding("RAW", scope: probeScope,
                                                  Binding(get: { state.rawEnabled }, set: { send(.setRaw($0)) }))) {
                    Text("RAW (DNG) too")
                }
                // J15: "RAW: Bayer / ProRAW" only where the camera phone has both (Pro iPhones), not in Stack (TIFF there).
                if state.rawEnabled, state.captureMode != .stack, let kind = state.rawKind,
                   RawRule.offersKindChoice(bayer: state.bayerRawSupported == true, proRAW: state.proRAWSupported == true) {
                    rawKindChoice(RawKind.from(kind))
                }
            }
            // J15: Full resolution (e.g. 48 MP) for Single photos, only where the camera phone's sensor has it.
            if let full = state.fullResolutionPixels, state.captureMode == .single {
                fullResolutionRow(full, on: PhotoResolution.from(state.photoResolution) == .full)
            }
            if let fast = state.fastShooting {
                if state.captureMode == .burst {
                    burstRow(fast.burst)
                    if let highSpeed = fast.highSpeedBurst {
                        Toggle("High-speed burst", isOn: Binding(
                            get: { highSpeed }, set: { send(.setHighSpeedBurst($0)) }
                        ))
                        .accessibilityIdentifier("highSpeedBurstToggle")
                    }
                } else if state.captureMode == .single {
                    Toggle("Fast shutter", isOn: Binding(
                        get: { fast.fastShutter }, set: { send(.setFastShutter($0)) }
                    ))
                    .accessibilityIdentifier("fastShutterToggle")
                }
                if let preCapture = fast.preCaptureSeconds, state.captureMode == .single || state.captureMode == .burst {
                    // A menu picker: not rebuilt while open on the panel's per-picture redraws (StableMenu; stackRow's comment).
                    StableMenu(key: "pre-capture \(preCapture)") {
                        Picker("Pre-capture", selection: Binding(
                            get: { preCapture }, set: { send(.setPreCapture($0)) }
                        )) {
                            ForEach(FrameBurstSettings.preCaptureChoices, id: \.self) { duration in
                                if duration == 0 {
                                    Text("Off", comment: "Pre-capture: off").tag(duration)
                                } else {
                                    Text("\(ShownNumber.fixed(duration, decimals: 1)) s", comment: "Pre-capture: seconds kept from before the press").tag(duration)
                                }
                            }
                        }
                        .accessibilityIdentifier("preCapturePicker")
                    }
                    .stable()
                }
                // J11: the sharpest live frame from just before the press, saved beside the photo (Burst, Single + Fast shutter).
                if let best = fast.preCaptureBest, state.captureMode == .burst || (state.captureMode == .single && fast.fastShutter) {
                    Toggle(isOn: Binding(get: { best }, set: { send(.setPreCaptureBest($0)) })) {
                        Text("Sharpest from before the press")
                    }
                    .accessibilityIdentifier("preCaptureBestToggle")
                }
                // J11: video pre-roll, the last seconds before the press kept in the clip.
                if let preRoll = fast.preRollSeconds, state.captureMode == .video {
                    StableMenu(key: "pre-roll \(preRoll)") {
                        Picker("Pre-roll", selection: Binding(
                            get: { preRoll }, set: { send(.setPreRoll($0)) }
                        )) {
                            ForEach(PreRollRules.offered, id: \.self) { seconds in
                                if seconds == 0 {
                                    Text("Off", comment: "Video pre-roll: off").tag(seconds)
                                } else {
                                    Text("\(seconds) s", comment: "Video pre-roll: seconds kept from before the press").tag(seconds)
                                }
                            }
                        }
                        .disabled(state.isRecording)
                        .accessibilityIdentifier("preRollPicker")
                    }
                    .stable()
                }
            }
            // Exposure bracketing (Design/Bracketing.md): Single's drive option, offered only by a camera phone that has it.
            if let b = state.bracket, state.captureMode == .single {
                bracketRows(b)
            }
            // Photos' aspect ratio (Design/Aspect-Ratio.md): offered only by a camera phone that has it.
            if let raw = state.aspectRatio {
                aspectRatioRow(AspectRatio.from(raw))
            }
            // Video settings (Design/Video-Settings.md) from a camera phone that has them; the old switch otherwise.
            if let video = state.videoSettings {
                if state.captureMode == .video {
                    VideoSettingsRow(settings: video, locked: state.isRecording) { showVideoSettings = true }
                }
            } else {
                Toggle(isOn: ControlProbe.binding("Stabilize video", scope: probeScope, enabled: !state.isRecording,
                                                  Binding(get: { state.stabilizeVideo }, set: { send(.setStabilizeVideo($0)) }))) {
                    Text("Stabilize video")
                }
                .disabled(state.isRecording)
            }
            // Camera phone only: off for a mount whose clamp presses the volume buttons (2026-12-26).
            // One "Side buttons" row: Off / Photo / Photo + hold lock (J6: a short press of volume up stays the shutter;
            // a 0.5 s hold locks or unlocks focus and exposure). One row instead of two switches, as on Android, where the
            // two switches pushed Aspect ratio under the More… card's footer at 320 dp (build 13 merge).
            if let sideButtons {
                StableMenu(key: "side-buttons \(sideButtons.wrappedValue) \(volumeHold)") {
                    Picker(selection: Binding(
                        get: { SideButtonsChoice.index(sideButtons: sideButtons.wrappedValue, volumeHold: volumeHold) },
                        set: { i in
                            let next = SideButtonsChoice.settings(i, volumeHoldNow: volumeHold)
                            if next.sideButtons != sideButtons.wrappedValue { sideButtons.wrappedValue = next.sideButtons }
                            if next.volumeHold != volumeHold { volumeHold = next.volumeHold }
                        })) {
                        Text("Off", comment: "Side buttons: they do not take photos").tag(0)
                        Text("Photo", comment: "Side buttons: a press takes the photo").tag(1)
                        Text("Photo + hold lock",
                             comment: "Side buttons: a press takes the photo; holding volume up 0.5 s toggles the AE/AF lock").tag(2)
                    } label: {
                        Text("Side buttons", comment: "Shoot → More… row: what the volume buttons do")
                    }
                    .accessibilityIdentifier("sideButtonsPicker")
                }
                .stable()
                .onChange(of: volumeHold) { _, on in
                    CaptureDiagnostics.mark("volume up hold to lock: \(on ? "on" : "off (volume up is only the shutter)") (camera phone) [VOLUME_HOLD]")
                }
            }
            // Camera phone only, where iOS allows silent photos (not in regions that require the sound, release plan R4).
            if let shutterSound {
                Toggle(isOn: shutterSound) {
                    Text("Shutter sound")
                }
                .accessibilityIdentifier("shutterSoundToggle")
            }
            Text(shootNote)
                .font(.caption)
                .foregroundStyle(.themeDim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .alert("RAW unavailable", isPresented: Binding(get: { rawNotice != nil }, set: { if !$0 { rawNotice = nil } }),
               presenting: rawNotice) { _ in
            Button("OK", role: .cancel) { rawNotice = nil }
        } message: { (notice: LocalizedStringResource) in
            Text(notice)
        }
    }

    /// "Bracket [3 photos ▾]" and, when on, "Step [1 EV ▾]" (Design/Bracketing.md): each press takes the photos around
    /// the exposure now (the metered one first, then under and over), each saved on its own.
    private func bracketRows(_ b: BracketSettings) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Bracket").lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                // One menu for both kinds (E14): Off, 3 or 5 exposures, or a focus bracket of 3, 5 or 9 photos, so the
                // crowded More… card gains no row. A camera phone from before E14 sends no focusShots: exposure only.
                StableMenu(key: "bracket shots \(b.menuValue) \(probeScope)") {
                    Picker("Bracket", selection: ControlProbe.binding("Bracket", scope: probeScope, Binding(
                        get: { b.menuValue },
                        set: { send(.setBracket(b.choosing(menu: $0))) }))) {
                        ForEach(state.focusBracketOffered ? BracketSettings.menuChoices : BracketSettings.shotChoices, id: \.self) { v in
                            Text(v < 0 ? BracketSettings.shownFocusShots(-v) : BracketSettings.shownShots(v)).tag(v)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("bracketPicker")
                }
                .stable()
            }
            if b.isOn {
                HStack {
                    Text("Step").lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    StableMenu(key: "bracket step \(b.stepThirds) \(probeScope)") {
                        Picker("Bracket step", selection: ControlProbe.binding("Bracket step", scope: probeScope, Binding(
                            get: { b.stepThirds },
                            set: { var n = b; n.stepThirds = $0; send(.setBracket(n.clamped)) }))) {
                            ForEach(BracketSettings.stepChoices, id: \.self) { t in
                                Text(verbatim: BracketSettings.stepText(t)).tag(t)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityIdentifier("bracketStepPicker")
                    }
                    .stable()
                    // Merge bracket (E3) on the Step row, so the card gains no row: one merged photo after each bracket.
                    if state.focusBracketOffered {
                        Spacer(minLength: 8)
                        Text("Merge", comment: "Shoot → More…: Merge bracket switch, beside the bracket's Step")
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Toggle(isOn: ControlProbe.binding("Merge bracket", scope: probeScope, Binding(
                            get: { b.merge == true },
                            set: { var n = b; n.merge = $0 ? true : nil; send(.setBracket(n.clamped)) }))) {
                            Text("Merge bracket", comment: "VoiceOver name of the Merge switch beside the bracket's Step")
                        }
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityIdentifier("bracketMergeToggle")
                    }
                }
            }
        }
    }

    /// "Aspect ratio [16:9 ▾]" with "Photos only: …" below while a crop is chosen (Design/Aspect-Ratio.md): 4:3, 3:2, 16:9, 1:1, and in Scope
    /// Eyepiece square. Photos are cropped when saved; the live pictures dim what is left out.
    private func aspectRatioRow(_ current: AspectRatio) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Aspect ratio")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                // A menu picker: not rebuilt while open on the panel's per-picture redraws (StableMenu; stackRow's comment).
                StableMenu(key: "aspect ratio \(current.rawValue) \(state.scopeMode ?? "scope") \(probeScope)") {
                    Picker("Aspect ratio", selection: ControlProbe.binding("Aspect ratio", scope: probeScope,
                                                                           Binding(get: { current },
                                                                                   set: { send(.setAspectRatio($0.rawValue)) }))) {
                        ForEach(AspectRatio.offered(scopeMode: state.scopeMode), id: \.self) { ratio in
                            Text(verbatim: ratio.shownName).tag(ratio)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("aspectRatioPicker")
                }
                .stable()
            }
            // While a crop is chosen only (build 13 layout fixes: the Android card ran past 320 dp with it always shown;
            // the same rule on both).
            if current != .standard {
                Text("Photos only: video and timelapse keep the whole picture.")
                    .font(.caption)
                    .foregroundStyle(.themeDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "RAW  [Bayer ▾]" (J15): the sensor's own data, or Apple ProRAW (processed, larger, works zoomed).
    private func rawKindChoice(_ current: RawKind) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("RAW kind")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                StableMenu(key: "raw kind \(current.rawValue) \(probeScope)") {
                    Picker("RAW kind", selection: ControlProbe.binding("RAW kind", scope: probeScope,
                                                                       Binding(get: { current },
                                                                               set: { send(.setRawKind($0.rawValue)) }))) {
                        Text(verbatim: "Bayer").tag(RawKind.bayer)
                        Text(verbatim: "ProRAW").tag(RawKind.proRAW)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("rawKindPicker")
                }
                .stable()
            }
            Text(current == .proRAW
                 ? "ProRAW: processed like a normal photo, works zoomed in; about 25 MB a photo (more at full resolution)."
                 : "Bayer: the sensor’s own data, unprocessed; about 12 MB a photo; at 1× only (zoomed in: the whole sensor at 1×).")
                .font(.caption)
                .foregroundStyle(.themeDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// J15 (fullResolutionPixels = the camera phone's largest size, e.g. 8064 x 6048): in No scope a size choice
    /// "Resolution [12 MP ▾]"; in Scope a "Full resolution (48 MP)" switch with the note that a scope adds size, not detail.
    @ViewBuilder
    private func fullResolutionRow(_ full: PixelSize, on: Bool) -> some View {
        let set = { (choice: PhotoResolution) in send(.setPhotoResolution(choice.rawValue)) }
        if state.shownScopeMode == .noScope {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Resolution")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    StableMenu(key: "resolution \(on) \(probeScope)") {
                        Picker("Resolution", selection: ControlProbe.binding("Resolution", scope: probeScope,
                                                                             Binding(get: { on ? PhotoResolution.full : .standard },
                                                                                     set: { set($0) }))) {
                            Text("Standard (12 MP)").tag(PhotoResolution.standard)
                            Text("Full (\(full.megapixels) MP)", comment: "Photo size choice: the sensor's full resolution in megapixels").tag(PhotoResolution.full)
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityIdentifier("resolutionPicker")
                    }
                    .stable()
                }
                Text("Single photos. Full resolution makes larger files and saves more slowly.")
                    .font(.caption)
                    .foregroundStyle(.themeDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Toggle(isOn: ControlProbe.binding("Full resolution", scope: probeScope,
                                                  Binding(get: { on }, set: { set($0 ? .full : .standard) }))) {
                    Text("Full resolution (\(full.megapixels) MP)", comment: "Scope: switch for the sensor's full resolution in megapixels")
                }
                .accessibilityIdentifier("fullResolutionToggle")
                Text("Through a scope this adds size, not detail: the eyepiece limits what the sensor can record.")
                    .font(.caption)
                    .foregroundStyle(.themeDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var rawUnavailableReason: LocalizedStringResource? {
        // J15: RAW in Single, Burst and Stack (a 16-bit TIFF there); Video and Lucky use the live picture.
        if state.captureMode == .video || state.captureMode == .lucky {
            return LocalizedStringResource("RAW is unavailable in \(state.captureMode.shownName) mode. Choose Single, Burst or Stack in Shoot.",
                                           comment: "The argument is a shooting mode (Video, Lucky)")
        }
        if state.captureMode == .stack { return nil }
        return state.rawSupported ? nil : "The connected camera doesn’t support RAW capture."
    }

    /// "Frames [12 ▾]   Dark [1/4 s ISO 800 … ▾]": Stack's frame count (12 = today's Stack, more = long astro
    /// stack) and its dark frames (build 5).
    private var stackRow: some View {
        HStack {
            Text("Frames")
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 60, alignment: .leading)
            // The panel is drawn again with every live picture on the remote: StableMenu keeps these menus from being
            // rebuilt while open (the Repeat sheet's cause, build 10 regression run 2). The key holds what they show.
            if let frames = state.stackFrames {
                StableMenu(key: "stack frames \(frames) busy \(state.isBusy) \(probeScope)") {
                    Picker("Stack frames", selection: ControlProbe.binding("Stack frames", scope: probeScope, enabled: !state.isBusy,
                                                                           Binding(get: { frames }, set: { send(.setStackFrames($0)) }))) {
                        ForEach(CameraModel.stackFrameChoices, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                    .disabled(state.isBusy)
                }
                .stable()
            }
            Spacer(minLength: 4)
            Text("Dark")
                .lineLimit(1)
            StableMenu(key: "dark \(String(describing: state.darkFrame)) busy \(state.isBusy) \(probeScope)") {
                Menu {
                    Button("Take dark frames (cap the scope first)", systemImage: "circle.slash",
                           action: ControlProbe.action("Take dark frames", scope: probeScope, enabled: !state.isBusy) { send(.darkFrames(take: true)) })
                    if state.darkFrame != nil {
                        Button("Remove dark frames", systemImage: "trash", role: .destructive,
                               action: ControlProbe.action("Remove dark frames", scope: probeScope) { send(.darkFrames(take: false)) })
                    }
                } label: {
                    Text(state.darkFrame == nil ? "None ▾" : "Kept ▾", comment: "Dark frames menu: none kept or kept").lineLimit(1)
                }
                .disabled(state.isBusy)
                .accessibilityLabel("Dark frames")
                .accessibilityValue(Text(state.darkFrame?.shownSummary ?? "None kept"))
            }
            .stable()
        }
    }

    /// "Target [Whole picture | Small bright object]" and under it what the chosen one is for ("Moon, landscape, large
    /// subjects"): Lucky mode's target (build 5; names E30, were Moon / Planet).
    private var luckyTargetRow: some View {
        let target = state.luckyTarget ?? .moon
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Target")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 60, alignment: .leading)
                FitSegments(title: "Lucky target", selection: ControlProbe.binding("Lucky target", scope: probeScope, enabled: !state.isCapturing,
                                                                                   Binding(get: { target },
                                                                                           set: { send(.setLuckyTarget($0)) })),
                            segments: LuckyImaging.Target.allCases.map { FitSegment(value: $0, label: $0.shownName) },
                            identifier: "luckyTargetPicker")
                .disabled(state.isCapturing)
            }
            Text(target.shownHint)
                .font(.caption)
                .foregroundStyle(.themeDim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 68)
                .accessibilityIdentifier("luckyTargetHint")
        }
    }

    private var modePicker: some View {
        FitSegments(title: "Mode", selection: ControlProbe.binding("Mode", scope: probeScope, enabled: !(state.isRecording || state.isRepeating),
                                                                   Binding(get: { state.captureMode }, set: { send(.setCaptureMode($0)) })),
                    segments: CaptureMode.offered(cameraHasLucky: state.luckyTarget != nil).map { FitSegment(value: $0, label: $0.shownName) },
                    identifier: "modePicker")
        .disabled(state.isRecording || state.isRepeating)
        .accessibilityLabel("Mode")
    }

    /// "Repeat  Every 10 s · 30 photos  ›": opens the Repeat settings. Not in Video mode.
    private var repeatRow: some View {
        Button(action: ControlProbe.action("Repeat", scope: probeScope, enabled: !(state.captureMode == .video || state.isRepeating)) {
            showRepeat = true
        }) {
            HStack {
                // At least 60 pt, wider when a language needs it (German "Wiederholen" was cut at 60 pt, Build 7
                // language run); the summary beside it scales instead. The photo above is not affected.
                Text("Repeat")
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: 60, alignment: .leading)
                    .foregroundStyle(.themeText)
                Text(state.captureMode == .video ? "Not in Video mode" : state.repeatSettings.shownSummary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.themeDim)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.themeDim)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(state.captureMode == .video || state.isRepeating)
        .accessibilityLabel("Repeat")
        .accessibilityValue(Text(state.captureMode == .video ? "Not in Video mode" : state.repeatSettings.shownSummary))
    }

    /// "Burst  15 shots [-|+]  Keep 3 ▾": shots taken (5–30) and sharpest kept (1–10 or all).
    private func burstRow(_ b: BurstSettings) -> some View {
        HStack(spacing: 6) {
            Text("Burst").lineLimit(1).frame(width: 60, alignment: .leading)
            Stepper(value: Binding(get: { b.shots }, set: { send(.setBurst(shots: $0, keep: b.keep)) }),
                    in: BurstSettings.shotRange) {
                Text("\(b.shots) shots").monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
            .accessibilityIdentifier("burstShotsStepper")
            // Not rebuilt while open on the panel's per-picture redraws (StableMenu; stackRow's comment).
            StableMenu(key: "burst keep \(b.shots) \(b.keep) \(b.keepsAll)") {
                Picker("Keep", selection: Binding(get: { b.keepsAll ? BurstSettings.keepAll : b.keep },
                                                  set: { send(.setBurst(shots: b.shots, keep: $0)) })) {
                    ForEach(Array(BurstSettings.keepRange).filter { $0 < b.shots }, id: \.self) { Text("Keep \($0)").tag($0) }
                    Text("Keep all").tag(BurstSettings.keepAll)
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("burstKeepPicker")
            }
            .stable()
        }
        .controlSize(.small)
    }

    private var shootNote: LocalizedStringResource {
        switch state.captureMode {
        case .burst:
            let b = state.fastShooting?.burst ?? .standard
            let live = state.fastShooting?.highSpeedBurst == true
            switch (live, b.keepsAll) {
            case (true, true):
                return "Burst takes \(b.shots) lower-resolution live frames and keeps them all. Saving runs behind the shutter. No RAW in burst."
            case (true, false):
                return "Burst takes \(b.shots) lower-resolution live frames and keeps the \(b.keep) sharpest. Saving runs behind the shutter. No RAW in burst."
            case (false, true):
                return "Burst takes \(b.shots) full-resolution photos and keeps them all. Saving runs behind the shutter. With RAW on, each kept photo has its RAW (up to 10 photos, at 1×)."
            case (false, false):
                return "Burst takes \(b.shots) full-resolution photos and keeps the \(b.keep) sharpest. Saving runs behind the shutter. With RAW on, each kept photo has its RAW (up to 10 photos, at 1×)."
            }
        case .stack:
            if let n = state.stackFrames, n > CameraModel.stackCount {
                if let dark = state.darkFrame {
                    return "Long stack: \(n) frames combined as they arrive, lined up on the stars (or the scene). The shutter stops it and keeps what was combined. Dark: \(dark.shownSummary)."
                }
                return "Long stack: \(n) frames combined as they arrive, lined up on the stars (or the scene). The shutter stops it and keeps what was combined. Dark: none kept."
            }
            return "Stack combines the \(CameraModel.stackKeep) sharpest of \(CameraModel.stackCount) photos into one with much less grain. Still subjects only. With RAW on, also saved as a 16-bit TIFF."
        case .video:
            return "The shutter starts and stops a video (no sound). Stabilizing smooths shake but crops slightly."
        case .lucky:
            let t = state.luckyTarget ?? .moon
            let keep = LuckyImaging.keepCount(of: t.frameCount, fraction: t.keepFraction)
            // No target named here (E30): the target row says what each is for.
            return "Lucky takes \(t.frameCount) frames from the live picture, lines up the \(keep) sharpest and combines them. Use 1/100 s or faster; keep the subject centred."
        case .single:
            if let b = state.bracket, b.isOn {
                if b.mergesExposures {
                    return "Bracket: each press takes \(b.shots) photos, the metered one first, then darker and brighter by \(BracketSettings.stepText(b.stepThirds)) steps, each saved on its own, plus one merged photo (experimental). No RAW."
                }
                return "Bracket: each press takes \(b.shots) photos, the metered one first, then darker and brighter by \(BracketSettings.stepText(b.stepThirds)) steps. Each is saved on its own. No RAW."
            }
            if let b = state.bracket, b.isFocusOn {
                if state.shownScopeMode == .noScope {
                    return "Focus bracket: each press takes \(b.focusShots ?? 3) photos from near to far around the focus now, in wider steps (No scope). Each is saved on its own. No RAW."
                }
                return "Focus bracket: each press takes \(b.focusShots ?? 3) photos from near to far around the focus now, in small steps (Scope). Each is saved on its own. No RAW."
            }
        }
        if state.fastShooting?.fastShutter == true, !state.rawEnabled {
            return "Fast shutter: each photo is taken with less processing, so the next can follow sooner. Slightly more grain."
        }
        if !state.rawSupported { return "RAW isn't available on this camera." }
        // J15: the kind this camera phone takes (RawRule.kind) decides what zoom does to the RAW.
        let kind = RawRule.kind(chosen: RawKind.from(state.rawKind), bayer: state.bayerRawSupported ?? state.rawSupported,
                                proRAW: state.proRAWSupported == true)
        if state.rawEnabled && kind == .proRAW {
            return "ProRAW keeps a processed RAW of what you see, zoom included. Picture adjustments apply to the normal photo only."
        }
        // iOS takes Bayer RAW only at 1x: zoomed in, Scope takes the whole sensor at 1x right after the photo; No scope
        // (its camera switches lenses) saves the photo without RAW.
        if state.rawEnabled && state.zoom > 1.001 {
            if state.shownScopeMode == .scope && state.rawKind != nil {
                return "Zoomed in, the RAW is the whole sensor at 1×, taken right after the photo (the picture shows 1× for a moment)."
            }
            return "RAW is only taken at 1× zoom. At \(ShownNumber.fixed(state.zoom, decimals: 1))× photos are saved without RAW."
        }
        if state.rawEnabled { return "RAW keeps the full, unzoomed, unprocessed frame. Picture adjustments apply to the normal photo only." }
        return "Picture adjustments (Colour → Picture) are applied to every saved photo."
    }

    // MARK: Shutter

    /// What the last-photo slot shows and opens: the remote's thumbnail (opens its photo), else the Review symbol.
    private var reviewSlot: (look: HoldMenuButton.Look, identifier: String?, label: String, open: () -> Void)? {
        if let reviewThumbnail, let onShowReview {
            return (.thumbnail(reviewThumbnail), nil, String(localized: "Last photo"), onShowReview)
        }
        if let onOpenReview {
            return (.tile("photo.on.rectangle.angled"), "shutter.review", String(localized: "Review photos"), onOpenReview)
        }
        return nil
    }

    private var shutterRow: some View {
        HStack(spacing: 8) {
            // Mounting mode (Design/Mounting-Mode.md): one tap, on either phone; only offered by a camera phone that has it.
            if state.mountingSupported == true {
                MountingButton {
                    CaptureDiagnostics.mark("mounting: Mounting button tapped [MOUNTING_BUTTON]")
                    send(.setMounting(true))
                }
            }
            // The timer takes whatever width is left, so the row fits any screen, including
            // Display Zoom (320 pt wide). "Steady" is a hand symbol, the same one the shutter
            // shows while it waits; the word does not fit its segment on a 390 pt phone.
            FitSegments(title: "Timer", selection: ControlProbe.binding("Timer", $timerSeconds),
                        segments: [FitSegment(value: 0, label: "Off"), FitSegment(value: 2, label: "2s"), FitSegment(value: 5, label: "5s"),
                                   FitSegment(value: CameraModel.steadyDelay, label: "Steady", systemImage: "hand.raised")],
                        identifier: "timerPicker")
            .frame(maxWidth: .infinity)
            ShutterButton(state: state, presets: shutterPresets) { send(state.shutterCommand(delay: timerSeconds)) }
                .hitCheckTarget("Shutter")
            // Last-photo thumbnail (remote) or an empty slot of the same width.
            Group {
                // With the hold: tap = Review, hold = the last photo's menu, anchored on the slot (HoldMenuButton; a
                // confirmationDialog on the whole screen never appeared on iOS 26, build 9 device run).
                if let lastPhotoMenu, !sizingCopy, let slot = reviewSlot {
                    HoldMenuButton(look: slot.look, identifier: slot.identifier, label: slot.label,
                                   hold: .lastPhoto, holdName: String(localized: "Delete, flag, reject or share"),
                                   menuOnTap: false, onTap: slot.open, rows: lastPhotoMenu,
                                   log: { HoldCenter.log(.lastPhoto, $0) })
                } else if let reviewThumbnail, let onShowReview {
                    Button {
                        guard HoldCenter.shared.tapAllowed(.lastPhoto) else { return }
                        onShowReview()
                    } label: {
                        Image(uiImage: reviewThumbnail)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.themeText.opacity(0.6), lineWidth: 1))
                    }
                    .accessibilityLabel("Last photo")
                } else if let onOpenReview {
                    Button {
                        guard HoldCenter.shared.tapAllowed(.lastPhoto) else { return }
                        onOpenReview()
                    } label: {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.title2)
                            .frame(width: 44, height: 44)
                            .background(.themeText.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .accessibilityLabel("Review photos")
                    .accessibilityIdentifier("shutter.review")
                } else {
                    Color.clear
                }
            }
            .frame(width: 44, height: 44)
            // No scope on the camera phone: the last photo turns with the hold (HoldIconTurn.swift; 0 on the remote).
            .turnsWithHold()
        }
    }
}

/// Round shutter button; shows the countdown, a hand while waiting for steady, or the burst/stack frame count.
/// In video mode the centre is red, and becomes a red stop square while recording.
struct ShutterButton: View {
    let state: RemoteState
    /// The shutter's hold: the preset list (PresetHold.swift); nil: no hold.
    var presets: ShutterPresets? = nil
    let action: () -> Void

    /// The preset list is open, and a hold fired during the press now ending: neither lets a tap take a photo
    /// (ShutterHold, PressAndHold.swift).
    @State private var presetsOpen = false
    @State private var heldThisPress = false

    /// Pressed, and the camera hasn't confirmed yet: greyed and ignoring presses, so a slow
    /// reply never invites a second press. Clears when the camera's state changes or after 1.5 s.
    @State private var pending = false
    @State private var pressCount = 0
    /// Question shown before a video, stack or Repeat run starts on a too-hot, empty or full phone.
    @State private var preflight: LocalizedStringResource?

    /// A plain photo press (Single or Burst, no Repeat run or recording): it never waits for the
    /// camera's reply, so taps go through as fast as they come (operator, field test 2026-12-12:
    /// "the button still reacts too slow"; the remote's button sat greyed 0.6-1.4 s between taps
    /// while the camera was ready again after 0.2 s). The camera refuses (and logs) what it can't take.
    private var photoPress: Bool {
        (state.captureMode == .single || state.captureMode == .burst)
            && !state.isRecording && !state.isRepeating && !state.repeatSettings.enabled
    }

    /// Busy in a way a tap can't get past (timer counting, waiting for steady).
    private var blocked: Bool {
        if mounting { return true }
        return photoPress ? (state.countdown != nil || state.isWaitingForSteady) : ((state.isBusy && !stoppable) || pending)
    }

    /// Mounting mode on the camera phone: the shutter is off (a lock in it; the remote's full screen shows only this).
    private var mounting: Bool { state.mounting == true }

    /// A Repeat run or a long stack (build 5) is running: the shutter stops it.
    private var stoppable: Bool { state.isRepeating || state.isLongStacking == true }

    var body: some View {
        Button(action: ControlProbe.action("Shutter", enabled: !blocked, tapped)) {
            ZStack {
                // The theme's Text colour (white on the dark themes, black on Daylight's white panel); red is Error.
                Circle().strokeBorder(.themeText, lineWidth: 4)
                if (state.isRecording || stoppable) && !pending {
                    RoundedRectangle(cornerRadius: 6).fill(.themeError).frame(width: 26, height: 26)
                } else {
                    Circle().fill(blocked ? .themeDim : (state.captureMode == .video ? .themeError : .themeText))
                        .padding(6)
                }
                Group {
                    if mounting {
                        Image(systemName: "lock.fill").font(.title2)
                    } else if let n = state.countdown {
                        Text("\(n)").font(.title.bold())
                    } else if state.isWaitingForSteady {
                        Image(systemName: "hand.raised.fill").font(.title2)
                    } else if let shot = state.burstProgress {
                        Text("\(shot)").font(.title2.bold())
                    }
                }
                .foregroundStyle(.themeInk(on: .text))
                // No scope on the camera phone: turned with the hold (HoldIconTurn.swift; 0 on the remote).
                .turnsWithHold()
            }
            .frame(width: 64, height: 64)
            // Video pre-roll armed (J11): the last seconds are being kept; a press saves them with what follows.
            .overlay(alignment: .top) {
                if state.fastShooting?.preRollArmed == true && !state.isRecording && !mounting {
                    Text("Pre-roll armed")
                        .font(.caption2.bold())
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(.themeInk(on: .error))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(.themeError))
                        .offset(y: -14)
                        .accessibilityIdentifier("preRollArmedBadge")
                }
            }
            // Photos still being saved behind the shutter (the shutter stays usable).
            .overlay(alignment: .topTrailing) {
                if let saving = state.pendingSaves, saving > 0 {
                    Text("\(saving)")
                        .font(.caption2.bold())
                        .foregroundStyle(.themeInk(on: .on))
                        .padding(4)
                        .background(Circle().fill(.themeOn))
                        .offset(x: 6, y: -6)
                        .accessibilityLabel("\(saving) saving")
                }
            }
        }
        // Hold: the preset list (Design/Press-And-Hold.md). Not while mounting (the shutter is off) or an older
        // camera phone without saved settings.
        .modifier(PresetHoldModifier(presets: presets,
                                     enabled: ShutterHold.offered(hasSetups: presets != nil, mounting: mounting),
                                     open: $presetsOpen, heldThisPress: $heldThisPress))
        // During a Repeat run Stop stays available even while one of its shots is being taken.
        .disabled(blocked)
        // The camera confirmed (started, finished, began/stopped recording or a run): ready again.
        .onChange(of: state.isBusy) { _, _ in pending = false }
        .onChange(of: state.shotsTaken) { _, _ in pending = false }
        .onChange(of: state.isRecording) { _, _ in pending = false }
        .onChange(of: state.isRepeating) { _, _ in pending = false }
        .accessibilityLabel(mounting ? "Shutter off (mounting)"
                            : state.isRecording ? "Stop recording"
                            : state.isRepeating ? "Stop repeat"
                            : state.captureMode == .video ? "Record"
                            : state.repeatSettings.enabled ? "Start repeat" : "Shutter")
        .alert(Text(preflight ?? ""), isPresented: Binding(get: { preflight != nil }, set: { if !$0 { preflight = nil } })) {
            Button("Start anyway") {
                CaptureDiagnostics.mark("preflight: started anyway")
                preflight = nil
                press()
            }
            Button("Cancel", role: .cancel) {
                CaptureDiagnostics.mark("preflight: cancelled")
                preflight = nil
            }
        } message: {
            Text("The phone may stop recording or fail to save.")
        }
    }

    private func tapped() {
        // The release that ends the presets hold is no shutter press (the shutter is where a stray tap costs a shot).
        let gate = HoldCenter.shared.tapAllowed(.presets)
        guard gate, ShutterHold.tapTakesPhoto(holdFiredThisPress: heldThisPress, listOpen: presetsOpen) else {
            CaptureDiagnostics.mark("shutter tap ignored: it ended the presets hold (list \(presetsOpen ? "open" : "closed"))")
            heldThisPress = false
            return
        }
        if photoPress {
            CaptureDiagnostics.mark("shutter tapped (photo, sent at once)")
            if let question = state.shownPreflightQuestion(for: state.shutterCommand(delay: 0)) {
                CaptureDiagnostics.mark("preflight asked: \(question.english)")
                preflight = question
                return
            }
            action()
            return
        }
        guard !pending else {
            CaptureDiagnostics.mark("shutter press ignored: waiting for the camera to confirm the last press")
            return
        }
        if let question = state.shownPreflightQuestion(for: state.shutterCommand(delay: 0)) {
            CaptureDiagnostics.mark("preflight asked: \(question.english)")
            preflight = question
            return
        }
        press()
    }

    private func press() {
        pending = true
        pressCount += 1
        let press = pressCount
        action()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if pressCount == press { pending = false }
        }
    }
}

/// Repeat settings (sheet from the Shoot tab). Shows the camera's current settings and sends
/// each change as a whole (set-style, so repeats are harmless). Read-only while a run is going.
/// Equatable (used with .equatable()): drawn again only when the settings or the lock change. The screen around it
/// redraws with every live picture and camera state packet; on the iPad remote that rebuilt the open Every menu about
/// ten times a second, the app never went idle (each XCUITest action waited its full 60 s), the "30 s" choice never
/// landed and Repeat was left on (build 10 regression run 2, 2026-12-27; StableMenu.swift has the same reason for the
/// top-bar menus). `send` is not compared: it calls into the same camera or link every time. The self-check counts
/// redraws with nothing changed and logs an error when they keep coming (RedrawRateWatch.swift).
struct RepeatPanel: View, Equatable {
    static func == (a: Self, b: Self) -> Bool {
        !StableMenu<EmptyView>.unstable && a.settings == b.settings && a.locked == b.locked
    }

    let settings: RepeatSettings
    let locked: Bool
    let send: (RemoteCommand) -> Void
    @Environment(\.dismiss) private var dismiss
    /// The interval is a custom value rather than a preset (or the user chose Custom).
    @State private var custom = false
    /// Redraw self-check (StableMenu.swift SheetRedrawMeter).
    @State private var redraws = SheetRedrawMeter(name: "Repeat sheet", code: "REPEAT_SHEET_REDRAWS")

    private func update(_ change: (inout RepeatSettings) -> Void) {
        var next = settings
        change(&next)
        next = next.clamped
        if next != settings { send(.setRepeat(next)) }
    }

    /// Custom interval steps: 1 s below 1 min, 10 s below 10 min, then 1 min.
    private func step(_ seconds: Int, up: Bool) -> Int {
        let size = seconds < 60 || (!up && seconds == 60) ? 1
            : seconds < 600 || (!up && seconds == 600) ? 10 : 60
        return up ? seconds + size : seconds - size
    }

    var body: some View {
        // Self-check: every drawing, with what it shows (SheetRedrawMeter).
        let _ = redraws.note("\(settings)|\(locked)|\(custom)")
        NavigationStack {
            ThemedForm {
                Section {
                    Toggle("Repeat", isOn: ControlProbe.binding("Repeat on", enabled: !locked,
                                                                Binding(get: { settings.enabled },
                                                                        set: { on in update { $0.enabled = on } })))
                } footer: {
                    Text("When on, the shutter starts a series in the current mode (Single, Burst or Stack) and stops it. Every photo is saved as it is taken.")
                }
                Section("Every") {
                    Picker("Every", selection: ControlProbe.binding("Repeat every", enabled: !locked, Binding(
                        get: { custom ? -1 : settings.interval },
                        set: { value in
                            if value == -1 {
                                custom = true
                            } else {
                                custom = false
                                update { $0.interval = value }
                            }
                        }
                    ))) {
                        ForEach(RepeatSettings.intervalPresets, id: \.self) {
                            Text(RepeatSettings.shownDuration($0)).tag($0)
                        }
                        Text("Custom").tag(-1)
                    }
                    // The choices as rows in this section, not a pop-up menu. Sideways iPad Pro remote, build 10 run 8
                    // (2026-12-27): even with this sheet drawn only 4 times in 976 s, the open pop-up menu kept the app
                    // from going idle (every XCUITest action waited its full 60 s), the touch on "30 s" was CANCELLED,
                    // and the next touch in the sheet (Repeat on) only closed the menu, so each later step read one step
                    // behind. Rows in the themed form take a touch like any other and keep the theme (red at night).
                    .pickerStyle(.inline)
                    .labelsHidden()
                    if custom {
                        Stepper {
                            Text("Custom: \(RepeatSettings.shownDuration(settings.interval))").monospacedDigit()
                        } onIncrement: {
                            update { $0.interval = step($0.interval, up: true) }
                        } onDecrement: {
                            update { $0.interval = step($0.interval, up: false) }
                        }
                    }
                }
                Section {
                    Toggle("After a number of photos", isOn: Binding(
                        get: { settings.limitCount },
                        set: { on in update { $0.limitCount = on; if !on { $0.limitTime = true } } }))
                    if settings.limitCount {
                        Stepper(value: Binding(get: { settings.count }, set: { n in update { $0.count = n } }),
                                in: RepeatSettings.countRange, step: settings.count >= 100 ? 10 : 1) {
                            Text("\(settings.count) photos").monospacedDigit()
                        }
                    }
                    Toggle("After a length of time", isOn: Binding(
                        get: { settings.limitTime },
                        set: { on in update { $0.limitTime = on; if !on { $0.limitCount = true } } }))
                    if settings.limitTime {
                        Stepper(value: Binding(get: { settings.minutes }, set: { n in update { $0.minutes = n } }),
                                in: RepeatSettings.minutesRange, step: settings.minutes >= 60 ? 10 : 1) {
                            Text("\(settings.minutes) min").monospacedDigit()
                        }
                    }
                } header: {
                    Text("Stop")
                } footer: {
                    Text("Whichever comes first. At least one is always on.")
                }
                Section {
                    Picker("Stop at battery", selection: ControlProbe.binding("Repeat battery stop", enabled: !locked,
                                                                              Binding(get: { settings.batteryStop },
                                                                                      set: { v in update { $0.batteryStop = v } }))) {
                        ForEach(RepeatSettings.batteryChoices, id: \.self) { Text($0 == 0 ? "Off" : "\($0)%").tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Stop at battery")
                } footer: {
                    Text("The camera phone's battery. The screen stays on during a run.")
                }
                Section {
                    Toggle("Make a timelapse video", isOn: ControlProbe.binding("Repeat timelapse", enabled: !locked,
                                                                                Binding(get: { settings.timelapse },
                                                                                        set: { on in update { $0.timelapse = on } })))
                    if settings.timelapse {
                        Picker("Photos per second", selection: Binding(get: { settings.timelapseFPS },
                                                                       set: { v in update { $0.timelapseFPS = v } })) {
                            ForEach(RepeatSettings.fpsChoices, id: \.self) { Text("\($0)").tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                } header: {
                    Text("Timelapse")
                } footer: {
                    Text("When the series ends, its photos are also joined into a video and saved next to them.")
                }
                Section {
                    Toggle("Star trails (lighten)", isOn: ControlProbe.binding("Repeat star trails", enabled: !locked,
                                                                               Binding(get: { settings.trails == true },
                                                                                       set: { on in update { $0.trails = on ? true : nil } })))
                } header: {
                    Text("Star trails")
                } footer: {
                    Text("The series is also combined into one photo that keeps each spot's brightest moment, so stars draw trails. With a timelapse, the video shows the trails growing.")
                }
            }
            .disabled(locked)
            .navigationTitle("Repeat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: ControlProbe.action("Repeat done") { dismiss() })
                }
            }
        }
        // The sheet's switches (Repeat, After a number of photos, …) take a tap anywhere on their row, as the panel's do:
        // upright iPad Pro remote, build 10 run 10 (2026-12-27, UR26), the tap on the Repeat switch's knob
        // (_UILiquidLensView) was ignored and Repeat stayed off (WholeRowSwitch.swift has the iOS 26 knob measurements).
        .toggleStyle(.wholeRow)
        .onAppear { custom = !RepeatSettings.intervalPresets.contains(settings.interval) }
        .onDisappear { redraws.closed() }
    }
}

/// Controls floating over the picture in full-screen view: leave full screen, loupe, shutter.
struct FullScreenControls: View {
    let state: RemoteState
    @Binding var loupe: Bool
    @Binding var peaking: Bool
    let onShutter: () -> Void
    let onExit: () -> Void
    /// Enhanced/Original for both phones: in this row in full screen, never over the photo.
    var onToggleEnhanced: (() -> Void)? = nil
    /// The shutter's hold: the preset list (PresetHold.swift); nil: no hold.
    var presets: ShutterPresets? = nil

    var body: some View {
        // Spacing 8 and side margins 14: with the peaking button (merged 2026-12-16) the row was 332 pt and pushed the
        // whole screen 12 pt past a 320 pt phone's edge (device suite 2026-12-16, iPhone 12 at Display Zoom; layout
        // ERROR "screen content 332 pt wide"). Now about 308 pt with the Enhanced chip shown, every button kept at 44 pt.
        HStack(spacing: 8) {
            Button(action: onExit) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .frame(width: 44, height: 44)
                    .background(.themeChip, in: Circle())
            }
            .accessibilityLabel("Leave full screen")
            Button { loupe.toggle() } label: {
                Image(systemName: loupe ? "plus.magnifyingglass" : "magnifyingglass")
                    .foregroundStyle(loupe ? .themeOn : .themeText)
                    .frame(width: 44, height: 44)
                    .background(.themeChip, in: Circle())
            }
            .accessibilityLabel("Loupe")
            if let onToggleEnhanced, !state.picture.isNeutral {
                EnhancedViewChip(enhanced: state.viewEnhanced, paused: state.viewEnhancementPaused, onToggle: onToggleEnhanced)
            }
            Button { peaking.toggle() } label: {
                Image(systemName: peaking ? "scope" : "circle.dashed")
                    .foregroundStyle(peaking ? .themeOn : .themeText)
                    .frame(width: 44, height: 44)
                    .background(.themeChip, in: Circle())
            }
            .accessibilityLabel("Peaking")
            .accessibilityValue(peaking ? "on" : "off")
            .accessibilityIdentifier("peakingFullScreenButton")
            Spacer()
            ShutterButton(state: state, presets: presets, action: onShutter)
        }
        .font(.title3)
        .foregroundStyle(.themeText)
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
    }
}

/// Chip in the corner of the live picture: tap to switch both phones' live pictures between the
/// picture adjustments (Enhanced) and the unadjusted camera image (Original). One choice, held
/// by the camera phone, so the remote always shows what the camera phone shows. While the camera
/// phone is hot it reads "Original · hot" on both and can't be switched until it cools.
/// Saved photos always get the adjustments, whichever is shown.
struct EnhancedViewChip: View {
    let enhanced: Bool
    let paused: Bool
    let onToggle: () -> Void

    /// A small round button with the wand (operator 2026-12-11 23:36): filled yellow when Enhanced,
    /// an outline when Original, greyed with a thermometer badge while the phone is hot (not tappable).
    /// It sits off the photo: in the strip below it, or in the full-screen button row.
    var body: some View {
        let showing = enhanced && !paused
        Button(action: ControlProbe.action("Live view", enabled: !paused, onToggle)) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 28)
                .foregroundStyle(paused ? .themeDim : (showing ? .themeInk(on: .on) : .themeOn))
                .background(Circle().fill(showing ? .themeOn : .themeChip))
                .overlay(Circle().stroke(paused ? .themeDim : .themeOn, lineWidth: showing ? 0 : 1.2))
                .overlay(alignment: .bottomTrailing) {
                    if paused {
                        Image(systemName: "thermometer.sun.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.themeWarning)
                            .offset(x: 3, y: 3)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(paused)
        .accessibilityIdentifier("enhancedButton")
        .accessibilityLabel(paused ? "Enhanced view off, paused, phone hot" : (enhanced ? "Enhanced view on" : "Enhanced view off"))
        .accessibilityHint(paused ? "Comes back by itself once the phone has cooled"
                                  : "Switches both phones between the adjusted and the original picture")
    }
}

/// Button in the top bar that switches to full-screen view.
struct FullScreenButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
        }
        .buttonStyle(.bordered)
        .accessibilityLabel("Full screen")
    }
}

func formatShutter(_ seconds: Double) -> String {
    if seconds >= 0.3 { return "\(ShownNumber.fixed(seconds, decimals: 1))s" }
    return "1/\(Int((1 / seconds).rounded()))"
}

/// Slider that keeps the finger's value while dragging, so delayed updates
/// (e.g. from the remote link) don't make it jump.
struct ValueSlider: View {
    let title: LocalizedStringResource
    /// The title in English: the test identifiers, the all-controls probe and the log use it.
    private var name: String { title.key }
    let value: Double
    let range: ClosedRange<Double>
    let label: (Double) -> String
    var titleWidth: CGFloat = 60
    var labelWidth: CGFloat = 64
    let onChange: (Double) -> Void

    /// Keep the value under the finger while input is active and the camera catches up.
    @State private var local: Double?
    @State private var dragging = false
    @State private var activity = 0
    @Environment(\.controlProbeOff) private var probeOff
    /// Press and hold on the name: back to the default (Design/Press-And-Hold.md; ControlPanel.holdReset).
    @Environment(\.holdReset) private var holdReset

    var body: some View {
        let shown = min(max(local ?? value, range.lowerBound), range.upperBound)
        let resetStep = HoldReset.sliderDefault(name)
        // All-controls device test: what this slider shows, and its own drag path (diagnostics only).
        // Not from the panel's invisible sizing copies.
        let _ = probeOff ? () : ControlProbe.slider(name, shown: shown,
                                    drag: { v in
                                        if !dragging { editingChanged(true) }
                                        moved(to: min(max(v, range.lowerBound), range.upperBound))
                                    },
                                    end: { editingChanged(false) })
        // User-simulation UI tests: the same drag path, set by value through the test strip's diag.set (UI-test
        // launches only; iOS 26's sliders would not settle on a value under XCUITest's touches).
        let _ = (probeOff || !UITestSupport.enabled) ? () : UITestBridgeModel.shared.registerSlider(name, range: range,
                                    drag: { v in
                                        if !dragging { editingChanged(true) }
                                        moved(to: min(max(v, range.lowerBound), range.upperBound))
                                    },
                                    end: { editingChanged(false) })
        HStack {
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: titleWidth, alignment: .leading)
                .contentShape(Rectangle())
                .holdAction(.slider, key: "slider.\(name)", name: "Back to default",
                            enabled: holdReset != nil && resetStep != nil && !probeOff) {
                    if let resetStep { local = nil; holdReset?(resetStep, name) }
                }
            Slider(
                value: Binding(get: { shown }, set: { moved(to: $0) }),
                in: range,
                onEditingChanged: editingChanged
            )
            // Identifiers for the UI tests (DigiScopeUITests); no visual effect.
            .accessibilityIdentifier("slider.\(name)")
            // One line, always: the label is in the hidden sizing copies too, so a value that wrapped ("1/2499" in the
            // iPad remote's 64 pt) made Expo manual 16 pt taller, the panel 236 → 246 pt and the photo 734x978 →
            // 726x968 while it showed (build 10 regression, iPad Air upright, layout check "photo changed size").
            Text(verbatim: label(shown))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: labelWidth, alignment: .trailing)
                .accessibilityIdentifier("value.\(name)")
        }
        .onChange(of: value) { _, new in
            guard !dragging, let held = local, abs(held - new) > 0.0005 else { return }
            CaptureDiagnostics.mark(String(format: "slider %@ follows the camera: %.3f (was showing %.3f)", name, new, held))
            local = nil
        }
        .task(id: activity) {
            guard dragging || local != nil else { return }
            // Some slider gestures never deliver an editing-ended callback.
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            dragging = false
            local = nil
        }
        .onDisappear {
            if !probeOff {
                ControlProbe.forgetSlider(name)
                if UITestSupport.enabled { UITestBridgeModel.shared.forgetSlider(name) }
            }
        }
    }

    private func moved(to v: Double) {
        local = v
        activity += 1
        onChange(v)
    }

    private func editingChanged(_ editing: Bool) {
        // Touch log: which slider a finger moved, from where to where (diagnostics only).
        CaptureDiagnostics.mark(String(format: "touch: slider %@ drag %@ at %.3f", name, editing ? "started" : "ended", local ?? value))
        dragging = editing
        activity += 1
    }
}

/// Each tab's own height, logged when it changes ("panel tabs: tallest Shoot Lucky 236 pt; Focus manual 180, …"), so the
/// tab that makes the panel tall (and the picture small) is named (operator 2026-12-18: the picture got smaller build by
/// build as tabs grew; iPhone 12 at 320 pt: panel 282 → 318 → 375 pt).
private enum TabHeights {
    static var heights: [String: CGFloat] = [:]
    static var lastLogged = ""
    static var scheduled = false

    static func record(_ name: String, _ height: CGFloat) {
        heights[name] = height.rounded()
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            scheduled = false
            let sorted = heights.sorted { $0.value > $1.value }
            guard let top = sorted.first else { return }
            let text = "panel tabs: tallest \(top.key) \(Int(top.value)) pt; " + sorted.dropFirst().map { "\($0.key) \(Int($0.value))" }.joined(separator: ", ")
            if text != lastLogged {
                lastLogged = text
                CaptureDiagnostics.mark(text)
            }
        }
    }
}

private extension View {
    func tabHeight(_ name: String) -> some View {
        onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { TabHeights.record(name, $0) }
    }
}

/// The control panel's hidden sizing copies (ControlPanel.tallestTab), drawn again only when the sizing key changes.
/// Build 13 gate part 2 (2027-01-01, iPhone 12 fast-shutter test, CPU use report 55 % over 164 s): they were rebuilt
/// with every camera update, ~20 tab copies and their FitSegments rows each time (PanelSizing.swift). Each drawing is
/// counted and logged with the key fields that changed ([PANEL_SIZING]); an error when they are drawn more than 3 times
/// a second for 3 s. -diagUnstableMenus YES (diagnostics A/B) draws them on every panel drawing, as before.
struct PanelSizingTabs: View, Equatable {
    let panel: ControlPanel
    let key: ControlPanel.SizingKey

    static func == (a: Self, b: Self) -> Bool { !StableMenu<EmptyView>.unstable && a.key == b.key }

    /// The meter and the key last drawn (a class, so counting never causes a drawing).
    final class Box {
        var meter = PanelSizingMeter()
        var lastKey: ControlPanel.SizingKey?
    }
    @State private var box = Box()

    var body: some View {
        let _ = noteDrawing()
        panel.sizingTabs(from: key.state)
    }

    private func noteDrawing() {
        var changed = PanelSizingDiff.changedFields(box.lastKey?.state, key.state)
        if let last = box.lastKey {
            if last.owner != key.owner { changed.append("scopeFocusOwner") }
            if last.sideButtons != key.sideButtons { changed.append("sideButtons") }
            if last.shutterSound != key.shutterSound { changed.append("shutterSound") }
        }
        box.lastKey = key
        let counts = FitSegmentCheck.widthCache.takeCounts()
        let lines = box.meter.rebuilt(at: Date().timeIntervalSinceReferenceDate, changed: changed,
                                      measured: counts.measured, reused: counts.reused)
        guard lines.info != nil || lines.error != nil else { return }
        DispatchQueue.main.async {
            if let info = lines.info { CaptureDiagnostics.mark(info) }
            if let error = lines.error { CaptureDiagnostics.mark(error, level: .error) }
        }
    }
}

/// Whether the control panel's More… card is open, for the screens' layout log ("more on"): the card is an overlay
/// (MoreCardSizing.swift, operator 2026-12-29), so check-layout-logs.py requires the same picture with it open or closed.
struct MoreCardOpenKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
