//
// File: DigiScope/AspectMaskView.swift
// Description: The photos' aspect-ratio mask over the live picture (Design/Aspect-Ratio.md): the part a photo leaves out
//              is shaded with the theme's Background (the colour of the margins round the picture) and the part it keeps
//              is outlined, so the picture itself keeps its size. Drawn over the picture's own rectangle on the camera
//              phone (CameraScreen) and on the remotes (RemotePreview), from the same crop (RemoteState.aspectCrop).
//              Takes no touches. Logs each mask it shows once per change (where, and the rectangle), so a device log
//              tells which mask each screen drew.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio)
// Created: 2026-12-30
//

import SwiftUI

struct AspectMaskOverlay: View {
    /// The part kept: [x, y, width, height] of the picture (0...1, origin top left); nil or unusable: nothing drawn.
    let crop: [Double]?
    /// The picture's rectangle in this view, and which screen draws it ("camera phone", "remote"), for the log line.
    let pictureRect: CGRect
    let phone: String

    /// The last mask logged per screen (main): one line per change, not per redraw.
    @MainActor private static var logged: [String: String] = [:]

    var body: some View {
        if let c = AspectCrop.received(crop), pictureRect.width > 0, pictureRect.height > 0 {
            let kept = CGRect(x: pictureRect.minX + c.x * pictureRect.width, y: pictureRect.minY + c.y * pictureRect.height,
                              width: c.width * pictureRect.width, height: c.height * pictureRect.height)
            ZStack {
                Path { p in
                    p.addRect(pictureRect)
                    p.addRect(kept)
                }
                .fill(.themeBackground.opacity(0.6), style: FillStyle(eoFill: true))
                Path { p in p.addRect(kept) }
                    .stroke(.themeText.opacity(0.6), lineWidth: 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { Self.note(crop, phone: phone) }
            .onChange(of: crop ?? []) { _, _ in Self.note(crop, phone: phone) }
        }
    }

    @MainActor private static func note(_ crop: [Double]?, phone: String) {
        let key = crop.map { $0.map { String(format: "%.4f", $0) }.joined(separator: ",") } ?? "none"
        guard logged[phone] != key else { return }
        logged[phone] = key
        CaptureDiagnostics.mark("aspect ratio: mask on the \(phone)'s live picture, kept part \(key) of the picture [ASPECT_RATIO]")
    }
}
