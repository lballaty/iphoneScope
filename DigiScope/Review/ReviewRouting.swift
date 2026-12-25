//
// File: DigiScope/Review/ReviewRouting.swift
// Description: Where the review module opens, and the "a photo just taken must already be there" timing.
//              Pure logic (Foundation + ImageIO), tested on a Mac: Tools/ReviewMeasurements/ReviewRoutingCheck.
//              Operator rules (Design/Development-Plan.md, Build 6, 2026-12-14): review runs on the device or
//              devices "Save photos on" saves to (Camera phone, Remote, or Both); the photo icon next to the
//              shutter opens it there and is hidden where review is not allowed. Lead proposals, not yet
//              confirmed by the operator, each behind one switch here: the remote keeps its quick sharpness
//              check in every mode (`remoteKeepsQuickCheck`), and a photo still in transfer shows as
//              "arriving" on the remote (`remoteShowsArriving`).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02)
// Created: 2026-12-15
//

import Foundation
import ImageIO

enum ReviewRouting {
    enum Device: String { case cameraPhone = "camera phone", remote = "remote", mac = "Mac" }

    /// What the photo icon next to the shutter does.
    enum IconAction: Equatable {
        /// No icon (the slot stays empty, so the shutter row keeps its layout).
        case hidden
        /// Today's quick sharpness check of the last photo (remote only).
        case quickCheck
        /// The review module; on the remote it also offers the quick check when `remoteKeepsQuickCheck`.
        case module
    }

    /// Lead proposal (2026-12-14), not yet confirmed: the remote's quick check stays in every mode.
    /// Set to false to make the remote's icon follow the review rule alone.
    static let remoteKeepsQuickCheck = true
    /// Lead proposal (2026-12-14), not yet confirmed: photos still in transfer show as "arriving" on the remote.
    static let remoteShowsArriving = true

    /// Review is allowed where photos are saved. The Mac (Catalyst) only reviews, so it is always allowed.
    static func reviewAllowed(on device: Device, savesOnCamera: Bool, savesOnRemote: Bool) -> Bool {
        switch device {
        case .cameraPhone: return savesOnCamera
        case .remote: return savesOnRemote
        case .mac: return true
        }
    }

    /// The icon's action. `hasLastPhoto`: the remote has received a last-photo preview this session.
    static func iconAction(on device: Device, savesOnCamera: Bool, savesOnRemote: Bool, hasLastPhoto: Bool) -> IconAction {
        if reviewAllowed(on: device, savesOnCamera: savesOnCamera, savesOnRemote: savesOnRemote) { return .module }
        if device == .remote, remoteKeepsQuickCheck, hasLastPhoto { return .quickCheck }
        return .hidden
    }

    /// The module offers the quick check (a button in its toolbar) when opened on the remote with a last photo.
    static func moduleOffersQuickCheck(on device: Device, hasLastPhoto: Bool) -> Bool {
        device == .remote && remoteKeepsQuickCheck && hasLastPhoto
    }
}

/// "A photo just taken must already be there" (operator, 2026-12-14): the shutter-to-library time and the verdict.
enum JustTaken {
    /// How long a just-saved item may take to be found in the library before it counts as missing.
    static let limit: TimeInterval = 10

    enum Verdict: Equatable {
        case arrived
        case waiting
        case missing
    }

    static func verdict(found: Bool, elapsed: TimeInterval, limit: TimeInterval = JustTaken.limit) -> Verdict {
        if found { return .arrived }
        return elapsed >= limit ? .missing : .waiting
    }

    /// When the photo was taken, from its own EXIF (DateTimeOriginal + SubsecTimeOriginal + OffsetTimeOriginal).
    /// The remote receives the same file, so both devices measure from the same moment. Without an offset the
    /// device's time zone is used (the camera phone writes local time).
    static func shutterTime(of data: Data, timeZone: TimeZone = .current) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        if let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String, let zone = timeZoneFrom(offset) {
            formatter.timeZone = zone
        } else {
            formatter.timeZone = timeZone
        }
        guard var date = formatter.date(from: text) else { return nil }
        if let sub = exif[kCGImagePropertyExifSubsecTimeOriginal] as? String, !sub.isEmpty,
           let fraction = Double("0." + sub.filter(\.isNumber)) {
            date += fraction
        }
        return date
    }

    /// "+01:00" / "-05:30" -> time zone.
    static func timeZoneFrom(_ offset: String) -> TimeZone? {
        let s = offset.trimmingCharacters(in: .whitespaces)
        guard s.count == 6, let sign = s.first, sign == "+" || sign == "-" else { return nil }
        let parts = s.dropFirst().split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return TimeZone(secondsFromGMT: (sign == "-" ? -1 : 1) * (h * 3600 + m * 60))
    }

    /// The always-on arrival line (also checked by the regression).
    static func arrivedLine(ref: String, device: ReviewRouting.Device, shutter: Date?, saved: Date, found: Date) -> String {
        let fromShutter = shutter.map { String(format: "%.2f s after the shutter", found.timeIntervalSince($0)) } ?? "shutter time unknown"
        return "just-taken: \(ref) in Photos on the \(device.rawValue), \(fromShutter), \(String(format: "%.2f", found.timeIntervalSince(saved))) s after saving"
    }

    /// The warning in the transfer status, naming the device missing the photo (the camera phone's status is
    /// also shown on the remote, so "this device" would be wrong there).
    static let warningPrefix = "A photo just taken isn't in Photos"
    static func warning(_ device: ReviewRouting.Device) -> String {
        "\(warningPrefix) on the \(device.rawValue). Review there would not show it."
    }

    /// The strip line below the photo (PhotoTransferService.stripLine; Build 5 95e4534 moved the status there
    /// so the photo never moves). At most 30 characters, like the strip's longest line ("Storage low for waiting
    /// photos"); names the device missing the photo when the line is shown on the other one. Nil: not ours.
    static func stripText(_ problem: String, shownOnRemote: Bool) -> LocalizedStringResource? {
        guard let device = missingDevice(problem) else { return nil }
        let missingOnRemote = device == .remote
        if missingOnRemote == shownOnRemote { return "Last photo not in Photos" }
        return missingOnRemote ? "Not in the remote's Photos" : "Not in camera phone's Photos"
    }

    /// The device a just-taken warning (`warning`, English on the link) is about; nil for another problem.
    static func missingDevice(_ problem: String) -> ReviewRouting.Device? {
        guard problem.hasPrefix(warningPrefix) else { return nil }
        return problem.contains("on the \(ReviewRouting.Device.remote.rawValue).") ? .remote : .cameraPhone
    }

    static func missingLine(ref: String, device: ReviewRouting.Device, shutter: Date?, saved: Date, now: Date) -> String {
        let fromShutter = shutter.map { String(format: "%.1f s after the shutter", now.timeIntervalSince($0)) } ?? "shutter time unknown"
        return "just-taken: \(ref) NOT in Photos on the \(device.rawValue) \(String(format: "%.1f", now.timeIntervalSince(saved))) s after saving (\(fromShutter)); review would not show it"
    }
}
