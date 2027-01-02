//
// File: DigiScope/HoldMenuButton.swift
// Description: A button with a system menu and a press-and-hold (Design/Press-And-Hold.md), backed by UIKit so the two
//              never fire together. Two kinds:
//                ⋯ (menuOnTap): a tap opens the menu, a 0.5 s hold does the hold's action only. SwiftUI's Menu opens
//                  on touch-down (UIKit: "showsMenuAsPrimaryAction ... invoked on touch-down"), so a hold on it always
//                  opened the menu as well (build 9 device run, HoldsThemesUserTests). Here the button has no menu
//                  as its primary action: the tap (touch-up) presents it with performPrimaryAction (iOS 17.4).
//                last photo (menuOnHold): a tap does the tap's action (open Review), a hold shows the menu as a
//                  system long-press menu anchored on the thumbnail. Replaces a confirmationDialog attached to the
//                  whole screen, which iOS 26 showed as a popover with no usable anchor: "menu shown" was logged and
//                  nothing appeared (build 9 device run, screenshot: a small empty glass shape at the top left).
//              The menu's rows are built when it opens (UIDeferredMenuElement, uncached; may load asynchronously),
//              so a redrawing screen never rebuilds an open menu (StableMenu.swift's reason). Logged always: the
//              menu shown (once UIKit really displays it), closed, and a menu that was asked for but never came.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build9-fixes)
// Created: 2026-12-26
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): About and diagnostics also holds Send feedback (translator comment)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): MenuGroups.pictureAids (inside Screen and power)
// Last Updated: 2027-01-02 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a0add3608fcd21a60): ⋯'s hold goes through HoldCenter.recognized (LateHoldRule): a tap the
//               busy main thread delivered late opens the menu instead of turning Night on
//

import SwiftUI
import UIKit

/// The ⋯ menu's two submenus (camera phone and remote). Thirteen rows ran past the bottom of a 320 x 693 pt phone in
/// Czech (build 9 device run, "40 %" half hidden; LayoutMatrixUITests "fits"): the power and screen rows and the
/// about/diagnostics rows each sit behind one row, so the top level is seven rows.
enum MenuGroups {
    static var screenAndPower: String { String(localized: "Screen and power", comment: "⋯ menu: submenu with screen off, field power saver, bright view") }
    /// Inside Screen and power (build 13 regression fix, 2026-12-31): the drift arrow, zebra level, level line and tilt,
    /// Flip picture and Tips ran past the bottom of a 320 x 693 pt phone (eleven rows; Czech two rows below the fold).
    static var pictureAids: String { String(localized: "Picture aids", comment: "⋯ menu, inside Screen and power: submenu with the drift arrow, zebra level, level line, front/back tilt, flip picture and tips (Czech: Pomůcky v obraze)") }
    static var aboutAndDiagnostics: String { String(localized: "About and diagnostics", comment: "⋯ menu: submenu with About, Send diagnostics, Send feedback, View the log, switch role") }
}

/// One row of a HoldMenuButton's menu. Titles are already in the phone's language (String(localized:)).
enum HoldMenuItem {
    case action(String, image: String? = nil, id: String? = nil, destructive: Bool = false, disabled: Bool = false,
                perform: () -> Void)
    /// A switch: a row with a check mark when on (as SwiftUI's Toggle in a Menu).
    case toggle(String, image: String? = nil, isOn: Binding<Bool>, disabled: Bool = false)
    /// A choice of values, as a submenu showing the chosen value (one row instead of one per value).
    case choice(String, image: String? = nil, options: [(title: String, value: Int)], selected: Binding<Int>)
    /// Rows under a heading, shown in place (not a submenu).
    case section(String, [HoldMenuItem])
    /// Rows behind one row that opens them (keeps the menu short enough for a 320 x 693 pt phone in Czech).
    case submenu(String, image: String? = nil, [HoldMenuItem])

    @MainActor
    static func element(_ item: HoldMenuItem) -> UIMenuElement {
        switch item {
        case let .action(title, image, id, destructive, disabled, perform):
            let a = UIAction(title: title, image: image.flatMap { UIImage(systemName: $0) }) { _ in perform() }
            var attributes: UIMenuElement.Attributes = []
            if destructive { attributes.insert(.destructive) }
            if disabled { attributes.insert(.disabled) }
            a.attributes = attributes
            if let id { a.accessibilityIdentifier = id }
            return a
        case let .toggle(title, image, isOn, disabled):
            let a = UIAction(title: title, image: image.flatMap { UIImage(systemName: $0) },
                             state: isOn.wrappedValue ? .on : .off) { _ in isOn.wrappedValue.toggle() }
            if disabled { a.attributes = .disabled }
            return a
        case let .choice(title, image, options, selected):
            let children = options.map { option in
                UIAction(title: option.title, state: option.value == selected.wrappedValue ? .on : .off) { _ in
                    selected.wrappedValue = option.value
                }
            }
            let m = UIMenu(title: title, image: image.flatMap { UIImage(systemName: $0) }, options: .singleSelection,
                           children: children)
            m.subtitle = options.first { $0.value == selected.wrappedValue }?.title
            return m
        case let .section(title, rows):
            return UIMenu(title: title, options: .displayInline, children: rows.map(element))
        case let .submenu(title, image, rows):
            return UIMenu(title: title, image: image.flatMap { UIImage(systemName: $0) }, children: rows.map(element))
        }
    }
}

struct HoldMenuButton: UIViewRepresentable {
    enum Look: Equatable {
        case symbol(String)
        /// The last-photo thumbnail: the picture filled into 44 x 44 pt, rounded, with a thin frame.
        case thumbnail(UIImage)
        /// The Review symbol on a light rounded square (no thumbnail yet).
        case tile(String)
    }

    let look: Look
    let identifier: String?
    let label: String
    /// The hold this button has (logged as hold.<name>, its tap gate, its one-time hint).
    let hold: HoldAction
    /// The hold's VoiceOver action name.
    let holdName: String
    /// True: tap = menu, hold = `onHold`. False: tap = `onTap`, hold = menu.
    let menuOnTap: Bool
    var onTap: (() -> Void)? = nil
    var onHold: (() -> Void)? = nil
    /// The menu's rows, asked for each time it opens; may answer later (a spinner row shows until then).
    let rows: (@escaping ([HoldMenuItem]) -> Void) -> Void
    /// Where the always-on lines go ("⋯ menu shown (camera phone)").
    let log: (String) -> Void

    @Environment(\.justScopeTheme) private var theme
    @Environment(\.nightModeOn) private var night

    func makeUIView(context: Context) -> HoldMenuUIButton { HoldMenuUIButton(menuOnTap: menuOnTap) }

    func updateUIView(_ b: HoldMenuUIButton, context: Context) {
        b.hold = hold
        b.onTap = onTap
        b.onHold = onHold
        b.rows = rows
        b.log = log
        b.holdName = holdName
        b.accessibilityIdentifier = identifier
        b.accessibilityLabel = label
        // Night: white under the red filter (Overlays.swift NightModeFilter); otherwise the theme's Action colour.
        b.tintColor = night ? .white : UIColor(theme.color(.action))
        b.setLook(look, text: UIColor(theme.color(.text)))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: HoldMenuUIButton, context: Context) -> CGSize? {
        switch look {
        case .symbol: return uiView.intrinsicContentSize
        case .thumbnail, .tile: return CGSize(width: 44, height: 44)
        }
    }
}

final class HoldMenuUIButton: UIButton, UIGestureRecognizerDelegate {
    let menuOnTap: Bool
    var hold: HoldAction = .more
    var holdName = ""
    var onTap: (() -> Void)?
    var onHold: (() -> Void)?
    var rows: (@escaping ([HoldMenuItem]) -> Void) -> Void = { $0([]) }
    var log: (String) -> Void = { _ in }
    /// A presentation asked for by a tap (or VoiceOver) that UIKit has not displayed yet.
    private var opening = false
    private var openToken = 0
    private var shownLook: Look?
    private let picture = UIImageView()
    typealias Look = HoldMenuButton.Look

    init(menuOnTap: Bool) {
        self.menuOnTap = menuOnTap
        super.init(frame: .zero)
        menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in
            guard let self else { return done([]) }
            self.rows { items in done(items.map(HoldMenuItem.element)) }
        }])
        showsMenuAsPrimaryAction = false
        // ⋯: no long-press menu at all (the hold is Night); it is switched on only while a tap opens the menu.
        if menuOnTap { isContextMenuInteractionEnabled = false }
        addAction(UIAction { [weak self] _ in self?.tapped() }, for: .primaryActionTriggered)
        if menuOnTap {
            let press = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
            press.minimumPressDuration = HoldTiming.minimumDuration
            press.delegate = self
            addGestureRecognizer(press)
        }
        picture.isUserInteractionEnabled = false
        picture.clipsToBounds = true
        addSubview(picture)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        picture.frame = bounds
    }

    func setLook(_ look: Look, text: UIColor) {
        guard look != shownLook else { return }
        shownLook = look
        layer.cornerRadius = 0
        layer.borderWidth = 0
        backgroundColor = nil
        picture.image = nil
        picture.isHidden = true
        switch look {
        case .symbol(let name):
            setImage(UIImage(systemName: name), for: .normal)
            setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(textStyle: .body, scale: .large), forImageIn: .normal)
        case .thumbnail(let image):
            setImage(nil, for: .normal)
            picture.isHidden = false
            picture.image = image
            picture.contentMode = .scaleAspectFill
            picture.layer.cornerRadius = 8
            picture.layer.borderWidth = 1
            picture.layer.borderColor = text.withAlphaComponent(0.6).cgColor
        case .tile(let name):
            setImage(UIImage(systemName: name), for: .normal)
            setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(textStyle: .title2), forImageIn: .normal)
            backgroundColor = text.withAlphaComponent(0.12)
            layer.cornerRadius = 8
        }
        accessibilityCustomActions = [UIAccessibilityCustomAction(name: holdName) { [weak self] _ in
            self?.holdByVoiceOver()
            return true
        }]
    }

    // MARK: Tap and hold

    private func tapped() {
        guard !opening, HoldCenter.shared.tapAllowed(hold) else { return }
        if menuOnTap {
            // On the next turn of the run loop: presenting inside the touch-up that sent this action is not reliable.
            DispatchQueue.main.async { [weak self] in self?.presentMenu(why: "tap") }
        } else {
            onTap?()
        }
    }

    @objc private func held(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        // The recogniser cancels the button's touch, so the release after a hold is no tap. Judged by the touch's own
        // times when the busy main thread delivered it late (LateHoldRule), and then acted on as the tap it was: iPhone 12
        // LoupeHit run 2027-01-02 10:23:37, thermal critical, main queue delay 1101 ms: "hold.more: triggered by hold"
        // before "touch trace: tap 291,61 on HoldMenuUIButton … 58 ms", Night turned on and the ⋯ menu never opened.
        HoldCenter.shared.recognized(hold, lateTap: { [weak self] in self?.tapped() }) { [weak self] in self?.onHold?() }
    }

    private func holdByVoiceOver() {
        HoldCenter.shared.fired(hold, voiceOver: true)
        if menuOnTap { onHold?() } else { presentMenu(why: "VoiceOver") }
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    /// Shows the menu now (a tap on ⋯, or VoiceOver's hold action on the last photo).
    private func presentMenu(why: String) {
        opening = true
        openToken += 1
        let token = openToken
        isContextMenuInteractionEnabled = true
        showsMenuAsPrimaryAction = true
        performPrimaryAction()
        // Asked for and never displayed: say so loudly and put the button back as it was.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.opening, token == self.openToken else { return }
            self.log("menu FAILED to appear 2 s after the \(why) (performPrimaryAction showed nothing)")
            CaptureDiagnostics.mark("\(self.hold.logName): menu FAILED to appear after the \(why)", level: .error)
            self.reset()
        }
    }

    private func reset() {
        opening = false
        showsMenuAsPrimaryAction = false
        if menuOnTap { isContextMenuInteractionEnabled = false }
    }

    // MARK: The menu's life (UIControl's context-menu delegate)

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                         configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        // ⋯: only a tap's presentation; a long press on it is Night, never the menu.
        if menuOnTap && !opening { return nil }
        return super.contextMenuInteraction(interaction, configurationForMenuAtLocation: location)
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                         willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                         animator: (any UIContextMenuInteractionAnimating)?) {
        super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
        let how = opening ? "tap" : "hold"
        opening = false
        // The last photo's long press is the system's own: it is the hold.
        if !menuOnTap && how == "hold" { HoldCenter.shared.fired(hold) }
        log("menu shown (after a \(how))")
    }

    override func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                         willEndFor configuration: UIContextMenuConfiguration,
                                         animator: (any UIContextMenuInteractionAnimating)?) {
        super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
        log("menu closed")
        if let animator {
            animator.addCompletion { [weak self] in self?.reset() }
        } else {
            DispatchQueue.main.async { [weak self] in self?.reset() }
        }
    }
}
