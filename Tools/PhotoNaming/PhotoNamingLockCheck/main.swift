//
// File: Tools/PhotoNaming/PhotoNamingLockCheck/main.swift
// Description: Mac check for the build 12 photo-save freeze (operator's iPhone 13, 2027-01-01 14:04:39 UTC, 0x8BADF00D):
//              a Burst save held PhotoNaming's lock while writing the counter to UserDefaults; the write's notification
//              reached SwiftUI, which waited for its update lock, held by the main thread, which was waiting for the
//              same PhotoNaming lock to set the camera mode. With the real DigiScope/PhotoNameCounter.swift:
//              - the freeze, made to happen on purpose: a "main" thread holds a stand-in for SwiftUI's lock and sets
//                the mode while a "save" thread takes a name, and a UserDefaults observer takes the stand-in lock the
//                way SwiftUI's did. The build 12 code (copied below as OldPhotoNaming) must be caught deadlocked within
//                the time limit (the check's own proof that it can see the freeze) and the fixed code must finish;
//              - the same two threads free-running (2000 names, 2000 mode sets) must finish in time;
//              - numbers: in order, daily reset, the stored value read once and written after the lock, 8 threads
//                giving 2000 different numbers with the newest one stored, a test counter never writing;
//              - the [LOCK_HELD_TOO_LONG] lines: said while still waiting, and the full wait after;
//              - source scan of DigiScope/ (argument): no UserDefaults, NotificationCenter, notification post,
//                objectWillChange or main-thread hop inside any lock region (lock()/unlock(), withLock { },
//                PhotoNameLock.take); in PhotoNameCounter.swift and PhotoAlbums.swift also no store, warning or log
//                call; PhotoNaming has no lock of its own. The scan first checks itself on the build 12 PhotoNaming
//                (must flag it) and on the fixed code (must not).
//              Timeouts, never a hang: a caught deadlock leaves its two threads blocked and the check goes on.
//              Usage: PhotoNamingLockCheck <DigiScope folder> [--save-path-only]   (run by Tools/run-mac-checks.sh).
//              --save-path-only (the build 12 patch): the scan covers the photo-save path only (PhotoAlbums,
//              PhotoNameCounter, SetupRecording, PhotoCapture, CameraModel, ModeFlipProbe); build 12 still has the same
//              pattern in PhotoTransferService's list of items saved on the remote, fixed in build 13. Exit 1 on any failure.
//              Build: xcrun swiftc -O -o /tmp/PhotoNamingLockCheck Tools/PhotoNaming/PhotoNamingLockCheck/main.swift \
//                     DigiScope/PhotoNameCounter.swift DigiScope/PhotoNamePattern.swift
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, photo-save deadlock)
// Created: 2027-01-01
//

import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

/// In-memory stand-in for UserDefaults (no preferences file is written): `set` posts its change notification
/// synchronously on the writing thread, as UserDefaults.didChangeNotification is (measured on macOS 2027-01-01: posted
/// on the background thread that called set, before set returned).
final class FakeDefaults: @unchecked Sendable {
    static let changed = Notification.Name("FakeDefaultsChanged")
    private let lock = NSLock()
    private var values: [String: String] = [:]
    func string(forKey key: String) -> String? { lock.withLock { values[key] } }
    func set(_ value: String, forKey key: String) {
        lock.withLock { values[key] = value }
        NotificationCenter.default.post(name: Self.changed, object: self)
    }
}
func freshDefaults(_ purpose: String) -> (FakeDefaults, String) { (FakeDefaults(), purpose) }

// MARK: - The two implementations under the same harness

protocol Naming: AnyObject {
    func nextNumber(today: String) -> Int
    func setMode(_ mode: String?)
}

/// Build 12's PhotoNaming (DigiScope/PhotoAlbums.swift at fa70832), its store made a parameter: one lock for the mode
/// and the counter, and the counter written to UserDefaults while that lock is held.
final class OldPhotoNaming: Naming {
    private let lock = NSLock()
    private var currentMode: String? = "Single"
    private let defaults: FakeDefaults
    init(defaults: FakeDefaults) { self.defaults = defaults }
    var cameraMode: String? {
        get { lock.withLock { currentMode } }
        set { lock.withLock { currentMode = newValue } }
    }
    func nextNumber(today: String) -> Int {
        lock.lock()
        let step = PhotoNamePattern.nextNumber(stored: defaults.string(forKey: "photoNameCounter"), today: today)
        defaults.set(step.stored, forKey: "photoNameCounter")
        lock.unlock()
        return step.number
    }
    func setMode(_ mode: String?) { cameraMode = mode }
}

/// The fixed code: DigiScope/PhotoNameCounter.swift, wired the way PhotoNaming wires it.
final class NewPhotoNaming: Naming {
    let counter: PhotoNameCounter
    let mode: PhotoNameMode
    init(defaults: FakeDefaults) {
        counter = PhotoNameCounter(read: { defaults.string(forKey: "photoNameCounter") },
                                   write: { defaults.set($0, forKey: "photoNameCounter") }, warn: { _ in })
        mode = PhotoNameMode("Single", warn: { _ in })
    }
    func nextNumber(today: String) -> Int { counter.next(today: today) }
    func setMode(_ m: String?) { mode.value = m }
}

/// Stand-in for SwiftUI's update lock plus its UserDefaults observer: every change to `defaults` (posted on the writing
/// thread) makes the observer take the lock, as SwiftUI's @AppStorage observer did in the build 12 stack.
final class FakeSwiftUI {
    let lock = NSLock()
    let inObserver = DispatchSemaphore(value: 0)
    var token: NSObjectProtocol?
    init(observing defaults: FakeDefaults) {
        token = NotificationCenter.default.addObserver(forName: FakeDefaults.changed, object: defaults,
                                                       queue: nil) { [lock, inObserver] _ in
            inObserver.signal()
            lock.lock()
            lock.unlock()
        }
    }
}

/// The freeze on purpose: "main" holds SwiftUI's lock, the save takes a name (its store write reaches the observer,
/// which waits for SwiftUI's lock), then "main" sets the mode. True when both threads finished within `limit`.
func forcedFreeze(_ make: (FakeDefaults) -> Naming, limit: Double = 3) -> Bool {
    let (defaults, _) = freshDefaults("forced")
    let naming = make(defaults)
    let ui = FakeSwiftUI(observing: defaults)
    let done = DispatchSemaphore(value: 0)
    Thread {
        ui.lock.lock()                                 // a mode-button tap: SwiftUI's lock held on the main thread
        Thread { _ = naming.nextNumber(today: "2027-01-01"); done.signal() }.start()   // the Burst save
        _ = ui.inObserver.wait(timeout: .now() + 2)    // the save's store write has reached SwiftUI's observer
        naming.setMode("Lucky")                        // the tap's action: CameraModel.captureMode.didSet
        ui.lock.unlock()
        done.signal()
    }.start()
    let deadline = DispatchTime.now() + limit
    let ok = done.wait(timeout: deadline) == .success && done.wait(timeout: deadline) == .success
    withExtendedLifetime(ui) {}
    return ok
}

/// Both threads free-running: the save takes `names` names while "main" sets the mode `names` times, each time inside
/// SwiftUI's lock. True when both finished within `limit`.
func freeRunning(_ make: (FakeDefaults) -> Naming, names: Int = 2000, limit: Double = 20) -> Bool {
    let (defaults, _) = freshDefaults("free")
    let naming = make(defaults)
    let ui = FakeSwiftUI(observing: defaults)
    let done = DispatchSemaphore(value: 0)
    Thread { for _ in 0..<names { _ = naming.nextNumber(today: "2027-01-01") }; done.signal() }.start()
    Thread {
        for i in 0..<names { ui.lock.lock(); naming.setMode(i % 2 == 0 ? "Burst" : "Single"); ui.lock.unlock() }
        done.signal()
    }.start()
    let deadline = DispatchTime.now() + limit
    let ok = done.wait(timeout: deadline) == .success && done.wait(timeout: deadline) == .success
    withExtendedLifetime(ui) {}
    return ok
}

// MARK: - Freeze

check("harness catches the build 12 freeze (old code deadlocks, caught by the 3 s limit)",
      !forcedFreeze { OldPhotoNaming(defaults: $0) }, "the old code finished: the harness cannot see the freeze")
check("fixed code: no freeze when the mode is set during a save's counter write", forcedFreeze { NewPhotoNaming(defaults: $0) },
      "deadlocked (both threads still blocked after 3 s)")
check("fixed code: 2000 names and 2000 mode sets free-running finish in time", freeRunning { NewPhotoNaming(defaults: $0) },
      "did not finish within 20 s")

// MARK: - Numbers

do {
    let (defaults, _) = freshDefaults("numbers")
    defaults.set("2027-01-01 41", forKey: "photoNameCounter")
    var reads = 0
    let counter = PhotoNameCounter(read: { reads += 1; return defaults.string(forKey: "photoNameCounter") },
                                   write: { defaults.set($0, forKey: "photoNameCounter") }, warn: { _ in })
    let a = counter.next(today: "2027-01-01"), b = counter.next(today: "2027-01-01")
    counter.flush()
    check("counter: continues from the stored value", a == 42 && b == 43, "got \(a), \(b)")
    check("counter: store read once", reads == 1, "read \(reads) times")
    check("counter: newest value stored after the lock", defaults.string(forKey: "photoNameCounter") == "2027-01-01 43",
          defaults.string(forKey: "photoNameCounter") ?? "nil")
    let c = counter.next(today: "2027-01-02")
    counter.flush()
    check("counter: a new day starts at 1", c == 1 && defaults.string(forKey: "photoNameCounter") == "2027-01-02 1",
          "got \(c), stored \(defaults.string(forKey: "photoNameCounter") ?? "nil")")
}
do {
    let (defaults, _) = freshDefaults("threads")
    let counter = PhotoNameCounter(read: { defaults.string(forKey: "photoNameCounter") },
                                   write: { defaults.set($0, forKey: "photoNameCounter") }, warn: { _ in })
    let lock = NSLock()
    var numbers: [Int] = []
    DispatchQueue.concurrentPerform(iterations: 8) { _ in
        for _ in 0..<250 { let n = counter.next(today: "2027-01-01"); lock.withLock { numbers.append(n) } }
    }
    counter.flush()
    check("counter: 8 threads, 2000 different numbers 1…2000", Set(numbers) == Set(1...2000) && numbers.count == 2000,
          "\(Set(numbers).count) different of \(numbers.count)")
    check("counter: the newest number is the one stored", defaults.string(forKey: "photoNameCounter") == "2027-01-01 2000",
          defaults.string(forKey: "photoNameCounter") ?? "nil")
}
do {
    var writes = 0
    let counter = PhotoNameCounter(read: { nil }, write: nil, warn: { _ in })
    _ = counter.next(today: "2027-01-01"); let n = counter.next(today: "2027-01-01")
    counter.flush()
    check("test counter: counts in memory, writes nothing", n == 2 && writes == 0, "got \(n), \(writes) writes")
    writes += 0
}

// MARK: - [LOCK_HELD_TOO_LONG]

do {
    let lock = NSLock()
    let linesLock = NSLock()
    var lines: [String] = []
    let held = DispatchSemaphore(value: 0)
    Thread { lock.lock(); held.signal(); Thread.sleep(forTimeInterval: 0.3); lock.unlock() }.start()
    held.wait()
    let waited = PhotoNameLock.take(lock, what: "name counter", warn: { l in linesLock.withLock { lines.append(l) } })
    lock.unlock()
    PhotoNameLock.report(waited, what: "name counter", warn: { l in linesLock.withLock { lines.append(l) } })
    check("slow wait: said while still waiting, then the full wait", lines.count == 2
          && lines[0].hasPrefix("[LOCK_HELD_TOO_LONG] photo names: the name counter lock still waiting after")
          && lines[1].hasPrefix("[LOCK_HELD_TOO_LONG] photo names: the name counter lock waited")
          && (waited ?? 0) >= 250, "\(lines), waited \(waited.map(String.init) ?? "nil")")
    var quiet: [String] = []
    let free = NSLock()
    let none = PhotoNameLock.take(free, what: "camera mode", warn: { quiet.append($0) })
    free.unlock()
    check("fast take: no line", none == nil && quiet.isEmpty, "\(quiet)")
    check("line text", PhotoNameLock.line(what: "camera mode", waitedMs: 240, stillWaiting: false, mainThread: true)
          == "[LOCK_HELD_TOO_LONG] photo names: the camera mode lock waited 240 ms (main thread)")
}

// MARK: - Source scan

struct Hit: CustomStringConvertible {
    let file: String, line: Int, token: String, lock: String
    var description: String { "\(file):\(line) \(token) inside \(lock)'s lock" }
}

/// Blanks comments and string literal contents (keeps the quotes), so braces and words inside them do not count.
func codeOnly(_ text: String) -> [String] {
    var out: [String] = []
    var inBlock = false, inMulti = false
    for raw in text.components(separatedBy: "\n") {
        var line = ""
        var inString = false
        let chars = Array(raw)
        var i = 0
        while i < chars.count {
            let c = chars[i], n = i + 1 < chars.count ? chars[i + 1] : " "
            if inBlock { if c == "*" && n == "/" { inBlock = false; i += 2; line += "  "; continue }; line += " "; i += 1; continue }
            if inMulti {
                if c == "\"" && n == "\"" && i + 2 < chars.count && chars[i + 2] == "\"" { inMulti = false; line += "\"\"\""; i += 3; continue }
                line += " "; i += 1; continue
            }
            if inString {
                if c == "\\" { line += "  "; i += 2; continue }
                if c == "\"" { inString = false; line += "\"" } else { line += " " }
                i += 1; continue
            }
            if c == "/" && n == "/" { break }
            if c == "/" && n == "*" { inBlock = true; i += 2; line += "  "; continue }
            if c == "\"" {
                if n == "\"" && i + 2 < chars.count && chars[i + 2] == "\"" { inMulti = true; line += "\"\"\""; i += 3; continue }
                inString = true; line += "\""; i += 1; continue
            }
            line.append(c); i += 1
        }
        out.append(line)
    }
    return out
}

let generalTokens = ["UserDefaults", "NotificationCenter", ".post(", "objectWillChange", "DispatchQueue.main.sync",
                     "MainActor.run", "MainActor.assumeIsolated"]

func matches(_ pattern: String, _ s: String) -> [(range: Range<String.Index>, name: String)] {
    let re = try! NSRegularExpression(pattern: pattern)
    return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m in
        guard let r = Range(m.range, in: s), let g = Range(m.range(at: 1), in: s) else { return nil }
        return (r, String(s[g]))
    }
}

/// Lock regions: `x.lock()` … `x.unlock()` (or to the end of the enclosing scope, `defer` included), `x.withLock { … }`,
/// and `PhotoNameLock.take(x, …)` … `x.unlock()`. Reports each token inside one.
func scan(_ text: String, file: String, tokens: [String]) -> [Hit] {
    enum Kind { case explicit, block }
    struct Region { let lock: String; let kind: Kind; let depth: Int; var opened: Bool }
    var hits: [Hit] = []
    var regions: [Region] = []
    var depth = 0
    for (index, line) in codeOnly(text).enumerated() {
        var events: [(String.Index, Int, String)] = []   // 0 start explicit, 1 start block, 2 end explicit
        for m in matches(#"(\w+)\.lock\(\)"#, line) { events.append((m.range.lowerBound, 0, m.name)) }
        for m in matches(#"PhotoNameLock\.take\((\w+)"#, line) { events.append((m.range.lowerBound, 0, m.name)) }
        for m in matches(#"(\w+)\.withLock\b"#, line) { events.append((m.range.lowerBound, 1, m.name)) }
        for m in matches(#"(\w+)\.unlock\(\)"#, line) { events.append((m.range.lowerBound, 2, m.name)) }
        var tokenAt: [(String.Index, String)] = []
        for t in tokens {
            var from = line.startIndex
            while let r = line.range(of: t, range: from..<line.endIndex) { tokenAt.append((r.lowerBound, t)); from = r.upperBound }
        }
        var i = line.startIndex
        while i < line.endIndex {
            for e in events where e.0 == i {
                switch e.1 {
                case 0: regions.append(Region(lock: e.2, kind: .explicit, depth: depth, opened: true))
                case 1: regions.append(Region(lock: e.2, kind: .block, depth: depth, opened: false))
                default:
                    // An unlock inside `defer { … }` ends nothing here: the region runs to the end of its scope.
                    let before = line[line.startIndex..<i]
                    if !before.contains("defer"), let k = regions.lastIndex(where: { $0.lock == e.2 && $0.kind == .explicit }) {
                        regions.remove(at: k)
                    }
                }
            }
            for t in tokenAt where t.0 == i {
                if let r = regions.last(where: { $0.opened }) { hits.append(Hit(file: file, line: index + 1, token: t.1, lock: r.lock)) }
            }
            let c = line[i]
            if c == "{" {
                if let k = regions.lastIndex(where: { $0.kind == .block && !$0.opened && $0.depth == depth }) { regions[k].opened = true }
                depth += 1
            } else if c == "}" {
                depth -= 1
                regions.removeAll { ($0.kind == .block && $0.opened && depth <= $0.depth) || ($0.kind == .explicit && depth < $0.depth) }
            }
            i = line.index(after: i)
        }
    }
    return hits
}

let strictTokens = generalTokens + ["write(", "warn(", "read(", "CaptureDiagnostics.mark"]

let oldNaming = #"""
enum PhotoNaming {
    private static let counterKey = "photoNameCounter"
    private static let lock = NSLock()
    static var cameraMode: String? {
        get { lock.withLock { currentMode } }
        set { lock.withLock { currentMode = newValue } }
    }
    static func next(mode: String?, date: Date = Date(), settings: TransferSettings = TransferSettings.load()) -> String {
        lock.lock()
        let today = PhotoNamePattern.day(date)
        let step: (number: Int, stored: String)
        if isTest {
            step = PhotoNamePattern.nextNumber(stored: testCounter, today: today)
            testCounter = step.stored
        } else {
            step = PhotoNamePattern.nextNumber(stored: UserDefaults.standard.string(forKey: counterKey), today: today)
            UserDefaults.standard.set(step.stored, forKey: counterKey)
        }
        lock.unlock()
        let name = PhotoNamePattern.name(date: date, session: settings.sessionName, mode: mode, number: step.number, test: isTest)
        CaptureDiagnostics.mark("photo name: \(PhotoNamePattern.logText(name, session: settings.sessionName))")
        return name
    }
}
"""#
let oldHits = scan(oldNaming, file: "old PhotoNaming", tokens: strictTokens)
check("scan self-check: flags the build 12 PhotoNaming (UserDefaults read and write inside the lock)",
      oldHits.count == 2 && oldHits.allSatisfy { $0.token == "UserDefaults" }, "\(oldHits)")
let fixedSample = #"""
    func next(today: String) -> Int {
        let needsLoad = lock.withLock { !loaded }
        let initial = needsLoad ? read() : nil
        let waited = PhotoNameLock.take(lock, what: "name counter", warn: warn)
        stored = initial
        lock.unlock()
        PhotoNameLock.report(waited, what: "name counter", warn: warn)
        queue.async { [self] in
            let newest = lock.withLock { stored }
            if let newest { write(newest) }
        }
        lock.lock(); defer { lock.unlock() }
        let x = "} UserDefaults {"
        return 1
    }
    func after() { UserDefaults.standard.set(1, forKey: "k") }
"""#
let fixedHits = scan(fixedSample, file: "fixed sample", tokens: strictTokens)
check("scan self-check: passes the fixed pattern (store, warning and log calls outside the lock; strings ignored)",
      fixedHits.isEmpty, "\(fixedHits)")
let deferSample = "func f() {\n    lock.lock(); defer { lock.unlock() }\n    UserDefaults.standard.set(1, forKey: \"k\")\n}\n"
check("scan self-check: a deferred unlock keeps the region to the end of the scope",
      scan(deferSample, file: "defer sample", tokens: generalTokens).count == 1)

let args = CommandLine.arguments
if args.count > 1 {
    let root = URL(fileURLWithPath: args[1])
    var files: [URL] = []
    if let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
        for case let u as URL in e where u.pathExtension == "swift" { files.append(u) }
    }
    if args.contains("--save-path-only") {
        let savePath: Set<String> = ["PhotoAlbums.swift", "PhotoNameCounter.swift", "SetupRecording.swift", "PhotoCapture.swift",
                                     "CameraModel.swift", "ModeFlipProbe.swift"]
        files = files.filter { savePath.contains($0.lastPathComponent) }
        check("save-path scan: all 6 files found", files.count == savePath.count, "found \(files.map(\.lastPathComponent))")
    }
    var all: [Hit] = []
    for u in files.sorted(by: { $0.path < $1.path }) {
        guard let text = try? String(contentsOf: u, encoding: .utf8) else { continue }
        let name = u.lastPathComponent
        let strict = name == "PhotoNameCounter.swift" || name == "PhotoAlbums.swift"
        all += scan(text, file: u.path.replacingOccurrences(of: root.path + "/", with: ""), tokens: strict ? strictTokens : generalTokens)
    }
    check("source scan: \(files.count) app files, no UserDefaults/NotificationCenter/main hop inside a lock", all.isEmpty,
          all.map(\.description).joined(separator: "; "))
    let albums = (try? String(contentsOf: root.appendingPathComponent("PhotoAlbums.swift"), encoding: .utf8)) ?? ""
    if let start = albums.range(of: "enum PhotoNaming {"), let end = albums.range(of: "\nenum PhotoAlbums", range: start.upperBound..<albums.endIndex) {
        let body = String(albums[start.lowerBound..<end.lowerBound])
        check("PhotoNaming has no lock of its own (counter and mode in PhotoNameCounter.swift)",
              !body.contains("NSLock") && body.contains("PhotoNameCounter(") && body.contains("PhotoNameMode("))
    } else {
        check("PhotoNaming found in PhotoAlbums.swift", false, "enum PhotoNaming not found")
    }
} else {
    check("DigiScope folder given for the source scan", false, "usage: PhotoNamingLockCheck <DigiScope folder>")
}

print(failures == 0 ? "PhotoNamingLockCheck: all passed" : "PhotoNamingLockCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
