//
// File: DigiScope/PhotoTransfer.swift
// Description: "Save photos on" (Design/Photo-Destination.md, confirmed by the operator 2026-12-11):
//              the setting (camera phone / remote / both, RAW and video each switchable) and the
//              camera phone's transfer queue. Every item waiting for the remote is kept as files in
//              Application Support/TransferQueue/<id>/ with a manifest written last, so the queue
//              survives a relaunch or crash. A file is deleted only after the remote confirms the
//              SHA-256 of every file it received matches AND that the item is saved in its Photos
//              (operator: "it must make sure that the transfer worked via a hash").
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
// Created: 2026-12-11
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): queue log lines tagged, so the
//               in-app self-test's own queue ("transfer (self-test queue):") is never read as real items
//

import CryptoKit
import Foundation

/// Where photos are saved. The iPad counts as a remote.
enum PhotoDestination: String, Codable, CaseIterable {
    case cameraPhone = "Camera phone"
    case remote = "Remote"
    case both = "Both"
}

/// The camera phone's "Save photos on" setting. Saved on its own, not in configurations (Q5).
struct TransferSettings: Codable, Equatable {
    var destination: PhotoDestination = .cameraPhone
    /// RAW (about 10 MB per photo on the iPhone 12) goes to the remote too.
    var sendRaw = false
    /// Videos go to the remote too.
    var sendVideo = false
    /// Session name typed by the user (2026-12-17): part of every photo's name, caption and album until changed.
    /// Held by the camera phone like the rest, so a name typed on the remote applies to the camera phone's saves.
    var sessionName = ""
    /// New photos and videos go into an album ("justScope", "justScope – <session>", tests in "justScope Tests").
    var useAlbums = true

    static let key = "photoTransfer"

    init(destination: PhotoDestination = .cameraPhone, sendRaw: Bool = false, sendVideo: Bool = false,
         sessionName: String = "", useAlbums: Bool = true) {
        self.destination = destination
        self.sendRaw = sendRaw
        self.sendVideo = sendVideo
        self.sessionName = sessionName
        self.useAlbums = useAlbums
    }

    // Saved settings and messages from builds before sessionName/useAlbums lack those keys: defaults, not a failure.
    private enum CodingKeys: String, CodingKey { case destination, sendRaw, sendVideo, sessionName, useAlbums }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        destination = try c.decode(PhotoDestination.self, forKey: .destination)
        sendRaw = try c.decode(Bool.self, forKey: .sendRaw)
        sendVideo = try c.decode(Bool.self, forKey: .sendVideo)
        sessionName = try c.decodeIfPresent(String.self, forKey: .sessionName) ?? ""
        useAlbums = try c.decodeIfPresent(Bool.self, forKey: .useAlbums) ?? true
    }

    /// Diagnostics only, for device tests that must leave the user's settings untouched:
    /// -diagTransferSetting camera|remote|both, -diagTransferRaw YES, -diagTransferVideo YES.
    /// Used instead of the saved setting for this launch; never saved.
    static var diagnosticsOverride: TransferSettings? {
        guard CaptureDiagnostics.isEnabled,
              let value = UserDefaults.standard.string(forKey: "diagTransferSetting")?.lowercased() else { return nil }
        var s = TransferSettings()
        s.destination = value == "remote" ? .remote : value == "both" ? .both : .cameraPhone
        s.sendRaw = UserDefaults.standard.bool(forKey: "diagTransferRaw")
        s.sendVideo = UserDefaults.standard.bool(forKey: "diagTransferVideo")
        return s
    }

    static func load(_ defaults: UserDefaults = .standard) -> TransferSettings {
        var s = loadSaved(defaults)
        // Diagnostics only (device test Tools/DeviceTests/photonames.sh): -diagPhotoSession NAME for this launch, never saved.
        if defaults === UserDefaults.standard, CaptureDiagnostics.isEnabled,
           let session = UserDefaults.standard.string(forKey: "diagPhotoSession") {
            s.sessionName = session
        }
        return s
    }

    private static func loadSaved(_ defaults: UserDefaults) -> TransferSettings {
        if defaults === UserDefaults.standard, let forced = diagnosticsOverride { return forced }
        guard let data = defaults.data(forKey: key) else { return TransferSettings() }
        do {
            return try JSONDecoder().decode(TransferSettings.self, from: data)
        } catch {
            CaptureDiagnostics.mark("transfer: saved setting could not be read (\(data.count) bytes), using Camera phone: \(error)")
            return TransferSettings()
        }
    }

    func save(_ defaults: UserDefaults = .standard) {
        if defaults === UserDefaults.standard, Self.diagnosticsOverride != nil {
            CaptureDiagnostics.mark("transfer: setting not saved (diagnostics override for this launch): \(summary)")
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(self), forKey: Self.key)
        } catch {
            CaptureDiagnostics.mark("transfer: setting could not be saved: \(error)")
        }
    }

    /// The camera phone's own Photos gets the item (Camera phone and Both).
    var savesOnCamera: Bool { destination != .remote }

    /// The item goes to the remote: photos always (unless Camera phone), RAW and video only when switched on.
    func sendsToRemote(_ kind: TransferKind) -> Bool {
        guard destination != .cameraPhone else { return false }
        switch kind {
        case .photo: return true
        case .video: return sendVideo
        }
    }

    var summary: String {
        "\(destination.rawValue), RAW \(sendRaw ? "sent" : "kept on camera phone"), video \(sendVideo ? "sent" : "kept on camera phone")"
            + ", session \(sessionName.isEmpty ? "none" : "set (\(sessionName.count) characters)"), albums \(useAlbums ? "on" : "off")"
    }
}

enum TransferKind: String, Codable {
    /// A photo (single, or a stack or burst result), with its RAW when sent.
    case photo
    case video
}

/// One file of a queued item.
struct TransferFile: Codable, Equatable {
    /// "photo", "raw" or "video".
    var role: String
    var name: String
    var size: Int64
    var sha256: String
}

/// One item waiting for the remote.
struct TransferItem: Codable, Equatable, Identifiable {
    var id: String
    var kind: TransferKind
    var created: Date
    var files: [TransferFile]
    /// Sends tried so far, and the last failure, shown and logged.
    var sendAttempts = 0
    var lastError: String?

    var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }
    var label: String { "\(kind.rawValue) \(id.prefix(8)) (\(files.map(\.role).joined(separator: "+")), \(TransferQueue.megabytes(totalSize)))" }
}

enum TransferHash {
    /// SHA-256 of a file, read in 1 MB pieces (videos are tens of MB), as lowercase hex.
    static func sha256(fileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// The camera phone's queue of items for the remote. Thread-safe; file work runs on the caller's
/// thread, so call it off the main thread for videos.
final class TransferQueue {
    static let shared = TransferQueue(folderName: "TransferQueue")
    static let sharedFolderName = "TransferQueue"

    let folder: URL
    /// The log lines' prefix: "transfer:" for the real queue, "transfer (self-test queue):" for the in-app test's own
    /// queues, so log checks never count the test's made-up items (final Build 5 device run 2026-12-15: its 2 items, a
    /// simulated all-zero remote hash and its confirmations were read as real: "8 queued, expected 7", HASH MISMATCH).
    var logTag: String { folder.lastPathComponent == Self.sharedFolderName ? "transfer:" : "transfer (self-test queue):" }
    private let lock = NSLock()
    private var items: [TransferItem] = []
    private static let manifestName = "item.json"

    /// Main thread: called after every change (count, waiting bytes) for the screens.
    var onChange: (() -> Void)?

    init(folderName: String) {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        folder = base.appendingPathComponent(folderName, isDirectory: true)
    }

    static func megabytes(_ bytes: Int64) -> String {
        String(format: "%.1f MB", Double(bytes) / 1_000_000)
    }

    var pending: [TransferItem] {
        lock.lock(); defer { lock.unlock() }
        return items
    }

    var pendingBytes: Int64 { pending.reduce(0) { $0 + $1.totalSize } }

    /// Reads the queue from disk (at start). A folder without a readable manifest is an item whose
    /// writing was interrupted: it is logged and kept aside (renamed), never deleted unread.
    func load() {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var loaded: [TransferItem] = []
        let entries = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for dir in entries where !dir.lastPathComponent.hasSuffix(".incomplete") {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else { continue }
            let manifest = dir.appendingPathComponent(Self.manifestName)
            do {
                let item = try JSONDecoder().decode(TransferItem.self, from: Data(contentsOf: manifest))
                let missing = item.files.filter { !fm.fileExists(atPath: dir.appendingPathComponent($0.name).path) }
                if missing.isEmpty {
                    loaded.append(item)
                } else {
                    CaptureDiagnostics.mark("\(logTag) queued item \(item.label) is missing \(missing.map(\.name)); kept aside")
                    try? fm.moveItem(at: dir, to: dir.appendingPathExtension("incomplete"))
                }
            } catch {
                CaptureDiagnostics.mark("\(logTag) queue folder \(dir.lastPathComponent) has no readable manifest (\(error.localizedDescription)); kept aside")
                try? fm.moveItem(at: dir, to: dir.appendingPathExtension("incomplete"))
            }
        }
        loaded.sort { $0.created < $1.created }
        lock.lock(); items = loaded; lock.unlock()
        CaptureDiagnostics.mark("\(logTag) queue loaded, \(loaded.count) item(s) waiting, \(Self.megabytes(pendingBytes))")
        changed()
    }

    /// Adds an item. Each file is either data or a file to move in (videos). The manifest is
    /// written last, so a crash midway leaves no half item in the queue.
    @discardableResult
    func enqueue(kind: TransferKind, files: [(role: String, source: TransferSource)]) throws -> TransferItem {
        let fm = FileManager.default
        let id = UUID().uuidString
        let dir = folder.appendingPathComponent(id, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var written: [TransferFile] = []
        do {
            for (role, source) in files {
                let name: String
                let url: URL
                switch source {
                case .data(let data, let ext):
                    name = "\(role).\(ext)"
                    url = dir.appendingPathComponent(name)
                    try data.write(to: url, options: .atomic)
                case .file(let src):
                    name = "\(role).\(src.pathExtension.isEmpty ? "bin" : src.pathExtension)"
                    url = dir.appendingPathComponent(name)
                    try fm.moveItem(at: src, to: url)
                }
                let size = (try fm.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
                written.append(TransferFile(role: role, name: name, size: size, sha256: try TransferHash.sha256(fileAt: url)))
            }
            let item = TransferItem(id: id, kind: kind, created: Date(), files: written)
            try JSONEncoder().encode(item).write(to: dir.appendingPathComponent(Self.manifestName), options: .atomic)
            lock.lock(); items.append(item); lock.unlock()
            CaptureDiagnostics.mark("\(logTag) queued \(item.label), sha256 \(written.map { "\($0.role) \($0.sha256.prefix(12))" }.joined(separator: ", ")); \(pending.count) waiting")
            changed()
            return item
        } catch {
            CaptureDiagnostics.mark("\(logTag) could not queue a \(kind.rawValue): \(error.localizedDescription); its files kept in \(id).incomplete")
            try? fm.moveItem(at: dir, to: dir.appendingPathExtension("incomplete"))
            throw error
        }
    }

    func fileURL(_ item: TransferItem, _ file: TransferFile) -> URL {
        folder.appendingPathComponent(item.id, isDirectory: true).appendingPathComponent(file.name)
    }

    enum ConfirmResult: Equatable {
        /// Hashes matched and the remote saved it: the camera phone's copy is deleted.
        case done
        /// The remote's hash differs for these roles: kept, to be sent again.
        case hashMismatch([String])
        /// The remote received it but could not save it: kept.
        case notSaved(String)
        /// No such item (already confirmed): nothing to do.
        case unknownItem
    }

    /// The remote's answer for an item: the SHA-256 it computed per role, and whether it is now in
    /// its Photos. Deletes only when every hash matches and it is saved.
    func confirm(id: String, remoteHashes: [String: String], saved: Bool, error: String?) -> ConfirmResult {
        guard let item = pending.first(where: { $0.id == id }) else {
            CaptureDiagnostics.mark("\(logTag) confirmation for unknown item \(id.prefix(8)) ignored (already done?)")
            return .unknownItem
        }
        let mismatched = item.files.filter { remoteHashes[$0.role] != $0.sha256 }.map(\.role)
        if !mismatched.isEmpty {
            let detail = item.files.filter { mismatched.contains($0.role) }.map { file in
                "\(file.role) camera \(file.sha256.prefix(12)) remote \(remoteHashes[file.role].map { String($0.prefix(12)) } ?? "none")"
            }
            CaptureDiagnostics.mark("\(logTag) HASH MISMATCH for \(item.label): \(detail.joined(separator: "; ")); kept, will send again")
            record(failure: "Transfer check failed (\(mismatched.joined(separator: ", "))); sending again", for: id)
            return .hashMismatch(mismatched)
        }
        guard saved else {
            let reason = error ?? "the remote could not save it"
            CaptureDiagnostics.mark("\(logTag) \(item.label) arrived intact but was NOT saved on the remote: \(reason); kept")
            record(failure: "Not saved on the remote: \(reason)", for: id)
            return .notSaved(reason)
        }
        do {
            try FileManager.default.removeItem(at: folder.appendingPathComponent(id, isDirectory: true))
        } catch {
            // Confirmed but not deleted: logged; it would be offered again and ignored by the remote.
            CaptureDiagnostics.mark("\(logTag) \(item.label) confirmed but its files could not be deleted: \(error.localizedDescription)")
        }
        lock.lock(); items.removeAll { $0.id == id }; lock.unlock()
        CaptureDiagnostics.mark("\(logTag) \(item.label) confirmed by the remote (hashes match, saved in its Photos); deleted here; \(pending.count) waiting")
        changed()
        return .done
    }

    /// A send that failed (link dropped, send error): counted and kept.
    func record(failure: String, for id: String) {
        lock.lock()
        if let i = items.firstIndex(where: { $0.id == id }) {
            items[i].sendAttempts += 1
            items[i].lastError = failure
            let item = items[i]
            lock.unlock()
            try? JSONEncoder().encode(item).write(to: folder.appendingPathComponent(id).appendingPathComponent(Self.manifestName), options: .atomic)
        } else {
            lock.unlock()
        }
        changed()
    }

    private func changed() {
        DispatchQueue.main.async { self.onChange?() }
    }
}

enum TransferSource {
    case data(Data, ext: String)
    /// Moved into the queue (videos, RAW temp files).
    case file(URL)
}
