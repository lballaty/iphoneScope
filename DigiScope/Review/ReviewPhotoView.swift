//
// File: DigiScope/Review/ReviewPhotoView.swift
// Description: One photo in review: whole, or at 100 % (one photo pixel per screen pixel, scrollable, opening on
//              the centre); previous/next; flag (Photos' Favourite), reject, delete (the system asks to confirm);
//              the setup record and location the photo already carries; and Edit. Keyboard: left/right arrows,
//              F flag, X reject, Z 100 %, E edit, Command-Delete delete. Also the shared photo view used by
//              Compare.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02): Mac "Photo"
//               menu actions (ReviewCommands.swift), Compare with Next, Revert to Original with confirmation
//

import MapKit
import Photos
import SwiftUI

struct ReviewPhotoView: View {
    @ObservedObject var library: ReviewPhotoLibrary
    @State var index: Int
    /// Opens Compare with the photo at this index and the next one (from the browser's navigation).
    var compareWithNext: ((Int) -> Void)? = nil
    @State private var confirmRevert = false
    @State private var fullSize = false
    @State private var showInfo = false
    @State private var editing = false
    @State private var reloadToken = 0
    @Environment(\.dismiss) private var dismiss

    private var asset: PHAsset? { library.assets.indices.contains(index) ? library.assets[index] : nil }

    var body: some View {
        Group {
            if let asset {
                ReviewImageView(library: library, asset: asset, fullSize: fullSize, reloadToken: reloadToken)
                    .safeAreaInset(edge: .bottom) { actions(asset) }
            } else {
                ContentUnavailableView("Photo not available", systemImage: "photo")
                    .onAppear { ReviewLog.mark("photo view: index \(index) of \(library.assets.count) not available", level: .warning) }
            }
        }
        .navigationTitle(asset.map { shownTitle($0) } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { fullSize.toggle(); log("100 % \(fullSize ? "on" : "off")") } label: {
                    Text(fullSize ? "Fit" : "100%").monospacedDigit()
                }
                .accessibilityIdentifier("review.zoom100")
                .keyboardShortcut("z", modifiers: [])
                Button("Edit") { editing = true }
                    .disabled(asset == nil)
                    .accessibilityIdentifier("review.edit")
                    .reviewKey(.edit)
            }
        }
        .sheet(isPresented: $showInfo) {
            if let asset { ReviewInfoView(library: library, asset: asset) }
        }
        // Pushed in the same navigation stack (not a full-screen cover), so it gets the same space as the rest
        // of the module: a Mac window, an iPad, or the test's pinned 320 x 693 pt.
        .navigationDestination(isPresented: $editing) {
            if let asset { ReviewEditView(library: library, asset: asset) }
        }
        .onChange(of: editing) { _, open in if !open { reloadToken += 1 } }
        .onChange(of: index) { _, _ in fullSize = false; log("shown") }
        .onAppear { log("shown") }
        .confirmationDialog("Revert to the original? This removes every edit, also those made in Photos.",
                            isPresented: $confirmRevert, titleVisibility: .visible) {
            Button("Revert to Original", role: .destructive) {
                guard let asset else { return }
                Task { _ = await library.revert(asset); reloadToken += 1 }
            }
        }
        .reviewMenuActions(menuActions)
    }

    /// What the Mac's "Photo" menu can do for this photo (ReviewCommands.swift).
    private var menuActions: ReviewMenuActions {
        guard let asset else { return ReviewMenuActions() }
        let count = library.assets.count
        let rejected = library.isRejected(asset)
        return ReviewMenuActions(
            previous: index > 0 ? { index -= 1 } : nil,
            next: index < count - 1 ? { index += 1 } : nil,
            flag: { Task { _ = await library.setFlagged(asset, !asset.isFavorite) } },
            flagged: asset.isFavorite,
            reject: { library.setRejected(asset, !rejected) },
            rejected: rejected,
            compare: index < count - 1 ? compareWithNext.map { f in { f(index) } } : nil,
            edit: { editing = true },
            revert: { confirmRevert = true })
    }

    private func shownTitle(_ asset: PHAsset) -> String {
        String(localized: "\(index + 1) of \(library.assets.count)", comment: "Review: photo number of the photos shown")
    }

    private func actions(_ asset: PHAsset) -> some View {
        HStack(spacing: 0) {
            bar("Previous", "chevron.left", id: "review.previous", key: .previous) { index -= 1 }
                .disabled(index == 0)
            bar(asset.isFavorite ? "Unflag" : "Flag", asset.isFavorite ? "flag.fill" : "flag", id: "review.flag", key: .flag) {
                Task { _ = await library.setFlagged(asset, !asset.isFavorite) }
            }
            let rejected = library.isRejected(asset)
            bar(rejected ? "Keep" : "Reject", rejected ? "xmark.circle.fill" : "xmark.circle", id: "review.reject", key: .reject) {
                library.setRejected(asset, !rejected)
            }
            bar("Info", "info.circle", id: "review.info", key: .info) { showInfo = true }
            bar("Delete", "trash", id: "review.delete", key: .delete) {
                Task {
                    if await library.delete([asset]) {
                        if library.assets.isEmpty { dismiss() } else { index = min(index, library.assets.count - 1) }
                    }
                }
            }
            bar("Next", "chevron.right", id: "review.next", key: .next) { index += 1 }
                .disabled(index >= library.assets.count - 1)
        }
        .padding(.vertical, 4)
        .background(.bar)
    }

    private func bar(_ label: LocalizedStringResource, _ symbol: String, id: String, key: ReviewShortcut,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.title3)
                Text(label).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityIdentifier(id)
        .accessibilityLabel(Text(label))
        .reviewKey(key)
    }

    private func log(_ what: String) {
        guard let asset else { return }
        ReviewLog.mark("photo \(ReviewLog.ref(asset)) \(what): \(index + 1) of \(library.assets.count), \(asset.pixelWidth)x\(asset.pixelHeight), flagged \(asset.isFavorite), rejected \(library.isRejected(asset))")
    }
}

/// A photo fitted to the space, or at 100 % (one photo pixel per screen pixel) in a scroll view opening on the centre.
struct ReviewImageView: View {
    let library: ReviewPhotoLibrary
    let asset: PHAsset
    let fullSize: Bool
    var reloadToken = 0
    @State private var fitted: UIImage?
    @State private var full: UIImage?
    @State private var failed = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if fullSize {
                    if let full {
                        ScrollView([.horizontal, .vertical]) {
                            Image(uiImage: full)
                                .resizable()
                                .interpolation(.none)
                                .frame(width: full.size.width * full.scale / scale, height: full.size.height * full.scale / scale)
                        }
                        .defaultScrollAnchor(.center)
                        .accessibilityIdentifier("review.image.full")
                    } else {
                        ProgressView().tint(.white)
                    }
                } else if let fitted {
                    Image(uiImage: fitted).resizable().scaledToFit()
                        .accessibilityIdentifier("review.image.fitted")
                } else if failed {
                    Label("The photo couldn't be loaded.", systemImage: "exclamationmark.triangle").foregroundStyle(.white)
                } else {
                    ProgressView().tint(.white)
                }
            }
            .task(id: "\(asset.localIdentifier)-\(fullSize)-\(reloadToken)-\(Int(geo.size.width))") {
                if fullSize {
                    full = await library.image(for: asset, fitting: nil)
                    failed = full == nil
                } else {
                    let px = CGSize(width: max(geo.size.width, 1) * scale, height: max(geo.size.height, 1) * scale)
                    fitted = await library.image(for: asset, fitting: px)
                    failed = fitted == nil
                }
            }
        }
    }
}

/// The setup record and location a photo already carries.
struct ReviewInfoView: View {
    let library: ReviewPhotoLibrary
    let asset: PHAsset
    @State private var info: ReviewPhotoInfo?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let info {
                    Section("Photo") {
                        row("Taken", info.taken?.formatted(date: .abbreviated, time: .standard) ?? "–")
                        row("Size", "\(info.pixelWidth) × \(info.pixelHeight) px")
                        row("Edited", info.isEdited ? String(localized: "Yes") : String(localized: "No"), id: "review.info.edited")
                    }
                    Section("Setup record") {
                        // The photo's own setup record, as it was written when the photo was taken.
                        if let caption = info.caption { Text(verbatim: caption).font(.callout) }
                        if info.fields.isEmpty {
                            Text("This photo carries no setup record.").foregroundStyle(.secondary)
                        } else {
                            ForEach(info.fields.keys.sorted(), id: \.self) { recordRow($0, info.fields[$0] ?? "") }
                            ForEach(info.framing, id: \.self) { Text(verbatim: $0).font(.callout) }
                        }
                    }
                    .accessibilityIdentifier("review.info.setup")
                    Section("Location") {
                        if let c = info.location {
                            row("Position", "\(ShownNumber.fixed(c.latitude, decimals: 5)), \(ShownNumber.fixed(c.longitude, decimals: 5))")
                            Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 2000, longitudinalMeters: 2000))) {
                                Marker("", coordinate: c)
                            }
                            .frame(height: 180)
                        } else {
                            Text("This photo carries no location.").foregroundStyle(.secondary)
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("review.info.done") } }
        }
        .task { info = await library.info(for: asset) }
    }

    private func row(_ name: LocalizedStringResource, _ value: String, id: String? = nil) -> some View {
        LabeledContent {
            Text(verbatim: value).multilineTextAlignment(.trailing).textSelection(.enabled)
                .accessibilityIdentifier(id ?? "")
        } label: {
            Text(name)
        }
        .font(.callout)
    }

    /// A field of the photo's setup record: its name and value as recorded in the photo.
    private func recordRow(_ name: String, _ value: String) -> some View {
        LabeledContent {
            Text(verbatim: value).multilineTextAlignment(.trailing).textSelection(.enabled)
        } label: {
            Text(verbatim: name)
        }
        .font(.callout)
    }
}

/// Two photos side by side (stacked when the space is taller than wide), each fitted or at 100 %.
struct ReviewCompareView: View {
    @ObservedObject var library: ReviewPhotoLibrary
    let ids: (String, String)
    @State private var fullSize = false

    var body: some View {
        let pair = [ids.0, ids.1].compactMap { id in library.assets.first { $0.localIdentifier == id } }
        GeometryReader { geo in
            let layout = geo.size.width >= geo.size.height ? AnyLayout(HStackLayout(spacing: 2)) : AnyLayout(VStackLayout(spacing: 2))
            layout {
                ForEach(Array(pair.enumerated()), id: \.element.localIdentifier) { i, asset in
                    ReviewImageView(library: library, asset: asset, fullSize: fullSize)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("review.compare.\(i)")
                }
            }
            .onAppear {
                ReviewLog.mark("compare shown: \(pair.count) photo(s), \(geo.size.width >= geo.size.height ? "side by side" : "stacked"), \(Int(geo.size.width))x\(Int(geo.size.height)) pt",
                               level: pair.count == 2 ? nil : .error)
            }
        }
        .navigationTitle("Compare")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { fullSize.toggle(); ReviewLog.mark("compare 100 % \(fullSize ? "on" : "off")") } label: { Text(fullSize ? "Fit" : "100%") }
                .accessibilityIdentifier("review.zoom100")
                .keyboardShortcut("z", modifiers: [])
        }
    }
}
