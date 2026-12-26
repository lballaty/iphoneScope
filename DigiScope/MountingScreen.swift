//
// File: DigiScope/MountingScreen.swift
// Description: Mounting mode's screens (Design/Mounting-Mode.md). On the camera phone: the banner "Mounting – shutter off",
//              the live picture as large as fits, and one Done control that must be HELD 1.5 s (a ring fills while it is
//              held) to leave; nothing else. The whole screen ignores every other touch (taps, swipes, pinches, holds),
//              counted and logged at most once every 5 s (operator 14:45: "making the screen insensitive for when the
//              mounting is happening"). A short tap on Done does not leave; it says to hold. On the remote: the shutter
//              row becomes the banner and a plain Done button (MountingRemoteRow); its other controls are disabled.
//              The Mounting button that turns it on sits at the start of the shutter row on both phones (MountingButton).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
// Created: 2026-12-26
//

import AVFoundation
import SwiftUI

/// The camera phone's whole screen while mounting.
struct MountingScreen: View {
    let session: AVCaptureSession
    /// The screen is switched off (black): the picture is not drawn, as on the camera screen.
    let screenDark: Bool
    /// Done was held long enough (or VoiceOver activated it); the text says how, for the log.
    let onDone: (String) -> Void

    @StateObject private var touches = MountingTouchLog()

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                MountingBanner(large: true)
                ZStack {
                    if screenDark {
                        // Nothing drawn: the screen-off overlay covers the whole screen in black (CameraScreen).
                        Color.clear
                    } else {
                        // Takes no touches at all: no focus, exposure or hold on the picture while mounting.
                        CameraPreview(session: session, onTap: { _, _, _ in }, onHold: nil)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityElement()
                .accessibilityLabel(Text("Live picture"))
                .accessibilityIdentifier("mounting.picture")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Room for the Done control below the picture (it sits in the layer above).
                Color.clear.frame(height: MountingDoneHold.rowHeight)
            }
            // Every touch outside Done lands here and does nothing (counted for the log).
            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    let moved = hypot(value.translation.width, value.translation.height)
                    touches.ignored(moved > 10 ? "swipe" : "tap")
                })
                .simultaneousGesture(MagnifyGesture().onEnded { _ in touches.ignored("pinch") })
                .accessibilityHidden(true)
            VStack {
                Spacer()
                MountingDoneHold(onDone: onDone, onShortTap: { touches.shortDone($0) })
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
        }
        .onAppear { CaptureDiagnostics.mark("mounting: screen shown [MOUNTING_SCREEN] (picture, banner, Done hold \(MountingDoneHold.seconds) s; every other touch ignored)") }
        .onDisappear { touches.flush(reason: "screen closed") }
    }
}

/// "Mounting – shutter off" with a lock. Large on the camera phone, row-sized on the remote.
struct MountingBanner: View {
    var large = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .accessibilityHidden(true)
            Text("Mounting – shutter off")
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
        }
        .font(large ? .title3.bold() : .subheadline.bold())
        .foregroundStyle(.themeInk(on: .on))
        .padding(.horizontal, 12)
        .padding(.vertical, large ? 14 : 6)
        .frame(maxWidth: .infinity, minHeight: large ? 56 : 52)
        .background(.themeOn, in: RoundedRectangle(cornerRadius: large ? 0 : 10))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("mounting.banner")
    }
}

/// The one way out on the camera phone: hold Done for 1.5 s while a ring fills. Released early, nothing happens.
struct MountingDoneHold: View {
    static let seconds = 1.5
    static let rowHeight: CGFloat = 104
    let onDone: (String) -> Void
    /// Released before the time (the seconds held), for the log and the hint.
    let onShortTap: (Double) -> Void

    @State private var progress: CGFloat = 0
    @State private var pressedAt: Date?
    @State private var finished = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(.themeDim, lineWidth: 5)
                    Circle().trim(from: 0, to: progress)
                        .stroke(.themeOn, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 34, height: 34)
                Text("Done")
                    .font(.title2.bold())
            }
            .foregroundStyle(.themeText)
            .frame(maxWidth: 420, minHeight: 64)
            .background(.themeChip, in: Capsule())
            .overlay(Capsule().stroke(.themeText.opacity(0.5), lineWidth: 1))
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: Self.seconds, maximumDistance: 40, perform: {
                finished = true
                progress = 1
                onDone(String(format: "Done held %.1f s", Self.seconds))
            }, onPressingChanged: { pressing in
                if pressing {
                    finished = false
                    pressedAt = Date()
                    withAnimation(.linear(duration: Self.seconds)) { progress = 1 }
                } else {
                    if !finished { onShortTap(pressedAt.map { Date().timeIntervalSince($0) } ?? 0) }
                    pressedAt = nil
                    withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
                }
            })
            Text("Hold Done to turn the shutter back on")
                .font(.footnote)
                .foregroundStyle(.themeText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(height: Self.rowHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Done"))
        .accessibilityHint(Text("Hold to turn the shutter back on"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("mounting.done")
        .accessibilityAction { onDone("Done activated by VoiceOver") }
    }
}

/// Counts the touches the mounting screen ignores and logs them at most once every 5 s (always on).
@MainActor
final class MountingTouchLog: ObservableObject {
    private var counts: [String: Int] = [:]
    private var lastLine = Date.distantPast
    private var pending = false

    func ignored(_ kind: String) {
        counts[kind, default: 0] += 1
        scheduleLine()
    }

    func shortDone(_ held: Double) {
        CaptureDiagnostics.mark(String(format: "mounting: Done released after %.1f s [MOUNTING_DONE_SHORT] – not left (hold %.1f s)",
                                       held, MountingDoneHold.seconds))
    }

    private func scheduleLine() {
        guard !pending else { return }
        let wait = max(0, 5 - Date().timeIntervalSince(lastLine))
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.flush(reason: nil) }
    }

    func flush(reason: String?) {
        pending = false
        guard !counts.isEmpty else { return }
        let text = counts.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)\($0.value == 1 ? "" : "s")" }.joined(separator: ", ")
        CaptureDiagnostics.mark("mounting: touches ignored [MOUNTING_TOUCH_IGNORED]: \(text)\(reason.map { " (\($0))" } ?? "")")
        counts = [:]
        lastLine = Date()
    }
}

/// The remote's shutter row while the camera phone is mounting: the banner and a plain Done (the remote is not being
/// clamped, so a tap is enough there).
struct MountingRemoteRow: View {
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            MountingBanner()
            Button(action: onDone) {
                Text("Done")
                    .font(.headline)
                    .frame(minWidth: 56, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityHint(Text("Turns the camera phone's shutter back on"))
            .accessibilityIdentifier("mounting.remoteDone")
        }
        .frame(height: 64)
    }
}

/// Turns mounting mode on: at the start of the shutter row, on the camera phone and the remote.
struct MountingButton: View {
    let action: () -> Void

    var body: some View {
        // The same 44 pt tile as the Review slot at the row's other end.
        Button(action: action) {
            Image(systemName: "lock.shield")
                .font(.title2)
                .frame(width: 44, height: 44)
                .background(.themeText.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        }
        .accessibilityLabel(Text("Mounting mode"))
        .accessibilityHint(Text("Turns the shutter off while you put the phone on the scope"))
        .accessibilityIdentifier("mounting.on")
    }
}
