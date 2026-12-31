//
// File: DigiScope/Review/ReviewSelectViews.swift
// Description: Review's choose-several views (Design/Review-Select-And-Filter.md §1): the bottom bar in select mode
//              ("N selected" with Delete, Flag, Reject, Share, Compare), the share sheet, Compare for 2–4 photos
//              (side by side or stacked for two, a 2 × 2 grid for three or four), and the short message line after an
//              action ("3 photos moved to Recently Deleted"). Fits 320 pt: five equal buttons, labels shrink to 70 %.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-25
// Last Updated By: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): select bar on Panel, message on the theme's chip
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               merge exposures): a sixth button, Merge (2–5 photos; VoiceOver "Merge exposures (experimental)")
//

import Photos
import SwiftUI
import UIKit

/// The bar under the grid in select mode.
struct ReviewSelectBar: View {
    let count: Int
    let hidden: Int
    let canCompare: Bool
    let canMerge: Bool
    let canDelete: Bool
    let allFlagged: Bool
    let allRejected: Bool
    var onDelete: () -> Void
    var onFlag: () -> Void
    var onReject: () -> Void
    var onShare: () -> Void
    /// The session log of the chosen photos (plan E18, SessionLog.swift): a CSV and a text summary.
    var onShareLog: () -> Void
    var onCompare: () -> Void
    var onMerge: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            Group {
                if hidden > 0 {
                    Text("\(count) selected, \(hidden) hidden by the filter")
                } else {
                    Text("\(count) selected")
                }
            }
            .font(.footnote.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityIdentifier("review.select.count")
            HStack(spacing: 0) {
                item("Delete", "trash", id: "review.select.delete", action: onDelete)
                    .disabled(!canDelete)
                item(allFlagged ? "Unflag" : "Flag", allFlagged ? "flag.slash" : "flag", id: "review.select.flag", action: onFlag)
                    .disabled(count == 0)
                item(allRejected ? "Keep" : "Reject", allRejected ? "arrow.uturn.backward.circle" : "xmark.circle",
                     id: "review.select.reject", action: onReject)
                    .disabled(count == 0)
                // Share offers the photos or their session log (plan E18): one button, so the bar keeps five places
                // and fits 320 pt in Czech.
                Menu {
                    Button(action: onShare) {
                        Label { Text("Photos", comment: "Review select bar, Share menu: share the chosen photos") }
                            icon: { Image(systemName: "photo.on.rectangle") }
                    }
                    .accessibilityIdentifier("review.select.share.photos")
                    Button(action: onShareLog) {
                        Label { Text("Session log", comment: "Review select bar, Share menu: a table and a text summary of the chosen photos (time, place, direction, setup)") }
                            icon: { Image(systemName: "list.bullet.rectangle") }
                    }
                    .accessibilityIdentifier("review.select.share.log")
                } label: {
                    itemLabel("Share", "square.and.arrow.up")
                }
                .accessibilityIdentifier("review.select.share")
                .accessibilityLabel(Text("Share"))
                .disabled(count == 0)
                item("Compare", "rectangle.split.2x1", id: "review.select.compare", action: onCompare)
                    .disabled(!canCompare)
                // Merge exposures (experimental), 2–5 photos: a short label in the bar, the full name for VoiceOver and
                // as the screen's title.
                item("Merge", "square.stack.3d.up", id: "review.select.merge", action: onMerge,
                     voiceOver: "Merge exposures (experimental)")
                    .disabled(!canMerge)
            }
        }
        .padding(.top, 4).padding(.bottom, 2)
        .background(.themePanel)
        .reviewTopBarItem("select bar")
    }

    private func item(_ label: LocalizedStringResource, _ symbol: String, id: String, action: @escaping () -> Void,
                      voiceOver: LocalizedStringResource? = nil) -> some View {
        Button(action: action) { itemLabel(label, symbol) }
        .accessibilityIdentifier(id)
        .accessibilityLabel(Text(voiceOver ?? label))
    }

    private func itemLabel(_ label: LocalizedStringResource, _ symbol: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).font(.title3)
            Text(label).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// The system share sheet for files.
struct ReviewShareSheet: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        vc.completionWithItemsHandler = { _, done, _, error in
            ReviewLog.mark(SessionLog.shareResult(fileCount: urls.count, completed: done, error: error),
                           level: error == nil ? nil : .error)
            // The temporary copies go once the sheet is done with them.
            if let dir = urls.first?.deletingLastPathComponent() { try? FileManager.default.removeItem(at: dir) }
        }
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// A short message over the bottom of the grid (results of a select-mode action); the caller clears it.
struct ReviewMessageLine: View {
    let text: String
    var body: some View {
        Text(verbatim: text)
            .font(.footnote)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(.themeText)
            .background(.themeChip, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12)
            .accessibilityIdentifier("review.message")
    }
}

/// Two to four photos together: two side by side (stacked when the space is taller than wide), three or four in a
/// 2 × 2 grid; each fitted or at 100 %.
struct ReviewCompareView: View {
    @ObservedObject var library: ReviewPhotoLibrary
    let ids: [String]
    @State private var fullSize = false

    var body: some View {
        let shown = ids.compactMap { id in library.all.first { $0.localIdentifier == id } ?? library.assets.first { $0.localIdentifier == id } }
        GeometryReader { geo in
            let wide = geo.size.width >= geo.size.height
            Group {
                if shown.count <= 2 {
                    let layout = wide ? AnyLayout(HStackLayout(spacing: 2)) : AnyLayout(VStackLayout(spacing: 2))
                    layout { cells(Array(shown.enumerated())) }
                } else {
                    VStack(spacing: 2) {
                        HStack(spacing: 2) { cells(Array(shown.enumerated()).prefix(2).map { $0 }) }
                        HStack(spacing: 2) { cells(Array(shown.enumerated()).dropFirst(2).map { $0 }) }
                    }
                }
            }
            .onAppear {
                ReviewLog.mark("compare shown: \(shown.count) of \(ids.count) photo(s), \(shown.count <= 2 ? (wide ? "side by side" : "stacked") : "2 x 2"), \(Int(geo.size.width))x\(Int(geo.size.height)) pt",
                               level: shown.count == ids.count && ReviewSelection.compareRange.contains(shown.count) ? nil : .error)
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

    @ViewBuilder private func cells(_ list: [(offset: Int, element: PHAsset)]) -> some View {
        ForEach(list, id: \.element.localIdentifier) { i, asset in
            ReviewImageView(library: library, asset: asset, fullSize: fullSize)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("review.compare.\(i)")
        }
    }
}
