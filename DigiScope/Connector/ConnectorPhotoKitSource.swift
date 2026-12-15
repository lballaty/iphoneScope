//
// File: DigiScope/Connector/ConnectorPhotoKitSource.swift
// Description: The connector's photo source in the app: the review module's own PhotoKit code
//              (DigiScope/Review/ReviewPhotoLibrary.swift: sources, info and the setup record, reject marks) on its
//              own ReviewPhotoLibrary instance, so an assistant's reads never change what the review screen shows.
//              It never asks for Photos access itself (an assistant must not raise a system prompt): without access
//              the tools answer no_photos_access. Every read is logged by ReviewPhotoLibrary ("review: open …",
//              "review: info …").
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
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
        await library.open(Self.reviewSource(source))
        if source == "album" && library.albumMissing { throw ConnectorToolFailure.albumMissing }
        let list = library.assets.prefix(limit).map(summary)
        return (Array(list), library.assets.count)
    }

    func setupRecord(photo id: String) async throws -> ConnectorSetupRecord {
        guard hasAccess else { throw ConnectorToolFailure.noPhotosAccess }
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            throw ConnectorToolFailure.photoNotFound
        }
        let info = await library.info(for: asset)
        var photo = summary(asset)
        photo.edited = info.isEdited
        return ConnectorSetupRecord(photo: photo, caption: info.caption, fields: info.fields, framing: info.framing,
                                    hasPlace: info.location != nil)
    }

    private func summary(_ asset: PHAsset) -> ConnectorPhotoSummary {
        ConnectorPhotoSummary(id: asset.localIdentifier, taken: asset.creationDate,
                              width: asset.pixelWidth, height: asset.pixelHeight,
                              favourite: asset.isFavorite, rejected: library.isRejected(asset),
                              edited: PHAssetResource.assetResources(for: asset).contains { $0.type == .adjustmentData })
    }
}
