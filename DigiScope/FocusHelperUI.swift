//
// File: DigiScope/FocusHelperUI.swift
// Description: Below-photo scope focus readout and feedback on the phone operating it.
// Author: Libor Ballaty, with Codex (iphonescope worker-b3rawcheck)
// Created: 2026-12-12
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the meter in the theme's roles (Design/Themes.md)
//

import AVFoundation
import SwiftUI
import UIKit

struct ScopeFocusStrip: View {
    let state: ScopeFocusState
    var done: (() -> Void)? = nil

    var body: some View {
        let reading = state.reading
        HStack(spacing: 8) {
            if let reading {
                GeometryReader { geo in
                    let width = geo.size.width
                    // Leave room above the held best so a new high is visible before it has held.
                    let reference = max(reading.score, reading.best * 1.15, 0.001)
                    ZStack(alignment: .leading) {
                        Capsule().fill(.themeDim.opacity(0.25))
                        Capsule().fill(.themeOn).frame(width: width * reading.score / reference)
                        if reading.best > 0 {
                            Rectangle().fill(.themeText).frame(width: 2)
                                .offset(x: (width - 2) * reading.best / reference)
                        }
                    }
                }
                .frame(width: 60, height: 7)
                .accessibilityLabel("Sharpness")
                .accessibilityValue(Text(reading.shownNumbers))
            }
            Group {
                if state.awaitingFrames { Text("Waiting for camera readings") }
                else { Text((reading?.hint ?? .starting).shownName) }
            }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let done {
                Button("Done", action: done)
            }
        }
        .font(.caption)
        .padding(.horizontal, 8)
        .frame(height: PhotoInfoStrip.height)
        .accessibilityIdentifier("scopeFocusStrip")
    }
}

/// Plays short pulses from the latest reading. A missing reading leaves no audio queued.
@MainActor
private final class ScopeFocusFeedbackPlayer: ObservableObject {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
    private var configured = false
    private var reportedError = false
    private var lastHint: FocusHint?

    func update(_ reading: FocusHelperReading?, sound: Bool, haptic: Bool) {
        guard let reading, sound || haptic else {
            stop()
            return
        }
        let atBest = reading.hint == .atBest && lastHint != .atBest
        lastHint = reading.hint
        if atBest, haptic { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        if sound {
            play(frequency: 240 + 720 * reading.level, click: atBest)
        } else {
            stopAudio()
        }
    }

    func stop() {
        lastHint = nil
        reportedError = false
        stopAudio()
    }

    private func stopAudio() {
        guard engine.isRunning else { return }
        player.stop()
        engine.stop()
    }

    private func play(frequency: Double, click: Bool) {
        guard !reportedError else { return }
        if !configured {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            configured = true
        }
        if !engine.isRunning {
            do { try engine.start() } catch {
                CaptureDiagnostics.mark("focus helper: sound unavailable: \(error.localizedDescription)", level: .error)
                reportedError = true
                return
            }
        }
        let count = AVAudioFrameCount(format.sampleRate * 0.16)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
              let samples = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = count
        for i in 0..<Int(count) {
            let t = Double(i) / format.sampleRate
            let envelope = max(0, min(1, t / 0.012, (0.16 - t) / 0.02))
            let tick = click && t < 0.032 ? 0.18 * sin(2 * .pi * 1_800 * t) * (1 - t / 0.032) : 0
            samples[i] = Float(envelope * 0.12 * sin(2 * .pi * frequency * t) + tick)
        }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }
}

struct ScopeFocusFeedback: ViewModifier {
    var reading: FocusHelperReading?
    var sound: Bool
    var haptic: Bool
    @StateObject private var player = ScopeFocusFeedbackPlayer()

    func body(content: Content) -> some View {
        content
            .onChange(of: reading) { _, value in player.update(value, sound: sound, haptic: haptic) }
            .onChange(of: sound) { _, on in player.update(reading, sound: on, haptic: haptic) }
            .onChange(of: haptic) { _, on in player.update(reading, sound: sound, haptic: on) }
            .onDisappear { player.stop() }
    }
}
