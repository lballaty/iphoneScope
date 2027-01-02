//
// File: DigiScope/PhotoNameCounter.swift
// Description: The photo-name counter and the camera's shooting mode behind PhotoNaming (PhotoAlbums.swift), with the
//              lock rule that fixes the build 12 freeze. Operator's iPhone 13, build 12, 2027-01-01 14:04:39 UTC: a
//              Burst save held PhotoNaming's one lock while writing the counter to UserDefaults; that write posted a
//              notification which SwiftUI's @AppStorage observer answered by waiting for SwiftUI's update lock, held by
//              the main thread, which was inside a mode-button tap waiting for the same PhotoNaming lock to set the
//              mode. Neither moved for 58 s; iOS killed the app (0x8BADF00D) and the Burst's last 2 photos were lost.
//              Rule: no lock here is ever held while calling anything that can post a notification or reach SwiftUI
//              (UserDefaults writes, NotificationCenter, published values, main-thread hops, logging callbacks).
//              The number is decided in memory under the counter's lock; the counter is written to its store after
//              the lock is released, on a serial queue that always writes the newest value. The mode has its own
//              lock, so setting it never waits on the save path. A lock wait over 100 ms is logged as
//              [LOCK_HELD_TOO_LONG], while still waiting (so even a hang leaves a line) and again when it ends.
//              Pure Foundation: Tools/PhotoNaming/PhotoNamingLockCheck runs it on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, photo-save deadlock)
// Created: 2027-01-01
//

import Foundation

/// Lock waits: how long counts as too long, and the log line.
enum PhotoNameLock {
    /// A wait longer than this is logged (a name or a mode set normally waits microseconds).
    static let slowWait = 0.1

    /// "[LOCK_HELD_TOO_LONG] photo names: the name counter lock waited 240 ms (main thread)" or, while still waiting,
    /// "… still waiting after 100 ms (main thread)".
    static func line(what: String, waitedMs: Int, stillWaiting: Bool, mainThread: Bool) -> String {
        let thread = mainThread ? "main thread" : "background thread"
        return stillWaiting
            ? "[LOCK_HELD_TOO_LONG] photo names: the \(what) lock still waiting after \(waitedMs) ms (\(thread))"
            : "[LOCK_HELD_TOO_LONG] photo names: the \(what) lock waited \(waitedMs) ms (\(thread))"
    }

    /// Takes `lock`. A wait over `slowWait` is said through `warn` while still waiting (the lock not yet held), and its
    /// length returned: the caller says it with `report` after unlocking. `warn` must never block
    /// (CaptureDiagnostics.mark only queues the line).
    static func take(_ lock: NSLock, what: String, warn: (String) -> Void) -> Int? {
        if lock.try() { return nil }
        let start = Date()
        if lock.lock(before: start.addingTimeInterval(slowWait)) { return nil }
        warn(line(what: what, waitedMs: Int(Date().timeIntervalSince(start) * 1000), stillWaiting: true,
                  mainThread: Thread.isMainThread))
        lock.lock()
        return Int(Date().timeIntervalSince(start) * 1000)
    }

    /// After unlocking: says a slow wait `take` returned.
    static func report(_ waitedMs: Int?, what: String, warn: (String) -> Void) {
        guard let waitedMs else { return }
        warn(line(what: what, waitedMs: waitedMs, stillWaiting: false, mainThread: Thread.isMainThread))
    }
}

/// The daily photo number ("<day> <last number>", PhotoNamePattern.nextNumber), kept in memory and written to its store
/// after the lock is released. Any thread.
final class PhotoNameCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: String?
    private var loaded = false
    private let read: () -> String?
    private let write: ((String) -> Void)?
    private let warn: (String) -> Void
    private let queue = DispatchQueue(label: "DigiScope.photoNameCounter", qos: .utility)

    /// `read`/`write`: the store (UserDefaults for real photos); `write` nil counts in memory only (test launches).
    init(read: @escaping () -> String?, write: ((String) -> Void)?, warn: @escaping (String) -> Void) {
        self.read = read
        self.write = write
        self.warn = warn
    }

    /// The next number for `today` (e.g. "2027-01-01"). Decided under the lock; the store is read before it (first use
    /// only) and written after it, on the counter's own queue.
    func next(today: String) -> Int {
        let needsLoad = lock.withLock { !loaded }
        let initial = needsLoad ? read() : nil
        let waited = PhotoNameLock.take(lock, what: "name counter", warn: warn)
        if !loaded {
            stored = initial
            loaded = true
        }
        let step = PhotoNamePattern.nextNumber(stored: stored, today: today)
        stored = step.stored
        lock.unlock()
        PhotoNameLock.report(waited, what: "name counter", warn: warn)
        if let write {
            // Serial: each write takes the newest value, so a slower earlier write can never put back an older number.
            queue.async { [self] in
                let newest = lock.withLock { stored }
                if let newest { write(newest) }
            }
        }
        return step.number
    }

    /// Waits until every queued store write is done (Mac check; never call it from the main thread in the app).
    func flush() { queue.sync {} }
}

/// The camera phone's shooting mode as used in photo names: its own lock, never held by the save path for more than
/// a read, so setting it from the main thread never waits on a save.
final class PhotoNameMode: @unchecked Sendable {
    private let lock = NSLock()
    private var current: String?
    private let warn: (String) -> Void

    init(_ initial: String?, warn: @escaping (String) -> Void) {
        current = initial
        self.warn = warn
    }

    var value: String? {
        get {
            let waited = PhotoNameLock.take(lock, what: "camera mode", warn: warn)
            let mode = current
            lock.unlock()
            PhotoNameLock.report(waited, what: "camera mode", warn: warn)
            return mode
        }
        set {
            let waited = PhotoNameLock.take(lock, what: "camera mode", warn: warn)
            current = newValue
            lock.unlock()
            PhotoNameLock.report(waited, what: "camera mode", warn: warn)
        }
    }
}
