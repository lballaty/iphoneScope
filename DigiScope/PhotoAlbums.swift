//
// File: DigiScope/PhotoAlbums.swift
// Description: Names and albums at the moment of saving (PhotoNamePattern.swift holds the pattern). PhotoNaming hands
//              out the next name (session and "Put photos in albums" from TransferSettings, test runs marked TEST_,
//              numbers per day). PhotoAlbums adds new Photos items to their album, creating it the first time.
//              Albums need read/write access to the library (the app otherwise only adds); without it the item is
//              saved as before, outside any album, and the reason is logged once per launch. Logged:
//              "photo name: …" (session shown as ‹session›) and "album: … added|created|skipped (…)".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
// Created: 2026-12-17
//

import Foundation
import Photos

enum PhotoNaming {
    private static let counterKey = "photoNameCounter"
    private static let lock = NSLock()

    /// A test launch (-diagCapture YES): names start TEST_ and go to the "justScope Tests" album.
    static var isTest: Bool { CaptureDiagnostics.isEnabled }

    /// The next name (any thread), e.g. justScope_2026-12-17_2245_Jupiter_Lucky_014.
    /// Test launches count in memory only, so a test leaves the saved settings as it found them.
    private static var testCounter: String?
    /// Until CameraModel sets it: its own starting mode.
    private static var currentMode: String? = CaptureMode.single.rawValue

    /// The camera phone's shooting mode (Single, Burst, Stack, Video, Lucky), set by CameraModel whenever it changes.
    /// Names photos saved without a setup record ("Record setup in photos" off), so the mode is in every name.
    static var cameraMode: String? {
        get { lock.withLock { currentMode } }
        set { lock.withLock { currentMode = newValue } }
    }

    static func next(mode: String?, date: Date = Date(), settings: TransferSettings = TransferSettings.load()) -> String {
        lock.lock()
        let today = PhotoNamePattern.day(date)
        let step: (number: Int, stored: String)
        if isTest {
            step = PhotoNamePattern.nextNumber(stored: testCounter, today: today)
            testCounter = step.stored
        } else {
            step = PhotoNamePattern.nextNumber(stored: UserDefaults.standard.string(forKey: counterKey), today: today)
            UserDefaults.standard.set(step.stored, forKey: counterKey)
        }
        lock.unlock()
        let name = PhotoNamePattern.name(date: date, session: settings.sessionName, mode: mode, number: step.number, test: isTest)
        CaptureDiagnostics.mark("photo name: \(PhotoNamePattern.logText(name, session: settings.sessionName))")
        return name
    }
}

enum PhotoAlbums {
    private static let lock = NSLock()
    private static var loggedNoAccess = false

    /// Puts newly saved items (their Photos identifiers) into their album, creating it the first time. Runs after
    /// the save, so an album problem never costs the item; one at a time (AlbumFiler), so two saves at once never
    /// make two albums of the same name. Nothing happens when "Put photos in albums" is off or access is refused.
    static func file(_ ids: [String], name: String?, settings: TransferSettings, capture: String? = nil) async {
        guard settings.useAlbums, !ids.isEmpty else { return }
        guard await mayUseAlbums() else { return }
        await AlbumFiler.shared.file(ids, title: title(forName: name, settings: settings), capture: capture)
    }

    /// Read/write access, asked the first time albums are used (iOS shows its own question: full or limited access).
    /// With limited access the app can still make albums of the items it adds itself.
    static func mayUseAlbums() async -> Bool {
        var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            // Logged before iOS shows its question: until someone answers it, no album line follows.
            CaptureDiagnostics.mark("album: asking iOS for library access (first time); waiting for the answer on this device")
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            CaptureDiagnostics.mark("permission Photos (read/write, for albums): now \(DiagnosticsLog.photosName(status))")
        }
        let ok = status == .authorized || status == .limited
        if !ok {
            let first = lock.withLock { () -> Bool in let f = !loggedNoAccess; loggedNoAccess = true; return f }
            if first {
                CaptureDiagnostics.mark("album: skipped (Photos access for albums is \(DiagnosticsLog.photosName(status)); items saved outside albums)",
                                        level: .warning)
            }
        }
        return ok
    }

    /// The album title for a new item: from its name (test names go to the tests album) and the session.
    static func title(forName name: String?, settings: TransferSettings) -> String {
        PhotoNamePattern.album(session: settings.sessionName, test: name.map(PhotoNamePattern.isTestName) ?? PhotoNaming.isTest)
    }

    /// Which album, for the log (the session name is typed text and never logged).
    static func logName(_ title: String) -> String {
        title == PhotoNamePattern.testAlbum ? "tests" : title == PhotoNamePattern.product ? "justScope" : "session"
    }
}

/// One album change at a time, with the albums found or made in this launch remembered by title.
actor AlbumFiler {
    static let shared = AlbumFiler()
    private var known: [String: String] = [:]

    private final class Made: @unchecked Sendable { var id: String? }

    func file(_ ids: [String], title: String, capture: String?) async {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        guard assets.count > 0 else {
            CaptureDiagnostics.mark("album: not added (\(PhotoAlbums.logName(title)) album): the \(ids.count) new item(s) were not found",
                                    level: .warning, capture: capture)
            return
        }
        let album = existing(title)
        let made = Made()
        do {
            try await PHPhotoLibrary.shared().performChanges {
                if let album, let change = PHAssetCollectionChangeRequest(for: album) {
                    change.addAssets(assets)
                } else {
                    let create = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
                    create.addAssets(assets)
                    made.id = create.placeholderForCreatedAssetCollection.localIdentifier
                }
            }
            if let id = made.id { known[title] = id }
            CaptureDiagnostics.mark("album: \(assets.count) item(s) \(made.id != nil ? "added to a new" : "added to the") \(PhotoAlbums.logName(title)) album",
                                    capture: capture)
        } catch {
            let e = error as NSError
            CaptureDiagnostics.mark("album: not added (\(PhotoAlbums.logName(title)) album): \(e.domain) \(e.code) \(e.localizedDescription); the item(s) are saved",
                                    level: .error, capture: capture)
        }
    }

    /// The album, if it exists (looked up by title once per launch, then by its identifier).
    private func existing(_ title: String) -> PHAssetCollection? {
        if let id = known[title],
           let found = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject {
            return found
        }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title == %@", title)
        let found = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject
        if let found { known[title] = found.localIdentifier }
        return found
    }
}
