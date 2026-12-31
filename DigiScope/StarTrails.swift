//
// File: DigiScope/StarTrails.swift
// Description: Star trails (build 5): a Repeat option that lightens the run's photos together, so each pixel keeps the
//              brightest value it had (StarStack.RunningMax) and the stars draw their trails. Saved as one more photo
//              when the run ends; with Timelapse on, the timelapse shows the trail building (each timelapse frame is the
//              trail so far, 1920 px on the long side, instead of the single photo).
//              Runs on the timelapse queue (serial), so every frame is added and written before the timelapse is made.
//              Logged: on at the start, each photo added (or why not), the result. Self-check: the trail is at least as
//              bright as the brightest photo added (a lighten can only brighten).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-12
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): the trail so far shown as it builds up (the live composite,
//               LiveComposite.swift), rendered on this queue after each photo, at most once a second
//

import CoreImage
import Foundation
import ImageIO

/// One Repeat run's trail. Every method must be called on `queue` (the timelapse queue).
final class TrailBuilder: @unchecked Sendable {
    let queue: DispatchQueue
    private let context: CIContext
    private var trail: RunningMax?
    private var firstData: Data?
    private var brightestFrame = 0.0
    private(set) var added = 0
    /// Watch the trail build up (J18, LiveComposite.swift): called here after each photo is added, on the queue that
    /// owns the trail, with the photos added so far and the trail's picture (the caller renders it when due); and the
    /// run's preview session, kept for when the run ends (CoreImage-only here, so the Mac check builds this file alone).
    var onAdded: ((Int, CIImage) -> Void)?
    var liveComposite: AnyObject?

    init(queue: DispatchQueue, context: CIContext) {
        self.queue = queue
        self.context = context
    }

    /// Adds a saved photo; with `snapshot`, writes the trail so far there (a timelapse frame). Queue only.
    func add(_ data: Data, snapshot: URL?) {
        autoreleasepool {
            guard let image = PhotoTools.uprightImage(data) else {
                CaptureDiagnostics.mark("star trails: photo could not be read; not added", level: .warning)
                return
            }
            if trail == nil {
                trail = RunningMax(extent: image.extent)
                firstData = data
            }
            guard let trail, image.extent == trail.extent else {
                CaptureDiagnostics.mark("star trails: photo size differs from the first (phone turned?); not added", level: .warning)
                return
            }
            trail.add(image)
            added += 1
            brightestFrame = max(brightestFrame, Self.mean(image, context: context))
            if added % 10 == 1 { CaptureDiagnostics.mark("star trails: \(added) photo(s) added") }
            onAdded?(added, trail.image)
            if let snapshot {
                let e = trail.extent
                let scale = min(1, 1920 / max(e.width, e.height))
                let small = trail.image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                      let heic = context.heifRepresentation(of: small, format: .RGBA8, colorSpace: space) else {
                    CaptureDiagnostics.mark("star trails: timelapse frame \(added) could not be made", level: .warning)
                    return
                }
                do { try heic.write(to: snapshot) } catch {
                    CaptureDiagnostics.mark("star trails: timelapse frame \(added) not written: \(error.localizedDescription)", level: .warning)
                }
            }
        }
    }

    /// The trail as a photo (the first photo's file type and metadata), and the self-check. Queue only.
    func finish() -> Data? {
        guard let trail, let firstData, added > 0 else { return nil }
        return autoreleasepool {
            let e = trail.extent
            guard let cg = context.createCGImage(trail.image, from: e, format: .RGBAh,
                                                 colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)) else { return nil }
            let image = CIImage(cgImage: cg)
            let m = Self.mean(image, context: context)
            let ok = m >= brightestFrame - 0.002
            CaptureDiagnostics.mark(String(format: "star trails SELF-CHECK %@: trail %.4f at least as bright as the brightest photo %.4f (%d photos)",
                                           ok ? "PASS" : "FAIL", m, brightestFrame, added), level: ok ? .info : .error)
            return PhotoTools.encode(image, likeOriginal: firstData, context: context)
        }
    }

    private static func mean(_ image: CIImage, context: CIContext) -> Double {
        DarkFrames.measure(image.transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25)), context: context).mean
    }
}
