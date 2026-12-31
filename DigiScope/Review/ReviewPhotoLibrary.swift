//
// File: DigiScope/Review/ReviewPhotoLibrary.swift
// Description: The review module's PhotoKit layer: read/write access, the three sources (whole library, the
//              app's own album, recent captures), loading a photo fitted or at 100 %, flag (Photos' Favourite),
//              reject (kept by the app), delete (the system asks to confirm), the setup record and location
//              already in a photo, and non-destructive edits saved as PhotoKit adjustment data so Photos shows
//              them and can revert them. Every open, load, save and failure writes an always-on log line with
//              the actual values ("review: …"); a save is read back and checked (self-check line on mismatch).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): reloadRejected
//               (the assistant connector's reject marks reach the review screen)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-review-hold): `all` (every photo of the source) and `assets` (those the filter shows, in its order;
//               ReviewFilter.swift), `appIDs` (photos in justScope's albums: the only ones a selection may delete),
//               flag/reject for a group in one change, the photos' files for Share
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 Review video frames): videos listed with the photos (E11), a video's setup record from its
//               QuickTime metadata, its file as an AVAsset, and a saved frame as a new photo in justScope's album
//

import AVFoundation
import CoreImage
import CoreLocation
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers

/// Always-on log lines of the review module, all starting "review: ".
enum ReviewLog {
    static func mark(_ text: String, level: DiagLevel? = nil, file: String = #fileID, line: Int = #line) {
        CaptureDiagnostics.mark("review: \(text)", level: level, file: file, line: line)
    }
    /// Short, stable reference to a library item for the log (the start of its local identifier).
    static func ref(_ asset: PHAsset) -> String { String(asset.localIdentifier.prefix(8)) }
    static func describe(_ error: Error) -> String {
        let e = error as NSError
        return "\(e.domain) \(e.code) \(e.localizedDescription)"
    }
    static func ms(since start: Date) -> Int { Int(Date().timeIntervalSince(start) * 1000) }
}

/// Where the browser takes its photos from.
enum ReviewSource: String, CaseIterable, Identifiable {
    case recent = "Recent"
    case album = "justScope album"
    case library = "All photos"
    var id: String { rawValue }
    /// Recent captures: photos taken in the last 24 hours, newest first.
    static let recentWindow: TimeInterval = 24 * 3600
    /// The source Review opens with: Recent, or in test mode the one named by -diagReviewSource (a raw value, e.g.
    /// "justScope album"; device test photonames.sh).
    static var initial: ReviewSource {
        guard CaptureDiagnostics.isEnabled, let raw = UserDefaults.standard.string(forKey: "diagReviewSource") else { return .recent }
        return ReviewSource(rawValue: raw) ?? .recent
    }
}

enum ReviewAccess: Equatable {
    case allowed, limited, denied, notDetermined
    init(_ s: PHAuthorizationStatus) {
        switch s {
        case .authorized: self = .allowed
        case .limited: self = .limited
        case .notDetermined: self = .notDetermined
        default: self = .denied
        }
    }
}

/// The setup record and place a photo already carries.
struct ReviewPhotoInfo: Equatable {
    var caption: String?
    var fields: [String: String] = [:]
    var framing: [String] = []
    var location: CLLocationCoordinate2D?
    var taken: Date?
    var pixelWidth = 0, pixelHeight = 0
    var isEdited = false

    static func == (a: Self, b: Self) -> Bool {
        a.caption == b.caption && a.fields == b.fields && a.framing == b.framing && a.taken == b.taken
            && a.location?.latitude == b.location?.latitude && a.location?.longitude == b.location?.longitude
            && a.pixelWidth == b.pixelWidth && a.pixelHeight == b.pixelHeight && a.isEdited == b.isEdited
    }
}

enum ReviewError: LocalizedError {
    case noImage(String), noEditingInput(String), render(String)
    var errorDescription: String? {
        switch self {
        case .noImage(let s), .noEditingInput(let s), .render(let s): return s
        }
    }
}

@MainActor
final class ReviewPhotoLibrary: ObservableObject {
    @Published private(set) var access = ReviewAccess(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    /// The photos shown: those of the source that pass the filter, in its order (all of them when no filter is set).
    @Published private(set) var assets: [PHAsset] = []
    /// Every photo of the source, newest first.
    @Published private(set) var all: [PHAsset] = []
    /// The photos in justScope's own albums (any source): a selection deletes only these (controller 2026-12-25).
    @Published private(set) var appIDs: Set<String> = []
    /// The grid's filter; nil shows `all` as it is (the assistant connector's library has none).
    private(set) var filter: ReviewFilterState?
    @Published private(set) var source = ReviewSource.recent
    @Published private(set) var albumMissing = false
    @Published private(set) var rejected: Set<String>

    private static let rejectedKey = "reviewRejectedIDs"
    let imageManager = PHCachingImageManager()

    /// Videos listed too (the review screen, E11). Off for the other users (the assistant connector, the shutter's
    /// last-photo hold), which act on photos only.
    let includesVideos: Bool

    init(includesVideos: Bool = false) {
        self.includesVideos = includesVideos
        rejected = Set(UserDefaults.standard.stringArray(forKey: Self.rejectedKey) ?? [])
    }

    /// Reads the reject marks again (another library instance, e.g. the assistant connector's, changed them).
    func reloadRejected() {
        rejected = Set(UserDefaults.standard.stringArray(forKey: Self.rejectedKey) ?? [])
    }

    // MARK: Access and browsing

    func requestAccess() async {
        let before = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        let after = before == .notDetermined ? await PHPhotoLibrary.requestAuthorization(for: .readWrite) : before
        access = ReviewAccess(after)
        ReviewLog.mark("photos access \(Self.name(before)) -> \(Self.name(after))",
                       level: access == .denied ? .warning : nil)
    }

    func open(_ source: ReviewSource) async {
        let start = Date()
        if access == .notDetermined { await requestAccess() }
        self.source = source
        guard access == .allowed || access == .limited else {
            assets = []
            ReviewLog.mark("open \(source.rawValue) FAILED: photos access \(access)", level: .error)
            return
        }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        // Photos, and videos when wanted (E11: videos open in the frame viewer, ReviewVideoView). Without videos the
        // second type is images again, so one predicate serves both.
        let image = PHAssetMediaType.image.rawValue
        let video = includesVideos ? PHAssetMediaType.video.rawValue : image
        options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d", image, video)
        var result: PHFetchResult<PHAsset>?
        var albumAssets: [PHAsset]?
        var albumCount = 0
        albumMissing = false
        switch source {
        case .library:
            result = PHAsset.fetchAssets(with: options)
        case .recent:
            options.predicate = NSPredicate(format: "(mediaType == %d OR mediaType == %d) AND creationDate > %@",
                                            image, video, Date().addingTimeInterval(-ReviewSource.recentWindow) as NSDate)
            result = PHAsset.fetchAssets(with: options)
        case .album:
            // Every justScope album: "justScope", each session's "justScope – …", and "justScope Tests" (2026-12-17).
            let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
            var found: [PHAssetCollection] = []
            albums.enumerateObjects { c, _, _ in
                if PhotoNamePattern.isAppAlbum(c.localizedTitle) { found.append(c) }
            }
            albumMissing = found.isEmpty
            albumCount = found.count
            var seen = Set<String>()
            var merged: [PHAsset] = []
            for album in found {
                PHAsset.fetchAssets(in: album, options: options).enumerateObjects { a, _, _ in
                    if seen.insert(a.localIdentifier).inserted { merged.append(a) }
                }
            }
            albumAssets = merged.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        }
        var list: [PHAsset] = albumAssets ?? []
        result?.enumerateObjects { a, _, _ in list.append(a) }
        all = list
        appIDs = source == .album ? Set(list.map(\.localIdentifier)) : Self.appAlbumIDs()
        applyFilter(filter, index: nil)
        let newest = list.first?.creationDate.map { "newest taken \(Int(Date().timeIntervalSince($0))) s ago" } ?? "none"
        let videos = list.filter { $0.mediaType == .video }.count
        // "N photo(s)" right after the colon: Tools/DeviceTests/photonames.sh reads it.
        ReviewLog.mark("open \(source.rawValue): \(list.count - videos) photo(s), \(videos) video(s), \(newest), access \(access)"
                       + (source == .album ? (albumMissing ? ", no justScope album found" : ", from \(albumCount) justScope album(s)") : "")
                       + ", \(ReviewLog.ms(since: start)) ms")
    }

    /// Every photo in justScope's albums ("justScope", "justScope – <session>", "justScope Tests").
    static func appAlbumIDs() -> Set<String> {
        var ids = Set<String>()
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).enumerateObjects { c, _, _ in
            guard PhotoNamePattern.isAppAlbum(c.localizedTitle) else { return }
            PHAsset.fetchAssets(in: c, options: nil).enumerateObjects { a, _, _ in ids.insert(a.localIdentifier) }
        }
        return ids
    }

    /// What the library knows of a photo without reading it (date, place, marks), for the filter.
    func facts(_ a: PHAsset) -> ReviewPhotoFacts {
        ReviewPhotoFacts(id: a.localIdentifier, date: a.creationDate, latitude: a.location?.coordinate.latitude,
                         longitude: a.location?.coordinate.longitude, flagged: a.isFavorite, rejected: isRejected(a),
                         isVideo: a.mediaType == .video)
    }

    /// Shows the photos `filter` lets through (nil: all, newest first). `index`: the photo index (ReviewPhotoIndex).
    func applyFilter(_ filter: ReviewFilterState?, index: [String: ReviewIndexEntry]?) {
        self.filter = filter
        guard let filter, filter.isActive || !filter.newestFirst else {
            assets = all
            return
        }
        let entries = index ?? ReviewPhotoIndex.shared.entries
        let byID = Dictionary(all.map { ($0.localIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        let ids = ReviewFilter.apply(all.map { (facts($0), entries[$0.localIdentifier]) }, filter, now: Date())
        assets = ids.compactMap { byID[$0] }
    }

    // MARK: Loading

    /// The photo fitted into `size` points' worth of pixels, or at full size when `size` is nil (100 %).
    func image(for asset: PHAsset, fitting size: CGSize?) async -> UIImage? {
        let start = Date()
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.resizeMode = .exact
        let target = size ?? PHImageManagerMaximumSize
        let (image, info) = await withCheckedContinuation { (c: CheckedContinuation<(UIImage?, [AnyHashable: Any]?), Never>) in
            imageManager.requestImage(for: asset, targetSize: target, contentMode: .aspectFit, options: options) { img, info in
                c.resume(returning: (img, info))
            }
        }
        let what = size.map { "fitted \(Int($0.width))x\(Int($0.height))" } ?? "100 %"
        if let image {
            ReviewLog.mark("load \(ReviewLog.ref(asset)) \(what): \(Int(image.size.width * image.scale))x\(Int(image.size.height * image.scale)) px of \(asset.pixelWidth)x\(asset.pixelHeight), \(ReviewLog.ms(since: start)) ms")
        } else {
            let error = (info?[PHImageErrorKey] as? Error).map(ReviewLog.describe) ?? "no error given"
            let cancelled = (info?[PHImageCancelledKey] as? Bool) == true
            ReviewLog.mark("load \(ReviewLog.ref(asset)) \(what) FAILED: \(error)\(cancelled ? ", cancelled" : ""), in iCloud only: \((info?[PHImageResultIsInCloudKey] as? Bool) == true)", level: .error)
        }
        return image
    }

    /// The setup record (from the photo's own metadata) and its location, when present.
    func info(for asset: PHAsset) async -> ReviewPhotoInfo {
        var info = ReviewPhotoInfo(location: asset.location?.coordinate, taken: asset.creationDate,
                                   pixelWidth: asset.pixelWidth, pixelHeight: asset.pixelHeight)
        info.isEdited = PHAssetResource.assetResources(for: asset).contains { $0.type == .adjustmentData }
        if asset.mediaType == .video {
            // A video's setup record is in its QuickTime metadata (SetupRecord.quickTimeMetadata).
            let av = await Self.avAsset(for: asset, purpose: "info")
            if let av {
                let r = await VideoSetupRecord.read(av)
                info.caption = r.caption; info.fields = r.fields; info.framing = r.framingFields
            }
            ReviewLog.mark("info \(ReviewLog.ref(asset)) (video): setup record \(info.fields.isEmpty ? "none" : "\(info.fields.count) field(s)"), location \(info.location == nil ? "none" : "present"), edited \(info.isEdited), \(String(format: "%.2f", asset.duration)) s",
                           level: av == nil ? .error : nil)
            return info
        }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.version = .original
        let data: Data? = await withCheckedContinuation { c in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { d, _, _, _ in c.resume(returning: d) }
        }
        if let data {
            let read = SetupRecord.readFields(from: data)
            info.caption = read.caption; info.fields = read.fields; info.framing = read.framingFields
        }
        ReviewLog.mark("info \(ReviewLog.ref(asset)): setup record \(info.fields.isEmpty ? "none" : "\(info.fields.count) field(s)"), location \(info.location == nil ? "none" : "present"), edited \(info.isEdited), original \(data?.count ?? -1) bytes",
                       level: data == nil ? .error : nil)
        return info
    }

    // MARK: Videos (E11)

    /// The video's file as an AVAsset (its current version, from iCloud when needed). Nil, with an error line, when
    /// Photos can't give it. Any thread (the photo index reads videos' records off the main thread).
    nonisolated static func avAsset(for asset: PHAsset, purpose: String) async -> AVAsset? {
        let start = Date()
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.version = .current
        let (av, info) = await withCheckedContinuation { (c: CheckedContinuation<(AVAsset?, [AnyHashable: Any]?), Never>) in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { a, _, info in c.resume(returning: (a, info)) }
        }
        if av == nil {
            let error = (info?[PHImageErrorKey] as? Error).map(ReviewLog.describe) ?? "no error given"
            ReviewLog.mark("video \(ReviewLog.ref(asset)) file for \(purpose) FAILED: \(error), in iCloud only: \((info?[PHImageResultIsInCloudKey] as? Bool) == true), \(ReviewLog.ms(since: start)) ms",
                           level: .error)
        }
        return av
    }

    /// Saves a frame photo (VideoFrameRecord.encode's bytes) as a new Photos item named `name`, with the video's
    /// location and the frame's moment as its date, then files it in justScope's album as every saved photo is
    /// (PhotoAlbums). Returns the new item's identifier; throws PhotoKit's error.
    func saveFramePhoto(_ data: Data, heic: Bool, name: String, location: CLLocation?, date: Date?) async throws -> String {
        let created = JustTakenCheck.IDBox()
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = name + (heic ? ".heic" : ".jpg")
            options.uniformTypeIdentifier = (heic ? UTType.heic : UTType.jpeg).identifier
            request.addResource(with: .photo, data: data, options: options)
            if let location { request.location = location }
            if let date { request.creationDate = date }
            created.add(request.placeholderForCreatedAsset?.localIdentifier)
        }
        guard let id = created.values.first else { throw ReviewError.render("Photos gave the new photo no identifier.") }
        // Test launches: remembered, so the device test deletes exactly what it made.
        PhotoLibrary.recordTestPhotos([id], capture: nil)
        await PhotoAlbums.file([id], name: name, settings: TransferSettings.load())
        return id
    }

    // MARK: Flag, reject, delete

    func isRejected(_ asset: PHAsset) -> Bool { rejected.contains(asset.localIdentifier) }

    func setRejected(_ asset: PHAsset, _ value: Bool) {
        if value { rejected.insert(asset.localIdentifier) } else { rejected.remove(asset.localIdentifier) }
        UserDefaults.standard.set(Array(rejected), forKey: Self.rejectedKey)
        ReviewLog.mark("reject \(ReviewLog.ref(asset)): \(value), \(rejected.count) rejected in all")
    }

    /// Reject (or keep) several photos at once.
    func setRejected(_ list: [PHAsset], _ value: Bool) {
        for a in list { if value { rejected.insert(a.localIdentifier) } else { rejected.remove(a.localIdentifier) } }
        UserDefaults.standard.set(Array(rejected), forKey: Self.rejectedKey)
        ReviewLog.mark("reject \(list.count) photo(s): \(value), \(rejected.count) rejected in all")
    }

    /// Flag (or unflag) several photos in one Photos change.
    func setFlagged(_ list: [PHAsset], _ value: Bool) async {
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for a in list { PHAssetChangeRequest(for: a).isFavorite = value }
            }
            ReviewLog.mark("flag \(list.count) photo(s): \(value)")
        } catch {
            ReviewLog.mark("flag \(list.count) photo(s) \(value) FAILED: \(ReviewLog.describe(error))", level: .error)
        }
        for a in list { _ = refreshed(a) }
    }

    /// The photos' files (current version, original names) in a temporary folder, for the share sheet.
    func shareFiles(_ list: [PHAsset]) async -> [URL] {
        let start = Date()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ReviewShare-\(UUID().uuidString.prefix(8))")
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) } catch {
            ReviewLog.mark("share: temporary folder FAILED: \(ReviewLog.describe(error))", level: .error)
            return []
        }
        var urls: [URL] = []
        for (i, a) in list.enumerated() {
            if a.mediaType == .video {
                // A video: its file as it is in Photos (the edited one when edited), under its own name.
                let resources = PHAssetResource.assetResources(for: a)
                guard let r = resources.first(where: { $0.type == .fullSizeVideo }) ?? resources.first(where: { $0.type == .video }) else {
                    ReviewLog.mark("share: video \(ReviewLog.ref(a)) has no file in Photos", level: .error)
                    continue
                }
                let url = dir.appendingPathComponent(r.originalFilename.isEmpty ? "video-\(i + 1).mov" : r.originalFilename)
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = true
                do {
                    try await PHAssetResourceManager.default().writeData(for: r, toFile: url, options: options)
                    urls.append(url)
                } catch {
                    ReviewLog.mark("share: write video \(ReviewLog.ref(a)) FAILED: \(ReviewLog.describe(error))", level: .error)
                }
                continue
            }
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.version = .current
            let (data, uti): (Data?, String?) = await withCheckedContinuation { c in
                PHImageManager.default().requestImageDataAndOrientation(for: a, options: options) { d, u, _, _ in c.resume(returning: (d, u)) }
            }
            guard let data else { continue }
            let ext = uti.flatMap { UTType($0)?.preferredFilenameExtension } ?? "jpg"
            var base = PHAssetResource.assetResources(for: a).first?.originalFilename ?? "photo-\(i + 1)"
            if let dot = base.lastIndex(of: ".") { base = String(base[..<dot]) }
            let url = dir.appendingPathComponent("\(base).\(ext)")
            do { try data.write(to: url); urls.append(url) } catch {
                ReviewLog.mark("share: write \(ReviewLog.ref(a)) FAILED: \(ReviewLog.describe(error))", level: .error)
            }
        }
        ReviewLog.mark("share: \(urls.count) of \(list.count) photo(s) ready, \(ReviewLog.ms(since: start)) ms",
                       level: urls.count == list.count ? nil : .error)
        return urls
    }

    /// Flag = Photos' Favourite, so it shows in Photos on every device. Returns the refreshed asset.
    func setFlagged(_ asset: PHAsset, _ value: Bool) async -> PHAsset {
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest(for: asset).isFavorite = value
            }
            ReviewLog.mark("flag \(ReviewLog.ref(asset)): \(value)")
        } catch {
            ReviewLog.mark("flag \(ReviewLog.ref(asset)) \(value) FAILED: \(ReviewLog.describe(error))", level: .error)
        }
        return refreshed(asset)
    }

    enum DeleteOutcome: Equatable { case deleted, cancelled, failed(ref: String) }

    /// Deletes through PhotoKit (the system asks to confirm; items go to Recently Deleted). A failure carries a short
    /// reference that is also in the log line, so the message on screen can be matched to it.
    func deleteOutcome(_ list: [PHAsset]) async -> DeleteOutcome {
        if await delete(list) { return .deleted }
        guard let e = lastDeleteError else { return .cancelled }
        let ref = String(UUID().uuidString.prefix(6))
        ReviewLog.mark("delete \(list.count) photo(s) FAILED, ref \(ref): \(ReviewLog.describe(e))", level: .error)
        return .failed(ref: ref)
    }

    /// The last delete's error (nil when it worked or the user cancelled).
    private var lastDeleteError: Error?

    /// Deletes through PhotoKit; the system shows its own confirmation. Returns true when deleted.
    func delete(_ list: [PHAsset]) async -> Bool {
        lastDeleteError = nil
        let refs = list.map(ReviewLog.ref).joined(separator: ",")
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(list as NSArray)
            }
            let gone = Set(list.map(\.localIdentifier))
            assets.removeAll { gone.contains($0.localIdentifier) }
            all.removeAll { gone.contains($0.localIdentifier) }
            appIDs.subtract(gone)
            ReviewPhotoIndex.shared.remove(Array(gone))
            rejected.subtract(gone)
            UserDefaults.standard.set(Array(rejected), forKey: Self.rejectedKey)
            ReviewLog.mark("delete \(list.count) photo(s) [\(refs)]: done")
            return true
        } catch {
            let cancelled = (error as NSError).domain == PHPhotosErrorDomain && (error as NSError).code == PHPhotosError.userCancelled.rawValue
            lastDeleteError = cancelled ? nil : error
            ReviewLog.mark("delete \(list.count) photo(s) [\(refs)] \(cancelled ? "cancelled by user" : "FAILED: \(ReviewLog.describe(error))")",
                           level: cancelled ? nil : .error)
            return false
        }
    }

    func refreshed(_ asset: PHAsset) -> PHAsset {
        let fresh = PHAsset.fetchAssets(withLocalIdentifiers: [asset.localIdentifier], options: nil).firstObject ?? asset
        if let i = assets.firstIndex(where: { $0.localIdentifier == asset.localIdentifier }) { assets[i] = fresh }
        if let i = all.firstIndex(where: { $0.localIdentifier == asset.localIdentifier }) { all[i] = fresh }
        return fresh
    }

    // MARK: Edits

    /// What the editor starts from: the original (when the edits are ours) and the edits already saved.
    struct EditingStart {
        let input: PHContentEditingInput
        let edits: PhotoEdits
        /// True when the photo carries Photos' (or another app's) edits; the app then edits on top of them.
        let foreignEdits: Bool
    }

    func editingStart(for asset: PHAsset) async throws -> EditingStart {
        let start = Date()
        let options = PHContentEditingInputRequestOptions()
        options.isNetworkAccessAllowed = true
        options.canHandleAdjustmentData = { $0.formatIdentifier == PhotoEdits.formatIdentifier && $0.formatVersion == PhotoEdits.formatVersion }
        let input: PHContentEditingInput? = await withCheckedContinuation { c in
            asset.requestContentEditingInput(with: options) { input, _ in c.resume(returning: input) }
        }
        guard let input, input.fullSizeImageURL != nil else {
            ReviewLog.mark("edit open \(ReviewLog.ref(asset)) FAILED: no editing input (no full-size image)", level: .error)
            throw ReviewError.noEditingInput("The photo couldn't be opened for editing.")
        }
        var edits = PhotoEdits.none
        var foreign = false
        if let data = input.adjustmentData {
            if data.formatIdentifier == PhotoEdits.formatIdentifier, data.formatVersion == PhotoEdits.formatVersion {
                do { edits = try PhotoEdits.decoded(from: data.data) } catch {
                    ReviewLog.mark("edit open \(ReviewLog.ref(asset)): saved edits unreadable (\(ReviewLog.describe(error))); starting from none", level: .error)
                }
            } else {
                foreign = true
            }
        }
        ReviewLog.mark("edit open \(ReviewLog.ref(asset)): \(edits.summary)\(foreign ? ", on top of other edits (\(input.adjustmentData?.formatIdentifier ?? "?"))" : ""), \(ReviewLog.ms(since: start)) ms")
        return EditingStart(input: input, edits: edits, foreignEdits: foreign)
    }

    /// Renders the edits at full size and saves them as the photo's new version. Photos keeps the original.
    func save(_ edits: PhotoEdits, from start: EditingStart, asset: PHAsset) async throws -> PHAsset {
        let begin = Date()
        let input = start.input
        let output = PHContentEditingOutput(contentEditingInput: input)
        output.adjustmentData = PHAdjustmentData(formatIdentifier: PhotoEdits.formatIdentifier,
                                                 formatVersion: PhotoEdits.formatVersion, data: try edits.encoded())
        let type = output.defaultRenderedContentType ?? .jpeg
        let url = try output.renderedContentURL(for: type)
        let bytes: Int
        do {
            bytes = try ReviewRenderer.render(edits, from: input.fullSizeImageURL!, to: url, type: type)
        } catch {
            ReviewLog.mark("save \(ReviewLog.ref(asset)) FAILED rendering: \(ReviewLog.describe(error)); \(edits.summary)", level: .error)
            throw error
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest(for: asset).contentEditingOutput = output
            }
        } catch {
            ReviewLog.mark("save \(ReviewLog.ref(asset)) FAILED in Photos: \(ReviewLog.describe(error)); \(edits.summary)", level: .error)
            throw error
        }
        let fresh = refreshed(asset)
        ReviewLog.mark("save \(ReviewLog.ref(asset)): \(edits.summary), \(type.preferredFilenameExtension ?? type.identifier) \(bytes) bytes, \(ReviewLog.ms(since: begin)) ms")
        await checkSaved(fresh, expected: edits)
        return fresh
    }

    /// Back to the original in Photos (all edits, including Photos' own).
    func revert(_ asset: PHAsset) async -> PHAsset {
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest(for: asset).revertAssetContentToOriginal()
            }
            ReviewLog.mark("revert \(ReviewLog.ref(asset)): done")
        } catch {
            ReviewLog.mark("revert \(ReviewLog.ref(asset)) FAILED: \(ReviewLog.describe(error))", level: .error)
        }
        return refreshed(asset)
    }

    /// Self-check: reads the saved adjustment data back and compares it with what was saved.
    private func checkSaved(_ asset: PHAsset, expected: PhotoEdits) async {
        guard let back = try? await editingStart(for: asset) else {
            ReviewLog.mark("log self-check: save check \(ReviewLog.ref(asset)): could not read the saved edit back", level: .error)
            return
        }
        if back.edits == expected && !back.foreignEdits {
            ReviewLog.mark("save check \(ReviewLog.ref(asset)): adjustment data read back matches")
        } else {
            ReviewLog.mark("log self-check: save check \(ReviewLog.ref(asset)): read back \(back.edits.summary), expected \(expected.summary)", level: .error)
        }
    }

    private static func name(_ s: PHAuthorizationStatus) -> String {
        switch s {
        case .authorized: return "full"
        case .limited: return "limited"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "not asked"
        @unknown default: return "unknown \(s.rawValue)"
        }
    }
}
