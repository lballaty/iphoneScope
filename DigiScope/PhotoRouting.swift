//
// File: DigiScope/PhotoRouting.swift
// Description: "Save photos on" at the moment of saving (called from PhotoLibrary.save/saveVideo, so
//              no capture code changes): queues for the remote what the setting sends, and returns
//              what the camera phone's own Photos still gets. If queueing fails, the item is saved
//              on the camera phone as before, so nothing is lost; the failure is logged and shown in
//              the transfer status on both screens (not as a "not saved" warning, which it isn't).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
// Created: 2026-12-11
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PhotoRouting {
    /// Photos: queues what goes to the remote; returns what goes to the camera phone's Photos.
    static func photos(_ shots: [CapturedPhoto]) -> [CapturedPhoto] {
        let settings = TransferSettings.load()
        guard settings.sendsToRemote(.photo) else { return shots }
        var forCamera: [CapturedPhoto] = []
        var queued = 0
        for shot in shots {
            // Stack's 16-bit TIFF (J15, tens of MB) travels like a RAW: only with "Send RAW too"; else it stays here.
            if shot.isTIFF16 && !settings.sendRaw {
                forCamera.append(shot)
                continue
            }
            var files: [(role: String, source: TransferSource)] = []
            if let photo = shot.processed { files.append(("photo", .data(photo, ext: fileExtension(photo)))) }
            if settings.sendRaw, let raw = shot.raw { files.append(("raw", .data(raw, ext: "dng"))) }
            guard !files.isEmpty else {
                // A RAW-only shot with RAW kept on the camera phone.
                forCamera.append(shot)
                continue
            }
            do {
                try TransferQueue.shared.enqueue(kind: .photo, files: files)
                queued += 1
            } catch {
                CaptureDiagnostics.mark("transfer: photo could not be queued for the remote (\(error.localizedDescription)); saved on the camera phone instead")
                PhotoTransferService.shared.report(problem: "A photo could not be queued for the remote, so it was saved on the camera phone")
                forCamera.append(shot)
                continue
            }
            if settings.savesOnCamera {
                forCamera.append(shot)
            } else if !settings.sendRaw, shot.raw != nil {
                // Remote: the photo goes; its RAW stays here (RAW not sent).
                var rawOnly = CapturedPhoto(processed: nil, raw: shot.raw, motionPeak: shot.motionPeak)
                rawOnly.photoName = shot.photoName
                forCamera.append(rawOnly)
            }
        }
        CaptureDiagnostics.mark("transfer: \(shots.count) photo(s): \(queued) queued for the remote, \(forCamera.count) saved on the camera phone (\(settings.summary))")
        return forCamera
    }

    enum VideoRoute: Equatable {
        /// Save on the camera phone as before (not sent, or queueing failed).
        case cameraOnly
        /// Queued; the camera phone keeps no copy in its Photos.
        case remoteOnly
        /// A copy queued; also saved on the camera phone.
        case both
    }

    /// Videos: queue (moving the file for Remote, a copy for Both) when video is sent.
    static func video(_ url: URL) -> VideoRoute {
        let settings = TransferSettings.load()
        guard settings.sendsToRemote(.video) else { return .cameraOnly }
        // Queue a copy first in both cases, so a failure leaves the original to save here.
        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent("DigiScope-transfer-\(UUID().uuidString).\(url.pathExtension)")
        do {
            try FileManager.default.copyItem(at: url, to: copy)
            try TransferQueue.shared.enqueue(kind: .video, files: [("video", .file(copy))])
        } catch {
            try? FileManager.default.removeItem(at: copy)
            CaptureDiagnostics.mark("transfer: video could not be queued for the remote (\(error.localizedDescription)); saved on the camera phone instead")
            PhotoTransferService.shared.report(problem: "A video could not be queued for the remote, so it was saved on the camera phone")
            return .cameraOnly
        }
        if settings.savesOnCamera {
            CaptureDiagnostics.mark("transfer: video queued for the remote and saved on the camera phone")
            return .both
        }
        try? FileManager.default.removeItem(at: url)
        CaptureDiagnostics.mark("transfer: video queued for the remote; not saved on the camera phone (\(settings.summary))")
        return .remoteOnly
    }

    /// The file extension for image data, read from the data itself ("heic" when unknown).
    static func fileExtension(_ data: Data) -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let typeID = CGImageSourceGetType(source),
              let type = UTType(typeID as String)
        else { return "heic" }
        return type.preferredFilenameExtension ?? "heic"
    }
}
