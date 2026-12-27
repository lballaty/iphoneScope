//
// File: DigiScope/Review/ReviewCommands.swift
// Description: The Mac's "Photo" menu for review (Mac Catalyst only): Previous, Next, Flag, Reject, Compare with
//              Next, Edit, Revert to Original, each with its keyboard shortcut. The photo on screen publishes what
//              it can do (`reviewMenuActions`); a menu item is disabled when the photo can't do it. On iPhone and
//              iPad nothing here applies: the menu is not installed and the photo view keeps its own keys.
//              Every menu choice is logged ("review: menu …").
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): "Assistants…"
//               opens the assistants (connector) screen
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote):
//               the Photo menu only in Review (the Mac remote has its Remote menu)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               assistants-off-by-default): "Assistants… (Off)" while off
//

import SwiftUI

/// What the photo on screen can do, for the Mac menu. Nil closures disable their menu items.
struct ReviewMenuActions {
    var previous: (() -> Void)?
    var next: (() -> Void)?
    var flag: (() -> Void)?
    var flagged = false
    var reject: (() -> Void)?
    var rejected = false
    var compare: (() -> Void)?
    var edit: (() -> Void)?
    var revert: (() -> Void)?
}

extension FocusedValues {
    @Entry var reviewMenuActions: ReviewMenuActions?
}

/// One shortcut, used by the menu on a Mac and by the photo view's own buttons elsewhere.
struct ReviewShortcut {
    let key: KeyEquivalent
    let modifiers: EventModifiers
    /// The Mac menu carries this key (so the view must not register it there too).
    var inMenu = true

    static let previous = ReviewShortcut(key: .leftArrow, modifiers: [])
    static let next = ReviewShortcut(key: .rightArrow, modifiers: [])
    static let flag = ReviewShortcut(key: "f", modifiers: [])
    static let reject = ReviewShortcut(key: "x", modifiers: [])
    static let compare = ReviewShortcut(key: "c", modifiers: [.command, .shift])
    static let edit = ReviewShortcut(key: "e", modifiers: [.command])
    static let revert = ReviewShortcut(key: "r", modifiers: [.command, .shift])
    static let info = ReviewShortcut(key: "i", modifiers: [], inMenu: false)
    static let delete = ReviewShortcut(key: .delete, modifiers: .command, inMenu: false)
}

extension View {
    /// The view's own key for this action, except on a Mac when the menu carries it (no double registration).
    @ViewBuilder func reviewKey(_ shortcut: ReviewShortcut) -> some View {
        if DeviceKind.isMac && shortcut.inMenu && MacMode.shared.mode == .review { self } else { keyboardShortcut(shortcut.key, modifiers: shortcut.modifiers) }
    }

    /// Publishes the photo's menu actions; only on a Mac (iPhone and iPad have no menu bar).
    @ViewBuilder func reviewMenuActions(_ actions: ReviewMenuActions) -> some View {
        if DeviceKind.isMac { focusedSceneValue(\.reviewMenuActions, actions) } else { self }
    }
}

#if targetEnvironment(macCatalyst)
struct ReviewCommands: Commands {
    @FocusedValue(\.reviewMenuActions) private var actions

    /// The Photo menu shows while the Mac is in Review; as the remote, the Remote menu has the keys (MacRemote.swift)
    /// and a review opened from the remote's photo icon uses its own keys (reviewKey).
    @ObservedObject private var macMode = MacMode.shared

    var body: some Commands {
        if macMode.mode == .review {
            photoMenu
        }
    }

    @CommandsBuilder private var photoMenu: some Commands {
        CommandMenu("Photo") {
            item("Previous", .previous, actions?.previous)
            item("Next", .next, actions?.next)
            Divider()
            item(actions?.flagged == true ? "Unflag" : "Flag", .flag, actions?.flag)
            item(actions?.rejected == true ? "Keep" : "Reject", .reject, actions?.reject)
            Divider()
            item("Compare with Next", .compare, actions?.compare)
            item("Edit…", .edit, actions?.edit)
            item("Revert to Original…", .revert, actions?.revert)
            Divider()
            // The assistants screen (DigiScope/Connector/ConnectorScreen.swift): on/off, Stop, setup, last requests.
            Button {
                ReviewLog.mark("menu Assistants…")
                ConnectorCenter.shared.openScreen(from: "the Photo menu")
            } label: {
                AssistantsMenuTitle()
            }
            .keyboardShortcut("a", modifiers: [.command, .option])
        }
    }

    private func item(_ title: LocalizedStringResource, _ shortcut: ReviewShortcut, _ action: (() -> Void)?) -> some View {
        Button {
            ReviewLog.mark("menu \(title.english)")
            action?()
        } label: {
            Text(title)
        }
        .keyboardShortcut(shortcut.key, modifiers: shortcut.modifiers)
        .disabled(action == nil)
    }
}

/// The Photo menu's Assistants item: "Assistants… (Off)" while off (off by default, ConnectorSwitch), so the menu
/// itself says it is there to be turned on.
struct AssistantsMenuTitle: View {
    @ObservedObject private var connector = ConnectorCenter.shared

    var body: some View {
        connector.enabled ? Text("Assistants…")
                          : Text("Assistants… (Off)", comment: "Mac menu item (Review's ⋯ menu and the Photo menu) while Assistants is off.")
    }
}
#endif
