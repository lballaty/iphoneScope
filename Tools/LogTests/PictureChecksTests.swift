//
// File: Tools/LogTests/PictureChecksTests.swift
// Description: Mac test of the live-picture checks (DigiScope/PictureChecks.swift, compiled with this file by
//              run.sh): very dark picture (2 s, hysteresis, named cause), slow live picture (below 5 fps for 2 s),
//              long shutter (1/4 s or longer), the lens moving while focus is locked (and not when the app asked),
//              and the brightness sampling. The cases reproduce the night of 2026-12-11 (EV −3 with exposure
//              locked; a 1 s shutter; focus locked while the operator saw it "keep trying"). PASS/FAIL per case.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-logging, 2026-12-11-worker-logging-01)
// Created: 2026-12-11
//

import Foundation

@main
struct PictureChecksTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    static func main() {
        // Very dark picture.
        var dark = DarkPictureWatch()
        var changes: [(Double, Bool)] = []
        for i in 0...10 {  // 0.03 brightness, every 0.5 s for 5 s
            let t = Double(i) * 0.5
            if let c = dark.update(mean: 0.03, at: t) { changes.append((t, c)) }
        }
        check("dark after 2 s, once", changes.count == 1 && changes[0].1 && changes[0].0 == 2.0, "\(changes)")
        var flicker = DarkPictureWatch()
        var flickered = false
        for i in 0...20 {  // dark and bright alternating: never 2 s dark in a row
            if flicker.update(mean: i % 3 == 2 ? 0.5 : 0.03, at: Double(i) * 0.5) != nil { flickered = true }
        }
        check("brief dark moments do not trigger", !flickered)
        var cleared: Bool?
        for i in 0...4 {
            if let c = dark.update(mean: 0.08, at: 6 + Double(i) * 0.5) { cleared = c }  // between thresholds: stays dark
        }
        check("hysteresis: 8 % keeps it dark", cleared == nil && dark.isDark)
        for i in 0...4 {
            if let c = dark.update(mean: 0.2, at: 9 + Double(i) * 0.5) { cleared = c }
        }
        check("clears after 1 s above 10 %", cleared == false && !dark.isDark)

        // Cause in the user's words.
        let night = PictureChecks.darkCause(bias: -3, exposureLocked: true, manual: false, duration: 1.0 / 60, iso: 200)
        check("cause: EV −3, exposure locked", night == ["EV −3.0", "exposure locked"], "\(night)")
        let manual = PictureChecks.darkCause(bias: 0, exposureLocked: false, manual: true, duration: 1.0 / 1000, iso: 50)
        check("cause: manual shutter and ISO", manual == ["manual 1/1000 s ISO 50"], "\(manual)")
        check("no cause at auto, EV 0", PictureChecks.darkCause(bias: 0, exposureLocked: false, manual: false, duration: 0.1, iso: 2000).isEmpty)

        // Slow live picture.
        var rate = FrameRateWatch()
        var slowAt: Double?
        var t = 0.0
        while t < 6 {  // 1 frame a second (1 s shutter)
            if let r = rate.frame(at: t), r.changed == true { slowAt = t }
            t += 1
        }
        check("slow after 2 s at 1 fps", slowAt != nil && slowAt! <= 4 && rate.isSlow, "slow at \(String(describing: slowAt))")
        var back: Bool?
        t = 6
        while t < 8 {  // 30 fps again
            if let r = rate.frame(at: t), let c = r.changed { back = c }
            t += 1.0 / 30
        }
        check("back to normal at 30 fps", back == false && !rate.isSlow && rate.lastRate > 25, "rate \(rate.lastRate)")
        var fast = FrameRateWatch()
        var everSlow = false
        t = 0
        while t < 5 {
            if let r = fast.frame(at: t), r.changed == true { everSlow = true }
            t += 1.0 / 30
        }
        check("30 fps is never slow", !everSlow)

        // Long shutter.
        check("1 s is long", LongShutter.isLong(1))
        check("1/4 s is long", LongShutter.isLong(0.25))
        check("1/5 s is not", !LongShutter.isLong(0.2))
        check("shutter text 1/331 s", PictureChecks.shutterText(1.0 / 331) == "1/331 s", PictureChecks.shutterText(1.0 / 331))
        check("shutter text 1 s", PictureChecks.shutterText(1) == "1 s")

        // Lens moving while focus is locked.
        var lens = LensLockWatch()
        lens.locked(at: 1.0)
        check("tiny drift ignored", lens.moved(to: 0.995, locked: true, at: 10) == nil)
        let moved = lens.moved(to: 0.8, locked: true, at: 11)
        check("move while locked reported", moved?.old == 1.0 && moved?.new == 0.8, "\(String(describing: moved))")
        lens.requested(at: 20)
        check("move the app asked for is not reported", lens.moved(to: 0.3, locked: true, at: 20.5) == nil)
        check("a later move from there is reported", lens.moved(to: 0.6, locked: true, at: 25)?.old == 0.3)
        lens.unlocked()
        check("moves while not locked are not reported", lens.moved(to: 0.1, locked: false, at: 30) == nil)

        // Brightness sampling: a 64 × 48 frame, half black and half white, full range.
        var pixels = [UInt8](repeating: 0, count: 64 * 48)
        for y in 0..<48 { for x in 32..<64 { pixels[y * 64 + x] = 255 } }
        let half = pixels.withUnsafeBytes { PictureChecks.meanLuma(base: $0.baseAddress!, width: 64, height: 48, bytesPerRow: 64) }
        check("mean of half black, half white is 0.5", half.map { abs($0 - 0.5) < 0.01 } ?? false, "\(String(describing: half))")
        let videoBlack = [UInt8](repeating: 16, count: 64 * 48).withUnsafeBytes {
            PictureChecks.meanLuma(base: $0.baseAddress!, width: 64, height: 48, bytesPerRow: 64, fullRange: false)
        }
        check("video-range black is 0", videoBlack == 0, "\(String(describing: videoBlack))")

        // Low-light warning (worker-steady ef9f8e4): the dusk case, a daylight manual exposure ~7 stops below the meter.
        var meter = MeterWatch()
        let m0 = meter.update(fixed: true, offset: -7.2, at: 100)
        check("meter: far below starts (logged), no warning yet", m0.started && m0.warnStops == nil, "\(m0)")
        let m1 = meter.update(fixed: true, offset: -7.2, at: 101)
        check("meter: still under 2 s, no warning", m1.warnStops == nil && !m1.started)
        let m2 = meter.update(fixed: true, offset: -7.2, at: 102)
        check("meter: warns after 2 s with 7 stops", m2.warnStops == 7, "\(m2)")
        let m3 = meter.update(fixed: true, offset: -2.5, at: 103)
        check("meter: hysteresis, −2.5 EV keeps it (no clear)", !m3.cleared && meter.farSince != nil)
        let m4 = meter.update(fixed: true, offset: -1.0, at: 104)
        check("meter: clears above −2 EV", m4.cleared && meter.farSince == nil)
        _ = meter.update(fixed: true, offset: -5, at: 105)
        let m5 = meter.update(fixed: false, offset: -5, at: 106)
        check("meter: auto exposure clears it", m5.cleared)
        var autoMeter = MeterWatch()
        check("meter: never in auto", autoMeter.update(fixed: false, offset: -9, at: 0) == MeterWatch.Change())
        var nan = MeterWatch()
        check("meter: an unusable offset never warns", nan.update(fixed: true, offset: .nan, at: 0) == MeterWatch.Change())
        check("meter self-check: 7 stops dark yet 40 % bright contradicts", MeterWatch.contradicts(stops: 7, brightness: 0.4))
        check("meter self-check: 7 stops dark and 2 % bright agrees", !MeterWatch.contradicts(stops: 7, brightness: 0.02))

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
