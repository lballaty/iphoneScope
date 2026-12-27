//
// File: DigiScope/LiveFrameStore.swift
// Description: Plan E21 (battery package 2026-12-27, research RESEARCH-camera-link-display-power.md recommendation 3):
//              the remote's live picture lives in its own small store instead of the link's shared published state.
//              Up to build 11 every live picture (up to 12 a second) changed RemoteLink, which the whole RemoteScreen
//              observes, so the whole remote screen was rebuilt with every picture (the build 10 menu and sheet
//              stalls), and the JPEG was decoded on the main thread at its first draw and a second time for the
//              exposure warnings. Now: the link decodes each picture once, off the main thread (preparingForDisplay);
//              the exposure warnings and peaking reuse that decoded image; only the picture's own view
//              (LiveFrameReader) observes this store, and it draws the image straight into a layer (LiveLayerView).
//              The screen itself is redrawn only when the camera's state changes; its redraw self-check
//              (SheetRedrawMeter "Remote screen") now fails if it is rebuilt more than 3 times a second with nothing
//              changed. Main thread.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/batterypackage)
// Created: 2026-12-27
//

import SwiftUI
import UIKit

final class LiveFrameStore: ObservableObject {
    /// The latest live picture, already decoded.
    @Published private(set) var image: UIImage?
    /// Exposure warnings worked out from a live picture (when enabled on this remote).
    @Published private(set) var exposure: ExposureAnalysis?
    /// Focus peaking marks for the latest picture (remote peaking on), here so only the picture's view redraws for them
    /// (review 2026-12-27: they were published on the screen and rebuilt it with every frame).
    @Published private(set) var peakMarks: CGImage?
    /// Called with each picture while focus peaking is on (RemoteScreen sets it; nil: off).
    var peaking: ((UIImage) -> Void)?

    func setPeakMarks(_ marks: CGImage?) { peakMarks = marks }

    /// Pictures shown and the decode time spent off the main thread, for the load line (main).
    private(set) var shown = 0
    private(set) var decodeSeconds = 0.0

    func publish(_ picture: UIImage, decodeSeconds spent: Double = 0) {
        image = picture
        shown += 1
        decodeSeconds += spent
        peaking?(picture)
    }

    func setExposure(_ analysis: ExposureAnalysis?) {
        exposure = analysis
    }

    func clear() {
        image = nil
        exposure = nil
        peakMarks = nil
    }
}

/// Decodes a live picture's JPEG now, on the calling (non-main) queue, so drawing it costs no decode on the main thread.
enum LiveFrameDecode {
    static func decoded(_ jpeg: Data) -> (image: UIImage, seconds: Double)? {
        let start = CACurrentMediaTime()
        guard let image = UIImage(data: jpeg) else { return nil }
        let ready = image.preparingForDisplay() ?? image
        return (ready, CACurrentMediaTime() - start)
    }
}

/// The only view that observes the live picture: it hands the picture and its exposure warnings to `content`, so only
/// what `content` builds is redrawn per picture, never the screen around it.
struct LiveFrameReader<Content: View>: View {
    @ObservedObject var store: LiveFrameStore
    @ViewBuilder let content: (UIImage?, ExposureAnalysis?) -> Content

    var body: some View { content(store.image, store.exposure) }
}

/// The live picture drawn into a layer: setting the layer's contents per picture costs no layout or diffing.
struct LiveLayerView: UIViewRepresentable {
    let image: UIImage

    final class LayerHost: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            layer.contentsGravity = .resize
            layer.magnificationFilter = .linear
            accessibilityIdentifier = "live picture"
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    }

    func makeUIView(context: Context) -> LayerHost {
        let view = LayerHost()
        view.layer.contents = image.cgImage
        return view
    }

    func updateUIView(_ view: LayerHost, context: Context) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        view.layer.contents = image.cgImage
        CATransaction.commit()
    }
}
