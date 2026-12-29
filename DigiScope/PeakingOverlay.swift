//
// File: DigiScope/PeakingOverlay.swift
// Description: Shows focus peaking's marks (FocusPeaking.swift) over the live picture, on both phones:
//              - camera phone: PeakingOverlay, a see-through layer inside the preview's loupe magnification, fed by
//                the camera model from the camera's frames; each set of marks carries the area it was made for, so
//                it lands on the right part of the picture even while the loupe moves;
//              - remote: RemotePeaking computes the marks from the frames the remote receives (in loupe mode those
//                are already the camera's crop of the area), off the main thread, at most one at a time.
//              The Peaking button (Focus tab, full screen) and the per-phone setting live in ControlPanel.swift.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
//

import SwiftUI
import UIKit

extension LoupeArea {
    /// The loupe's area in portrait picture coordinates (0...1, origin top-left).
    var pictureRect: CGRect {
        let side = 1 / Self.magnification
        return CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)
    }
}

/// Camera phone: the marks over the preview (3:4 portrait, aspect fit, as the preview layer).
struct PeakingOverlay: UIViewRepresentable {
    let camera: CameraModel

    final class Coordinator {
        let camera: CameraModel
        init(camera: CameraModel) { self.camera = camera }
    }

    func makeCoordinator() -> Coordinator { Coordinator(camera: camera) }

    func makeUIView(context: Context) -> PeakingView {
        let view = PeakingView()
        camera.peakingSink = { [weak view] image, crop in
            DispatchQueue.main.async { view?.show(image, crop: crop) }
        }
        return view
    }

    func updateUIView(_ uiView: PeakingView, context: Context) {}

    static func dismantleUIView(_ uiView: PeakingView, coordinator: Coordinator) {
        coordinator.camera.peakingSink = nil
    }
}

final class PeakingView: UIView {
    private let marks = CALayer()
    private var crop: CGRect?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        // Crisp marks, also under the loupe's 4× magnification; no implicit animations.
        marks.magnificationFilter = .nearest
        marks.contentsGravity = .resize
        marks.actions = ["contents": NSNull(), "frame": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer.addSublayer(marks)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ image: CGImage, crop: CGRect?) {
        self.crop = crop
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        marks.contents = image
        place()
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        place()
    }

    private func place() {
        let r = LoupeView.pictureRect(in: bounds.size)
        marks.frame = crop.map {
            CGRect(x: r.minX + $0.minX * r.width, y: r.minY + $0.minY * r.height,
                   width: $0.width * r.width, height: $0.height * r.height)
        } ?? r
    }
}

/// Remote: peaking computed here from the received frames, so the camera phone pays nothing for it (main).
@MainActor
final class RemotePeaking {
    /// Not published (battery package review 2026-12-27, E21): a published value here made the whole remote screen
    /// observe it and rebuild with every frame while peaking was on. The marks go to `onMarks` (the remote's
    /// LiveFrameStore), which only the picture's own view observes.
    private(set) var marks: CGImage? { didSet { onMarks?(marks) } }
    var onMarks: ((CGImage?) -> Void)?
    private let queue = DispatchQueue(label: "DigiScope.remotePeaking", qos: .userInitiated)
    private var busy = false
    private var tally = PeakingTally()
    /// Peaking's working memory, reused frame to frame (this queue only).
    private let buffers = FocusPeaking.Buffers()

    /// A new frame arrived: peak it unless the previous one is still being worked on (that frame is skipped).
    func frame(_ image: UIImage?, rim: Bool) {
        guard !busy, let cg = image?.cgImage else { return }
        busy = true
        queue.async {
            let started = CACurrentMediaTime()
            let result = FocusPeaking.grey(from: cg).flatMap { FocusPeaking.marks($0, rim: rim, buffers: self.buffers) }
            let spent = CACurrentMediaTime() - started
            DispatchQueue.main.async {
                self.busy = false
                if let result {
                    self.marks = result.image
                    self.tally.add(seconds: spent, result: result)
                } else {
                    self.tally.failed += 1
                }
                if let line = self.tally.lineIfDue("remote") {
                    CaptureDiagnostics.mark(line)
                    if let problem = self.tally.problem { CaptureDiagnostics.mark("log self-check: \(problem)", level: .error) }
                }
            }
        }
    }

    func clear() { marks = nil }
}
