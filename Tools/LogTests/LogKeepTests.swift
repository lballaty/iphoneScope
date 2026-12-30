//
// File: Tools/LogTests/LogKeepTests.swift
// Description: Mac test of the kept problem logs (feat/loglonger; operator 2026-12-30: logs around an anomaly are not
//              overwritten until sent or the user deletes them): the anomaly table (DigiScope/LogAnomaly.swift: every
//              expectation fires on its own signal and stays quiet on ordinary lines, the cooldown, flags, value /
//              count / fall / follow / collapse kinds) and the snapshots (DigiScope/KeptLogs.swift, on real files in a
//              temporary folder: a snapshot copies the previous and live parts, anomalies inside its window join
//              it, the window is capped, lines go into it only while open, rotation never touches it, at the cap no
//              new snapshot and nothing deleted, and deleting needs the user's confirmation). Compiled with
//              LogAnomaly.swift, KeptLogs.swift and LogRotation.swift by run.sh. PASS/FAIL per case; exit 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30
//

import Foundation

@main
struct LogKeepTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    static func main() {
        anomalies()
        snapshots()
        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }

    /// Feeds (time, level, event) lines; returns the ids that fired, in order.
    static func fired(_ lines: [(Double, String, String)], detector: inout AnomalyDetector) -> [String] {
        lines.flatMap { detector.observe(AnomalyLine(time: $0.0, level: $0.1, event: $0.2)).map(\.id) }
    }

    static func fired(_ lines: [(Double, String, String)]) -> [String] {
        var d = AnomalyDetector()
        return fired(lines, detector: &d)
    }

    static func anomalies() {
        // Each "line" expectation on its own signal.
        let lineCases: [(String, String, String)] = [
            ("error", "error", "link: iPhone 13 not connected – connection failed (invitation declined or timed out)"),
            ("crash", "warning", "previous session 498c9093 (1.1.0 (10)) ended UNEXPECTEDLY while on screen: crash, freeze"),
            ("metrickit", "info", "MetricKit report 2026-12-29 to 2026-12-30: 1 crashes, 0 hangs, 0 CPU exceptions, 0 disk-write exceptions"),
            ("save-failed", "error", "photo save FAILED: PHPhotosErrorDomain 3301 The operation couldn’t be completed"),
            ("thermal", "warning", "device: thermal state serious"),
            ("memory", "warning", "device: memory warning"),
            ("camera-interrupted", "warning", "camera interrupted: AVCaptureSessionInterruptionReason(rawValue: 5)"),
            ("self-check", "error", "Remote screen SELF-CHECK FAIL [REMOTE_SCREEN_REDRAWS]: drawn again 39 times a second"),
            ("user-report", "info", "diagnostics: Send diagnostics tapped (camera)"),
            ("user-report", "info", "feedback: screen shown from camera phone (camera), Mail set up"),
            ("live-picture-slow", "warning", "live picture slow: 4.0 fps for 10 s (below 15); shutter 1/60 s, thermal nominal"),
            ("location-no-fix", "info", "location for a shot: no fix good for a photo at the press (best ±400 m)"),
        ]
        for (id, level, event) in lineCases {
            let ids = fired([(0, level, event)])
            check("line: \(id) fires on its signal", ids.contains(id), "\(ids) for \(event)")
        }
        // A failed self-check is its own reason, not also "error"; error lines inside it do not double up.
        check("line: self-check is not also an error", fired([(0, "error", "link self-check FAILED: 10.7 s lost")]) == ["self-check"])

        // Ordinary lines from the 29 Dec field logs: nothing fires.
        let ordinary: [(Double, String, String)] = [
            (0, "info", "shake still -> settling, decided by sensors: sensors settling, picture none (-1.0 photo px/s at 1/1000 s)"),
            (1, "info", "picture 10 s: 98 checks (90 measured, 5 no detail, 3 jumps, 0 slow path), speed min 0.1 median 4.0 p90 9.0 max 30.0 photo px/s, shimmer median 0.10 px, fewest tiles 6, 1.80 ms per check (CPU 1.75 ms); drift not measured"),
            (2, "info", "camera interrupted: AVCaptureSessionInterruptionReason(rawValue: 1)"),
            (3, "info", "device: thermal state fair, low power mode off, free storage 22 GB"),
            (4, "info", "save done: pre-capture after 1.68 s (3 waiting)"),
            (5, "info", "live picture to the remote: 12 a second (asked 12, heat nominal, camera pressure nominal)"),
            (6, "info", "MetricKit report a to b: 0 crashes, 0 hangs, 0 CPU exceptions, 0 disk-write exceptions"),
            (7, "info", "device: battery 75%, on battery; low power mode off, thermal nominal"),
            (8, "info", "focus aid: Focus 73 · best 73 (camera phone's loupe, area 0.202,0.586, zoom 2.12)"),
            (9, "info", "link: iPad (iPad16,8) not connected – dropped (out of range)"),
            (10, "info", "diagnostics: Send diagnostics tapped again while preparing; ignored"),
            (11, "warning", "log: 1 lines dropped in one second (over 60 a second)"),
        ]
        check("ordinary lines: nothing fires", fired(ordinary).isEmpty, "\(fired(ordinary))")

        // Cooldown: a second error within 10 min is quiet, after it fires again.
        var d = AnomalyDetector()
        let errors = fired([(0, "error", "x failed"), (300, "error", "y failed"), (700, "error", "z failed")], detector: &d)
        check("cooldown: 2 of 3 errors (10 min apart)", errors == ["error", "error"], "\(errors)")

        // value + flag: the remote asks 4 a second; only with an aid on, and only after 20 s.
        let noAid = fired([(0, "info", "live picture: asking the camera phone for 4 a second (idle)"), (30, "info", "tick"), (60, "info", "tick")])
        check("remote rate low without an aid: quiet", noAid.isEmpty, "\(noAid)")
        let early = fired([(0, "info", "peaking on (remote, restored at launch)"),
                           (1, "info", "live picture: asking the camera phone for 4 a second (idle)"), (15, "info", "tick")])
        check("remote rate low with peaking, 14 s: quiet", early.isEmpty, "\(early)")
        let late = fired([(0, "info", "peaking on (remote, restored at launch)"),
                          (1, "info", "live picture: asking the camera phone for 4 a second (idle)"), (22, "info", "tick")])
        check("remote rate low with peaking, 21 s: fires", late == ["remote-rate-low-with-aid"], "\(late)")
        let back = fired([(0, "info", "loupe on (remote), area 0.5,0.5"),
                          (1, "info", "live picture: asking the camera phone for 1 a second (no touch for 2 min)"),
                          (10, "info", "live picture: asking the camera phone for 12 a second (the remote was used)"), (40, "info", "tick")])
        check("remote rate back to 12 within 20 s: quiet", back.isEmpty, "\(back)")
        let aidOff = fired([(0, "info", "loupe on (remote), area 0.5,0.5"), (1, "info", "live picture: asking the camera phone for 4 a second (idle)"),
                            (5, "info", "loupe off (remote)"), (40, "info", "tick")])
        check("aid closed before 20 s: quiet", aidOff.isEmpty, "\(aidOff)")

        // value: delivered rate under half the asked one for 30 s.
        let slow = fired([(0, "info", "live picture to the remote: 4 a second (asked 12, heat serious, camera pressure fair)"), (31, "info", "tick")])
        check("remote rate below asked for 31 s: fires", slow == ["remote-rate-below-asked"], "\(slow)")

        // value with outFor 0: a 20 s save.
        check("save slow (20 s): fires", fired([(0, "info", "save done: high-speed burst after 20.40 s (0 waiting)")]) == ["save-slow"])

        // count: 3 link drops within 10 min fire, 3 spread over 30 min do not.
        let drop = "link: iPhone 12 not connected – dropped (out of range, the other phone closed the app)"
        check("link drops 3 in 10 min: fires", fired([(0, "warning", drop), (200, "warning", drop), (400, "warning", drop)]) == ["link-drops"])
        check("link drops 3 in 30 min: quiet", fired([(0, "warning", drop), (700, "warning", drop), (1400, "warning", drop)]).isEmpty)

        // fall: the 29 Dec camera phone (75 % → 65 % in 10 min) fires; 25 % an hour does not.
        let cold = fired([(0, "info", "device: battery 75%, on battery"), (370, "info", "device: battery 70%, on battery"),
                          (612, "info", "device: battery 65%, on battery")])
        check("battery 75 → 65 % in 10 min: fires", cold == ["battery-fast"], "\(cold)")
        let normal = fired([(0, "info", "device: battery 75%, on battery"), (720, "info", "device: battery 70%, on battery"),
                            (1440, "info", "device: battery 65%, on battery"), (2160, "info", "device: battery 60%, on battery")])
        check("battery 25 % an hour: quiet", normal.isEmpty, "\(normal)")
        check("battery rings (the other phone's level): ignored",
              fired([(0, "info", "battery rings: scope 95% (state 0 s old), remote 100%"), (60, "info", "battery rings: scope 80% (state 0 s old), remote 100%")]).isEmpty)

        // follow: the lens reaches the sent position (quiet) or stays away 3 s later (fires).
        let follows = fired([(0, "info", "link sent setLensPosition(0.4)"), (0.5, "info", "remote shows focus locked at lens 0.4050 (as the camera reports it)"),
                             (4, "info", "tick")])
        check("lens follows: quiet", follows.isEmpty, "\(follows)")
        let stuck = fired([(0, "info", "link sent setLensPosition(0.4)"), (0.5, "info", "remote shows focus locked at lens 0.7490 (as the camera reports it)"),
                           (4, "info", "tick")])
        check("lens stuck 3 s after the send: fires", stuck == ["lens-not-following"], "\(stuck)")

        // value + flag: focus far from best for 2 min while the aid is on; the reading does not outlive the aid.
        let far = fired([(0, "info", "focus aid on: camera phone's loupe at 0.2,0.5"), (1, "info", "focus aid: Focus 30 · best 100 (camera phone's loupe)"),
                         (125, "info", "tick")])
        check("focus far from best 2 min with the aid on: fires", far == ["focus-far-from-best"], "\(far)")
        let closed = fired([(0, "info", "focus aid on: camera phone's loupe at 0.2,0.5"), (1, "info", "focus aid: Focus 30 · best 100 (camera phone's loupe)"),
                            (5, "info", "focus aid off (camera phone's loupe closed)"), (125, "info", "tick")])
        check("focus aid closed: quiet (29 Dec replay false alarm)", closed.isEmpty, "\(closed)")

        // collapse: detail share 0.8 for 3 min, then 0.05 for 3 min with nothing changed fires; with a zoom change between, quiet.
        func picture(_ t: Double, _ measured: Int) -> (Double, String, String) {
            (t, "info", "picture 10 s: 100 checks (\(measured) measured, \(100 - measured) no detail, 0 jumps, 0 slow path), speed min 0.0 median 1.0 p90 2.0 max 3.0 photo px/s, shimmer median 0.10 px, fewest tiles 4, 1.80 ms per check (CPU 1.75 ms); drift not measured")
        }
        let fog = (0..<18).map { picture(Double($0) * 10, 80) } + (18..<40).map { picture(Double($0) * 10, 5) }
        let fogIds = fired(fog)
        check("detail collapsed with focus unchanged: fires", fogIds == ["detail-collapsed"], "\(fogIds)")
        let zoomed = (0..<18).map { picture(Double($0) * 10, 80) } + [(175, "info", "command setZoom(2.0) (asked by remote)")]
            + (18..<40).map { picture(Double($0) * 10, 5) }
        check("detail lower after a zoom change: quiet", fired(zoomed).isEmpty, "\(fired(zoomed))")
        let wind = (0..<60).map { picture(Double($0) * 10, $0 % 3 == 0 ? 40 : 70) }
        check("detail varying in wind (40-70 %): quiet", fired(wind).isEmpty, "\(fired(wind))")

        // The table: unique ids, every one with a reason; the "picture softer" text as the operator asked.
        let ids = LogAnomaly.table.map(\.id)
        check("table: unique ids", Set(ids).count == ids.count, "\(ids)")
        check("table: every expectation has a reason", LogAnomaly.table.allSatisfy { !$0.reason.isEmpty })
        check("table: detail-collapsed reason text",
              LogAnomaly.table.first { $0.id == "detail-collapsed" }?.reason
                == "picture softer than earlier with focus unchanged: possible drops or fog on the eyepiece or phone lens")
    }

    static func snapshots() {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("logkeep-\(UUID().uuidString)")
        try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        func write(_ name: String, _ text: String) { try! Data(text.utf8).write(to: dir.appendingPathComponent(name)) }
        write("app-log.2.jsonl", "{\"seq\":1}\n")
        write("app-log.1.jsonl", "{\"seq\":2}\n")
        write("app-log.jsonl", "{\"seq\":3}\n")
        let t0 = Date(timeIntervalSince1970: 1_798_000_000)
        var k = KeptLogs(diagnostics: dir, cap: 30_000_000)

        // A snapshot copies the previous and live parts and names its first reason.
        let first = try! k.anomaly(id: "battery-fast", reason: "the battery fell", evidence: "75 % to 65 %", now: t0)
        guard case let .created(name, bytes) = first else { check("snapshot: created", false, "\(first)"); return }
        let snap = k.folder.appendingPathComponent(name)
        let files = ((try? fm.contentsOfDirectory(atPath: snap.path)) ?? []).sorted()
        check("snapshot: previous and live parts, reasons", files == ["app-log.1.jsonl", "app-log.jsonl", "reasons.txt"], "\(files)")
        check("snapshot: named by UTC time and reason", name == "20261223T042640Z-battery-fast", name)
        check("snapshot: bytes copied", bytes == 20, "\(bytes)")

        // Lines go into it while open; an anomaly inside the window joins it.
        _ = k.lineWritten(Data("{\"seq\":4}\n".utf8), now: t0.addingTimeInterval(60))
        let joined = try! k.anomaly(id: "error", reason: "an error line", evidence: "x", now: t0.addingTimeInterval(300))
        check("join: an anomaly inside the window joins", joined == .joined(name: name), "\(joined)")
        let reasons = (try? String(contentsOf: snap.appendingPathComponent("reasons.txt"), encoding: .utf8)) ?? ""
        check("join: both reasons listed", reasons.contains("battery-fast") && reasons.contains("error: an error line"), reasons)
        check("join: one snapshot only", KeptLogs.snapshots(in: dir).count == 1)
        // The window grows to 10 min after the last anomaly (300 + 600 = 900 s), at most 30 min from the start.
        check("join: still open at 850 s", k.lineWritten(Data("{\"seq\":5}\n".utf8), now: t0.addingTimeInterval(850)) == nil)
        for m in stride(from: 800.0, through: 1700, by: 300) {
            _ = try! k.anomaly(id: "error", reason: "an error line", evidence: "again", now: t0.addingTimeInterval(m))
        }
        let closed = k.lineWritten(Data("{\"seq\":6}\n".utf8), now: t0.addingTimeInterval(1801))
        check("window: closed at 30 min however many join", closed?.name == name, "\(String(describing: closed))")
        let after = (try? String(contentsOf: snap.appendingPathComponent(KeptLogs.afterFileName), encoding: .utf8)) ?? ""
        check("window: lines after the anomaly kept, none after it closed",
              after.contains("\"seq\":4") && after.contains("\"seq\":5") && !after.contains("\"seq\":6"), after)
        check("window: nothing written once closed", k.lineWritten(Data("{\"seq\":7}\n".utf8), now: t0.addingTimeInterval(1900)) == nil)

        // Rotation never touches kept/.
        try! LogRotation.rotate(dir: dir)
        try! LogRotation.rotate(dir: dir)
        try! LogRotation.rotate(dir: dir)
        check("rotation: kept snapshot untouched", fm.fileExists(atPath: snap.appendingPathComponent("app-log.jsonl").path))

        // A later anomaly makes a second snapshot.
        write("app-log.jsonl", String(repeating: "x", count: 5000))
        let second = try! k.anomaly(id: "crash", reason: "ended unexpectedly", evidence: "y", now: t0.addingTimeInterval(4000))
        if case .created = second {} else { check("second snapshot: created", false, "\(second)") }
        check("second snapshot: two kept", KeptLogs.snapshots(in: dir).count == 2)
        _ = k.lineWritten(Data(), now: t0.addingTimeInterval(4700))   // closes it

        // At the cap: no new snapshot, nothing deleted, said once.
        var capped = KeptLogs(diagnostics: dir, cap: KeptLogs.totalBytes(in: dir))
        let before = KeptLogs.snapshots(in: dir).map(\.url.lastPathComponent)
        let atCap1 = try! capped.anomaly(id: "thermal", reason: "hot", evidence: "serious", now: t0.addingTimeInterval(9000))
        let atCap2 = try! capped.anomaly(id: "memory", reason: "low memory", evidence: "warning", now: t0.addingTimeInterval(9100))
        if case let .atCap(firstTime, _) = atCap1 { check("cap: first refusal said", firstTime) } else { check("cap: refused", false, "\(atCap1)") }
        if case let .atCap(firstTime, _) = atCap2 { check("cap: said once only", !firstTime) } else { check("cap: refused again", false, "\(atCap2)") }
        check("cap: nothing old deleted", KeptLogs.snapshots(in: dir).map(\.url.lastPathComponent) == before)

        // Deleting needs the user's yes.
        let refused = capped.deleteAll(nil)
        check("delete without confirmation: nothing deleted", refused.count == 0 && KeptLogs.snapshots(in: dir).count == 2)
        let deleted = capped.deleteAll(.userSaidDelete())
        check("delete with the user's yes: all deleted", deleted.count == 2 && KeptLogs.snapshots(in: dir).isEmpty, "\(deleted)")
        check("delete: the live log is untouched", fm.fileExists(atPath: dir.appendingPathComponent("app-log.jsonl").path))
        let afterDelete = try! capped.anomaly(id: "thermal", reason: "hot", evidence: "serious", now: t0.addingTimeInterval(9200))
        if case .created = afterDelete { check("after deleting: keeping works again", true) } else { check("after deleting: keeping works again", false, "\(afterDelete)") }
    }
}
