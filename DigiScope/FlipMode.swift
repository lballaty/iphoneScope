//
// File: DigiScope/FlipMode.swift
// Description: The flipped picture for star diagonals and refractors (plan E13, Design/Flipped-Preview.md; operator
//              2026-12-27 chose "flip where the picture leaves the camera" so everything agrees). Four modes: Off,
//              Mirror (left–right), Upside down (top–bottom) and Turned round (180°). The flip is applied once at each
//              place the picture leaves the camera, never per feature:
//              - the live preview: a transform on its view (no pixel cost); taps go through the transform, so the
//                camera's own point conversion stays right;
//              - the live frames (analysis, remote, Lucky, video): the video data output connection's own mirroring
//                and rotation (done by the camera pipeline, not by the app);
//              - photos: the EXIF orientation is composed with the flip (no re-encoding, no pixel cost).
//              Everything that reads the live frames (ring, peaking, loupe, drift arrow, tips, remote picture) then
//              sees the flipped picture with no change. What does change: a picture point to a camera point
//              (LoupeArea.devicePoint) un-flips first, and the eyepiece hint's turn direction is chosen on the
//              unflipped picture (the turn moves the real image, measured on the operator's adapter).
//              Pure functions here; checked by Tools/FlipMode/FlipModeCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
// Created: 2026-12-27
//

import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import os

enum FlipMode: String, CaseIterable, Sendable {
    case off, mirror, upsideDown, turnedRound

    static let key = "flipMode"
    /// Posted (main) when the mode changes, so the preview view re-applies its transform.
    static let changed = Notification.Name("justScopeFlipModeChanged")

    private static let lock = OSAllocatedUnfairLock<FlipMode>(initialState: Self.stored)

    /// The phone's mode, read from any thread (frames, taps, photo writer).
    static var current: FlipMode {
        get { lock.withLock { $0 } }
        set { lock.withLock { $0 = newValue } }
    }

    static var stored: FlipMode {
        UserDefaults.standard.string(forKey: key).flatMap(FlipMode.init(rawValue:)) ?? .off
    }

    /// The menu choice's value (HoldMenuItem.choice works on Int).
    var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    static func at(_ index: Int) -> FlipMode { allCases.indices.contains(index) ? allCases[index] : .off }

    /// What the menu shows, in the phone's language.
    var shownName: String {
        switch self {
        case .off: return String(localized: "Off", comment: "Flip picture choice: the picture as the camera sees it")
        case .mirror: return String(localized: "Mirror (left–right)", comment: "Flip picture choice: swap left and right, as a star diagonal shows")
        case .upsideDown: return String(localized: "Upside down", comment: "Flip picture choice: swap top and bottom")
        case .turnedRound: return String(localized: "Turned round", comment: "Flip picture choice: turn the picture half a turn, as a refractor without a diagonal shows")
        }
    }

    /// For the log (English, fixed).
    var logName: String { rawValue }

    /// Whether the mode swaps the picture's left and right / top and bottom.
    var swapsLeftRight: Bool { self == .mirror || self == .turnedRound }
    var swapsTopBottom: Bool { self == .upsideDown || self == .turnedRound }

    // MARK: Points (portrait picture, 0...1, origin top-left)

    /// A point on the shown (flipped) picture to the same point on the camera's own picture. The flips are their own
    /// inverse, so the same function maps either way.
    func unflipped(_ p: CGPoint) -> CGPoint {
        CGPoint(x: swapsLeftRight ? 1 - p.x : p.x, y: swapsTopBottom ? 1 - p.y : p.y)
    }

    func flipped(_ p: CGPoint) -> CGPoint { unflipped(p) }

    /// A direction on the camera's own picture (dx right, dy down) as shown.
    func shownDirection(dx: Double, dy: Double) -> (dx: Double, dy: Double) {
        (swapsLeftRight ? -dx : dx, swapsTopBottom ? -dy : dy)
    }

    // MARK: Images

    /// An upright picture (as decoded, Core Image y-up coordinates) with this flip applied, in place over its own extent.
    /// The flips are their own inverse, so the same call undoes it. Used for dark frames, which must be kept in the
    /// camera's own orientation (hot pixels sit on the sensor, not on the shown picture): review E13 2026-12-27.
    /// Cost: a transform on the image description, no pixel work until it is rendered with the stack.
    func applied(to image: CIImage) -> CIImage {
        guard self != .off else { return image }
        let e = image.extent
        let sx: CGFloat = swapsLeftRight ? -1 : 1, sy: CGFloat = swapsTopBottom ? -1 : 1
        // Scale about the extent's centre: x' = sx·(x − cx) + cx, so the image stays over the same rectangle.
        let t = CGAffineTransform(translationX: e.midX, y: e.midY).scaledBy(x: sx, y: sy).translatedBy(x: -e.midX, y: -e.midY)
        return image.transformed(by: t).cropped(to: e)
    }

    // MARK: Where the flip is applied

    /// The preview view's scale (x, y): -1 flips that axis.
    var previewScale: (x: CGFloat, y: CGFloat) { (swapsLeftRight ? -1 : 1, swapsTopBottom ? -1 : 1) }

    /// The video data output connection. Its frames are the sensor's landscape picture, shown turned a quarter turn
    /// clockwise. A flip F of the portrait picture is G = R⁻¹ F R on the landscape frame (R: the quarter turn):
    /// Mirror (portrait left–right) = the frame's top–bottom = mirrored + 180°; Upside down = the frame's left–right =
    /// mirrored; Turned round = 180°. With the connection at 0° (as the app uses it), "mirrored" is the frame's own
    /// left–right, so no rotate-then-mirror ambiguity arises.
    var frameConnection: (mirrored: Bool, rotation: CGFloat) {
        switch self {
        case .off: return (false, 0)
        case .mirror: return (true, 180)
        case .upsideDown: return (true, 0)
        case .turnedRound: return (false, 180)
        }
    }

    // MARK: Photos

    /// The flip to compose into a photo taken at this horizon-level capture angle (degrees, as
    /// AVCaptureDevice.RotationCoordinator gives it: 90 portrait, 270 portrait upside down, 0 and 180 landscape), so the
    /// photo matches the live frames, Lucky and the preview. The live frames are flipped on the sensor's picture as the
    /// portrait preview shows it; a photo is flipped in its own upright space. Held landscape, the photo's left–right
    /// is the portrait picture's top–bottom, so Mirror and Upside down trade places (review E13 2026-12-27: landscape
    /// photos came out turned 180° against Lucky and the preview). Turned round is the same either way.
    func forPhoto(captureAngle: CGFloat) -> FlipMode {
        let quarter = ((Int(captureAngle.rounded()) % 360) + 360) % 360
        guard quarter == 0 || quarter == 180 else { return self }
        switch self {
        case .mirror: return .upsideDown
        case .upsideDown: return .mirror
        default: return self
        }
    }

    /// The photo's EXIF orientation with the flip composed after it: the file's pixels are untouched, and every
    /// viewer shows the flipped picture.
    func composed(_ orientation: CGImagePropertyOrientation) -> CGImagePropertyOrientation {
        guard self != .off else { return orientation }
        let f = Self.matrix(swapsLeftRight ? -1 : 1, 0, 0, swapsTopBottom ? -1 : 1)
        let m = Self.matrix(of: orientation)
        let product = Self.multiply(f, m)
        return Self.orientations.first { Self.matrix(of: $0) == product } ?? orientation
    }

    /// Each EXIF orientation as the 2×2 matrix that turns the stored pixels into the shown picture (x right, y down).
    private struct M: Equatable { let a, b, c, d: Int }
    private static func matrix(_ a: Int, _ b: Int, _ c: Int, _ d: Int) -> M { M(a: a, b: b, c: c, d: d) }
    private static func multiply(_ l: M, _ r: M) -> M {
        M(a: l.a * r.a + l.b * r.c, b: l.a * r.b + l.b * r.d, c: l.c * r.a + l.d * r.c, d: l.c * r.b + l.d * r.d)
    }
    private static let orientations: [CGImagePropertyOrientation] =
        [.up, .upMirrored, .down, .downMirrored, .leftMirrored, .right, .rightMirrored, .left]
    private static func matrix(of o: CGImagePropertyOrientation) -> M {
        switch o {
        case .up: return matrix(1, 0, 0, 1)
        case .upMirrored: return matrix(-1, 0, 0, 1)
        case .down: return matrix(-1, 0, 0, -1)
        case .downMirrored: return matrix(1, 0, 0, -1)
        case .leftMirrored: return matrix(0, 1, 1, 0)       // 5: transpose
        case .right: return matrix(0, -1, 1, 0)             // 6: a quarter turn clockwise
        case .rightMirrored: return matrix(0, -1, -1, 0)    // 7: transverse
        case .left: return matrix(0, 1, -1, 0)              // 8: a quarter turn anticlockwise
        }
    }

    // MARK: Eyepiece hint

    /// The hint names the side of the black edge as shown; the turn that fixes it is chosen on the camera's own
    /// picture, because turning the phone moves the real image (clockwise moves it right on the unflipped picture,
    /// measured 2026-12-25). Mirror and Turned round swap left and right, so the turn swaps too.
    func physicalSide(ofShown side: EyepieceRing.Side) -> EyepieceRing.Side {
        switch side {
        case .blackLeft: return swapsLeftRight ? .blackRight : .blackLeft
        case .blackRight: return swapsLeftRight ? .blackLeft : .blackRight
        case .blackTop: return swapsTopBottom ? .blackBottom : .blackTop
        case .blackBottom: return swapsTopBottom ? .blackTop : .blackBottom
        }
    }

    /// The ring hint in English as the screen shows it (ControlPanel.ringHint's rule), for the log: the side named as
    /// shown, the turn chosen on the camera's own picture. Review E13 2026-12-27: the log gave the unflipped turn.
    func ringHintEnglish(_ s: EyepieceRing.Side) -> String {
        switch s {
        case .blackLeft, .blackRight:
            let clockwise = physicalSide(ofShown: s) == .blackRight
            return "Black on the \(s == .blackLeft ? "left" : "right"): turn the phone a little \(clockwise ? "clockwise" : "anticlockwise")"
        case .blackTop, .blackBottom: return EyepieceRing.hintEnglish(s)
        }
    }
}
