//
// File: DigiScope/BracketMerge.swift
// Description: Merge bracket (build 13 E3; Design/Merge-Exposures.md): after an exposure bracket of 3 or 5 photos, with
//              "Merge" on, one more photo merged from them, the bracket's photos kept. Uses the Review module's Merge
//              exposures (ExposureMerge.swift: checks, middle-brightness reference = the metered photo, tile alignment of
//              small shifts and turns, shared crop, motion mask against ghosts; ExposureFusion.swift: Mertens exposure
//              fusion in a Laplacian pyramid, one photo resident at a time). This file adds what the capture needs:
//              the memory guard (a smaller long side when the phone has too little memory free), time and memory per
//              merge (always-on [MERGE_BRACKET] lines and mergeMillis/mergePeakMB in the photo), the merged photo's own
//              setup record (mode MergedBracket, the bracket's id and count) and its source photos (mergeSources: the
//              bracket id, each photo's place and EV, and its name when it has one). Core Image, ImageIO and Foundation
//              only, so it is checked on a Mac (Tools/MergeExposures/MergeExposuresCheck, section 10).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3)
// Created: 2026-12-31
//

import CoreImage
import Darwin
import Foundation

enum BracketMerge {
    /// One saved photo of the bracket: its bytes as saved (picture adjustments, crop and setup record in), its place
    /// and EV, and its name (PhotoNamePattern) when it has one.
    struct Input {
        let data: Data
        let index: Int
        let ev: Double
        let name: String?
    }

    struct Outcome {
        /// The merged photo's bytes, ready to save; nil when refused or failed.
        var data: Data?
        var refusal: ExposureMerge.Refusal?
        var failure: String?
        var width = 0, height = 0
        /// The long side merged at (nil = full size) and why it was smaller.
        var longSide: CGFloat?
        var planMs = 0, renderMs = 0, totalMs = 0
        /// Rise of the process's memory footprint over the merge (MB) and the memory free before and after (MB, nil
        /// where the system does not say: the Mac).
        var peakMB = 0.0
        var availableBeforeMB: Double?
        var availableAfterMB: Double?
    }

    /// Footprint per megapixel merged, MB: Mac check of a 12 MP bracket (2026-12-26): +590 MB for the plan (mostly
    /// Core Image's working memory) and +320 MB for the blend, together about 76 MB per megapixel.
    static let mbPerMegapixel = 76.0
    /// Long sides tried when memory is short (a 4032 px photo, then these).
    static let smallerSides: [CGFloat] = [3000, 2000]

    static func estimateMB(width: CGFloat, height: CGFloat) -> Double { Double(width * height) / 1_000_000 * mbPerMegapixel }

    /// The long side to merge at: nil (full size) when the memory free is unknown or at least 1.5 x the estimate,
    /// else the first smaller side that fits; `.infinity` when none fits (refused, logged).
    static func longSide(width: CGFloat, height: CGFloat, availableMB: Double?, sides: [CGFloat] = smallerSides) -> CGFloat? {
        guard let free = availableMB else { return nil }
        if free >= 1.5 * estimateMB(width: width, height: height) { return nil }
        let long = max(width, height)
        for side in sides where side < long {
            let k = side / long
            if free >= 1.5 * estimateMB(width: width * k, height: height * k) { return side }
        }
        return .infinity
    }

    /// The source photos as written into the merged photo (mergeSources) and the log: "B1A2B3C4D #1 0 EV", with the
    /// photo's name after it when it has one.
    static func sourceNames(id: String, _ inputs: [Input]) -> [String] {
        inputs.map { i in "\(id) #\(i.index) \(Bracketing.evText(i.ev)) EV" + (i.name.map { " \($0)" } ?? "") }
    }

    /// The merged photo's setup record: the metered photo's, as mode MergedBracket with the bracket's id and count,
    /// without its own place, EV and focus-bracket fields.
    static func record(from base: SetupRecord?, id: String, count: Int) -> SetupRecord? {
        guard var r = base else { return nil }
        r.mode = .mergedBracket
        r.bracketId = id
        r.bracketCount = count
        r.bracketIndex = nil
        r.bracketEV = nil
        r.keptIndex = nil
        r.keptCount = nil
        return r
    }

    /// The process's memory footprint (what iOS limits), MB.
    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    /// The whole merge: sources, memory guard, plan, render at the chosen size, encode with the record. `available`
    /// gives the memory free now (MB; iOS os_proc_available_memory), nil where unknown. `log` gets one line per step
    /// (the caller adds the [MERGE_BRACKET] code and the bracket id).
    static func merge(_ inputs: [Input], id: String, setup: SetupRecord?, context: CIContext,
                      available: () -> Double?, sides: [CGFloat] = smallerSides, log: (String) -> Void) -> Outcome {
        var out = Outcome()
        let started = Date()
        let baseFootprint = footprintMB()
        var peak = baseFootprint
        out.availableBeforeMB = available()
        let ordered = inputs.sorted { $0.index < $1.index }
        let names = sourceNames(id: id, ordered)
        var sources: [ExposureMerge.Source] = []
        for (i, input) in ordered.enumerated() {
            guard let s = ExposureMerge.source(input.data, name: names[i]) else {
                out.failure = "photo \(input.index) could not be read"
                return out
            }
            sources.append(s)
        }
        guard let first = sources.first else { out.failure = "no photos"; return out }
        let w = first.image.extent.width, h = first.image.extent.height
        let side = longSide(width: w, height: h, availableMB: out.availableBeforeMB, sides: sides)
        log(String(format: "start: %d photos %.0fx%.0f, estimate %.0f MB, available %@ MB%@", sources.count, w, h,
                   estimateMB(width: w, height: h), out.availableBeforeMB.map { String(format: "%.0f", $0) } ?? "unknown",
                   side.map { $0.isInfinite ? ", too little memory even at 2000 px" : String(format: ", merged at %.0f px (memory)", $0) } ?? ""))
        if let side, side.isInfinite {
            out.failure = "too little memory"
            return out
        }
        out.longSide = side
        if let side {
            // Every photo scaled before the plan, so alignment, motion and blend all work at the smaller size.
            sources = sources.map { s in
                let k = side / max(s.image.extent.width, s.image.extent.height)
                let img = s.image.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: k, kCIInputAspectRatioKey: 1.0])
                let e = img.extent.integral
                return ExposureMerge.Source(image: img.cropped(to: e).transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY)),
                                            name: s.name, facts: s.facts, isHEIC: s.isHEIC)
            }
        }
        var t = Date()
        let planned = ExposureMerge.plan(sources, context: context, log: log)
        out.planMs = ExposureMerge.ms(t)
        peak = max(peak, footprintMB())
        let plan: ExposureMerge.Plan
        switch planned {
        case .failure(let r):
            out.refusal = r
            out.totalMs = ExposureMerge.ms(started)
            return out
        case .success(let p): plan = p
        }
        t = Date()
        let rendered = ExposureMerge.render(plan, longSide: nil, context: context, log: log)
        out.renderMs = ExposureMerge.ms(t)
        peak = max(peak, footprintMB())
        out.width = rendered.width; out.height = rendered.height
        guard let cg = rendered.cgImage else {
            out.failure = "the merged picture could not be made"
            return out
        }
        out.peakMB = peak - baseFootprint
        out.totalMs = ExposureMerge.ms(started)
        var provenance = ExposureMerge.Provenance(plan: plan, sourceNames: names)
        provenance.extra = [("mergeMillis", "\(out.totalMs)"), ("mergePeakMB", String(format: "%.0f", out.peakMB))]
        if let side { provenance.extra.append(("mergeLongSide", String(format: "%.0f", side))) }
        let reference = ordered[plan.referenceIndex]
        out.data = ExposureMerge.encode(cg, referenceData: reference.data, heic: sources[plan.referenceIndex].isHEIC,
                                        provenance: provenance,
                                        setup: record(from: setup, id: id, count: ordered.count))
        if out.data == nil { out.failure = "the merged photo could not be encoded" }
        out.availableAfterMB = available()
        return out
    }

    /// The always-on verdict line (without the code): done, refused or failed, with time and memory.
    static func doneLine(id: String, photos: Int, _ o: Outcome) -> String {
        let free = (o.availableBeforeMB.map { String(format: ", available %.0f", $0) } ?? "")
            + (o.availableAfterMB.map { String(format: " -> %.0f MB", $0) } ?? (o.availableBeforeMB != nil ? " MB" : ""))
        if let r = o.refusal {
            return "merged bracket \(id): refused (\(r.code): \(r.logText)) after \(o.totalMs) ms\(free)"
        }
        if let f = o.failure {
            return "merged bracket \(id): FAILED (\(f))\(free)"
        }
        return String(format: "merged bracket %@: %d photos -> %dx%d%@ in %d ms (plan %d, blend %d), memory peak +%.0f MB%@",
                      id, photos, o.width, o.height, o.longSide.map { String(format: " (at %.0f px for memory)", $0) } ?? "",
                      o.totalMs, o.planMs, o.renderMs, o.peakMB, free)
    }
}
