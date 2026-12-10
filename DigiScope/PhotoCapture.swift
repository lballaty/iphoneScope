//
// File: DigiScope/PhotoCapture.swift
// Description: Photo capture plumbing: per-shot delegate (processed photo and optional RAW)
//              and saving to Photos (RAW attached as the alternate of its processed photo).
//              Image processing lives in PhotoTools.swift. With capture diagnostics on
//              (CaptureDiagnostics.swift), the camera's bytes and the saved bytes are recorded.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-10 by Claude Opus 5.5 (iphonescope lead-7fdc9f): capture diagnostics hooks, motion peak per shot
//

import AVFoundation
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
    var errorDescription: String? { "the camera returned no image data" }
}

/// Delegate for one capture request. With RAW on, iOS delivers two photos (RAW + processed).
final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
    private var result = CapturedPhoto()
    private var firstError: Error?
    private let completion: (Result<CapturedPhoto, Error>) -> Void

    init(completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        self.completion = completion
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
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return "Allow Photos access in Settings to save pictures"
        }
        let stamp = Int64(Date().timeIntervalSince1970 * 1000)
        for (i, shot) in shots.enumerated() {
            CaptureDiagnostics.record(stage: "saved", id: stamp + Int64(i), data: shot.processed)
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for shot in shots {
                    let request = PHAssetCreationRequest.forAsset()
                    let rawOptions = PHAssetResourceCreationOptions()
                    rawOptions.uniformTypeIdentifier = UTType.rawImage.identifier
                    if let processed = shot.processed {
                        request.addResource(with: .photo, data: processed, options: nil)
                        if let raw = shot.raw {
                            request.addResource(with: .alternatePhoto, data: raw, options: rawOptions)
                        }
                    } else if let raw = shot.raw {
                        request.addResource(with: .photo, data: raw, options: rawOptions)
                    }
                }
            }
            return nil
        } catch {
            return "Save failed: \(error.localizedDescription)"
        }
    }
}
