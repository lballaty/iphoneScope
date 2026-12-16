//
// File: Tools/LogTests/TestPhotoRecordTests.swift
// Description: Mac test of the test-photo record (DigiScope/TestPhotoRecord.swift, compiled with this file by run.sh): ids are
//              added in order without duplicates or blanks, read back, partly kept, cleared, and the deletion line reads
//              "test photos deleted: N (M not found)". Lead 2026-12-12 08:59: tests remove only the photos they saved.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-12
//

import Foundation

@main
struct TestPhotoRecordTests {
    static var failures = 0
    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    static func main() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("testphotos-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        check("no record: nothing to delete", TestPhotoRecord.read(in: dir).isEmpty)
        let n1 = try! TestPhotoRecord.add(["A/L0/001", "B/L0/001"], in: dir)
        let n2 = try! TestPhotoRecord.add(["B/L0/001", "", "C/L0/001"], in: dir)
        check("added in order, no duplicates or blanks", n1 == 2 && n2 == 3
              && TestPhotoRecord.read(in: dir) == ["A/L0/001", "B/L0/001", "C/L0/001"], "\(TestPhotoRecord.read(in: dir))")
        try! TestPhotoRecord.keepOnly(["C/L0/001"], in: dir)
        check("keep only the ones left", TestPhotoRecord.read(in: dir) == ["C/L0/001"])
        try! TestPhotoRecord.keepOnly([], in: dir)
        check("cleared: record removed", TestPhotoRecord.read(in: dir).isEmpty
              && !FileManager.default.fileExists(atPath: dir.appendingPathComponent(TestPhotoRecord.fileName).path))
        check("log line", TestPhotoRecord.deletedText(deleted: 5, notFound: 1) == "test photos deleted: 5 (1 not found)")
        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
