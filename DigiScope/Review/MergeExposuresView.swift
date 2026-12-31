//
// File: DigiScope/Review/MergeExposuresView.swift
// Description: Merge exposures (experimental), the screen: opened from Review's select mode with 2–5 photos ticked
//              (the Merge button in the select bar; ⋯ → "Merge exposures (experimental)…" starts select mode with a
//              hint). Reads the photos from Photos (HEIC or JPEG, the current version), lines them up and merges them
//              off the main thread (ExposureMerge.swift), shows the reference beside the merged picture (side by side
//              when wide, stacked on a phone; fits 320 x 693 pt), and saves the merge at full resolution as a new
//              photo next to the originals (same date and place, the justScope album, test runs recorded), never
//              changing the originals. A refusal says why in plain words with its reason code; a failure carries a
//              log ref. Logged ("review: merge: …"): inputs, every step of the plan with its numbers, timings,
//              available memory before and after each heavy step, the save, and an after-save check that the saved
//              photo carries its merge provenance.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures)
// Created: 2026-12-26
//

import CoreImage
import os
import Photos
import SwiftUI
import UIKit

@MainActor
final class MergeExposuresRun: ObservableObject {
    enum Phase: Equatable {
        case working(String)
        case refused(message: String, code: String)
        case ready
        case saving
        case saved
        case failed(String)
    }

    @Published private(set) var phase = Phase.working(String(localized: "Reading the photos…", comment: "Merge exposures: progress"))
    @Published private(set) var reference: UIImage?
    @Published private(set) var merged: UIImage?
    @Published private(set) var summary = ""

    let ids: [String]
    private var plan: ExposureMerge.Plan?
    private var referenceData: Data?
    private var referenceHEIC = true
    private var referenceAsset: PHAsset?
    private var started = false

    init(ids: [String]) { self.ids = ids }

    nonisolated static func log(_ text: String, level: DiagLevel? = nil) { ReviewLog.mark("merge: \(text)", level: level) }

    /// Memory the system still allows this app (iOS; 0 on a Mac), for the log.
    nonisolated static var availableMB: Int { Int(os_proc_available_memory() / 1_048_576) }

    func start() async {
        guard !started else { return }
        started = true
        let begin = Date()
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        var byID: [String: PHAsset] = [:]
        assets.enumerateObjects { a, _, _ in byID[a.localIdentifier] = a }
        let list = ids.compactMap { byID[$0] }
        Self.log("start: \(ids.count) chosen, \(list.count) found (\(list.map(ReviewLog.ref).joined(separator: ", "))), available memory \(Self.availableMB) MB")
        guard ExposureMerge.countRange.contains(list.count) else { return refuse(.count(list.count)) }
        if list.contains(where: { $0.mediaType != .image }) {
            return refuse(message: String(localized: "Only photos can be merged, not videos.", comment: "Merge exposures: refusal"), code: "not-photo")
        }
        // Read each photo's current version.
        var datas: [(Data, String)] = []
        for (i, asset) in list.enumerated() {
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.version = .current
            options.deliveryMode = .highQualityFormat
            let (data, uti): (Data?, String?) = await withCheckedContinuation { c in
                PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { d, u, _, _ in c.resume(returning: (d, u)) }
            }
            guard let data else {
                return fail(String(localized: "A photo couldn't be read.", comment: "Merge exposures: failure"), log: "photo \(i + 1) (\(ReviewLog.ref(asset))) unreadable")
            }
            guard ExposureMerge.isMergeable(typeIdentifier: uti) else {
                Self.log("refused: photo \(i + 1) is \(uti ?? "unknown"), not HEIC or JPEG")
                return refuse(message: String(localized: "Only HEIC or JPEG photos can be merged.", comment: "Merge exposures: refusal"), code: "file-type")
            }
            var name = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? "photo-\(i + 1)"
            if let dot = name.lastIndex(of: ".") { name = String(name[..<dot]) }
            datas.append((data, name))
        }
        Self.log("read \(datas.count) photo(s), \(datas.map { $0.0.count }.reduce(0, +) / 1024) KB, \(ReviewLog.ms(since: begin)) ms")
        // Test launches only (-diagCapture YES, test photos): the inputs go to Documents/Diagnostics/merge-inputs, so
        // the device script can bring them to the Mac and the Mac check can run on exactly these photos.
        if CaptureDiagnostics.isEnabled, let dir = try? DiagnosticsLog.folder().appendingPathComponent("merge-inputs") {
            try? FileManager.default.removeItem(at: dir)
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                for (i, d) in datas.enumerated() { try d.0.write(to: dir.appendingPathComponent("input-\(i + 1).heic")) }
                Self.log("test run: inputs kept in Diagnostics/merge-inputs (\(datas.count) files)")
            } catch {
                Self.log("test run: inputs not kept: \(ReviewLog.describe(error))", level: .warning)
            }
        }
        phase = .working(String(localized: "Lining up and merging…", comment: "Merge exposures: progress"))
        let context = ReviewRenderer.context
        let outcome: Result<(ExposureMerge.Plan, ExposureMerge.Rendered, CIImage), ExposureMerge.Refusal>? = await Task.detached(priority: .userInitiated) {
            let sources = datas.compactMap { ExposureMerge.source($0.0, name: $0.1) }
            guard sources.count == datas.count else { return nil }
            switch ExposureMerge.plan(sources, context: context, log: { Self.log($0) }) {
            case .failure(let r): return .failure(r)
            case .success(let plan):
                Self.log("available memory after the plan \(Self.availableMB) MB")
                let preview = ExposureMerge.render(plan, longSide: ExposureMerge.previewLongSide, context: context, log: { Self.log("preview \($0)") })
                return .success((plan, preview, ExposureMerge.reference(plan, longSide: ExposureMerge.previewLongSide)))
            }
        }.value
        switch outcome {
        case nil:
            fail(String(localized: "A photo couldn't be read.", comment: "Merge exposures: failure"), log: "a photo could not be decoded")
        case .failure(let r)?:
            refuse(r)
        case .success(let (plan, preview, before))?:
            self.plan = plan
            referenceData = datas[plan.referenceIndex].0
            referenceHEIC = ExposureMerge.source(datas[plan.referenceIndex].0, name: "")?.isHEIC ?? true
            referenceAsset = list[plan.referenceIndex]
            merged = preview.cgImage.map { UIImage(cgImage: $0) }
            reference = context.createCGImage(before, from: CGRect(x: 0, y: 0, width: preview.width, height: preview.height),
                                              format: .RGBA8, colorSpace: plan.colorSpace).map { UIImage(cgImage: $0) }
            summary = Self.summary(plan)
            phase = .ready
            Self.log("preview shown \(preview.width)x\(preview.height), \(ReviewLog.ms(since: begin)) ms from the start, available memory \(Self.availableMB) MB")
        }
    }

    static func summary(_ plan: ExposureMerge.Plan) -> String {
        let n = plan.images.count, kept = Int((plan.coverage * 100).rounded())
        var text = String(localized: "\(n) photos lined up, \(kept) % of the frame kept.", comment: "Merge exposures: summary under the pictures")
        let moved = Int((Double(plan.moving.max() ?? 0) * 100).rounded())
        if moved >= 1 {
            text += " " + String(localized: "Moving parts taken from the reference photo (up to \(moved) %).", comment: "Merge exposures: summary")
        }
        if plan.stopsSpan < 0.7 {
            text += " " + String(localized: "The photos have about the same exposure, so the merge changes little.", comment: "Merge exposures: summary")
        }
        return text
    }

    /// Full resolution, encoded with the provenance, saved as a new photo; then read back to check the provenance.
    func save() async {
        guard let plan, let referenceData, phase == .ready else { return }
        phase = .saving
        let begin = Date()
        Self.log("save: rendering \(Int(plan.crop.width))x\(Int(plan.crop.height)), available memory \(Self.availableMB) MB")
        let heic = referenceHEIC
        let context = ReviewRenderer.context
        let data: Data? = await Task.detached(priority: .userInitiated) {
            let full = ExposureMerge.render(plan, longSide: nil, context: context, log: { Self.log("save \($0)") })
            Self.log("available memory after the full render \(Self.availableMB) MB")
            guard let cg = full.cgImage else { return nil }
            return ExposureMerge.encode(cg, referenceData: referenceData, heic: heic, provenance: ExposureMerge.Provenance(plan: plan))
        }.value
        guard let data else {
            return fail(String(localized: "The merged photo couldn't be made.", comment: "Merge exposures: failure"), log: "save: render or encode failed")
        }
        let settings = TransferSettings.load()
        let name = PhotoNaming.next(mode: "Merged", settings: settings)
        let created = CreatedAssets()
        let refAsset = referenceAsset
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = name + (heic ? ".heic" : ".jpg")
                request.addResource(with: .photo, data: data, options: options)
                // Next to the originals in Photos: their date and place.
                request.creationDate = refAsset?.creationDate
                request.location = refAsset?.location
                created.add(request.placeholderForCreatedAsset?.localIdentifier)
            }
        } catch {
            return fail(String(localized: "The merged photo couldn't be saved.", comment: "Merge exposures: failure"),
                        log: "save to Photos: \(ReviewLog.describe(error))")
        }
        Self.log("saved \(created.ids.first.map { String($0.prefix(8)) } ?? "?"), \(data.count / 1024) KB \(heic ? "HEIC" : "JPEG"), \(ReviewLog.ms(since: begin)) ms; originals unchanged")
        PhotoLibrary.recordTestPhotos(created.ids, capture: nil)
        await PhotoAlbums.file(created.ids, name: name, settings: settings)
        phase = .saved
        await checkSaved(created.ids.first)
    }

    /// The saved photo must carry its merge provenance and the crop's size.
    private func checkSaved(_ id: String?) async {
        guard let id, let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            Self.log("save check FAILED: the new photo was not found", level: .error)
            return
        }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.version = .original
        let data: Data? = await withCheckedContinuation { c in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { d, _, _, _ in c.resume(returning: d) }
        }
        let fields = data.map(ExposureMerge.readProvenance) ?? [:]
        let ok = fields["mergeMethod"] == ExposureMerge.method && fields["mergeSourceCount"] == "\(ids.count)"
        let size = plan.map { "\(Int($0.crop.width))x\(Int($0.crop.height))" } ?? "?"
        Self.log("save check \(ok ? "ok" : "FAILED"): \(asset.pixelWidth)x\(asset.pixelHeight) (expected \(size)), provenance \(fields.keys.sorted().joined(separator: ","))",
                 level: ok ? nil : .error)
    }

    private func refuse(_ r: ExposureMerge.Refusal) {
        refuse(message: Self.message(r), code: r.code, detail: r.logText)
    }

    private func refuse(message: String, code: String, detail: String? = nil) {
        Self.log("refused (\(code)): \(detail ?? message)", level: .warning)
        phase = .refused(message: message, code: code)
    }

    private func fail(_ message: String, log: String) {
        let ref = String(UUID().uuidString.prefix(6))
        Self.log("FAILED, ref \(ref): \(log)", level: .error)
        phase = .failed(message + " " + String(localized: "(log ref \(ref))", comment: "Merge exposures: failure reference"))
    }

    /// The refusal in plain words for the screen.
    static func message(_ r: ExposureMerge.Refusal) -> String {
        switch r {
        case .count:
            return String(localized: "Choose 2 to 5 photos to merge.", comment: "Merge exposures: refusal")
        case .differentShapes:
            return String(localized: "The photos have different shapes. Choose photos taken with the same camera and framing.", comment: "Merge exposures: refusal")
        case .notEnoughDetail:
            return String(localized: "There is too little detail in the photos to line them up.", comment: "Merge exposures: refusal")
        case .noOverlap:
            return String(localized: "The photos don't line up: they overlap too little or show different scenes.", comment: "Merge exposures: refusal")
        case .framingChanged:
            return String(localized: "The framing changed too much between the photos (turned, zoomed or moved).", comment: "Merge exposures: refusal")
        case .smallOverlap(let percent):
            return String(localized: "The photos share only \(percent) % of the frame; at least 60 % is needed.", comment: "Merge exposures: refusal")
        case .tooMuchMotion(_, let percent):
            return String(localized: "Too much of the scene moved between the photos (\(percent) %).", comment: "Merge exposures: refusal")
        }
    }
}

struct MergeExposuresView: View {
    @StateObject private var run: MergeExposuresRun
    @Environment(\.justScopeTheme) private var theme

    init(ids: [String]) { _run = StateObject(wrappedValue: MergeExposuresRun(ids: ids)) }

    var body: some View {
        VStack(spacing: 0) {
            Text("Experimental: check the result before relying on it.", comment: "Merge exposures: note under the title")
                .font(.footnote).foregroundStyle(.themeDim)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("merge.experimental")
            content
            bottom
        }
        .background(Rectangle().fill(.themeBackground).ignoresSafeArea())
        .themeColorScheme()
        .navigationTitle(Text("Merge exposures", comment: "Merge exposures: screen title"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await run.start() }
    }

    @ViewBuilder private var content: some View {
        switch run.phase {
        case .working(let text):
            VStack(spacing: 12) {
                ProgressView().tint(theme.color(.text))
                Text(verbatim: text).foregroundStyle(.themeText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("merge.working")
        case .refused(let message, let code):
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.themeWarning)
                Text(verbatim: message).foregroundStyle(.themeText).multilineTextAlignment(.center)
                    .accessibilityIdentifier("merge.refused")
                Text("Reason: \(code)", comment: "Merge exposures: machine-readable reason under a refusal")
                    .font(.caption).foregroundStyle(.themeDim)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message) where run.merged == nil:
            Text(verbatim: message).foregroundStyle(.themeError).multilineTextAlignment(.center).padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("merge.failed")
        default:
            pictures
        }
    }

    private var pictures: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            let layout = wide ? AnyLayout(HStackLayout(spacing: 2)) : AnyLayout(VStackLayout(spacing: 2))
            layout {
                cell(run.reference, label: String(localized: "Reference", comment: "Merge exposures: label on the original photo"), id: "merge.reference")
                cell(run.merged, label: String(localized: "Merged", comment: "Merge exposures: label on the merged picture"), id: "merge.merged")
            }
            .onAppear { MergeExposuresRun.log("pictures \(wide ? "side by side" : "stacked"), \(Int(geo.size.width))x\(Int(geo.size.height)) pt") }
        }
    }

    private func cell(_ image: UIImage?, label: String, id: String) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.themeBackground)
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(Text(verbatim: label))
            }
            Text(verbatim: label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.themeText)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(.themeChip, in: RoundedRectangle(cornerRadius: 6))
                .padding(6)
        }
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }

    @ViewBuilder private var bottom: some View {
        VStack(spacing: 8) {
            switch run.phase {
            case .ready, .saving, .saved, .failed:
                if !run.summary.isEmpty {
                    Text(verbatim: run.summary).font(.footnote).foregroundStyle(.themeDim)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("merge.summary")
                }
            default: EmptyView()
            }
            switch run.phase {
            case .ready:
                Button { Task { await run.save() } } label: {
                    Label { Text("Save merged photo", comment: "Merge exposures: save button") } icon: { Image(systemName: "square.and.arrow.down") }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.color(.action))
                .accessibilityIdentifier("merge.save")
            case .saving:
                HStack(spacing: 8) {
                    ProgressView().tint(theme.color(.text))
                    Text("Saving at full resolution…", comment: "Merge exposures: progress").foregroundStyle(.themeText)
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("merge.saving")
            case .saved:
                Text("Saved as a new photo. The originals are unchanged.", comment: "Merge exposures: after saving")
                    .foregroundStyle(.themeText).multilineTextAlignment(.center)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("merge.saved")
            case .failed(let message) where run.merged != nil:
                Text(verbatim: message).foregroundStyle(.themeError).multilineTextAlignment(.center)
                    .accessibilityIdentifier("merge.failed")
            default: EmptyView()
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.themePanel)
    }
}
