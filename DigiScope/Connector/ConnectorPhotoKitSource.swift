//
// File: DigiScope/Connector/ConnectorPhotoKitSource.swift
// Description: The connector's photo source in the app: the review module's own PhotoKit code
//              (DigiScope/Review/ReviewPhotoLibrary.swift: sources, info and the setup record, flag = Photos'
//              Favourite, reject marks, non-destructive edits saved as PhotoKit adjustment data, revert) on its own
//              ReviewPhotoLibrary instance, so an assistant's reads never change what the review screen shows. After
//              a change it tells the review screen to reload (ConnectorCenter.libraryChanged); open_photo asks the
//              review screen to show the photo. It never asks for Photos access itself (an assistant must not raise
//              a system prompt): without access the tools answer no_photos_access. Every read and change is logged by
//              ReviewPhotoLibrary ("review: open …", "review: flag …", "review: save …", "review: revert …"), and
//              a change Photos did not keep is an error the assistant reads.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): show, flag,
//               reject, apply an edit, revert
//

import Photos

@MainActor
final class ConnectorPhotoKitSource: ConnectorPhotoSource {
    private let library = ReviewPhotoLibrary()

    private static func reviewSource(_ name: String) -> ReviewSource {
        switch name {
        case "album": return .album
        case "all": return .library
        default: return .recent
        }
    }

    private var accessText: String {
        switch ReviewAccess(PHPhotoLibrary.authorizationStatus(for: .readWrite)) {
        case .allowed: return "allowed"
        case .limited: return "limited"
        case .denied: return "denied"
        case .notDetermined: return "not asked"
        }
    }

    private var hasAccess: Bool {
        let a = ReviewAccess(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        return a == .allowed || a == .limited
    }

    private func asset(_ id: String) throws -> PHAsset {
        guard hasAccess else { throw ConnectorToolFailure.noPhotosAccess }
        // The review screen may have changed reject marks since: read them first, so a change here never
        // writes back an old set.
        library.reloadRejected()
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            throw ConnectorToolFailure.photoNotFound
        }
        return a
    }

    private static func notKept(_ what: String) -> ConnectorToolFailure {
        ConnectorToolFailure(code: "photos_did_not_keep", message: "Photos did not keep the \(what). Try it in justScope's review.")
    }

    func status() async -> ConnectorLibraryStatus {
        var s = ConnectorLibraryStatus(access: accessText, arriving: JustTakenCheck.shared.arriving.count)
        guard hasAccess else { return s }
        for name in ConnectorCatalog.sources {
            await library.open(Self.reviewSource(name))
            s.counts[name] = library.assets.count
            if name == "album" { s.albumMissing = library.albumMissing }
        }
        return s
    }

    func photos(source: String, limit: Int) async throws -> (list: [ConnectorPhotoSummary], total: Int) {
        guard hasAccess else { throw ConnectorToolFailure.noPhotosAccess }
        library.reloadRejected()
        await library.open(Self.reviewSource(source))
        if source == "album" && library.albumMissing { throw ConnectorToolFailure.albumMissing }
        let list = library.assets.prefix(limit).map(summary)
        return (Array(list), library.assets.count)
    }

    func setupRecord(photo id: String) async throws -> ConnectorSetupRecord {
        let a = try asset(id)
        let info = await library.info(for: a)
        var photo = summary(a)
        photo.edited = info.isEdited
        return ConnectorSetupRecord(photo: photo, caption: info.caption, fields: info.fields, framing: info.framing,
                                    hasPlace: info.location != nil)
    }

    func photo(_ id: String) async throws -> ConnectorPhotoSummary { summary(try asset(id)) }

    func show(_ id: String) async throws {
        _ = try asset(id)
        ConnectorCenter.shared.requestOpen(id)
    }

    func setFlagged(_ id: String, _ value: Bool) async throws -> ConnectorPhotoSummary {
        let fresh = await library.setFlagged(try asset(id), value)
        ConnectorCenter.shared.libraryChanged()
        guard fresh.isFavorite == value else { throw Self.notKept("flag") }
        return summary(fresh)
    }

    func setRejected(_ id: String, _ value: Bool) async throws -> ConnectorPhotoSummary {
        let a = try asset(id)
        library.setRejected(a, value)
        ConnectorCenter.shared.libraryChanged()
        return summary(a)
    }

    func applyEdit(_ id: String, _ change: ConnectorEditChange) async throws -> (photo: ConnectorPhotoSummary, edits: String) {
        let a = try asset(id)
        let start: ReviewPhotoLibrary.EditingStart
        do { start = try await library.editingStart(for: a) } catch {
            throw ConnectorToolFailure(code: "not_editable", message: "This photo can't be opened for editing: \(error.localizedDescription)")
        }
        var edits = start.edits
        if let v = change.exposureEV { edits.exposureEV = v }
        if let v = change.temperatureK { edits.temperatureShift = v }
        if let v = change.tint { edits.tint = v }
        if let v = change.vignette { edits.vignetteCorrection = v }
        if let v = change.colourFringe { edits.colourFringe = v }
        if let v = change.sharpening { edits.sharpening = v }
        if let v = change.noiseReduction { edits.noiseReduction = v }
        if let v = change.straightenDegrees { edits.straightenDegrees = v }
        if let h = change.haze { edits.haze = h == "low" ? .low : h == "high" ? .high : .off }
        let fresh: PHAsset
        do { fresh = try await library.save(edits, from: start, asset: a) } catch {
            ConnectorCenter.shared.libraryChanged()
            throw ConnectorToolFailure(code: "save_failed", message: "The edit was not saved: \(error.localizedDescription)")
        }
        ConnectorCenter.shared.libraryChanged()
        var s = summary(fresh)
        s.edited = true
        return (s, edits.summary)
    }

    func revert(_ id: String) async throws -> ConnectorPhotoSummary {
        let fresh = await library.revert(try asset(id))
        ConnectorCenter.shared.libraryChanged()
        let s = summary(fresh)
        guard !s.edited else { throw Self.notKept("revert") }
        return s
    }

    private func summary(_ asset: PHAsset) -> ConnectorPhotoSummary {
        ConnectorPhotoSummary(id: asset.localIdentifier, taken: asset.creationDate,
                              width: asset.pixelWidth, height: asset.pixelHeight,
                              favourite: asset.isFavorite, rejected: library.isRejected(asset),
                              edited: PHAssetResource.assetResources(for: asset).contains { $0.type == .adjustmentData })
    }
}
