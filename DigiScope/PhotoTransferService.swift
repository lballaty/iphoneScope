//
// File: DigiScope/PhotoTransferService.swift
// Description: "Save photos on" over the link (Design/Photo-Destination.md). Camera phone: sends the
//              queued items (PhotoTransfer.swift) one at a time as file transfers, waits for the
//              remote's confirmation (SHA-256 per file + saved in its Photos) and only then deletes;
//              a link drop, send error, hash mismatch or save failure keeps the item and it is sent
//              again. Remote (iPhone or iPad): hashes what arrives, saves it to its Photos (add-only
//              access, asked when Remote/Both is chosen) and confirms; an item it already saved is
//              confirmed again without a second copy. Both: share the setting and the
//              "N waiting to send" status. Messages ride in an optional packet field, so builds
//              without this feature ignore them.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
// Created: 2026-12-11
// Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-04): the remote's save sets the
//               Photos item's location from the file's own GPS (FileLocation.swift) and logs it ("none in file" without)
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-07): stripLine (one short line for
//               the strip below the photo); a shorter reminder
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02): the remote's
//               save hands the new item to JustTakenCheck; items in transfer are counted as "arriving" for review;
//               (-04) the strip line shows the just-taken warning as its own text, not "Not saved on the remote"
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               Mac texts and System Settings for Photos access on the Mac remote
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): the reminder after loading a framing or configuration only when it matters
//               (TransferReminderRule: a remote connected, or photos set to go to one; once per session per
//               destination), shown or suppressed with the reason in the log
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               photo-save deadlock): items saved here kept in memory under savedLock and written to UserDefaults after
//               the lock is released (the lock was held across the writes: the build 12 freeze pattern)
//

import Combine
import CoreLocation
import Foundation
import Photos
import UIKit

/// Camera phone's transfer state, shown on both screens.
struct TransferStatus: Codable, Equatable {
    var settings: TransferSettings
    var waiting: Int
    var waitingBytes: Int64
    /// "photo 2 of 3" while sending.
    var sending: String?
    /// Last failure, shown in red until the next success.
    var problem: String?
    /// After a framing or configuration is loaded: check where photos go (operator, Q5).
    var reminder: String? = nil
    /// The camera phone's free storage is getting short of what the waiting items need (Q4).
    var storageWarning: String? = nil
    /// The remote may not (yet) add photos: they wait on the camera phone.
    var accessNote: String? = nil

    /// "3 items waiting to send (14.2 MB)" on screen, or nil when nothing waits.
    var waitingText: LocalizedStringResource? {
        guard waiting > 0 else { return nil }
        return "\(waiting) items waiting to send (\(TransferStatus.shownSize(waitingBytes)))"
    }

    /// A size on screen, in the phone's number format and units ("14.2 MB").
    static func shownSize(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

    /// `problem` on screen. It stays English on the link (the just-taken check reads it, and older builds show it),
    /// and is put in this phone's language here; an unknown one is shown as it came.
    static func shownProblem(_ problem: String) -> LocalizedStringResource {
        if let device = JustTaken.missingDevice(problem) {
            return device == .remote ? "A photo just taken isn't in Photos on the remote. Review there would not show it."
                : "A photo just taken isn't in Photos on the camera phone. Review there would not show it."
        }
        switch problem {
        case "A photo arrived damaged on the remote; sending it again":
            return LocalizedStringResource("A photo arrived damaged on the remote; sending it again")
        case "A photo could not be queued for the remote, so it was saved on the camera phone":
            return LocalizedStringResource("A photo could not be queued for the remote, so it was saved on the camera phone")
        case "A video could not be queued for the remote, so it was saved on the camera phone":
            return LocalizedStringResource("A video could not be queued for the remote, so it was saved on the camera phone")
        default:
            let prefix = "Not saved on the remote: "
            if problem.hasPrefix(prefix) {
                return LocalizedStringResource("Not saved on the remote: \(String(problem.dropFirst(prefix.count)))",
                                               comment: "The argument is the remote's reason, from the system")
            }
            return "\(problem)"
        }
    }
}

/// The remote's answer for one item.
struct TransferAck: Codable, Equatable {
    var id: String
    /// SHA-256 the remote computed, per role ("photo", "raw", "video").
    var hashes: [String: String]
    var saved: Bool
    var error: String?
}

/// The remote's add-only Photos access, as it tells the camera phone. The camera phone sends
/// nothing until it is `.allowed` (operator, 2026-12-11: the permission must never be asked by an
/// arriving photo).
enum RemotePhotosAccess: String, Codable {
    case notAsked, allowed, refused
}

/// Transfer messages between the phones (Packet.transfer in RemoteLink).
struct TransferMessage: Codable, Equatable {
    /// Camera → remote: the setting and the queue.
    var status: TransferStatus? = nil
    /// Remote → camera: change the setting (chosen on the remote).
    var setSettings: TransferSettings? = nil
    /// Remote → camera: one item checked and saved (or not).
    var ack: TransferAck? = nil
    /// Remote → camera: whether the remote may add to its Photos.
    var remoteAccess: RemotePhotosAccess? = nil
    /// Remote → camera: the setup reminder was read.
    var dismissReminder: Bool? = nil
}

final class PhotoTransferService: ObservableObject {
    static let shared = PhotoTransferService()

    /// Both sides: the camera phone's setting and queue (the remote's copy comes from the camera).
    @Published private(set) var status = TransferStatus(settings: TransferSettings.load(), waiting: 0, waitingBytes: 0) {
        didSet { settingsLock.lock(); settingsCopy = status.settings; settingsLock.unlock() }
    }
    /// The settings as last known (camera phone: its own; remote: from the camera phone's status), readable from the
    /// link's queues, where received items are saved (session name and albums, 2026-12-17).
    private let settingsLock = NSLock()
    private var settingsCopy = TransferSettings.load()
    var currentSettings: TransferSettings { settingsLock.lock(); defer { settingsLock.unlock() }; return settingsCopy }

    private weak var link: RemoteLink?
    private var role: RemoteLink.Role?
    private var peerWatch: AnyCancellable?
    private let queue = TransferQueue.shared
    private var queueLoaded = false

    // Camera side (main thread).
    private var inFlight: String?
    /// When the item in flight started sending (main), for the timing line.
    private var sendStarted: Date?
    private var ackTimer: Timer?
    private var retryScheduled = false
    /// The connected remote's answer about Photos access (nil = not asked yet).
    private var remoteAccess: RemotePhotosAccess?
    /// Destinations already reminded about after a load since the app started (TransferReminderRule).
    private var remindedThisSession: Set<String> = []

    // Remote side: where arriving files are kept until saved, and items already saved (id → hashes).
    private let inbox: URL = {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("TransferInbox", isDirectory: true)
    }()
    private static let savedKey = "transferSavedItems"
    private let savedLock = NSLock()

    // MARK: Diagnostics (layout checks without a second device)

    /// -diagShowPhotoDestination YES: the "Save photos on" sheet opens at start.
    static var diagOpenSheet: Bool {
        CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagShowPhotoDestination")
    }

    /// -diagFakeTransfer reminder|waiting|problem|storage|prompt: sample status on this screen only.
    private func applyDiagnosticsSample() {
        guard CaptureDiagnostics.isEnabled, let kind = UserDefaults.standard.string(forKey: "diagFakeTransfer") else { return }
        var s = status
        s.settings.destination = .remote
        s.waiting = 3
        s.waitingBytes = 14_200_000
        s.sending = String(localized: "photo 1 of 3", comment: "Sending to the remote: item 1 of 3")
        switch kind {
        case "reminder": s.reminder = String(localized: "Photos are saved on: \(PhotoDestination.remote.shownName) – right for “\("Moon, 2x long name")”?")
        case "problem": s.problem = "Not saved on the remote: this device may not add to Photos"
        case "storage": s.storageWarning = String(localized: "Storage low (\(TransferStatus.shownSize(812_000_000)) free), \(3) waiting to send. Connect the remote, or choose Camera phone.")
        default: break
        }
        CaptureDiagnostics.mark("transfer: showing a diagnostics sample status (\(kind))")
        status = s
        // prompt: the explanation shown before the system's Photos question (layout check).
        if kind == "prompt" { showPhotosPrePrompt = true }
    }

    // MARK: Attach

    /// Called by RemoteLink.start(role:) (main thread).
    func attach(_ link: RemoteLink, role: RemoteLink.Role) {
        self.link = link
        self.role = role
        inFlight = nil
        ackTimer?.invalidate()
        remoteAccess = nil
        if role == .camera {
            if !queueLoaded {
                queueLoaded = true
                queue.onChange = { [weak self] in self?.refreshStatus() }
                DispatchQueue.global(qos: .utility).async { self.queue.load() }
            }
            status.settings = TransferSettings.load()
            CaptureDiagnostics.mark("transfer: camera phone, save photos on \(status.settings.summary)")
            storageTimer?.invalidate()
            storageTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                guard let self else { return }
                let before = self.status.storageWarning
                self.checkStorage()
                if self.status.storageWarning != before { self.sendStatus() }
            }
        }
        peerWatch = link.$connectedPeer
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] peer in self?.peerChanged(peer) }
        applyDiagnosticsSample()
        if role == .remote, activeWatch == nil {
            // Access changed in Settings while away: noticed when the app is back on screen.
            activeWatch = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                                                 object: nil, queue: .main) { [weak self] _ in
                guard let self, self.role == .remote, self.status.settings.destination != .cameraPhone else { return }
                self.checkPhotosAccess(reason: "app back on screen", mayOfferPrompt: false)
            }
        }
    }

    private func peerChanged(_ peer: String?) {
        // A new connection: the camera phone has forgotten the remote's Photos access, and the
        // pre-prompt may be offered again at this pairing.
        reportedAccess = nil
        prePromptDeclined = false
        pairedDestination = nil
        guard role == .camera else { return }
        if peer == nil {
            remoteAccess = nil
            refreshAccessNote()
            if let id = inFlight {
                CaptureDiagnostics.mark("transfer: link dropped while sending \(id.prefix(8)); kept, will send again")
                queue.record(failure: "Link dropped while sending; will send again", for: id)
                inFlight = nil
                ackTimer?.invalidate()
            }
        } else {
            resetRetry()
            sendStatus()
            pump()
        }
    }

    // MARK: Camera side

    /// Camera phone (main): the setting changed here or from the remote.
    func changeSettings(_ settings: TransferSettings, from: String) {
        if role == .remote {
            CaptureDiagnostics.mark("transfer: remote: save photos on chosen here: \(settings.summary)")
            link?.sendTransfer(TransferMessage(setSettings: settings))
            // A choice made on this device: the pre-prompt may be offered (then the system prompt).
            if settings.destination != .cameraPhone {
                prePromptDeclined = false
                checkPhotosAccess(reason: "Remote/Both chosen on this device", mayOfferPrompt: true)
            }
            return
        }
        guard settings != status.settings else { return }
        settings.save()
        CaptureDiagnostics.mark("transfer: save photos on changed from the \(from): \(status.settings.summary) → \(settings.summary)")
        status.settings = settings
        if settings.destination == .cameraPhone { status.problem = nil }
        refreshAccessNote()
        sendStatus()
        pump()
    }

    /// Any thread: a problem to show on both screens (also logged by the caller).
    func report(problem: String) {
        DispatchQueue.main.async {
            self.status.problem = problem
            self.sendStatus()
        }
    }

    /// Camera (main): after a framing or configuration is loaded, remind both screens where photos
    /// are saved (the setting is not part of configurations), only when it matters (TransferReminderRule).
    func remindAfterSetupLoaded(_ what: String) {
        guard role == .camera else { return }
        let destination = status.settings.destination
        let decision = TransferReminderRule.decide(remoteConnected: link?.connectedPeer != nil, destination: destination.rawValue,
                                                   defaultDestination: TransferSettings().destination.rawValue,
                                                   shownThisSession: remindedThisSession)
        guard decision.shows else {
            CaptureDiagnostics.mark("transfer: reminder not shown after loading \(DiagnosticsText.userText(what)): \(decision.reason)")
            return
        }
        remindedThisSession.insert(destination.rawValue)
        // Short enough for 2 lines beside its Change and OK buttons on a 320 pt phone (PhotoTransferTest); a long
        // name is cut in the middle on screen.
        // In the camera phone's language (sent to the remote as text); the log line below is English.
        let text = String(localized: "Photos are saved on: \(status.settings.destination.shownName) – right for “\(what)”?",
                          comment: "Reminder after loading a framing or configuration; the second argument is its name")
        // The name is typed text: marked, so the log keeps only its number (2026-12-17: it was written as typed).
        CaptureDiagnostics.mark("transfer: reminder shown after loading \(DiagnosticsText.userText(what)) (\(decision.reason)): \(status.settings.summary)")
        status.reminder = text
        sendStatus()
    }

    /// Either side (main): the reminder was read; the camera phone clears it on both screens.
    func dismissReminder() {
        if role == .remote {
            status.reminder = nil
            link?.sendTransfer(TransferMessage(dismissReminder: true))
            return
        }
        guard status.reminder != nil else { return }
        status.reminder = nil
        sendStatus()
    }

    private func refreshStatus() {
        guard role == .camera else { return }
        let pending = queue.pending
        status.waiting = pending.count
        status.waitingBytes = pending.reduce(0) { $0 + $1.totalSize }
        if pending.isEmpty { status.sending = nil }
        refreshAccessNote()
        checkStorage()
        sendStatus()
        pump()
    }

    /// Margin kept free beyond the waiting items, so photos can still be taken and saved.
    private static let storageMargin: Int64 = 1_000_000_000

    /// Camera (main): warn before storage runs out, while items wait (operator: "a warning should
    /// come before it fills"). Checked when the queue changes and every minute.
    private func checkStorage() {
        guard role == .camera else { return }
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = values?.volumeAvailableCapacityForImportantUsage else { return }
        let warning: String?
        if status.waiting > 0, free < status.waitingBytes + Self.storageMargin {
            warning = String(localized: "Storage low (\(TransferStatus.shownSize(free)) free), \(status.waiting) waiting to send. Connect the remote, or choose Camera phone.")
        } else {
            warning = nil
        }
        if warning != status.storageWarning {
            CaptureDiagnostics.mark("transfer: storage \(warning == nil ? "warning cleared" : "WARNING"): \(TransferQueue.megabytes(free)) free, \(status.waiting) waiting (\(TransferQueue.megabytes(status.waitingBytes)))")
            status.storageWarning = warning
        }
    }

    private var storageTimer: Timer?

    private func sendStatus() {
        guard role == .camera else { return }
        link?.sendTransfer(TransferMessage(status: status))
    }

    /// Camera (main): send the oldest waiting item if connected and idle.
    private func pump() {
        guard role == .camera, inFlight == nil, let link, link.connectedPeer != nil,
              remoteAccess == .allowed, Date() >= retryNotBefore, let item = queue.pending.first else { return }
        inFlight = item.id
        let pending = queue.pending
        // In the camera phone's language (sent to the remote as text).
        status.sending = item.kind == .video ? String(localized: "video 1 of \(pending.count)", comment: "Sending to the remote: item 1 of N")
            : String(localized: "photo 1 of \(pending.count)", comment: "Sending to the remote: item 1 of N")
        sendStatus()
        CaptureDiagnostics.mark(String(format: "transfer: sending %@, attempt %d, %.0f s after it was taken; link %@",
                                       item.label, item.sendAttempts + 1, Date().timeIntervalSince(item.created),
                                       LinkNetwork.shared.summary))
        let started = Date()
        sendStarted = started
        TransferSelfCheck.shared.sending(id: item.id, label: item.label, attempt: item.sendAttempts + 1)
        sendFiles(item, index: 0, link: link, started: started)
    }

    private func sendFiles(_ item: TransferItem, index: Int, link: RemoteLink, started: Date) {
        guard inFlight == item.id else { return }
        guard index < item.files.count else {
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            CaptureDiagnostics.mark("transfer: sent \(item.label) in \(ms) ms (\(String(format: "%.1f", Double(item.totalSize) / 1_000_000 / max(Double(ms) / 1000, 0.001))) MB/s); waiting for the remote's check")
            // Saving to Photos on the remote can take a while for a video.
            let wait = 30 + Double(item.totalSize) / 1_000_000
            ackTimer?.invalidate()
            ackTimer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
                guard let self, self.inFlight == item.id else { return }
                CaptureDiagnostics.mark("transfer: no answer from the remote for \(item.label) after \(Int(wait)) s; will send again")
                self.queue.record(failure: "The remote did not confirm; sending again", for: item.id)
                self.inFlight = nil
                self.retryLater()
            }
            return
        }
        let file = item.files[index]
        let name = ["xfer", item.id, item.kind.rawValue, file.role, String(index), String(item.files.count),
                    (file.name as NSString).pathExtension].joined(separator: "|")
        let fileStarted = Date()
        link.sendFile(at: queue.fileURL(item, file), name: name) { [weak self] error in
            DispatchQueue.main.async {
                guard let self, self.inFlight == item.id else { return }
                let seconds = Date().timeIntervalSince(fileStarted)
                if let error {
                    CaptureDiagnostics.mark(String(format: "transfer: sending %@ of %@ FAILED after %.2f s (attempt %d): %@; kept, will send again",
                                                   file.role, item.label, seconds, item.sendAttempts + 1, error.localizedDescription))
                    self.queue.record(failure: "Sending failed: \(error.localizedDescription)", for: item.id)
                    self.inFlight = nil
                    self.retryLater()
                } else {
                    CaptureDiagnostics.mark(String(format: "transfer: file %@ of %@ %d/%d: %@ in %.2f s (%.1f MB/s), attempt %d",
                                                   file.role, item.kind.rawValue + " " + item.id.prefix(8), index + 1, item.files.count,
                                                   TransferQueue.megabytes(file.size), seconds,
                                                   Double(file.size) / 1_000_000 / max(seconds, 0.001), item.sendAttempts + 1))
                    self.sendFiles(item, index: index + 1, link: link, started: started)
                }
            }
        }
    }

    /// Camera (main): no send before this. Every failure waits before the next try: 5 s, then
    /// doubling to at most 60 s. Without it, recording a failure (which refreshes the status and
    /// pumps) resent at once: 514 sends in 3 minutes on the device, 2026-12-11 17:50.
    private var retryNotBefore = Date.distantPast
    private var consecutiveFailures = 0

    private func retryLater() {
        consecutiveFailures += 1
        let delay = min(5 * pow(2, Double(consecutiveFailures - 1)), 60)
        retryNotBefore = Date().addingTimeInterval(delay)
        CaptureDiagnostics.mark("transfer: next try in \(Int(delay)) s (failure \(consecutiveFailures) in a row)")
        guard !retryScheduled else { return }
        retryScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            self.retryScheduled = false
            self.pump()
        }
    }

    /// Camera (main): a success or a new connection sends again without waiting.
    private func resetRetry() {
        consecutiveFailures = 0
        retryNotBefore = .distantPast
    }

    private func handleAck(_ ack: TransferAck) {
        ackTimer?.invalidate()
        let item = queue.pending.first { $0.id == ack.id }
        let result = queue.confirm(id: ack.id, remoteHashes: ack.hashes, saved: ack.saved, error: ack.error)
        if let item, inFlight == ack.id, let sent = sendStarted {
            // One line per item with every timing, for the transfer-time table.
            CaptureDiagnostics.mark(String(format: "transfer: timing %@: %@, send start to answer %.2f s, taken to answer %.0f s, attempt %d",
                                           item.label, "\(result)", Date().timeIntervalSince(sent),
                                           Date().timeIntervalSince(item.created), item.sendAttempts + 1))
        }
        if inFlight == ack.id { inFlight = nil }
        switch result {
        case .done:
            status.problem = nil
            resetRetry()
            pump()
        case .unknownItem:
            pump()
        case .hashMismatch:
            status.problem = "A photo arrived damaged on the remote; sending it again"
            retryLater()
        case .notSaved(let reason):
            status.problem = "Not saved on the remote: \(reason)"
            retryLater()
        }
        sendStatus()
    }

    /// Camera (main): the remote's Photos access. Nothing is sent until it is allowed; meanwhile the
    /// photos wait here and both screens show a compact warning (never a modal). The setting is
    /// kept, so a grant later (pre-prompt, or Settings on the remote) sends the queue at once.
    private func handleRemoteAccess(_ access: RemotePhotosAccess) {
        guard access != remoteAccess else { return }
        remoteAccess = access
        CaptureDiagnostics.mark("transfer: remote's Photos access: \(access.rawValue); \(status.waiting) waiting")
        refreshAccessNote()
        if access == .allowed {
            resetRetry()
            pump()
        }
        sendStatus()
    }

    /// Camera (main): the warning shown while the remote may not (yet) add photos.
    private func refreshAccessNote() {
        guard role == .camera else { return }
        let old = status.accessNote
        // On screen in the camera phone's language (sent to the remote as text); logged in English.
        let note: LocalizedStringResource?
        if status.settings.destination == .cameraPhone || remoteAccess == .allowed || remoteAccess == nil {
            note = nil
        } else {
            let n = status.waiting
            switch (n > 0, remoteAccess == .refused) {
            case (true, true): note = "\(n) waiting to send – Photos access is off for justScope on the remote (open Settings there)"
            case (true, false): note = "\(n) waiting to send – allow justScope to add photos on the remote"
            case (false, true): note = "Photos will wait here – Photos access is off for justScope on the remote (open Settings there)"
            case (false, false): note = "Photos will wait here – allow justScope to add photos on the remote"
            }
        }
        status.accessNote = note?.shown
        if status.accessNote != old { CaptureDiagnostics.mark("transfer: access warning \(note?.english ?? "cleared")") }
    }

    // MARK: Both sides: messages

    /// Main thread: a transfer message from the other phone.
    func received(_ message: TransferMessage) {
        if let status = message.status, role == .remote {
            if self.status != status {
                if self.status.settings != status.settings || self.status.waiting != status.waiting || self.status.problem != status.problem {
                    CaptureDiagnostics.mark("transfer: remote: camera phone says \(status.settings.summary); \(status.waiting) waiting\(status.problem.map { ", problem: \($0)" } ?? "")")
                }
                self.status = status
            }
            // Remote/Both (chosen here or on the camera phone): this device must be allowed to add
            // to Photos. The pre-prompt may be offered only at pairing (first status on this
            // connection) or when the choice has just been made; never because a photo arrived.
            if status.settings.destination != .cameraPhone {
                let justChosen = pairedDestination == .cameraPhone
                let pairing = pairedDestination == nil
                checkPhotosAccess(reason: pairing ? "pairing, photos are saved here" : justChosen ? "Remote/Both just chosen" : "status",
                                  mayOfferPrompt: pairing || justChosen)
            }
            pairedDestination = status.settings.destination
        }
        if let settings = message.setSettings, role == .camera { changeSettings(settings, from: "remote") }
        if let ack = message.ack, role == .camera { handleAck(ack) }
        if let access = message.remoteAccess, role == .camera { handleRemoteAccess(access) }
        if message.dismissReminder == true, role == .camera { dismissReminder() }
    }

    /// Remote (main): access already reported on this connection. Reported only when it changes:
    /// answering every status with it made the phones message each other in a loop (found in
    /// review before any device run, 2026-12-11).
    private var reportedAccess: RemotePhotosAccess?
    /// Remote (main): the destination seen in the last status on this connection (nil = pairing).
    private var pairedDestination: PhotoDestination?
    /// Remote (main): "Not now" was chosen on this connection; offered again only by a choice.
    private var prePromptDeclined = false
    private var askingPhotosAccess = false

    /// Remote: the explanation shown before the system's Photos prompt (Continue / Not now).
    @Published var showPhotosPrePrompt = false
    /// Remote: this device's add-only Photos access, for its own warning line.
    @Published private(set) var localAccess = PHPhotoLibrary.authorizationStatus(for: .addOnly)
    var isRemote: Bool { role == .remote }

    private func reportAccess(_ access: RemotePhotosAccess) {
        guard access != reportedAccess else { return }
        reportedAccess = access
        CaptureDiagnostics.mark("transfer: remote: Photos access \(access.rawValue), told the camera phone")
        link?.sendTransfer(TransferMessage(remoteAccess: access))
    }

    /// Remote (main): "Continue" on the pre-prompt: only now the system prompt is shown.
    func continueFromPrePrompt() {
        showPhotosPrePrompt = false
        guard !askingPhotosAccess, PHPhotoLibrary.authorizationStatus(for: .addOnly) == .notDetermined else {
            checkPhotosAccess(reason: "pre-prompt continued", mayOfferPrompt: false)
            return
        }
        askingPhotosAccess = true
        TransferSelfCheck.shared.userContinued()
        CaptureDiagnostics.mark("transfer: remote: pre-prompt Continue; showing the system Photos prompt")
        Self.requestPhotosAccess { _ in
            self.askingPhotosAccess = false
            self.checkPhotosAccess(reason: "system prompt answered", mayOfferPrompt: false)
        }
    }

    /// Remote (main): "Not now" on the pre-prompt: photos keep waiting on the camera phone.
    func notNowFromPrePrompt() {
        showPhotosPrePrompt = false
        prePromptDeclined = true
        CaptureDiagnostics.mark("transfer: remote: pre-prompt Not now; photos wait on the camera phone")
    }

    /// Remote (main): the warning line's "Allow…" button (a user action).
    func offerPrePrompt() {
        prePromptDeclined = false
        checkPhotosAccess(reason: "Allow tapped in the warning", mayOfferPrompt: true)
    }

    /// Remote (main): the warning line's "Open Settings" button (after a refusal).
    func openSettings() {
        CaptureDiagnostics.mark("transfer: remote: Open Settings tapped (Photos access \(Self.name(localAccess)))\(DeviceKind.isMac ? ": System Settings > Privacy & Security > Photos" : "")")
        // On a Mac the place is System Settings > Privacy & Security > Photos (the app has no settings page there).
        let target = DeviceKind.isMac ? "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos" : UIApplication.openSettingsURLString
        guard let url = URL(string: target) else { return }
        UIApplication.shared.open(url) { opened in
            if !opened { CaptureDiagnostics.mark("transfer: remote: could not open \(target)", level: .error) }
        }
    }

    /// What the strip below the photo shows about transfers: one short line (it must fit one line on a 320 pt phone),
    /// the most important first; nil when there is nothing to say. Tapping it opens "Save photos on", whose "Now"
    /// section has the full text. Final Build 5 device run 2026-12-15: the banner in the column above the photo
    /// moved and resized the photo whenever it appeared (release rule: nothing the user did not open moves it).
    var stripLine: (text: LocalizedStringResource, level: StripLevel)? {
        // Each at most ~150 pt at the strip's smallest size (8.4 pt), measured 2026-12-15; the count and details are
        // in the sheet's "Now" section.
        let s = status
        if role == .remote, s.settings.destination != .cameraPhone, localAccess != .authorized, localAccess != .limited {
            let device = DeviceKind.shortName
            return localAccess == .notDetermined ? ("Allow Photos on this \(device)", .warning) : ("Photos off on this \(device)", .warning)
        }
        if s.storageWarning != nil { return ("Storage low for waiting photos", .warning) }
        if s.accessNote != nil {
            return remoteAccess == .refused ? ("Photos off on the remote", .warning) : ("Allow Photos on the remote", .warning)
        }
        // The just-taken check's warning (ReviewRouting.swift, JustTaken) is not a transfer failure: its own short text.
        if let problem = s.problem { return (JustTaken.stripText(problem, shownOnRemote: role == .remote) ?? "Not saved on the remote", .problem) }
        if s.waiting > 0 {
            let size = TransferStatus.shownSize(s.waitingBytes)
            return (s.sending != nil ? "\(s.waiting) to send (\(size)) · sending" : "\(s.waiting) to send (\(size))", .info)
        }
        return nil
    }

    enum StripLevel { case info, warning, problem }

    /// Remote: the warning for this device, while photos are sent here but it may not add them.
    var localAccessNote: (shownText: LocalizedStringResource, allowButton: Bool)? {
        guard role == .remote, status.settings.destination != .cameraPhone,
              localAccess != .authorized, localAccess != .limited else { return nil }
        let device = DeviceKind.shortName
        let n = status.waiting
        switch (n > 0, localAccess == .notDetermined) {
        case (true, true): return ("\(n) waiting on the camera phone – allow justScope to add photos on this \(device)", true)
        case (false, true): return ("Photos will wait on the camera phone – allow justScope to add photos on this \(device)", true)
        case (true, false): return ("\(n) waiting on the camera phone – Photos access is off for justScope on this \(device)", false)
        case (false, false): return ("Photos will wait on the camera phone – Photos access is off for justScope on this \(device)", false)
        }
    }

    private static func requestPhotosAccess(_ done: @escaping (Bool) -> Void) {
        TransferSelfCheck.shared.photosPromptRequested()
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { auth in
            CaptureDiagnostics.mark("transfer: Photos add-only request answered: \(name(auth))")
            DispatchQueue.main.async { done(auth == .authorized || auth == .limited) }
        }
    }

    static func name(_ auth: PHAuthorizationStatus) -> String {
        switch auth {
        case .notDetermined: return "not asked yet"
        case .restricted: return "restricted (device policy)"
        case .denied: return "refused"
        case .authorized: return "allowed"
        case .limited: return "limited (allowed)"
        @unknown default: return "unknown \(auth.rawValue)"
        }
    }

    /// Remote (main): checks add-only Photos access, logs it, tells the camera phone, and saves
    /// held items on a grant. It never shows the system prompt itself: at most it offers the
    /// pre-prompt, and only when `mayOfferPrompt` (a user choice or pairing). Operator,
    /// 2026-12-11: "it is unlikely that someone is just sitting there ready to pounce with an allow";
    /// the 17:50 device run recorded a refusal within a second of the prompt while photos arrived.
    private func checkPhotosAccess(reason: String, mayOfferPrompt: Bool) {
        guard role == .remote else { return }
        let auth = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if auth != lastLoggedAuth {
            CaptureDiagnostics.mark("transfer: remote: Photos add-only access is \(Self.name(auth)) (\(reason))")
            lastLoggedAuth = auth
        }
        if localAccess != auth { localAccess = auth }
        switch auth {
        case .notDetermined:
            reportAccess(.notAsked)
            if mayOfferPrompt, !prePromptDeclined, !showPhotosPrePrompt, !askingPhotosAccess {
                CaptureDiagnostics.mark("transfer: remote: pre-prompt shown (\(reason))")
                showPhotosPrePrompt = true
            }
        case .authorized, .limited:
            reportAccess(.allowed)
            saveHeldItems()
        default:
            reportAccess(.refused)
        }
    }

    private var lastLoggedAuth: PHAuthorizationStatus?
    private var activeWatch: NSObjectProtocol?

    /// Remote: items complete but waiting for Photos access (id → kind), guarded by heldLock.
    private var held: [String: TransferKind] = [:]
    private let heldLock = NSLock()

    private func saveHeldItems() {
        heldLock.lock()
        let items = held
        held.removeAll()
        heldLock.unlock()
        guard !items.isEmpty else { return }
        CaptureDiagnostics.mark("transfer: remote: Photos access allowed; saving \(items.count) held item(s) now")
        DispatchQueue.global(qos: .userInitiated).async {
            for (id, kind) in items {
                let dir = self.inbox.appendingPathComponent(id, isDirectory: true)
                let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { !$0.hasSuffix(".sha256") }
                guard !files.isEmpty else { continue }
                self.saveReceived(id: id, kind: kind, dir: dir, files: files)
            }
        }
    }

    // MARK: Remote side: files

    /// Session queue, inside the delegate call (the temporary file is removed when it returns):
    /// hashes the file and moves it into the inbox; saves and confirms once the item is complete.
    /// Session queue: when each file started arriving (by resource name), for its receive time.
    private let receiveLock = NSLock()
    private var receiveStarted: [String: Date] = [:]

    func fileStarting(name: String) {
        receiveLock.lock(); receiveStarted[name] = Date(); receiveLock.unlock()
        // "xfer|<id>|…": the item counts as arriving in review until it is saved (JustTakenCheck.swift).
        let parts = name.split(separator: "|", omittingEmptySubsequences: false)
        if parts.count == 7, parts[0] == "xfer", parts[2] == TransferKind.photo.rawValue { JustTakenCheck.noteArriving(String(parts[1])) }
    }

    private func receiveSeconds(name: String) -> Double? {
        receiveLock.lock(); defer { receiveLock.unlock() }
        return receiveStarted.removeValue(forKey: name).map { Date().timeIntervalSince($0) }
    }

    func fileReceived(name: String, at url: URL?, error: Error?) {
        let took = receiveSeconds(name: name)
        let parts = name.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 7, parts[0] == "xfer", let count = Int(parts[5]) else {
            CaptureDiagnostics.mark("transfer: remote: unexpected file \(name) ignored")
            return
        }
        let id = parts[1], kind = TransferKind(rawValue: parts[2]) ?? .photo, role = parts[3], ext = parts[6]
        if let error {
            JustTakenCheck.noteDone(id, saved: false)
            CaptureDiagnostics.mark("transfer: remote: receiving \(role) of \(id.prefix(8)) FAILED after \(took.map { String(format: "%.2f s", $0) } ?? "unknown time"): \(error.localizedDescription)")
            return
        }
        guard let url else { return }
        let fm = FileManager.default
        let dir = inbox.appendingPathComponent(id, isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent("\(role).\(ext)")
            try? fm.removeItem(at: dest)
            try fm.moveItem(at: url, to: dest)
            let hash = try TransferHash.sha256(fileAt: dest)
            try Data(hash.utf8).write(to: dir.appendingPathComponent("\(role).sha256"))
            let size = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value ?? 0
            let timing = took.map { String(format: " in %.2f s (%.1f MB/s)", $0, Double(size) / 1_000_000 / max($0, 0.001)) } ?? ""
            CaptureDiagnostics.mark("transfer: remote: received \(role) of \(kind.rawValue) \(id.prefix(8)), \(TransferQueue.megabytes(size))\(timing), sha256 \(hash.prefix(12)); link \(LinkNetwork.shared.summary)")
        } catch {
            CaptureDiagnostics.mark("transfer: remote: could not keep \(role) of \(id.prefix(8)): \(error.localizedDescription)")
            return
        }
        let files = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { !$0.hasSuffix(".sha256") }
        guard files.count >= count else { return }
        saveReceived(id: id, kind: kind, dir: dir, files: files)
    }

    private func saveReceived(id: String, kind: TransferKind, dir: URL, files: [String]) {
        let fm = FileManager.default
        var hashes: [String: String] = [:]
        var urls: [String: URL] = [:]
        for file in files {
            let role = (file as NSString).deletingPathExtension
            urls[role] = dir.appendingPathComponent(file)
            hashes[role] = (try? String(contentsOf: dir.appendingPathComponent("\(role).sha256"), encoding: .utf8)) ?? ""
        }
        // Sent again after the first confirmation was lost: confirm, don't save a second copy.
        if savedItems()[id] == hashes {
            CaptureDiagnostics.mark("transfer: remote: \(kind.rawValue) \(id.prefix(8)) was already saved; confirming again, no second copy")
            JustTakenCheck.noteDone(id, saved: true)
            try? fm.removeItem(at: dir)
            sendAck(TransferAck(id: id, hashes: hashes, saved: true, error: nil))
            return
        }
        let auth = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if auth == .notDetermined {
            // Not asked yet (the camera phone should not have sent it): hold it, save once allowed.
            // Never asked from here: an arriving photo must not trigger the prompt (operator).
            heldLock.lock(); held[id] = kind; heldLock.unlock()
            CaptureDiagnostics.mark("transfer: remote: \(kind.rawValue) \(id.prefix(8)) held: Photos access \(Self.name(auth)); waiting for the user")
            DispatchQueue.main.async { self.checkPhotosAccess(reason: "an item arrived", mayOfferPrompt: false) }
            return
        }
        guard auth == .authorized || auth == .limited else {
            CaptureDiagnostics.mark("transfer: remote: cannot save \(id.prefix(8)): Photos access \(Self.name(auth)); kept on the camera phone")
            JustTakenCheck.noteDone(id, saved: false)
            try? fm.removeItem(at: dir)
            sendAck(TransferAck(id: id, hashes: hashes, saved: false,
                                error: DeviceKind.isMac ? "Photos access is off on this Mac (System Settings > Privacy & Security > Photos)"
                                    : "Photos access is off on this device (Settings > justScope > Photos)"))
            DispatchQueue.main.async { self.checkPhotosAccess(reason: "an item arrived", mayOfferPrompt: false) }
            return
        }
        // The Photos item's location, set explicitly from the file's own GPS as the camera phone's save does
        // (FileLocation.swift; build 5). This runs on a dispatch queue (the link's or a global one), so the
        // video's metadata may be awaited here, briefly.
        let location: CLLocation?
        let source: String
        switch kind {
        case .video:
            source = "QuickTime location"
            location = urls["video"].flatMap { FileLocation.fromVideoWaiting($0) }
        case .photo:
            source = "EXIF GPS"
            location = (urls["photo"] ?? urls["raw"]).flatMap { FileLocation.fromPhoto($0) }
        }
        CaptureDiagnostics.mark("transfer: remote: \(kind.rawValue) \(id.prefix(8)) Photos location: \(FileLocation.logText(location, from: source))")
        let saveStarted = Date()
        // For "a photo just taken must already be there": the new item's identifier and the photo's own capture time.
        let newIDs = JustTakenCheck.IDBox()
        let shutterSource = kind == .photo ? (urls["photo"] ?? urls["raw"]).flatMap { try? Data(contentsOf: $0) } : nil
        // The camera phone's name for it (2026-12-17), read from the photo's own record; videos and photos without a
        // record are named here. Session and albums as the camera phone holds them (sent in its status).
        let settings = currentSettings
        let named = (urls["photo"]).flatMap { try? Data(contentsOf: $0) }.flatMap { SetupRecord.readFields(from: $0).fields["photoName"] }
        let name = named ?? PhotoNaming.next(mode: kind == .video ? "Video" : nil, settings: settings)
        CaptureDiagnostics.mark("transfer: remote: \(kind.rawValue) \(id.prefix(8)) named \(named != nil ? "as on the camera phone" : "here")")
        PHPhotoLibrary.shared().performChanges({
            let request = PHAssetCreationRequest.forAsset()
            newIDs.add(request.placeholderForCreatedAsset?.localIdentifier)
            func options(_ ext: String) -> PHAssetResourceCreationOptions {
                let o = PHAssetResourceCreationOptions()
                o.shouldMoveFile = true
                o.originalFilename = name + "." + ext
                return o
            }
            switch kind {
            case .video:
                if let video = urls["video"] {
                    request.addResource(with: .video, fileURL: video, options: options(video.pathExtension.isEmpty ? "mov" : video.pathExtension))
                }
            case .photo:
                if let photo = urls["photo"] {
                    request.addResource(with: .photo, fileURL: photo, options: options(photo.pathExtension.isEmpty ? "heic" : photo.pathExtension))
                    if let raw = urls["raw"] { request.addResource(with: .alternatePhoto, fileURL: raw, options: options("dng")) }
                } else if let raw = urls["raw"] {
                    request.addResource(with: .photo, fileURL: raw, options: options("dng"))
                }
            }
            if let location { request.location = location }
        }) { ok, error in
            try? fm.removeItem(at: dir)
            if ok { self.remember(id: id, hashes: hashes) }
            JustTakenCheck.noteDone(id, saved: ok)
            if ok, kind == .photo { JustTakenCheck.saved(ids: newIDs.values, photo: shutterSource, device: .remote, capture: nil) }
            CaptureDiagnostics.mark("transfer: remote: \(kind.rawValue) \(id.prefix(8)) \(ok ? "saved in Photos" : "NOT saved: \(error?.localizedDescription ?? "unknown")") (\(String(format: "%.2f", Date().timeIntervalSince(saveStarted))) s in Photos)")
            self.sendAck(TransferAck(id: id, hashes: hashes, saved: ok, error: ok ? nil : error?.localizedDescription))
            if ok {
                let ids = newIDs.values
                Task { await PhotoAlbums.file(ids, name: name, settings: settings) }
            }
        }
    }

    private func sendAck(_ ack: TransferAck) {
        DispatchQueue.main.async { self.link?.sendTransfer(TransferMessage(ack: ack)) }
    }

    // Items saved here: read from UserDefaults once (outside the lock), changed in memory under savedLock, written back
    // after the lock is released on a serial queue that always writes the newest list. savedLock is never held across
    // a UserDefaults call: a write posts a notification SwiftUI answers by waiting for the main thread, the build 12
    // photo-save freeze pattern (PhotoNameCounter.swift, 2027-01-01).
    private var savedCache: (items: [String: [String: String]], order: [String])?
    private let savedWriteQueue = DispatchQueue(label: "DigiScope.transferSavedItems", qos: .utility)

    private func loadSavedItems() {
        guard savedLock.withLock({ savedCache == nil }) else { return }
        let items = (UserDefaults.standard.dictionary(forKey: Self.savedKey) as? [String: [String: String]]) ?? [:]
        let order = UserDefaults.standard.stringArray(forKey: Self.savedKey + "Order") ?? []
        savedLock.withLock { if savedCache == nil { savedCache = (items, order) } }
    }

    private func savedItems() -> [String: [String: String]] {
        loadSavedItems()
        return savedLock.withLock { savedCache?.items ?? [:] }
    }

    /// Remembers the last 300 items saved here, so a resend is not saved twice.
    private func remember(id: String, hashes: [String: String]) {
        loadSavedItems()
        savedLock.withLock {
            var saved = savedCache ?? ([:], [])
            saved.items[id] = hashes
            saved.order.append(id)
            while saved.order.count > 300 { saved.items[saved.order.removeFirst()] = nil }
            savedCache = saved
        }
        savedWriteQueue.async { [self] in
            guard let newest = savedLock.withLock({ savedCache }) else { return }
            UserDefaults.standard.set(newest.items, forKey: Self.savedKey)
            UserDefaults.standard.set(newest.order, forKey: Self.savedKey + "Order")
        }
    }
}
