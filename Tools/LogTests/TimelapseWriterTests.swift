//
// File: Tools/LogTests/TimelapseWriterTests.swift
// Description: Mac test of DigiScope/TimelapseWriter.swift (compiled with it by run.sh). The defect (final Build 5
//              device run 2026-12-15, C13): a Repeat timelapse logged only "timelapse could not be finished: Cannot
//              Complete Action" after 36 s, with no error domain or code to tell why. Checks: the error detail names
//              every domain and code down the underlying chain; the screen text carries none; a normal write logs
//              its stages; a failed HEVC finish is made once more with H.264 and still gives the video.
//              Prints PASS/FAIL per case; exit status 1 on any failure.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-06)
// Created: 2026-12-15
//

import AVFoundation
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct TimelapseWriterTests {
    static var failures = 0
    static let dir = FileManager.default.temporaryDirectory.appendingPathComponent("timelapse-test-\(UUID().uuidString)")

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    static func photo(_ i: Int) -> URL {
        let url = dir.appendingPathComponent("frame-\(i).jpg")
        let ctx = CGContext(data: nil, width: 320, height: 240, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(gray: 0.2 + 0.2 * CGFloat(i), alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        return url
    }

    static func main() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        // The error chain as AVFoundation reports an encoder failure.
        let underlying = NSError(domain: NSOSStatusErrorDomain, code: -12905, userInfo: nil)
        let avError = NSError(domain: AVFoundationErrorDomain, code: -11800,
                              userInfo: [NSLocalizedDescriptionKey: "Cannot Complete Action", NSUnderlyingErrorKey: underlying])
        let detail = TimelapseWriter.errorDetail(avError)
        check("error detail: text, domain and code", detail.hasPrefix("Cannot Complete Action (AVFoundationErrorDomain -11800"), detail)
        check("error detail: the underlying domain and code", detail.contains("underlying NSOSStatusErrorDomain -12905"), detail)
        check("error detail without an error says so", TimelapseWriter.errorDetail(nil) == "no error given")
        let failed = TimelapseWriter.WriterError.failed("[hvc1] after 0.10 s finishing: \(detail)")
        check("the log line carries the codes", failed.localizedDescription.contains("-11800") && failed.localizedDescription.contains("-12905"),
              failed.localizedDescription)
        check("the screen text carries none", failed.userText == "the video could not be finished" && !failed.userText.contains("-"),
              failed.userText)

        let photos = (0..<3).map(photo)
        let context = CIContext()
        var lines: [String] = []
        do {
            let r = try TimelapseWriter.write(photos: photos, fps: 15, to: dir.appendingPathComponent("a.mov"), context: context,
                                              progress: { lines.append($0) })
            check("a normal write: 3 frames", r.frames == 3, "\(r.frames)")
            check("a normal write logs frames appended and finished",
                  lines.contains { $0.contains("3 of 3 frames appended") } && lines.contains { $0.contains("finished (") }, "\(lines)")
        } catch {
            check("a normal write", false, error.localizedDescription)
        }

        lines = []
        do {
            let r = try TimelapseWriter.write(photos: photos, fps: 15, to: dir.appendingPathComponent("b.mov"), context: context,
                                              progress: { lines.append($0) }, failFirstAttemptForTest: true)
            check("a failed HEVC finish is made again with H.264", r.codec == .h264 && r.frames == 3, "\(r.codec.rawValue), \(r.frames)")
            check("the retry is logged with the first failure", lines.contains { $0.contains("making it once more with H.264") && $0.contains("[hvc1]") },
                  "\(lines)")
            check("the video exists", FileManager.default.fileExists(atPath: r.url.path))
        } catch {
            check("a failed HEVC finish is made again with H.264", false, "threw \(error.localizedDescription) (\(lines))")
        }

        print(failures == 0 ? "timelapse writer: all PASS" : "timelapse writer: \(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
