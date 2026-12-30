//
// File: DigiScope/VideoAudio.swift
// Description: Sound for videos (Design/Video-Settings.md): the microphone's input and audio data output on the camera
//              session, only in Video mode with sound on (so the microphone light and the permission question appear
//              only then); the microphone list and choice (AVAudioSession inputs, an external one when attached); the
//              level for the meter, read from the audio connection's own channel levels (computed by AVFoundation, no
//              per-sample work here) and published 5 times a second. Audio buffers are handed to the current recorder.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30
//

import AVFoundation

final class VideoAudio: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    private let output = AVCaptureAudioDataOutput()
    private var input: AVCaptureDeviceInput?
    let queue = DispatchQueue(label: "DigiScope.audio")
    /// Takes each audio buffer while recording (set and cleared on `queue`).
    private var sink: ((CMSampleBuffer) -> Void)?
    /// Level per second for the log (queue).
    private var levelSum = 0.0, levelCount = 0, levelPeak = -160.0, lastLevelLog = Date.distantPast, lastLevelSent = Date.distantPast
    /// Called on `queue` about 5 times a second with the average level (dBFS) while attached.
    var onLevel: ((Double) -> Void)?

    var isAttached: Bool { input != nil }

    /// Microphones to choose from (the phone's own first). Only listed when the app may use the microphone.
    static func microphones() -> [VideoMicrophone] {
        #if targetEnvironment(macCatalyst)
        return []
        #else
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return [] }
        return (AVAudioSession.sharedInstance().availableInputs ?? []).map { VideoMicrophone(id: $0.uid, name: $0.portName) }
        #endif
    }

    /// Asks for the microphone once (main). Returns whether sound can be recorded.
    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    /// Adds (or removes) the microphone on the session. Call inside begin/commitConfiguration, on the session queue.
    /// Returns a log line.
    @discardableResult
    func attach(_ on: Bool, session: AVCaptureSession, microphone: String?) -> String {
        if !on {
            guard let input else { return "video audio [VIDEO_AUDIO]: off" }
            session.removeInput(input)
            if session.outputs.contains(output) { session.removeOutput(output) }
            self.input = nil
            return "video audio [VIDEO_AUDIO]: microphone removed from the camera"
        }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            return "video audio [VIDEO_AUDIO]: no microphone access (\(AVCaptureDevice.authorizationStatus(for: .audio).rawValue)): video without sound"
        }
        #if !targetEnvironment(macCatalyst)
        if let microphone, let port = AVAudioSession.sharedInstance().availableInputs?.first(where: { $0.uid == microphone }) {
            do { try AVAudioSession.sharedInstance().setPreferredInput(port) } catch {
                CaptureDiagnostics.mark("video audio [VIDEO_AUDIO]: microphone \(port.portName) could not be chosen: \(error.localizedDescription)", level: .warning)
            }
        } else {
            try? AVAudioSession.sharedInstance().setPreferredInput(nil)
        }
        #endif
        if input != nil { return "video audio [VIDEO_AUDIO]: already on" }
        guard let mic = AVCaptureDevice.default(for: .audio) else { return "video audio [VIDEO_AUDIO]: no microphone found" }
        do {
            let made = try AVCaptureDeviceInput(device: mic)
            guard session.canAddInput(made), session.canAddOutput(output) || session.outputs.contains(output) else {
                return "video audio [VIDEO_AUDIO]: the camera refused the microphone"
            }
            session.addInput(made)
            if !session.outputs.contains(output) { session.addOutput(output) }
            output.setSampleBufferDelegate(self, queue: queue)
            input = made
            return "video audio [VIDEO_AUDIO]: microphone \(mic.localizedName), AAC \(VideoFormatRules.audioBitrate / 1000) kb/s mono"
        } catch {
            return "video audio [VIDEO_AUDIO]: microphone failed: \(error.localizedDescription)"
        }
    }

    /// The recorder takes audio from now (nil stops). Any queue.
    func setSink(_ sink: ((CMSampleBuffer) -> Void)?) {
        queue.async {
            self.sink = sink
            self.levelSum = 0; self.levelCount = 0; self.levelPeak = -160
        }
    }

    /// AAC settings for the recorder's audio track, from the first buffer's format.
    static func writerSettings(for buffer: CMSampleBuffer) -> [String: Any] {
        var rate = 48_000.0
        if let desc = CMSampleBufferGetFormatDescription(buffer),
           let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee, asbd.mSampleRate > 0 {
            rate = asbd.mSampleRate
        }
        return [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1, AVSampleRateKey: rate,
                AVEncoderBitRateKey: VideoFormatRules.audioBitrate]
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        sink?(sampleBuffer)
        // Levels the connection already measured (no per-sample work).
        guard let channel = connection.audioChannels.first else { return }
        let avg = Double(channel.averagePowerLevel), peak = Double(channel.peakHoldLevel)
        levelSum += avg; levelCount += 1; levelPeak = max(levelPeak, peak)
        let now = Date()
        if now.timeIntervalSince(lastLevelSent) >= 0.2 {
            lastLevelSent = now
            onLevel?(avg)
        }
        if sink != nil, now.timeIntervalSince(lastLevelLog) >= 1, levelCount > 0 {
            lastLevelLog = now
            CaptureDiagnostics.mark(String(format: "video audio [VIDEO_AUDIO]: level avg %.0f dBFS peak %.0f dBFS", levelSum / Double(levelCount), levelPeak))
            levelSum = 0; levelCount = 0; levelPeak = -160
        }
    }
}
