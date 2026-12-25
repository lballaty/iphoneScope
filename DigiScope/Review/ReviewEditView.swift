//
// File: DigiScope/Review/ReviewEditView.swift
// Description: The review module's editor: a live preview with crop, straighten, exposure, white balance, scope
//              vignette, colour fringe, sharpening, noise reduction and haze. Save stores the edit through
//              PhotoKit (Photos shows it as edited and can revert it; the app reopens it from the original with
//              the same settings). "Revert to original" undoes every edit in Photos. Preview on top of the
//              controls on a phone (fits 320 x 693 pt), beside them on an iPad or a Mac window.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): colours from the theme's roles (Design/Themes.md); the photo never tinted
//

import CoreImage
import Photos
import SwiftUI

struct ReviewEditView: View {
    @ObservedObject var library: ReviewPhotoLibrary
    let asset: PHAsset
    @Environment(\.dismiss) private var dismiss
    @Environment(\.justScopeTheme) private var theme
    @State private var start: ReviewPhotoLibrary.EditingStart?
    @State private var source: CIImage?
    @State private var edits = PhotoEdits.none
    @State private var preview: UIImage?
    @State private var busy = false
    /// Shown in red; in the phone's language (the system's error text is already).
    @State private var problem: String?
    @State private var confirmRevert = false

    var body: some View {
        Group {
            GeometryReader { geo in
                let wide = geo.size.width > geo.size.height && geo.size.width >= 600
                let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    ZStack {
                        // Around the photo: the theme's Background (the photo itself is never tinted).
                        Rectangle().fill(.themeBackground)
                        if let preview {
                            Image(uiImage: preview).resizable().scaledToFit().accessibilityIdentifier("edit.preview")
                        } else if problem == nil {
                            ProgressView().tint(theme.color(.text))
                        }
                    }
                    .frame(height: wide ? nil : geo.size.height * 0.42)
                    controls.frame(width: wide ? min(360, geo.size.width * 0.4) : nil)
                }
            }
            .navigationTitle("Edit")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { ReviewLog.mark("edit \(ReviewLog.ref(asset)) cancelled: \(edits.summary)"); dismiss() }
                        .accessibilityIdentifier("edit.cancel")
                        .keyboardShortcut(.escape, modifiers: [])
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(start == nil || busy)
                        .accessibilityIdentifier("edit.save")
                        .keyboardShortcut("s", modifiers: .command)
                }
            }
            .overlay { if busy { ProgressView("Saving…").padding().foregroundStyle(.themeText).background(.themeChip, in: .rect(cornerRadius: 10)) } }
            .confirmationDialog("Revert to the original? This removes every edit, also those made in Photos.",
                                isPresented: $confirmRevert, titleVisibility: .visible) {
                Button("Revert to Original", role: .destructive) { Task { await revert() } }
                    .accessibilityIdentifier("edit.revertConfirm")
            }
        }
        .task { await load() }
        .task(id: edits) { await render() }
    }

    private var controls: some View {
        ThemedForm {
            if let problem {
                Text(verbatim: problem).foregroundStyle(.themeError).accessibilityIdentifier("edit.problem")
            }
            if start?.foreignEdits == true {
                Text("This photo has edits made elsewhere. These settings apply on top of them; Revert removes all edits.")
                    .font(.footnote).foregroundStyle(.themeDim)
            }
            Section("Light and colour") {
                slider("Exposure", "EV", $edits.exposureEV, -3...3, id: "edit.exposure")
                slider("Temperature", "K", $edits.temperatureShift, -3000...3000, step: 50, id: "edit.temperature")
                slider("Tint", "", $edits.tint, -100...100, step: 1, id: "edit.tint")
                Picker("Haze", selection: $edits.haze) {
                    ForEach(HazeLevel.allCases, id: \.self) { Text($0.shownName).tag($0) }
                }
                .accessibilityIdentifier("edit.haze")
            }
            Section("Scope corrections") {
                slider("Vignette", "", $edits.vignetteCorrection, 0...1, id: "edit.vignette")
                slider("Colour fringe", "‰", $edits.colourFringe, -10...10, step: 0.5, id: "edit.fringe")
            }
            Section("Detail") {
                slider("Sharpening", "", $edits.sharpening, 0...2, id: "edit.sharpening")
                slider("Noise reduction", "", $edits.noiseReduction, 0...0.2, step: 0.005, id: "edit.noise")
            }
            Section("Crop and straighten") {
                slider("Straighten", "°", $edits.straightenDegrees, -45...45, step: 0.1, id: "edit.straighten")
                slider("Left", "", cropBinding(\.left), 0...0.45, step: 0.01, id: "edit.cropLeft")
                slider("Right", "", cropBinding(\.right), 0...0.45, step: 0.01, id: "edit.cropRight")
                slider("Top", "", cropBinding(\.top), 0...0.45, step: 0.01, id: "edit.cropTop")
                slider("Bottom", "", cropBinding(\.bottom), 0...0.45, step: 0.01, id: "edit.cropBottom")
            }
            Section {
                Button("Reset all") { edits = .none; ReviewLog.mark("edit \(ReviewLog.ref(asset)): reset") }
                    .disabled(edits.isNeutral)
                    .accessibilityIdentifier("edit.reset")
                Button("Revert to Original", role: .destructive) { confirmRevert = true }
                    .disabled(start == nil || busy)
                    .accessibilityIdentifier("edit.revert")
            }
        }
        .accessibilityIdentifier("edit.controls")
    }

    private func slider(_ name: LocalizedStringResource, _ unit: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                        step: Double = 0.05, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name)
                Spacer()
                // A number in the phone's format and a unit symbol (EV, K, ‰, °), the same in every language.
                Text(verbatim: "\(ShownNumber.fixed(value.wrappedValue, decimals: step < 0.01 ? 3 : step < 1 ? 2 : 0))\(unit.isEmpty ? "" : " \(unit)")")
                    .monospacedDigit().foregroundStyle(.themeDim)
                    .accessibilityIdentifier("\(id).value")
            }
            .font(.callout)
            Slider(value: value, in: range, step: step)
                .accessibilityIdentifier(id)
                .accessibilityLabel(Text(name))
        }
    }

    // MARK: Crop as four margins

    private enum Side { case left, right, top, bottom }
    private struct Margins { var left = 0.0, right = 0.0, top = 0.0, bottom = 0.0 }

    private func cropBinding(_ side: KeyPath<Margins, Double>) -> Binding<Double> {
        Binding {
            let c = edits.crop
            let m = Margins(left: c.x, right: 1 - c.x - c.width, top: c.y, bottom: 1 - c.y - c.height)
            return max(0, m[keyPath: side])
        } set: { v in
            let c = edits.crop
            var m = Margins(left: c.x, right: 1 - c.x - c.width, top: c.y, bottom: 1 - c.y - c.height)
            switch side {
            case \Margins.left: m.left = v
            case \Margins.right: m.right = v
            case \Margins.top: m.top = v
            default: m.bottom = v
            }
            edits.crop = PhotoEdits.CropRect(x: m.left, y: m.top, width: max(0.05, 1 - m.left - m.right),
                                             height: max(0.05, 1 - m.top - m.bottom)).clamped
        }
    }

    // MARK: Work

    private func load() async {
        do {
            let s = try await library.editingStart(for: asset)
            start = s
            edits = s.edits
            guard let url = s.input.fullSizeImageURL,
                  let full = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
                throw ReviewRenderError.unreadable("The original couldn't be read for the preview.")
            }
            // Preview at most 1600 px on the long side.
            let scale = min(1, 1600 / max(full.extent.width, full.extent.height))
            source = full.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1])
            ReviewLog.mark("edit preview \(ReviewLog.ref(asset)): \(Int(full.extent.width))x\(Int(full.extent.height)) px original, preview scale \(String(format: "%.3f", scale))")
            await render()
        } catch {
            problem = error.localizedDescription
            ReviewLog.mark("edit open \(ReviewLog.ref(asset)) FAILED: \(ReviewLog.describe(error))", level: .error)
        }
    }

    private func render() async {
        guard let source else { return }
        let edits = self.edits
        let image: UIImage? = await Task.detached(priority: .userInitiated) {
            let out = PhotoEditPipeline.apply(edits, to: source, context: ReviewRenderer.context)
            return ReviewRenderer.context.createCGImage(out, from: out.extent).map { UIImage(cgImage: $0) }
        }.value
        guard !Task.isCancelled else { return }
        if let image { preview = image } else {
            ReviewLog.mark("edit preview \(ReviewLog.ref(asset)) FAILED to draw: \(edits.summary)", level: .error)
        }
    }

    private func save() async {
        guard let start else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await library.save(edits, from: start, asset: asset)
            dismiss()
        } catch {
            problem = String(localized: "Save failed: \(error.localizedDescription)", comment: "Review edit: the argument is the system's error text")
        }
    }

    private func revert() async {
        busy = true
        _ = await library.revert(asset)
        busy = false
        dismiss()
    }
}
