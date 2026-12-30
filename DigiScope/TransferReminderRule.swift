//
// File: DigiScope/TransferReminderRule.swift
// Description: When "Photos are saved on: … – right for “…”?" is shown after a framing or configuration is loaded
//              (PhotoTransferService.remindAfterSetupLoaded). Operator 2026-12-30 (iPhone 13, build 12): "when I change
//              the settings from like landscape and birds and so on there is a notification that weirdly overlaps the
//              configuration and is semi transparent, asking if the photos should be saved to camera phone ... why does
//              that happen?" It came after every load, even with no remote, where there is only one place to save.
//              Now it is shown only when the answer matters, once per session for each destination:
//                - a remote is connected (photos could go to either device), or
//                - no remote, but the destination is not the default Camera phone (photos wait on this phone until a
//                  remote connects, which is worth knowing);
//              and not again this session for the same destination (a change of destination asks again). Every
//              decision has a reason for the log. Foundation only: Tools/PhotoTransfer/TransferReminderRuleCheck.
//              Android has no Save photos on setting (photos stay on the phone), so it has no reminder (android/PARITY.md).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopeui)
// Created: 2026-12-30
//

import Foundation

enum TransferReminderRule {
    enum Decision: Equatable {
        case show(reason: String)
        case suppress(reason: String)

        var shows: Bool { if case .show = self { return true } else { return false } }
        var reason: String {
            switch self {
            case .show(let r), .suppress(let r): return r
            }
        }
    }

    /// `destination`: the setting's raw value (PhotoDestination.rawValue); `defaultDestination`: Camera phone's;
    /// `shownThisSession`: the destinations already reminded about since the app started.
    static func decide(remoteConnected: Bool, destination: String, defaultDestination: String,
                       shownThisSession: Set<String>) -> Decision {
        if !remoteConnected && destination == defaultDestination {
            return .suppress(reason: "no remote connected and photos stay on this phone (\(destination))")
        }
        if shownThisSession.contains(destination) {
            return .suppress(reason: "already asked this session for \(destination)")
        }
        return .show(reason: remoteConnected ? "remote connected, first time this session for \(destination)"
                                             : "no remote connected but photos are set to go to \(destination)")
    }
}
