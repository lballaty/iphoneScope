//
// File: DigiScope/Review/JustTakenCheck.swift
// Description: "A photo just taken must already be there" (operator, 2026-12-14). After every save on the
//              device that reviews (the camera phone's own save, or the remote's save of a transferred photo),
//              the new Photos item is looked up by its identifier until found or for at most JustTaken.limit:
//              - found: always-on line "just-taken: … in Photos on the …, N s after the shutter, M s after saving";
//              - missing: an error line and a visible warning (the transfer status line, on both screens);
//              - not checkable (this device has add-only Photos access because review was never opened here):
//                an info line saying so.
//              Also counts photos still arriving on the remote ("arriving" in the review module), and bumps
//              `arrivals` so an open review module reloads when a new photo lands.
//              Diagnostics (with -diagCapture YES): -diagJustTakenSeed YES saves one synthetic photo through the
//              app's own save path 2 s after the camera screen opens; -diagJustTakenFakeMissing YES looks for an
//              identifier that does not exist, to exercise the warning; -diagReviewArriving N shows N photos as
//              arriving on the remote (no second device needed). Used by DigiScopeUITests/ReviewWiringTests.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02)
// Created: 2026-12-15
//

import CoreImage
import ImageIO
import Photos
import UIKit

@MainActor
final class JustTakenCheck: ObservableObject {
    static let shared = JustTakenCheck()

    /// Remote: transfer items whose files have started arriving and are not yet saved.
    @Published private(set) var arriving: Set<String> = []
    /// Bumped each time a just-saved photo is found in this device's library.
    @Published private(set) var arrivals = 0

    static let warning = "A photo just taken isn't in Photos on this device. Review would not show it."

    private init() {
        if CaptureDiagnostics.isEnabled {
            let n = UserDefaults.standard.integer(forKey: "diagReviewArriving")
            if n > 0 {
                arriving = Set((1...n).map { "test-arriving-\($0)" })
                CaptureDiagnostics.mark("review: test: \(n) photo(s) shown as arriving (-diagReviewArriving)")
            }
        }
    }

    /// Collects the new items' identifiers inside a Photos change block (which runs off the main thread).
    final class IDBox: @unchecked Sendable {
        private let lock = NSLock()
        private var ids: [String] = []
        func add(_ id: String?) { guard let id else { return }; lock.lock(); ids.append(id); lock.unlock() }
        var values: [String] { lock.lock(); defer { lock.unlock() }; return ids }
    }

    /// Call after a successful save. `photo`: the saved photo's bytes (for the shutter time), if at hand.
    nonisolated static func saved(ids: [String], photo: Data?, device: ReviewRouting.Device, capture: String?) {
        let savedAt = Date()
        let shutter = photo.flatMap { JustTaken.shutterTime(of: $0) }
        Task { @MainActor in await shared.check(ids: ids, shutter: shutter, saved: savedAt, device: device, capture: capture) }
    }

    private func check(ids: [String], shutter: Date?, saved: Date, device: ReviewRouting.Device, capture: String?) async {
        guard !ids.isEmpty else {
            CaptureDiagnostics.mark("just-taken: no Photos identifier after saving on the \(device.rawValue); cannot check", level: .warning, capture: capture)
            return
        }
        let access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard access == .authorized || access == .limited else {
            CaptureDiagnostics.mark("just-taken: \(ids.count) photo(s) saved on the \(device.rawValue), not checkable: Photos read access \(access == .notDetermined ? "not asked (review not opened here yet)" : "denied")", capture: capture)
            return
        }
        var wanted = ids
        if CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagJustTakenFakeMissing") {
            wanted = ids.map { _ in "00000000-0000-0000-0000-000000000000/L0/001" }
            CaptureDiagnostics.mark("just-taken: test: looking for an identifier that does not exist (-diagJustTakenFakeMissing)", capture: capture)
        }
        let ref = String(wanted[0].prefix(8)) + (wanted.count > 1 ? " +\(wanted.count - 1)" : "")
        while true {
            let found = PHAsset.fetchAssets(withLocalIdentifiers: wanted, options: nil).count == wanted.count
            let now = Date()
            switch JustTaken.verdict(found: found, elapsed: now.timeIntervalSince(saved)) {
            case .arrived:
                CaptureDiagnostics.mark(JustTaken.arrivedLine(ref: ref, device: device, shutter: shutter, saved: saved, found: now), capture: capture)
                arrivals += 1
                return
            case .missing:
                CaptureDiagnostics.mark(JustTaken.missingLine(ref: ref, device: device, shutter: shutter, saved: saved, now: now), level: .error, capture: capture)
                PhotoTransferService.shared.report(problem: Self.warning)
                return
            case .waiting:
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }

    // MARK: Remote: photos still arriving

    nonisolated static func noteArriving(_ id: String) {
        Task { @MainActor in
            guard ReviewRouting.remoteShowsArriving, !shared.arriving.contains(id) else { return }
            shared.arriving.insert(id)
            CaptureDiagnostics.mark("review: \(id.prefix(8)) arriving (\(shared.arriving.count) in transfer)")
        }
    }

    nonisolated static func noteDone(_ id: String, saved: Bool) {
        Task { @MainActor in
            guard shared.arriving.remove(id) != nil else { return }
            CaptureDiagnostics.mark("review: \(id.prefix(8)) \(saved ? "arrived" : "did not arrive (not saved)"), \(shared.arriving.count) still in transfer",
                                    level: saved ? nil : .warning)
        }
    }

    // MARK: Diagnostics: a seeded save

    /// -diagJustTakenSeed YES: one synthetic photo through PhotoLibrary.save, 2 s after the camera screen opens.
    static func seedIfRequested() {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagJustTakenSeed") else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let data = seedPhoto() else {
                CaptureDiagnostics.mark("just-taken: test: seed photo could not be made", level: .error)
                return
            }
            let capture = CaptureDiagnostics.beginCapture("seed", detail: "-diagJustTakenSeed, \(data.count) bytes")
            let result = await PhotoLibrary.save([CapturedPhoto(processed: data)], capture: capture)
            CaptureDiagnostics.endCapture(capture, outcome: result ?? "saved", level: result == nil ? .info : .error)
        }
    }

    /// A small JPEG with an EXIF capture time of now (with subseconds and offset), like the camera's.
    private static func seedPhoto() -> Data? {
        let rect = CGRect(x: 0, y: 0, width: 1200, height: 900)
        let image = CIFilter(name: "CICheckerboardGenerator", parameters: ["inputWidth": 40])!.outputImage!.cropped(to: rect)
        guard let cg = CIContext().createCGImage(image, from: rect) else { return nil }
        let now = Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        let seconds = TimeZone.current.secondsFromGMT(for: now)
        let offset = String(format: "%@%02d:%02d", seconds < 0 ? "-" : "+", abs(seconds) / 3600, abs(seconds) % 3600 / 60)
        let sub = String(format: "%03d", Int(now.timeIntervalSince1970.truncatingRemainder(dividingBy: 1) * 1000))
        let exif: [CFString: Any] = [kCGImagePropertyExifDateTimeOriginal: f.string(from: now),
                                     kCGImagePropertyExifSubsecTimeOriginal: sub,
                                     kCGImagePropertyExifOffsetTimeOriginal: offset]
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, [kCGImagePropertyExifDictionary: exif] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}
