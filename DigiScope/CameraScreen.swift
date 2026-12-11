//
// File: DigiScope/CameraScreen.swift
// Description: Camera-phone screen: preview with focus loupe and grid, status badges, shared control panel,
//              and an Original/Enhanced chip that shows the live view with or without picture adjustments.
//              Volume buttons (and Bluetooth remote shutters that send volume-up) fire the shutter.
//              Also obeys commands from a second iPhone in Remote mode and mirrors its state back.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): movable loupe (drag, double-tap, mini-map, focus tap)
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
    /// Saved between launches (operator request 2026-12-10), as is full screen.
    @AppStorage("cameraLoupe") private var loupe = false
    /// Where this phone's loupe looks (movable, 2026-12-11); saved when a move ends.
    @State private var loupeArea = LoupeArea(text: UserDefaults.standard.string(forKey: CameraScreen.loupeAreaKey) ?? "")
    static let loupeAreaKey = "cameraLoupeArea"
    /// Size of the live picture's area on screen, for the loupe's maths.
    @State private var previewSize = CGSize.zero
    @State private var tapPoint: CGPoint?
    @AppStorage("cameraFullScreen") private var fullScreen = false
    /// Focus peaking on this phone's screen (per phone, like the grid; not in configurations).
    @AppStorage(FocusPeaking.defaultsKey) private var peaking = false
    /// Pre-flight question for a volume-button press that would start a video, stack or Repeat run.
    @State private var volumePreflight: (question: String, command: RemoteCommand)?
    @State private var showSetups = SetupsDiagnostics.openOnLaunch

    var body: some View {
        content
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                let model = camera
                link.onCommand = { [weak model] command in model?.handle(command, from: "remote") }
                let remoteLink = link
                camera.frameSink = { [weak remoteLink] jpeg in remoteLink?.sendFrame(jpeg) }
                camera.reviewSink = { [weak remoteLink] payload in remoteLink?.sendReview(payload) }
                camera.setExposureAnalysis(exposureWarnings)
                camera.setLocalEnhanced(showAdjusted, reason: "camera screen shown")
                if !camera.screenDark {
                    ScreenOffOverlay.restoreBrightness(reason: "app opened with the screen on")
                }
                LoupeSelfTest.runIfRequested()
                if LoupeScriptTest.mode == "camera" {
                    // After the camera has started and the preview has its size.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { startLoupeScriptIfRequested() }
                }
                if loupe { LoupeLog.toggled(true, area: loupeArea, phone: "camera phone, restored") }
                if peaking { CaptureDiagnostics.mark("peaking on (camera phone, restored at launch)") }
                updatePeaking()
                CaptureDiagnostics.mark("camera screen: Enhanced chip \(camera.viewEnhanced ? "Enhanced" : "Original"), adjustments \(camera.picture.isNeutral ? "none" : "set"), hot pause \(camera.viewEnhancementPaused)")
                link.start(role: .camera)
                camera.start()
                Task { @MainActor in await model.runExposureProbeIfAsked() }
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
            .onChange(of: loupe) { _, on in
                tapPoint = nil
                LoupeLog.toggled(on, area: loupeArea, phone: "camera phone")
                updatePeaking()
            }
            .onChange(of: peaking) { _, on in
                CaptureDiagnostics.mark("peaking \(on ? "on" : "off") (camera phone\(loupe ? ", loupe" : ""))")
                updatePeaking()
            }
            .onChange(of: loupeArea) { _, _ in updatePeaking() }
            .onChange(of: camera.nightMode) { _, _ in updatePeaking() }
            .onChange(of: camera.screenDark) { _, _ in updatePeaking() }
            .onChange(of: showAdjusted) { _, on in
                camera.setLocalEnhanced(on, reason: "Enhanced chip, adjustments or phone temperature changed")
            }
            .onChange(of: camera.snapshot) { _, state in
                link.publish(state)
            }
            .onChange(of: link.connectedPeer) { _, peer in
                camera.setStreaming(peer != nil)
                link.publish(camera.snapshot, force: true)
            }
            .onCameraCaptureEvent { event in
                if event.phase == .ended {
                    let command = camera.snapshot.shutterCommand(delay: timerSeconds)
                    if let question = camera.snapshot.preflightQuestion(for: command) {
                        CaptureDiagnostics.mark("preflight asked (volume button): \(question)")
                        volumePreflight = (question, command)
                    } else {
                        camera.handle(command)
                    }
                }
            }
            .alert(volumePreflight?.question ?? "",
                   isPresented: Binding(get: { volumePreflight != nil }, set: { if !$0 { volumePreflight = nil } })) {
                Button("Start anyway") {
                    if let command = volumePreflight?.command { camera.handle(command) }
                    CaptureDiagnostics.mark("preflight: started anyway (volume button)")
                    volumePreflight = nil
                }
                Button("Cancel", role: .cancel) { volumePreflight = nil }
            } message: {
                Text("The phone may stop recording or fail to save.")
            }
            .sheet(isPresented: $showSetups) {
                SetupsSheet(state: camera.snapshot.setups, nightMode: camera.nightMode) {
                    camera.handle(.setups($0))
                }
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
            Color.black.ignoresSafeArea()
            switch camera.status {
            case .starting:
                ProgressView().tint(.white)
            case .denied:
                notice("Camera access is off.\nTurn it on in Settings → justScope.")
            case .failed(let text):
                notice(text)
            case .running:
                cameraScreen
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .nightMode(camera.nightMode)
        .overlay {
            if camera.screenDark {
                ScreenOffOverlay { camera.handle(.setScreenDark(false)) }
            }
        }
    }

    private var cameraScreen: some View {
        VStack(spacing: 0) {
            if !fullScreen { topBar }
            ZStack {
                ZStack {
                    // While the screen is off the preview is not drawn at all (nobody sees it).
                    if camera.screenDark {
                        Color.black
                    } else {
                        CameraPreview(session: camera.session) { point, devicePoint in
                            tapPoint = loupe ? nil : point
                            camera.tapToFocus(atDevicePoint: devicePoint)
                        }
                    }
                    if showAdjusted {
                        AdjustedPreview(camera: camera).allowsHitTesting(false)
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
                // Loupe: magnify the chosen area of the preview to judge focus (does not affect the photo).
                .scaleEffect(loupe ? LoupeArea.magnification : 1,
                             anchor: loupe ? LoupeView.anchor(for: loupeArea, viewSize: previewSize) : .center)
                .clipped()

                if loupe {
                    LoupeTouchSurface(onDrag: moveLoupe(by:),
                                      onDragEnded: { saveLoupeArea(how: "moved") },
                                      onDoubleTap: centreLoupe,
                                      onTap: { loupeFocusTap(at: $0) })
                }

                if showGrid { GridOverlay().allowsHitTesting(false) }
                PictureStatusRow(state: camera.snapshot,
                                 onSetEnhanced: { camera.handle(.setPreviewEnhanced($0)) },
                                 onDismissWarning: { camera.handle(.dismissWarning($0)) })
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if exposureWarnings, let analysis = camera.exposure {
                    VStack {
                        HStack {
                            Spacer()
                            HistogramView(analysis: analysis)
                        }
                        Spacer()
                    }
                    .padding(8)
                    .allowsHitTesting(false)
                }
                if let status = progressText {
                    Text(status)
                        .font(.headline)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.black.opacity(0.7), in: Capsule())
                        .allowsHitTesting(false)
                }
                if let tapPoint {
                    Rectangle()
                        .stroke(Color.yellow, lineWidth: 1.5)
                        .frame(width: 70, height: 70)
                        .position(tapPoint)
                        .allowsHitTesting(false)
                }
                if loupe {
                    VStack {
                        Text("LOUPE 4× — preview only").font(.caption.bold())
                            .padding(4).background(.black.opacity(0.6))
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    LoupeMiniMap(area: loupeArea)
                        .padding(.leading, 8)
                        .padding(.bottom, fullScreen ? 96 : 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .allowsHitTesting(false)
                }
                if let n = camera.countdown {
                    Text("\(n)")
                        .font(.system(size: 120, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                        .allowsHitTesting(false)
                }
                if let message = camera.message {
                    VStack {
                        Spacer()
                        Text(message)
                            .font(.footnote)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.black.opacity(0.7), in: Capsule())
                            .padding(.bottom, fullScreen ? 96 : 8)
                    }
                    .allowsHitTesting(false)
                }
                if fullScreen {
                    VStack {
                        Spacer()
                        FullScreenControls(state: camera.snapshot, loupe: $loupe, peaking: $peaking,
                                           onShutter: { camera.handle(camera.snapshot.shutterCommand(delay: timerSeconds)) },
                                           onExit: { fullScreen = false })
                    }
                }
            }
            if !fullScreen {
                ControlPanel(state: camera.snapshot, send: { camera.handle($0) }, timerSeconds: $timerSeconds)
                    .padding()
            }
        }
    }

    /// One row when it fits; on a narrow phone (320 pt with Display Zoom) the Setups button gets
    /// its own row below, so the current framing's name is never cut to nothing.
    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            topBarRow(withSetups: true)
            VStack(alignment: .leading, spacing: 4) {
                topBarRow(withSetups: false)
                SetupsButton(state: camera.snapshot.setups, maxWidth: 280) { showSetups = true }
                    .padding(.horizontal)
            }
        }
        .padding(.vertical, 6)
    }

    private func topBarRow(withSetups: Bool) -> some View {
        HStack(spacing: 8) {
            badge("AF", on: camera.isFocusLocked)
            badge(camera.isManualExposure ? "M" : "AE", on: camera.isManualExposure || camera.isExposureLocked)
            badge("WB", on: camera.whiteBalance != .auto)
            if let peer = link.connectedPeer {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .foregroundStyle(.green)
                    .accessibilityLabel("Remote connected: \(peer)")
            }
            Spacer(minLength: 4)
            if withSetups {
                SetupsButton(state: camera.snapshot.setups) { showSetups = true }
            }
            FullScreenButton { fullScreen = true }
            Button {
                loupe.toggle()
            } label: {
                Image(systemName: loupe ? "plus.magnifyingglass" : "magnifyingglass")
            }
            .buttonStyle(.bordered)
            .tint(loupe ? .yellow : nil)
            Menu {
                Toggle("Grid", isOn: $showGrid)
                Toggle("Exposure warnings", isOn: $exposureWarnings)
                // One setting for both phones, held by the camera phone.
                Toggle("Night mode (red)", isOn: Binding(get: { camera.nightMode },
                                                         set: { camera.handle(.setNightMode($0)) }))
                Button("Screen off (tap to show)", systemImage: "moon.zzz") {
                    camera.handle(.setScreenDark(true))
                }
                Button("Use this phone as remote", systemImage: "iphone.radiowaves.left.and.right") {
                    switchToRemote()
                }
            } label: {
                Image(systemName: "ellipsis.circle").imageScale(.large)
            }
        }
        .padding(.horizontal)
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
            tap: { p in loupeFocusTap(at: CGPoint(x: p.x * previewSize.width, y: p.y * previewSize.height)) },
            // Area moves by minus the drag over the fitted picture's size, divided by 4.
            stepForHundredth: CGSize(width: -0.04 * r.width, height: -0.04 * r.height),
            savedKeys: ["cameraLoupe", Self.loupeAreaKey]), phone: "camera")
    }

    /// Whether this phone's live view is showing the adjusted picture.
    private var showAdjusted: Bool {
        // Not while the screen is off: nobody sees it, and it is the biggest power user.
        camera.viewEnhanced && !camera.picture.isNeutral && !camera.viewEnhancementPaused && !camera.screenDark
    }

    private var progressText: String? {
        if camera.isWaitingForSteady { return "Waiting until steady…" }
        if let text = camera.snapshot.frameProgressText { return text }
        return nil
    }

    private func badge(_ text: String, on: Bool) -> some View {
        Text(text)
            .font(.caption.bold())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(on ? .black : .white)
            .background(on ? Color.yellow : Color.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 4))
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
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
            .stroke(Color.white.opacity(0.25), lineWidth: 0.5)
            Path { p in
                p.move(to: CGPoint(x: w / 2 - 12, y: h / 2)); p.addLine(to: CGPoint(x: w / 2 + 12, y: h / 2))
                p.move(to: CGPoint(x: w / 2, y: h / 2 - 12)); p.addLine(to: CGPoint(x: w / 2, y: h / 2 + 12))
            }
            .stroke(Color.white.opacity(0.7), lineWidth: 1)
        }
    }
}
