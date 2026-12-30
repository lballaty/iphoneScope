//
// File: DigiScope/VideoSettingsTest.swift
// Description: Device test for the video settings (Design/Video-Settings.md), run on the camera phone after the
//              start-up restore with -diagVideoSettingsTest YES (diagnostics launches only). Records 5 s at 1080p 30 fps
//              without sound, then 5 s at 720p at the fastest rate offered up to 60 fps with sound (sound only when the
//              microphone is already allowed: no permission question in an unattended test; otherwise logged PENDING),
//              and checks each file as written (its size, frame rate and sound track, read back from the file by
//              VideoRecorder.fileFacts), the format chosen, and that Video mode, the settings and the mode are put back
//              as found. Each check logs "videosettings test: PASS|FAIL|PENDING <what>"; the clips are saved like any
//              video in a test launch, so their Photos ids are on the test record (TestPhotoRecord) and nothing else is
//              touched. Tools/DeviceTests/videosettings.sh reads the lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30
//

import AVFoundation
import Foundation

extension CameraModel {
    static var videoSettingsTestOn: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagVideoSettingsTest")
    }

    func videoSettingsTestAfterRestore() {
        guard Self.videoSettingsTestOn else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await self.videoSettingsTest()
        }
    }

    /// Width, height, fps and sound from a "file [VIDEO_FILE]: 1920x1080 (shown 1080x1920), 30.00 fps, … audio yes" line.
    static func parseFileFacts(_ line: String) -> (width: Int, height: Int, fps: Double, audio: Bool)? {
        let scanner = line.components(separatedBy: "]: ").last ?? ""
        let parts = scanner.components(separatedBy: ", ")
        guard let size = parts.first?.components(separatedBy: " ").first?.split(separator: "x"), size.count == 2,
              let w = Int(size[0]), let h = Int(size[1]),
              let fpsPart = parts.first(where: { $0.hasSuffix(" fps") }), let fps = Double(fpsPart.dropLast(4)) else { return nil }
        return (w, h, fps, line.hasSuffix("audio yes"))
    }

    @MainActor
    private func videoSettingsTest() async {
        func check(_ ok: Bool, _ what: String) { CaptureDiagnostics.mark("videosettings test: \(ok ? "PASS" : "FAIL") \(what)") }
        func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }

        let foundSettings = videoSettings, foundMode = captureMode
        let micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        CaptureDiagnostics.mark("videosettings test: start, found \(foundSettings.logText(scopeMode: scopeMode.rawValue)), mode \(foundMode.rawValue), microphone \(micAllowed ? "allowed" : "not allowed")")

        // Mounting mode left on (by an earlier run or the person) blocks every recording: off for the test, back after
        // (first device run 2026-12-30 23:21: both clips were "capture BLOCKED" by mounting left on at launch).
        let foundMounting = mounting.isOn
        if foundMounting {
            CaptureDiagnostics.mark("videosettings test: mounting mode was on at the start; off for the test, back on at the end")
            setMounting(false, source: "video settings test")
            await pause(3)
        }

        // Video mode via the Photo / Video switch.
        setPhotoVideo(true, source: "video settings test")
        await pause(2)
        check(captureMode == .video, "Photo / Video switch: Video mode (\(captureMode.rawValue))")

        let fastest720 = VideoFormatRules.offeredFrameRates(cameraFormatsForTest, resolution: .hd720).filter { $0 <= 60 }.max() ?? 30
        let cases: [(VideoSettings, String)] = [
            (VideoSettings(resolution: .hd1080, fps: 30, sound: false, stabilization: .off), "1080p 30 fps, no sound"),
            (VideoSettings(resolution: .hd720, fps: fastest720, sound: micAllowed, stabilization: .off), "720p \(fastest720) fps, sound \(micAllowed ? "on" : "off")"),
        ]
        for (settings, label) in cases {
            setVideoSettings(settings, source: "video settings test")
            await pause(3)
            guard let choice = videoChoice else {
                check(false, "\(label): no video format applied")
                continue
            }
            check(choice.resolution == settings.resolution && choice.fps == settings.fps,
                  "\(label): format \(choice.resolution.rawValue) \(choice.fps) fps from \(choice.candidate.width)x\(choice.candidate.height)")
            let before = videoFilesFinished
            startRecording(maxSeconds: 5)
            var waited = 0.0
            while videoFilesFinished == before && waited < 40 {
                await pause(0.5)
                waited += 0.5
            }
            guard videoFilesFinished > before, let facts = Self.parseFileFacts(lastVideoFileFacts) else {
                check(false, "\(label): no file facts within 40 s (\(lastVideoFileFacts))")
                continue
            }
            let long = max(facts.width, facts.height), short = min(facts.width, facts.height)
            check(long == settings.resolution.width && short == settings.resolution.height,
                  "\(label): file \(facts.width)x\(facts.height) (expected \(settings.resolution.width)x\(settings.resolution.height))")
            check(abs(facts.fps - Double(settings.fps)) <= max(1.5, Double(settings.fps) * 0.05),
                  "\(label): file \(String(format: "%.2f", facts.fps)) fps (expected \(settings.fps))")
            check(facts.audio == settings.sound, "\(label): sound track \(facts.audio ? "yes" : "none") (expected \(settings.sound ? "yes" : "none"))")
            await pause(2)
        }
        if !micAllowed {
            CaptureDiagnostics.mark("videosettings test: PENDING sound: the microphone is not allowed yet (allow it once by hand, then run again)")
        }

        // Put back as found.
        setVideoSettings(foundSettings, source: "video settings test (put back)")
        setCaptureMode(foundMode)
        await pause(2)
        check(videoSettings == foundSettings, "settings put back (\(videoSettings.logText(scopeMode: scopeMode.rawValue)))")
        check(captureMode == foundMode, "mode put back (\(captureMode.rawValue))")
        if foundMounting {
            setMounting(true, source: "video settings test (put back)")
            await pause(2)
            check(mounting.isOn, "mounting mode put back on")
        }
        CaptureDiagnostics.mark("videosettings test: end")
    }
}
