//
// File: DigiScope/PhotoCapture.swift
// Description: Photo capture plumbing: per-shot delegate (processed photo and optional RAW)
//              and saving to Photos (RAW attached as the alternate of its processed photo).
//              Image processing lives in PhotoTools.swift. With capture diagnostics on
//              (CaptureDiagnostics.swift), the camera's bytes and the saved bytes are recorded.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-steady): picture speed and shutter per shot; "moved" includes the picture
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
    /// Peak picture speed (photo px/s) while it was being taken (nil: not measured), and the shutter
    /// time, so the blur the movement caused can be estimated (PictureSteadiness).
    var pictureSpeed: Float?
    var exposureSeconds: Double = 0
    /// Shimmer (photo px) at the latest picture check before it was taken, for the setup record.
    var shimmer: Float?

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
    var errorDescription: String? { "the camera returned no image data" }
}

/// Delegate for one capture request. With RAW on, iOS delivers two photos (RAW + processed).
final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
    private var result = CapturedPhoto()
    private var firstError: Error?
    private let completion: (Result<CapturedPhoto, Error>) -> Void
    /// Called once when the sensor has taken the picture (before processing), or at the end if
    /// that never came (a failed capture), so the shutter can be freed early either way.
    private var onCaptured: (() -> Void)?

    init(onCaptured: (() -> Void)? = nil, completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        self.onCaptured = onCaptured
        self.completion = completion
    }

    private func signalCaptured() {
        let signal = onCaptured
        onCaptured = nil
        signal?()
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
            completion(.failure(error))
        } else if result.processed == nil && result.raw == nil {
            completion(.failure(CaptureError.noData))
        } else {
            completion(.success(result))
        }
    }
}

enum PhotoLibrary {
    /// Saves a recorded video file to Photos (the file is moved into the library; deleted if saving
    /// fails). Returns nil on success, or a message for the user.
    static func saveVideo(_ url: URL) async -> String? {
        if let fake = CaptureDiagnostics.consumeFakeSaveFailure() {
            try? FileManager.default.removeItem(at: url)
            return "Save failed: \(fake)"
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            try? FileManager.default.removeItem(at: url)
            return "Allow Photos access in Settings to save videos"
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = true
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: options)
            }
            return nil
        } catch {
            try? FileManager.default.removeItem(at: url)
            return "Saving the video failed: \(error.localizedDescription)"
        }
    }

    /// Saves each shot as one Photos item (RAW attached as the alternate when present).
    /// Returns nil on success, or a message for the user.
    static func save(_ shots: [CapturedPhoto]) async -> String? {
        if let fake = CaptureDiagnostics.consumeFakeSaveFailure() {
            return "Save failed: \(fake)"
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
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
            CaptureDiagnostics.mark("photo save FAILED: RAW temp file \(error.localizedDescription)")
            return "Save failed: \(error.localizedDescription)"
        }
        defer {
            // Moved into the library on success; anything left over is removed.
            rawFiles.compactMap { $0 }.forEach { try? FileManager.default.removeItem(at: $0) }
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for (shot, rawFile) in zip(shots, rawFiles) {
                    let request = PHAssetCreationRequest.forAsset()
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
            CaptureDiagnostics.mark("photos saved: \(shots.count) item(s), \(rawCount) with RAW")
            return nil
        } catch {
            let nsError = error as NSError
            CaptureDiagnostics.mark("photo save FAILED: \(nsError.domain) \(nsError.code) \(error.localizedDescription); \(shots.count) item(s), \(rawCount) with RAW, raw type \(shots.compactMap(\.raw).first.flatMap(imageType) ?? "-")")
            return "Save failed: \(error.localizedDescription)"
        }
    }

    /// Uniform type of image data, read from the data itself.
    private static func imageType(_ data: Data) -> String? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceGetType($0) as String? }
    }
}
