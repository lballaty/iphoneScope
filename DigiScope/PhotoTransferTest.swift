//
// File: DigiScope/PhotoTransferTest.swift
// Description: Diagnostics-only self-test of the transfer queue (PhotoTransfer.swift), run with
//              -diagCapture YES -diagTransferTest YES (Simulator or device). It uses its own folder
//              (Application Support/TransferQueueTest) and its own settings domain, never the real
//              queue or settings, and removes both at the end. Checks: hashes, the queue surviving
//              a reload, a hash mismatch or "not saved" never deleting, a confirmed item deleted,
//              an interrupted write kept aside, the setting's save/load, and that each always-on
//              self-check (TransferSelfCheck.swift) fires on its defect and not on normal use. Every result is a
//              "transfer test:" mark, ending in "PASS n/n" or "FAIL".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
// Created: 2026-12-11
//

import Foundation

enum PhotoTransferTest {
    static func runIfRequested() {
        guard CaptureDiagnostics.isEnabled else { return }
        if UserDefaults.standard.bool(forKey: "diagTransferCleanup") { cleanUpAfterDeviceTest() }
        guard UserDefaults.standard.bool(forKey: "diagTransferTest") else { return }
        DispatchQueue.global(qos: .utility).async { run() }
    }

    /// -diagTransferCleanup YES: after a device test, removes what "Save photos on" stored, so the
    /// device's settings match the state found before the test. Waiting items are never deleted:
    /// if any are queued, it says so and leaves the queue.
    private static func cleanUpAfterDeviceTest() {
        let defaults = UserDefaults.standard
        let keys = [TransferSettings.key, "transferSavedItems", "transferSavedItemsOrder"]
        let present = keys.filter { defaults.object(forKey: $0) != nil }
        present.forEach { defaults.removeObject(forKey: $0) }
        let queue = TransferQueue(folderName: "TransferQueue")
        queue.load()
        let waiting = queue.pending.count
        CaptureDiagnostics.mark("transfer test: cleanup removed \(present.isEmpty ? "nothing" : present.joined(separator: ", "))\(waiting > 0 ? "; \(waiting) item(s) still queued, LEFT IN PLACE" : "; queue empty")")
    }

    private static func run() {
        var passed = 0
        var failed: [String] = []
        func check(_ ok: Bool, _ what: String) {
            if ok { passed += 1 } else { failed.append(what) }
            CaptureDiagnostics.mark("transfer test: \(ok ? "ok" : "FAILED") – \(what)")
        }
        let fm = FileManager.default
        let folderName = "TransferQueueTest"
        let probe = TransferQueue(folderName: folderName)
        try? fm.removeItem(at: probe.folder)
        defer { try? fm.removeItem(at: probe.folder) }

        // Queue a photo with RAW, and a video moved in from a temporary file.
        let photo = Data((0..<2_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let raw = Data((0..<1_000_000).map { UInt8(truncatingIfNeeded: $0 &* 7) })
        let videoTemp = fm.temporaryDirectory.appendingPathComponent("transfer-test-\(UUID().uuidString).mov")
        let video = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* 13) })
        let q = TransferQueue(folderName: folderName)
        q.load()
        do {
            try video.write(to: videoTemp)
            let a = try q.enqueue(kind: .photo, files: [("photo", .data(photo, ext: "heic")), ("raw", .data(raw, ext: "dng"))])
            let b = try q.enqueue(kind: .video, files: [("video", .file(videoTemp))])
            check(a.files.first { $0.role == "photo" }?.sha256 == TransferHash.sha256(photo), "photo hash matches its bytes")
            check(a.files.first { $0.role == "raw" }?.sha256 == TransferHash.sha256(raw), "RAW hash matches its bytes")
            check(b.files.first?.sha256 == TransferHash.sha256(video) && b.files.first?.size == Int64(video.count),
                  "video hash and size match (streamed hashing)")
            check(!fm.fileExists(atPath: videoTemp.path), "video file moved into the queue")

            // The queue survives a relaunch.
            let reloaded = TransferQueue(folderName: folderName)
            reloaded.load()
            check(reloaded.pending.map(\.id) == [a.id, b.id] && reloaded.pending[0].files == a.files,
                  "queue reloaded in order with the same files and hashes")

            // A wrong hash never deletes.
            var hashes = Dictionary(uniqueKeysWithValues: a.files.map { ($0.role, $0.sha256) })
            var wrong = hashes
            wrong["raw"] = String(repeating: "0", count: 64)
            check(reloaded.confirm(id: a.id, remoteHashes: wrong, saved: true, error: nil) == .hashMismatch(["raw"]),
                  "hash mismatch reported for the RAW")
            check(fm.fileExists(atPath: reloaded.fileURL(a, a.files[1]).path) && reloaded.pending.count == 2,
                  "after a mismatch the item is still queued")

            // Intact but not saved on the remote: kept.
            check(reloaded.confirm(id: a.id, remoteHashes: hashes, saved: false, error: "Photos access refused") == .notSaved("Photos access refused"),
                  "not saved on the remote reported")
            let again = TransferQueue(folderName: folderName)
            again.load()
            check(again.pending.first?.sendAttempts == 2 && again.pending.first?.lastError?.contains("Photos access refused") == true,
                  "failures counted and kept across a reload")

            // Confirmed: deleted, once.
            check(again.confirm(id: a.id, remoteHashes: hashes, saved: true, error: nil) == .done, "confirmed item done")
            check(!fm.fileExists(atPath: again.folder.appendingPathComponent(a.id).path) && again.pending.map(\.id) == [b.id],
                  "confirmed item's files deleted, the video still waiting")
            check(again.confirm(id: a.id, remoteHashes: hashes, saved: true, error: nil) == .unknownItem,
                  "a second confirmation is ignored")
            hashes = ["video": b.files[0].sha256]
            check(again.confirm(id: b.id, remoteHashes: hashes, saved: true, error: nil) == .done && again.pending.isEmpty,
                  "video confirmed, queue empty")

            // An interrupted write (no manifest) is kept aside, not counted, not deleted.
            let broken = again.folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try fm.createDirectory(at: broken, withIntermediateDirectories: true)
            try Data([1, 2, 3]).write(to: broken.appendingPathComponent("photo.heic"))
            let afterCrash = TransferQueue(folderName: folderName)
            afterCrash.load()
            check(afterCrash.pending.isEmpty && fm.fileExists(atPath: broken.appendingPathExtension("incomplete").path),
                  "an item without a manifest is kept aside, not queued")
        } catch {
            check(false, "unexpected error: \(error)")
        }
        try? fm.removeItem(at: videoTemp)

        // The setting: default, save and load, in a separate settings domain.
        let suite = "DigiScope.transferTest"
        if let defaults = UserDefaults(suiteName: suite) {
            defaults.removePersistentDomain(forName: suite)
            check(TransferSettings.load(defaults) == TransferSettings() && TransferSettings().destination == .cameraPhone,
                  "default is Camera phone, nothing sent")
            let s = TransferSettings(destination: .remote, sendRaw: true, sendVideo: false)
            s.save(defaults)
            check(TransferSettings.load(defaults) == s, "setting saved and loaded")
            check(s.sendsToRemote(.photo) && !s.sendsToRemote(.video) && !s.savesOnCamera, "Remote: photo sent, video kept, nothing in camera Photos")
            let both = TransferSettings(destination: .both, sendRaw: false, sendVideo: true)
            check(both.sendsToRemote(.video) && both.savesOnCamera, "Both: video sent and saved on the camera phone")
            check(!TransferSettings().sendsToRemote(.photo), "Camera phone: nothing sent")
            defaults.removePersistentDomain(forName: suite)
        } else {
            check(false, "test settings domain unavailable")
        }

        // Self-checks (TransferSelfCheck.swift): each fires on the defect it watches for, and not on normal use.
        let sc = TransferSelfCheck.shared
        sc.testing = true
        defer { sc.testing = false }
        sc.reset()
        let normal = (1...TransferSelfCheck.sendLimitPerMinute).map { sc.sending(id: "t\($0)", label: "test \($0)", attempt: 1) }
        check(!normal.contains(true), "self-check: \(TransferSelfCheck.sendLimitPerMinute) sends in a minute pass")
        check(sc.sending(id: "storm", label: "test storm", attempt: 1), "self-check: one more send in that minute is a resend storm")
        sc.reset()
        check(!sc.sending(id: "a", label: "test a", attempt: TransferSelfCheck.attemptLimit), "self-check: attempt \(TransferSelfCheck.attemptLimit) passes")
        check(sc.sending(id: "a", label: "test a", attempt: TransferSelfCheck.attemptLimit + 1), "self-check: attempt \(TransferSelfCheck.attemptLimit + 1) fails")
        sc.reset()
        let access = (1...TransferSelfCheck.messageLimit).map { _ in sc.messageSent(TransferMessage(remoteAccess: .allowed)) }
        check(!access.contains(true), "self-check: \(TransferSelfCheck.messageLimit) access messages in 10 s pass")
        check(sc.messageSent(TransferMessage(remoteAccess: .allowed)), "self-check: one more is a message loop")
        sc.reset()
        let statuses = (1...TransferSelfCheck.messageLimit + 5).map { _ in sc.messageSent(TransferMessage(status: TransferStatus(settings: TransferSettings(), waiting: 0, waitingBytes: 0))) }
        check(!statuses.contains(true), "self-check: status messages have their own higher limit")
        sc.reset()
        check(sc.photosPromptRequested(), "self-check: Photos prompt without a Continue tap fails")
        sc.userContinued()
        check(!sc.photosPromptRequested(), "self-check: Photos prompt right after Continue passes")
        sc.reset()

        // Banner fit (BannerFitCheck): the longest real texts fit 2 lines on a 320 pt phone (288 pt after the
        // banner's side padding); a text too long for it is caught (text measuring is safe off the main thread).
        let longest = ["Storage low (99999.9 MB free), 999 waiting to send. Connect the remote, or choose Camera phone.",
                       "999 items waiting to send (99999.9 MB) · sending photo 1 of 999"]
        for text in longest {
            let lines = BannerFitCheck.linesNeeded(text, width: 288)
            check(lines <= 2, "banner: \(lines) line(s) at 288 pt: \(text)")
        }
        let tooLong = String(repeating: "Storage low, photos waiting to send, connect the remote. ", count: 3)
        check(BannerFitCheck.linesNeeded(tooLong, width: 288) > 2, "banner: a text too long for 2 lines is caught")

        let total = passed + failed.count
        CaptureDiagnostics.mark(failed.isEmpty
            ? "transfer test: PASS \(passed)/\(total)"
            : "transfer test: FAIL \(failed.count)/\(total): \(failed.joined(separator: "; "))")
    }
}
