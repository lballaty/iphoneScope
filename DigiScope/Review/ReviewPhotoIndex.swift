//
// File: DigiScope/Review/ReviewPhotoIndex.swift
// Description: Review's photo index (Design/Review-Select-And-Filter.md §3): photo id -> the fields of the setup
//              record justScope wrote into the photo (SetupRecord XMP: caption, record fields, framing list; CaptureGeo
//              aim fields), read once per photo off the main thread, in batches of 12, newest first, and kept in a
//              small JSON file (Application Support/ReviewPhotoIndex.json). Incremental: when Review lists photos,
//              new and changed photos (later modification date) are read, photos gone from the whole library are
//              dropped (ReviewIndexMerge). Only photos justScope took (its albums, or a justScope_ name) have their
//              data read; others get an entry from their name alone, so "All photos" never downloads a whole iCloud
//              library. ⋯ → "Rebuild photo index" reads everything again. Logged: counts, sizes and times, never names.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-25
// Last Updated By: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 Review video frames): justScope's videos indexed from their QuickTime setup record (E11)
//

import Foundation
import Photos

@MainActor
final class ReviewPhotoIndex: ObservableObject {
    static let shared = ReviewPhotoIndex()

    @Published private(set) var entries: [String: ReviewIndexEntry] = [:]
    /// Reading now: done of total (the panel shows "Indexing X of Y…"); nil when idle.
    @Published private(set) var progress: (done: Int, total: Int)?
    /// Bumped after each batch, so the grid re-applies the filter.
    @Published private(set) var revision = 0

    static let batchSize = 12
    private var queue: [String] = []
    private var assetsByID: [String: PHAsset] = [:]
    private var appIDs: Set<String> = []
    private var worker: Task<Void, Never>?
    private var loaded = false
    private var runStart = Date()
    private var runRead = 0

    private static var fileURL: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("ReviewPhotoIndex.json")
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let start = Date()
        guard let url = Self.fileURL, let data = try? Data(contentsOf: url) else {
            ReviewLog.mark("index: no saved index, starting empty")
            return
        }
        do {
            entries = try JSONDecoder().decode([String: ReviewIndexEntry].self, from: data)
            ReviewLog.mark("index: loaded \(entries.count) entr(ies), \(data.count) bytes, \(ReviewLog.ms(since: start)) ms")
        } catch {
            ReviewLog.mark("index: saved index unreadable (\(ReviewLog.describe(error))); starting empty", level: .error)
        }
    }

    private func save() {
        guard let url = Self.fileURL else {
            ReviewLog.mark("index save FAILED: no Application Support folder", level: .error)
            return
        }
        do {
            let data = try JSONEncoder().encode(entries)
            try data.write(to: url, options: .atomic)
        } catch {
            ReviewLog.mark("index save FAILED: \(ReviewLog.describe(error))", level: .error)
        }
    }

    /// Brings the index up to date with the photos Review lists. `complete`: the list is the whole library.
    /// `appIDs`: the photos in justScope's albums (their data is read).
    func update(with assets: [PHAsset], complete: Bool, appIDs: Set<String>) {
        loadIfNeeded()
        let plan = ReviewIndexMerge.plan(existing: entries, listed: assets.map { ($0.localIdentifier, $0.modificationDate) },
                                         complete: complete)
        if plan.dropped > 0 || plan.kept.count != entries.count {
            entries = plan.kept
            revision += 1
            save()
        }
        self.appIDs.formUnion(appIDs)
        for a in assets { assetsByID[a.localIdentifier] = a }
        let pending = Set(queue)
        let new = plan.toRead.filter { !pending.contains($0) }
        ReviewLog.mark("index: \(assets.count) listed, \(plan.kept.count) indexed, \(new.count) to read, \(plan.dropped) dropped (deleted)")
        guard !new.isEmpty else { return }
        queue.append(contentsOf: new)
        startWorker()
    }

    /// Reads every listed photo again (⋯ → Rebuild photo index).
    func rebuild(with assets: [PHAsset], appIDs: Set<String>) {
        loadIfNeeded()
        worker?.cancel(); worker = nil
        queue = []
        entries = [:]
        revision += 1
        save()
        ReviewLog.mark("index: rebuild requested for \(assets.count) photo(s)")
        update(with: assets, complete: true, appIDs: appIDs)
    }

    /// Photos deleted in Review: their entries go at once.
    func remove(_ ids: [String]) {
        var changed = false
        for id in ids where entries.removeValue(forKey: id) != nil { changed = true }
        queue.removeAll { ids.contains($0) }
        if changed { revision += 1; save() }
    }

    private func startWorker() {
        guard worker == nil else {
            progress = (progress?.done ?? 0, (progress?.done ?? 0) + queue.count)
            return
        }
        runStart = Date()
        runRead = 0
        progress = (0, queue.count)
        worker = Task { [weak self] in
            while let self, !Task.isCancelled, !self.queue.isEmpty {
                let ids = Array(self.queue.prefix(Self.batchSize))
                self.queue.removeFirst(ids.count)
                let jobs = ids.compactMap { id in self.assetsByID[id].map { ($0, self.appIDs.contains(id)) } }
                let read = await Task.detached(priority: .utility) { () -> [ReviewIndexEntry] in
                    var out: [ReviewIndexEntry] = []
                    for (asset, isApp) in jobs {
                        out.append(asset.mediaType == .video ? await Self.readVideo(asset, isApp: isApp) : Self.read(asset, isApp: isApp))
                    }
                    return out
                }.value
                guard !Task.isCancelled else { break }
                self.entries = ReviewIndexMerge.merged(self.entries, read)
                self.runRead += read.count
                self.progress = (self.runRead, self.runRead + self.queue.count)
                self.revision += 1
                self.save()
            }
            guard let self else { return }
            let withRecord = self.entries.values.filter(\.hasRecord).count
            ReviewLog.mark("index: read \(self.runRead) photo(s) in \(ReviewLog.ms(since: self.runStart)) ms; \(self.entries.count) indexed, \(withRecord) with a setup record")
            self.progress = nil
            self.worker = nil
            if !self.queue.isEmpty { self.startWorker() }
        }
    }

    /// One photo's entry (any thread). The data is read only for justScope's photos.
    nonisolated static func read(_ asset: PHAsset, isApp: Bool) -> ReviewIndexEntry {
        autoreleasepool {
            let resources = PHAssetResource.assetResources(for: asset)
            let fileName = resources.first { $0.type == .photo || $0.type == .video || $0.type == .fullSizePhoto }?.originalFilename
                ?? resources.first?.originalFilename
            let edited = resources.contains { $0.type == .adjustmentData }
            let hasRaw = resources.contains { $0.type == .alternatePhoto }
            let ours = isApp || (fileName.map { $0.hasPrefix("justScope_") || $0.hasPrefix("TEST_justScope_") } ?? false)
            var caption: String?, fields: [String: String] = [:], framing: [String] = []
            if ours {
                let options = PHImageRequestOptions()
                options.isSynchronous = true
                options.isNetworkAccessAllowed = true
                options.version = .original
                options.deliveryMode = .highQualityFormat
                var data: Data?
                PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { d, _, _, _ in data = d }
                if let data {
                    let r = SetupRecord.readFields(from: data)
                    caption = r.caption; fields = r.fields; framing = r.framingFields
                } else {
                    ReviewLog.mark("index: \(ReviewLog.ref(asset)) original not readable; listed without its setup record", level: .warning)
                }
            }
            return ReviewIndexEntry.make(id: asset.localIdentifier, modified: asset.modificationDate, fileName: fileName,
                                         caption: caption, fields: fields, framingFields: framing, edited: edited, hasRaw: hasRaw)
        }
    }

    /// One video's entry (any thread): justScope's videos carry the setup record as QuickTime metadata
    /// (VideoSetupRecord); others get an entry from their name alone, as photos do.
    nonisolated static func readVideo(_ asset: PHAsset, isApp: Bool) async -> ReviewIndexEntry {
        let resources = PHAssetResource.assetResources(for: asset)
        let fileName = resources.first { $0.type == .video }?.originalFilename ?? resources.first?.originalFilename
        let edited = resources.contains { $0.type == .adjustmentData }
        let ours = isApp || (fileName.map { $0.hasPrefix("justScope_") || $0.hasPrefix("TEST_justScope_") } ?? false)
        var record = VideoSetupRecord()
        if ours {
            if let av = await ReviewPhotoLibrary.avAsset(for: asset, purpose: "the photo index") {
                record = await VideoSetupRecord.read(av)
            } else {
                ReviewLog.mark("index: video \(ReviewLog.ref(asset)) not readable; listed without its setup record", level: .warning)
            }
        }
        return ReviewIndexEntry.make(id: asset.localIdentifier, modified: asset.modificationDate, fileName: fileName,
                                     caption: record.caption, fields: record.fields, framingFields: record.framingFields,
                                     edited: edited, hasRaw: false)
    }
}
