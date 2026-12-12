//
// File: DigiScope/PhotoCapture.swift
// Description: Photo capture plumbing: per-shot delegate (processed photo and optional RAW)
//              and saving to Photos (RAW attached as the alternate of its processed photo).
//              Image processing lives in PhotoTools.swift. With capture diagnostics on
//              (CaptureDiagnostics.swift), the camera's bytes and the saved bytes are recorded.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-logging): save results and Photos access logged with capture IDs
//

import AVFoundation
import ImageIO
import Photos
import UniformTypeIdentifiers

struct CapturedPhoto {
    var processed: Data?
    var raw: Data?
    /// Peak rotation of the phone (rad/s) while this photo was being taken.
    var motionPeak: Double = 0

    var moved: Bool { motionPeak > MotionMonitor.movedRotation }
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

    init(onCaptured: (() -> Void)? = nil, completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        self.onCaptured = onCaptured
        self.completion = completion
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

    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        CaptureDiagnostics.mark("capture \(resolvedSettings.uniqueID) taken by the sensor")
        signalCaptured()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            firstError = firstError ?? error
            return
        }
        let data = photo.fileDataRepresentation()
        if photo.isRawPhoto {
            result.raw = data
        } else {
            result.processed = data
        }
        CaptureDiagnostics.record(stage: photo.isRawPhoto ? "camera-raw" : "camera",
                                  id: photo.resolvedSettings.uniqueID, data: data,
                                  cameraMetadata: photo.metadata)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        signalCaptured()
        if let error = error ?? firstError {
            finish(.failure(error))
        } else if result.processed == nil && result.raw == nil {
            finish(.failure(CaptureError.noData))
        } else {
            finish(.success(result))
        }
    }
}

enum PhotoLibrary {
    /// Saves a recorded video file to Photos (the file is moved into the library; deleted if saving
    /// fails). Returns nil on success, or a message for the user.
    /// `capture` names the capture in the log lines (default: the one running now).
    static func saveVideo(_ url: URL, capture: String? = CaptureDiagnostics.currentCapture) async -> String? {
        if let fake = CaptureDiagnostics.consumeFakeSaveFailure() {
            try? FileManager.default.removeItem(at: url)
            CaptureDiagnostics.mark("video save FAILED: \(fake)", capture: capture)
            return "Save failed: \(fake)"
        }
        let status = await photosAccess(capture: capture)
        guard status == .authorized || status == .limited else {
            try? FileManager.default.removeItem(at: url)
            CaptureDiagnostics.mark("video save FAILED: no Photos access (\(DiagnosticsLog.photosName(status)))", capture: capture)
            return "Allow Photos access in Settings to save videos"
        }
        do {
            let created = CreatedAssets()
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = true
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .video, fileURL: url, options: options)
                created.add(request.placeholderForCreatedAsset?.localIdentifier)
            }
            CaptureDiagnostics.mark("video saved to Photos", capture: capture)
            recordTestPhotos(created.ids, capture: capture)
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
    static func save(_ shots: [CapturedPhoto], capture: String? = CaptureDiagnostics.currentCapture) async -> String? {
        if let fake = CaptureDiagnostics.consumeFakeSaveFailure() {
            CaptureDiagnostics.mark("photo save FAILED: \(fake)", capture: capture)
            return "Save failed: \(fake)"
        }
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
        do {
            let created = CreatedAssets()
            try await PHPhotoLibrary.shared().performChanges {
                for (shot, rawFile) in zip(shots, rawFiles) {
                    let request = PHAssetCreationRequest.forAsset()
                    created.add(request.placeholderForCreatedAsset?.localIdentifier)
                    let rawOptions = PHAssetResourceCreationOptions()
                    rawOptions.shouldMoveFile = true
                    if let processed = shot.processed {
                        request.addResource(with: .photo, data: processed, options: nil)
                        if let rawFile {
                            request.addResource(with: .alternatePhoto, fileURL: rawFile, options: rawOptions)
                        }
                    } else if let rawFile {
                        request.addResource(with: .photo, fileURL: rawFile, options: rawOptions)
                    }
                }
            }
            CaptureDiagnostics.mark("photos saved: \(shots.count) item(s), \(rawCount) with RAW", capture: capture)
            recordTestPhotos(created.ids, capture: capture)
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
    static func deleteTestPhotosIfRequested() {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagDeleteTestPhotos") else { return }
        Task {
            guard let dir = try? DiagnosticsLog.folder() else { return }
            let ids = TestPhotoRecord.read(in: dir)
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
                try TestPhotoRecord.keepOnly([], in: dir)
                CaptureDiagnostics.mark(TestPhotoRecord.deletedText(deleted: found.count, notFound: notFound))
            } catch {
                let nsError = error as NSError
                CaptureDiagnostics.mark("test photos not deleted: \(nsError.domain) \(nsError.code) \(error.localizedDescription) (\(ids.count) stay on record)",
                                        level: .error)
            }
        }
    }
}
