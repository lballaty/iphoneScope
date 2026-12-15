//
// File: DigiScope/Review/ReviewRootView.swift
// Description: The review module's browser: recent captures, the app's own album or the whole Photos library,
//              as a grid of thumbnails that fits a 320 pt Display Zoom phone, an iPad and a Mac window. Tap a
//              photo to review it; "Compare" picks two to show side by side; rejected photos are marked and can
//              be deleted together (the system asks to confirm).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
//

import Photos
import SwiftUI

struct ReviewRootView: View {
    @StateObject private var library = ReviewPhotoLibrary()
    @State private var source = ReviewSource.recent
    @State private var path: [ReviewRoute] = []
    @State private var comparing = false
    @State private var picked: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Picker("Photos from", selection: $source) {
                    ForEach(ReviewSource.allCases) { Text($0.rawValue).tag($0) }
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
                case .photo(let index): ReviewPhotoView(library: library, index: index)
                case .compare(let a, let b): ReviewCompareView(library: library, ids: (a, b))
                }
            }
        }
        .task(id: source) { await library.open(source) }
    }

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
            if library.assets.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: "photo.on.rectangle", description: Text(emptyText))
                    .accessibilityIdentifier("review.empty")
            } else {
                grid
            }
        }
    }

    private var emptyTitle: String {
        library.albumMissing ? "No justScope album" : "No photos"
    }
    private var emptyText: String {
        switch source {
        case .recent: return "No photos taken in the last 24 hours."
        case .album: return library.albumMissing ? "Photos has no album called \"\(ReviewSource.albumTitle)\"." : "The album is empty."
        case .library: return "The Photos library has no photos."
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92, maximum: 180), spacing: 3)], spacing: 3) {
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
                    .accessibilityLabel(cellLabel(index, asset))
                }
            }
            .padding(3)
        }
        .accessibilityIdentifier("review.grid")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if comparing {
                Button("Cancel") { comparing = false; picked = [] }
                    .accessibilityIdentifier("review.compareCancel")
            } else {
                Button("Compare") { comparing = true; picked = [] }
                    .disabled(library.assets.count < 2)
                    .accessibilityIdentifier("review.compare")
                    .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            Menu {
                Button("Delete rejected (\(rejectedHere.count))", systemImage: "trash", role: .destructive) {
                    Task { _ = await library.delete(rejectedHere) }
                }
                .disabled(rejectedHere.isEmpty)
                .accessibilityIdentifier("review.deleteRejected")
                Button("Reload", systemImage: "arrow.clockwise") { Task { await library.open(source) } }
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

    private func cellLabel(_ index: Int, _ asset: PHAsset) -> String {
        var parts = ["Photo \(index + 1)"]
        if let d = asset.creationDate { parts.append(d.formatted(date: .abbreviated, time: .shortened)) }
        if asset.isFavorite { parts.append("flagged") }
        if library.isRejected(asset) { parts.append("rejected") }
        if picked.contains(asset.localIdentifier) { parts.append("picked") }
        return parts.joined(separator: ", ")
    }
}

enum ReviewRoute: Hashable {
    case photo(Int)
    case compare(String, String)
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
