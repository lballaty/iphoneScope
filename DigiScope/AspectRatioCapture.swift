//
// File: DigiScope/AspectRatioCapture.swift
// Description: The camera phone's side of the photo aspect ratio (Design/Aspect-Ratio.md; rules in AspectRatio.swift):
//              the setting (set from either phone, saved with the mode's camera settings and in configurations), the
//              crop as at the shutter press (Eyepiece square around the ring found now, mapped to the zoom), the live
//              mask sent to the remotes, and the crop made when photos are saved: each processed photo is cropped and
//              encoded again at high quality in the camera's own type (HEIC) with its metadata, before its setup record
//              is written; RAW stays whole; Video and timelapse are never cropped. The camera's format and session are
//              not touched. Every change, every crop and every failure is logged (ASPECT_RATIO, ASPECT_CROP); a crop
//              that cannot be made saves the photo whole, never loses it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): Auto (Scope's default; AspectAuto with its margin, the shape it takes
//              logged at each press and when it changes), the phone hold logged at each press (PHONE_HOLD), the mode's
//              own default when a ratio is loaded (Design/Phone-Hold.md)
//

import CoreImage
import Foundation
import ImageIO
import QuartzCore

extension CameraModel {
    /// The ratio the camera's mode can use now (Eyepiece square is 1:1 in No scope).
    var usableAspectRatio: AspectRatio { AspectRatio.usable(aspectRatio, scopeMode: scopeMode.rawValue) }

    /// The live picture's shape: 3 wide per 4 high (the sensor's 4:3, upright; LoupeView.pictureRect).
    static let livePictureAspect = 0.75

    /// Auto's shape now (main): AspectAuto from the zoom-1 ring's fit zoom and the camera's zoom, with the margin kept
    /// by the shape it took last; a change is logged once ([ASPECT_RATIO]).
    func autoAspectChoice() -> AspectAuto.Choice {
        let choice = AspectAuto.choose(previousSquare: autoAspectSquare, fitZoom: eyepieceRing?.fitFactor,
                                       deviceZoom: aspectCropInputs.deviceZoom)
        if choice.square != autoAspectSquare {
            CaptureDiagnostics.mark("aspect ratio: Auto now \(choice.ratio.recordName): \(choice.reason) [ASPECT_RATIO]")
            autoAspectSquare = choice.square
        }
        return choice
    }

    /// The crop for the setting now, in the upright live picture (main).
    func aspectCropNow() -> AspectCrop {
        let chosen = usableAspectRatio
        let ratio = chosen == .auto ? autoAspectChoice().ratio : chosen
        let inputs = aspectCropInputs
        var cx: Double?, cy: Double?, radius: Double?
        if ratio == .eyepieceSquare, let r1 = eyepieceRing {
            // The ring is kept in zoom-1 terms; the photo is taken at the camera's zoom now.
            let ring = EyepieceRing.mapToZoom(r1, zoom: inputs.deviceZoom)
            cx = ring.centreX; cy = ring.centreY; radius = ring.radius
        }
        var crop = AspectCrop.plan(ratio, frameAspect: Self.livePictureAspect, ringCentreX: cx, ringCentreY: cy, ringRadius: radius)
        crop.captureAngle = inputs.captureAngle
        crop.auto = chosen == .auto
        return crop
    }

    /// What the live pictures dim (this phone and the remotes): nil when nothing is cropped or in Video mode (photos only).
    var aspectMaskNow: AspectCrop? {
        guard captureMode != .video else { return nil }
        let crop = aspectCropNow()
        return crop.isWhole ? nil : crop
    }

    /// The crop for photos taken by this press (main); nil = whole (4:3), nothing to do. `label` names the capture in
    /// the log line written for an Eyepiece square (which circle was used, or none); nil writes none.
    func aspectCropAtPress(_ label: String?) -> AspectCrop? {
        // Every press path asks for its crop with its label (Stack, Lucky, long stack and trails ask again with their
        // own after the press's unlabelled ask), so the phone hold is logged here once (PhoneHoldCapture.swift).
        if let label { logHoldAtPress(label) } else { refreshHold() }
        let crop = aspectCropNow()
        if crop.auto, let label {
            let why = autoAspectChoice().reason
            CaptureDiagnostics.mark("aspect ratio: Auto at the press (\(label)): \(crop.ratio.recordName), \(why) [ASPECT_CROP]")
        }
        guard !crop.isWhole else { return nil }
        if crop.ratio == .eyepieceSquare, let label {
            let ringText = crop.source == "ring"
                ? String(format: "square %.3f,%.3f %.3fx%.3f of the picture around the eyepiece circle%@", crop.x, crop.y, crop.width,
                         crop.height, crop.clamped ? ", clamped to the frame" : "")
                : "no eyepiece circle seen, frame centre"
            CaptureDiagnostics.mark(String(format: "aspect ratio: Eyepiece square at the press (%@): %@, zoom %.2f, hold %.0f° [ASPECT_CROP]",
                                           label, ringText, aspectCropInputs.deviceZoom, crop.captureAngle))
        }
        return crop
    }

    /// From either phone (RemoteCommand.setAspectRatio): a raw value ("4:3", "3:2", "16:9", "1:1", "eyepiece", "auto").
    func setAspectRatio(raw: String, source: String) {
        guard let asked = AspectRatio(rawValue: raw) else {
            CaptureDiagnostics.mark("aspect ratio: unknown value \"\(raw)\" ignored (asked by \(source)) [ASPECT_RATIO]", level: .warning)
            return
        }
        setAspectRatio(asked, source: source)
    }

    /// Main. Sets the photos' aspect ratio; Eyepiece square in No scope becomes 1:1 (logged). Saved with the camera
    /// settings by the settings saver (SavedCameraSettings.aspectRatio).
    func setAspectRatio(_ asked: AspectRatio, source: String) {
        let used = AspectRatio.usable(asked, scopeMode: scopeMode.rawValue)
        if used != asked {
            CaptureDiagnostics.mark(AspectRatioLog.substituted(asked, used: used, scopeMode: scopeMode.rawValue, source: source), level: .warning)
        }
        guard used != aspectRatio else { return }
        let old = aspectRatio
        aspectRatio = used
        autoAspectSquare = nil
        var notes: [String] = []
        if captureMode == .video { notes.append("photos only: Video records the whole picture") }
        if used == .auto { notes.append("Auto: \(autoAspectChoice().ratio.recordName) now") }
        if used == .eyepieceSquare { notes.append(eyepieceRing == nil ? "no eyepiece circle seen now (frame centre until one is)" : "eyepiece circle seen") }
        if let mask = aspectMaskNow {
            notes.append(String(format: "mask %.3f,%.3f %.3fx%.3f of the picture", mask.x, mask.y, mask.width, mask.height))
        }
        CaptureDiagnostics.mark(AspectRatioLog.changed(from: old, to: used, source: source, note: notes.joined(separator: "; ")))
    }

    // MARK: Saving (any queue)

    /// One Core Image context for crops made while stamping (the save paths' own contexts are not passed there).
    nonisolated static let aspectContext = CIContext(options: [.cacheIntermediates: false])

    /// Upright pixel size of an encoded photo (its orientation applied), read from its header.
    nonisolated static func uprightSize(_ data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let orientation = p[kCGImagePropertyOrientation] as? Int ?? 1
        return orientation >= 5 ? (h, w) : (w, h)   // 5...8 turn the picture a quarter
    }

    /// Crops each processed photo not cropped yet (aspectApplied nil) to `crop` (nil: none). RAW is never touched. A
    /// photo that cannot be cropped is kept whole and the reason logged.
    nonisolated static func cropForAspect(_ shots: [CapturedPhoto], crop: AspectCrop?) -> [CapturedPhoto] {
        guard let crop else { return shots }
        var out = shots
        for i in out.indices where out[i].aspectApplied == nil {
            guard let data = out[i].processed else { continue }
            let made = cropOne(data, crop: crop, settings: nil, context: aspectContext)
            if let bytes = made.data, let applied = made.applied {
                out[i].processed = bytes
                out[i].aspectApplied = applied
            }
        }
        return out
    }

    /// Picture adjustments and the aspect-ratio crop in one encoding (finishAndSave). `wholeToo`: also the adjusted
    /// whole picture, for a Repeat timelapse or star trail. Without a crop: adjusted only, as before.
    nonisolated static func adjustAndCrop(_ data: Data, settings: PictureSettings, crop: AspectCrop?, context: CIContext,
                                          wholeToo: Bool) -> (adjusted: Data?, native: Data?, applied: AspectApplied?) {
        guard let crop else { return (PhotoTools.adjusted(data, settings: settings, context: context), nil, nil) }
        let made = cropOne(data, crop: crop, settings: settings, context: context)
        let whole = wholeToo || made.data == nil ? PhotoTools.adjusted(data, settings: settings, context: context) : nil
        guard let bytes = made.data else { return (whole, nil, nil) }   // cropped later while stamping, or saved whole
        return (bytes, whole, made.applied)
    }

    /// One photo cropped (and adjusted when `settings` is given), with its log line.
    nonisolated static func cropOne(_ data: Data, crop: AspectCrop, settings: PictureSettings?,
                                    context: CIContext) -> (data: Data?, applied: AspectApplied?) {
        let started = CACurrentMediaTime()
        guard let size = uprightSize(data) else {
            CaptureDiagnostics.mark(AspectRatioLog.failed(crop, reason: "the photo's size could not be read"), level: .error)
            return (nil, nil)
        }
        let rect = crop.photoRect(width: size.width, height: size.height)
        if rect.x == 0, rect.y == 0, rect.width == size.width, rect.height == size.height {
            return (nil, nil)   // already that shape
        }
        guard let bytes = PhotoTools.cropped(data, to: rect, settings: settings, context: context, quality: AspectCrop.encodeQuality) else {
            CaptureDiagnostics.mark(AspectRatioLog.failed(crop, reason: "the cropped photo could not be encoded"), level: .error)
            return (nil, nil)
        }
        // Self-check: the saved photo has the size asked for.
        let back = uprightSize(bytes)
        let ok = back.map { $0.width == rect.width && $0.height == rect.height } ?? false
        CaptureDiagnostics.mark(AspectRatioLog.cropped(crop, photoWidth: size.width, photoHeight: size.height, rect: rect)
                                + String(format: " %d -> %d bytes, %.0f ms%@; read back %@", data.count, bytes.count,
                                         (CACurrentMediaTime() - started) * 1000, settings.map { $0.isNeutral ? "" : ", with the picture adjustments" } ?? "",
                                         back.map { "\($0.width)x\($0.height)" } ?? "unreadable")
                                + (ok ? "" : " SELF-CHECK FAIL"), level: ok ? .info : .error)
        return (bytes, AspectApplied(ratio: crop.ratio.recordName, rect: AspectCrop.rectText(rect), source: crop.source))
    }
}
