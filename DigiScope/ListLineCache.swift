//
// File: DigiScope/ListLineCache.swift
// Description: Text lines made from a list of items (e.g. each saved configuration's localized summary), kept until the
//              items or the language change. Build 13 CPU reports (2026-12-31, iPhone 12, cpu_resource 57–78% over about
//              2 min during the controls and shutter sweeps): about 30% of the samples were the camera screen rebuilding
//              every configuration's summary (~15 localized texts each) on each screen update. Thread-safe; Foundation
//              only, tested on the Mac (Tools/LogTests/ListLineCacheTests.swift). The caller logs each time lines are made.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes)
// Created: 2026-12-31
//

import Foundation

final class ListLineCache<Item: Equatable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Item] = []
    private var language: String?
    private var cached: [String] = []
    private var makes = 0

    /// The lines for `now` in `language`: the kept ones when nothing changed, else made with `make` (one per item).
    /// `made` is set only when they were made: how long it took and how many times so far (for the caller's log line).
    func lines(for now: [Item], language lang: String, make: (Item) -> String) -> (lines: [String], made: (ms: Double, count: Int)?) {
        lock.lock()
        if language == lang, items == now, cached.count == now.count {
            let kept = cached
            lock.unlock()
            return (kept, nil)
        }
        lock.unlock()
        let t0 = Date()
        let fresh = now.map(make)
        let ms = Date().timeIntervalSince(t0) * 1000
        lock.lock()
        items = now
        language = lang
        cached = fresh
        makes += 1
        let count = makes
        lock.unlock()
        return (fresh, (ms, count))
    }
}
