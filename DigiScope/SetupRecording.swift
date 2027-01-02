//
// File: DigiScope/SetupRecording.swift
// Description: Puts the setup record (SetupRecord) into every saved photo and video: builds it from the camera
//              phone's state when an item is saved (framing, configuration, mode, what fired it, camera,
//              picture adjustments, steadiness, phone state, app version) and stamps it on the photo bytes in one
//              place, before they are handed to saving, so every save path (this phone, or the remote) carries
//              the same file. Off when "Record setup in photos" is off. A failure never blocks saving: the item
//              is saved without a record, the reason is logged and shown once. Design/Setup-Metadata-In-Photos.md.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
// Last Updated: 2026-12-13 by Claude Opus 5.5 (iphonescope worker-d03fd7): also stamps the location detail (CaptureGeo), on its own setting
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): stampCombined for the
//               Build 5 Astro results (Lucky, long stack, star trails), with a read-back self-check
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): the Scope / No scope mode and the lens in the record (E23)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): photos cropped to the aspect ratio before the record is written; ratio and rectangle in it
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): the metering choice and its correction in the record
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): the out-of-focus check in the record
//

import AVFoundation
import UIKit

extension CameraModel {
    /// The record for one saved item (main). `shot` gives that photo's own shutter time and movement.
    func setupRecord(mode: SetupRecord.Mode, shot: CapturedPhoto? = nil, framesTaken: Int? = nil,
                     framesUsed: Int? = nil, keptIndex: Int? = nil, keptCount: Int? = nil,
                     trigger: SetupTrigger? = nil) -> SetupRecord {
        var r = SetupRecord()
        let info = Bundle.main.infoDictionary
        r.appVersion = info?["CFBundleShortVersionString"] as? String ?? ""
        r.appBuild = info?["CFBundleVersion"] as? String ?? ""
        let s = setupsState
        r.framingName = s.selectedFraming
        if let framing = s.currentFraming {
            r.framingFields = framing.fields.indices.compactMap { i in
                let value = framing.fields[i].trimmingCharacters(in: .whitespaces)
                guard !value.isEmpty else { return nil }
                let label = i < s.fieldLabels.count ? s.fieldLabels[i] : SetupLibrary.defaultLabels[i]
                return "\(label): \(value)"
            }
        }
        r.configurationName = s.selectedConfiguration
        r.configurationChanged = s.configurationChanged
        r.configurationChanges = s.changedItems
        r.mode = mode
        r.framesTaken = framesTaken
        r.framesUsed = framesUsed
        r.keptIndex = keptIndex
        r.keptCount = keptCount
        r.apply(trigger ?? pendingTrigger)
        r.focusMode = isFocusLocked ? "locked" : "auto"
        r.lensPosition = Double(lensPosition)
        r.exposureMode = isManualExposure ? "manual" : isExposureLocked ? "locked" : "auto"
        r.exposureSeconds = exposureDuration
        r.iso = Double(iso)
        r.exposureBiasEV = isManualExposure ? nil : Double(exposureBias)
        r.whiteBalanceMode = whiteBalance.rawValue.lowercased()
        if whiteBalance != .auto {
            r.temperatureK = Double(temperature)
            r.tint = Double(tint)
        }
        r.zoom = Double(zoom)
        // E23: the mode and the lens streaming at the press.
        r.scopeMode = scopeMode.recordName
        r.lens = activeLens.recordName
        // Build 13 (Design/Metering.md): the metering choice and the app's correction at the press, in auto exposure.
        if !isManualExposure {
            r.metering = metering.recordName
            r.meteringCorrectionEV = (Double(meterBias) * 100).rounded() / 100
        }
        r.raw = false
        if mode == .video { r.videoStabilization = stabilizeVideo }
        r.pictureHaze = picture.haze.rawValue
        r.pictureDetail = Double(picture.detail)
        r.pictureContrast = Double(picture.contrast)
        r.pictureShadows = Double(picture.shadows)
        r.pictureHighlights = Double(picture.highlights)
        r.shakeLevel = shake
        // The out-of-focus check at the save (FocusWarningCamera.swift): Review marks a photo recorded "Out of focus".
        recordFocusCheck(&r)
        if let shot { r = r.forShot(shot, keptIndex: keptIndex, keptCount: keptCount) }
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: r.thermalState = "nominal"
        case .fair: r.thermalState = "fair"
        case .serious: r.thermalState = "serious"
        case .critical: r.thermalState = "critical"
        @unknown default: r.thermalState = "unknown"
        }
        r.batteryPercent = batteryPercent
        let state = UIDevice.current.batteryState
        r.charging = state == .unknown ? nil : (state == .charging || state == .full)
        return r
    }

    /// Stamps each photo with its setup record (if "Record setup in photos" is on: `records` is then one per
    /// photo, else empty) and its location detail (the photo's own CaptureGeo, if "Record location and
    /// direction" is on), in one lossless rewrite (any queue). Returns the photos (unchanged where stamping
    /// failed) and one problem line per failure. RAW files are not stamped (ImageIO cannot write DNG, and the
    /// RAW is kept exactly as the camera made it): their records are in the processed photo saved with them,
    /// and the Photos item's location is set for both.
    /// `crop`: the photos' aspect ratio as at the press (AspectRatioCapture.swift): each processed photo not yet cropped
    /// is cropped here, before its record is written, and the record gets the ratio and the rectangle. RAW stays whole.
    static func stampSetup(_ shots: [CapturedPhoto], records: [SetupRecord], crop: AspectCrop? = nil) -> (shots: [CapturedPhoto], problems: [String]) {
        var out = cropForAspect(shots, crop: crop)
        var problems: [String] = []
        let settings = TransferSettings.load()
        for i in out.indices {
            var record = i < records.count ? records[i] : nil
            if let applied = out[i].aspectApplied {
                record?.aspectRatio = applied.ratio
                record?.cropRect = applied.rect
                record?.cropSource = applied.source
            }
            // Each item's name is decided here, once, and written into its caption and record, so the camera phone
            // and the remote (which reads it back from the photo) save it under the same name (2026-12-17).
            // Without a record ("Record setup in photos" off) the mode comes from the camera's shooting mode.
            if out[i].photoName == nil { out[i].photoName = PhotoNaming.next(mode: record?.mode.rawValue ?? PhotoNaming.cameraMode, settings: settings) }
            record?.sessionName = settings.sessionName.isEmpty ? nil : settings.sessionName
            record?.photoName = out[i].photoName
            let geoFields = out[i].geo?.fields ?? []
            guard record != nil || !geoFields.isEmpty, let data = out[i].processed else { continue }
            let started = CACurrentMediaTime()
            let result = CaptureStamp.stamped(data, setup: record, geo: out[i].geo)
            if let stamped = result.data {
                out[i].processed = stamped
                let gps = CaptureStamp.readGPS(from: stamped) != nil
                let setupText = record.map { r in
                    String(format: "setup recorded: %d fields, caption %d chars", r.fields.count, r.caption.count) } ?? "setup record off"
                CaptureDiagnostics.mark(String(format: "%@; location detail %d fields, EXIF GPS %@, %@ -> %@ bytes, %.0f ms%@%@",
                                               setupText, geoFields.count, gps ? "present" : "absent",
                                               "\(data.count)", "\(stamped.count)", (CACurrentMediaTime() - started) * 1000,
                                               out[i].raw != nil ? ", RAW not stamped (records in this photo)" : "",
                                               record.map { " | " + $0.caption(name: CaptureDiagnostics.userText) } ?? ""))
            } else {
                let reason = result.problem ?? "unknown"
                problems.append(reason)
                CaptureDiagnostics.mark("setup/location NOT recorded (photo saved without them): \(reason)")
            }
        }
        return (out, problems)
    }

    /// Build 5 Astro results (Lucky, long stack, star trails): one combined photo, stamped like every other
    /// photo with its setup record (`record`, nil when "Record setup in photos" is off) and location (`geo`, nil
    /// when "Record location and direction" is off), off the main thread. Reads the record back and logs a
    /// SELF-CHECK line ("<label> SELF-CHECK PASS: setup record in the photo (mode …)"). Returns the photo to save
    /// (unstamped if stamping failed, never lost) and the problem to show, if any.
    func stampCombined(_ data: Data, record: SetupRecord?, geo: CaptureGeo?, label: String,
                       crop: AspectCrop? = nil) async -> (photo: CapturedPhoto, problem: String?) {
        var photo = CapturedPhoto(processed: data, raw: nil)
        photo.geo = geo
        let records = record.map { [$0] } ?? []
        let stamped = await Task.detached(priority: .userInitiated) { Self.stampSetup([photo], records: records, crop: crop) }.value
        let out = stamped.shots[0]
        if let record, let bytes = out.processed, stamped.problems.isEmpty {
            let back = SetupRecord.readFields(from: bytes).fields
            let ok = back["mode"] == record.mode.rawValue && back["framesUsed"] == record.framesUsed.map { "\($0)" }
            CaptureDiagnostics.mark("\(label) SELF-CHECK \(ok ? "PASS" : "FAIL"): setup record in the photo (mode \(back["mode"] ?? "missing"), frames used \(back["framesUsed"] ?? "missing"))",
                                    level: ok ? .info : .error)
        } else if record == nil {
            CaptureDiagnostics.mark("\(label): setup record off (Record setup in photos)")
        }
        return (out, stamped.problems.first)
    }
}

extension SetupRecord {
    /// This record with one photo's own details (any queue): its shutter time (if the camera reported
    /// one), RAW, its movement during the capture, and its place among the kept photos. The rest stays as
    /// it was when the shot was taken.
    func forShot(_ shot: CapturedPhoto, keptIndex: Int?, keptCount: Int?) -> SetupRecord {
        var r = self
        if shot.exposureSeconds > 0 { r.exposureSeconds = shot.exposureSeconds }
        r.raw = shot.raw != nil
        r.sensorPeakRadPerSec = shot.motionPeak
        r.pictureSpeedPhotoPxPerSec = shot.pictureSpeed.map(Double.init)
        r.shimmerPhotoPx = shot.shimmer.map(Double.init)
        r.keptIndex = keptIndex
        r.keptCount = keptCount
        return r
    }
}
