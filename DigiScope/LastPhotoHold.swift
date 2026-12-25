//
// File: DigiScope/LastPhotoHold.swift
// Description: Press and hold on the last-photo slot next to the shutter (Design/Press-And-Hold.md): a small menu for
//              the newest justScope photo, named, with Delete, Flag, Reject and Share. Controller conditions
//              (2026-12-25): justScope photos only (the app's albums; never a newer photo from another app); Delete
//              goes through Photos, which asks to confirm and keeps the photo in Recently Deleted for 30 days; in test
//              mode only a photo the test itself took (TestPhotoRecord) can be deleted. On the remote the same menu acts
//              on the camera phone's newest photo through the link (RemoteCommand.lastPhoto; Share uses the remote's own
//              copy of the last photo). Every step is logged as hold.lastPhoto lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
// Created: 2026-12-25
//

import Photos
import SwiftUI
import UIKit

/// The newest justScope photo and what is done to it (camera phone, or a phone saving photos itself).
@MainActor
enum LastPhotoActions {
    struct Target {
        let asset: PHAsset
        let name: String
        var flagged: Bool { asset.isFavorite }
    }

    static func log(_ text: String, level: DiagLevel? = nil) { HoldCenter.log(.lastPhoto, text, level: level) }

    /// The newest photo in justScope's own albums (needs read access to the library; the first use asks).
    static func newest(_ library: ReviewPhotoLibrary) async -> Target? {
        await library.open(.album)
        let ids = library.all.map(\.localIdentifier)
        guard let id = LastPhotoRules.target(newestFirst: ids, appIDs: library.appIDs),
              let asset = library.all.first(where: { $0.localIdentifier == id }) else {
            log("no justScope photo found (\(ids.count) in the app's albums, access \(library.access))", level: .warning)
            return nil
        }
        let name = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? String(localized: "Last photo")
        log("target \(ReviewLog.ref(asset)) (newest of \(ids.count) in the app's albums)")
        return Target(asset: asset, name: name)
    }

    /// Test mode: only a photo the test took may be deleted (controller 2026-12-25).
    static func deleteAllowed(_ t: Target, library: ReviewPhotoLibrary) -> Bool {
        let testMode = CaptureDiagnostics.isEnabled
        let recorded = testMode ? ((try? DiagnosticsLog.folder()).map { TestPhotoRecord.read(in: $0) } ?? []) : []
        return LastPhotoRules.deleteAllowed(isAppPhoto: library.appIDs.contains(t.asset.localIdentifier),
                                            testMode: testMode, recordedByTest: recorded.contains(t.asset.localIdentifier))
    }

    /// Delete, Flag (or unflag) or Reject (or un-reject); the message to show. Share is not done here (see the view).
    static func act(_ action: LastPhotoAction, on t: Target, library: ReviewPhotoLibrary) async -> LocalizedStringResource {
        switch action {
        case .delete:
            guard deleteAllowed(t, library: library) else {
                log("delete \(ReviewLog.ref(t.asset)) refused: test mode and not a photo this test took", level: .warning)
                return "Not deleted: a test deletes only the photos it took"
            }
            switch await library.deleteOutcome([t.asset]) {
            case .deleted:
                log("delete \(ReviewLog.ref(t.asset)): done (in Recently Deleted)")
                return "Deleted \(t.name) – it stays in Recently Deleted for 30 days"
            case .cancelled:
                log("delete \(ReviewLog.ref(t.asset)): cancelled")
                return "Not deleted"
            case .failed(let ref):
                log("delete \(ReviewLog.ref(t.asset)) FAILED, ref \(ref)", level: .error)
                return "Deleting failed (ref \(ref))"
            }
        case .flag:
            let on = !t.flagged
            let after = await library.setFlagged(t.asset, on)
            log("flag \(ReviewLog.ref(t.asset)): \(on) -> now \(after.isFavorite)", level: after.isFavorite == on ? nil : .error)
            guard after.isFavorite == on else { return "Flag not changed – see the log" }
            return on ? "Flagged \(t.name)" : "Flag removed from \(t.name)"
        case .reject:
            let on = !library.isRejected(t.asset)
            library.setRejected(t.asset, on)
            log("reject \(ReviewLog.ref(t.asset)): \(on)")
            return on ? "Rejected \(t.name)" : "No longer rejected: \(t.name)"
        case .share:
            return "Share"
        }
    }

    /// From the remote (RemoteCommand.lastPhoto): finds the newest photo and acts on it here, on the camera phone.
    static func perform(_ action: LastPhotoAction, from source: String) async -> LocalizedStringResource? {
        log("\(action.rawValue) asked by \(source)")
        guard action != .share else { return nil }
        let library = ReviewPhotoLibrary()
        guard let t = await newest(library) else { return "No justScope photo to act on" }
        return await act(action, on: t, library: library)
    }
}

/// The hold's menu on the camera phone (or a phone that saves its own photos): opened with `open()`.
@MainActor
final class LastPhotoHoldModel: ObservableObject {
    @Published var target: LastPhotoActions.Target?
    @Published var showMenu = false
    @Published var shareURLs: [URL]?
    @Published var rejected = false
    let library = ReviewPhotoLibrary()
    /// Where messages go (the camera's message line).
    var show: (LocalizedStringResource) -> Void = { _ in }

    func open() {
        Task {
            guard let t = await LastPhotoActions.newest(library) else {
                show("No justScope photo to act on")
                return
            }
            target = t
            rejected = library.isRejected(t.asset)
            showMenu = true
            LastPhotoActions.log("menu shown for \(ReviewLog.ref(t.asset))")
        }
    }

    func choose(_ action: LastPhotoAction) {
        guard let t = target else { return }
        LastPhotoActions.log("\(action.rawValue) chosen")
        Task {
            if action == .share {
                let urls = await library.shareFiles([t.asset])
                if urls.isEmpty { show("Could not prepare the photo for sharing") } else { shareURLs = urls }
                return
            }
            show(await LastPhotoActions.act(action, on: t, library: library))
        }
    }
}

/// The remote's menu: Delete / Flag / Reject go to the camera phone; Share shares the remote's copy of the last photo.
struct RemoteLastPhotoMenu: ViewModifier {
    @Binding var isPresented: Bool
    let image: UIImage?
    let send: (LastPhotoAction) -> Void
    @State private var confirmDelete = false
    @State private var shareImage: ShareImageItem?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(Text("Last photo on the camera phone"), isPresented: $isPresented, titleVisibility: .visible) {
                Button("Delete…", role: .destructive) { confirmDelete = true }
                Button("Flag or unflag") { send(.flag) }
                Button("Reject or keep") { send(.reject) }
                if image != nil {
                    Button("Share") {
                        HoldCenter.log(.lastPhoto, "share chosen on the remote (its own copy)")
                        shareImage = image.map(ShareImageItem.init)
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert(Text("Delete the last photo on the camera phone?"), isPresented: $confirmDelete) {
                Button("Delete", role: .destructive) { send(.delete) }
                Button("Cancel", role: .cancel) { HoldCenter.log(.lastPhoto, "delete cancelled on the remote") }
            } message: {
                Text("The camera phone asks to confirm too. The photo stays in Recently Deleted for 30 days.")
            }
            .sheet(item: $shareImage) { item in ImageShareSheet(image: item.image) }
    }
}

struct ShareImageItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// The system share sheet for one picture (the remote's copy of the last photo).
struct ImageShareSheet: UIViewControllerRepresentable {
    let image: UIImage
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        vc.completionWithItemsHandler = { activity, done, _, error in
            HoldCenter.log(.lastPhoto, "share on the remote: \(error.map { "FAILED \($0.localizedDescription)" } ?? (done ? "done" : "cancelled"))\(activity.map { " (\($0.rawValue))" } ?? "")",
                           level: error == nil ? nil : .error)
        }
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// The camera phone's menu, attached to the camera screen.
struct LastPhotoHoldMenu: ViewModifier {
    @ObservedObject var model: LastPhotoHoldModel

    func body(content: Content) -> some View {
        content
            .confirmationDialog(Text(verbatim: model.target?.name ?? ""), isPresented: $model.showMenu, titleVisibility: .visible) {
                Button("Delete…", role: .destructive) { model.choose(.delete) }
                Button(model.target?.flagged == true ? "Remove flag" : "Flag") { model.choose(.flag) }
                Button(model.rejected ? "Keep (not rejected)" : "Reject") { model.choose(.reject) }
                Button("Share") { model.choose(.share) }
                Button("Cancel", role: .cancel) { LastPhotoActions.log("menu cancelled") }
            } message: {
                Text("The newest justScope photo. Delete asks to confirm; deleted photos stay in Recently Deleted for 30 days.")
            }
            .sheet(isPresented: Binding(get: { model.shareURLs != nil }, set: { if !$0 { model.shareURLs = nil } })) {
                ReviewShareSheet(urls: model.shareURLs ?? [])
            }
    }
}
