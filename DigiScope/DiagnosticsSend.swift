//
// File: DigiScope/DiagnosticsSend.swift
// Description: "Send diagnostics" (⋯ menu on the camera phone and the remote, iPhone and iPad).
//              Packs this phone's always-on log (DiagnosticsLog.swift), its MetricKit reports and a
//              short summary (app version, device, iOS, role, current settings, setups names) into one
//              zip file. On the remote, one tap also asks the camera phone for its own package over
//              the existing local link (RemoteLink.requestCameraDiagnostics) and includes it.
//              The file goes out only by the user's own action: a Mail message to the support address
//              (when Mail is set up), otherwise the standard iOS share sheet (AirDrop, Files, ...).
//              The app has no internet code; nothing is uploaded by the app itself.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-11
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the progress capsule on the theme's chip (Design/Themes.md)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               Mac: battery from macOS in the summary
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): the package holds all three log parts and the kept problem logs (kept/); after Mail
//               reports Sent or the share sheet completes, "Delete the kept problem logs now?" (Delete / Keep); the
//               ⋯ menu's kept-logs choices (Send diagnostics / Delete / Keep). Nothing is deleted without Delete.
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               log archive): the package's archive/ folder (every pinned compressed part, then the newest within 15 MB)
//               and log-index.json; a sent package marks its pins sent
//

import MessageUI
import QuickLook
import SwiftUI
import UIKit

enum DiagnosticsSupport {
    /// Where "Send diagnostics" addresses its Mail message (operator's decision, 2026-12-11). Should it
    /// ever be set back to an "@example.invalid" placeholder, the message is left without a recipient
    /// (the user fills it in) and the log says so.
    static let supportAddress = "justscope@searchingfool.com"

    static var addressIsPlaceholder: Bool { supportAddress.hasSuffix("@example.invalid") }

    /// The app's name as shown on the home screen.
    static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "justScope"
    }
}

@MainActor
final class DiagnosticsSender: NSObject, ObservableObject {
    static let shared = DiagnosticsSender()

    /// What is being prepared, shown over the screen; nil when idle.
    @Published private(set) var progress: LocalizedStringResource?

    /// Packs and sends. `summary` describes this phone's settings; `cameraLog` (remote only) fetches
    /// the camera phone's package over the link.
    func send(summary: @escaping @MainActor () -> String,
              cameraLog: (@MainActor () async -> (url: URL?, note: String))? = nil) {
        guard progress == nil else {
            CaptureDiagnostics.mark("diagnostics: Send diagnostics tapped again while preparing; ignored")
            return
        }
        CaptureDiagnostics.mark("diagnostics: Send diagnostics tapped (\(DiagnosticsLog.shared.role))")
        askForNote { note in self.prepare(note: note, summary: summary, cameraLog: cameraLog) }
    }

    /// The note screen is on screen; a second tap is ignored.
    private var askingForNote = false

    // MARK: - Kept problem logs (KeptLogs.swift)

    /// Kept snapshots in the package being sent (0: none); after it is sent the user is asked whether to delete them.
    private var keptInPackage = 0

    /// After Mail reports Sent or the share sheet reports completed: "Delete the kept problem logs now?" (Delete / Keep).
    /// Nothing is deleted without the user's Delete.
    private func askToDeleteKeptAfterSending(via: String) {
        // The pinned log parts in the package are sent: they stop being protected from the archive cap (LogArchive).
        DiagnosticsLog.shared.markPinsSent()
        let count = keptInPackage
        keptInPackage = 0
        guard count > 0, let top = Self.topViewController() else { return }
        CaptureDiagnostics.mark("problem logs: asking whether to delete the \(count) kept, sent via \(via)")
        let alert = UIAlertController(title: String(localized: "Delete the kept problem logs now?"),
                                      message: String(localized: "They were in what you just sent. Keep them if you are not sure it arrived."),
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "Delete"), style: .destructive) { _ in
            DiagnosticsLog.shared.deleteKept(.userSaidDelete(), from: "after sending, via \(via)")
        })
        alert.addAction(UIAlertAction(title: String(localized: "Keep"), style: .cancel) { _ in
            CaptureDiagnostics.mark("problem logs: kept after sending (the user said Keep)")
        })
        top.present(alert, animated: true)
    }

    /// The ⋯ menu's "Problem logs kept (N) – send or delete": Send diagnostics, Delete (the user's yes) or Keep.
    func showKeptChoices(from: String, summary: @escaping @MainActor () -> String,
                         cameraLog: (@MainActor () async -> (url: URL?, note: String))? = nil) {
        let count = DiagnosticsLog.shared.keptCount
        guard count > 0, let top = Self.topViewController() else { return }
        CaptureDiagnostics.mark("problem logs: choices shown (\(count) kept, \(from))")
        let alert = UIAlertController(title: String(localized: "Problem logs kept (\(count))"),
                                      message: String(localized: "justScope kept the log around \(count) problems so it is not overwritten. Send it with Send diagnostics, or delete it."),
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "Send diagnostics"), style: .default) { _ in
            self.send(summary: summary, cameraLog: cameraLog)
        })
        alert.addAction(UIAlertAction(title: String(localized: "Delete"), style: .destructive) { _ in
            DiagnosticsLog.shared.deleteKept(.userSaidDelete(), from: "⋯ menu, \(from)")
        })
        alert.addAction(UIAlertAction(title: String(localized: "Keep"), style: .cancel) { _ in
            CaptureDiagnostics.mark("problem logs: kept (the user said Keep, \(from))")
        })
        top.present(alert, animated: true)
    }

    /// Step 1 (2026-12-17): the optional note, before anything is packed. The log keeps its length only.
    private func askForNote(then proceed: @escaping @MainActor (String) -> Void) {
        guard !askingForNote else {
            CaptureDiagnostics.mark("diagnostics: Send diagnostics tapped again while the note screen is open; ignored")
            return
        }
        guard let top = Self.topViewController() else {
            CaptureDiagnostics.mark("diagnostics: nothing on screen to present the note screen from", level: .error)
            return
        }
        let mail = MFMailComposeViewController.canSendMail()
        let test = CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagSendDiagnostics")
        let testNote = test ? (UserDefaults.standard.string(forKey: "diagSendNote") ?? "Test note from -diagSendDiagnostics") : nil
        askingForNote = true
        var host: UIViewController?
        let sheet = DiagnosticsNoteSheet(mailAvailable: mail, testNote: testNote, send: { note in
            let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
            CaptureDiagnostics.mark("diagnostics: note screen Send, note of \(text.count) characters")
            self.askingForNote = false
            host?.dismiss(animated: true) { proceed(text) }
        }, cancel: {
            CaptureDiagnostics.mark("diagnostics: note screen cancelled; nothing sent")
            self.askingForNote = false
            host?.dismiss(animated: true)
        })
        let controller = UIHostingController(rootView: sheet)
        controller.modalPresentationStyle = .formSheet
        controller.isModalInPresentation = true
        host = controller
        CaptureDiagnostics.mark("diagnostics: note screen shown (Mail \(mail ? "set up" : "not set up"))")
        top.present(controller, animated: true)
    }

    private func prepare(note: String, summary: @escaping @MainActor () -> String,
                         cameraLog: (@MainActor () async -> (url: URL?, note: String))?) {
        guard progress == nil else { return }
        progress = "Preparing diagnostics…"
        Task { @MainActor in
            var extra: [URL] = []
            var cameraNote: String?
            if let cameraLog {
                progress = "Getting the camera phone's log…"
                let result = await cameraLog()
                cameraNote = result.note
                if let url = result.url { extra.append(url) }
            }
            progress = "Preparing diagnostics…"
            var text = summary()
            if let cameraNote { text += "\nCamera phone's log: \(cameraNote)\n" }
            text += note.isEmpty ? "\nUser's note: none\n" : "\nUser's note: in note.txt (\(note.count) characters)\n"
            let name = Self.packageName()
            let (package, kept) = await Task.detached(priority: .userInitiated) {
                let kept = DiagnosticsLog.shared.keptSummary()
                return (Self.makePackage(name: name, summary: text, extra: extra, note: note), kept)
            }.value
            extra.forEach { try? FileManager.default.removeItem(at: $0) }
            progress = nil
            guard let package else {
                CaptureDiagnostics.mark("diagnostics: package could not be made", level: .error)
                return
            }
            keptInPackage = kept.count
            if kept.count > 0 {
                CaptureDiagnostics.mark(String(format: "problem logs in the package: %d kept (%.1f MB before zipping)", kept.count, Double(kept.bytes) / 1_000_000))
            }
            Self.keepTestCopy(package)
            present(package, note: note)
        }
    }

    // MARK: - View the log

    /// The text file shown by "View the log" (kept while the preview is open).
    private var viewedFile: URL?

    /// "View the log": exactly what Send diagnostics would send (the summary, then the log files as
    /// they are), as one plain-text file in the iOS preview, so the user can read it before sending.
    func view(summary: @escaping @MainActor () -> String) {
        guard progress == nil else { return }
        CaptureDiagnostics.mark("diagnostics: View the log tapped (\(DiagnosticsLog.shared.role))")
        progress = "Preparing the log…"
        let text = summary()
        Task { @MainActor in
            let file = await Task.detached(priority: .userInitiated) { () -> URL? in
                var out = text + "\n"
                for url in DiagnosticsLog.shared.filesForSending() where url.pathExtension == "jsonl" {
                    out += "\n===== \(url.lastPathComponent) =====\n"
                    out += (try? String(contentsOf: url, encoding: .utf8)) ?? "(could not be read)\n"
                }
                let folders = DiagnosticsLog.shared.filesForSending().filter { $0.pathExtension != "jsonl" }.map(\.lastPathComponent)
                if folders.contains(DiagnosticsLog.metricKitFolderName) { out += "\n===== MetricKit reports: sent as files in the MetricKit folder =====\n" }
                out += "\n===== Older log, compressed: sent as files in the archive folder (\(DiagnosticsLog.shared.archiveSummary())) =====\n"
                if folders.contains(KeptLogs.folderName) {
                    let kept = DiagnosticsLog.shared.keptSummary()
                    out += "\n===== Kept problem logs: \(kept.count), sent as files in the kept folder =====\n"
                }
                let target = FileManager.default.temporaryDirectory.appendingPathComponent("\(DiagnosticsSupport.appName) log.txt")
                do {
                    try out.write(to: target, atomically: true, encoding: .utf8)
                    return target
                } catch {
                    CaptureDiagnostics.mark("diagnostics: View the log could not write its file: \(error.localizedDescription)", level: .error)
                    return nil
                }
            }.value
            progress = nil
            guard let file, let top = Self.topViewController() else { return }
            viewedFile = file
            let preview = QLPreviewController()
            preview.dataSource = self
            preview.delegate = self
            top.present(preview, animated: true)
            CaptureDiagnostics.mark("diagnostics: log shown in the preview")
        }
    }

    /// Test mode only (-diagViewLog YES): runs `action` (the menu's View the log) 4 s after the screen
    /// appears; the shown file stays in tmp while the preview is open, for a device test to read.
    static func autoViewIfRequested(_ action: @escaping @MainActor () -> Void) {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagViewLog") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            CaptureDiagnostics.mark("diagnostics: View the log started by -diagViewLog (test)")
            action()
        }
    }

    /// Test mode only (-diagSendDiagnostics YES): runs `action` (the menu's Send diagnostics) 4 s
    /// after the screen appears, so the share sheet and the package can be checked unattended.
    static func autoSendIfRequested(_ action: @escaping @MainActor () -> Void) {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagSendDiagnostics") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            CaptureDiagnostics.mark("diagnostics: Send diagnostics started by -diagSendDiagnostics (test)")
            action()
        }
    }

    /// Test mode only (-diagSendDiagnostics YES): a copy of the package as
    /// Documents/Diagnostics/last-sent.zip, so a device test can check its contents (Mail deletes
    /// nothing, but the package itself is removed once attached or shared).
    private static func keepTestCopy(_ package: URL) {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagSendDiagnostics"),
              let dir = try? DiagnosticsLog.folder() else { return }
        let target = dir.appendingPathComponent("last-sent.zip")
        try? FileManager.default.removeItem(at: target)
        do {
            try FileManager.default.copyItem(at: package, to: target)
            CaptureDiagnostics.mark("diagnostics: test copy kept as Documents/Diagnostics/last-sent.zip")
        } catch {
            CaptureDiagnostics.mark("diagnostics: test copy not kept: \(error.localizedDescription)")
        }
    }

    /// Camera side, for the remote's request: this phone's package (main).
    func packageForLink(summary: String) async -> URL? {
        let name = Self.packageName()
        return await Task.detached(priority: .utility) {
            Self.makePackage(name: name, summary: summary, extra: [])
        }.value
    }

    // MARK: - Package

    private nonisolated static func packageName() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd-HHmmss"
        let role = DiagnosticsLog.shared.role.replacingOccurrences(of: " ", with: "-")
        let app = DiagnosticsSupport.appName.replacingOccurrences(of: " ", with: "")
        return "\(app)-diagnostics-\(role)-\(f.string(from: Date()))Z"
    }

    /// Background. A folder with the log files, MetricKit reports, summary.txt, the user's note.txt (when
    /// one was written) and `extra`, zipped.
    nonisolated static func makePackage(name: String, summary: String, extra: [URL], note: String = "") -> URL? {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("diagnostics-\(UUID().uuidString)", isDirectory: true)
        let folder = base.appendingPathComponent(name, isDirectory: true)
        defer { try? fm.removeItem(at: base) }
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            for file in DiagnosticsLog.shared.filesForSending() {
                // Archived (compressed) parts keep their folder, so the package reads like the phone's Diagnostics folder
                // (Tools/LogTests/join-app-logs.py joins them in order).
                var target = folder
                if file.deletingLastPathComponent().lastPathComponent == LogArchive.folderName {
                    target = folder.appendingPathComponent(LogArchive.folderName, isDirectory: true)
                    try fm.createDirectory(at: target, withIntermediateDirectories: true)
                }
                try fm.copyItem(at: file, to: target.appendingPathComponent(file.lastPathComponent))
            }
            for file in extra {
                try fm.copyItem(at: file, to: folder.appendingPathComponent(file.lastPathComponent))
            }
            try Data(summary.utf8).write(to: folder.appendingPathComponent("summary.txt"))
            if !note.isEmpty { try Data((note + "\n").utf8).write(to: folder.appendingPathComponent("note.txt")) }
        } catch {
            CaptureDiagnostics.mark("diagnostics: packing failed: \(error.localizedDescription)", level: .error)
            return nil
        }
        // iOS zips a folder when it is read "for uploading".
        var zipped: URL?
        var copyError: Error?
        var coordinatorError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: [.forUploading], error: &coordinatorError) { zipURL in
            let target = fm.temporaryDirectory.appendingPathComponent("\(name).zip")
            try? fm.removeItem(at: target)
            do {
                try fm.copyItem(at: zipURL, to: target)
                zipped = target
            } catch {
                copyError = error
            }
        }
        if let error = coordinatorError ?? copyError.map({ $0 as NSError }) {
            CaptureDiagnostics.mark("diagnostics: zipping failed: \(error.domain) \(error.code) \(error.localizedDescription)", level: .error)
            return nil
        }
        if let zipped {
            let size = (try? zipped.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            CaptureDiagnostics.mark("diagnostics: package \(zipped.lastPathComponent) made (\(size) bytes)")
        }
        return zipped
    }

    // MARK: - Summary

    /// Lines every summary starts with.
    static func baseSummary() -> String {
        let log = DiagnosticsLog.shared
        UIDevice.current.isBatteryMonitoringEnabled = true
        let battery = UIDevice.current.batteryLevel
        let f = ISO8601DateFormatter()
        var lines = [
            "\(DiagnosticsSupport.appName) diagnostics",
            "Made: \(f.string(from: Date()))",
            "App: \(log.appVersion)",
            "Device: \(log.deviceModel), iOS \(log.systemVersion)",
            "Role: \(log.role)",
            "Session: \(log.sessionID), started \(f.string(from: log.started))",
            "Permissions: \(log.permissionsText)",
            "Thermal: \(DiagnosticsLog.thermalName(ProcessInfo.processInfo.thermalState)), low power mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off")",
            DeviceKind.isMac ? "Battery: \(MacPowerRule.logText(MacPower.reading()))"
                : "Battery: \(battery < 0 ? "unknown" : "\(Int((battery * 100).rounded()))%")",
            "Free storage: \(DiagnosticsLog.freeStorageText())",
            "Log: \(log.writeFailures) write failures, \(log.droppedLines) lines dropped (rate limit) this session",
            "Test mode (-diagCapture): \(CaptureDiagnostics.isEnabled ? "on" : "off")",
            "",
            "Names, notes and labels you typed are not included: they appear as ‹text 1›, ‹text 2›, …,",
            "numbered in this launch, so a log line can be matched to a setup without its name.",
            "",
        ]
        if DiagnosticsSupport.addressIsPlaceholder { lines.append("Support address: not set in this build") }
        return lines.joined(separator: "\n") + "\n"
    }

    /// User text in the summary: its number only ("‹text 3›"), never the text.
    nonisolated static func tagged(_ text: String) -> String {
        DiagnosticsText.tag(text)
    }

    nonisolated static func setupsSummary(_ s: SetupsState?) -> String {
        guard let s else { return "Setups: none received\n" }
        var lines = ["Setups:"]
        lines.append("  Field labels: \(s.fieldLabels.map(tagged).joined(separator: ", "))")
        lines.append("  Selected framing: \(s.selectedFraming.map(tagged) ?? "none"), configuration: \(s.selectedConfiguration.map(tagged) ?? "none")\(s.configurationChanged ? " (changed since: \(s.changedItems.joined(separator: ", ")))" : "")")
        for c in s.configurations {
            lines.append("  Configuration \(tagged(c.name)): \(c.summary)")
        }
        for fr in s.framings {
            let fields = zip(s.fieldLabels, fr.fields).filter { !$0.1.isEmpty }.map { "\(tagged($0.0)) = \(tagged($0.1))" }
            lines.append("  Framing \(tagged(fr.name)) -> \(fr.configuration.map(tagged) ?? "no configuration")\(fields.isEmpty ? "" : "; " + fields.joined(separator: "; "))")
        }
        if let notice = s.notice { lines.append("  Notice shown: \(DiagnosticsText.redactUserText(notice))") }
        return lines.joined(separator: "\n") + "\n"
    }

    nonisolated static func warningsSummary(_ warnings: [DeviceWarning]) -> String {
        warnings.isEmpty ? "Warnings on screen: none\n"
            : "Warnings on screen:\n" + warnings.map { "  \($0.level.rawValue): \($0.text)" }.joined(separator: "\n") + "\n"
    }

    // MARK: - Presenting

    private func present(_ package: URL, note: String) {
        guard let top = Self.topViewController() else {
            CaptureDiagnostics.mark("diagnostics: nothing on screen to present from", level: .error)
            return
        }
        if MFMailComposeViewController.canSendMail(), let data = try? Data(contentsOf: package) {
            let mail = MFMailComposeViewController()
            mail.mailComposeDelegate = self
            let log = DiagnosticsLog.shared
            mail.setSubject("\(DiagnosticsSupport.appName) diagnostics – \(log.appVersion) – \(log.deviceModel)")
            if DiagnosticsSupport.addressIsPlaceholder {
                CaptureDiagnostics.mark("diagnostics: support address is a placeholder; Mail opened without a recipient", level: .warning)
            } else {
                mail.setToRecipients([DiagnosticsSupport.supportAddress])
            }
            mail.setMessageBody("""
                What happened, and roughly when:
                \(note.isEmpty ? "\n" : note)

                ---
                Diagnostics from \(DiagnosticsSupport.appName) \(log.appVersion) on \(log.deviceModel), iOS \(log.systemVersion) (\(log.role)).
                Free storage on this device: \(DiagnosticsLog.freeStorageText())
                The attached file holds the app's log and settings summary; no photos.
                """, isHTML: false)
            mail.addAttachmentData(data, mimeType: "application/zip", fileName: package.lastPathComponent)
            CaptureDiagnostics.mark("diagnostics: Mail opened with \(package.lastPathComponent) (\(data.count) bytes), to \(DiagnosticsSupport.addressIsPlaceholder ? "nobody (placeholder address)" : DiagnosticsSupport.supportAddress)")
            top.present(mail, animated: true)
            try? FileManager.default.removeItem(at: package)
        } else {
            CaptureDiagnostics.mark("diagnostics: Mail not set up; share sheet opened with \(package.lastPathComponent)")
            let log = DiagnosticsLog.shared
            let message = DiagnosticsShareMessage(
                subject: "\(DiagnosticsSupport.appName) diagnostics – \(log.appVersion) – \(log.deviceModel)",
                // Free storage shown in the message itself: the privacy manifest's reason 7D9E.1 (optional bug report)
                // requires the person to see it as part of the report (it is also in the attached summary).
                body: "To: \(DiagnosticsSupport.supportAddress)\n\nWhat happened, and roughly when:\n\(note.isEmpty ? "(no note)" : note)\n\nFree storage on this device: \(DiagnosticsLog.freeStorageText())\n")
            let share = UIActivityViewController(activityItems: [message, package], applicationActivities: nil)
            share.completionWithItemsHandler = { activity, completed, _, error in
                CaptureDiagnostics.mark("diagnostics: share sheet closed: \(completed ? "sent via \(activity?.rawValue ?? "?")" : "not sent")\(error.map { ", error \($0.localizedDescription)" } ?? "")",
                                        level: error == nil ? .info : .error)
                // Kept until the sheet closes: AirDrop and Files read the file after the tap.
                try? FileManager.default.removeItem(at: package)
                if completed {
                    let via = activity?.rawValue ?? "?"
                    DispatchQueue.main.async { self.askToDeleteKeptAfterSending(via: via) }
                }
            }
            if let popover = share.popoverPresentationController {
                // iPad: the sheet points at the top right, where the ⋯ menu is.
                popover.sourceView = top.view
                popover.sourceRect = CGRect(x: top.view.bounds.maxX - 40, y: top.view.safeAreaInsets.top + 20, width: 1, height: 1)
                popover.permittedArrowDirections = [.up]
            }
            top.present(share, animated: true)
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

extension DiagnosticsSender: QLPreviewControllerDataSource, QLPreviewControllerDelegate {
    nonisolated func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

    nonisolated func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        MainActor.assumeIsolated { (viewedFile ?? URL(fileURLWithPath: "/dev/null")) as NSURL }
    }

    nonisolated func previewControllerDidDismiss(_ controller: QLPreviewController) {
        MainActor.assumeIsolated {
            if let file = viewedFile { try? FileManager.default.removeItem(at: file) }
            viewedFile = nil
            CaptureDiagnostics.mark("diagnostics: log preview closed")
        }
    }
}

extension DiagnosticsSender: MFMailComposeViewControllerDelegate {
    nonisolated func mailComposeController(_ controller: MFMailComposeViewController,
                                           didFinishWith result: MFMailComposeResult, error: Error?) {
        let name: String
        switch result {
        case .sent: name = "sent (queued in Mail)"
        case .saved: name = "saved as a draft"
        case .cancelled: name = "cancelled"
        case .failed: name = "failed"
        @unknown default: name = "unknown"
        }
        CaptureDiagnostics.mark("diagnostics: Mail \(name)\(error.map { ": \($0.localizedDescription)" } ?? "")",
                                level: result == .failed ? .error : .info)
        let sent = result == .sent
        DispatchQueue.main.async {
            controller.dismiss(animated: true) {
                if sent { self.askToDeleteKeptAfterSending(via: "Mail") }
            }
        }
    }
}

/// "Preparing diagnostics…" over the screen while the package is made.
struct DiagnosticsProgressOverlay: ViewModifier {
    @ObservedObject private var sender = DiagnosticsSender.shared
    @Environment(\.justScopeTheme) private var theme

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let text = sender.progress {
                HStack(spacing: 8) {
                    ProgressView().tint(theme.color(.text))
                    Text(text).font(.callout).foregroundStyle(.themeText)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.themeChip, in: Capsule())
                .padding(.top, 60)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

extension View {
    func diagnosticsProgress() -> some View { modifier(DiagnosticsProgressOverlay()) }
}

// MARK: - Summaries per screen

extension CameraModel {
    /// Camera phone's settings for the diagnostics summary (main).
    @MainActor
    func diagnosticsSummary(connectedRemote: String?) -> String {
        var lines = [DiagnosticsSender.baseSummary()]
        lines.append("Camera status: \(status)")
        lines.append("Settings: \(currentConfiguration().summary)")
        lines.append("Picture: \(picture)")
        lines.append("Repeat: \(repeatSettings)")
        lines.append("Capture mode: \(captureMode.rawValue), RAW \(rawEnabled ? "on" : "off") (supported \(rawSupported)), stabilize video \(stabilizeVideo)")
        lines.append("Trigger: \(motionTrigger.rawValue), armed \(isArmed)")
        lines.append("Live view: \(viewEnhanced ? "Enhanced" : "Original")\(viewEnhancementPaused ? " (paused, hot)" : ""), night mode \(nightMode), screen off \(screenDark)")
        lines.append("Remote connected: \(connectedRemote ?? "none")")
        lines.append(DiagnosticsSender.warningsSummary(warnings))
        lines.append(DiagnosticsSender.setupsSummary(setupsState))
        return lines.joined(separator: "\n")
    }
}

extension RemoteLink {
    /// Remote's view of the camera phone for the diagnostics summary (main).
    @MainActor
    func diagnosticsSummary() -> String {
        var lines = [DiagnosticsSender.baseSummary()]
        lines.append("Camera phone connected: \(connectedPeer ?? "none")\(cameraBusyWith.map { " (camera busy with \($0))" } ?? "")\(unreadablePeer.map { " (unreadable messages from \($0))" } ?? "")")
        if let s = remoteState {
            lines.append("Camera phone reports: mode \(s.captureMode.rawValue), RAW \(s.rawEnabled), zoom \(String(format: "%.2f", s.zoom)), focus \(s.isFocusLocked ? "locked" : "auto"), exposure \(s.isManualExposure ? "manual" : s.isExposureLocked ? "locked" : "auto"), white balance \(s.whiteBalance.rawValue)")
            lines.append("Picture: \(s.picture)")
            lines.append("Repeat: \(s.repeatSettings), running \(s.isRepeating)")
            lines.append("Live view: \(s.viewEnhanced ? "Enhanced" : "Original"), night mode \(s.nightMode), camera screen off \(s.screenDark)")
            lines.append(DiagnosticsSender.warningsSummary(s.warnings))
            lines.append(DiagnosticsSender.setupsSummary(s.setups))
        }
        return lines.joined(separator: "\n")
    }
}

/// The text beside the package in the share sheet (Mail not set up): the support address, the user's note and a
/// subject, for mail and message apps. AirDrop, Files and copying get the package alone.
final class DiagnosticsShareMessage: NSObject, UIActivityItemSource {
    let subject: String
    let body: String
    init(subject: String, body: String) { self.subject = subject; self.body = body }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { body }

    func activityViewController(_ controller: UIActivityViewController,
                                itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        guard let type else { return body }
        return [.airDrop, .saveToCameraRoll, .copyToPasteboard, .print, .assignToContact].contains(type)
            || ["com.apple.CloudDocsUI.AddToiCloudDrive", "com.apple.DocumentManagerUICore.SaveToFiles"].contains(type.rawValue)
            ? nil : body
    }

    func activityViewController(_ controller: UIActivityViewController,
                                subjectForActivityType type: UIActivity.ActivityType?) -> String { subject }
}
