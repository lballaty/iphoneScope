//
// File: DigiScope/RemotePreview.swift
// Description: Shows the camera phone's live picture on the remote phone, with grid,
//              and reports taps as picture coordinates (0...1, origin top-left). In loupe mode the
//              picture is the camera's unscaled crop of the chosen area: drag moves the area,
//              double-tap centres it, a tap focuses, and a mini-map shows where it is.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): taps outside the photo ignored and logged; layout and loupe-box log checks
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): loupe frame and "Loupe 4×" label
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix): loupe label left out when the photo is too narrow for it
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-holds-themes): press and hold on the picture (AE/AF lock on the camera phone) and its label
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): around the picture the theme's Background; tap mark in On
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               the iPad's loupe mini-map size on the Mac remote too
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
//               the drift arrow at the bottom middle of the photo
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/batterypackage): the picture drawn into a layer (E21), decoded off the main thread
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): the camera phone's aspect-ratio mask over the picture (AspectMaskView.swift)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): the camera phone's smart-suggestion chip on the remote's picture
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): the drift arrow rises above the Photo/Video switch when that sits inside the photo
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a206325089ad82cf3): No scope: the picture turned upright for the camera phone's hold
//               (pictureTurn, RemoteState.hold; Design/Phone-Hold.md item 7) with its grid, marks and aspect mask, taps
//               and holds mapped back to the camera's picture; the loupe stays as it was (not turned)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate 2 fixes): levelShown, so the tip "!" keeps clear of the level line
//

import SwiftUI

struct RemotePreview: View {
    let image: UIImage?
    let showGrid: Bool
    /// The loupe's area while the loupe is on; nil when off.
    let loupeArea: LoupeArea?
    /// The chosen aim survives toggling the loupe and connecting to a centre-only camera.
    let savedLoupeArea: LoupeArea
    /// Blown-highlight marks for the current picture (exposure warnings).
    var clipMask: CGImage? = nil
    /// Focus peaking's marks for the current picture (computed on this phone; RemotePeaking).
    var peakMarks: CGImage? = nil
    /// Space kept free at the bottom (full-screen buttons) for the mini-map.
    var bottomInset: CGFloat = 8
    /// Loupe drag since the last call, as a fraction of the shown picture's size.
    var onMoveLoupe: (CGSize) -> Void = { _ in }
    var onLoupeDragEnded: () -> Void = {}
    var onCentreLoupe: () -> Void = {}
    /// A tap on the picture (0...1 of what is shown; in loupe mode, of the magnified area).
    var onTap: (CGPoint) -> Void
    /// Press and hold on the picture (0...1 of what is shown), loupe off: AE/AF lock on the camera phone
    /// (Design/Press-And-Hold.md). Nil: no hold (not connected).
    var onHold: ((CGPoint) -> Void)? = nil
    /// The camera phone's AE/AF lock label ("AE/AF LOCK"), shown in yellow over the picture while it holds.
    var aeafLabel: String? = nil
    /// The drift arrow to show (the camera phone's measurement, this device's switch on); nil: none.
    var driftArrow: DriftArrowReading? = nil
    /// The Photo / Video switch is shown over this picture (RemoteScreen): the drift arrow rises above it when the switch
    /// has to sit inside the photo (PhotoVideoSwitchLayout.driftLift; build 13 device run: they overlapped).
    var photoVideoSwitchShown = false
    /// What the "!" tips judge (TipsView.swift, plan E16); nil: no tips (not connected, or an older camera phone).
    var tipInputs: TipInputs? = nil
    var histogramHeight: CGFloat = 0
    /// No scope's level line is drawn over this picture (RemoteScreen's overlay, centred on it): the "!" keeps clear.
    var levelShown = false
    /// What the screen's layout is (tab, full screen, panel, screen): with the photo's place, one
    /// always-on log line whenever any of it changes (LayoutLog).
    var layoutContext: [String] = []
    /// The camera phone's photo crop (RemoteState.aspectCrop): the part a photo leaves out is shaded (AspectMaskView.swift).
    var aspectCrop: [Double]? = nil
    /// The camera phone's smart-suggestion chip (E29), and what its buttons send.
    var suggestion: ShownSuggestion? = nil
    var onSuggestion: (ShownSuggestion, SuggestionAnswer) -> Void = { _, _ in }
    /// No scope: how far the camera phone's picture is turned to show the scene upright (PhoneHold.pictureTurn: 0, ±90,
    /// 180 degrees clockwise). Not while the loupe is on (its drag and mini-map work in the camera's own picture).
    var pictureTurn: Int = 0

    @State private var tapMark: CGPoint?
    /// Where the finger came down, for the hold (SwiftUI's long press gives no location).
    @State private var touchStart: CGPoint?

    var body: some View {
        GeometryReader { geo in
            // Both the portrait stream and its loupe crop cover the same normalized 3:4 region.
            // A rounded JPEG size must not move that region or its hit targets.
            // No scope with the camera phone held sideways or upside down: the picture as shown is turned (4:3 when a
            // quarter turn), so `rect` is the picture as shown and `upright` the camera's portrait picture's size in it.
            let turn = loupeArea == nil ? pictureTurn : 0
            let rect = turn == 0 ? LoupeView.pictureRect(in: geo.size) : Self.turnedRect(in: geo.size, turn: turn)
            let upright = abs(turn) == 90 ? CGSize(width: rect.height, height: rect.width) : rect.size
            // Device tests: a tap anywhere on this view (0...1 of it), margins included, as a finger.
            let _ = ControlProbe.handler("Screen tap") { (p: CGPoint) in
                let point = CGPoint(x: p.x * geo.size.width, y: p.y * geo.size.height)
                if loupeArea != nil, rect.contains(point) {
                    onTap(CGPoint(x: (point.x - rect.minX) / rect.width, y: (point.y - rect.minY) / rect.height))
                } else {
                    screenTap(point, rect: rect)
                }
            }
            // Where the photo sits in that space (0...1), so the test taps only real margins.
            let _ = ControlProbe.binding("Photo in screen", Binding(get: {
                CameraScreen.unitRect(rect, in: geo.size)
            }, set: { (_: CGRect) in }))
            ZStack {
                // Around the picture: the theme's Background (the picture itself is never tinted).
                Rectangle().fill(.themeBackground)
                if image == nil {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("Waiting for picture…").font(.caption).foregroundStyle(.themeDim)
                    }
                }
                // The camera's picture and what lies on it in its own (portrait) terms, turned as one for the hold.
                ZStack {
                    if let image {
                        // Drawn straight into a layer (E21, LiveFrameStore.swift): already decoded off the main thread.
                        LiveLayerView(image: image)
                    }
                    if image != nil, let clipMask {
                        Image(decorative: clipMask, scale: 1)
                            .resizable()
                            .interpolation(.none)
                    }
                    if image != nil, let peakMarks {
                        Image(decorative: peakMarks, scale: 1)
                            .resizable()
                            .interpolation(.none)
                    }
                    if showGrid {
                        GridOverlay()
                    }
                    // The camera phone's photo aspect ratio, as on its own screen (nil: whole picture, Video, loupe on).
                    if image != nil, loupeArea == nil {
                        AspectMaskOverlay(crop: aspectCrop, pictureRect: CGRect(origin: .zero, size: upright), phone: "remote")
                    }
                }
                .frame(width: upright.width, height: upright.height)
                .rotationEffect(.degrees(Double(turn)))
                .position(x: rect.midX, y: rect.midY)
                .allowsHitTesting(false)
                // The drift arrow (DriftArrowView.swift): bottom middle of the photo, above the full-screen buttons.
                if image != nil, let tipInputs {
                    TipOverlay(inputs: tipInputs, pictureRect: rect, histogramHeight: histogramHeight, phone: "remote",
                               levelShown: levelShown)
                }
                // Smart suggestions (SmartSuggestionsView.swift, E29): the camera phone's chip, answered there.
                let switchPlace = photoVideoSwitchShown ? PhotoVideoSwitchLayout.place(picture: rect) : nil
                let driftLift = loupeArea != nil ? DriftArrow.loupeLift(mapWidth: Self.miniMapWidth) : PhotoVideoSwitchLayout.driftLift(switchPlace)
                if image != nil {
                    // Above the drift arrow and an inside Photo/Video switch (all three sat at the bottom middle).
                    SuggestionOverlay(chip: suggestion, pictureRect: rect,
                                      bottomInset: bottomInset + PhotoVideoSwitchLayout.chipLift(driftShown: false,
                                                                                                driftLift: driftLift, switchResult: switchPlace),
                                      phone: "remote", answer: onSuggestion)
                }
                // Not while a smart-suggestion chip shows, as on the camera phone.
                DriftArrowOverlay(reading: image != nil && suggestion == nil ? driftArrow : nil, pictureRect: rect, containerSize: geo.size,
                                  bottomInset: bottomInset, lift: driftLift, phone: "remote")
                if let loupeArea {
                    LoupeTouchSurface(
                        onDrag: { delta in
                            tapMark = nil
                            onMoveLoupe(CGSize(width: delta.width / rect.width, height: delta.height / rect.height))
                        },
                        onDragEnded: onLoupeDragEnded,
                        onDoubleTap: {
                            tapMark = nil
                            onCentreLoupe()
                        },
                        onTap: { location in
                            tapMark = CGPoint(x: rect.minX + location.x, y: rect.minY + location.y)
                            onTap(CGPoint(x: location.x / rect.width, y: location.y / rect.height))
                        })
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                    // No "LOUPE" banner over the photo: the magnifier button shows it is on (operator 23:34). A frame
                    // round the photo and a small "Loupe 4×" over the box instead (on-scope test 2026-12-25: the
                    // enlarged picture was taken for the whole one).
                    LoupeFrame()
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                    LoupeMiniMap(area: loupeArea, width: Self.miniMapWidth, phone: "remote",
                                 showsLabel: LoupeMiniMap.labelFits(photoWidth: rect.width, mapWidth: Self.miniMapWidth, inset: 8))
                        .position(x: rect.minX + 8 + Self.miniMapWidth / 2,
                                  y: min(rect.maxY, geo.size.height - bottomInset) - 8 - Self.miniMapWidth * 2 / 3)
                }
                if let tapMark {
                    Rectangle()
                        .stroke(.themeOn, lineWidth: 1.5)
                        .frame(width: 50, height: 50)
                        .position(tapMark)
                        .allowsHitTesting(false)
                }
                if image != nil, let aeafLabel {
                    AEAFLockLabel(text: aeafLabel)
                        .position(x: rect.midX, y: rect.minY + 20)
                        .allowsHitTesting(false)
                }
            }
            .uiTestPictureMarker(rect)
            .contentShape(Rectangle())
            .onTapGesture { location in screenTap(location, rect: rect) }
            // Press and hold (loupe off; the loupe's surface keeps drag, tap and double-tap): one finger held 0.5 s on
            // the photo. Both gestures run alongside the tap, which then checks the hold did not just fire.
            .simultaneousGesture(DragGesture(minimumDistance: 0)
                .onChanged { v in if touchStart == nil { touchStart = v.startLocation } }
                .onEnded { _ in touchStart = nil },
                including: onHold != nil && loupeArea == nil ? .all : .subviews)
            .simultaneousGesture(LongPressGesture(minimumDuration: HoldTiming.minimumDuration, maximumDistance: 10)
                .onEnded { _ in
                    guard let start = touchStart else { return }
                    holdAt(start, rect: rect)
                },
                including: onHold != nil && loupeArea == nil ? .all : .subviews)
            .accessibilityAction(named: Text("Lock focus and exposure")) {
                guard let onHold, loupeArea == nil else { return }
                HoldCenter.shared.fired(.livePicture, voiceOver: true)
                onHold(CGPoint(x: 0.5, y: 0.5))
            }
            .onChange(of: loupeArea == nil) { _, _ in tapMark = nil }
            .onChange(of: turn, initial: true) { old, new in
                tapMark = nil
                if old != new || new != 0 {
                    CaptureDiagnostics.mark("remote picture: turned \(new)° for the camera phone's hold (\(pictureTurn)° asked\(loupeArea != nil ? ", loupe on: not turned" : "")) [PHONE_HOLD]")
                }
            }
            // Always-on layout and loupe checks (see LayoutLog in Loupe.swift).
            .onChange(of: layoutContext + [Self.rectKey(rect.offsetBy(dx: geo.frame(in: .global).minX,
                                                                      dy: geo.frame(in: .global).minY))],
                      initial: true) { old, new in
                let photo = rect.offsetBy(dx: geo.frame(in: .global).minX, dy: geo.frame(in: .global).minY)
                let changes = zip(old, new).filter { $0 != $1 }.map { "\($0.0) → \($0.1)" }
                LayoutLog.changed(phone: "remote", reason: changes.isEmpty ? "first layout" : changes.joined(separator: ", "),
                                  context: layoutContext, photo: photo,
                                  loupeOn: loupeArea != nil, area: savedLoupeArea)
                checkLoupeBox(rect: rect, geo: geo)
            }
            .onChange(of: loupeArea) { _, _ in checkLoupeBox(rect: rect, geo: geo) }
        }
    }

    private static var miniMapWidth: CGFloat { DeviceKind.isLargeRemote ? LoupeMiniMap.padWidth : LoupeMiniMap.phoneWidth }

    /// A tap on this view outside the loupe's touch surface. Only the photo takes taps: outside it a
    /// tap does nothing and is logged as ignored (operator 2026-12-11 23:18, both phones).
    private func screenTap(_ location: CGPoint, rect: CGRect) {
        if let why = PinchTapGuard.ignoreReason() {
            CaptureDiagnostics.mark("tap ignored on the remote's picture: \(why)")
            return
        }
        guard rect.contains(location) else {
            CaptureDiagnostics.mark(String(format: "tap ignored: outside the photo%@ (%.0f,%.0f pt; photo rect %.0f,%.0f %.0fx%.0f pt)",
                                           loupeArea != nil ? ", loupe on" : "",
                                           location.x, location.y, rect.minX, rect.minY, rect.width, rect.height))
            return
        }
        // In loupe mode the loupe's touch surface (over the photo) takes the taps.
        guard loupeArea == nil else { return }
        // The release that ends a hold is not also a tap (Design/Press-And-Hold.md).
        guard HoldCenter.shared.tapAllowed(.livePicture) else {
            CaptureDiagnostics.mark("tap on the photo swallowed: it ended a hold")
            return
        }
        let p = cameraPoint(location, rect: rect)
        CaptureDiagnostics.mark(String(format: "tap on the photo at %.0f,%.0f pt (photo rect %.0f,%.0f %.0fx%.0f pt%@): focus at photo point %.3f,%.3f",
                                       location.x, location.y, rect.minX, rect.minY, rect.width, rect.height,
                                       shownTurn == 0 ? "" : ", turned \(shownTurn)°", p.x, p.y))
        tapMark = location
        onTap(p)
    }

    /// A hold on the photo (not the margins): the lock, sent through onHold (RemoteScreen.pictureHold).
    private func holdAt(_ location: CGPoint, rect: CGRect) {
        guard let onHold, loupeArea == nil, rect.contains(location) else {
            HoldCenter.log(.livePicture, String(format: "ignored on the remote at %.0f,%.0f pt (%@)", location.x, location.y,
                                                loupeArea != nil ? "loupe on" : onHold == nil ? "not connected" : "outside the photo"))
            return
        }
        let p = cameraPoint(location, rect: rect)
        CaptureDiagnostics.mark(String(format: "touch: remote picture hold at %.0f,%.0f pt: AE/AF lock at photo point %.3f,%.3f",
                                       location.x, location.y, p.x, p.y))
        tapMark = location
        onHold(p)
    }

    /// The turn in effect (none while the loupe is on).
    private var shownTurn: Int { loupeArea == nil ? pictureTurn : 0 }

    /// A point on the picture as shown, as a point of the camera's portrait picture (0...1), undoing the turn.
    private func cameraPoint(_ location: CGPoint, rect: CGRect) -> CGPoint {
        let u = (location.x - rect.minX) / rect.width, v = (location.y - rect.minY) / rect.height
        let p = PhoneHold.portraitPoint(shownX: Double(u), shownY: Double(v), turn: shownTurn)
        return CGPoint(x: p.x, y: p.y)
    }

    /// The picture's place when turned: 4:3 for a quarter turn, the 3:4 portrait for a half turn, centred and as large
    /// as fits.
    static func turnedRect(in size: CGSize, turn: Int) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let aspect = PhoneHold.shownAspect(turn: turn)   // width per height
        let w = min(size.width, size.height * aspect), h = w / aspect
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    private static func rectKey(_ r: CGRect) -> String {
        String(format: "photo %.0f,%.0f %.0fx%.0f", r.minX, r.minY, r.width, r.height)
    }

    /// The loupe's position box (mini-map) must lie inside the photo as shown.
    private func checkLoupeBox(rect: CGRect, geo: GeometryProxy) {
        guard let loupeArea else { return }
        let w = Self.miniMapWidth, h = w * 4 / 3
        let origin = geo.frame(in: .global).origin
        let centre = CGPoint(x: rect.minX + 8 + w / 2, y: min(rect.maxY, geo.size.height - bottomInset) - 8 - w * 2 / 3)
        let box = CGRect(x: centre.x - w / 2 + origin.x, y: centre.y - h / 2 + origin.y, width: w, height: h)
        LayoutLog.loupeBox(phone: "remote", area: loupeArea, box: box, photo: rect.offsetBy(dx: origin.x, dy: origin.y))
    }

}
