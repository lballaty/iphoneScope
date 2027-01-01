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
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-review-hold): press and hold the photo shows its setup details while held (ReviewSetupOverlay);
//               Compare moved to ReviewSelectViews.swift (2–4 photos)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): colours from the theme's roles (Design/Themes.md); the photo never tinted
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): the photo's info sheet page-sized on the iPad and the Mac (roomySheet)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               review-swipe): swipe left or right on the fitted photo for the next or previous one (ReviewSwipe), the
//               photo following the finger; VoiceOver three-finger swipe does the same; every swipe logged
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): blinking blown areas on the fitted photo (BlownBlink; toolbar toggle, remembered)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 Review video frames): a video opens in the frame viewer (ReviewVideoView, E11); no 100 % or
//               Edit for a video; Info shows "Video" and its length
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, E8): Stretch (wand, bottom bar) for Stack, long stack and star-trail photos; the
//               saved copy is shown afterwards
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 upload-gate fixes): on a compact width the photo number ("2 of 1,135") is a strip above the
//               photo (the bar's title was dropped at 320 pt beside Blink, 100% and Edit); its drawn width is logged
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): "Out of focus" badge and Info line for photos the focus check judged blurred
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
    /// Stretch (E8, ReviewStretchView.swift): offered for Stack, long stack and star-trail photos.
    @State private var stretching = false
    @State private var stretchable = false
    /// The photo's setup record says the out-of-focus check judged it blurred (FocusWarning.swift).
    @State private var outOfFocus = false
    @State private var reloadToken = 0
    /// Press and hold: the setup details shown while held, and the wait before they show.
    @State private var heldInfo: ReviewPhotoInfo?
    @State private var holdTask: Task<Void, Never>?
    /// Swipe (fitted view): how far the photo follows the finger sideways before it moves to the next or previous one.
    @State private var swipeOffset: CGFloat = 0
    /// Blinking blown areas (BlownBlink, Design/Zebras-And-Blinkies.md), remembered on this phone.
    @AppStorage(BlownBlink.key) private var blinkBlown = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The photo number strip's widths, for its log line (photoNumberStrip).
    @State private var textWidth = 0
    @State private var stripWidth = 0

    private var asset: PHAsset? { library.assets.indices.contains(index) ? library.assets[index] : nil }

    /// The photo number ("2 of 1,135") in a thin strip above the photo on a compact width. As the navigation title it was
    /// not drawn at all on a 320 pt phone: about 63 pt is left between the back button and Blink, 100% and Edit, and
    /// UIKit drops a title that needs more (build 13 iPhone 12 runs 2026-12-31 17:05 and 18:19: the bar's identifier said
    /// "2 of 1,135" / "1 of 1,143" and the bar held no text; a shrinking principal item was dropped the same way although
    /// SwiftUI sized it 83 pt). The text's own drawn width and the strip's are logged when they change (the strip is the
    /// whole width, so only the text's width says it fits: build 13 run 19:5x logged "320 pt" for every photo); a text
    /// 0 pt wide, or as wide as the strip (it may be shrunk or cut), is a warning.
    private func photoNumberStrip(_ asset: PHAsset) -> some View {
        Text(verbatim: shownTitle(asset))
            .font(.footnote.weight(.semibold)).monospacedDigit()
            .foregroundStyle(.themeText)
            .lineLimit(1).minimumScaleFactor(0.7)
            .onGeometryChange(for: Int.self, of: { Int($0.size.width.rounded()) }) { textWidth = $0; logPhotoNumber() }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
            .background(.themePanel)
            .accessibilityIdentifier("review.position")
            .onGeometryChange(for: Int.self, of: { Int($0.size.width.rounded()) }) { stripWidth = $0; logPhotoNumber() }
    }

    private func logPhotoNumber() {
        guard stripWidth > 0 else { return }
        let fits = textWidth >= 1 && textWidth < stripWidth
        // Numbers, not the quoted title: quoted text is logged as the user's own and hidden.
        ReviewLog.mark("photo number shown: \(index + 1) of \(library.assets.count), text \(textWidth) pt in a strip \(stripWidth) pt "
                       + "(\(Bundle.main.preferredLocalizations.first ?? "?"))\(fits ? "" : " – NOT SHOWN IN FULL")",
                       level: fits ? nil : .warning)
    }
    /// Videos have no 100 % and no editor (their frames are saved as photos instead, ReviewVideoView).
    private var isVideo: Bool { asset?.mediaType == .video }

    var body: some View {
        Group {
            if let asset, asset.mediaType == .video {
                // A video: the frame viewer (E11), a new one for each video; previous/next, flag, reject, info and
                // delete stay in the bar below. No swipe or hold on the picture: the scrubber and buttons drive it.
                ReviewVideoView(library: library, asset: asset)
                    .id(asset.localIdentifier)
                    .safeAreaInset(edge: .bottom) { actions(asset) }
            } else if let asset {
                ReviewImageView(library: library, asset: asset, fullSize: fullSize, reloadToken: reloadToken, blinkBlown: blinkBlown)
                    // Press and hold (fitted view): the setup details while held (Design/Press-And-Hold.md). At 100 %
                    // the finger scrolls the photo, so no hold there; Info shows the same at any time.
                    // Swipe left or right (fitted view): the next or previous photo, the photo following the finger
                    // (ReviewSwipe). At 100 % the finger scrolls the photo instead.
                    .offset(x: fullSize ? 0 : swipeOffset)
                    .simultaneousGesture(DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            if hypot(g.translation.width, g.translation.height) > 12 { endHold(moved: true) } else { startHold(asset) }
                            if !fullSize { swipeOffset = ReviewSwipe.follow(g.translation, atFirst: index == 0, atLast: index >= library.assets.count - 1) }
                        }
                        .onEnded { g in
                            endHold(moved: false)
                            if !fullSize { endSwipe(g) }
                        },
                        including: fullSize ? .subviews : .all)
                    .accessibilityScrollAction { edge in
                        // VoiceOver: a three-finger swipe moves between photos as a swipe does.
                        switch edge {
                        case .trailing: step(+1, how: "VoiceOver scroll")
                        case .leading: step(-1, how: "VoiceOver scroll")
                        default: break
                        }
                    }
                    .overlay { if let heldInfo { ReviewSetupOverlay(info: heldInfo).allowsHitTesting(false) } }
                    .accessibilityAction(named: Text("Setup details")) { showInfo = true; HoldCenter.shared.fired(.reviewDetails, voiceOver: true) }
                    .holdHints(fullSize ? [] : [.reviewDetails])
                    .safeAreaInset(edge: .bottom) { actions(asset) }
            } else {
                ContentUnavailableView("Photo not available", systemImage: "photo")
                    .onAppear { ReviewLog.mark("photo view: index \(index) of \(library.assets.count) not available", level: .warning) }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { if sizeClass == .compact, let asset { photoNumberStrip(asset) } }
        // Empty on a compact width: the strip carries the number. iOS 26 still showed the title cut to its first
        // character beside the back button ("1" for "1 z 1 156", Czech screenshot, run 20:10) despite the empty
        // principal item.
        .navigationTitle(sizeClass == .compact ? "" : (asset.map { shownTitle($0) } ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // On a compact width the photo number is the strip above the photo (photoNumberStrip), so the bar's title is
            // left empty there rather than drawn twice where it fits (with the empty title above).
            if sizeClass == .compact {
                ToolbarItem(placement: .principal) { EmptyView() }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                // Blinking blown areas (fitted view; BlownBlink): lit while on.
                Button {
                    blinkBlown.toggle()
                    log("blinking blown areas \(blinkBlown ? "on" : "off") (zebra level \(ZebraLevel.from(UserDefaults.standard.object(forKey: ZebraLevel.key) as? Int ?? ZebraLevel.standard)) %)")
                } label: {
                    Image(systemName: blinkBlown ? "exclamationmark.triangle.fill" : "exclamationmark.triangle")
                }
                .nightAwareTint(role: blinkBlown ? .on : nil)
                .accessibilityLabel(Text("Blink blown areas"))
                .accessibilityValue(blinkBlown ? Text("On") : Text("Off"))
                .accessibilityIdentifier("review.blinkBlown")
                Button { fullSize.toggle(); log("100 % \(fullSize ? "on" : "off")") } label: {
                    Text(fullSize ? "Fit" : "100%").monospacedDigit()
                }
                .accessibilityIdentifier("review.zoom100")
                .keyboardShortcut("z", modifiers: [])
                .disabled(isVideo)
                Button("Edit") { editing = true }
                    .disabled(asset == nil || isVideo)
                    .accessibilityIdentifier("review.edit")
                    .reviewKey(.edit)
            }
        }
        .sheet(isPresented: $showInfo) {
            if let asset { ReviewInfoView(library: library, asset: asset).roomySheet() }
        }
        // Pushed in the same navigation stack (not a full-screen cover), so it gets the same space as the rest
        // of the module: a Mac window, an iPad, or the test's pinned 320 x 693 pt.
        .navigationDestination(isPresented: $editing) {
            if let asset { ReviewEditView(library: library, asset: asset) }
        }
        .navigationDestination(isPresented: $stretching) {
            if let asset {
                ReviewStretchView(library: library, asset: asset) { created in
                    // Show the new copy: the list is read again and the copy selected when it is shown.
                    Task {
                        await library.open(library.source)
                        if let i = library.assets.firstIndex(where: { $0.localIdentifier == created.localIdentifier }) {
                            index = i
                            ReviewLog.mark("stretch: the new copy \(ReviewLog.ref(created)) shown (\(i + 1) of \(library.assets.count))")
                        } else {
                            ReviewLog.mark("stretch: the new copy \(ReviewLog.ref(created)) is not among the photos shown (filter or source)", level: .warning)
                        }
                    }
                }
            }
        }
        .task(id: asset?.localIdentifier) {
            guard let asset else { stretchable = false; outOfFocus = false; return }
            stretchable = await library.stretchMode(for: asset) != nil
            outOfFocus = await library.outOfFocus(for: asset)
            if outOfFocus { log("marked out of focus (the setup record's focus check) [FOCUS_WARNING]") }
        }
        // The out-of-focus check's mark (operator 2027-01-01): a small badge top left of the photo when its record says
        // "Out of focus" (FocusWarning.swift); the Info sheet has the line with the measured edge width.
        .overlay(alignment: .topLeading) {
            if outOfFocus && !isVideo {
                Label { Text("Out of focus") } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .foregroundStyle(.themeInk(on: .warning))
                    .background(.themeWarning, in: Capsule())
                    .padding(.top, sizeClass == .compact ? 30 : 8).padding(.leading, 8)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("review.outOfFocus")
            }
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
            edit: isVideo ? nil : { editing = true },
            revert: isVideo ? nil : { confirmRevert = true })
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
            // Stretch (E8) in the bottom bar, not the top: at 320 pt the top bar (blink, 100 %, Edit) has no room left and
            // iOS hid a fourth item there (simulator 2026-12-31 after the build 13 merge).
            if stretchable {
                bar(LocalizedStringResource("review.bar.stretch", defaultValue: "Stretch",
                                            comment: "Review bottom bar: open Stretch for a stacked photo (short)"),
                    "wand.and.stars", id: "review.stretch", key: nil) { stretching = true }
            }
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
        .background(.themePanel)
    }

    private func bar(_ label: LocalizedStringResource, _ symbol: String, id: String, key: ReviewShortcut?,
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
        .modifier(OptionalReviewKey(key: key))
    }

    /// The swipe ended: move to the next or previous photo if it was a sideways swipe (ReviewSwipe.step), else spring back.
    private func endSwipe(_ g: DragGesture.Value) {
        let move = ReviewSwipe.step(translation: g.translation, predicted: g.predictedEndTranslation)
        let dx = Int(g.translation.width.rounded()), dy = Int(g.translation.height.rounded())
        if move != 0 {
            step(move, how: "swipe \(move > 0 ? "left" : "right") (\(dx), \(dy) pt)")
        } else if abs(dx) > 12 {
            ReviewLog.mark("photo swipe not taken (\(dx), \(dy) pt, predicted \(Int(g.predictedEndTranslation.width.rounded())) pt)")
        }
        withAnimation(.snappy(duration: 0.2)) { swipeOffset = 0 }
    }

    /// Next (+1) or previous (−1) photo, if there is one; logs how it was asked for.
    private func step(_ move: Int, how: String) {
        let target = index + move
        guard library.assets.indices.contains(target) else {
            ReviewLog.mark("photo \(how): no \(move > 0 ? "next" : "previous") photo (\(index + 1) of \(library.assets.count))")
            return
        }
        ReviewLog.mark("photo \(how) -> \(target + 1) of \(library.assets.count)")
        index = target
    }

    private func startHold(_ asset: PHAsset) {
        guard holdTask == nil, heldInfo == nil else { return }
        holdTask = Task {
            try? await Task.sleep(for: .seconds(HoldTiming.minimumDuration))
            guard !Task.isCancelled else { return }
            let info = await library.info(for: asset)
            guard !Task.isCancelled else { return }
            HoldCenter.shared.fired(.reviewDetails)
            heldInfo = info
            HoldCenter.log(.reviewDetails, "setup details shown: \(info.fields.count) field(s), location \(info.location == nil ? "no" : "yes")")
        }
    }

    private func endHold(moved: Bool) {
        holdTask?.cancel()
        holdTask = nil
        if heldInfo != nil {
            heldInfo = nil
            HoldCenter.log(.reviewDetails, "setup details hidden (\(moved ? "finger moved" : "released"))")
        }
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
    /// Blink the blown areas over the fitted photo (BlownBlink).
    var blinkBlown = false
    @State private var blownMask: UIImage?
    @State private var fitted: UIImage?
    @State private var full: UIImage?
    @State private var failed = false
    @Environment(\.displayScale) private var scale
    @Environment(\.justScopeTheme) private var theme

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Around the photo: the theme's Background (the photo itself is never tinted).
                Rectangle().fill(.themeBackground)
                if fullSize {
                    if let full {
                        let size = CGSize(width: full.size.width * full.scale / scale, height: full.size.height * full.scale / scale)
                        ScrollView([.horizontal, .vertical]) {
                            Image(uiImage: full)
                                .resizable()
                                .interpolation(.none)
                                .frame(width: size.width, height: size.height)
                                .accessibilityIdentifier("review.image.full.photo")
                                // A photo smaller than the space is centred in it: without this frame it sat in the
                                // bottom-right corner (video worker 2026-12-26, a 1050 x 1400 photo on the iPhone 17 Pro
                                // Max and the iPad Pro 13").
                                .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                        }
                        .defaultScrollAnchor(.center)
                        .accessibilityIdentifier("review.image.full")
                        .onAppear {
                            ReviewLog.mark(String(format: "100 %% view: photo %.0f x %.0f pt in %.0f x %.0f pt (%@)", size.width, size.height,
                                                  geo.size.width, geo.size.height,
                                                  size.width < geo.size.width || size.height < geo.size.height ? "smaller than the space: centred" : "scrolls"))
                        }
                    } else {
                        ProgressView().tint(theme.color(.text))
                    }
                } else if let fitted {
                    Image(uiImage: fitted).resizable().scaledToFit()
                        .accessibilityIdentifier("review.image.fitted")
                        .overlay {
                            // Only the overlay's opacity changes twice a second; the mask is made once per photo.
                            if blinkBlown, let blownMask {
                                TimelineView(.periodic(from: .now, by: BlownBlink.period)) { tick in
                                    Image(uiImage: blownMask).resizable().scaledToFit()
                                        .opacity(BlownBlink.shown(at: tick.date.timeIntervalSinceReferenceDate) ? 1 : 0)
                                }
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                            }
                        }
                        .task(id: "\(asset.localIdentifier)-\(blinkBlown)-\(ObjectIdentifier(fitted))") {
                            guard blinkBlown, let cg = fitted.cgImage else { blownMask = nil; return }
                            let level = ZebraLevel.from(UserDefaults.standard.object(forKey: ZebraLevel.key) as? Int ?? ZebraLevel.standard)
                            let made = await Task.detached(priority: .userInitiated) { BlownBlink.mask(cg, level: level) }.value
                            // The mask in the photo's own orientation, so it lies on the photo as shown.
                            blownMask = made.mask.map { UIImage(cgImage: $0, scale: 1, orientation: fitted.imageOrientation) }
                            ReviewLog.mark(String(format: "blinking blown areas: photo %@ %.2f%% at or over the %d %% level (from %d of 255)",
                                                  ReviewLog.ref(asset), made.share * 100, level, ZebraLevel.threshold(level)))
                        }
                } else if failed {
                    Label("The photo couldn't be loaded.", systemImage: "exclamationmark.triangle").foregroundStyle(.themeText)
                } else {
                    ProgressView().tint(theme.color(.text))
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

/// The photo's setup in a compact card over it, while the photo is held: setup, mode, exposure, zoom, focus, white
/// balance, location yes/no, direction and elevation (the scope's or the phone camera's), date and time.
struct ReviewSetupOverlay: View {
    let info: ReviewPhotoInfo

    var body: some View {
        let f = info.fields
        VStack(alignment: .leading, spacing: 3) {
            if f.isEmpty {
                Text("This photo carries no setup record.")
            } else {
                ForEach(info.framing, id: \.self) { Text(verbatim: $0) }
                row("Framing", f["framingName"])
                row("Configuration", f["configurationName"])
                row("Mode", f["mode"])
                row("Shutter", f["exposureSeconds"].flatMap(Double.init).map { $0 >= 1 ? "\(SetupRecord.number($0)) s" : "1/\(Int((1 / $0).rounded())) s" })
                row("ISO", f["iso"].flatMap(Double.init).map { "\(Int($0.rounded()))" })
                row("EV", f["exposureBiasEV"].flatMap(Double.init).map { ShownNumber.signed($0, decimals: 1) })
                row("Zoom", f["zoom"].flatMap(Double.init).map { "\(ShownNumber.fixed($0, decimals: 1))×" })
                row("Focus", [f["focusMode"], f["lensPosition"]].compactMap { $0 }.joined(separator: " "))
                row("White balance", [f["whiteBalanceMode"], f["temperatureK"].map { "\($0) K" }].compactMap { $0 }.joined(separator: " "))
                row("Direction", f["aimHeadingDeg"].map { "\($0)°" + (f["aimSource"].map { " (\($0))" } ?? "") })
                row("Elevation", f["aimElevationDeg"].map { "\($0)°" })
            }
            row("Location", info.location == nil ? String(localized: "No") : String(localized: "Yes"))
            row("Taken", info.taken?.formatted(date: .abbreviated, time: .standard))
        }
        .font(.caption)
        .foregroundStyle(.themeText)
        .padding(10)
        .background(.themeChip, in: RoundedRectangle(cornerRadius: 10))
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review.setupOverlay")
    }

    @ViewBuilder private func row(_ name: LocalizedStringResource, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(name).foregroundStyle(.themeDim)
                Text(verbatim: value)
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
            ThemedList {
                if let info {
                    Section(asset.mediaType == .video ? "Video" : "Photo") {
                        row("Taken", info.taken?.formatted(date: .abbreviated, time: .standard) ?? "–")
                        row("Size", "\(info.pixelWidth) × \(info.pixelHeight) px")
                        if asset.mediaType == .video { row("Duration", VideoFrameRecord.durationText(asset.duration)) }
                        row("Edited", info.isEdited ? String(localized: "Yes") : String(localized: "No"), id: "review.info.edited")
                        // The out-of-focus check (FocusWarning.swift): said when it judged the photo blurred.
                        if info.fields["focusCheck"] == SetupRecord.outOfFocus {
                            row("Focus check", info.fields["focusEdgeWidthPx"].flatMap(Double.init).map {
                                String(localized: "Out of focus (edges \(ShownNumber.fixed($0, decimals: 1)) px wide; sharp is about 5)",
                                       comment: "Review Info: the out-of-focus check judged the photo blurred; the value is the measured edge width")
                            } ?? String(localized: "Out of focus"), id: "review.info.focusCheck")
                        }
                    }
                    Section("Setup record") {
                        // The photo's own setup record, as it was written when the photo was taken.
                        if let caption = info.caption { Text(verbatim: caption).font(.callout) }
                        if info.fields.isEmpty {
                            Text("This photo carries no setup record.").foregroundStyle(.themeDim)
                        } else {
                            ForEach(info.fields.keys.sorted(), id: \.self) { recordRow($0, info.fields[$0] ?? "") }
                            ForEach(info.framing, id: \.self) { Text(verbatim: $0).font(.callout) }
                        }
                    }
                    .accessibilityIdentifier("review.info.setup")
                    Section("Location") {
                        if let c = info.location {
                            row("Position", ShownNumber.coordinates(c.latitude, c.longitude))
                            Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 2000, longitudinalMeters: 2000))) {
                                Marker("", coordinate: c)
                            }
                            .frame(height: 180)
                        } else {
                            Text("This photo carries no location.").foregroundStyle(.themeDim)
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            // Named, so a test scrolls this list and not the photo grid behind a page-sized sheet (iPad).
            .accessibilityIdentifier("review.info.list")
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

/// A bar button's keyboard shortcut when it has one (Stretch has none).
private struct OptionalReviewKey: ViewModifier {
    let key: ReviewShortcut?
    func body(content: Content) -> some View {
        if let key { content.reviewKey(key) } else { content }
    }
}

/// The out-of-focus check of each photo's setup record, by local identifier ("" = none; FocusWarning.swift). Filled by
/// stretchMode's read of the record (one read of the original per photo) or by outOfFocus.
final class FocusCheckCache: @unchecked Sendable {
    static let shared = FocusCheckCache()
    private let lock = NSLock()
    private var values: [String: String] = [:]
    func value(_ id: String) -> String? { lock.lock(); defer { lock.unlock() }; return values[id] }
    func set(_ id: String, _ v: String) { lock.lock(); values[id] = v; lock.unlock() }
}

extension ReviewPhotoLibrary {
    /// The photo's setup record says the out-of-focus check judged it blurred (SetupRecord.focusCheck).
    func outOfFocus(for asset: PHAsset) async -> Bool {
        if let known = FocusCheckCache.shared.value(asset.localIdentifier) { return known == SetupRecord.outOfFocus }
        guard asset.mediaType == .image, let data = await originalData(for: asset) else { return false }
        let check = SetupRecord.readFields(from: data).fields["focusCheck"] ?? ""
        FocusCheckCache.shared.set(asset.localIdentifier, check)
        return check == SetupRecord.outOfFocus
    }
}
