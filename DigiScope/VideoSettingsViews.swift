//
// File: DigiScope/VideoSettingsViews.swift
// Description: The video settings on screen (Design/Video-Settings.md), the same on the camera phone and every remote
//              (iPhone, iPad, Mac), all driven by RemoteState and RemoteCommand:
//                - PhotoVideoSwitch: "Photo | Video" beside the live picture (left margin) or at its bottom left; Video picks Video mode, Photo the
//                  photo mode used last; disabled while recording or during Repeat;
//                - VideoSettingsRow: Shoot → More… in Video mode, "Video settings  1080p · 30 fps · sound off  ›";
//                - VideoSettingsPanel: the sheet (resolution, frame rate, sound, microphone when one is attached,
//                  stabilisation, MB a minute and the time that fits, what a fallback uses), only the choices the camera
//                  phone offers;
//                - AudioLevelBar: the sound level beside REC while recording with sound.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): the switch is two 44 pt icon buttons placed by PhotoVideoSwitchLayout (left margin,
//               stacked; else inside under 4 % of the photo), not 128 x 36 pt over the drift arrow; its place is logged
//

import SwiftUI

extension VideoStabilization {
    var shownName: LocalizedStringResource {
        switch self {
        case .off: LocalizedStringResource("Off", comment: "Video stabilisation: off")
        case .standard: LocalizedStringResource("Standard", comment: "Video stabilisation: standard")
        case .cinematic: LocalizedStringResource("Cinematic", comment: "Video stabilisation: strongest (iOS Cinematic)")
        }
    }
}

extension VideoSettings {
    /// "1080p · 30 fps · sound off" (shown on the Video settings row).
    var shownSummary: String {
        let sound = self.sound ? String(localized: "sound on", comment: "Video settings summary: with sound")
                               : String(localized: "sound off", comment: "Video settings summary: no sound")
        return "\(resolution.shownName) · \(String(localized: "\(fps) fps", comment: "Frames per second")) · \(sound)"
    }
}

/// "Photo | Video" beside or on the live picture (PhotoVideoSwitchLayout: the margin left of the photo, stacked; else the
/// photo's bottom left, side by side). Icons only, each button 44 pt; VoiceOver reads Photo and Video. Shown only by a
/// camera phone that has video settings.
struct PhotoVideoSwitch: View {
    let state: RemoteState
    /// "camera phone" or "remote", for the log.
    let phone: String
    /// Where it was placed (stacked in the margin, side by side inside the photo).
    var placement: PhotoVideoSwitchLayout.Placement = .inside
    let send: (RemoteCommand) -> Void

    private var isVideo: Bool { state.captureMode == .video }
    private var locked: Bool { state.isRecording || state.isRepeating || state.mounting == true }
    private var size: CGSize { placement == .margin ? PhotoVideoSwitchLayout.marginSize : PhotoVideoSwitchLayout.insideSize }

    var body: some View {
        let layout = placement == .margin ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            segment(video: false, label: "Photo", symbol: "camera.fill")
            segment(video: true, label: "Video", symbol: "video.fill")
        }
        .padding(PhotoVideoSwitchLayout.edge)
        .frame(width: size.width, height: size.height)
        .background(.themeChip, in: Capsule())
        .disabled(locked)
        .opacity(locked ? 0.6 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Photo or video")
        .accessibilityIdentifier("photoVideoSwitch")
        .photoOverlay("Photo/Video switch")
    }

    private func segment(video: Bool, label: LocalizedStringResource, symbol: String) -> some View {
        let on = isVideo == video
        return Button(action: ControlProbe.action(video ? "Video switch" : "Photo switch", enabled: !locked) {
            guard !on else { return }
            CaptureDiagnostics.mark("photo/video switch [PHOTO_VIDEO]: \(video ? "Video" : "Photo") tapped (\(phone))")
            send(.setPhotoVideo(video))
        }) {
            Image(systemName: symbol)
                .font(.body.weight(on ? .bold : .regular))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(on ? (video ? ThemeStyle.themeInk(on: .error) : ThemeStyle.themeInk(on: .text)) : ThemeStyle.themeText)
                .background(Circle().fill(video ? ThemeStyle.themeError : ThemeStyle.themeText).opacity(on ? 1 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(video ? "photoVideoSwitch.video" : "photoVideoSwitch.photo")
    }

    /// Where it goes on this screen now, or nil: not a camera phone with video settings, hidden, or no room
    /// (PhotoVideoSwitchLayout). Logs each change of place once per phone (always-on).
    @MainActor static func place(_ state: RemoteState?, pictureRect: CGRect, hidden: Bool, phone: String) -> PhotoVideoSwitchLayout.Result? {
        guard let state, state.videoSettings != nil, !hidden else { return nil }
        let result = PhotoVideoSwitchLayout.place(picture: pictureRect)
        let line = PhotoVideoSwitchLayout.logText(result, picture: pictureRect, phone: phone)
        if lastPlaceLine[phone] != line {
            lastPlaceLine[phone] = line
            // Not during the view update that asked (a log write is a side effect).
            DispatchQueue.main.async { CaptureDiagnostics.mark(line) }
        }
        return result
    }

    @MainActor private static var lastPlaceLine: [String: String] = [:]
}

/// "Video settings  1080p · 30 fps · sound off  ›" in Shoot → More… (Video mode).
struct VideoSettingsRow: View {
    let settings: VideoSettings
    let locked: Bool
    let open: () -> Void

    var body: some View {
        Button(action: ControlProbe.action("Video settings", enabled: !locked, open)) {
            HStack(spacing: 6) {
                Text("Video settings").lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(verbatim: settings.shownSummary)
                    .font(.caption)
                    .foregroundStyle(.themeDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.themeDim).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityIdentifier("videoSettingsRow")
    }
}

/// The settings sheet. Equatable, so the remote's per-picture redraws do not redraw it (RepeatPanel's reason).
struct VideoSettingsPanel: View, Equatable {
    static func == (a: Self, b: Self) -> Bool {
        !StableMenu<EmptyView>.unstable && a.settings == b.settings && a.offered == b.offered && a.locked == b.locked
            && a.scopeMode == b.scopeMode
    }

    let settings: VideoSettings
    let offered: VideoOffered?
    let locked: Bool
    let scopeMode: String?
    let send: (RemoteCommand) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var redraws = SheetRedrawMeter(name: "Video settings sheet", code: "VIDEO_SETTINGS_SHEET_REDRAWS")

    private func update(_ change: (inout VideoSettings) -> Void) {
        var next = settings
        change(&next)
        if next != settings { send(.setVideoSettings(next)) }
    }

    private var resolutions: [VideoResolution] { offered?.resolutions.nilIfEmpty ?? VideoResolution.allCases }
    private var frameRates: [Int] {
        var rates = offered?.frameRates.nilIfEmpty ?? VideoFormatRules.frameRateChoices
        if !rates.contains(settings.fps) { rates.append(settings.fps); rates.sort() }
        return rates
    }
    private var stabilizations: [VideoStabilization] { offered?.stabilization.nilIfEmpty ?? [.off, .standard] }
    private var stabilization: VideoStabilization { settings.effectiveStabilization(scopeMode: scopeMode) }

    var body: some View {
        let _ = redraws.note("\(settings)|\(String(describing: offered))|\(locked)")
        NavigationStack {
            ThemedForm {
                Section {
                    Picker("Resolution", selection: binding("Video resolution", get: { settings.resolution }) { r in update { $0.resolution = r } }) {
                        ForEach(resolutions, id: \.self) { Text(verbatim: $0.shownName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("videoResolutionPicker")
                    Picker("Frame rate", selection: binding("Video frame rate", get: { settings.fps }) { f in update { $0.fps = f } }) {
                        ForEach(frameRates, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("videoFrameRatePicker")
                } header: {
                    Text("Resolution and frame rate (fps)")
                } footer: {
                    Text("The video is the middle 16:9 part of the picture; the rest is shaded while you film.")
                }
                Section {
                    Toggle("Sound", isOn: binding("Video sound", get: { settings.sound }) { on in update { $0.sound = on } })
                        .accessibilityIdentifier("videoSoundToggle")
                    if settings.sound, let mics = offered?.microphones, mics.count > 1 {
                        Picker("Microphone", selection: binding("Video microphone", get: { settings.microphone ?? mics[0].id }) { id in
                            update { $0.microphone = id == mics[0].id ? nil : id }
                        }) {
                            ForEach(mics, id: \.id) { Text(verbatim: $0.name).tag($0.id) }
                        }
                        .accessibilityIdentifier("videoMicrophonePicker")
                    }
                } footer: {
                    Text("A scope on a tripod mostly hears wind and handling. Sound asks for the microphone the first time.")
                }
                Section {
                    Picker("Stabilisation", selection: binding("Video stabilisation", get: { stabilization }) { s in update { $0.stabilization = s } }) {
                        ForEach(stabilizations, id: \.self) { Text($0.shownName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("videoStabilisationPicker")
                } header: {
                    Text("Stabilisation")
                } footer: {
                    Text("Off suits a scope on a tripod. Standard and Cinematic smooth a hand-held phone; they crop a little and add delay.")
                }
                if let offered {
                    Section {
                        Text("About \(Int(offered.megabytesPerMinute.rounded())) MB a minute")
                            .accessibilityIdentifier("videoSizeLine")
                        if let minutes = offered.minutesFit {
                            Text("Room for about \(VideoSettingsPanel.shownMinutes(minutes))")
                        }
                        if let used = offered.used, used.resolution != settings.resolution || used.fps != settings.fps
                            || used.effectiveStabilization(scopeMode: scopeMode) != stabilization {
                            Text("This camera records \(used.resolution.shownName) at \(used.fps) fps, stabilisation \(String(localized: used.effectiveStabilization(scopeMode: scopeMode).shownName))")
                                .foregroundStyle(.themeWarning)
                                .accessibilityIdentifier("videoFallbackLine")
                        }
                    }
                }
                if locked {
                    Text("Video settings can't change while recording").foregroundStyle(.themeDim)
                }
            }
            .disabled(locked)
            .navigationTitle("Video settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear { CaptureDiagnostics.mark("video settings sheet open: \(settings.logText(scopeMode: scopeMode)), offered \(offered.map { "\($0.resolutions.map(\.rawValue)) at \($0.frameRates) fps, stabilisation \($0.stabilization.map(\.rawValue)), \($0.microphones.count) microphones" } ?? "unknown")") }
    }

    private func binding<T>(_ name: String, get: @escaping () -> T, set: @escaping (T) -> Void) -> Binding<T> {
        ControlProbe.binding(name, enabled: !locked, Binding(get: get, set: set))
    }

    /// "1 h 40 min" or "25 min".
    static func shownMinutes(_ minutes: Int) -> String {
        minutes >= 60 ? String(localized: "\(minutes / 60) h \(minutes % 60) min", comment: "Hours and minutes of video that fit")
                      : String(localized: "\(minutes) min", comment: "Minutes of video that fit")
    }
}

/// The sound level beside REC: a short bar, green, amber above −12 dBFS, red above −3 dBFS (AudioLevelRule).
struct AudioLevelBar: View {
    let dBFS: Double

    var body: some View {
        let band = AudioLevelRule.band(dBFS: dBFS)
        ZStack(alignment: .leading) {
            Capsule().fill(.themeText.opacity(0.2))
            Capsule().fill(band == .clipping ? ThemeStyle.themeError : band == .loud ? ThemeStyle.themeWarning : ThemeStyle.themeOn)
                .frame(width: 44 * AudioLevelRule.fill(dBFS: dBFS))
        }
        .frame(width: 44, height: 8)
        .accessibilityElement()
        .accessibilityLabel("Sound level")
        .accessibilityValue("\(Int(dBFS)) dB")
        .accessibilityIdentifier("audioLevelBar")
    }
}

private extension Array {
    var nilIfEmpty: [Element]? { isEmpty ? nil : self }
}
