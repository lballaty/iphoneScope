//
// File: DigiScope/SetupRecord.swift
// Description: The setup recorded in every photo and video (Design/Setup-Metadata-In-Photos.md): framing,
//              configuration, mode, trigger, camera, picture adjustments, steadiness, phone state, app version.
//              Written as a one-line caption (XMP dc:description + IPTC Caption-Abstract + EXIF ImageDescription,
//              which Apple Photos shows as the Caption) and the full record in the declared DigiScope XMP
//              namespace; for videos as QuickTime mdta keys. ImageIO + AVFoundation only (no GPL code), so it
//              can be tested on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): stamping shared with the location detail (CaptureStamp)
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): Build 5 modes Lucky,
//               LongStack and StarTrails, and the Lucky target (fields added only; schema 1 unchanged)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               Lucky caption "Lucky best N of M" (no target); target field "Whole picture" / "Small bright object"
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): scopeMode and lens fields; "No scope" in the caption (E23; fields added only, schema 1)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): aspectRatio, cropRect and cropSource fields (added only, schema 1)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): mode Bracket ("Bracket 2 of 3, -1 EV"), bracketId/Index/Count/EV, metering and
//               meteringCorrectionEV (added only, schema 1)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14): modes MergedBracket ("Merged bracket of 3 (B…)") and
//               FocusBracket ("Focus bracket 2 of 5, lens 0.612"), focusBracketLens and focusBracketStep (added only,
//               schema 1); the merge fields are written by ExposureMerge.encode
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and sharpest from before the press (J11, PreRoll.swift)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): focusCheck ("Out of focus") and focusEdgeWidthPx (added only, schema 1)
//

import AVFoundation
import Foundation
import ImageIO

/// What fired a capture (CameraModel.pendingTrigger), copied into the SetupRecord.
struct SetupTrigger: Equatable {
    var kind = SetupRecord.Trigger.shutter
    var timerSeconds: Double?
    var steadyWaitSeconds: Double?
    var motionSensitivity: String?
    var repeatShot: Int?
    var repeatTotal: Int?
    var repeatIntervalSeconds: Double?
}

struct SetupRecord: Equatable {
    /// UserDefaults key of "Record setup in photos" (on unless set to false).
    static let settingKey = "recordSetupInPhotos"
    /// Namespace declared in Design/Setup-Metadata-In-Photos.md §2a. A URI only; nothing is fetched.
    static let namespace = "https://github.com/lballaty/iphoneScope/ns/setup/1.0/"
    static let prefix = "digiscope"
    static let schemaVersion = 1
    /// QuickTime key prefix for videos (AVFoundation cannot write XMP into a movie).
    static let quickTimeKeyPrefix = "com.liborballaty.digiscope."

    enum Mode: String {
        case single = "Single", burst = "Burst", stack = "Stack", video = "Video", timelapse = "Timelapse"
        /// Build 4: frames from the live picture: a high-speed burst, and the moments before a press.
        case highSpeedBurst = "HighSpeedBurst", preCapture = "PreCapture"
        /// Build 13 (J11): the sharpest live frame from just before the press, saved beside the press's own photo.
        case preCaptureSharpest = "PreCaptureSharpest"
        /// Build 5 Astro: Lucky (Moon/planet from the live stream), a long stack (more frames than Stack's 12,
        /// combined as they come), and star trails (a Repeat run's photos lightened into one).
        case lucky = "Lucky", longStack = "LongStack", starTrails = "StarTrails"
        /// Build 13: one photo of an exposure bracket (Design/Bracketing.md).
        case bracket = "Bracket"
        /// Build 13 E3: the one photo merged from an exposure bracket (Design/Merge-Exposures.md); E14: one photo of a
        /// focus bracket (Design/Focus-Bracketing.md).
        case mergedBracket = "MergedBracket", focusBracket = "FocusBracket"
        /// Photos ranked or numbered among several kept from one press.
        var numbersKept: Bool { self == .burst || self == .highSpeedBurst || self == .preCapture }
    }
    enum Trigger: String {
        case shutter = "Shutter", volumeButton = "VolumeButton", remote = "Remote", timer = "Timer"
        case steady = "Steady", motionTrigger = "MotionTrigger", repeatRun = "Repeat"
    }

    var appVersion = ""
    var appBuild = ""
    var framingName: String?
    /// "label: value" for each non-empty framing field, in order.
    var framingFields: [String] = []
    var configurationName: String?
    var configurationChanged = false
    var configurationChanges: [String] = []
    var mode = Mode.single
    /// Lucky mode's target as LuckyImaging.Target.recordName ("Whole picture", "Small bright object"; "Moon" and
    /// "Planet" before E30); nil in other modes.
    var target: String?
    var framesTaken: Int?
    var framesUsed: Int?
    var keptIndex: Int?
    var keptCount: Int?
    /// How long before the press the frame was taken (seconds): "from before the press" (PreCaptureSharpest).
    var secondsBeforePress: Double?
    var trigger = Trigger.shutter
    var timerSeconds: Double?
    var steadyWaitSeconds: Double?
    var motionSensitivity: String?
    var repeatShot: Int?
    var repeatTotal: Int?
    var repeatIntervalSeconds: Double?
    var focusMode = ""
    var lensPosition: Double?
    var exposureMode = ""
    var exposureSeconds: Double?
    var iso: Double?
    var exposureBiasEV: Double?
    var whiteBalanceMode = ""
    var temperatureK: Double?
    var tint: Double?
    /// User zoom: 1× is the main lens in both modes.
    var zoom: Double = 1
    /// Scope / No scope (E23, Design/Scope-Modes.md): "Scope" or "No scope" (ScopeMode.recordName), and the lens used
    /// ("ultra wide", "wide", "telephoto"); nil from code that does not set them.
    var scopeMode: String?
    var lens: String?
    var raw = false
    var videoStabilization: Bool?
    var pictureHaze = ""
    var pictureDetail: Double = 0
    var pictureContrast: Double = 0
    var pictureShadows: Double = 0
    var pictureHighlights: Double = 0
    var shakeLevel: ShakeLevel?
    var sensorPeakRadPerSec: Double?
    var pictureSpeedPhotoPxPerSec: Double?
    var shimmerPhotoPx: Double?
    var thermalState = ""
    var batteryPercent: Int?
    var charging: Bool?
    /// The session name the user typed (TransferSettings.sessionName), and this item's name (PhotoNamePattern),
    /// 2026-12-17: both in the caption, so Photos search finds them.
    var sessionName: String?
    var photoName: String?
    /// Photos' aspect ratio (Design/Aspect-Ratio.md), only when the photo was cropped: "3:2", "16:9", "1:1",
    /// "Eyepiece square"; the crop in the camera's whole upright picture ("x,y,w,h" pixels, so a RAW saved with it,
    /// which stays whole, can be cropped the same); and where an Eyepiece square came from ("ring", "centre"; "frame"
    /// for the centred ratios).
    var aspectRatio: String?
    var cropRect: String?
    var cropSource: String?
    /// Exposure bracketing (Design/Bracketing.md): the id shared by the photos of one bracket ("B" and 8 hex digits),
    /// this photo's place in the order taken (1-based), the bracket's size, and its offset from the metered exposure (EV).
    var bracketId: String?
    var bracketIndex: Int?
    var bracketCount: Int?
    var bracketEV: Double?
    /// Focus bracket (E14): the lens position asked for this photo (travel 0 nearest … 1 farthest) and the step
    /// between photos; `lensPosition` holds where the lens was when the photo was taken.
    var focusBracketLens: Double?
    var focusBracketStep: Double?
    /// Metering choice when the photo was taken ("Whole picture", "Centre-weighted", "Spot", "Protect highlights"), and
    /// the app's correction then (EV; Design/Metering.md).
    var metering: String?
    var meteringCorrectionEV: Double?
    /// The out-of-focus check (FocusWarning.swift, operator 2027-01-01), while the focus was fixed: "Out of focus" when
    /// the live picture was judged blurred at the save, and the edge width it measured (live-frame px; sharp ≈ 4–6).
    var focusCheck: String?
    var focusEdgeWidthPx: Double?
    /// focusCheck's value for a blurred photo (Review's badge and Info line look for it).
    static let outOfFocus = "Out of focus"

    // MARK: - Caption

    /// One line, most useful first (operator-confirmed example, 2026-12-11):
    /// `justScope · Stack 9 of 12 · Steady · Framing "Railing east" · Config "Daylight 1x" (changed) · 1/332 s ISO 32 · zoom 1.0×`
    /// Starts with the product name people see (justScope since 2026-12-11; code names stay DigiScope).
    var caption: String { caption(name: { $0 }) }

    /// The caption with each name the user typed (framing, configuration) passed through `name`. The log
    /// line uses CaptureDiagnostics.userText, so the always-on log shows "‹text N›" instead of the name
    /// (operator rule 2026-12-11: typed text never reaches the log; it does go into the user's own photo).
    func caption(name: (String) -> String) -> String {
        var parts = ["justScope"]
        switch mode {
        case .stack:
            parts.append(framesUsed.flatMap { u in framesTaken.map { "Stack \(u) of \($0)" } } ?? "Stack")
        case .burst:
            if let keptIndex, let keptCount, let framesTaken {
                parts.append("Burst \(keptIndex) of \(keptCount) kept from \(framesTaken)")
            } else {
                parts.append("Burst")
            }
        case .highSpeedBurst:
            if let keptIndex, let keptCount, let framesTaken {
                parts.append("High-speed burst \(keptIndex) of \(keptCount) kept from \(framesTaken)")
            } else {
                parts.append("High-speed burst")
            }
        case .preCapture:
            parts.append(keptIndex.flatMap { i in keptCount.map { "Before the press \(i) of \($0)" } } ?? "Before the press")
        case .preCaptureSharpest:
            parts.append(secondsBeforePress.map { "Sharpest from before the press (\(Self.number($0)) s before)" } ?? "Sharpest from before the press")
        case .timelapse:
            parts.append(framesUsed.map { "Timelapse of \($0)" } ?? "Timelapse")
        case .lucky:
            // "Lucky best 20 of 200": the target is in the `target` field, not the caption (E30: the caption said
            // "Lucky Moon" on photos of other subjects).
            parts.append(framesUsed.flatMap { u in framesTaken.map { "Lucky best \(u) of \($0)" } } ?? "Lucky")
        case .longStack:
            parts.append(framesUsed.flatMap { u in framesTaken.map { "Long stack \(u) of \($0)" } } ?? "Long stack")
        case .starTrails:
            parts.append(framesUsed.map { "Star trails of \($0)" } ?? "Star trails")
        case .bracket:
            // "Bracket 2 of 3, -1 EV". The EV text as Bracketing.evText (written here: this file builds on the Mac
            // checks without Bracketing.swift).
            var t = bracketIndex.flatMap { i in bracketCount.map { "Bracket \(i) of \($0)" } } ?? "Bracket"
            if let ev = bracketEV {
                let r = (ev * 10).rounded() / 10
                t += ", " + (r == 0 ? "0" : (r > 0 ? "+" : "-") + (r == r.rounded() ? "\(Int(abs(r)))" : String(format: "%.1f", abs(r)))) + " EV"
            }
            parts.append(t)
        case .mergedBracket:
            // "Merged bracket of 3 (B1A2B3C4D)": which bracket's photos it came from.
            var t = bracketCount.map { "Merged bracket of \($0)" } ?? "Merged bracket"
            if let bracketId { t += " (\(bracketId))" }
            parts.append(t)
        case .focusBracket:
            var t = bracketIndex.flatMap { i in bracketCount.map { "Focus bracket \(i) of \($0)" } } ?? "Focus bracket"
            if let lens = focusBracketLens { t += String(format: ", lens %.3f", lens) }
            parts.append(t)
        default:
            parts.append(mode.rawValue)
        }
        switch trigger {
        case .timer: parts.append(timerSeconds.map { "Timer \(Self.number($0)) s" } ?? "Timer")
        case .steady: parts.append("Steady")
        case .motionTrigger: parts.append("Motion trigger \(motionSensitivity ?? "")".trimmingCharacters(in: .whitespaces))
        case .repeatRun:
            if let repeatShot, let repeatTotal { parts.append("Repeat \(repeatShot) of \(repeatTotal)") } else { parts.append("Repeat") }
        case .remote: parts.append("Remote")
        case .shutter, .volumeButton: break
        }
        if let framingName, !framingName.isEmpty { parts.append("Framing \"\(name(framingName))\"") }
        if let configurationName, !configurationName.isEmpty {
            parts.append("Config \"\(name(configurationName))\"" + (configurationChanged ? " (changed)" : ""))
        }
        if let exposureSeconds, exposureSeconds > 0 {
            let shutter = exposureSeconds >= 1 ? "\(Self.number(exposureSeconds)) s" : "1/\(Int((1 / exposureSeconds).rounded())) s"
            parts.append(shutter + (iso.map { " ISO \(Int($0.rounded()))" } ?? ""))
        }
        // No scope says so, with a lens other than the main one (E23); Scope captions stay as before. Literal names
        // (ScopeMode.recordName, ScopeLens.Kind.recordName): this file builds on the Mac checks without ScopeMode.swift.
        if scopeMode == "No scope" {
            parts.append(lens.map { $0 == "wide" ? "No scope" : "No scope, \($0)" } ?? "No scope")
        }
        parts.append(String(format: "zoom %.1f×", zoom))
        if let sessionName, !sessionName.isEmpty { parts.append("Session \"\(name(sessionName))\"") }
        if let photoName, !photoName.isEmpty {
            // In the photo the whole name; in the log (`name` hides typed text) the session part as ‹session›.
            parts.append(sessionName.map { name($0) == $0 ? photoName : PhotoNamePattern.logText(photoName, session: $0) } ?? photoName)
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Fields (names as in the design note §2a)

    /// Every field that has a value, as (property name, text). Lists are joined with "; " for videos;
    /// framingFields is written as an ordered XMP list in photos.
    var fields: [(String, String)] {
        var f: [(String, String)] = [("schemaVersion", "\(Self.schemaVersion)"),
                                     ("appVersion", appVersion), ("appBuild", appBuild)]
        func add(_ name: String, _ value: String?) { if let value, !value.isEmpty { f.append((name, value)) } }
        func add(_ name: String, _ value: Double?) { if let value { f.append((name, Self.number(value))) } }
        func add(_ name: String, _ value: Int?) { if let value { f.append((name, "\(value)")) } }
        func add(_ name: String, _ value: Bool?) { if let value { f.append((name, value ? "True" : "False")) } }
        add("framingName", framingName)
        add("configurationName", configurationName)
        if configurationName != nil { add("configurationChanged", configurationChanged) }
        add("configurationChanges", configurationChanges.joined(separator: ", "))
        add("mode", mode.rawValue)
        add("target", target)
        add("framesTaken", framesTaken)
        add("framesUsed", framesUsed)
        add("keptIndex", keptIndex)
        add("keptCount", keptCount)
        add("secondsBeforePress", secondsBeforePress)
        add("trigger", trigger.rawValue)
        add("timerSeconds", timerSeconds)
        add("steadyWaitSeconds", steadyWaitSeconds)
        add("motionSensitivity", motionSensitivity)
        add("repeatShot", repeatShot)
        add("repeatTotal", repeatTotal)
        add("repeatIntervalSeconds", repeatIntervalSeconds)
        add("focusMode", focusMode)
        add("lensPosition", lensPosition)
        add("exposureMode", exposureMode)
        add("exposureSeconds", exposureSeconds)
        add("iso", iso)
        add("exposureBiasEV", exposureBiasEV)
        add("whiteBalanceMode", whiteBalanceMode)
        add("temperatureK", temperatureK)
        add("tint", tint)
        add("zoom", zoom)
        add("scopeMode", scopeMode)
        add("lens", lens)
        add("raw", raw)
        add("videoStabilization", videoStabilization)
        add("pictureHaze", pictureHaze)
        add("pictureDetail", pictureDetail)
        add("pictureContrast", pictureContrast)
        add("pictureShadows", pictureShadows)
        add("pictureHighlights", pictureHighlights)
        add("shakeLevel", shakeLevel?.rawValue)
        add("sensorPeakRadPerSec", sensorPeakRadPerSec)
        add("pictureSpeedPhotoPxPerSec", pictureSpeedPhotoPxPerSec)
        add("shimmerPhotoPx", shimmerPhotoPx)
        add("thermalState", thermalState)
        add("batteryPercent", batteryPercent)
        add("charging", charging)
        add("sessionName", sessionName)
        add("photoName", photoName)
        add("aspectRatio", aspectRatio)
        add("cropRect", cropRect)
        add("cropSource", cropSource)
        add("bracketId", bracketId)
        add("bracketIndex", bracketIndex)
        add("bracketCount", bracketCount)
        add("bracketEV", bracketEV)
        add("focusBracketLens", focusBracketLens)
        add("focusBracketStep", focusBracketStep)
        add("metering", metering)
        add("meteringCorrectionEV", meteringCorrectionEV)
        add("focusCheck", focusCheck)
        add("focusEdgeWidthPx", focusEdgeWidthPx)
        return f
    }

    /// Plain decimal with "." whatever the phone's region, at most 6 decimals, no trailing zeros.
    static func number(_ value: Double) -> String {
        var s = String(format: "%.6f", value)
        while s.contains("."), s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    // MARK: - Photos (ImageIO)

    /// XMP for a photo: caption as dc:description and the record in the DigiScope namespace.
    /// Nil if ImageIO refuses the namespace (logged by the caller).
    func xmp() -> CGMutableImageMetadata? {
        let metadata = CGImageMetadataCreateMutable()
        var error: Unmanaged<CFError>?
        // Unregistered custom namespaces are silently dropped by ImageIO.
        guard CGImageMetadataRegisterNamespaceForPrefix(metadata, Self.namespace as CFString, Self.prefix as CFString, &error)
        else { return nil }
        // The caption, set through the image properties it matches, so ImageIO writes each in its own
        // form: IPTC Caption-Abstract and TIFF ImageDescription (both XMP dc:description, x-default).
        // A hand-made dc:description tag was not read back (Mac check, 2026-12-11).
        CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyIPTCDictionary,
                                                     kCGImagePropertyIPTCCaptionAbstract, caption as CFString)
        CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyTIFFDictionary,
                                                     kCGImagePropertyTIFFImageDescription, caption as CFString)
        for (name, value) in fields {
            CGImageMetadataSetValueWithPath(metadata, nil, "\(Self.prefix):\(name)" as CFString, value as CFString)
        }
        if !framingFields.isEmpty,
           let list = CGImageMetadataTagCreate(Self.namespace as CFString, Self.prefix as CFString, "framingFields" as CFString,
                                               .arrayOrdered, framingFields as CFArray) {
            CGImageMetadataSetTagWithPath(metadata, nil, "\(Self.prefix):framingFields" as CFString, list)
        }
        return metadata
    }

    /// The caption in IPTC Caption-Abstract and EXIF/TIFF ImageDescription, added to an image's properties.
    func addCaption(to properties: inout [CFString: Any]) {
        var iptc = properties[kCGImagePropertyIPTCDictionary] as? [CFString: Any] ?? [:]
        iptc[kCGImagePropertyIPTCCaptionAbstract] = caption
        properties[kCGImagePropertyIPTCDictionary] = iptc
        var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        tiff[kCGImagePropertyTIFFImageDescription] = caption
        properties[kCGImagePropertyTIFFDictionary] = tiff
    }

    /// Reads the record's fields back from a photo's XMP (tests and logs): property name -> text.
    static func readFields(from data: Data) -> (caption: String?, fields: [String: String], framingFields: [String]) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else { return (nil, [:], []) }
        var fields: [String: String] = [:]
        var framing: [String] = []
        let caption = CGImageMetadataCopyStringValueWithPath(metadata, nil, "dc:description" as CFString) as String?
        CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, [kCGImageMetadataEnumerateRecursively: false] as CFDictionary) { _, tag in
            let prefix = CGImageMetadataTagCopyPrefix(tag) as String?
            let name = CGImageMetadataTagCopyName(tag) as String? ?? ""
            let value = CGImageMetadataTagCopyValue(tag)
            if prefix == Self.prefix {
                if let s = value as? String {
                    fields[name] = s
                } else if let list = value as? [CGImageMetadataTag] {
                    framing = list.compactMap { CGImageMetadataTagCopyValue($0) as? String }
                }
            }
            return true
        }
        return (caption, fields, framing)
    }

    /// Copies what fired the capture into the record.
    mutating func apply(_ t: SetupTrigger) {
        trigger = t.kind
        timerSeconds = t.timerSeconds
        steadyWaitSeconds = t.steadyWaitSeconds
        motionSensitivity = t.motionSensitivity
        repeatShot = t.repeatShot
        repeatTotal = t.repeatTotal
        repeatIntervalSeconds = t.repeatIntervalSeconds
    }

    /// The photo with this record added, without re-encoding the image (ImageIO lossless metadata
    /// rewrite, merged into the photo's own metadata; Mac check 2026-12-11: decoded pixels identical).
    /// Returns the new bytes, or nil and the reason (the photo is then saved without a record).
    /// (One rewrite path for the setup record and the location detail: CaptureStamp, CaptureGeo.swift.)
    func stamped(_ data: Data) -> (data: Data?, problem: String?) {
        CaptureStamp.stamped(data, setup: self, geo: nil)
    }

    // MARK: - Videos (AVFoundation)

    /// QuickTime metadata for AVAssetWriter.metadata: the caption as the description Photos and QuickTime
    /// Player show, and every field as a DigiScope key.
    var quickTimeMetadata: [AVMetadataItem] {
        func item(_ key: String, _ value: String) -> AVMetadataItem {
            let m = AVMutableMetadataItem()
            m.keySpace = .quickTimeMetadata
            m.key = key as NSString
            m.value = value as NSString
            m.dataType = kCMMetadataBaseDataType_UTF8 as String
            return m
        }
        var items = [item(AVMetadataKey.quickTimeMetadataKeyDescription.rawValue, caption)]
        for (name, value) in fields { items.append(item(Self.quickTimeKeyPrefix + name, value)) }
        if !framingFields.isEmpty { items.append(item(Self.quickTimeKeyPrefix + "framingFields", framingFields.joined(separator: "; "))) }
        return items
    }
}
