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
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               photo-save deadlock): PhotoNaming holds no lock of its own; the counter and the mode are in
//               PhotoNameCounter.swift (build 12 froze: the counter's UserDefaults write ran inside the lock the mode
//               setter waited for on the main thread). -diagNameCounterStore YES: test counter written to its own key.
//

import Foundation
import Photos

/// No lock of its own: the counter and the mode (PhotoNameCounter.swift) each hold theirs only around in-memory values,
/// never across a UserDefaults write or anything else that can reach SwiftUI (build 12 freeze, 2027-01-01).
enum PhotoNaming {
    private static let counterKey = "photoNameCounter"
    /// -diagNameCounterStore YES (test launches, savelock.sh): the test counter is written to this key the way the real
    /// counter is written to its own, so a test exercises the store write without touching the user's counter. Removed
    /// again by the next test launch without the argument (tidyTestStore).
    static let testStoreKey = "diagPhotoNameCounter"

    /// A test launch (-diagCapture YES): names start TEST_ and go to the "justScope Tests" album.
    static var isTest: Bool { CaptureDiagnostics.isEnabled }

    private static func warn(_ line: String) { CaptureDiagnostics.mark(line, level: .warning) }

    private static let realCounter = PhotoNameCounter(read: { UserDefaults.standard.string(forKey: counterKey) },
                                                      write: { UserDefaults.standard.set($0, forKey: counterKey) },
                                                      warn: { warn($0) })
    /// Test launches count in memory only, so a test leaves the saved settings as it found them.
    private static let testCounter = PhotoNameCounter(read: { nil }, write: nil, warn: { warn($0) })
    private static let storedTestCounter = PhotoNameCounter(read: { UserDefaults.standard.string(forKey: testStoreKey) },
                                                            write: { UserDefaults.standard.set($0, forKey: testStoreKey) },
                                                            warn: { warn($0) })
    /// Until CameraModel sets it: its own starting mode.
    private static let mode = PhotoNameMode(CaptureMode.single.rawValue, warn: { warn($0) })

    /// The camera phone's shooting mode (Single, Burst, Stack, Video, Lucky), set by CameraModel whenever it changes.
    /// Names photos saved without a setup record ("Record setup in photos" off), so the mode is in every name.
    static var cameraMode: String? {
        get { mode.value }
        set { mode.value = newValue }
    }

    /// The next name (any thread), e.g. justScope_2026-12-17_2245_Jupiter_Lucky_014.
    static func next(mode: String?, date: Date = Date(), settings: TransferSettings = TransferSettings.load()) -> String {
        let test = isTest
        let counter = !test ? realCounter
            : UserDefaults.standard.bool(forKey: "diagNameCounterStore") ? storedTestCounter : testCounter
        let number = counter.next(today: PhotoNamePattern.day(date))
        let name = PhotoNamePattern.name(date: date, session: settings.sessionName, mode: mode, number: number, test: test)
        CaptureDiagnostics.mark("photo name: \(PhotoNamePattern.logText(name, session: settings.sessionName))")
        return name
    }

    /// Test launches (main, at the camera screen's start): removes the test counter key a -diagNameCounterStore launch
    /// left, so the device's preferences end as they were found. Not in a static initializer (a UserDefaults write
    /// there would run inside Swift's one-time lock).
    static func tidyTestStore() {
        guard isTest, !UserDefaults.standard.bool(forKey: "diagNameCounterStore"),
              UserDefaults.standard.object(forKey: testStoreKey) != nil else { return }
        UserDefaults.standard.removeObject(forKey: testStoreKey)
        CaptureDiagnostics.mark("photo names: test counter key removed (left by a -diagNameCounterStore launch)")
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
