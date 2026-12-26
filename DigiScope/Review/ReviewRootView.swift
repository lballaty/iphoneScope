//
// File: DigiScope/Review/ReviewRootView.swift
// Description: The review module's browser: recent captures, the app's own album or the whole Photos library,
//              as a grid of thumbnails that fits a 320 pt Display Zoom phone, an iPad and a Mac window. Tap a
//              photo to review it. Long-press a photo to choose several (select mode: Select all / none, Done; a
//              bar with Delete, Flag, Reject, Share and Compare for 2–4); ⋯ → "Search and filter…" opens the
//              slide-out panel; a "Filtered: X of Y ✕" line shows while a filter is set
//              (Design/Review-Select-And-Filter.md, the same as Android's Review).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02): opened from the
//               shutter's photo icon (Done closes it); the remote's quick sharpness check as a toolbar button; photos
//               still in transfer shown as "arriving"; reloads when a just-taken photo lands (JustTakenCheck.swift)
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): the assistants
//               screen (More menu on the Mac, the Photo menu's command); shows a photo an assistant asks for; reloads
//               after an assistant's change (DigiScope/Connector/ConnectorCenter.swift)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, review bar): the
//               source row is a FitSegments row (Recent · justScope · All), the title one line, Compare a symbol; the
//               top's layout self-check (ReviewTopBar / ReviewTopBarCheck) logs overlaps (operator: tabs overlapped at 320 pt)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-review-hold): select mode by long-press (no Select button), the select bar, Compare 2–4 moves
//               into it (the top bar's Compare symbol is gone), delete only justScope's own photos with a count
//               confirmation saying they go to Recently Deleted (controller 2026-12-25), search and filter panel,
//               "Filtered: X of Y ✕", the photo index (ReviewPhotoIndex), the long-press's one-time hint
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): background, light/dark, grid marks and selection in the theme's roles
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               Mac: ⋯ → Use this Mac as remote
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               device evidence): the top bar check leaves the Mac's title-bar toolbar items out (false overlaps)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               merge exposures): Merge in the select bar for 2–5 photos opens Merge exposures (MergeExposuresView);
//               ⋯ → "Merge exposures (experimental)…" starts select mode with a hint line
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
    @ObservedObject private var index = ReviewPhotoIndex.shared
    @ObservedObject private var justTaken = JustTakenCheck.shared
    @ObservedObject private var connector = ConnectorCenter.shared
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showQuickCheck = false
    @State private var source = ReviewSource.initial
    @State private var path: [ReviewRoute] = []
    @State private var selection = ReviewSelection()
    @State private var filter = ReviewRootView.savedFilter()
    @State private var showFilter = false
    @State private var pendingDelete: [PHAsset] = []
    @State private var skippedDelete = 0
    @State private var confirmDelete = false
    @State private var shareURLs: [URL] = []
    @State private var sharing = false
    @State private var message: String?
    @State private var messageTask: Task<Void, Never>?
    /// Select mode was started from ⋯ → Merge exposures: a hint line stays over the bar until select mode ends.
    @State private var mergeHint = false

    var body: some View {
        NavigationStack(path: $path) {
            HStack(spacing: 0) {
                mainColumn
                if showFilter && sizeClass == .regular {
                    Divider()
                    panel.frame(width: 340)
                }
            }
            .overlay(alignment: .trailing) {
                if showFilter && sizeClass != .regular {
                    GeometryReader { geo in
                        ZStack(alignment: .trailing) {
                            Rectangle().fill(.themeBackground.opacity(0.4)).ignoresSafeArea()
                                .onTapGesture { closeFilter() }
                                .accessibilityHidden(true)
                            panel.frame(width: min(geo.size.width * 0.85, 420))
                                .shadow(radius: 8)
                        }
                    }
                    .transition(.move(edge: .trailing))
                }
            }
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { ReviewTopBar.shared.screen($0) }
            .onChange(of: path.isEmpty, initial: true) { _, empty in
                // Back on the grid: checked again once the slide back has ended.
                if empty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if path.isEmpty { ReviewTopBar.shared.covered = false } }
                } else {
                    ReviewTopBar.shared.covered = true
                }
            }
            .onChange(of: selection.active, initial: true) { _, s in
                ReviewTopBar.shared.state = s ? "selecting" : (quickCheck != nil ? "browsing, with quick check" : "browsing")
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
                        ReviewLog.mark("compare: 2 photos (with next)")
                        path.append(.compare([a, b]))
                    })
                case .compare(let ids): ReviewCompareView(library: library, ids: ids)
                case .merge(let ids): MergeExposuresView(ids: ids)
                case .connector: ConnectorScreen()
                }
            }
        }
        .task(id: source) { await reload() }
        .onChange(of: source) { _, _ in if selection.active { endSelect("source changed") } }
        .onChange(of: justTaken.arrivals) { _, _ in Task { await reload() } }
        // The assistant connector (DigiScope/Connector): its screen, a photo it asks to show, and its changes.
        .onChange(of: connector.showScreen) { _, show in if show { showConnectorScreen() } }
        .onChange(of: connector.openPhotoID) { _, id in if let id { showPhoto(id) } }
        .onChange(of: connector.libraryChanges) { _, _ in
            library.reloadRejected()
            Task { await reload() }
        }
        .onChange(of: filter) { old, new in filterChanged(old, new) }
        // Index batches land while the grid shows: the filter is applied again (not under an open photo, whose
        // position in the list must not move).
        .onChange(of: index.revision) { _, _ in if path.isEmpty && (filter.isActive || !filter.newestFirst) { library.applyFilter(filter, index: index.entries) } }
        .sheet(isPresented: $showQuickCheck) { quickCheck }
        .sheet(isPresented: $sharing) { ReviewShareSheet(urls: shareURLs) }
        .confirmationDialog(shownDeleteTitle, isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(String(localized: "Delete \(pendingDelete.count) photos", comment: "Review select mode: confirm button"), role: .destructive) {
                ReviewLog.mark("select: delete confirmed in the app for \(pendingDelete.count), asking Photos")
                Task { await deleteConfirmed() }
            }
            .accessibilityIdentifier("review.select.deleteConfirm")
            Button("Cancel", role: .cancel) { ReviewLog.mark("select: delete cancelled in the app (\(pendingDelete.count))") }
        } message: {
            Text(shownDeleteMessage)
        }
        .onAppear {
            ReviewLog.mark("module opened on the \(device.rawValue)\(onClose == nil ? "" : " from the photo icon")\(quickCheck == nil ? "" : ", quick check offered"), filter \(filter.isActive ? "set (\(filter.activeSections) section(s))" : "none")")
            library.applyFilter(filter, index: nil)
            if connector.showScreen { showConnectorScreen() }
        }
    }

    private var mainColumn: some View {
        VStack(spacing: 0) {
            // The app's row of choices (FitSegments): widths follow the labels, long ones shrink to 75 % then wrap,
            // a misfit is logged. The system segmented Picker cut and overlapped them at 320 pt (operator
            // 2026-12-25, iPhone 12 Display Zoom). Short names: Recent · justScope · All.
            FitSegments(title: "Photos from", selection: $source,
                        segments: ReviewSource.allCases.map { FitSegment(value: $0, label: $0.shownName) },
                        identifier: "review.source")
                .padding(.horizontal, 8).padding(.vertical, 6)
                .reviewTopBarItem("source row")
            if filter.isActive { filteredLine }
            content
            // Select mode's hint and bar under the grid, not over it: the grid's last row no longer scrolls beneath the
            // opaque bar (the layout matrix's REVIEW-SELECT counted those cells as overlapping the bar, 2026-12-26).
            if selection.active {
                VStack(spacing: 4) {
                    if let message { ReviewMessageLine(text: message) }
                    if mergeHint {
                        ReviewMessageLine(text: String(localized: "Choose 2 to 5 photos of the same scene, then tap Merge.",
                                                       comment: "Review select mode: hint after ⋯ → Merge exposures"))
                    }
                    selectBar
                }
            }
        }
        // The theme's Background and light or dark appearance (Design/Themes.md), on the iPhone, iPad and the Mac
        // review window alike.
        .background(Rectangle().fill(.themeBackground).ignoresSafeArea())
        .themeColorScheme()
        .safeAreaInset(edge: .bottom) {
            // Outside select mode the message floats over the grid (in select mode it sits above the bar).
            if !selection.active, let message { ReviewMessageLine(text: message) }
        }
    }

    private var panel: some View {
        ReviewFilterPanel(state: $filter,
                          facets: ReviewFacets.build(library.all.map { (library.facts($0), index.entries[$0.localIdentifier]) }),
                          shown: library.assets.count, total: library.all.count, progress: index.progress,
                          onClose: closeFilter)
    }

    /// "Filtered: X of Y ✕": tap to reopen the panel, ✕ clears every filter.
    private var filteredLine: some View {
        HStack(spacing: 4) {
            Button { openFilter("the filtered line") } label: {
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal.decrease.circle.fill")
                    Text("Filtered: \(library.assets.count) of \(library.all.count)").lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 32)
            }
            .accessibilityIdentifier("review.filtered")
            Button {
                filter.clear()
                ReviewLog.mark("filter: cleared from the filtered line")
            } label: {
                Image(systemName: "xmark.circle.fill").font(.body).frame(width: 44, height: 32)
            }
            .accessibilityLabel(Text("Clear filter"))
            .accessibilityIdentifier("review.filtered.clear")
        }
        .font(.footnote)
        .padding(.leading, 10)
        .background(.themeAction.opacity(0.12))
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
                if filter.isActive { filter.clear(); ReviewLog.mark("filter: cleared to show the photo an assistant asked for") }
                source = .library
                await reload(.library)
            }
            guard let index = library.assets.firstIndex(where: { $0.localIdentifier == id }) else {
                ReviewLog.mark("connector open_photo \(id.prefix(8)) FAILED: not in the library", level: .error)
                return
            }
            path = [.photo(index)]
            ReviewLog.mark("connector open_photo \(id.prefix(8)): showing photo \(index + 1) of \(library.source.rawValue)")
        }
    }

    /// Lists the source's photos, then brings the photo index up to date (off the main thread, in batches).
    private func reload(_ s: ReviewSource? = nil) async {
        let src = s ?? source
        await library.open(src)
        index.update(with: library.all, complete: src == .library, appIDs: library.appIDs)
        if selection.active {
            selection.keep(only: Set(library.all.map(\.localIdentifier)))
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
                if filter.isActive && !library.all.isEmpty {
                    ContentUnavailableView {
                        Label("No photos match the filter", systemImage: "line.3.horizontal.decrease.circle")
                    } actions: {
                        Button("Clear filter") { filter.clear(); ReviewLog.mark("filter: cleared from the empty grid") }
                    }
                    .accessibilityIdentifier("review.filteredEmpty")
                } else {
                    ContentUnavailableView { Label { Text(emptyTitle) } icon: { Image(systemName: "photo.on.rectangle") } }
                        description: { Text(emptyText) }
                        .accessibilityIdentifier("review.empty")
                }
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
        case .album: return library.albumMissing ? "Photos has no justScope albums yet." : "The justScope albums are empty."
        case .library: return "The Photos library has no photos."
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92, maximum: 180), spacing: 3)], spacing: 3) {
                ForEach(0..<arrivingCount, id: \.self) { i in
                    Rectangle().fill(.themeText.opacity(0.15))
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
                    // Tap opens (or ticks, in select mode); a 0.5 s hold starts select mode with this photo. Not a
                    // Button: a Button would also tap when the hold is released.
                    ReviewThumbnail(library: library, asset: asset,
                                    selectMode: selection.active,
                                    selected: selection.ids.contains(asset.localIdentifier),
                                    rejected: library.isRejected(asset))
                        .onTapGesture { tapped(index, asset) }
                        .onLongPressGesture(minimumDuration: HoldTiming.minimumDuration) { held(asset) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityAddTraits(selection.ids.contains(asset.localIdentifier) ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { tapped(index, asset) }
                        .accessibilityAction(named: Text("Choose several")) { held(asset, voiceOver: true) }
                        .accessibilityIdentifier("review.cell.\(index)")
                        .accessibilityLabel(shownCellLabel(index, asset))
                }
            }
            .padding(3)
        }
        .accessibilityIdentifier("review.grid")
        .holdHints([.reviewSelect])
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if selection.active {
            // Select mode: one Select all / Select none button (the two labels side by side did not fit 320 pt in
            // German), and Done. The title gives way; "N selected" is in the bar below.
            ToolbarItem(placement: .topBarLeading) {
                let visible = library.assets.map(\.localIdentifier)
                let all = selection.allSelected(visible)
                Button(all ? String(localized: "Select none") : String(localized: "Select all")) {
                    if all { selection.selectNone() } else { selection.selectAll(visible) }
                    ReviewLog.mark("select: \(all ? "none" : "all") -> \(selection.count) selected, \(selection.hidden(visible: Set(visible))) hidden by the filter")
                }
                .lineLimit(1)
                .accessibilityIdentifier("review.select.all")
                .reviewTopBarItem("Select all")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { endSelect("Done") }
                    .bold()
                    .lineLimit(1)
                    .accessibilityIdentifier("review.select.done")
                    .reviewTopBarItem("Done (select)")
            }
        } else {
            if let onClose {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { ReviewLog.mark("module closed on the \(device.rawValue)"); onClose() }
                        .accessibilityIdentifier("review.close")
                        .reviewTopBarItem("Done")
                }
            }
            if quickCheck != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showQuickCheck = true; ReviewLog.mark("quick check opened from the module") } label: {
                        Image(systemName: "scope").accessibilityLabel("Sharpness check")
                    }
                    .accessibilityIdentifier("review.quickCheck")
                    .reviewTopBarItem("quick check")
                }
            }
            // The title in one line, shrinking rather than running under the buttons at 320 pt in a long language.
            ToolbarItem(placement: .principal) {
                Text("Review").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    .reviewTopBarItem("title")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Search and filter…", systemImage: "line.3.horizontal.decrease.circle") { openFilter("the ⋯ menu") }
                        .accessibilityIdentifier("review.searchFilter")
                    // The way to choose several without a hold (every hold has one; Design/Press-And-Hold.md).
                    Button("Choose photos…", systemImage: "checkmark.circle") { beginSelectFromMenu() }
                        .disabled(library.assets.isEmpty)
                        .accessibilityIdentifier("review.choose")
                    // Merge exposures (experimental): choose 2–5 photos, then Merge in the select bar.
                    Button("Merge exposures (experimental)…", systemImage: "square.stack.3d.up") {
                        beginSelectFromMenu()
                        mergeHint = true
                        ReviewLog.mark("merge: chosen from the ⋯ menu; select mode with the hint")
                    }
                    .disabled(library.assets.count < ExposureMerge.countRange.lowerBound)
                    .accessibilityIdentifier("review.mergeExposures")
                    Button("Delete rejected (\(rejectedHere.count))", systemImage: "trash", role: .destructive) {
                        Task { _ = await library.delete(rejectedHere) }
                    }
                    .disabled(rejectedHere.isEmpty)
                    .accessibilityIdentifier("review.deleteRejected")
                    Button("Reload", systemImage: "arrow.clockwise") { Task { await reload() } }
                    Button("Rebuild photo index", systemImage: "arrow.triangle.2.circlepath") {
                        index.rebuild(with: library.all, appIDs: library.appIDs)
                    }
                    .accessibilityIdentifier("review.rebuildIndex")
                    if DeviceKind.isMac {
                        Button("Assistants…", systemImage: "sparkles") { connector.openScreen(from: "the review menu") }
                            .accessibilityIdentifier("review.assistants")
                        // The Mac in Review: back to the remote (MacRemote.swift; also View › Remote, ⌘1).
                        if MacMode.shared.mode == .review {
                            Button("Use this Mac as remote", systemImage: "iphone.gen3.radiowaves.left.and.right") {
                                MacMode.shared.choose(.remote, from: "the review ⋯ menu")
                            }
                            .accessibilityIdentifier("review.macRemote")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").accessibilityLabel("More")
                }
                .accessibilityIdentifier("review.more")
                .reviewTopBarItem("More")
            }
        }
    }

    private var rejectedHere: [PHAsset] { library.assets.filter { library.isRejected($0) } }

    // MARK: Select mode

    private var selectedAssets: [PHAsset] {
        let byID = Dictionary(library.all.map { ($0.localIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        return selection.order.compactMap { byID[$0] }
    }

    private var selectBar: some View {
        let list = selectedAssets
        let visible = Set(library.assets.map(\.localIdentifier))
        return ReviewSelectBar(
            count: selection.count,
            hidden: selection.hidden(visible: visible),
            canCompare: selection.canCompare,
            canMerge: ExposureMerge.countRange.contains(selection.count),
            canDelete: !selection.deletable(appIDs: library.appIDs).ids.isEmpty,
            allFlagged: !list.isEmpty && list.allSatisfy(\.isFavorite),
            allRejected: !list.isEmpty && list.allSatisfy { library.isRejected($0) },
            onDelete: askDelete,
            onFlag: {
                let value = ReviewSelection.newValue(marked: list.filter(\.isFavorite).count, of: list.count)
                ReviewLog.mark("select: flag \(list.count) -> \(value)")
                Task {
                    await library.setFlagged(list, value)
                    library.applyFilter(filter, index: index.entries)
                    show(value ? String(localized: "Flagged: \(list.count)") : String(localized: "Unflagged: \(list.count)"))
                }
            },
            onReject: {
                let value = ReviewSelection.newValue(marked: list.filter { library.isRejected($0) }.count, of: list.count)
                ReviewLog.mark("select: reject \(list.count) -> \(value)")
                library.setRejected(list, value)
                library.applyFilter(filter, index: index.entries)
                show(value ? String(localized: "Rejected: \(list.count)") : String(localized: "Kept: \(list.count)"))
            },
            onShare: {
                ReviewLog.mark("select: share \(list.count)")
                show(String(localized: "Preparing \(list.count) photos…"))
                Task {
                    let urls = await library.shareFiles(list)
                    message = nil
                    guard !urls.isEmpty else {
                        show(String(localized: "The photos couldn't be prepared for sharing."))
                        return
                    }
                    shareURLs = urls
                    sharing = true
                }
            },
            onCompare: {
                let ids = selection.order
                ReviewLog.mark("select: compare \(ids.count)")
                path.append(.compare(ids))
            },
            onMerge: {
                let ids = selection.order
                ReviewLog.mark("select: merge exposures \(ids.count)")
                mergeHint = false
                path.append(.merge(ids))
            })
    }

    private func held(_ asset: PHAsset, voiceOver: Bool = false) {
        HoldCenter.shared.fired(.reviewSelect, voiceOver: voiceOver)
        if selection.active {
            selection.toggle(asset.localIdentifier)
            HoldCenter.log(.reviewSelect, "toggled in select mode, \(selection.count) selected")
            return
        }
        selection.begin(with: asset.localIdentifier)
        HoldCenter.log(.reviewSelect, "select mode on with 1 photo of \(library.assets.count) shown")
        ReviewLog.mark("select mode on (hold), source \(source.rawValue)")
    }

    private func beginSelectFromMenu() {
        selection.begin(with: library.assets[0].localIdentifier)
        selection.selectNone()
        ReviewLog.mark("select mode on (⋯ → Choose photos), source \(source.rawValue)")
    }

    private func endSelect(_ why: String) {
        ReviewLog.mark("select mode off (\(why)), \(selection.count) were selected")
        selection.end()
        mergeHint = false
    }

    private var shownDeleteTitle: String {
        String(localized: "Delete \(pendingDelete.count) photos taken with justScope?", comment: "Review select mode: delete confirmation title")
    }

    private var shownDeleteMessage: String {
        var text = String(localized: "They move to Recently Deleted in Photos, where they stay for 30 days.")
        if skippedDelete > 0 {
            text += "\n" + String(localized: "Photos not taken with justScope are not deleted: \(skippedDelete).")
        }
        return text
    }

    /// Delete acts only on photos justScope took (its albums), after the app's confirmation with the count; then
    /// PhotoKit asks the system's own (controller conditions 2026-12-25).
    private func askDelete() {
        let d = selection.deletable(appIDs: library.appIDs)
        let byID = Dictionary(library.all.map { ($0.localIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        pendingDelete = d.ids.compactMap { byID[$0] }
        skippedDelete = d.skipped
        ReviewLog.mark("select: delete requested for \(pendingDelete.count), \(d.skipped) skipped (not justScope's)")
        guard !pendingDelete.isEmpty else {
            show(String(localized: "Only photos taken with justScope can be deleted here."))
            return
        }
        confirmDelete = true
    }

    private func deleteConfirmed() async {
        let n = pendingDelete.count
        switch await library.deleteOutcome(pendingDelete) {
        case .deleted:
            ReviewLog.mark("select: delete done, \(n) moved to Recently Deleted")
            selection.keep(only: Set(library.all.map(\.localIdentifier)))
            show(String(localized: "Moved to Recently Deleted: \(n)"))
        case .cancelled:
            ReviewLog.mark("select: delete refused in the system confirmation (\(n))")
            show(String(localized: "Nothing deleted."))
        case .failed(let ref):
            show(String(localized: "\(n) photos were not deleted (log ref \(ref))."))
        }
        pendingDelete = []
    }

    private func show(_ text: String) {
        message = text
        messageTask?.cancel()
        messageTask = Task {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { message = nil }
        }
    }

    // MARK: Filter

    private func openFilter(_ from: String) {
        withAnimation(.easeOut(duration: 0.2)) { showFilter = true }
        ReviewLog.mark("filter panel opened from \(from): \(library.assets.count) of \(library.all.count) shown, index \(index.entries.count), \(filter.activeSections) section(s) set")
    }

    private func closeFilter() {
        withAnimation(.easeIn(duration: 0.2)) { showFilter = false }
        ReviewLog.mark("filter panel closed: \(library.assets.count) of \(library.all.count) shown")
    }

    private func filterChanged(_ old: ReviewFilterState, _ new: ReviewFilterState) {
        UserDefaults.standard.set(new.encoded(), forKey: ReviewFilterState.storageKey)
        library.applyFilter(new, index: index.entries)
        // Counts only: the search text and names the user picked never reach the log.
        ReviewLog.mark("filter: \(new.activeSections) section(s) set, search \(ReviewSearch.words(new.search).count) word(s), \(new.newestFirst ? "newest" : "oldest") first -> \(library.assets.count) of \(library.all.count) shown")
    }

    private static func savedFilter() -> ReviewFilterState {
        let data = UserDefaults.standard.data(forKey: ReviewFilterState.storageKey)
        if let s = ReviewFilterState.decoded(data) { return s }
        if data != nil { ReviewLog.mark("filter: saved filter unreadable; starting with none", level: .warning) }
        return ReviewFilterState()
    }

    private func tapped(_ index: Int, _ asset: PHAsset) {
        guard selection.active else { path.append(.photo(index)); return }
        selection.toggle(asset.localIdentifier)
    }

    /// VoiceOver label of a grid cell, in the phone's language.
    private func shownCellLabel(_ index: Int, _ asset: PHAsset) -> String {
        var parts = [String(localized: "Photo \(index + 1)", comment: "VoiceOver: a photo in the review grid")]
        if let d = asset.creationDate { parts.append(d.formatted(date: .abbreviated, time: .shortened)) }
        if asset.isFavorite { parts.append(String(localized: "flagged", comment: "VoiceOver: photo state in review")) }
        if library.isRejected(asset) { parts.append(String(localized: "rejected", comment: "VoiceOver: photo state in review")) }
        if selection.ids.contains(asset.localIdentifier) { parts.append(String(localized: "selected", comment: "VoiceOver: photo chosen in select mode")) }
        return parts.joined(separator: ", ")
    }
}

/// The review top's layout self-check (ReviewTopBarCheck): items report their frames on screen, the check runs once the
/// layout has settled and is logged when its result changes (operator 2026-12-25: overlapping tabs at 320 pt).
@MainActor
final class ReviewTopBar {
    static let shared = ReviewTopBar()
    private var frames: [String: CGRect] = [:]
    private var screenFrame: CGRect = .zero
    private var pending = false
    private var lastLine = ""
    /// "browsing", "selecting", "browsing, with quick check".
    var state = "browsing" { didSet { if state != oldValue { schedule() } } }
    /// A photo, Compare or Merge exposures is pushed over the grid: no check. During the push iOS slides the grid about
    /// 30 % to the left, which read as "Done (select) outside the screen -96–224 pt" (layout matrix run, 2026-12-26).
    var covered = false { didSet { if covered != oldValue && !covered { schedule() } } }

    func report(_ name: String, _ frame: CGRect?) {
        guard frames[name] != frame else { return }
        frames[name] = frame
        schedule()
    }

    func screen(_ frame: CGRect) {
        guard frame != screenFrame else { return }
        screenFrame = frame
        schedule()
    }

    private func schedule() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
            pending = false
            run()
        }
    }

    private func run() {
        guard !covered, screenFrame.width > 1, !frames.isEmpty else { return }
        let items = frames.sorted { $0.value.minX < $1.value.minX }.map { (name: $0.key, frame: $0.value) }
        // On a Mac the toolbar items sit in the title bar, each in its own host view: not comparable (ReviewTopBarCheck).
        let line = ReviewTopBarCheck.line(items, screen: screenFrame, state: state, language: Locale.preferredLanguages.first ?? "?",
                                          toolbarApart: DeviceKind.isMac)
        guard line != lastLine else { return }
        lastLine = line
        ReviewLog.mark(line, level: line.hasPrefix("layout self-check FAILED") ? .error : nil)
    }
}

extension View {
    /// Reports this item's frame on screen to the review top's layout self-check (ReviewTopBar).
    func reviewTopBarItem(_ name: String) -> some View {
        onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { ReviewTopBar.shared.report(name, $0) }
            .onDisappear { ReviewTopBar.shared.report(name, nil) }
    }
}

enum ReviewRoute: Hashable {
    case photo(Int)
    /// Two to four photos, in the order they were ticked.
    case compare([String])
    /// Merge exposures (experimental): two to five photos, in the order they were ticked.
    case merge([String])
    /// The assistants (connector) screen (DigiScope/Connector/ConnectorScreen.swift).
    case connector
}

struct ReviewThumbnail: View {
    let library: ReviewPhotoLibrary
    let asset: PHAsset
    var selectMode = false
    var selected = false
    let rejected: Bool
    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        Rectangle().fill(.themeText.opacity(0.15))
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
            .opacity(rejected ? 0.55 : 1)
            .overlay { if selected { Rectangle().fill(.themeBackground.opacity(0.35)) } }
            // In select mode the tick is top-right and the marks move to the top-left.
            .overlay(alignment: selectMode ? .topLeading : .topTrailing) {
                HStack(spacing: 2) {
                    if asset.isFavorite { Image(systemName: "flag.fill").foregroundStyle(.themeOn) }
                    if rejected { Image(systemName: "xmark.circle.fill").foregroundStyle(.themeError) }
                }
                .font(.caption).padding(4).shadow(radius: 1)
            }
            .overlay(alignment: .topTrailing) {
                if selectMode {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selected ? .themeInk(on: .action) : .themeText, .themeAction.opacity(selected ? 1 : 0))
                        .shadow(radius: 1.5)
                        .padding(4)
                }
            }
            .overlay { if selected { RoundedRectangle(cornerRadius: 2).stroke(.themeAction, lineWidth: 3) } }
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
