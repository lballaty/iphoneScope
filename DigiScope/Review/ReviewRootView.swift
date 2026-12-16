//
// File: DigiScope/Review/ReviewRootView.swift
// Description: The review module's browser: recent captures, the app's own album or the whole Photos library,
//              as a grid of thumbnails that fits a 320 pt Display Zoom phone, an iPad and a Mac window. Tap a
//              photo to review it; "Compare" picks two to show side by side; rejected photos are marked and can
//              be deleted together (the system asks to confirm).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02): opened from the
//               shutter's photo icon (Done closes it); the remote's quick sharpness check as a toolbar button; photos
//               still in transfer shown as "arriving"; reloads when a just-taken photo lands (JustTakenCheck.swift)
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): the assistants
//               screen (More menu on the Mac, the Photo menu's command); shows a photo an assistant asks for; reloads
//               after an assistant's change (DigiScope/Connector/ConnectorCenter.swift)
//

import Photos
import SwiftUI

struct ReviewRootView: View {
    /// Which device shows it (ReviewRouting.swift): the camera phone, the remote, or the Mac.
    var device: ReviewRouting.Device = .mac
    /// Opened from the shutter's photo icon: closes it. Nil when it is the app's root (Mac, UI tests).
    var onClose: (() -> Void)? = nil
    /// Remote: today's quick sharpness check of the last photo (ReviewView), kept in every mode.
    var quickCheck: AnyView? = nil

    @StateObject private var library = ReviewPhotoLibrary()
    @ObservedObject private var justTaken = JustTakenCheck.shared
    @ObservedObject private var connector = ConnectorCenter.shared
    @State private var showQuickCheck = false
    @State private var source = ReviewSource.recent
    @State private var path: [ReviewRoute] = []
    @State private var comparing = false
    @State private var picked: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Picker("Photos from", selection: $source) {
                    ForEach(ReviewSource.allCases) { Text($0.shownName).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 8).padding(.vertical, 6)
                .accessibilityIdentifier("review.source")
                content
            }
            .navigationTitle("Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .navigationDestination(for: ReviewRoute.self) { route in
                switch route {
                case .photo(let index):
                    ReviewPhotoView(library: library, index: index, compareWithNext: { i in
                        guard library.assets.indices.contains(i + 1) else { return }
                        let a = library.assets[i].localIdentifier, b = library.assets[i + 1].localIdentifier
                        ReviewLog.mark("compare: \(a.prefix(8)) vs \(b.prefix(8)) (with next)")
                        path.append(.compare(a, b))
                    })
                case .compare(let a, let b): ReviewCompareView(library: library, ids: (a, b))
                case .connector: ConnectorScreen()
                }
            }
        }
        .task(id: source) { await library.open(source) }
        .onChange(of: justTaken.arrivals) { _, _ in Task { await library.open(source) } }
        // The assistant connector (DigiScope/Connector): its screen, a photo it asks to show, and its changes.
        .onChange(of: connector.showScreen) { _, show in if show { showConnectorScreen() } }
        .onChange(of: connector.openPhotoID) { _, id in if let id { showPhoto(id) } }
        .onChange(of: connector.libraryChanges) { _, _ in
            library.reloadRejected()
            Task { await library.open(source) }
        }
        .sheet(isPresented: $showQuickCheck) { quickCheck }
        .onAppear {
            ReviewLog.mark("module opened on the \(device.rawValue)\(onClose == nil ? "" : " from the photo icon")\(quickCheck == nil ? "" : ", quick check offered")")
            if connector.showScreen { showConnectorScreen() }
        }
    }

    private func showConnectorScreen() {
        connector.showScreen = false
        if path.last != .connector { path.append(.connector) }
    }

    /// open_photo: shows the photo, switching to All photos when the current source doesn't have it.
    private func showPhoto(_ id: String) {
        connector.openPhotoID = nil
        Task {
            if !library.assets.contains(where: { $0.localIdentifier == id }) {
                source = .library
                await library.open(.library)
            }
            guard let index = library.assets.firstIndex(where: { $0.localIdentifier == id }) else {
                ReviewLog.mark("connector open_photo \(id.prefix(8)) FAILED: not in the library", level: .error)
                return
            }
            path = [.photo(index)]
            ReviewLog.mark("connector open_photo \(id.prefix(8)): showing photo \(index + 1) of \(library.source.rawValue)")
        }
    }

    /// Remote: photos still in transfer, shown before the grid as "arriving" (not as missing).
    private var arrivingCount: Int { device == .remote && ReviewRouting.remoteShowsArriving ? justTaken.arriving.count : 0 }

    @ViewBuilder private var content: some View {
        switch library.access {
        case .denied:
            ContentUnavailableView {
                Label("No access to Photos", systemImage: "photo.badge.exclamationmark")
            } description: {
                Text("To review photos here, allow justScope full access to Photos in Settings.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            .accessibilityIdentifier("review.noAccess")
        default:
            if library.assets.isEmpty && arrivingCount == 0 {
                ContentUnavailableView { Label { Text(emptyTitle) } icon: { Image(systemName: "photo.on.rectangle") } }
                    description: { Text(emptyText) }
                    .accessibilityIdentifier("review.empty")
            } else {
                grid
            }
        }
    }

    private var emptyTitle: LocalizedStringResource {
        library.albumMissing ? "No justScope album" : "No photos"
    }
    private var emptyText: LocalizedStringResource {
        switch source {
        case .recent: return "No photos taken in the last 24 hours."
        case .album: return library.albumMissing ? "Photos has no album called “\(ReviewSource.albumTitle)”." : "The album is empty."
        case .library: return "The Photos library has no photos."
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92, maximum: 180), spacing: 3)], spacing: 3) {
                ForEach(0..<arrivingCount, id: \.self) { i in
                    Color.secondary.opacity(0.15)
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            VStack(spacing: 4) {
                                ProgressView()
                                Text("Arriving").font(.caption)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("review.arriving.\(i)")
                }
                ForEach(Array(library.assets.enumerated()), id: \.element.localIdentifier) { index, asset in
                    Button {
                        tapped(index, asset)
                    } label: {
                        ReviewThumbnail(library: library, asset: asset,
                                        picked: picked.contains(asset.localIdentifier),
                                        rejected: library.isRejected(asset))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("review.cell.\(index)")
                    .accessibilityLabel(shownCellLabel(index, asset))
                }
            }
            .padding(3)
        }
        .accessibilityIdentifier("review.grid")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if let onClose {
            ToolbarItem(placement: .topBarLeading) {
                Button("Done") { ReviewLog.mark("module closed on the \(device.rawValue)"); onClose() }
                    .accessibilityIdentifier("review.close")
            }
        }
        if quickCheck != nil {
            ToolbarItem(placement: .topBarLeading) {
                Button { showQuickCheck = true; ReviewLog.mark("quick check opened from the module") } label: {
                    Image(systemName: "scope").accessibilityLabel("Sharpness check")
                }
                .accessibilityIdentifier("review.quickCheck")
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if comparing {
                Button("Cancel") { comparing = false; picked = [] }
                    .accessibilityIdentifier("review.compareCancel")
            } else {
                Button("Compare") { comparing = true; picked = [] }
                    .disabled(library.assets.count < 2)
                    .accessibilityIdentifier("review.compare")
                    .reviewKey(.compare)
            }
            Menu {
                Button("Delete rejected (\(rejectedHere.count))", systemImage: "trash", role: .destructive) {
                    Task { _ = await library.delete(rejectedHere) }
                }
                .disabled(rejectedHere.isEmpty)
                .accessibilityIdentifier("review.deleteRejected")
                Button("Reload", systemImage: "arrow.clockwise") { Task { await library.open(source) } }
                if DeviceKind.isMac {
                    Button("Assistants…", systemImage: "sparkles") { connector.openScreen(from: "the review menu") }
                        .accessibilityIdentifier("review.assistants")
                }
            } label: {
                Image(systemName: "ellipsis.circle").accessibilityLabel("More")
            }
            .accessibilityIdentifier("review.more")
        }
        if comparing {
            ToolbarItem(placement: .bottomBar) {
                Text(picked.count == 1 ? "Pick one more photo" : "Pick two photos to compare")
                    .font(.footnote)
                    .accessibilityIdentifier("review.compareHint")
            }
        }
    }

    private var rejectedHere: [PHAsset] { library.assets.filter { library.isRejected($0) } }

    private func tapped(_ index: Int, _ asset: PHAsset) {
        guard comparing else { path.append(.photo(index)); return }
        let id = asset.localIdentifier
        if let i = picked.firstIndex(of: id) { picked.remove(at: i); return }
        picked.append(id)
        if picked.count == 2 {
            ReviewLog.mark("compare: \(picked.map { String($0.prefix(8)) }.joined(separator: " vs "))")
            path.append(.compare(picked[0], picked[1]))
            comparing = false
            picked = []
        }
    }

    /// VoiceOver label of a grid cell, in the phone's language.
    private func shownCellLabel(_ index: Int, _ asset: PHAsset) -> String {
        var parts = [String(localized: "Photo \(index + 1)", comment: "VoiceOver: a photo in the review grid")]
        if let d = asset.creationDate { parts.append(d.formatted(date: .abbreviated, time: .shortened)) }
        if asset.isFavorite { parts.append(String(localized: "flagged", comment: "VoiceOver: photo state in review")) }
        if library.isRejected(asset) { parts.append(String(localized: "rejected", comment: "VoiceOver: photo state in review")) }
        if picked.contains(asset.localIdentifier) { parts.append(String(localized: "picked", comment: "VoiceOver: photo picked for comparing")) }
        return parts.joined(separator: ", ")
    }
}

enum ReviewRoute: Hashable {
    case photo(Int)
    case compare(String, String)
    /// The assistants (connector) screen (DigiScope/Connector/ConnectorScreen.swift).
    case connector
}

struct ReviewThumbnail: View {
    let library: ReviewPhotoLibrary
    let asset: PHAsset
    let picked: Bool
    let rejected: Bool
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        Color.secondary.opacity(0.15)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                // The filled picture is cut to the square: its layout frame stays the cell's, so the cell's
                // touch area and accessibility frame never spill into its neighbours (found by the UI test
                // at 320 pt, 2026-12-14: cell frame 136 pt wide in a 92 pt column).
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                        .clipped()
                        .accessibilityHidden(true)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 2) {
                    if asset.isFavorite { Image(systemName: "flag.fill").foregroundStyle(.yellow) }
                    if rejected { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                }
                .font(.caption).padding(4).shadow(radius: 1)
            }
            .overlay { if picked { RoundedRectangle(cornerRadius: 2).stroke(Color.accentColor, lineWidth: 4) } }
            .opacity(rejected ? 0.55 : 1)
            .task(id: asset.localIdentifier) {
                let side = 180 * scale
                let options = PHImageRequestOptions()
                options.deliveryMode = .opportunistic
                options.isNetworkAccessAllowed = true
                library.imageManager.requestImage(for: asset, targetSize: CGSize(width: side, height: side),
                                                  contentMode: .aspectFill, options: options) { img, info in
                    if let img { image = img }
                    if img == nil, let error = info?[PHImageErrorKey] as? Error {
                        ReviewLog.mark("thumbnail \(ReviewLog.ref(asset)) FAILED: \(ReviewLog.describe(error))", level: .error)
                    }
                }
            }
    }
}
