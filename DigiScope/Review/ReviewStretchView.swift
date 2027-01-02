//
// File: DigiScope/Review/ReviewStretchView.swift
// Description: Stretch for faint star stacks (E8, Design/Stretch.md) in Review: offered for photos whose setup record
//              says Stack, LongStack or StarTrails. The source is the photo's 16-bit TIFF resource when it has one (E7),
//              else its original; the screen opens with Auto applied, has black point, midtones, white point and
//              background flattening, Auto and Reset, and "Save as copy" writes a NEW photo (the original is never
//              changed: checked after every save). Preview on top of the controls on a phone (fits 320 x 693 pt in
//              English and Czech), beside them on an iPad or a Mac window. Maths in StretchMath.swift, Core Image in
//              StretchPipeline.swift. Logged as "review: stretch …".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, E8)
// Created: 2026-12-30
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): stretchMode's read of the record also fills the out-of-focus badge's cache
//

import CoreImage
import Photos
import SwiftUI
import UniformTypeIdentifiers

/// The picture a stretch starts from.
struct StretchSource {
    /// Full size, upright.
    var image: CIImage
    /// The 16-bit TIFF (E7) rather than the photo.
    var isTIFF: Bool
    /// Samples are linear light (the stretch works on them directly) rather than tone-curve encoded.
    var linear: Bool
    /// The original photo's bytes, for its metadata (setup record, caption, GPS, camera data) and the save check.
    var originalData: Data
    var mode: String?
}

extension ReviewPhotoLibrary {
    /// Setup record modes a stretch is offered for.
    static let stretchModes: Set<String> = [SetupRecord.Mode.stack.rawValue, SetupRecord.Mode.longStack.rawValue,
                                            SetupRecord.Mode.starTrails.rawValue]

    /// The original photo's bytes (not an edited version).
    func originalData(for asset: PHAsset) async -> Data? {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.version = .original
        return await withCheckedContinuation { c in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { d, _, _, _ in c.resume(returning: d) }
        }
    }

    /// The photo's setup record mode, when it is one a stretch is for (read once per photo; no log line, it runs as
    /// photos are shown).
    func stretchMode(for asset: PHAsset) async -> String? {
        if let known = StretchModeCache.shared.value(asset.localIdentifier) { return known.isEmpty ? nil : known }
        guard let data = await originalData(for: asset) else { return nil }
        let fields = SetupRecord.readFields(from: data).fields
        let mode = fields["mode"] ?? ""
        // The out-of-focus badge reads the same record (ReviewPhotoView), so the original is read once per photo.
        FocusCheckCache.shared.set(asset.localIdentifier, fields["focusCheck"] ?? "")
        let offered = Self.stretchModes.contains(mode) ? mode : ""
        StretchModeCache.shared.set(asset.localIdentifier, offered)
        return offered.isEmpty ? nil : offered
    }

    /// The source: the 16-bit TIFF resource of the same asset when there is one, else the original photo.
    func stretchSource(for asset: PHAsset) async throws -> StretchSource {
        guard let original = await originalData(for: asset) else {
            ReviewLog.mark("stretch open \(ReviewLog.ref(asset)) FAILED: the original could not be read", level: .error)
            throw ReviewError.noImage(String(localized: "The original couldn't be read.", comment: "Review stretch: the photo could not be opened"))
        }
        let mode = SetupRecord.readFields(from: original).fields["mode"]
        // The Stack's 16-bit TIFF (E7, StackTIFF.swift) is its own Photos item named "<photo name>_16bit"; a TIFF
        // resource of the same asset is taken too.
        let tiff = PHAssetResource.assetResources(for: asset).first {
            UTType($0.uniformTypeIdentifier)?.conforms(to: .tiff) == true
        } ?? Self.stackTIFFResource(for: asset)
        if let tiff {
            do {
                let data = try await Self.resourceData(tiff)
                if let image = CIImage(data: data, options: [.applyOrientationProperty: true]) {
                    // A TIFF the app writes holds linear light (as the dark-frame master); one with a tone-curve colour
                    // space is treated as encoded.
                    let linear = image.colorSpace.map { CGColorSpaceUsesExtendedRange($0) || ($0.name as String?)?.contains("Linear") == true } ?? false
                    ReviewLog.mark("stretch open \(ReviewLog.ref(asset)): source 16-bit TIFF \(Int(image.extent.width))x\(Int(image.extent.height)), \(linear ? "linear" : "encoded") samples, mode \(mode ?? "none")")
                    return StretchSource(image: image, isTIFF: true, linear: linear, originalData: original, mode: mode)
                }
                ReviewLog.mark("stretch open \(ReviewLog.ref(asset)): the TIFF (\(data.count) bytes) could not be decoded; the photo is used", level: .warning)
            } catch {
                ReviewLog.mark("stretch open \(ReviewLog.ref(asset)): the TIFF could not be read (\(ReviewLog.describe(error))); the photo is used", level: .warning)
            }
        }
        guard let image = CIImage(data: original, options: [.applyOrientationProperty: true]) else {
            ReviewLog.mark("stretch open \(ReviewLog.ref(asset)) FAILED: the original (\(original.count) bytes) could not be decoded", level: .error)
            throw ReviewError.noImage(String(localized: "The original couldn't be read.", comment: "Review stretch: the photo could not be opened"))
        }
        ReviewLog.mark("stretch open \(ReviewLog.ref(asset)): source photo 8-bit \(Int(image.extent.width))x\(Int(image.extent.height)), mode \(mode ?? "none")")
        return StretchSource(image: image, isTIFF: false, linear: false, originalData: original, mode: mode)
    }

    /// The "<photo name>_16bit" TIFF saved beside a Stack photo (E7), looked for among photos made within 10 minutes of it.
    static func stackTIFFResource(for asset: PHAsset) -> PHAssetResource? {
        guard let name = PHAssetResource.assetResources(for: asset).first(where: { $0.type == .photo })?.originalFilename else { return nil }
        let wanted = (name as NSString).deletingPathExtension + "_16bit"
        let options = PHFetchOptions()
        if let d = asset.creationDate {
            options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate <= %@",
                                            d.addingTimeInterval(-600) as NSDate, d.addingTimeInterval(600) as NSDate)
        }
        options.fetchLimit = 500
        var found: PHAssetResource?
        PHAsset.fetchAssets(with: .image, options: options).enumerateObjects { a, _, stop in
            guard a.localIdentifier != asset.localIdentifier else { return }
            if let r = PHAssetResource.assetResources(for: a).first(where: { ($0.originalFilename as NSString).deletingPathExtension == wanted }) {
                found = r
                stop.pointee = true
            }
        }
        return found
    }

    private static func resourceData(_ resource: PHAssetResource) async throws -> Data {
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        var collected = Data()
        return try await withCheckedThrowingContinuation { c in
            PHAssetResourceManager.default().requestData(for: resource, options: options) { collected.append($0) } completionHandler: { error in
                if let error { c.resume(throwing: error) } else { c.resume(returning: collected) }
            }
        }
    }

    /// Renders the stretch at full size and saves it as a new photo (in the original's justScope albums too). The
    /// original is checked unchanged afterwards. Returns the new asset.
    func saveStretchedCopy(_ params: StretchParams, source: StretchSource, map: StretchMath.BackgroundMap?, asset: PHAsset) async throws -> PHAsset {
        let begin = Date()
        let modifiedBefore = asset.modificationDate
        let bytesBefore = source.originalData.count
        let rendered: (data: Data, width: Int, height: Int, depth: Int)
        do {
            rendered = try await Task.detached(priority: .userInitiated) {
                let out = StretchPipeline.apply(params, to: source.image, linear: source.linear, map: map)
                return try StretchPipeline.encode(out, params: params, metadataSource: source.originalData,
                                                  colorSpace: source.linear ? CGColorSpace(name: CGColorSpace.sRGB) : source.image.colorSpace,
                                                  deep: source.isTIFF, context: ReviewRenderer.context)
            }.value
        } catch {
            ReviewLog.mark("stretch save \(ReviewLog.ref(asset)) FAILED rendering: \(ReviewLog.describe(error)); \(params.text)", level: .error)
            throw error
        }
        let albums = Self.appAlbums(containing: asset)
        var newID: String?
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = Self.stretchFileName(for: asset)
                request.addResource(with: .photo, data: rendered.data, options: options)
                request.location = asset.location
                newID = request.placeholderForCreatedAsset?.localIdentifier
                if let placeholder = request.placeholderForCreatedAsset {
                    for album in albums { PHAssetCollectionChangeRequest(for: album)?.addAssets([placeholder] as NSArray) }
                }
            }
        } catch {
            ReviewLog.mark("stretch save \(ReviewLog.ref(asset)) FAILED in Photos: \(ReviewLog.describe(error)); \(params.text)", level: .error)
            throw error
        }
        guard let newID, let created = PHAsset.fetchAssets(withLocalIdentifiers: [newID], options: nil).firstObject else {
            ReviewLog.mark("stretch save \(ReviewLog.ref(asset)) FAILED: the new photo is not in the library", level: .error)
            throw ReviewError.render(String(localized: "The copy couldn't be found after saving.", comment: "Review stretch: save failed"))
        }
        // Test mode: the copy is recorded like every photo the app saves, so a device test can remove exactly it.
        PhotoLibrary.recordTestPhotos([created.localIdentifier], capture: nil)
        ReviewLog.mark("stretch save \(ReviewLog.ref(asset)): \(params.text), new photo \(ReviewLog.ref(created)), heic \(rendered.depth)-bit \(rendered.width)x\(rendered.height) \(rendered.data.count) bytes, \(albums.count) album(s), \(ReviewLog.ms(since: begin)) ms")
        // Self-check: the original is untouched (same bytes, same modification date) and the copy reads back.
        let fresh = refreshed(asset)
        let after = await originalData(for: fresh)
        let originalSame = after?.count == bytesBefore && fresh.modificationDate == modifiedBefore
        let copyOK = created.pixelWidth == rendered.width && created.pixelHeight == rendered.height
        if originalSame && copyOK {
            ReviewLog.mark("stretch save check: original unchanged (\(bytesBefore) bytes, same modification date) and the copy reads back \(created.pixelWidth)x\(created.pixelHeight)")
        } else {
            ReviewLog.mark("log self-check: stretch save check FAILED: original \(after?.count ?? -1) bytes (was \(bytesBefore)), modified \(fresh.modificationDate.map { "\($0)" } ?? "?") (was \(modifiedBefore.map { "\($0)" } ?? "?")); copy \(created.pixelWidth)x\(created.pixelHeight) (wrote \(rendered.width)x\(rendered.height))", level: .error)
        }
        return created
    }

    /// "<original name>-stretch.heic".
    static func stretchFileName(for asset: PHAsset) -> String {
        let original = PHAssetResource.assetResources(for: asset).first { $0.type == .photo }?.originalFilename ?? "justScope"
        return ((original as NSString).deletingPathExtension) + "-stretch.heic"
    }

    /// The justScope albums the photo is in (the copy goes there too).
    static func appAlbums(containing asset: PHAsset) -> [PHAssetCollection] {
        var out: [PHAssetCollection] = []
        PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil).enumerateObjects { c, _, _ in
            if PhotoNamePattern.isAppAlbum(c.localizedTitle), c.canPerform(.addContent) { out.append(c) }
        }
        return out
    }
}

/// Which photos a stretch is offered for (by local identifier; "" = not offered). Main-actor use only.
final class StretchModeCache: @unchecked Sendable {
    static let shared = StretchModeCache()
    private let lock = NSLock()
    private var values: [String: String] = [:]
    func value(_ id: String) -> String? { lock.lock(); defer { lock.unlock() }; return values[id] }
    func set(_ id: String, _ v: String) { lock.lock(); values[id] = v; lock.unlock() }
}

struct ReviewStretchView: View {
    @ObservedObject var library: ReviewPhotoLibrary
    let asset: PHAsset
    /// Called with the new photo after a save (Review shows it).
    var saved: (PHAsset) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.justScopeTheme) private var theme
    @State private var source: StretchSource?
    /// The preview's picture (at most 1200 px) and the analysis copy's background map.
    @State private var previewInput: CIImage?
    @State private var analysis: (rgb: [Float], width: Int, height: Int)?
    @State private var map: StretchMath.BackgroundMap?
    @State private var params = StretchParams.neutral
    @State private var preview: UIImage?
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height && geo.size.width >= 600
            let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                ZStack {
                    Rectangle().fill(.themeBackground)
                    if let preview {
                        Image(uiImage: preview).resizable().scaledToFit().accessibilityIdentifier("stretch.preview")
                    } else if problem == nil {
                        ProgressView().tint(theme.color(.text))
                    }
                }
                .frame(height: wide ? nil : geo.size.height * 0.4)
                controls.frame(width: wide ? min(360, geo.size.width * 0.4) : nil)
            }
        }
        .navigationTitle("Stretch")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { ReviewLog.mark("stretch \(ReviewLog.ref(asset)) cancelled: \(params.text)"); dismiss() }
                    .accessibilityIdentifier("stretch.cancel")
                    .keyboardShortcut(.escape, modifiers: [])
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save as copy") { Task { await save() } }
                    .disabled(source == nil || busy)
                    .accessibilityIdentifier("stretch.save")
                    .keyboardShortcut("s", modifiers: .command)
            }
        }
        .overlay { if busy { ProgressView("Saving…").padding().foregroundStyle(.themeText).background(.themeChip, in: .rect(cornerRadius: 10)) } }
        .task { await load() }
        .task(id: params) { await render() }
    }

    private var controls: some View {
        ThemedForm {
            if let problem {
                Text(verbatim: problem).foregroundStyle(.themeError).accessibilityIdentifier("stretch.problem")
            }
            if let source {
                Text(source.isTIFF ? "Source: 16-bit TIFF" : "Source: the photo, 8-bit")
                    .font(.footnote).foregroundStyle(.themeDim)
                    .accessibilityIdentifier("stretch.source")
            }
            Section {
                slider("Black point", $params.black, StretchParams.blackRange, step: 0.001, id: "stretch.black")
                slider("Midtones", $params.mid, StretchParams.midRange, step: 0.001, id: "stretch.mid")
                slider("White point", $params.white, 0.01...1, step: 0.001, id: "stretch.white")
                slider("Flatten background", $params.flatten, StretchParams.flattenRange, step: 0.05, id: "stretch.flatten")
            }
            Section {
                HStack {
                    Button("Auto") { runAuto() }
                        .disabled(analysis == nil)
                        .accessibilityIdentifier("stretch.auto")
                    Spacer()
                    Button("Reset") {
                        params = .neutral
                        ReviewLog.mark("stretch \(ReviewLog.ref(asset)): reset")
                    }
                    .disabled(params.isNeutral)
                    .accessibilityIdentifier("stretch.reset")
                }
                .buttonStyle(.borderless)
            }
        }
        .accessibilityIdentifier("stretch.controls")
    }

    private func slider(_ name: LocalizedStringResource, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                        step: Double, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                Text(verbatim: ShownNumber.fixed(value.wrappedValue, decimals: step < 0.01 ? 3 : 2))
                    .monospacedDigit().foregroundStyle(.themeDim)
                    .accessibilityIdentifier("\(id).value")
            }
            .font(.callout)
            Slider(value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = $0; params = params.clamped }),
                   in: range, step: step)
                .accessibilityIdentifier(id)
                .accessibilityLabel(Text(name))
        }
    }

    // MARK: Work

    private func load() async {
        do {
            let s = try await library.stretchSource(for: asset)
            let prepared = await Task.detached(priority: .userInitiated) { () -> (CIImage, (rgb: [Float], width: Int, height: Int)?, StretchMath.BackgroundMap?) in
                let full = s.image
                let scale = min(1, 1200 / max(full.extent.width, full.extent.height))
                let small = full.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1])
                let copy = StretchPipeline.analysisCopy(full, linear: s.linear, context: ReviewRenderer.context)
                let map = copy.map { StretchMath.backgroundMap(rgb: $0.rgb, width: $0.width, height: $0.height) }
                return (small, copy, map)
            }.value
            source = s
            previewInput = prepared.0
            analysis = prepared.1
            map = prepared.2
            // Opens with Auto applied: what a faint stack needs first.
            runAuto()
            await render()
        } catch {
            problem = error.localizedDescription
        }
    }

    private func runAuto() {
        guard let analysis else { return }
        let a = StretchPipeline.auto(copy: analysis, map: map, flatten: params.flatten)
        params = a.params
        ReviewLog.mark(String(format: "stretch auto %@: median %.4f MADn %.4f -> black %.4f mid %.4f white %.3f (flatten %.2f)",
                              ReviewLog.ref(asset), a.median, a.madN, a.params.black, a.params.mid, a.params.white, a.params.flatten))
    }

    private func render() async {
        guard let previewInput, let source else { return }
        let params = self.params, map = self.map, linear = source.linear
        let image: UIImage? = await Task.detached(priority: .userInitiated) {
            let out = StretchPipeline.apply(params, to: previewInput, linear: linear, map: map)
            return ReviewRenderer.context.createCGImage(out, from: out.extent).map { UIImage(cgImage: $0) }
        }.value
        guard !Task.isCancelled else { return }
        if let image { preview = image } else {
            ReviewLog.mark("stretch preview \(ReviewLog.ref(asset)) FAILED to draw: \(params.text)", level: .error)
        }
    }

    private func save() async {
        guard let source else { return }
        busy = true
        defer { busy = false }
        do {
            let created = try await library.saveStretchedCopy(params, source: source, map: map, asset: asset)
            saved(created)
            dismiss()
        } catch {
            problem = String(localized: "Save failed: \(error.localizedDescription)", comment: "Review edit: the argument is the system's error text")
        }
    }
}
