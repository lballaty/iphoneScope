//
// File: DigiScope/Review/ReviewFilterPanel.swift
// Description: Review's search-and-filter panel (Design/Review-Select-And-Filter.md §2), opened from ⋯ → "Search and
//              filter…": slides in from the trailing edge (about 85 % of a narrow phone's width; a side column on an
//              iPad or Mac). Sections, each collapsible, offering only values present in the photos (ReviewFacets):
//              Search, Date, Kind, Marked, Setup (session / framing / configuration with counts), Exposure (two-handle
//              sliders snapped to the values present), Location (with / without, near here 1 km / 10 km), Direction
//              (compass sector and Up / Level / Down, saying whether the scope's or the phone camera's aim), Other
//              (edited, RAW), Sort. "Indexing X of Y…" while the index reads. Every change is logged with counts.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-25
// Last Updated By: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-review-hold)
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): panel, chips and range slider in the theme's roles (Design/Themes.md)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//              the tilt filter's "Level" has its own key (review.tilt.level, Czech "Vodorovně");
//              section identifiers on the headers only, so each chip keeps its own (review.filter.<id>)
//

import CoreLocation
import SwiftUI

struct ReviewFilterPanel: View {
    @Binding var state: ReviewFilterState
    let facets: ReviewFacets
    let shown: Int
    let total: Int
    let progress: (done: Int, total: Int)?
    var onClose: () -> Void

    @StateObject private var here = ReviewHereLocator()
    @State private var open: Set<String> = ["search", "date", "kind", "marked"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Search and filter").font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Button("Clear all") { state.clear(); ReviewLog.mark("filter: cleared from the panel") }
                    .disabled(!state.isActive)
                    .lineLimit(1)
                    .accessibilityIdentifier("review.filter.clear")
                Button { onClose() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.themeDim)
                }
                .accessibilityLabel(Text("Close"))
                .accessibilityIdentifier("review.filter.close")
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            Text("Showing \(shown) of \(total)")
                .font(.footnote).foregroundStyle(.themeDim)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .accessibilityIdentifier("review.filter.count")
            if let p = progress {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Indexing \(p.done) of \(p.total)…").font(.footnote)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.top, 4)
                .accessibilityIdentifier("review.filter.indexing")
            }
            Divider().padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    section("search", "Search") {
                        TextField("Name, session, framing, scope…", text: $state.search)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .accessibilityIdentifier("review.filter.search")
                    }
                    section("date", "Date") { dateSection }
                    if !facets.kinds.isEmpty {
                        section("kind", "Kind") {
                            ReviewChipFlow {
                                ForEach(facets.kinds, id: \.0) { k, n in
                                    chip(Self.kindName(k), count: n, on: state.kinds.contains(k), id: "kind.\(k.rawValue)") { state.kinds.toggle(k) }
                                }
                            }
                        }
                    }
                    section("marked", "Marked") {
                        ReviewChipFlow {
                            chip("Flagged", on: state.marked.contains(.flagged), id: "marked.flagged") { state.marked.toggle(.flagged) }
                            chip("Rejected", on: state.marked.contains(.rejected), id: "marked.rejected") { state.marked.toggle(.rejected) }
                            chip("Unmarked", on: state.marked.contains(.unmarked), id: "marked.unmarked") { state.marked.toggle(.unmarked) }
                        }
                    }
                    if !facets.sessions.isEmpty || !facets.framings.isEmpty || !facets.configurations.isEmpty {
                        section("setup", "Setup") { setupSection }
                    }
                    if facets.shutterStops.count > 1 || facets.isoStops.count > 1 || facets.zoomStops.count > 1 {
                        section("exposure", "Exposure") { exposureSection }
                    }
                    section("location", "Location") { locationSection }
                    if !facets.sectors.isEmpty || !facets.tilts.isEmpty {
                        section("direction", "Direction") { directionSection }
                    }
                    if facets.edited > 0 || facets.raw > 0 {
                        section("other", "Other") {
                            ReviewChipFlow {
                                if facets.edited > 0 {
                                    chip("Edited", count: facets.edited, on: state.other.contains(.edited), id: "other.edited") { state.other.toggle(.edited) }
                                }
                                if facets.raw > 0 {
                                    chip("Has RAW", count: facets.raw, on: state.other.contains(.raw), id: "other.raw") { state.other.toggle(.raw) }
                                }
                            }
                        }
                    }
                    section("sort", "Sort") {
                        FitSegments(title: "Sort", selection: $state.newestFirst,
                                    segments: [FitSegment(value: true, label: "Newest first"), FitSegment(value: false, label: "Oldest first")],
                                    identifier: "review.filter.sort")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
            }
        }
        .background(.themePanel)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("review.filter.panel")
        .onChange(of: here.fix) { _, fix in
            guard let fix else { return }
            state.nearLatitude = fix.latitude
            state.nearLongitude = fix.longitude
        }
    }

    // MARK: Sections

    @ViewBuilder private var dateSection: some View {
        ReviewChipFlow {
            chip("Today", on: state.date == .today, id: "date.today") { pick(.today) }
            chip("This week", on: state.date == .week, id: "date.week") { pick(.week) }
            chip("This month", on: state.date == .month, id: "date.month") { pick(.month) }
            chip("Custom", on: state.date == .custom, id: "date.custom") { pick(.custom) }
        }
        if state.date == .custom {
            DatePicker("From", selection: Binding(get: { state.from ?? Calendar.current.date(byAdding: .month, value: -1, to: Date())! },
                                                  set: { state.from = $0 }), displayedComponents: .date)
                .font(.callout)
                .accessibilityIdentifier("review.filter.from")
            DatePicker("To", selection: Binding(get: { state.to ?? Date() }, set: { state.to = $0 }), displayedComponents: .date)
                .font(.callout)
                .accessibilityIdentifier("review.filter.to")
        }
    }

    private func pick(_ d: ReviewFilterState.DateChoice) {
        state.date = state.date == d ? .any : d
        if state.date == .custom, state.from == nil {
            state.from = Calendar.current.date(byAdding: .month, value: -1, to: Date())
            state.to = Date()
        }
    }

    @ViewBuilder private var setupSection: some View {
        if !facets.sessions.isEmpty {
            Text("Session").font(.caption).foregroundStyle(.themeDim)
            ReviewChipFlow {
                ForEach(facets.sessions, id: \.0) { v, n in
                    chip(verbatim: v, count: n, on: state.sessions.contains(v), id: "session") { state.sessions.toggle(v) }
                }
            }
        }
        if !facets.framings.isEmpty {
            Text("Framing").font(.caption).foregroundStyle(.themeDim)
            ReviewChipFlow {
                ForEach(facets.framings, id: \.0) { v, n in
                    chip(verbatim: v, count: n, on: state.framings.contains(v), id: "framing") { state.framings.toggle(v) }
                }
            }
        }
        if !facets.configurations.isEmpty {
            Text("Configuration").font(.caption).foregroundStyle(.themeDim)
            ReviewChipFlow {
                ForEach(facets.configurations, id: \.0) { v, n in
                    chip(verbatim: v, count: n, on: state.configurations.contains(v), id: "configuration") { state.configurations.toggle(v) }
                }
            }
        }
    }

    @ViewBuilder private var exposureSection: some View {
        if facets.shutterStops.count > 1 {
            ReviewRangeSlider(title: "Shutter", stops: facets.shutterStops, range: $state.shutter, format: Self.shutterText,
                              identifier: "review.filter.shutter")
        }
        if facets.isoStops.count > 1 {
            ReviewRangeSlider(title: "ISO", stops: facets.isoStops, range: $state.iso, format: { "ISO \(Int($0.rounded()))" },
                              identifier: "review.filter.iso")
        }
        if facets.zoomStops.count > 1 {
            ReviewRangeSlider(title: "Zoom", stops: facets.zoomStops, range: $state.zoom, format: { String(format: "%.1f×", $0) },
                              identifier: "review.filter.zoom")
        }
    }

    @ViewBuilder private var locationSection: some View {
        ReviewChipFlow {
            chip("With location", count: facets.withLocation, on: state.location == .with, id: "location.with") {
                state.location = state.location == .with ? .any : .with
            }
            chip("Without", count: facets.withoutLocation, on: state.location == .without, id: "location.without") {
                state.location = state.location == .without ? .any : .without
            }
        }
        Text("Near here").font(.caption).foregroundStyle(.themeDim)
        ReviewChipFlow {
            chip("1 km", on: state.nearKm == 1, id: "near.1") { near(1) }
            chip("10 km", on: state.nearKm == 10, id: "near.10") { near(10) }
        }
        if state.nearKm != nil {
            switch here.status {
            case .locating: Text("Finding where you are…").font(.caption).foregroundStyle(.themeDim)
            case .failed: Text("Your location is not available. Allow location for justScope in Settings.").font(.caption).foregroundStyle(.themeError)
            case .idle, .found: EmptyView()
            }
        }
    }

    private func near(_ km: Double) {
        if state.nearKm == km {
            state.nearKm = nil; state.nearLatitude = nil; state.nearLongitude = nil
        } else {
            state.nearKm = km
            here.locate()
        }
    }

    @ViewBuilder private var directionSection: some View {
        Text(facets.scopeAims > 0 && facets.phoneAims > 0
             ? "From the scope's aim on \(facets.scopeAims) photos, the phone camera's on \(facets.phoneAims)"
             : (facets.scopeAims > 0 ? "From the scope's aim (calibrated)" : "From the phone camera's aim"))
            .font(.caption).foregroundStyle(.themeDim)
            .accessibilityIdentifier("review.filter.aimSource")
        ReviewChipFlow {
            ForEach(facets.sectors, id: \.0) { s, n in
                chip(Self.sectorName(s), count: n, on: state.sectors.contains(s), id: "sector.\(s.rawValue)") { state.sectors.toggle(s) }
            }
        }
        ReviewChipFlow {
            ForEach(facets.tilts, id: \.0) { t, n in
                chip(Self.tiltName(t), count: n, on: state.tilts.contains(t), id: "tilt.\(t.rawValue)") { state.tilts.toggle(t) }
            }
        }
    }

    // MARK: Parts

    private func section<Content: View>(_ key: String, _ title: LocalizedStringResource, @ViewBuilder content: () -> Content) -> some View {
        let body = content()
        return DisclosureGroup(isExpanded: Binding(get: { open.contains(key) }, set: { if $0 { open.insert(key) } else { open.remove(key) } })) {
            VStack(alignment: .leading, spacing: 6) { body }
                .padding(.vertical, 4)
        } label: {
            // On the header only: on the DisclosureGroup it replaced every chip's own identifier inside the section
            // (iPhone 12 device run 2026-12-26: "review.filter.marked.unmarked" not found, the chip was
            // "review.filter.section.marked"), so tests and the Mac/remote automation could not reach a chip by name.
            Text(title).font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("review.filter.section.\(key)")
        }
        .padding(.vertical, 2)
    }

    private func chip(_ label: LocalizedStringResource, count: Int? = nil, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        ReviewChip(label: Text(label), count: count, on: on, id: "review.filter.\(id)", action: action)
    }

    private func chip(verbatim label: String, count: Int? = nil, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        ReviewChip(label: Text(verbatim: label), count: count, on: on, id: "review.filter.\(id)", action: action)
    }

    static func kindName(_ k: ReviewKind) -> LocalizedStringResource {
        switch k {
        case .single: return "Single"
        case .burst: return "Burst"
        case .stack: return "Stack"
        case .lucky: return "Lucky"
        case .starTrails: return "Star trails"
        case .video: return "Video"
        case .timelapse: return "Timelapse"
        }
    }

    static func sectorName(_ s: ReviewSector) -> LocalizedStringResource {
        switch s {
        case .n: return LocalizedStringResource("review.sector.n", defaultValue: "N", comment: "Compass sector: north")
        case .ne: return LocalizedStringResource("review.sector.ne", defaultValue: "NE", comment: "Compass sector: north-east")
        case .e: return LocalizedStringResource("review.sector.e", defaultValue: "E", comment: "Compass sector: east")
        case .se: return LocalizedStringResource("review.sector.se", defaultValue: "SE", comment: "Compass sector: south-east")
        case .s: return LocalizedStringResource("review.sector.s", defaultValue: "S", comment: "Compass sector: south")
        case .sw: return LocalizedStringResource("review.sector.sw", defaultValue: "SW", comment: "Compass sector: south-west")
        case .w: return LocalizedStringResource("review.sector.w", defaultValue: "W", comment: "Compass sector: west")
        case .nw: return LocalizedStringResource("review.sector.nw", defaultValue: "NW", comment: "Compass sector: north-west")
        }
    }

    static func tiltName(_ t: ReviewTilt) -> LocalizedStringResource {
        switch t {
        case .up: return "Up"
        // Its own key: "Level" alone is also the scope-aim calibration method (Czech "Vodováha"); here it means horizontal.
        case .level: return LocalizedStringResource("review.tilt.level", defaultValue: "Level", comment: "Aim tilt filter: horizontal (between Up and Down)")
        case .down: return "Down"
        }
    }

    static func shutterText(_ s: Double) -> String {
        s >= 1 ? "\(SetupRecord.number((s * 10).rounded() / 10)) s" : "1/\(Int((1 / s).rounded())) s"
    }
}

/// A choice chip: label, optional count, ticked when on.
struct ReviewChip: View {
    let label: Text
    let count: Int?
    let on: Bool
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if on { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
                label.lineLimit(1)
                if let count { Text(verbatim: "\(count)").foregroundStyle(on ? .themeInk(on: .action) : .themeDim) }
            }
            .font(.footnote)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(minHeight: 32)
            // Chosen: the Action colour with black or white on it; not chosen: a faint Text-coloured chip, Text on it.
            .background(Capsule().fill(on ? AnyShapeStyle(.themeAction) : AnyShapeStyle(.themeText.opacity(0.12))))
            .foregroundStyle(on ? .themeInk(on: .action) : .themeText)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

/// Chips in rows, wrapping to the panel's width.
struct ReviewChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { y += row + spacing; x = 0; row = 0 }
            x += min(size.width, width) + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX, x + size.width > bounds.maxX { y += row + spacing; x = bounds.minX; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height))
            x += min(size.width, bounds.width) + spacing
            row = max(row, size.height)
        }
    }
}

/// Two handles over the values present (snapped to them). Both at the ends: no filter (nil).
struct ReviewRangeSlider: View {
    let title: LocalizedStringResource
    let stops: [Double]
    @Binding var range: ClosedRange<Double>?
    let format: (Double) -> String
    let identifier: String

    private var lo: Int { range.map { ReviewRange.index(of: $0.lowerBound, in: stops) } ?? 0 }
    private var hi: Int { range.map { ReviewRange.index(of: $0.upperBound, in: stops) } ?? stops.count - 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption).foregroundStyle(.themeDim)
                Spacer()
                Text(verbatim: "\(format(stops[lo])) – \(format(stops[hi]))").font(.caption.monospacedDigit())
            }
            GeometryReader { geo in
                let w = max(geo.size.width - 28, 1)
                let step = stops.count > 1 ? w / CGFloat(stops.count - 1) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(.themeText.opacity(0.2)).frame(height: 4).padding(.horizontal, 14)
                    Capsule().fill(.themeAction)
                        .frame(width: CGFloat(hi - lo) * step, height: 4)
                        .offset(x: 14 + CGFloat(lo) * step)
                    thumb(lo, step: step, isLower: true)
                    thumb(hi, step: step, isLower: false)
                }
                .frame(height: 32)
            }
            .frame(height: 32)
        }
        .accessibilityIdentifier(identifier)
    }

    private func thumb(_ i: Int, step: CGFloat, isLower: Bool) -> some View {
        Circle().fill(.themeText).shadow(radius: 1.5)
            .frame(width: 26, height: 26)
            .offset(x: 1 + CGFloat(i) * step)
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                guard step > 0 else { return }
                let n = Int(((g.location.x - 14) / step).rounded())
                let clamped = max(0, min(stops.count - 1, n))
                set(isLower ? clamped : lo, isLower ? hi : clamped)
            })
            .accessibilityElement()
            .accessibilityLabel(Text(isLower ? "Lowest" : "Highest"))
            .accessibilityValue(Text(verbatim: format(stops[i])))
            .accessibilityAdjustableAction { dir in
                let d = dir == .increment ? 1 : -1
                if isLower { set(max(0, min(hi, lo + d)), hi) } else { set(lo, max(lo, min(stops.count - 1, hi + d))) }
            }
            .accessibilityIdentifier("\(identifier).\(isLower ? "low" : "high")")
    }

    private func set(_ a: Int, _ b: Int) {
        let r = ReviewRange.range(a, b, stops: stops)
        if r != range { range = r }
    }
}

/// One location fix for "Near here" (asks for location only when the user picks it).
@MainActor
final class ReviewHereLocator: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Status { case idle, locating, found, failed }
    @Published private(set) var status = Status.idle
    @Published private(set) var fix: CLLocationCoordinate2D?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func locate() {
        status = .locating
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            status = .failed
            ReviewLog.mark("filter: near here FAILED: location not allowed", level: .warning)
        default: manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            guard status == .locating else { return }
            switch m.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            case .denied, .restricted:
                status = .failed
                ReviewLog.mark("filter: near here FAILED: location not allowed", level: .warning)
            default: break
            }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in
            fix = c
            status = .found
            ReviewLog.mark("filter: near here: position found (±\(Int(locations.last?.horizontalAccuracy ?? -1)) m)")
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            status = .failed
            ReviewLog.mark("filter: near here FAILED: \(ReviewLog.describe(error))", level: .error)
        }
    }
}

extension CLLocationCoordinate2D: @retroactive Equatable {
    public static func == (a: Self, b: Self) -> Bool { a.latitude == b.latitude && a.longitude == b.longitude }
}

extension Set {
    /// Adds the element when missing, removes it when present.
    mutating func toggle(_ e: Element) { if remove(e) == nil { insert(e) } }
}
