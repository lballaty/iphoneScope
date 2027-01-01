//
// File: DigiScope/PhotoCapture.swift
// Description: Photo capture plumbing: per-shot delegate (processed photo and optional RAW)
//              and saving to Photos (RAW attached as the alternate of its processed photo).
//              Image processing lives in PhotoTools.swift. With capture diagnostics on
//              (CaptureDiagnostics.swift), the camera's bytes and the saved bytes are recorded.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): save results and Photos access logged with capture IDs
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-steady): picture speed and shutter per shot; "moved" includes the picture
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-fieldlink): "Save photos on" routing (PhotoRouting.swift)
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): location and direction (CaptureGeo) in the camera's file
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review): photo save hands the new items to JustTakenCheck
//              (EXIF GPS via the photo customiser, RAW untouched) and as the Photos item's location, photos and videos
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7): Build 5 integration of feat/assist and feat/capturelocation
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): CapturedPhoto.aspectApplied (the aspect-ratio crop made on the processed photo)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): bracketed captures (CapturedPhoto.bracketParts, one per photo of the bracket)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a7ae900e54c0ea5b5): shutter delay per photo (ShutterDelay.swift): the processor stamps when
//               the sensor took it and the frame's own time; CapturedPhoto carries the clock to the save
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the phone hold (Design/Phone-Hold.md, PhoneHold.swift): Scope from
//              the scope level calibration, No scope horizon level for every output, Auto aspect in Scope, dark
//              master hold, flat cutoff, Stack size check, remote upright picture
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-aba36dea75a6f7f1f): only the exposure bracket's requests keep bracketed photos apart
//              (keepsBracketParts, SlowShutterRules.photoPart): the slow still and long-stack frames are the photo itself
//              again; [PHOTO_PART] lines; a single request with no photo fails as "no data", named
//

import AVFoundation
import CoreLocation
import ImageIO
import Photos
import UniformTypeIdentifiers

struct CapturedPhoto {
    var processed: Data?
    var raw: Data?
    /// Peak rotation of the phone (rad/s) while this photo was being taken.
    var motionPeak: Double = 0
    /// Peak picture speed (photo px/s) while it was being taken (nil: not measured), and the shutter
    /// time, so the blur the movement caused can be estimated (PictureSteadiness).
    var pictureSpeed: Float?
    var exposureSeconds: Double = 0
    /// Shimmer (photo px) at the latest picture check before it was taken, for the setup record.
    var shimmer: Float?
    /// Where and which way when it was taken ("Record location and direction" on), validated; nil when off.
    var geo: CaptureGeo?
    /// Its name in Photos (PhotoNamePattern), given when its setup is stamped, else when it is saved.
    var photoName: String?
    /// The aspect-ratio crop already made on `processed` (AspectRatioCapture.swift); nil: whole, or not yet cropped.
    var aspectApplied: AspectApplied?
    /// A bracketed capture (Design/Bracketing.md): each photo of the bracket in the order iOS delivered them (its
    /// sequence number 1, 2, …), each with its own processed data; `processed` stays nil then.
    var bracketParts: [CapturedPhoto] = []
    /// The photo's place in its capture request (AVCapturePhoto.photoCount, 1-based); used for bracket parts.
    var sequence = 0
    /// Which RAW `raw` is (J15): Bayer or Apple ProRAW; nil without RAW.
    var rawKind: RawKind?
    /// How the RAW was taken when it is not the photo's own frame (a zoomed shot's whole-sensor RAW at 1x), for the log.
    var rawNote: String?
    /// `processed` is Stack's 16-bit TIFF (J15): saved as its own Photos item, sent to the remote only with "Send RAW too".
    var isTIFF16 = false
    /// Shutter delay (ShutterDelay.swift): the press and the camera's times, logged once the photo is in Photos.
    var timing: ShutterDelay.Clock?
    /// iOS's capture ID (AVCapturePhotoSettings.uniqueID), for the SHUTTER_TIMING line.
    var captureID: Int64 = 0

    /// Expected blur (photo px) from the picture's movement during the exposure.
    var pictureBlur: Float? { pictureSpeed.map { $0 * Float(exposureSeconds) } }
    /// The sensors felt the phone move, or the picture moved enough to blur this photo (or jumped).
    var moved: Bool { motionPeak > MotionMonitor.movedRotation || pictureMoved }
    var pictureMoved: Bool {
        guard let pictureSpeed, let pictureBlur else { return false }
        return pictureSpeed >= PictureSteadiness.jumpSpeed || pictureBlur >= PictureSteadiness.stillBlur
    }
}

enum CaptureError: LocalizedError {
    case noData
    /// iOS took the picture but never delivered it (seen with overlapped quality captures,
    /// 2026-12-11); the capture is given up so later photos still save.
    case notDelivered
    var errorDescription: String? {
        switch self {
        case .noData: return "the camera returned no image data"
        case .notDelivered: return "the camera never delivered the photo"
        }
    }
}

/// Delegate for one capture request. With RAW on, iOS delivers two photos (RAW + processed).
final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
    private var result = CapturedPhoto()
    private var firstError: Error?
    private let completion: (Result<CapturedPhoto, Error>) -> Void
    /// Called once when the sensor has taken the picture (before processing), or at the end if
    /// that never came (a failed capture), so the shutter can be freed early either way.
    private var onCaptured: (() -> Void)?
    /// Guards the two one-time calls, which can come from iOS's queue or from abandon().
    private let lock = NSLock()
    private var finished = false
    /// The location, written into the processed photo by the camera's own file writer (no re-encode); never into RAW.
    /// (The flip goes into both: the RAW file's orientation too.)
    private let geo: CaptureGeo?
    /// Binds the photo's position to its press when the press had no fix good for a photo ("When I move", battery package
    /// review 2026-12-27): called once, on iOS's photo queue (never main), when the first part of the photo arrives; it
    /// waits at most until 1.5 s after the press. nil: `geo` as it is.
    private let resolveGeo: (() -> CaptureGeo?)?
    private var resolved: CaptureGeo??
    /// Flip picture (FlipMode.swift) in the photo's own (display) space, taken when the shutter was pressed: composed
    /// into the file's EXIF orientation by the same writer (no re-encode, no pixel cost). For a photo held landscape the
    /// caller passes FlipMode.forPhoto(captureAngle:), so it matches the live frames.
    private let flip: FlipMode
    /// The RAW kind asked (J15), carried into the result with the RAW.
    private let rawKind: RawKind?
    /// True only for the exposure bracket's requests (takeBracketRequest): its photos are kept apart (bracketParts).
    /// Any other request's bracketed photo (the slow still, a one-photo manual bracket) is the photo itself.
    private let keepsBracketParts: Bool
    /// Shutter delay (ShutterDelay.swift): the press and when the camera was asked, completed here with when the sensor
    /// took it and the frame's own time. `frameClock`: the session's clock, which AVCapturePhoto.timestamp is on.
    private var timing: ShutterDelay.Clock?
    private let frameClock: CMClock?

    init(geo: CaptureGeo? = nil, resolveGeo: (() -> CaptureGeo?)? = nil, flip: FlipMode = FlipMode.current, rawKind: RawKind? = nil,
         keepsBracketParts: Bool = false, timing: ShutterDelay.Clock? = nil, frameClock: CMClock? = nil,
         onCaptured: (() -> Void)? = nil, completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        self.rawKind = rawKind
        self.keepsBracketParts = keepsBracketParts
        self.geo = geo
        self.resolveGeo = resolveGeo
        self.flip = flip
        self.timing = timing
        self.frameClock = frameClock
        self.onCaptured = onCaptured
        self.completion = completion
    }

    /// The photo's position, bound once (iOS's photo queue).
    private func photoGeo() -> CaptureGeo? {
        if let resolved { return resolved }
        let g = resolveGeo?() ?? geo
        resolved = .some(g)
        result.geo = g
        return g
    }

    private func signalCaptured() {
        lock.lock()
        let signal = onCaptured
        onCaptured = nil
        lock.unlock()
        signal?()
    }

    /// Calls the completion once: the first of iOS's answer and abandon() wins.
    private func finish(_ outcome: Result<CapturedPhoto, Error>) {
        lock.lock()
        let first = !finished
        finished = true
        lock.unlock()
        if first { completion(outcome) }
    }

    /// Gives up on a capture iOS has not delivered: frees the shutter and fails the photo, so
    /// the save queue moves on. A late answer from iOS is then ignored. Returns false if iOS
    /// had already answered.
    @discardableResult
    func abandon() -> Bool {
        lock.lock()
        let open = !finished
        lock.unlock()
        guard open else { return false }
        signalCaptured()
        finish(.failure(CaptureError.notDelivered))
        return true
    }

    /// When the camera was asked: set right after capturePhoto (session queue), before iOS calls back.
    func asked(at time: Double) {
        lock.lock()
        timing?.asked = time
        lock.unlock()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        let now = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        lock.lock()
        timing?.taken = now
        let start = timing?.start
        let reference = timing?.reference ?? "press"
        lock.unlock()
        CaptureDiagnostics.mark("capture \(resolvedSettings.uniqueID) taken by the sensor"
                                + (start.map { " (\(ShutterDelay.ms($0, now)) ms after the \(reference))" } ?? ""))
        signalCaptured()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            firstError = firstError ?? error
            return
        }
        // The frame's own time (the first part delivered: RAW and processed share it), on the host clock like the press.
        if photo.timestamp.isValid {
            let host = frameClock.map { CMSyncConvertTime(photo.timestamp, from: $0, to: CMClockGetHostTimeClock()) } ?? photo.timestamp
            lock.lock()
            if timing != nil, timing?.frame == nil { timing?.frame = host.seconds }
            lock.unlock()
        }
        // RAW: the camera's bytes exactly. Processed photo: the camera's file with EXIF GPS added through
        // AVFoundation's customiser (replacement metadata), so the image is not re-encoded.
        var data: Data?
        let gps = photo.isRawPhoto ? nil : photoGeo()?.gpsDictionary
        if gps != nil || flip != .off {
            let customizer = MetadataCustomizer(gps: gps, flip: flip)
            data = photo.fileDataRepresentation(with: customizer)
            // Logged only once the writer has produced the file with it (review E13 2026-12-27).
            if data != nil, let change = customizer.orientationChange {
                CaptureDiagnostics.mark("flip: \(photo.isRawPhoto ? "RAW" : "photo") \(photo.resolvedSettings.uniqueID) orientation \(change.was) -> \(change.now) (\(flip.logName), EXIF only)")
            }
            if data == nil {
                // Never lose the photo for its location or flip: the camera's plain file, logged (the Photos item
                // still gets the location when saved).
                data = photo.fileDataRepresentation()
                CaptureDiagnostics.mark("capture \(photo.resolvedSettings.uniqueID): the camera's writer could not add \(gps != nil ? "EXIF GPS" : "")\(gps != nil && flip != .off ? " and " : "")\(flip != .off ? "the flip (\(flip.logName))" : ""); photo kept without it",
                                        level: .warning)
            }
        } else {
            data = photo.fileDataRepresentation()
        }
        if data == nil {
            CaptureDiagnostics.mark("capture \(photo.resolvedSettings.uniqueID): the camera's file writer gave no data for the \(photo.isRawPhoto ? "RAW" : "photo") (pixel buffer \(photo.pixelBuffer != nil ? "present" : "none"))",
                                    level: .error)
        }
        let bracketed = photo.bracketSettings != nil
        switch SlowShutterRules.photoPart(isRaw: photo.isRawPhoto, bracketed: bracketed, requestIsExposureBracket: keepsBracketParts) {
        case .raw:
            result.raw = data
            result.rawKind = rawKind ?? .bayer
        case .bracketPart:
            // One photo of a bracket (Design/Bracketing.md): kept on its own, in the order delivered.
            var part = CapturedPhoto()
            part.processed = data
            part.geo = result.geo ?? geo
            part.sequence = photo.photoCount
            result.bracketParts.append(part)
        case .processed:
            if bracketed {
                // The slow still (a one-photo manual bracket, SlowShutter.swift): the photo itself, not a bracket part.
                let replaces = result.processed != nil
                CaptureDiagnostics.mark("[PHOTO_PART] capture \(photo.resolvedSettings.uniqueID): bracketed photo \(photo.photoCount) of \(photo.resolvedSettings.expectedPhotoCount) kept as the photo (a manual still, not an exposure bracket), \(data.map { "\($0.count) bytes" } ?? "no data")\(replaces ? "; REPLACES an earlier photo of this request" : "")",
                                        level: replaces ? .warning : .info)
            }
            result.processed = data
        }
        CaptureDiagnostics.record(stage: photo.isRawPhoto ? "camera-raw" : "camera",
                                  id: photo.resolvedSettings.uniqueID, data: data,
                                  cameraMetadata: photo.metadata)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        signalCaptured()
        lock.lock()
        result.timing = timing
        lock.unlock()
        result.captureID = resolvedSettings.uniqueID
        if let error = error ?? firstError {
            finish(.failure(error))
        } else if result.processed == nil && result.raw == nil && result.bracketParts.isEmpty {
            finish(.failure(CaptureError.noData))
        } else if !keepsBracketParts && result.processed == nil && result.raw == nil {
            // Never a success with nothing to save (the bracketing merge once routed the slow still into bracketParts:
            // Photos then refused an empty item with error -1, and a long stack combined nothing).
            CaptureDiagnostics.mark("[PHOTO_PART] capture \(resolvedSettings.uniqueID): NO PHOTO for a single request (\(result.bracketParts.count) bracket part(s) kept apart, which only an exposure bracket asks for); failed as no data",
                                    level: .error)
            finish(.failure(CaptureError.noData))
        } else {
            finish(.success(result))
        }
    }
}

/// Adds the EXIF GPS dictionary, and composes the flip into the orientation, in the camera's own metadata for the file
/// it writes (no re-encode).
private final class MetadataCustomizer: NSObject, AVCapturePhotoFileDataRepresentationCustomizer {
    let gps: [CFString: Any]?
    let flip: FlipMode
    /// The orientation change made, for the caller to log once the writer has used it (it may still refuse).
    private(set) var orientationChange: (was: UInt32, now: UInt32)?
    init(gps: [CFString: Any]?, flip: FlipMode) { self.gps = gps; self.flip = flip }
    func replacementMetadata(for photo: AVCapturePhoto) -> [String: Any]? {
        var metadata = photo.metadata
        if let gps {
            metadata[kCGImagePropertyGPSDictionary as String] = Dictionary(uniqueKeysWithValues: gps.map { ($0.key as String, $0.value) })
        }
        if flip != .off {
            let raw = (metadata[kCGImagePropertyOrientation as String] as? NSNumber)?.uint32Value ?? 1
            let was = CGImagePropertyOrientation(rawValue: raw) ?? .up
            let now = flip.composed(was)
            metadata[kCGImagePropertyOrientation as String] = NSNumber(value: now.rawValue)
            if var tiff = metadata[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
                tiff[kCGImagePropertyTIFFOrientation as String] = NSNumber(value: now.rawValue)
                metadata[kCGImagePropertyTIFFDictionary as String] = tiff
            }
            orientationChange = (was.rawValue, now.rawValue)
        }
        return metadata
    }
}

extension CaptureGeo {
    /// The Photos item's location (position, GPS altitude, fix time); nil without a position. The camera's
    /// direction is in the file, not here: CLLocation's course is the phone's travel, not the scope's.
    var photosLocation: CLLocation? {
        guard let p = position else { return nil }
        return CLLocation(coordinate: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude),
                          altitude: p.altitudeM ?? 0, horizontalAccuracy: p.horizontalAccuracyM,
                          verticalAccuracy: p.altitudeM != nil ? (p.verticalAccuracyM ?? -1) : -1, timestamp: p.time)
    }
}

enum PhotoLibrary {
    /// Saves a recorded video file to Photos (the file is moved into the library; deleted if saving
    /// fails). Returns nil on success, or a message for the user.
    /// `capture` names the capture in the log lines (default: the one running now).
    /// `geo`: the recording's location, set as the Photos item's location (the file carries it too).
    static func saveVideo(_ url: URL, capture: String? = CaptureDiagnostics.currentCapture, geo: CaptureGeo? = nil) async -> String? {
        if let fake = CaptureDiagnostics.consumeFakeSaveFailure() {
            try? FileManager.default.removeItem(at: url)
            CaptureDiagnostics.mark("video save FAILED: \(fake)", capture: capture)
            return "Save failed: \(fake)"
        }
        // "Save photos on" (PhotoRouting.swift): queued for the remote when video is sent.
        if PhotoRouting.video(url) == .remoteOnly { return nil }
        let status = await photosAccess(capture: capture)
        guard status == .authorized || status == .limited else {
            try? FileManager.default.removeItem(at: url)
            CaptureDiagnostics.mark("video save FAILED: no Photos access (\(DiagnosticsLog.photosName(status)))", capture: capture)
            return "Allow Photos access in Settings to save videos"
        }
        let settings = TransferSettings.load()
        let name = PhotoNaming.next(mode: "Video", settings: settings)
        do {
            let created = CreatedAssets()
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = true
                options.originalFilename = name + "." + (url.pathExtension.isEmpty ? "mov" : url.pathExtension)
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .video, fileURL: url, options: options)
                if let location = geo?.photosLocation { request.location = location }
                created.add(request.placeholderForCreatedAsset?.localIdentifier)
            }
            CaptureDiagnostics.mark("video saved to Photos\(geo?.position != nil ? " with its location" : "")", capture: capture)
            recordTestPhotos(created.ids, capture: capture)
            await PhotoAlbums.file(created.ids, name: name, settings: settings, capture: capture)
            return nil
        } catch {
            try? FileManager.default.removeItem(at: url)
            let nsError = error as NSError
            CaptureDiagnostics.mark("video save FAILED: \(nsError.domain) \(nsError.code) \(error.localizedDescription)", capture: capture)
            return "Saving the video failed: \(error.localizedDescription)"
        }
    }

    /// Saves each shot as one Photos item (RAW attached as the alternate when present).
    /// Returns nil on success, or a message for the user.
    /// `capture` names the capture in the log lines (default: the one running now).
    static func save(_ allShots: [CapturedPhoto], capture: String? = CaptureDiagnostics.currentCapture) async -> String? {
        if let fake = CaptureDiagnostics.consumeFakeSaveFailure() {
            CaptureDiagnostics.mark("photo save FAILED: \(fake)", capture: capture)
            return "Save failed: \(fake)"
        }
        // Items saved without a setup record (setting off, or a path that does not stamp) get their name here.
        let settings = TransferSettings.load()
        var named = allShots
        for i in named.indices where named[i].photoName == nil {
            named[i].photoName = PhotoNaming.next(mode: PhotoNaming.cameraMode, settings: settings)
        }
        // "Save photos on" (PhotoRouting.swift): queue for the remote; save here what stays here.
        let shots = PhotoRouting.photos(named)
        guard !shots.isEmpty else { return nil }
        let status = await photosAccess(capture: capture)
        guard status == .authorized || status == .limited else {
            CaptureDiagnostics.mark("photo save FAILED: no Photos access (\(DiagnosticsLog.photosName(status)))", capture: capture)
            return "Allow Photos access in Settings to save pictures"
        }
        let stamp = Int64(Date().timeIntervalSince1970 * 1000)
        for (i, shot) in shots.enumerated() {
            CaptureDiagnostics.record(stage: "saved", id: stamp + Int64(i), data: shot.processed)
        }
        let rawCount = shots.filter { $0.raw != nil }.count
        // RAW goes to Photos as a .dng file, as in Apple's AVCam sample. Added as in-memory data
        // Photos rejected every Single + RAW save with PHPhotosErrorDomain 3300 (iPhone 12,
        // 2026-12-10), with either the generic camera-RAW type or the DNG type declared.
        var rawFiles: [URL?] = []
        do {
            for shot in shots {
                if let raw = shot.raw {
                    let url = FileManager.default.temporaryDirectory
                        .appendingPathComponent("DigiScope-\(UUID().uuidString).dng")
                    try raw.write(to: url)
                    rawFiles.append(url)
                } else {
                    rawFiles.append(nil)
                }
            }
        } catch {
            rawFiles.compactMap { $0 }.forEach { try? FileManager.default.removeItem(at: $0) }
            CaptureDiagnostics.mark("photo save FAILED: RAW temp file \(error.localizedDescription)", capture: capture)
            return "Save failed: \(error.localizedDescription)"
        }
        defer {
            // Moved into the library on success; anything left over is removed.
            rawFiles.compactMap { $0 }.forEach { try? FileManager.default.removeItem(at: $0) }
        }
        // The new items' identifiers, for "a photo just taken must already be there" (JustTakenCheck.swift).
        let newIDs = JustTakenCheck.IDBox()
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for (shot, rawFile) in zip(shots, rawFiles) {
                    let request = PHAssetCreationRequest.forAsset()
                    // One list serves both the just-taken check and the test-photo record.
                    newIDs.add(request.placeholderForCreatedAsset?.localIdentifier)
                    // The Photos item's location matches the file's EXIF GPS (and covers the RAW, which is
                    // kept exactly as the camera made it).
                    if let location = shot.geo?.photosLocation { request.location = location }
                    let rawOptions = PHAssetResourceCreationOptions()
                    rawOptions.shouldMoveFile = true
                    if let name = shot.photoName { rawOptions.originalFilename = name + ".dng" }
                    if let processed = shot.processed {
                        let photoOptions = PHAssetResourceCreationOptions()
                        if let name = shot.photoName { photoOptions.originalFilename = name + "." + PhotoRouting.fileExtension(processed) }
                        request.addResource(with: .photo, data: processed, options: photoOptions)
                        if let rawFile {
                            request.addResource(with: .alternatePhoto, fileURL: rawFile, options: rawOptions)
                        }
                    } else if let rawFile {
                        request.addResource(with: .photo, fileURL: rawFile, options: rawOptions)
                    }
                }
            }
            CaptureDiagnostics.mark("photos saved: \(shots.count) item(s), \(rawCount) with RAW, \(shots.filter { $0.geo?.position != nil }.count) with location", capture: capture)
            // J15: every saved item's format, pixel size and bytes, and its RAW's kind, size and bytes (header reads only).
            for shot in shots {
                CaptureDiagnostics.mark(SavedPhotoLine.text(name: shot.photoName, session: settings.sessionName,
                                                            photo: shot.processed.map(savedPart),
                                                            raw: shot.raw.map(savedPart), rawKind: shot.rawKind, rawNote: shot.rawNote),
                                        capture: capture)
                // The phone hold as saved (Design/Phone-Hold.md): the stored size, EXIF orientation and upright size of
                // the very bytes handed to Photos (header read only).
                if let processed = shot.processed {
                    CaptureDiagnostics.mark(orientationLine(name: shot.photoName, session: settings.sessionName, data: processed), capture: capture)
                }
            }
            JustTakenCheck.saved(ids: newIDs.values, photo: shots.first?.processed ?? shots.first?.raw, device: .cameraPhone, capture: capture)
            recordTestPhotos(newIDs.values, capture: capture)
            // Album (2026-12-17) after the save, so an album problem can never cost the photo.
            await PhotoAlbums.file(newIDs.values, name: shots.first?.photoName, settings: settings, capture: capture)
            return nil
        } catch {
            let nsError = error as NSError
            CaptureDiagnostics.mark("photo save FAILED: \(nsError.domain) \(nsError.code) \(error.localizedDescription); \(shots.count) item(s), \(rawCount) with RAW, raw type \(shots.compactMap(\.raw).first.flatMap(imageType) ?? "-")", capture: capture)
            return "Save failed: \(error.localizedDescription)"
        }
    }

    /// Photos add-only access, asking if not asked yet. A change (e.g. the user just tapped
    /// Allow, or Allow did not take) is logged with what iOS reported before and after.
    private static func photosAccess(capture: String?) async -> PHAuthorizationStatus {
        let before = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        let after = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        if before != after {
            CaptureDiagnostics.mark("permission Photos (add): was \(DiagnosticsLog.photosName(before)), now \(DiagnosticsLog.photosName(after))",
                                    level: after == .authorized || after == .limited ? .info : .warning, capture: capture)
        } else if after != .authorized && after != .limited {
            CaptureDiagnostics.mark("permission Photos (add): \(DiagnosticsLog.photosName(after)), save refused", level: .warning, capture: capture)
        }
        await MainActor.run { DiagnosticsLog.shared.checkPermissions(reason: "Photos save") }
        return after
    }

    /// Format, pixel size and bytes of one saved file (ImageIO reads the header only; DNG included).
    static func savedPart(_ data: Data) -> SavedPhotoLine.Part {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return SavedPhotoLine.Part(format: "unknown", size: nil, bytes: data.count)
        }
        let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let w = p?[kCGImagePropertyPixelWidth] as? Int, h = p?[kCGImagePropertyPixelHeight] as? Int
        return SavedPhotoLine.Part(format: SavedPhotoLine.format(uti: CGImageSourceGetType(source) as String?),
                                   size: w.flatMap { w in h.map { PixelSize(width: w, height: $0) } }, bytes: data.count)
    }

    /// "photo orientation [PHOTO_ORIENTATION] name=… stored=4032x3024 exif=6 upright=3024x4032 portrait" (Design/Phone-Hold.md;
    /// Tools/DeviceTests/phonehold.sh reads it).
    /// The name is logged with its session part as ‹session› (PhotoNamePattern.logText), like "photo name:".
    static func orientationLine(name: String?, session: String, data: Data) -> String {
        let logged = name.map { PhotoNamePattern.logText($0, session: session) } ?? "-"
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else {
            return "photo orientation [PHOTO_ORIENTATION] name=\(logged) unreadable"
        }
        let exif = p[kCGImagePropertyOrientation] as? Int ?? 1
        let (uw, uh) = exif >= 5 ? (h, w) : (w, h)
        return "photo orientation [PHOTO_ORIENTATION] name=\(logged) stored=\(w)x\(h) exif=\(exif) upright=\(uw)x\(uh) \(uw > uh ? "landscape" : uw == uh ? "square" : "portrait")"
    }

    /// Uniform type of image data, read from the data itself.
    private static func imageType(_ data: Data) -> String? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceGetType($0) as String? }
    }
}

// MARK: - Test photos (test mode only; TestPhotoRecord.swift)

/// Local identifiers of the assets made in one Photos change block (which runs on its own thread).
final class CreatedAssets: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [String] = []
    func add(_ id: String?) {
        guard let id else { return }
        lock.lock(); list.append(id); lock.unlock()
    }
    var ids: [String] { lock.lock(); defer { lock.unlock() }; return list }
}

extension PhotoLibrary {
    /// Test mode: remembers what was just saved, so a device test can remove exactly that afterwards.
    static func recordTestPhotos(_ ids: [String], capture: String?) {
        guard CaptureDiagnostics.isEnabled, !ids.isEmpty else { return }
        do {
            let total = try TestPhotoRecord.add(ids, in: DiagnosticsLog.folder())
            CaptureDiagnostics.mark("test photos recorded: +\(ids.count) (\(total) on record)", capture: capture)
        } catch {
            CaptureDiagnostics.mark("test photos not recorded: \(error.localizedDescription)", level: .error, capture: capture)
        }
    }

    /// Test mode, at launch: -diagDeleteTestPhotos YES deletes exactly the recorded assets (iOS asks the person at the
    /// phone to confirm), logs "test photos deleted: N (M not found)", and clears the record. Deleting needs read/write
    /// access to the library: the app normally has add-only access, so the first use shows iOS's access question
    /// (logged before and after).
    /// -diagDeleteTestPhotoIDs "id1,id2,…" (build 13, Tools/DeviceTests/bracketing.sh): only those of the recorded assets,
    /// so a test deletes the photos it took and not another test's still on record (the phones are shared); the rest stay
    /// on record.
    static func deleteTestPhotosIfRequested() {
        let only = UserDefaults.standard.string(forKey: "diagDeleteTestPhotoIDs")
            .map { Set($0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }) }
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagDeleteTestPhotos") || only != nil else { return }
        Task {
            guard let dir = try? DiagnosticsLog.folder() else { return }
            let recorded = TestPhotoRecord.read(in: dir)
            let ids = only.map { wanted in recorded.filter { wanted.contains($0) } } ?? recorded
            let keep = recorded.filter { !ids.contains($0) }
            if let only { CaptureDiagnostics.mark("test photos: deleting \(ids.count) of the \(only.count) asked (on record: \(recorded.count))") }
            guard !ids.isEmpty else {
                CaptureDiagnostics.mark(TestPhotoRecord.deletedText(deleted: 0, notFound: 0) + "; none on record")
                return
            }
            let before = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            let after = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            CaptureDiagnostics.mark("permission Photos (read/write) for deleting test photos: was \(DiagnosticsLog.photosName(before)), now \(DiagnosticsLog.photosName(after))",
                                    level: after == .authorized || after == .limited ? .info : .warning)
            guard after == .authorized || after == .limited else {
                CaptureDiagnostics.mark("test photos not deleted: no read/write access (\(ids.count) stay on record)", level: .error)
                return
            }
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
            var found: [PHAsset] = []
            assets.enumerateObjects { asset, _, _ in found.append(asset) }
            let notFound = ids.count - found.count
            do {
                if !found.isEmpty {
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetChangeRequest.deleteAssets(found as NSArray)
                    }
                }
                try TestPhotoRecord.keepOnly(keep, in: dir)
                CaptureDiagnostics.mark(TestPhotoRecord.deletedText(deleted: found.count, notFound: notFound))
            } catch {
                let nsError = error as NSError
                CaptureDiagnostics.mark("test photos not deleted: \(nsError.domain) \(nsError.code) \(error.localizedDescription) (\(ids.count) stay on record)",
                                        level: .error)
            }
        }
    }
}
