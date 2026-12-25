//
// File: DigiScope/CaptureGeoSelfCheck.swift
// Description: Diagnostics-only check of "Record location and direction" (CaptureGeo) on a simulator or phone,
//              through the app's own paths: the setting turned on through the Setups action, the live snapshot
//              (Core Location + motion), a live-frame photo (FrameSaving.photo), the stamp before saving
//              (stampSetup, with the setup record on), EXIF GPS read back, a timelapse video with the QuickTime
//              location read back, and optionally both saved to Photos with the item's location. Launch:
//                -diagCapture YES -diagGeoCheck fix|denied|nofix [-diagGeoCheckSave YES]
//              fix: a position is expected (simulator: `simctl location set`); denied: permission revoked, no
//              position but the photo still saves; nofix: allowed but no position yet. The user's setting is put
//              back and saved before the verdict line, so ending the app on the verdict leaves nothing changed. Results are "geo check:" marks (PASS / FAIL); the files are kept in
//              Documents/Diagnostics/geo-check for exiftool on the Mac. Coordinates are never logged: the check
//              compares them with -diagGeoExpect "lat,lon" when given, and logs only the difference in metres.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-13-worker-d03fd7-02)
// Created: 2026-12-13
//

import AVFoundation
import CoreImage
import CoreVideo
import Foundation
import ImageIO

extension CameraModel {
    static var geoCheckPhase: String? {
        CaptureDiagnostics.isEnabled ? UserDefaults.standard.string(forKey: "diagGeoCheck") : nil
    }

    /// Runs the check once the camera (or the simulator's stand-in) has started (main).
    func geoCheckAfterStart() {
        guard let phase = Self.geoCheckPhase else { return }
        Task { @MainActor in await self.runGeoCheck(phase: phase) }
    }

    @MainActor
    private func runGeoCheck(phase: String) async {
        var failures = 0
        func check(_ ok: Bool, _ what: String) {
            CaptureDiagnostics.mark("geo check: \(ok ? "PASS" : "FAIL") \(what)", level: ok ? .info : .error)
            if !ok { failures += 1 }
        }
        CaptureDiagnostics.mark("geo check: start (\(phase))")
        let wasOn = recordLocation
        let wasSetup = recordSetupInPhotos
        // The user's setting is put back before the verdict is written: whoever runs the check may end the app
        // as soon as it reads the verdict (simulator run 2026-12-13: left on, failing the next "off by default").
        func putBack() {
            if recordLocation != wasOn { handleSetup(.setRecordLocation(wasOn)) }
            recordSetupInPhotos = wasSetup
            UserDefaults.standard.synchronize()
        }
        defer { putBack() }

        // Off: nothing is snapshotted, whatever the permission.
        if recordLocation { handleSetup(.setRecordLocation(false)) }
        check(captureGeo.snapshot() == nil, "setting off: no snapshot")
        var off = CapturedPhoto(processed: Self.geoCheckPhoto(geo: nil), raw: nil)
        off.geo = nil
        let offStamp = Self.stampSetup([off], records: [])
        check(offStamp.shots[0].processed == off.processed && CaptureStamp.readGPS(from: off.processed ?? Data()) == nil,
              "setting off and setup record off: photo bytes untouched, no GPS")

        // On, through the same action the Setups sheet sends.
        handleSetup(.setRecordLocation(true))
        check(UserDefaults.standard.object(forKey: CaptureGeo.settingKey) as? Bool == true, "setting saved on its own key")
        var geo: CaptureGeo?
        let deadline = Date().addingTimeInterval(phase == "fix" ? 20 : 4)
        repeat {
            try? await Task.sleep(nanoseconds: 250_000_000)
            geo = captureGeo.snapshot()
        } while geo?.position == nil && Date() < deadline
        CaptureDiagnostics.mark("geo check: permission \(CaptureGeoSource.name(captureGeo.authorization)), snapshot: \(geo?.logText ?? "nil"), status \"\(captureGeo.statusText)\"")
        check(geo != nil, "setting on: a snapshot is taken")
        switch phase {
        case "fix":
            check(geo?.position != nil, "a position is recorded")
            if let p = geo?.position, let expect = UserDefaults.standard.string(forKey: "diagGeoExpect") {
                let parts = expect.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                if parts.count == 2 {
                    let metres = Self.metres(p.latitude, p.longitude, parts[0], parts[1])
                    check(metres < 50, String(format: "position matches the expected place (%.1f m apart; coordinates not logged)", metres))
                }
            }
        case "denied":
            check(geo?.position == nil && (geo?.omitted.contains { $0.contains("not allowed") } ?? false), "no position, reason 'not allowed'")
            check(captureGeo.statusText.contains("not allowed"), "Setups status says location is not allowed")
        default:
            check(geo?.position == nil, "no position without a fix")
        }
        // The cached fix across permission changes, on this device's build (deterministic: a fresh cache; a real
        // revocation would end the app, as iOS does).
        let sequence = GeoPositionCache.checkSequence(fix: .init(latitude: 0.5, longitude: 0.5, horizontalAccuracyM: 5, time: Date()))
        check(sequence.isEmpty, "permission sequence (fix, revoked, late callback, allowed again, approximate): \(sequence.first ?? "all steps hold")")
        check(captureGeo.positions.currentPermission == CaptureGeoSource.permission(captureGeo.authorization, .fullAccuracy)
              || captureGeo.positions.currentPermission == .allowed(precise: false),
              "position cache follows the live permission (\(captureGeo.positions.currentPermission))")
        check(geo?.temperature == nil && (geo?.omitted.contains { $0.contains("temperature: no approved source") } ?? false),
              "outside temperature omitted (no approved source)")

        // A live-frame photo, stamped with the setup record and the location detail, as before saving.
        recordSetupInPhotos = true
        guard let frame = Self.geoCheckFrame(), var shot = FrameSaving.photo(frame, context: CIContext(), geo: geo) else {
            check(false, "live-frame photo made")
            return
        }
        let record = setupRecord(mode: .preCapture, shot: shot, framesTaken: 1, keptIndex: 1, keptCount: 1)
        let stamped = Self.stampSetup([shot], records: [record])
        check(stamped.problems.isEmpty, "stamp before saving: no problem (\(stamped.problems.first ?? "-"))")
        shot = stamped.shots[0]
        let data = shot.processed ?? Data()
        let gps = CaptureStamp.readGPS(from: data)
        let back = SetupRecord.readFields(from: data)
        if let p = geo?.position {
            let lat = (gps?[kCGImagePropertyGPSLatitude] as? NSNumber)?.doubleValue ?? .nan
            let lon = (gps?[kCGImagePropertyGPSLongitude] as? NSNumber)?.doubleValue ?? .nan
            let sLat = gps?[kCGImagePropertyGPSLatitudeRef] as? String == "S" ? -lat : lat
            let sLon = gps?[kCGImagePropertyGPSLongitudeRef] as? String == "W" ? -lon : lon
            check(Self.metres(sLat, sLon, p.latitude, p.longitude) < 0.5, "EXIF GPS read back equals the snapshot")
            check(back.fields["gpsHorizontalAccuracyM"] != nil && back.fields["gpsFixTime"] != nil, "accuracy and fix time in the DigiScope namespace")
        } else {
            check(gps?[kCGImagePropertyGPSLatitude] == nil, "no EXIF GPS position without a position")
        }
        check(back.caption?.hasPrefix("justScope") == true, "setup caption still recorded alongside")
        check(gps?[kCGImagePropertyGPSTrack] == nil && gps?[kCGImagePropertyGPSSpeed] == nil, "no travel course or speed in the photo")
        if geo?.aim == nil {
            check(geo?.omitted.contains { $0.hasPrefix("aim:") } ?? false, "no motion (simulator): aim left out with a reason")
        } else {
            check(back.fields["aimElevationDeg"] != nil, "aim elevation in the DigiScope namespace")
        }

        // Files for exiftool on the Mac.
        let dir = (FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory()))
            .appendingPathComponent("Diagnostics/geo-check", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let photoURL = dir.appendingPathComponent("photo-\(phase).heic")
        try? data.write(to: photoURL)

        // A two-frame timelapse with the QuickTime location, read back.
        let videoURL = dir.appendingPathComponent("timelapse-\(phase).mov")
        try? FileManager.default.removeItem(at: videoURL)
        do {
            let frameA = dir.appendingPathComponent("frame-a.heic"), frameB = dir.appendingPathComponent("frame-b.heic")
            try data.write(to: frameA); try data.write(to: frameB)
            let video = try TimelapseWriter.write(photos: [frameA, frameB], fps: 2, to: videoURL, context: CIContext(),
                                                  metadata: record.quickTimeMetadata + (geo?.quickTimeMetadata ?? []))
            try? FileManager.default.removeItem(at: frameA); try? FileManager.default.removeItem(at: frameB)
            let items = (try? await AVURLAsset(url: video.url).loadMetadata(for: .quickTimeMetadata)) ?? []
            var keys: [String: String] = [:]
            for item in items { if let k = item.key as? String { keys[k] = try? await item.load(.stringValue) } }
            let iso = keys[AVMetadataKey.quickTimeMetadataKeyLocationISO6709.rawValue]
            check(iso == geo?.iso6709, "video: QuickTime ISO 6709 location \(geo?.position == nil ? "absent" : "read back")")
            check(keys[AVMetadataKey.quickTimeMetadataKeyDescription.rawValue] == record.caption, "video: setup caption still there")
        } catch {
            check(false, "timelapse written: \(error.localizedDescription)")
        }

        if UserDefaults.standard.bool(forKey: "diagGeoCheckSave") {
            let photoError = await PhotoLibrary.save([shot], capture: "geo-check")
            check(photoError == nil, "photo saved to Photos\(geo?.position != nil ? " with its location" : "") (\(photoError ?? "ok"))")
            let copy = dir.appendingPathComponent("save-\(UUID().uuidString).mov")
            try? FileManager.default.copyItem(at: videoURL, to: copy)
            let videoError = await PhotoLibrary.saveVideo(copy, capture: "geo-check", geo: geo)
            check(videoError == nil, "video saved to Photos (\(videoError ?? "ok"))")
        }
        putBack()
        let saved = UserDefaults.standard.object(forKey: CaptureGeo.settingKey) as? Bool ?? false
        check(saved == wasOn && recordLocation == wasOn && captureGeo.isEnabled == wasOn,
              "setting put back as found (\(wasOn ? "on" : "off")) and saved, before the verdict")
        CaptureDiagnostics.mark("geo check: \(failures == 0 ? "ALL PASS" : "\(failures) FAILED") (\(phase))",
                                level: failures == 0 ? .info : .error)
    }

    /// Great-circle distance (m), for comparing without logging coordinates.
    static func metres(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6_371_000.0, d = Double.pi / 180
        let a = sin((lat2 - lat1) * d / 2) * sin((lat2 - lat1) * d / 2)
            + cos(lat1 * d) * cos(lat2 * d) * sin((lon2 - lon1) * d / 2) * sin((lon2 - lon1) * d / 2)
        return 2 * r * asin(min(1, sqrt(a)))
    }

    /// A small synthetic camera frame (landscape BGRA gradient) standing in for a live frame.
    static func geoCheckFrame() -> KeptFrame? {
        let w = 320, h = 240
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        if let base = CVPixelBufferGetBaseAddress(buffer) {
            let row = CVPixelBufferGetBytesPerRow(buffer)
            for y in 0..<h {
                let p = base.advanced(by: y * row).assumingMemoryBound(to: UInt8.self)
                for x in 0..<w { p[x * 4] = UInt8(x * 255 / w); p[x * 4 + 1] = UInt8(y * 255 / h); p[x * 4 + 2] = 128; p[x * 4 + 3] = 255 }
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        return KeptFrame(buffer: buffer, time: 0, exposure: 0.01, pictureSpeed: nil)
    }

    /// A plain HEIC photo with or without GPS (the "setting off" case).
    static func geoCheckPhoto(geo: CaptureGeo?) -> Data? {
        guard let frame = geoCheckFrame() else { return nil }
        return FrameSaving.photo(frame, context: CIContext(), geo: geo)?.processed
    }
}
