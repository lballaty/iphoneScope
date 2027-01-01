//
// File: DigiScope/FitSegments.swift
// Description: The app's segmented control (Build 7 step 3), replacing SwiftUI's segmented Picker wherever a row of
//              choices must fit a 320 pt phone in every language. UISegmentedControl cuts long labels ("Jed… Skl…" in
//              the Czech run, 2026-12-15) and gives every segment the same width. Here:
//              - segment widths follow their labels (the space is shared out in proportion to each label's width);
//              - a label that does not fit is drawn smaller, down to 75 % (1, 0.875, 0.75), then wraps to 2 lines at
//                75 % inside the same row height;
//              - a label that still does not fit is logged: "layout self-check FAILED: segment label …", with the
//                label, the width and the language, so a translation that does not fit fails the language runs;
//              - each segment is a button with the selected trait and "N of M" for VoiceOver; the row carries the
//                accessibility identifier its Picker had (UI tests find it by identifier, segments by label).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-10)
// Created: 2026-12-15
// Last Updated: 2026-12-16 by Claude Opus 5.5 (iphonescope worker-3e75cc, 2026-12-16-worker-3e75cc-02): every segment
//               first gets the width its longest word needs at 75 % (the long test language's mode row broke words
//               mid-word: "Šîñglé·" / "ŵ" in 28 pt); the row's ideal width is that least width, so a parent can choose
//               a more compact neighbour; UI-test launches read "<identifier>.fit" for labels that do not fit.
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               iphone-review-hold): optional press-and-hold per segment (onHold / canHold; the panel tabs' reset)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): the theme's roles: chosen segment in On with black or white on it, others in Text,
//               the track a faint Text colour
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate2 cpu): floor widths measured once per label and text size (LabelWidthCache, PanelSizing.swift)
//
import SwiftUI
import UIKit

/// One choice of a FitSegments row.
struct FitSegment<Value: Hashable>: Identifiable {
    let value: Value
    let label: LocalizedStringResource
    /// A symbol instead of a text (the timer's "Steady" hand); `label` is then read by VoiceOver.
    var systemImage: String? = nil
    var id: Value { value }
}

struct FitSegments<Value: Hashable>: View {
    /// The row's name for VoiceOver ("Mode", "Panel").
    let title: LocalizedStringResource
    @Binding var selection: Value
    let segments: [FitSegment<Value>]
    /// The identifier the row's Picker had ("tapActionPicker"); also "segments.<id>" for generic test lookups.
    var identifier: String? = nil
    /// When set, each segment registers for HitCheck as "<English label> <suffix>" ("Expo tab"), so the always-on
    /// hit check confirms that the segment itself takes its taps (the loupe once covered the panel tabs, 2026-12-15).
    var hitCheckSuffix: String? = nil
    /// A 0.5 s hold on a segment (the panel tabs: back to automatic, Design/Press-And-Hold.md); nil: no hold.
    var onHold: ((Value) -> Void)? = nil
    /// Which segments take the hold (Zoom and Shoot tabs do not).
    var canHold: (Value) -> Bool = { _ in true }

    @Environment(\.isEnabled) private var isEnabled
    /// Labels that do not fit at the floor (FitSegmentCheck), for the UI-test readback.
    @State private var misfits: Set<String> = []

    static var height: CGFloat { 32 }
    /// The smallest a label is drawn before it wraps.
    static var floor: CGFloat { 0.75 }

    var body: some View {
        ProportionalRow {
            ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                segmentButton(segment, index: index)
            }
        }
        .padding(2)
        .frame(height: Self.height)
        .background(Capsule().fill(.themeText.opacity(0.12)))
        .opacity(isEnabled ? 1 : 0.45)
        .overlay {
            if UITestSupport.enabled {
                // UI-test readback, a child of the row (a label set on the row from outside, such as "Mode", would
                // otherwise cover it): "fit=yes", or "fit=no: <labels>" (FitSegmentsLayoutTests).
                Color.clear.frame(width: 1, height: 1)
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: misfits.isEmpty ? "fit=yes" : "fit=no: \(misfits.sorted().joined(separator: ", "))"))  // l10n-exempt: test readback
                    .accessibilityIdentifier("\(identifier ?? "segments.\(title.key)").fit")
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier(identifier ?? "segments.\(title.key)")
    }

    private func segmentButton(_ segment: FitSegment<Value>, index: Int) -> some View {
        let selected = segment.value == selection
        // Typed here so the translatability check sees it is translatable ("label" is also a String elsewhere).
        let spoken: LocalizedStringResource = segment.label
        let holdable = onHold != nil && canHold(segment.value)
        return Button {
            // The release that ends a hold is not also a tap (Design/Press-And-Hold.md).
            if holdable, !HoldCenter.shared.tapAllowed(.tab, key: segment.label.key) { return }
            selection = segment.value
        } label: {
            FitLabel(segment: segment, selected: selected) { text, fits in
                if fits { misfits.remove(text) } else { misfits.insert(text) }
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                // The chosen segment in the theme's On colour, its label black or white to read on it; the others in
                // Text (Design/Themes.md: On is "on / locked / selected … chosen segment").
                .foregroundStyle(selected ? .themeInk(on: .on) : .themeText)
                .background {
                    if selected {
                        Capsule().fill(.themeOn)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(spoken))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(Text("\(index + 1) of \(segments.count)", comment: "VoiceOver: position of a choice in a row of choices"))
        .accessibilityIdentifier(segment.label.key)
        .holdAction(.tab, key: segment.label.key, name: "Set to automatic", enabled: holdable) { onHold?(segment.value) }
        .modifier(HitCheckName(name: hitCheckSuffix.map { "\(segment.label.key) \($0)" }))
        .layoutValue(key: SegmentFloorWidth.self, value: FitSegmentCheck.floorWidth(of: segment))
    }
}

/// A segment's least width: its longest word at the floor size, plus the label's padding.
private struct SegmentFloorWidth: LayoutValueKey {
    static let defaultValue: CGFloat = 36
}

/// Registers a segment for HitCheck when it has a name (the panel tabs), and nothing otherwise.
private struct HitCheckName: ViewModifier {
    let name: String?
    func body(content: Content) -> some View {
        if let name { content.hitCheckTarget(name) } else { content }
    }
}

/// A segment's label: full size, then 87.5 % and 75 % on one line, then 2 lines at 75 %; checked after layout.
private struct FitLabel<Value: Hashable>: View {
    let segment: FitSegment<Value>
    let selected: Bool
    /// The self-check's result for this label (text, fits).
    var reported: (String, Bool) -> Void = { _, _ in }

    var body: some View {
        if let symbol = segment.systemImage {
            Image(systemName: symbol).font(.footnote.weight(.semibold))
        } else {
            let text = segment.label.shown
            ViewThatFits(in: .horizontal) {
                line(text, scale: 1)
                line(text, scale: 0.875)
                line(text, scale: FitSegments<Value>.floor)
                Text(verbatim: text)
                    .font(.system(size: Self.size * FitSegments<Value>.floor, weight: weight))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.9)
            }
            .padding(.horizontal, 4)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width in
                reported(text, FitSegmentCheck.check(text, width: width - 8, size: Self.size * FitSegments<Value>.floor, weight: weight))
            }
        }
    }

    /// The size UISegmentedControl uses (13 pt), following Dynamic Type like the footnote style.
    static var size: CGFloat { UIFont.preferredFont(forTextStyle: .footnote).pointSize }
    private var weight: Font.Weight { selected ? .semibold : .medium }

    private func line(_ text: String, scale: CGFloat) -> some View {
        Text(verbatim: text)
            .font(.system(size: Self.size * scale, weight: weight))
            .lineLimit(1)
            .fixedSize()
    }
}

/// Shares the row's width out in proportion to each segment's natural width (its label at full size), so a long
/// label gets more room than "5s"; every segment gets at least its share of 36 pt and, when room is short, at least
/// its floor width (its longest word at 75 %), the rest shared in proportion to what each still wants.
/// Its ideal width (no width proposed) is the sum of the floor widths: the least it needs, so a parent's
/// ViewThatFits can choose a more compact neighbour (the Shoot tab's More…) before a label breaks mid-word.
private struct ProportionalRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0[SegmentFloorWidth.self] }.reduce(0, +)
        return CGSize(width: width, height: proposal.height ?? FitSegments<Int>.height - 4)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let natural = subviews.map { max($0.sizeThatFits(.unspecified).width + 16, 36) }
        let widths = Self.widths(natural: natural, floors: subviews.map { $0[SegmentFloorWidth.self] },
                                 available: bounds.width)
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: widths[index], height: bounds.height))
            x += widths[index]
        }
    }

    /// Room to spare is shared equally (as today's control looks); too little room is shared in proportion, unless
    /// that leaves a segment below its floor: then each gets its floor first and the rest in proportion to
    /// (natural − floor). A row whose proportional widths already clear the floors keeps them exactly.
    static func widths(natural: [CGFloat], floors: [CGFloat], available: CGFloat) -> [CGFloat] {
        let total = natural.reduce(0, +)
        let extra = available - total
        if extra >= 0 { return natural.map { $0 + extra / CGFloat(natural.count) } }
        let proportional = natural.map { available * $0 / max(total, 1) }
        if zip(proportional, floors).allSatisfy({ $0 >= $1 }) { return proportional }
        let floorTotal = floors.reduce(0, +)
        let left = available - floorTotal
        // Not even the floors fit: share in proportion to the floors (the self-check then reports the misfit).
        guard left > 0 else { return floors.map { available * $0 / max(floorTotal, 1) } }
        let wants = zip(natural, floors).map { max($0 - $1, 0) }
        let wantTotal = wants.reduce(0, +)
        return zip(floors, wants).map { $0 + (wantTotal > 0 ? left * $1 / wantTotal : left / CGFloat(floors.count)) }
    }
}

/// The self-check: a label that needs more than 2 lines at the floor size in its segment is cut off. Logged once per
/// label and width (main thread), like BannerFitCheck; a run's log then shows every label that does not fit.
enum FitSegmentCheck {
    private static var checked: Set<String> = []

    /// A segment's floor width: its longest word at 75 % (semibold, the wider selected style) plus 8 pt of label
    /// padding (rounded up to whole points, which is the spare); a symbol segment needs its symbol's 36 pt share.
    /// Measured once per label and text size (build 13 gate CPU report: measured with UIKit on every drawing of
    /// every row, the hidden sizing copies' rows included; PanelSizing.swift). Main thread only, like `checked`.
    static var widthCache = LabelWidthCache()

    static func floorWidth<Value>(of segment: FitSegment<Value>) -> CGFloat {
        guard segment.systemImage == nil else { return 36 }
        let size = UIFont.preferredFont(forTextStyle: .footnote).pointSize * FitSegments<Int>.floor
        let longest = widthCache.width(of: segment.label.shown, size: Double(size)) { text in
            let font = UIFont.systemFont(ofSize: size, weight: .semibold)
            return Double(text.split(separator: " ")
                .map { (String($0) as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0)
        }
        return ceil(CGFloat(longest)) + 8
    }

    /// True when the label fits; logs a FAILED line (once per label and width) when it does not.
    @discardableResult
    static func check(_ text: String, width: CGFloat, size: CGFloat, weight: Font.Weight) -> Bool {
        guard width > 1 else { return true }
        let font = UIFont.systemFont(ofSize: size, weight: weight == .semibold ? .semibold : .medium)
        let words = text.split(separator: " ").map(String.init)
        let longestWord = words.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let rect = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                   options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                   attributes: [.font: font], context: nil)
        let lines = Int(ceil(rect.height / font.lineHeight - 0.01))
        let language = Locale.preferredLanguages.first ?? "?"
        let fits = !(lines > 2 || longestWord > width + 0.5)
        if !fits, checked.insert("\(text)|\(Int(width))").inserted {
            CaptureDiagnostics.mark("layout self-check FAILED: segment label \"\(text)\" does not fit \(Int(width)) pt even at 75 % on 2 lines (language \(language))")
        }
        return fits
    }
}
