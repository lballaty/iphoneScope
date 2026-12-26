//
// File: DigiScope/FeedbackSend.swift
// Description: "Send feedback" (build 10; ⋯ menu → About and diagnostics on the camera phone and the remote, iPhone and
//              iPad; Help menu on the Mac). One screen asks what it is (Idea, Problem or Praise, one choice) and offers
//              an optional note; Send then opens a Mail message to the support address with the subject and body from
//              FeedbackMail.swift, or, when Mail is not set up, the share sheet with the same text (the screen shows
//              the address and Copy address first, as Send diagnostics does). Nothing is attached: no log, no file, no
//              photo. The app has no internet code; nothing leaves the device unless the person sends it.
//              Logged always, with a code per event: FEEDBACK_SHOWN, FEEDBACK_KIND, FEEDBACK_SEND, FEEDBACK_CANCELLED,
//              FEEDBACK_MAIL_<result>, FEEDBACK_SHARE_CLOSED / FEEDBACK_SHARE_FAILED, FEEDBACK_NO_SCREEN. The note's
//              words are never logged, only its length (FeedbackMail.logText).
//              Test mode (-diagCapture YES -diagSendFeedback YES [-diagFeedbackKind idea|problem|praise]
//              [-diagFeedbackNote "…"]): the screen opens 4 s after launch, picks the kind, types the note and sends.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, send-feedback)
// Created: 2026-12-26
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): a tall form sheet on the iPad (620 x 900 pt): the default one sat small in the lower middle
//               of an upright iPad; as a page sheet, its Cancel sat in the top-left corner where taps were lost
//

import MessageUI
import SwiftUI
import UIKit

/// The feedback screen: the kind (required), the optional note, Cancel and Send.
struct FeedbackSheet: View {
    /// Mail is set up, so Send opens a ready message; otherwise the share sheet follows.
    var mailAvailable: Bool
    /// Test mode (-diagSendFeedback): the kind and note to fill in and send by itself, unattended.
    var testFill: (kind: FeedbackKind, note: String)?
    var kindChosen: (FeedbackKind) -> Void
    var send: (FeedbackKind, String) -> Void
    var cancel: () -> Void

    @State private var kind: FeedbackKind?
    @State private var note = ""
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    ForEach(FeedbackKind.allCases) { k in
                        Button {
                            kind = k
                            kindChosen(k)
                        } label: {
                            HStack {
                                Label { Text(Self.shownTitle(k)) } icon: { Image(systemName: Self.icon(k)) }
                                    .foregroundStyle(.themeText)
                                Spacer(minLength: 8)
                                if kind == k {
                                    Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("feedback.kind.\(k.rawValue)")
                        .accessibilityAddTraits(kind == k ? .isSelected : [])
                    }
                } header: {
                    // The title sits here, not in the bar: between Cancel and Send it was cut to "Odeslat z…" /
                    // "Send feedb…" at 320 pt (layout matrix device run 2026-12-26), even with two lines allowed.
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Send feedback")
                            .font(.title2.bold())
                            .foregroundStyle(.themeText)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("feedback.title")
                        Text("What is it about?")
                    }
                    .textCase(nil)
                }
                Section {
                    TextEditor(text: $note)
                        .frame(minHeight: 100)
                        .accessibilityIdentifier("feedback.note")
                        .accessibilityLabel(Text("Your note"))
                } header: {
                    Text("Your note (optional)")
                } footer: {
                    Text("Your note, the app version and the device model go to justScope support. No log, photos or files are included.")
                }
                if !mailAvailable {
                    Section {
                        Text("Mail is not set up on this device. Next, choose how to send your message, and send it to:")
                        Text(verbatim: DiagnosticsSupport.supportAddress)
                            .font(.body.monospaced())
                            .textSelection(.enabled)
                        Button(copied ? "Address copied" : "Copy address", systemImage: copied ? "checkmark" : "doc.on.doc") {
                            UIPasteboard.general.string = DiagnosticsSupport.supportAddress
                            copied = true
                            CaptureDiagnostics.mark("feedback: support address copied (FEEDBACK_ADDRESS_COPIED)", level: .info)
                        }
                        .accessibilityIdentifier("feedback.copyAddress")
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: cancel).accessibilityIdentifier("feedback.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") { if let kind { send(kind, note) } }
                        .disabled(kind == nil)
                        .accessibilityIdentifier("feedback.send")
                }
            }
        }
        .onAppear {
            guard let testFill else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                kind = testFill.kind
                kindChosen(testFill.kind)
                note = testFill.note
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                CaptureDiagnostics.mark("feedback: screen sent by -diagSendFeedback (test)", level: .info)
                send(testFill.kind, testFill.note)
            }
        }
    }

    /// "shown" prefix: Tools/Localization/check-shown-text.py accepts it as translatable text (a LocalizedStringKey).
    static func shownTitle(_ kind: FeedbackKind) -> LocalizedStringKey {
        switch kind {
        case .idea: "Idea"
        case .problem: "Problem"
        case .praise: "Praise"
        }
    }

    static func icon(_ kind: FeedbackKind) -> String {
        switch kind {
        case .idea: "lightbulb"
        case .problem: "exclamationmark.bubble"
        case .praise: "hand.thumbsup"
        }
    }
}

@MainActor
final class FeedbackSender: NSObject {
    static let shared = FeedbackSender()

    /// The feedback screen is on screen; a second tap is ignored.
    private var showing = false

    /// "Send feedback" tapped. `from` names where (log): "camera phone", "remote", "Mac Help menu".
    func start(from: String) {
        guard !showing else {
            CaptureDiagnostics.mark("feedback: Send feedback tapped again while its screen is open; ignored", level: .info)
            return
        }
        guard let top = Self.topViewController() else {
            CaptureDiagnostics.mark("feedback: nothing on screen to present the feedback screen from (FEEDBACK_NO_SCREEN)", level: .error)
            return
        }
        let mail = MFMailComposeViewController.canSendMail()
        showing = true
        var host: UIViewController?
        let sheet = FeedbackSheet(mailAvailable: mail, testFill: Self.testFill(), kindChosen: { kind in
            CaptureDiagnostics.mark("feedback: kind chosen: \(kind.rawValue) (FEEDBACK_KIND)", level: .info)
        }, send: { kind, note in
            CaptureDiagnostics.mark("feedback: Send, \(FeedbackMail.logText(kind: kind, note: note)) (FEEDBACK_SEND)", level: .info)
            self.showing = false
            host?.dismiss(animated: true) { self.present(kind: kind, note: FeedbackMail.clean(note)) }
        }, cancel: {
            CaptureDiagnostics.mark("feedback: screen cancelled; nothing sent (FEEDBACK_CANCELLED)", level: .info)
            self.showing = false
            host?.dismiss(animated: true)
        })
        let controller = UIHostingController(rootView: sheet)
        // A form sheet everywhere; on the iPad a tall one. The default 580 x 660 pt form sheet sat in the lower middle of
        // an upright iPad with half the screen empty (layout matrix scrollbox FAIL, run D 2026-12-26). As a page sheet its
        // Cancel sat in the screen's top-left corner, where both of the test's taps were taken by the system (the iPad
        // Air's floating AssistiveTouch button is there) and the screen stayed open (run C). The system fits the size to
        // the screen (sideways it is less tall).
        controller.modalPresentationStyle = .formSheet
        if DeviceKind.isPad { controller.preferredContentSize = CGSize(width: 620, height: 900) }
        controller.isModalInPresentation = true
        host = controller
        CaptureDiagnostics.mark("feedback: screen shown from \(from) (\(DiagnosticsLog.shared.role)), Mail \(mail ? "set up" : "not set up") (FEEDBACK_SHOWN)",
                                level: .info)
        top.present(controller, animated: true)
    }

    /// Test mode only (-diagSendFeedback YES): runs `action` (the menu's Send feedback) 4 s after the screen appears.
    static func autoStartIfRequested(_ action: @escaping @MainActor () -> Void) {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagSendFeedback") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            CaptureDiagnostics.mark("feedback: Send feedback started by -diagSendFeedback (test)", level: .info)
            action()
        }
    }

    private static func testFill() -> (kind: FeedbackKind, note: String)? {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagSendFeedback") else { return nil }
        let kind = UserDefaults.standard.string(forKey: "diagFeedbackKind").flatMap(FeedbackKind.init(rawValue:)) ?? .idea
        return (kind, UserDefaults.standard.string(forKey: "diagFeedbackNote") ?? "Test note from -diagSendFeedback")
    }

    // MARK: - Presenting

    private func present(kind: FeedbackKind, note: String) {
        guard let top = Self.topViewController() else {
            CaptureDiagnostics.mark("feedback: nothing on screen to present the message from (FEEDBACK_NO_SCREEN)", level: .error)
            return
        }
        let log = DiagnosticsLog.shared
        let app = DiagnosticsSupport.appName
        let subject = FeedbackMail.subject(kind, appName: app)
        if MFMailComposeViewController.canSendMail() {
            let mail = MFMailComposeViewController()
            mail.mailComposeDelegate = self
            mail.setSubject(subject)
            if DiagnosticsSupport.addressIsPlaceholder {
                CaptureDiagnostics.mark("feedback: support address is a placeholder; Mail opened without a recipient", level: .warning)
            } else {
                mail.setToRecipients([DiagnosticsSupport.supportAddress])
            }
            mail.setMessageBody(FeedbackMail.body(kind: kind, note: note, appVersion: log.appVersion, deviceModel: log.deviceModel,
                                                  systemVersion: log.systemVersion, appName: app), isHTML: false)
            CaptureDiagnostics.mark("feedback: Mail opened, subject \"\(subject)\", no attachment (FEEDBACK_MAIL_OPENED)", level: .info)
            top.present(mail, animated: true)
        } else {
            let text = FeedbackMail.shareText(kind: kind, note: note, appVersion: log.appVersion, deviceModel: log.deviceModel,
                                              systemVersion: log.systemVersion, address: DiagnosticsSupport.supportAddress, appName: app)
            let share = UIActivityViewController(activityItems: [DiagnosticsShareMessage(subject: subject, body: text)],
                                                 applicationActivities: nil)
            share.completionWithItemsHandler = { activity, completed, _, error in
                if let error {
                    CaptureDiagnostics.mark("feedback: share sheet failed: \(error.localizedDescription) (FEEDBACK_SHARE_FAILED)", level: .error)
                } else {
                    CaptureDiagnostics.mark("feedback: share sheet closed: \(completed ? "sent via \(activity?.rawValue ?? "?")" : "not sent") (FEEDBACK_SHARE_CLOSED)",
                                            level: .info)
                }
            }
            if let popover = share.popoverPresentationController {
                // iPad and Mac: the sheet points at the top right, where the ⋯ menu is.
                popover.sourceView = top.view
                popover.sourceRect = CGRect(x: top.view.bounds.maxX - 40, y: top.view.safeAreaInsets.top + 20, width: 1, height: 1)
                popover.permittedArrowDirections = [.up]
            }
            CaptureDiagnostics.mark("feedback: Mail not set up; share sheet opened, subject \"\(subject)\" (FEEDBACK_SHARE_OPENED)", level: .info)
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

extension FeedbackSender: MFMailComposeViewControllerDelegate {
    nonisolated func mailComposeController(_ controller: MFMailComposeViewController,
                                           didFinishWith result: MFMailComposeResult, error: Error?) {
        let name: String
        switch result {
        case .sent: name = "sent (queued in Mail) (FEEDBACK_MAIL_SENT)"
        case .saved: name = "saved as a draft (FEEDBACK_MAIL_SAVED)"
        case .cancelled: name = "cancelled (FEEDBACK_MAIL_CANCELLED)"
        case .failed: name = "failed (FEEDBACK_MAIL_FAILED)"
        @unknown default: name = "unknown (FEEDBACK_MAIL_UNKNOWN)"
        }
        CaptureDiagnostics.mark("feedback: Mail \(name)\(error.map { ": \($0.localizedDescription)" } ?? "")",
                                level: result == .failed ? .error : .info)
        DispatchQueue.main.async { controller.dismiss(animated: true) }
    }
}
