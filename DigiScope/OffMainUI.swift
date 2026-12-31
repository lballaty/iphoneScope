//
// File: DigiScope/OffMainUI.swift
// Description: On-screen state is set on the main thread only. Build 12 crashed on the operator's iPhone 13
//              (2026-12-31 16:06:32 UTC, SIGBUS, stack guard on a secondary thread): the Stack cool-down wait
//              (CameraModel.heavyRun, not on the main actor) called show("Phone hot – waiting…") on a Swift
//              concurrency thread; setting the published `message` there made SwiftUI rebuild the control panel on
//              that thread's small stack, which overflowed. OffMainUI.hopLine is the always-on log line written
//              once per call site when a message is moved to the main thread (OffMainSites keeps the sites seen).
//              OffMainSelfCheck (Debug builds and test launches) watches an observable object and reports any
//              published value written off the main thread by name: "[OFF_MAIN_UI] SELF-CHECK FAIL …".
//              Foundation and Combine only: Tools/OffMainUI/OffMainUICheck builds and runs this file on the Mac.
//              Design/Off-Main-UI.md.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//         worktree-agent-afcdf55e167454309, build 13 hot-phone crash)
// Created: 2026-12-31
//

import Combine
import Foundation

/// Call sites that have set on-screen state off the main thread this launch (each is logged once).
final class OffMainSites: @unchecked Sendable {
    private let lock = NSLock()
    private var seen: Set<String> = []

    /// True the first time `site` is noted this launch.
    func firstTime(_ site: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return seen.insert(site).inserted
    }

    var count: Int {
        lock.lock(); defer { lock.unlock() }
        return seen.count
    }
}

enum OffMainUI {
    static let sites = OffMainSites()

    /// The always-on line for a hop: "[OFF_MAIN_UI] message from CameraModel.swift:2454 set off the main thread; moved to main".
    static func hopLine(what: String, file: String, line: Int) -> String {
        "[OFF_MAIN_UI] \(what) from \(site(file: file, line: line)) set off the main thread; moved to main"
    }

    /// "DigiScope/CameraModel.swift" (a #fileID) -> "CameraModel.swift:2454".
    static func site(file: String, line: Int) -> String {
        "\((file as NSString).lastPathComponent):\(line)"
    }

    /// Runs `body` now on the main thread; elsewhere logs `hopLine` (first time for this call site only, via `log`) and
    /// runs `body` on the main queue. Returns true when it hopped.
    @discardableResult
    static func onMain(_ what: String, file: String, line: Int, log: (String) -> Void,
                       _ body: @escaping () -> Void) -> Bool {
        if Thread.isMainThread {
            body()
            return false
        }
        if sites.firstTime("\(what)@\(site(file: file, line: line))") { log(hopLine(what: what, file: file, line: line)) }
        DispatchQueue.main.async(execute: body)
        return true
    }

    /// Debug builds always; other builds only in test launches (-diagCapture YES), so a user's phone pays nothing.
    static func selfCheckWanted(testLaunch: Bool) -> Bool {
        #if DEBUG
        return true
        #else
        return testLaunch
        #endif
    }
}

/// Watches an observable object and reports (via `report`) each published value written off the main thread, by name.
/// Cost on the main thread: one Thread.isMainThread test per change. Off the main thread (a defect) it reads every
/// published value before the write and again on the main queue after it, and names the ones that changed; each set
/// of names is reported once. `probe`: the object exists only to prove the check works, so its line says PROBE OK.
final class OffMainSelfCheck {
    private var cancellable: AnyCancellable?
    private let sites = OffMainSites()

    init<O: ObservableObject>(watching object: O, name: String, probe: Bool = false,
                              report: @escaping (String) -> Void) {
        cancellable = object.objectWillChange.sink { [weak object, sites] _ in
            guard !Thread.isMainThread, let object else { return }
            let before = Self.publishedValues(object)
            let thread = Self.threadName()
            DispatchQueue.main.async { [weak object] in
                guard let object else { return }
                let after = Self.publishedValues(object)
                let changed = after.keys.filter { before[$0] != after[$0] }.sorted()
                let names = changed.isEmpty ? "unknown property" : changed.map { "\(name).\($0)" }.joined(separator: ", ")
                guard sites.firstTime(names) else { return }
                report(probe
                       ? "[OFF_MAIN_UI] SELF-CHECK PROBE OK: caught \(names) written off the main thread (\(thread))"
                       : "[OFF_MAIN_UI] SELF-CHECK FAIL: \(names) written off the main thread (\(thread))")
            }
        }
    }

    /// Each @Published property's current value as text, by name (without the leading underscore).
    static func publishedValues(_ object: AnyObject) -> [String: String] {
        var values: [String: String] = [:]
        var mirror: Mirror? = Mirror(reflecting: object)
        while let m = mirror {
            for child in m.children {
                guard let label = child.label, String(describing: type(of: child.value)).hasPrefix("Published<") else { continue }
                var text = ""
                dump(child.value, to: &text, maxDepth: 8, maxItems: 64)
                values[label.hasPrefix("_") ? String(label.dropFirst()) : label] = text
            }
            mirror = m.superclassMirror
        }
        return values
    }

    /// The writing thread's name or queue label, for the report.
    static func threadName() -> String {
        if let name = Thread.current.name, !name.isEmpty { return name }
        let label = String(cString: __dispatch_queue_get_label(nil))
        return label.isEmpty ? "unnamed thread" : "queue \(label)"
    }
}

/// Exists only for the self-check's proof on the device (-diagOffMainProbe YES) and on the Mac: no screen observes it.
final class OffMainProbeModel: ObservableObject {
    @Published var value = 0
}
