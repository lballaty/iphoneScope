//
// File: DigiScope/VideoSettings.swift
// Description: Video settings and their rules (release plan J10 + E11, Design/Video-Settings.md). Pure (Foundation
//              only), so Tools/VideoSettings/VideoSettingsCheck checks them on the Mac; Android ports the same rules
//              (VideoSettings.kt, JVM VideoSettingsTest):
//                - VideoSettings: resolution (720p / 1080p / 4K), frame rate (24 / 25 / 30 / 60, more where the
//                  camera allows), sound on/off and the microphone, stabilisation (Off / Standard / Cinematic; the
//                  default Off in Scope, Standard in No scope), stored as JSON;
//                - VideoFormatRules: which camera format records a setting (4:3 formats only, the 16:9 video a centre
//                  crop of it, so the live picture, taps, loupe, ring and remote keep their 3:4 picture), what each
//                  choice falls back to and why, the offered choices, the bitrate and MB a minute, the slowest
//                  shutter for a frame rate, the heat advice before iOS throttles, the always-on log lines;
//                - VideoFrameStep: frame-by-frame stepping in Review (frame number <-> time, clamped);
//                - PhotoVideoSwitchLayout: where the Photo / Video switch sits (the margin beside the photo, else inside
//                  it under 4 % of the photo with the drift arrow lifted, else not shown).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): PhotoVideoSwitchLayout (the switch overlapped the drift arrow and covered 10 % of the photo)
//

import Foundation
import CoreGraphics

// MARK: - The settings

enum VideoResolution: String, Codable, CaseIterable {
    case hd720 = "720p"
    case hd1080 = "1080p"
    case uhd4k = "4K"

    /// Landscape pixels of the recorded file (the sensor's way round; the file is turned upright for playback).
    var width: Int {
        switch self {
        case .hd720: return 1280
        case .hd1080: return 1920
        case .uhd4k: return 3840
        }
    }

    var height: Int {
        switch self {
        case .hd720: return 720
        case .hd1080: return 1080
        case .uhd4k: return 2160
        }
    }

    /// Shown as is in every language (720p, 1080p, 4K are names, not words).
    var shownName: String { rawValue }

    /// Next smaller resolution, for a fallback.
    var smaller: VideoResolution? {
        switch self {
        case .hd720: return nil
        case .hd1080: return .hd720
        case .uhd4k: return .hd1080
        }
    }
}

enum VideoStabilization: String, Codable, CaseIterable {
    case off = "Off"
    case standard = "Standard"
    case cinematic = "Cinematic"

    /// One step weaker, for a fallback (Cinematic -> Standard -> Off).
    var weaker: VideoStabilization? {
        switch self {
        case .cinematic: return .standard
        case .standard: return .off
        case .off: return nil
        }
    }
}

struct VideoSettings: Codable, Equatable {
    var resolution: VideoResolution = .hd1080
    /// Frames a second asked for (VideoFormatRules.frameRateChoices; a higher one where the camera allows).
    var fps: Int = 30
    /// Sound in the video. Off by default: a scope on a tripod mostly hears wind and handling, and the microphone is
    /// asked for only when someone wants sound.
    var sound: Bool = false
    /// The stabilisation chosen; nil = the mode's default (Off in Scope, Standard in No scope).
    var stabilization: VideoStabilization?
    /// The microphone chosen (the input's id), nil = the phone's own.
    var microphone: String?

    /// UserDefaults key on the camera phone.
    static let key = "videoSettings"

    init(resolution: VideoResolution = .hd1080, fps: Int = 30, sound: Bool = false,
         stabilization: VideoStabilization? = nil, microphone: String? = nil) {
        self.resolution = resolution
        self.fps = fps
        self.sound = sound
        self.stabilization = stabilization
        self.microphone = microphone
    }

    /// Decodes what is stored or sent; anything missing or unknown falls back to its default, so a newer phone's
    /// value never stops an older one from reading the rest.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        resolution = (try? c.decodeIfPresent(String.self, forKey: .resolution)).flatMap(VideoResolution.init(rawValue:)) ?? .hd1080
        fps = VideoFormatRules.clampFPS((try? c.decodeIfPresent(Int.self, forKey: .fps)) ?? 30)
        sound = (try? c.decodeIfPresent(Bool.self, forKey: .sound)) ?? false
        stabilization = (try? c.decodeIfPresent(String.self, forKey: .stabilization)).flatMap(VideoStabilization.init(rawValue:))
        microphone = try? c.decodeIfPresent(String.self, forKey: .microphone)
    }

    /// The stabilisation in effect in a Scope mode ("scope" / "noScope", ScopeMode's raw values).
    func effectiveStabilization(scopeMode: String?) -> VideoStabilization {
        stabilization ?? VideoFormatRules.defaultStabilization(scopeMode: scopeMode)
    }

    /// Stored JSON (nil if it could not be made).
    var stored: Data? { try? JSONEncoder().encode(self) }

    static func load(_ data: Data?) -> VideoSettings {
        guard let data, let value = try? JSONDecoder().decode(VideoSettings.self, from: data) else { return VideoSettings() }
        return value
    }

    /// For the log and the setup record: "1080p 30 fps, sound off, stabilisation Off (Scope default)".
    func logText(scopeMode: String?) -> String {
        let stab = effectiveStabilization(scopeMode: scopeMode)
        return "\(resolution.rawValue) \(fps) fps, sound \(sound ? "on" : "off")\(sound && microphone != nil ? " (microphone chosen)" : ""), stabilisation \(stab.rawValue)\(stabilization == nil ? " (mode default)" : "")"
    }
}

// MARK: - What the camera offers

/// One camera format as the rules see it (AVCaptureDevice.Format on iOS, a Camera2 size on Android).
struct VideoFormatCandidate: Equatable {
    /// Its position in the camera's list, so the camera code can find it again.
    var index: Int
    /// Landscape pixels.
    var width: Int
    var height: Int
    var minFPS: Double
    var maxFPS: Double
    var stabilization: Set<VideoStabilization>
    /// Binned (2x2) formats: less detail, less power, more low-light headroom.
    var binned: Bool = false
    /// Full-range YUV (420f) rather than video range.
    var fullRange: Bool = true

    var isFourByThree: Bool { abs(Double(width) / Double(max(height, 1)) - 4.0 / 3.0) < 0.01 }
    func allows(fps: Int) -> Bool { Double(fps) >= minFPS - 0.01 && Double(fps) <= maxFPS + 0.01 }
    /// The format holds a centred 16:9 crop of `resolution` at its own pixels (no upscaling).
    func holds(_ resolution: VideoResolution) -> Bool { width >= resolution.width && height >= resolution.height }
}

/// The format chosen for a setting, with what had to give way.
struct VideoFormatChoice: Equatable {
    var candidate: VideoFormatCandidate
    var resolution: VideoResolution
    var fps: Int
    var stabilization: VideoStabilization
    /// What differs from the setting and why, in English for the log ("4K not offered at 60 fps: 1080p").
    var fallbacks: [String]

    /// The centred 16:9 area of the format's frame that becomes the video (landscape pixels, even numbers).
    var crop: (x: Int, y: Int, width: Int, height: Int) {
        VideoFormatRules.centreCrop(frameWidth: candidate.width, frameHeight: candidate.height)
    }
}

enum VideoFormatRules {
    /// The frame rates offered by name; a higher one (120, 240) only where a 4:3 format reaches it.
    static let frameRateChoices = [24, 25, 30, 60]
    static let highFrameRates = [120, 240]

    static func clampFPS(_ fps: Int) -> Int { max(1, min(240, fps)) }

    /// Off in Scope (the scope is on a tripod and stabilisation crops and delays the picture), Standard in No scope.
    static func defaultStabilization(scopeMode: String?) -> VideoStabilization {
        scopeMode == "noScope" ? .standard : .off
    }

    /// The formats a video may use: 4:3 only, so the live picture keeps its 3:4 shape everywhere (Design/Video-Settings.md).
    static func usable(_ candidates: [VideoFormatCandidate]) -> [VideoFormatCandidate] {
        candidates.filter { $0.isFourByThree && $0.maxFPS >= 23.9 }
    }

    /// Resolutions some usable format can record at `fps` frames or more (any rate when nil).
    static func offeredResolutions(_ candidates: [VideoFormatCandidate]) -> [VideoResolution] {
        let u = usable(candidates)
        return VideoResolution.allCases.filter { r in u.contains { $0.holds(r) } }
    }

    /// Frame rates offered at a resolution: 24/25/30/60 that a format holding it reaches, plus 120/240 where one does.
    static func offeredFrameRates(_ candidates: [VideoFormatCandidate], resolution: VideoResolution) -> [Int] {
        let u = usable(candidates).filter { $0.holds(resolution) }
        return (frameRateChoices + highFrameRates).filter { fps in u.contains { $0.allows(fps: fps) } }
    }

    /// Stabilisation offered at a resolution and frame rate (Off always).
    static func offeredStabilization(_ candidates: [VideoFormatCandidate], resolution: VideoResolution, fps: Int) -> [VideoStabilization] {
        let u = usable(candidates).filter { $0.holds(resolution) && $0.allows(fps: fps) }
        return VideoStabilization.allCases.filter { s in s == .off || u.contains { $0.stabilization.contains(s) } }
    }

    /// The format for a setting. Resolution first (the setting's, else the next smaller one that exists), then the
    /// frame rate (the setting's, else the fastest under it at that resolution), then stabilisation (the setting's,
    /// else one step weaker). Among the formats left: the smallest that holds the crop (less to read out and scale,
    /// less heat), then not binned (full detail), then full range, then the lowest top frame rate that still reaches
    /// the rate. nil only when the camera has no usable format.
    static func choose(_ settings: VideoSettings, scopeMode: String?, candidates: [VideoFormatCandidate]) -> VideoFormatChoice? {
        let u = usable(candidates)
        guard !u.isEmpty else { return nil }
        var notes: [String] = []
        // 1. Resolution.
        var resolution = settings.resolution
        while !u.contains(where: { $0.holds(resolution) }) {
            guard let smaller = resolution.smaller else { break }
            notes.append("\(resolution.rawValue) not offered by this camera: \(smaller.rawValue)")
            resolution = smaller
        }
        var fitting = u.filter { $0.holds(resolution) }
        if fitting.isEmpty {
            // Not even 720p: the largest format there is, scaled down by the recorder.
            notes.append("no format holds \(resolution.rawValue): the largest there is")
            fitting = [u.max { $0.width * $0.height < $1.width * $1.height }!]
        }
        // 2. Frame rate.
        let asked = clampFPS(settings.fps)
        var fps = asked
        if !fitting.contains(where: { $0.allows(fps: fps) }) {
            let offered = (frameRateChoices + highFrameRates).filter { r in fitting.contains { $0.allows(fps: r) } }
            let under = offered.filter { $0 < asked }.max()
            let best = under ?? offered.min() ?? Int(fitting.map(\.maxFPS).max() ?? 30)
            // At this resolution the rate isn't there; a smaller resolution may have it, but the person chose the size.
            notes.append("\(asked) fps not offered at \(resolution.rawValue): \(best) fps")
            fps = best
        }
        fitting = fitting.filter { $0.allows(fps: fps) }
        if fitting.isEmpty { fitting = u.filter { $0.holds(resolution) } }
        // 3. Stabilisation.
        let wanted = settings.effectiveStabilization(scopeMode: scopeMode)
        var stab = wanted
        while stab != .off && !fitting.contains(where: { $0.stabilization.contains(stab) }) {
            let weaker = stab.weaker ?? .off
            notes.append("stabilisation \(stab.rawValue) not offered at \(resolution.rawValue) \(fps) fps: \(weaker.rawValue)")
            stab = weaker
        }
        if stab != .off { fitting = fitting.filter { $0.stabilization.contains(stab) } }
        // 4. Among the rest.
        let chosen = fitting.min { a, b in
            if a.width * a.height != b.width * b.height { return a.width * a.height < b.width * b.height }
            if a.binned != b.binned { return !a.binned }
            if a.fullRange != b.fullRange { return a.fullRange }
            if a.maxFPS != b.maxFPS { return a.maxFPS < b.maxFPS }
            return a.index < b.index
        }!
        return VideoFormatChoice(candidate: chosen, resolution: resolution, fps: fps, stabilization: stab, fallbacks: notes)
    }

    /// The centred 16:9 area of a landscape frame (even numbers). A 4:3 frame loses a band top and bottom.
    static func centreCrop(frameWidth: Int, frameHeight: Int) -> (x: Int, y: Int, width: Int, height: Int) {
        let even = { (v: Double) in max(2, Int(v / 2) * 2) }
        var w = frameWidth, h = even(Double(frameWidth) * 9 / 16)
        if h > frameHeight {
            h = even(Double(frameHeight))
            w = even(Double(frameHeight) * 16 / 9)
        }
        return ((frameWidth - w) / 2 / 2 * 2, (frameHeight - h) / 2 / 2 * 2, w, h)
    }

    /// The 16:9 video's share of the 3:4 portrait picture, for the live mask: (x, y, width, height) as fractions of
    /// the upright picture. Portrait: the sensor's long side is the picture's height.
    static func uprightMask(frameWidth: Int, frameHeight: Int) -> (x: Double, y: Double, width: Double, height: Double) {
        let c = centreCrop(frameWidth: frameWidth, frameHeight: frameHeight)
        // Upright: the landscape x runs down the picture, the landscape y across it.
        let fw = Double(frameWidth), fh = Double(frameHeight)
        return (Double(c.y) / fh, Double(c.x) / fw, Double(c.height) / fh, Double(c.width) / fw)
    }

    // MARK: Bitrate

    /// Bits per pixel per frame for HEVC, from Apple's own sizes (Settings > Camera > Record Video: 1080p 30 fps HEVC
    /// about 60 MB a minute = 8 Mb/s). H.264 needs about twice as much for the same look.
    static let hevcBitsPerPixel = 0.129
    static let h264BitsPerPixel = 0.258

    /// Average bits a second asked of the encoder (and the estimate logged). Rates above 60 fps grow by the square
    /// root of the rate (motion between frames is smaller), as Apple's 4K 60 fps (400 MB/min) shows against 30 fps.
    static func bitrate(width: Int, height: Int, fps: Int, hevc: Bool) -> Int {
        let effectiveFPS = fps <= 30 ? Double(fps) : 30 * (Double(fps) / 30).squareRoot() * 1.2
        let bpp = hevc ? hevcBitsPerPixel : h264BitsPerPixel
        return Int((Double(width * height) * effectiveFPS * bpp).rounded())
    }

    /// Audio: AAC at 128 kb/s, mono (one microphone).
    static let audioBitrate = 128_000

    /// Megabytes a minute for a video bitrate (plus sound when on).
    static func megabytesPerMinute(videoBitrate: Int, sound: Bool) -> Double {
        Double(videoBitrate + (sound ? audioBitrate : 0)) * 60 / 8 / 1_000_000
    }

    /// Whole minutes of video that fit in `freeBytes`, keeping 500 MB free for the phone (storage warning's red line).
    static func minutesThatFit(freeBytes: Int64, videoBitrate: Int, sound: Bool) -> Int {
        let usable = max(0, Double(freeBytes) - 500_000_000)
        let perMinute = megabytesPerMinute(videoBitrate: videoBitrate, sound: sound) * 1_000_000
        return perMinute > 0 ? Int(usable / perMinute) : 0
    }

    // MARK: Exposure while recording

    /// The slowest shutter a frame rate allows: a frame cannot be exposed longer than it lasts.
    static func slowestShutter(fps: Int) -> Double { 1 / Double(max(1, fps)) }

    /// A manual shutter clamped for recording at `fps` (nil when it already fits).
    static func shutterForRecording(_ duration: Double, fps: Int) -> Double? {
        let limit = slowestShutter(fps: fps)
        return duration > limit + 1e-9 ? limit : nil
    }

    // MARK: Heat

    enum HeatAdvice: String, Equatable {
        /// Heavy settings on a warm phone: iOS may soon slow the camera.
        case warmHeavy
        /// Hot: frames are likely to be dropped; lower the settings or pause.
        case hot
        /// Critical: iOS may stop the camera at any moment.
        case critical
    }

    /// Heavy settings: 4K, or more than 30 fps, or Cinematic stabilisation (all three load the image processor).
    static func isHeavy(resolution: VideoResolution, fps: Int, stabilization: VideoStabilization) -> Bool {
        resolution == .uhd4k || fps > 30 || stabilization == .cinematic
    }

    /// Advice for ProcessInfo's thermal state (0 nominal, 1 fair, 2 serious, 3 critical). iOS starts throttling the
    /// camera at serious; at fair the heavy settings are warned of first, so the warning comes before the throttling.
    static func heatAdvice(thermalState: Int, resolution: VideoResolution, fps: Int, stabilization: VideoStabilization) -> HeatAdvice? {
        switch thermalState {
        case ...0: return nil
        case 1: return isHeavy(resolution: resolution, fps: fps, stabilization: stabilization) ? .warmHeavy : nil
        case 2: return .hot
        default: return .critical
        }
    }

    /// Lighter settings to suggest when hot: 1080p, at most 30 fps, Cinematic -> Standard.
    static func lighter(_ s: VideoSettings) -> VideoSettings {
        var out = s
        if out.resolution == .uhd4k { out.resolution = .hd1080 }
        if out.fps > 30 { out.fps = 30 }
        if out.stabilization == .cinematic { out.stabilization = .standard }
        return out
    }

    // MARK: Dropped frames

    /// The recording's dropped frames are worth a warning (same threshold as before: more than 2).
    static func droppedWorthWarning(_ dropped: Int) -> Bool { dropped > 2 }

    /// Dropped share in per cent of the frames expected over `seconds`.
    static func droppedPercent(dropped: Int, seconds: Double, fps: Int) -> Double {
        let expected = seconds * Double(fps)
        return expected > 0 ? Double(dropped) / expected * 100 : 0
    }

    // MARK: Log lines (always on)

    /// "video format [VIDEO_FORMAT]: 1080p 30 fps from 1920x1440 (formats' fps 1-60, binned no, full range yes),
    /// crop 1920x1080 at 0,180, stabilisation Off, HEVC ~8.0 Mb/s (60 MB/min), sound off; fallbacks: none"
    static func logLine(_ c: VideoFormatChoice, codec: String, hevc: Bool, sound: Bool) -> String {
        let rate = bitrate(width: c.resolution.width, height: c.resolution.height, fps: c.fps, hevc: hevc)
        let crop = c.crop
        return String(format: "video format [VIDEO_FORMAT]: %@ %d fps from %dx%d (format's fps %.0f-%.0f, binned %@, full range %@), crop %dx%d at %d,%d, stabilisation %@, %@ ~%.1f Mb/s (%.0f MB/min), sound %@; fallbacks: %@",
                      c.resolution.rawValue, c.fps, c.candidate.width, c.candidate.height, c.candidate.minFPS, c.candidate.maxFPS,
                      c.candidate.binned ? "yes" : "no", c.candidate.fullRange ? "yes" : "no",
                      crop.width, crop.height, crop.x, crop.y, c.stabilization.rawValue, codec,
                      Double(rate) / 1_000_000, megabytesPerMinute(videoBitrate: rate, sound: sound),
                      sound ? "on" : "off", c.fallbacks.isEmpty ? "none" : c.fallbacks.joined(separator: "; "))
    }
}

// MARK: - Manual settings held while recording

/// While recording, what the person set by hand stays: a command that would hand exposure, white balance or focus back
/// to the camera's automatics is refused. Changing the manual value itself is allowed (the person's own choice).
enum VideoRecordingHold {
    enum Held: String, Equatable { case exposure, whiteBalance, focus }

    /// `kind`: the command's case name (RemoteCommand log text up to "("). nil = allowed.
    static func refusal(kind: String, manualExposure: Bool, exposureLocked: Bool, whiteBalanceAuto: Bool,
                        focusLocked: Bool) -> Held? {
        let exposureHeld = manualExposure || exposureLocked
        switch kind {
        case "autoExposure": return exposureHeld ? .exposure : nil
        case "toggleExposureLock": return exposureLocked ? .exposure : nil
        case "autoWhiteBalance": return whiteBalanceAuto ? nil : .whiteBalance
        case "unlock", "autoFocusOnly": return focusLocked ? .focus : exposureHeld && kind == "unlock" ? .exposure : nil
        // A tap or hold on the picture focuses and meters there.
        case "focusAt", "lockAEAFAt", "focusAndLockCentre":
            return focusLocked ? .focus : exposureHeld ? .exposure : nil
        default: return nil
        }
    }

    static func logLine(_ held: Held, kind: String, source: String) -> String {
        "video exposure held [VIDEO_EXPOSURE]: \(kind) refused while recording (\(held.rawValue) set by hand), from the \(source)"
    }
}

// MARK: - What the camera phone tells its remotes

/// A microphone that can be chosen (the phone's own is "built-in").
struct VideoMicrophone: Codable, Equatable, Hashable {
    var id: String
    var name: String
}

/// The camera phone's choices for the settings sheet, on both phones: what can be chosen now and what a recording
/// with the current settings gets.
struct VideoOffered: Codable, Equatable {
    var resolutions: [VideoResolution]
    /// Frame rates offered at the settings' resolution.
    var frameRates: [Int]
    /// Stabilisation offered at the settings' resolution and frame rate.
    var stabilization: [VideoStabilization]
    /// Microphones when more than one is attached (empty: only the phone's own, no choice shown).
    var microphones: [VideoMicrophone]
    /// What a recording gets after fallbacks (resolution, fps, stabilisation).
    var used: VideoSettings?
    /// About this many megabytes a minute, and whole minutes that fit in the free storage (nil: unknown).
    var megabytesPerMinute: Double
    var minutesFit: Int?

    /// Built from the camera's formats (nil: no usable format).
    static func make(settings: VideoSettings, scopeMode: String?, candidates: [VideoFormatCandidate], hevc: Bool,
                     microphones: [VideoMicrophone], freeBytes: Int64?) -> VideoOffered? {
        guard let choice = VideoFormatRules.choose(settings, scopeMode: scopeMode, candidates: candidates) else { return nil }
        var used = settings
        used.resolution = choice.resolution
        used.fps = choice.fps
        used.stabilization = choice.stabilization
        let rate = VideoFormatRules.bitrate(width: choice.resolution.width, height: choice.resolution.height, fps: choice.fps, hevc: hevc)
        return VideoOffered(resolutions: VideoFormatRules.offeredResolutions(candidates),
                            frameRates: VideoFormatRules.offeredFrameRates(candidates, resolution: choice.resolution),
                            stabilization: VideoFormatRules.offeredStabilization(candidates, resolution: choice.resolution, fps: choice.fps),
                            microphones: microphones.count > 1 ? microphones : [],
                            used: used,
                            megabytesPerMinute: VideoFormatRules.megabytesPerMinute(videoBitrate: rate, sound: settings.sound),
                            minutesFit: freeBytes.map { VideoFormatRules.minutesThatFit(freeBytes: $0, videoBitrate: rate, sound: settings.sound) })
    }
}

/// The sound level bar: dBFS to a 0...1 fill and a colour band (green, amber above −12, red above −3).
enum AudioLevelRule {
    static let floor = -50.0
    static func fill(dBFS: Double) -> Double { max(0, min(1, (dBFS - floor) / -floor)) }
    enum Band: String { case normal, loud, clipping }
    static func band(dBFS: Double) -> Band { dBFS > -3 ? .clipping : dBFS > -12 ? .loud : .normal }
    /// Sent to the remote in 2 dB steps, so the state changes only when the bar visibly moves.
    static func quantised(_ dBFS: Double) -> Double { (max(floor, min(0, dBFS)) / 2).rounded() * 2 }
}

// MARK: - Review: frame by frame

enum VideoFrameStep {
    /// The frame shown at `seconds` (0-based), for a video of `fps`.
    static func frame(at seconds: Double, fps: Double) -> Int {
        guard fps > 0, seconds > 0 else { return 0 }
        return Int((seconds * fps + 1e-6).rounded(.down))
    }

    /// The start of frame `index`, plus half a frame so a seek lands inside it whatever the rounding.
    static func time(ofFrame index: Int, fps: Double) -> Double {
        guard fps > 0 else { return 0 }
        return (Double(max(0, index)) + 0.5) / fps
    }

    /// Frames in a video of `duration` seconds.
    static func frameCount(duration: Double, fps: Double) -> Int {
        max(1, Int((duration * fps).rounded()))
    }

    /// One step from `current` by `delta` frames, kept inside the video.
    static func step(_ current: Int, by delta: Int, frameCount: Int) -> Int {
        max(0, min(max(0, frameCount - 1), current + delta))
    }

    /// "Frame 12 of 150 · 0:00.40" (English, for the log; the screen has its own translated text).
    static func logText(frame: Int, of count: Int, fps: Double) -> String {
        let t = Double(frame) / max(fps, 1)
        return String(format: "frame %d of %d · %d:%05.2f", frame + 1, count, Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
    }
}

// MARK: - Where the Photo / Video switch sits (build 13 regression fix, Design/Video-Settings.md)

/// Where the "Photo | Video" switch goes on a screen. Build 13 device regression (iPhone 12 at 320 x 693 pt, 2026-12-31):
/// the switch (128 x 36 pt, inside the photo's bottom left) lay under the drift arrow and covered 10 % of the 187 x 249 pt
/// photo, twice the overlay budget (OverlayLog.errorShare 5 %). Now, in order of preference:
///   1. beside the photo, in the margin on its left, two icon buttons stacked (48 x 92 pt): covers nothing;
///   2. inside the photo's bottom left, two icon buttons side by side (92 x 48 pt), only while that covers less than
///      `maxShareInside` of the photo; the drift arrow is then lifted above it (`driftLift`);
///   3. not shown (Shoot → Mode still has Video).
/// Pure geometry, so VideoSettingsCheck tests it on the Mac.
enum PhotoVideoSwitchLayout {
    enum Placement: String { case margin, inside }

    /// One button: at least 44 x 44 pt (Apple's smallest comfortable tap), plus the capsule's 2 pt edge.
    static let button: Double = 44
    static let edge: Double = 2
    static var marginSize: CGSize { CGSize(width: button + 2 * edge, height: 2 * button + 2 * edge) }
    static var insideSize: CGSize { CGSize(width: 2 * button + 2 * edge, height: button + 2 * edge) }
    /// Gap between the switch and the photo (margin) or the photo's edge (inside).
    static let gap: Double = 6
    /// Inside the photo it may cover at most this share (below the 5 % budget, so rounding never makes it 5 %).
    static let maxShareInside = 0.04

    struct Result: Equatable {
        let placement: Placement
        let centre: CGPoint
        let size: CGSize
        /// The share of the photo it covers (0 in the margin).
        let share: Double
    }

    /// `picture`: the photo's rectangle in the space the switch is placed in (its origin the container's top left).
    static func place(picture r: CGRect) -> Result? {
        guard r.width > 0, r.height > 0 else { return nil }
        let m = marginSize
        if r.minX >= m.width + 2 * gap, r.height >= m.height + gap {
            return Result(placement: .margin, centre: CGPoint(x: r.minX - gap - m.width / 2, y: r.maxY - m.height / 2),
                          size: m, share: 0)
        }
        let s = insideSize
        let share = Double(s.width * s.height) / Double(r.width * r.height)
        guard share < maxShareInside, r.width >= s.width + 2 * gap, r.height >= s.height * 4 else { return nil }
        return Result(placement: .inside, centre: CGPoint(x: r.minX + gap + s.width / 2, y: r.maxY - gap - s.height / 2),
                      size: s, share: share)
    }

    /// How far the drift arrow (bottom middle of the photo) must rise to clear the switch: 0 unless it is inside the photo.
    static func driftLift(_ result: Result?) -> Double {
        guard let result, result.placement == .inside else { return 0 }
        return Double(result.size.height) + gap
    }

    /// How far above the photo's bottom inset a bottom-centre chip (E29 smart suggestion) must sit to clear what is
    /// already there: the drift arrow (24 pt badge raised by `driftLift`) when it shows, else the switch when it is inside
    /// the photo. Build 13 merge: the chip and the drift arrow were both drawn at the bottom middle, on top of each other.
    static func chipLift(driftShown: Bool, driftLift: Double, switchResult: Result?) -> Double {
        // The badge's bottom is 8 pt above the space it is given (DriftArrowOverlay), which itself ends 8 pt above the
        // photo's bottom where the photo reaches the preview's bottom: measured on the iPhone 12, badge 342-366 pt for a
        // photo ending at 383 pt (the first lift, 30 pt, left the chip 2 pt over it).
        if driftShown { return driftLift + driftOwnInset + driftBadgeHeight + gap }
        return self.driftLift(switchResult)
    }

    /// The drift arrow badge's height (caption, 5 pt padding top and bottom; measured 24 pt on the iPhone 12).
    static let driftBadgeHeight: Double = 24
    /// The badge's own inset above the bottom it is given (DriftArrowOverlay: the frame ends 8 pt above it).
    static let driftOwnInset: Double = 8

    /// The always-on log line (one per change of place).
    static func logText(_ result: Result?, picture r: CGRect, phone: String) -> String {
        let photo = "photo \(Int(r.width.rounded()))x\(Int(r.height.rounded())) pt"
        guard let result else {
            return "photo/video switch [PHOTO_VIDEO_PLACE] (\(phone)): not shown, no margin beside the \(photo) and inside it would cover "
                + String(format: "%.1f %%", Double(insideSize.width * insideSize.height) / max(1, Double(r.width * r.height)) * 100)
                + " (limit \(Int(maxShareInside * 100)) %)"
        }
        switch result.placement {
        case .margin:
            return "photo/video switch [PHOTO_VIDEO_PLACE] (\(phone)): in the margin left of the \(photo), "
                + "\(Int(result.size.width))x\(Int(result.size.height)) pt, covers 0 % of it"
        case .inside:
            return "photo/video switch [PHOTO_VIDEO_PLACE] (\(phone)): inside the \(photo) bottom left, "
                + "\(Int(result.size.width))x\(Int(result.size.height)) pt, covers " + String(format: "%.1f %%", result.share * 100)
                + ", drift arrow lifted \(Int(driftLift(result))) pt"
        }
    }
}
