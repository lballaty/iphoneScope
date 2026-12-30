//
// File: DigiScope/Review/ReviewVideoView.swift
// Description: A video in Review (release plan E11, Design/Video-Settings.md "Review", Design/Review-And-Editing.md
//              "Videos in Review"): shown where a photo would be (ReviewPhotoView), paused on its first frame, with
//              play/pause, one frame back and forward, a scrubber that lands on exact frames, "Frame 12 of 150 ·
//              0:00.40", and "Save this frame as a photo": the frame read from the file with zero tolerance at full
//              resolution, upright, saved as a new HEIC photo (JPEG when HEIC can't be written) with the video's setup
//              record plus "Frame n of N at t from <video>", the video's location, in justScope's album
//              (VideoFrameRecord.swift does the work without the screen). Keys: Space play/pause, comma/period one
//              frame. One surface, no inner scrolling; fits 320 x 693 pt in English and Czech. Always-on log lines:
//              "review: video open …", "review: video frame … (step ±1 | scrubber | paused)", "review: frame saved …",
//              and every failure with its error and a short ref shown on screen.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 Review video frames)
// Created: 2026-12-30
//

import AVFoundation
import Photos
import SwiftUI

struct ReviewVideoView: View {
    @ObservedObject var library: ReviewPhotoLibrary
    let asset: PHAsset
    @StateObject private var model: ReviewVideoModel

    init(library: ReviewPhotoLibrary, asset: PHAsset) {
        self.library = library
        self.asset = asset
        _model = StateObject(wrappedValue: ReviewVideoModel(asset: asset))
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                // Around the picture: the theme's Background (the video itself is never tinted).
                Rectangle().fill(.themeBackground)
                ReviewPlayerLayer(player: model.player)
                    .accessibilityIdentifier("review.video.picture")
                if model.failed {
                    Label("The video couldn't be opened.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.themeText)
                        .padding()
                } else if model.facts == nil {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            controls
        }
        .overlay(alignment: .top) {
            if let message = model.message { ReviewMessageLine(text: message).padding(.top, 8) }
        }
        .task { await model.load() }
        .onDisappear { model.stop() }
    }

    private var count: Int { model.facts?.frameCount ?? 1 }

    /// "Frame 12 of 150 · 0:00.40" in the phone's language (the numbers as numbers, nothing agrees with a count).
    private var shownFrameText: String {
        let time = VideoFrameRecord.timeText(frame: model.frame, fps: model.facts?.fps ?? 30)
        return String(localized: "Frame \(model.frame + 1) of \(count) · \(time)",
                      comment: "Review video viewer: which frame is shown, of how many, and its time (minutes:seconds.hundredths)")
    }

    private var controls: some View {
        VStack(spacing: 4) {
            Slider(value: Binding(get: { Double(model.frame) }, set: { model.scrub(to: Int($0.rounded())) }),
                   in: 0...Double(max(1, count - 1)),
                   onEditingChanged: { model.scrubbing($0) })
                .disabled(model.facts == nil || count < 2)
                .accessibilityLabel(Text("Frame", comment: "Review video viewer: the scrubber's VoiceOver name"))
                .accessibilityValue(Text(verbatim: shownFrameText))
                .accessibilityIdentifier("review.video.scrubber")
            Text(verbatim: shownFrameText)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.themeText)
                .lineLimit(1).minimumScaleFactor(0.75)
                .accessibilityIdentifier("review.video.frame")
            HStack(spacing: 0) {
                control(Text("Previous frame", comment: "Review video viewer: one frame back"), "backward.frame.fill",
                        id: "review.video.back", key: ",") { model.step(-1) }
                    .disabled(model.facts == nil || model.frame == 0)
                control(model.playing ? Text("Pause", comment: "Review video viewer: pause playback")
                                      : Text("Play", comment: "Review video viewer: start playback"),
                        model.playing ? "pause.fill" : "play.fill", id: "review.video.play", key: .space) { model.togglePlay() }
                    .disabled(model.facts == nil)
                control(Text("Next frame", comment: "Review video viewer: one frame forward"), "forward.frame.fill",
                        id: "review.video.forward", key: ".") { model.step(+1) }
                    .disabled(model.facts == nil || model.frame >= count - 1)
            }
            Button {
                Task { await model.saveFrame(library: library) }
            } label: {
                HStack(spacing: 6) {
                    if model.saving { ProgressView() } else { Image(systemName: "square.and.arrow.down") }
                    Text("Save this frame as a photo", comment: "Review video viewer: saves the frame shown as a new photo")
                        .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.bordered)
            .disabled(model.facts == nil || model.saving)
            .accessibilityIdentifier("review.video.saveFrame")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.themePanel)
    }

    private func control(_ label: Text, _ symbol: String, id: String, key: KeyEquivalent,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title2)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
        .keyboardShortcut(key, modifiers: [])
    }
}

/// The player's picture (AVPlayerLayer, aspect fit): no system controls over it, so the app's own controls are the
/// only ones (iPhone, iPad and Mac alike).
struct ReviewPlayerLayer: UIViewRepresentable {
    let player: AVPlayer

    final class LayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> LayerView {
        let v = LayerView()
        v.playerLayer.videoGravity = .resizeAspect
        v.playerLayer.player = player
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ uiView: LayerView, context: Context) {
        if uiView.playerLayer.player !== player { uiView.playerLayer.player = player }
    }
}

/// The video's player, the frame shown and the frame save.
@MainActor
final class ReviewVideoModel: ObservableObject {
    let asset: PHAsset
    let player = AVPlayer()
    @Published private(set) var facts: VideoFacts?
    /// The frame shown (0-based).
    @Published private(set) var frame = 0
    @Published private(set) var playing = false
    @Published private(set) var failed = false
    @Published private(set) var saving = false
    @Published private(set) var message: String?

    private var file: AVAsset?
    private var record = VideoSetupRecord()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var isScrubbing = false
    private var seeking = false
    private var seekTarget: Int?
    private var messageTask: Task<Void, Never>?
    private var loaded = false

    init(asset: PHAsset) {
        self.asset = asset
        player.actionAtItemEnd = .pause
    }

    private var ref: String { ReviewLog.ref(asset) }

    func load() async {
        guard !loaded else { return }
        loaded = true
        let start = Date()
        guard let file = await ReviewPhotoLibrary.avAsset(for: asset, purpose: "the viewer") else {
            failed = true
            return
        }
        do {
            let facts = try await VideoFacts.read(file)
            self.file = file
            record = await VideoSetupRecord.read(file)
            let item = AVPlayerItem(asset: file)
            player.replaceCurrentItem(with: item)
            player.pause()
            self.facts = facts
            observe(item, fps: facts.fps)
            seekExact(0)
            ReviewLog.mark("video open \(ref): \(facts.logText), setup record \(record.fields.isEmpty ? "none" : "\(record.fields.count) field(s)"), location \(asset.location == nil ? "none" : "present"), \(ReviewLog.ms(since: start)) ms")
        } catch {
            failed = true
            ReviewLog.mark("video open \(ref) FAILED: \(ReviewLog.describe(error)), \(ReviewLog.ms(since: start)) ms", level: .error)
        }
    }

    func stop() {
        player.pause()
        playing = false
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        messageTask?.cancel()
    }

    /// While playing, the frame number follows the picture (at most 30 updates a second: the text and the scrubber).
    private func observe(_ item: AVPlayerItem, fps: Double) {
        let interval = CMTime(seconds: 1 / min(max(fps, 1), 30), preferredTimescale: 600_000)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, self.playing, !self.isScrubbing, let facts = self.facts else { return }
                self.frame = VideoFrameStep.step(VideoFrameStep.frame(at: time.seconds, fps: facts.fps), by: 0, frameCount: facts.frameCount)
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let facts = self.facts else { return }
                self.playing = false
                self.frame = facts.frameCount - 1
                ReviewLog.mark("video \(self.ref) played to the end: \(VideoFrameStep.logText(frame: self.frame, of: facts.frameCount, fps: facts.fps))")
            }
        }
    }

    func togglePlay() {
        guard let facts else { return }
        if playing {
            pause(why: "paused")
        } else {
            // At the last frame, Play starts again from the first.
            if frame >= facts.frameCount - 1 { seekExact(0) }
            player.play()
            playing = true
            ReviewLog.mark("video \(ref) play from \(VideoFrameStep.logText(frame: frame, of: facts.frameCount, fps: facts.fps))")
        }
    }

    /// Pauses and settles on the exact frame under the picture, so the frame shown, the text and a save agree.
    private func pause(why: String) {
        guard let facts else { return }
        player.pause()
        playing = false
        let f = VideoFrameStep.step(VideoFrameStep.frame(at: player.currentTime().seconds, fps: facts.fps), by: 0, frameCount: facts.frameCount)
        seekExact(f)
        ReviewLog.mark("video \(VideoFrameStep.logText(frame: f, of: facts.frameCount, fps: facts.fps)) (\(why))")
    }

    /// One frame back (−1) or forward (+1), kept inside the video.
    func step(_ delta: Int) {
        guard let facts else { return }
        if playing { player.pause(); playing = false }
        let target = VideoFrameStep.step(frame, by: delta, frameCount: facts.frameCount)
        seekExact(target)
        ReviewLog.mark("video \(VideoFrameStep.logText(frame: target, of: facts.frameCount, fps: facts.fps)) (step \(delta > 0 ? "+" : "")\(delta))")
    }

    func scrubbing(_ active: Bool) {
        guard let facts else { return }
        if active {
            if playing { player.pause(); playing = false }
            isScrubbing = true
        } else {
            isScrubbing = false
            ReviewLog.mark("video \(VideoFrameStep.logText(frame: frame, of: facts.frameCount, fps: facts.fps)) (scrubber)")
        }
    }

    func scrub(to target: Int) {
        guard let facts else { return }
        let f = VideoFrameStep.step(target, by: 0, frameCount: facts.frameCount)
        guard f != frame else { return }
        seekExact(f)
    }

    /// Seeks to the middle of a frame with zero tolerance (the exact frame, not the nearest keyframe). While a seek is
    /// running, only the latest target is kept and sought next, so a fast scrub never queues up seeks.
    private func seekExact(_ target: Int) {
        frame = target
        seekTarget = target
        if !seeking { runSeek() }
    }

    private func runSeek() {
        guard let target = seekTarget, let facts else { return }
        seekTarget = nil
        seeking = true
        let t = CMTime(seconds: VideoFrameStep.time(ofFrame: target, fps: facts.fps), preferredTimescale: 600_000)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.seeking = false
                if self.seekTarget != nil { self.runSeek() }
            }
        }
    }

    // MARK: Save this frame as a photo

    func saveFrame(library: ReviewPhotoLibrary) async {
        guard let file, let facts, !saving else { return }
        if playing { pause(why: "paused to save the frame") }
        let index = frame
        saving = true
        defer { saving = false }
        let start = Date()
        do {
            let (image, actual) = try await VideoFrameRecord.image(file, frame: index, fps: facts.fps)
            let resources = PHAssetResource.assetResources(for: asset)
            let fileName = (resources.first { $0.type == .video } ?? resources.first)?.originalFilename
            let videoName = record.fields["photoName"].flatMap { $0.isEmpty ? nil : $0 }
                ?? fileName.map { ($0 as NSString).deletingPathExtension } ?? "video"
            let name = PhotoNaming.next(mode: VideoFrameRecord.mode)
            // "Record setup in photos" (on unless turned off): off copies only where the frame came from.
            let keepSetup = UserDefaults.standard.object(forKey: SetupRecord.settingKey) as? Bool != false
            let photo = VideoFrameRecord.photo(from: record,
                                               frame: .init(index: index, count: facts.frameCount, fps: facts.fps, videoName: videoName),
                                               photoName: name, keepSetup: keepSetup)
            let place = asset.location.map {
                VideoFrameRecord.Place(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude,
                                       altitude: $0.verticalAccuracy >= 0 ? $0.altitude : nil)
            }
            // The photo's date: the moment the frame shows (the video's start plus the frame's time), so it sorts
            // beside its video.
            let date = asset.creationDate.map { $0.addingTimeInterval(Double(index) / facts.fps) }
            var heic = true
            let data: Data
            do {
                data = try VideoFrameRecord.encode(image, caption: photo.caption, fields: photo.fields,
                                                   framingFields: photo.framingFields, place: place, date: date, heic: true)
            } catch {
                ReviewLog.mark("frame save \(ref): HEIC not written (\(ReviewLog.describe(error))); JPEG instead", level: .warning)
                heic = false
                data = try VideoFrameRecord.encode(image, caption: photo.caption, fields: photo.fields,
                                                   framingFields: photo.framingFields, place: place, date: date, heic: false)
            }
            let id = try await library.saveFramePhoto(data, heic: heic, name: name, location: asset.location, date: date)
            ReviewLog.mark(String(format: "frame saved %@: %dx%d from video %@ (%@, asked %.4f s, read %.4f s), %@ %d bytes, setup record %d fields%@, location %@, %d ms",
                                  String(id.prefix(8)), image.width, image.height, ref,
                                  VideoFrameStep.logText(frame: index, of: facts.frameCount, fps: facts.fps),
                                  VideoFrameStep.time(ofFrame: index, fps: facts.fps), actual, heic ? "heic" : "jpeg", data.count,
                                  photo.fields.count, keepSetup ? "" : " (Record setup in photos off)",
                                  place == nil ? "none" : "present", ReviewLog.ms(since: start)))
            if image.width != facts.width || image.height != facts.height {
                // The frame should be the video's full upright size; a difference is a defect worth seeing.
                ReviewLog.mark("log self-check: frame saved \(String(id.prefix(8))) is \(image.width)x\(image.height), the video is \(facts.width)x\(facts.height)", level: .error)
            }
            show(String(localized: "Saved as a photo", comment: "Review video viewer: the frame was saved as a new photo"))
        } catch {
            let logRef = String(UUID().uuidString.prefix(6))
            ReviewLog.mark("frame save \(ref) FAILED, ref \(logRef): \(ReviewLog.describe(error)); \(VideoFrameStep.logText(frame: index, of: facts.frameCount, fps: facts.fps)), \(ReviewLog.ms(since: start)) ms",
                           level: .error)
            show(String(localized: "The frame couldn't be saved (log ref \(logRef)).",
                        comment: "Review video viewer: saving the frame failed; the ref matches the log line"))
        }
    }

    private func show(_ text: String) {
        message = text
        messageTask?.cancel()
        messageTask = Task {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { message = nil }
        }
    }
}
