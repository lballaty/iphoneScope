//
// File: Tools/SmartSuggestions/SmartSuggestionsCheck/main.swift
// Description: Mac check of smart suggestions (DigiScope/SmartSuggestions.swift, plan E29; Design/Smart-Suggestions.md):
//              each rule triggers on its measured values and not on the near miss, the order, very shaky suppresses all,
//              the 3 s hold, the 3-minute gap, the 10-minute limit per kind, a dismissed kind quiet for the session in
//              that mode, never while shooting / mounting / unseen / starting, a chip ends on a shot, on timeout and
//              when its situation ends, turned-off kinds and their stored form, the hand-held shutter, and every chip
//              text in English and Czech fitting two lines at 13 pt in the chip's width on a 320 pt screen (texts read
//              from DigiScope/Localizable.xcstrings; each must also be used in DigiScope/SmartSuggestionsView.swift).
//              Usage: SmartSuggestionsCheck <repository root>   (run-mac-checks.sh passes it)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
// Created: 2026-12-31
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 fixes 2): each kind's device-test fake values show exactly that kind
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): No telescope seen (the watch's truth table incl. night sky, a zoomed-in
//               telescope and real no-telescope daylight; the rule's order; the chip at about 20 s; its texts)
//

import AppKit
import CoreText
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

typealias In = SuggestionInputs
func kind(_ s: In, share: Double? = 0.0, shimmer: Double? = nil, off: Set<Suggestion> = []) -> Suggestion? {
    SmartSuggestions.applicable(s, share: share, shimmer: shimmer, off: off)?.0
}
func action(_ s: In, share: Double? = 0.0, shimmer: Double? = nil) -> SuggestionAction? {
    SmartSuggestions.applicable(s, share: share, shimmer: shimmer, off: [])?.1
}
let handShare = 0.8, stillShare = 0.0

// A calm, bright, mounted Single: nothing.
let calm = In(mode: .single, exposure: 1.0 / 250, iso: 100, mean: 0.45, clipped: 0, pictureSpeed: 20, batteryUnplugged: 80)
check("calm bright mounted Single: nothing", kind(calm, share: stillShare) == nil)
check("calm bright hand-held Single: nothing", kind(calm, share: handShare) == nil)

// MARK: Low light
var dimAuto = calm; dimAuto.iso = 2000; dimAuto.exposure = 1.0 / 15; dimAuto.mean = 0.10
check("dim mounted Single → Stack", kind(dimAuto, share: stillShare) == .lowLightMounted && action(dimAuto, share: stillShare) == .stack)
var dimBurst = dimAuto; dimBurst.mode = .burst
check("dim mounted Burst → Stack", action(dimBurst, share: stillShare) == .stack)
var brightish = dimAuto; brightish.iso = 1200; brightish.exposure = 1.0 / 30; brightish.mean = 0.13
check("near miss: ISO 1200, 1/30 s, mean 0.13 is not dim", !SmartSuggestions.dim(brightish) && kind(brightish, share: stillShare) == nil)
var isoShare = brightish; isoShare.maxISO = 1400; isoShare.iso = 1150
check("ISO at 80 % of the camera's highest is dim", SmartSuggestions.dim(isoShare))
var veryDark = dimAuto; veryDark.mode = .stack; veryDark.mean = 0.05
check("very dark mounted Stack 12 → Stack 50", action(veryDark, share: stillShare) == .longStack)
var stack50 = veryDark; stack50.stackFrames = 50
check("already a long stack: nothing", kind(stack50, share: stillShare) == nil)
var darkStack = dimAuto; darkStack.mode = .stack
check("dim (not very dark) mounted Stack 12: left alone", kind(darkStack, share: stillShare) == nil)
check("dim hand-held Single at 1/15 s → ISO Auto", kind(dimAuto, share: handShare) == .lowLightHandheld
      && action(dimAuto, share: handShare) == .isoAuto)
var dimFast = dimAuto; dimFast.exposure = 1.0 / 250; dimFast.autoExposure = false; dimFast.iso = 3000
check("dim hand-held but already at a sharp shutter: no ISO Auto chip", kind(dimFast, share: handShare) != .lowLightHandheld)
var dimIsoAuto = dimAuto; dimIsoAuto.isoAuto = true; dimIsoAuto.autoExposure = false
check("ISO Auto already on: no low-light chip", kind(dimIsoAuto, share: handShare) == nil)
check("hand-held unknown (too few samples): no hand-held or mounted chip", kind(dimAuto, share: nil) == nil)
var remote = dimAuto; remote.remotePressRecent = true
check("a remote press counts as mounted", kind(remote, share: handShare) == .lowLightMounted)
check("hand-held share 60 % is hand-held, 59 % not", SmartSuggestions.handheld(share: 0.6, remotePressRecent: false)
      && !SmartSuggestions.handheld(share: 0.59, remotePressRecent: false))
check("mounted needs 80 % still", SmartSuggestions.mounted(share: 0.2, remotePressRecent: false)
      && !SmartSuggestions.mounted(share: 0.21, remotePressRecent: false))

// MARK: Hand-held shake
var lucky = calm; lucky.mode = .lucky
check("hand-held Lucky → Burst", kind(lucky, share: handShare) == .handheldShake && action(lucky, share: handShare) == .burst)
check("mounted Lucky: nothing", kind(lucky, share: stillShare) == nil)
var stackBlur = calm; stackBlur.mode = .stack; stackBlur.exposure = 1.0 / 30; stackBlur.pictureSpeed = 60
check("hand-held Stack with 2 px blur per frame → Burst", kind(stackBlur, share: handShare) == .handheldShake)
var stackSharp = stackBlur; stackSharp.pictureSpeed = 30
check("near miss: hand-held Stack with 1 px blur, 1×: left alone", kind(stackSharp, share: handShare) == nil)
var stackZoom = stackSharp; stackZoom.zoom = 4
check("hand-held Stack at 4×: Burst", kind(stackZoom, share: handShare) == .handheldShake)
var stackRing = stackSharp; stackRing.ringFound = true
check("hand-held Stack with the eyepiece ring in Scope: Burst", kind(stackRing, share: handShare) == .handheldShake)
stackRing.scope = false
check("ring in No scope is not high magnification", kind(stackRing, share: handShare) == nil)
var slowSingle = calm; slowSingle.autoExposure = false; slowSingle.exposure = 0.5; slowSingle.pictureSpeed = 10
check("hand-held slow manual Single (5 px blur) → Burst", kind(slowSingle, share: handShare) == .handheldShake)
slowSingle.pictureSpeed = 2
check("near miss: slow Single but only 1 px blur: no shake chip", kind(slowSingle, share: handShare) != .handheldShake)
var shaky = lucky; shaky.veryShaky = true
check("very shaky suppresses everything", kind(shaky, share: 1.0) == nil)

// MARK: Shimmer
var zoomed = calm; zoomed.zoom = 4
check("mounted 4× shimmer 0.6 px → Lucky", kind(zoomed, share: stillShare, shimmer: 0.6) == .shimmer
      && action(zoomed, share: stillShare, shimmer: 0.6) == .lucky)
check("near miss: shimmer 0.45 px", kind(zoomed, share: stillShare, shimmer: 0.45) == nil)
check("near miss: 2.9× zoom", kind({ var s = zoomed; s.zoom = 2.9; return s }(), share: stillShare, shimmer: 0.6) == nil)
check("hand-held: no shimmer chip", kind(zoomed, share: handShare, shimmer: 0.6) == nil)
check("Lucky not offered: no shimmer chip", kind({ var s = zoomed; s.luckyOffered = false; return s }(), share: stillShare, shimmer: 0.6) == nil)
check("already Lucky: no shimmer chip", kind({ var s = zoomed; s.mode = .lucky; return s }(), share: stillShare, shimmer: 0.6) == nil)

// MARK: Backlit
var backlit = calm; backlit.clipped = 0.05; backlit.mean = 0.25
check("hand-held backlit → Protect highlights", kind(backlit, share: handShare) == .backlit && action(backlit, share: handShare) == .protectHighlights)
check("mounted backlit Single → bracket", action(backlit, share: stillShare) == .bracket)
check("mounted backlit Stack → Protect highlights", action({ var s = backlit; s.mode = .stack; return s }(), share: stillShare) == .protectHighlights)
check("near miss: clipped 2 % exactly", kind({ var s = backlit; s.clipped = 0.02; return s }(), share: handShare) == nil)
check("near miss: average 0.36", kind({ var s = backlit; s.mean = 0.36; return s }(), share: handShare) == nil)
check("Protect highlights already on: nothing", kind({ var s = backlit; s.meteringHighlights = true; return s }(), share: handShare) == nil)
check("bracket already on: nothing", kind({ var s = backlit; s.bracketOn = true; return s }(), share: stillShare) == nil)
check("manual exposure: nothing", kind({ var s = backlit; s.autoExposure = false; return s }(), share: handShare) == nil)

// MARK: Power
var heavy = calm; heavy.mode = .stack; heavy.batteryUnplugged = 20
check("battery 20 % in Stack → power saver", kind(heavy, share: stillShare) == .power && action(heavy, share: stillShare) == .powerSaver)
check("near miss: battery 21 %", kind({ var s = heavy; s.batteryUnplugged = 21; return s }(), share: stillShare) == nil)
check("charging: nothing", kind({ var s = heavy; s.batteryUnplugged = nil; return s }(), share: stillShare) == nil)
check("Low Power Mode in Lucky → power saver", kind({ var s = calm; s.mode = .lucky; s.lowPowerMode = true; return s }(), share: stillShare) == .power)
check("hot in Video → power saver", kind({ var s = calm; s.mode = .video; s.hot = true; return s }(), share: stillShare) == .power)
check("hot in Single (not heavy): nothing", kind({ var s = calm; s.hot = true; return s }(), share: stillShare) == nil)
check("hot with a bracket (heavy): power saver", kind({ var s = calm; s.hot = true; s.bracketOn = true; return s }(), share: stillShare) == .power)
check("power saver already on: nothing", kind({ var s = heavy; s.powerSaverOn = true; return s }(), share: stillShare) == nil)

// MARK: Order and turned-off kinds
var both = lucky; both.batteryUnplugged = 10
check("power comes before hand-held shake", kind(both, share: handShare) == .power)
check("turned-off power gives way to the next", kind(both, share: handShare, off: [.power]) == .handheldShake)
var shakeAndDim = dimAuto; shakeAndDim.mode = .stack; shakeAndDim.pictureSpeed = 60
check("hand-held shake before low light", kind(shakeAndDim, share: handShare) == .handheldShake)
var dimAndBacklit = dimAuto; dimAndBacklit.clipped = 0.05
check("low light before backlit", kind(dimAndBacklit, share: stillShare) == .lowLightMounted)
check("stored form round trip", SmartSuggestions.off(from: SmartSuggestions.stored([.power, .backlit])) == [.power, .backlit]
      && SmartSuggestions.stored([.power, .backlit]) == "backlit,power")
check("unknown stored names dropped", SmartSuggestions.off(from: "shimmer,newKind,,power") == [.shimmer, .power])

// MARK: Hand-held shutter (motion metering)
check("100 px/s → 1/250 s", SmartSuggestions.handheldShutter(pictureSpeed: 100) == 1.0 / 250)
check("10 px/s → 1/30 s (the slowest offered)", SmartSuggestions.handheldShutter(pictureSpeed: 10) == 1.0 / 30)
check("2000 px/s → 1/500 s (the fastest offered)", SmartSuggestions.handheldShutter(pictureSpeed: 2000) == 1.0 / 500)
check("not measurable → 1/60 s", SmartSuggestions.handheldShutter(pictureSpeed: nil) == 1.0 / 60)
check("shutter text", SmartSuggestions.shutterText(1.0 / 125) == "1/125 s")

// MARK: Engine: hold, rate limits, exclusions, ending
func run(_ engine: inout SuggestionEngine, _ s: In, from t0: Double, to t1: Double, enabled: Bool = true,
         off: Set<Suggestion> = []) -> [SuggestionEngine.Event] {
    var out: [SuggestionEngine.Event] = []
    var t = t0
    while t <= t1 + 1e-9 { out += engine.step(now: t, s, enabled: enabled, off: off); t += SmartSuggestions.tick }
    return out
}
func shownTimes(_ e: [SuggestionEngine.Event]) -> [Double] { e.compactMap { if case .shown(let c) = $0 { c.at } else { nil } } }
func endings(_ e: [SuggestionEngine.Event]) -> [SuggestionAnswer] { e.compactMap { if case .ended(_, let a, _) = $0 { a } else { nil } } }

var still = dimAuto; still.sensorStill = true
var e = SuggestionEngine()
let first = run(&e, still, from: 0, to: 20)
// Mounted needs 8 samples (3.5 s at 2 a second), then the 3 s hold.
check("first chip after the window fills and the rule holds 3 s", shownTimes(first).first.map { $0 >= 3.5 + 3 - 1e-9 && $0 <= 7.5 } ?? false,
      "shown at \(shownTimes(first))")
check("the chip times out after 12 s", endings(first) == [.timeout], "\(endings(first))")
let after = run(&e, still, from: 20.5, to: 170)
check("no second chip within 3 minutes", shownTimes(after).isEmpty, "\(shownTimes(after))")
check("suppression logged once per reason", after.filter { if case .suppressed = $0 { true } else { false } }.count == 1)
let later = run(&e, still, from: 170.5, to: 700)
check("the same kind not again within 10 minutes", shownTimes(later).allSatisfy { $0 - (shownTimes(first).first ?? 0) >= 600 },
      "\(shownTimes(later))")

var e2 = SuggestionEngine()
let flap = (0..<60).flatMap { i -> [SuggestionEngine.Event] in
    var s = still; s.mean = i % 4 < 2 ? 0.10 : 0.40; s.iso = i % 4 < 2 ? 2000 : 100; s.exposure = i % 4 < 2 ? 1.0 / 15 : 1.0 / 250
    return e2.step(now: Double(i) * 0.5, s, enabled: true, off: [])
}
check("a situation flapping every second never shows", shownTimes(flap).isEmpty)

var e3 = SuggestionEngine()
_ = run(&e3, still, from: 0, to: 5.5)
var busy = still; busy.busy = true
let duringShot = run(&e3, busy, from: 6, to: 12)
check("never while shooting", shownTimes(duringShot).isEmpty)
var e4 = SuggestionEngine()
let shownThenShot = run(&e4, still, from: 0, to: 8) + run(&e4, busy, from: 8.5, to: 9)
check("a chip on screen goes when a shot starts", endings(shownThenShot) == [.shooting], "\(endings(shownThenShot))")
var e5 = SuggestionEngine()
var brightNow = still; brightNow.mean = 0.4; brightNow.iso = 100; brightNow.exposure = 1.0 / 250
let gone = run(&e5, still, from: 0, to: 8) + run(&e5, brightNow, from: 8.5, to: 9)
check("a chip goes when its situation ends", endings(gone) == [.gone], "\(endings(gone))")
for (label, mod) in [("mounting", { (s: inout In) in s.mounting = true }), ("unseen", { (s: inout In) in s.unseen = true })] {
    var eng = SuggestionEngine(); var s = still; mod(&s)
    check("never while \(label)", shownTimes(run(&eng, s, from: 0, to: 30)).isEmpty)
}
var e6 = SuggestionEngine(); e6.startedAt = 0
check("nothing in the first 5 s after the camera starts", shownTimes(run(&e6, still, from: 0, to: 4.5)).isEmpty)
var e6b = SuggestionEngine()
check("switched off: nothing", shownTimes(run(&e6b, still, from: 0, to: 30, enabled: false)).isEmpty)
var e6c = SuggestionEngine()
check("turned off: nothing", shownTimes(run(&e6c, still, from: 0, to: 30, off: [.lowLightMounted])).isEmpty)
var e6d = SuggestionEngine()
let offWhileShown = run(&e6d, still, from: 0, to: 8) + run(&e6d, still, from: 8.5, to: 9, enabled: false)
check("switching off ends a chip on screen", endings(offWhileShown) == [.excluded], "\(endings(offWhileShown))")

// Dismiss: quiet for the session in that mode, another mode can still show (after the gaps).
var e7 = SuggestionEngine()
let s7 = run(&e7, still, from: 0, to: 8)
let k7 = shownTimes(s7).first
check("a chip shows before dismissing", k7 != nil)
let dismissed = e7.answer(.dismiss, kind: .lowLightMounted, now: 9)
check("dismiss ends the chip", { if case .ended(_, .dismiss, _)? = dismissed { true } else { false } }())
let quietAfter = run(&e7, still, from: 9.5, to: 1300)
check("a dismissed kind stays quiet for the session in that mode", shownTimes(quietAfter).isEmpty, "\(shownTimes(quietAfter))")
var burstMode = still; burstMode.mode = .burst
let otherMode = run(&e7, burstMode, from: 1300.5, to: 1320)
check("… but shows in another mode", !shownTimes(otherMode).isEmpty)
check("a late answer for a chip no longer shown is ignored", e7.answer(.accept, kind: .power, now: 1400) == nil)

var e8 = SuggestionEngine()
let forced = e8.force(ShownSuggestion(kind: .shimmer, action: .lucky, mode: "single", at: 100, zoom: 4, battery: nil,
                                      lowPowerMode: false, hot: false, shutter: nil, ceiling: nil, detail: "forced"))
check("a forced chip is shown and counts for the rate limit", { if case .shown = forced { true } else { false } }() && e8.lastShownAt == 100)

// The device test's fake values (-diagFakeSuggestion): each kind's values make that kind's chip appear through the real
// engine, and no other (build 13 iPhone 12 run 2026-12-31 03:42: lowLightHandheld's fake at 1/15 s, 100 px/s showed the
// handheldShake chip; Android's JVM test fakeInputsTriggerTheirKind is the same check).
let liveForFake = In(mode: .video, maxISO: 5808)
for k in Suggestion.allCases {
    let s = SmartSuggestions.fakeInputs(k, real: liveForFake)
    var eng = SuggestionEngine()
    let kinds = run(&eng, s, from: 0, to: 8).compactMap { if case .shown(let c) = $0 { c.kind } else { nil } }
    check("fake \(k.rawValue) shows \(k.rawValue) only", kinds == [k], "shown \(kinds.map(\.rawValue)); \(SmartSuggestions.detail(s, share: s.sensorStill ? 0 : 1, shimmer: s.shimmer))")
    check("fake \(k.rawValue): the log's 'rules pick' names it", SmartSuggestions.fakePicks(k, real: liveForFake) == k)
}
var busyLive = liveForFake; busyLive.busy = true
var engBusy = SuggestionEngine()
check("fake values keep the live 'busy': nothing while shooting",
      shownTimes(run(&engBusy, SmartSuggestions.fakeInputs(.backlit, real: busyLive), from: 0, to: 8)).isEmpty)
let fakeLow = SmartSuggestions.fakeInputs(.lowLightHandheld, real: liveForFake)
check("fake lowLightHandheld suggests 1/250 s (0.5 px at 100 px/s)", SmartSuggestions.handheldShutter(pictureSpeed: fakeLow.pictureSpeed) == 1.0 / 250)

// MARK: No telescope (operator 2027-01-01): the watch's truth table, then the rule and the chip through the engine.
/// Steps a watch twice a second from `from` to `to` with the same values; returns the last reading.
func watch(_ w: inout NoTelescopeWatch, from: Double, to: Double, scope: Bool = true, ring: Bool = false, zoom: Double = 1,
           mean: Double? = 0.45, finder: Bool? = true) -> NoTelescopeWatch.Reading {
    var last = NoTelescopeWatch.Reading(seconds: 0, share: nil)
    var t = from
    while t <= to + 1e-9 {
        last = w.step(now: t, scope: scope, ringFound: ring, zoom: zoom, mean: mean, finderSaysNoTelescope: finder)
        t += 0.5
    }
    return last
}
var nt1 = NoTelescopeWatch()
let day = watch(&nt1, from: 0, to: 20)
check("no telescope, daylight, Scope, no ring, 1×: counts 20 s", abs(day.seconds - 20) < 0.01 && day.share == 1, "\(day)")
check("… which passes the rule's 17 s", day.seconds >= SmartSuggestions.noTelescopeHold)
var nt2 = NoTelescopeWatch()
let night = watch(&nt2, from: 0, to: 30, mean: 0.05)
check("night sky (mean 0.05 under darkMean): never counts", night.seconds == 0 && nt2.why.hasPrefix("dark"), nt2.why)
var nt3 = NoTelescopeWatch()
let zoomedScope = watch(&nt3, from: 0, to: 30, zoom: 3, finder: false)
check("telescope zoomed in (3×, finder: only an arc seen): never counts", zoomedScope.seconds == 0 && nt3.why.hasPrefix("zoom"), nt3.why)
var nt3b = NoTelescopeWatch()
let arcAt1 = watch(&nt3b, from: 0, to: 30, finder: false)
check("at 1× the finder saying 'only N° seen' (not a no-telescope reason): never passes", arcAt1.seconds == 0 && arcAt1.share == 0, "\(arcAt1)")
var nt4 = NoTelescopeWatch()
_ = watch(&nt4, from: 0, to: 5)
_ = watch(&nt4, from: 5.5, to: 6, ring: true)
let afterRing = watch(&nt4, from: 6.5, to: 40)
check("a ring seen once in this stay in Scope: never counts again", afterRing.seconds == 0 && nt4.ringSeenInScope, nt4.why)
_ = watch(&nt4, from: 40.5, to: 41, scope: false)
let backInScope = watch(&nt4, from: 41.5, to: 62)
check("… until Scope is entered again", backInScope.seconds >= SmartSuggestions.noTelescopeHold, "\(backInScope)")
var nt5 = NoTelescopeWatch()
let noScope = watch(&nt5, from: 0, to: 30, scope: false)
check("No scope: never counts", noScope.seconds == 0 && nt5.why == "not in Scope")
var nt6 = NoTelescopeWatch()
_ = watch(&nt6, from: 0, to: 15)
_ = watch(&nt6, from: 15.5, to: 15.5, mean: 0.05)
let broken = watch(&nt6, from: 16, to: 30)
check("the count starts again when a condition breaks (a dark moment)", broken.seconds < SmartSuggestions.noTelescopeHold && broken.seconds > 0, "\(broken)")
var nt7 = NoTelescopeWatch()
var t7 = 0.0
var last7 = NoTelescopeWatch.Reading(seconds: 0, share: nil)
while t7 <= 25 { last7 = nt7.step(now: t7, scope: true, ringFound: false, zoom: 1, mean: 0.45, finderSaysNoTelescope: Int(t7 * 2) % 10 != 0); t7 += 0.5 }
check("mixed finder reasons (9 in 10 say no dark surround): still counts", last7.seconds >= SmartSuggestions.noTelescopeHold, "\(last7)")
var nt8 = NoTelescopeWatch()
var t8 = 0.0
var last8 = NoTelescopeWatch.Reading(seconds: 0, share: nil)
while t8 <= 25 { last8 = nt8.step(now: t8, scope: true, ringFound: false, zoom: 1, mean: 0.45, finderSaysNoTelescope: Int(t8 * 2) % 2 == 0); t8 += 0.5 }
check("half the readings other reasons (a real circle half the time): does not pass", last8.seconds == 0, "\(last8)")
var nt9 = NoTelescopeWatch()
let noReadings = watch(&nt9, from: 0, to: 30, finder: nil)
check("no fresh finder readings: does not pass", noReadings.seconds == 0)
// The rule: applies at 17 s in Scope, before the other kinds, even while very shaky; not in No scope.
var ntIn = calm
ntIn.scope = true; ntIn.noTelescopeFor = 17; ntIn.noTelescopeShare = 1
check("rule: Scope + 17 s → noTelescope, action No scope", kind(ntIn) == .noTelescope && action(ntIn) == .noScope)
var ntShort = ntIn; ntShort.noTelescopeFor = 16.5
check("rule: 16.5 s → nothing yet", kind(ntShort) == nil)
var ntShaky = ntIn; ntShaky.veryShaky = true
check("rule: very shaky still suggests No scope (hand-held in Scope)", kind(ntShaky) == .noTelescope)
var shakyPower = ntShaky; shakyPower.mode = .stack; shakyPower.batteryUnplugged = 10; shakyPower.noTelescopeFor = 0
check("rule: very shaky still suppresses power (as before 2027-01-01)", kind(shakyPower) == nil)
var shakyBoth = shakyPower; shakyBoth.noTelescopeFor = 17
check("rule: very shaky with low battery and no telescope → No scope only", kind(shakyBoth) == .noTelescope)
var ntNoScope = ntIn; ntNoScope.scope = false
check("rule: in No scope never", kind(ntNoScope) == nil)
var ntLucky = ntIn; ntLucky.mode = .lucky
check("rule: before handheldShake (Lucky hand-held)", kind(ntLucky, share: handShare) == .noTelescope)
check("rule: turned off → the next kind", kind(ntLucky, share: handShare, off: [.noTelescope]) == .handheldShake)
var ntPower = ntIn; ntPower.mode = .stack; ntPower.batteryUnplugged = 10
check("rule: power stays first", kind(ntPower) == .power)
// Through the engine: the watch's 17 s plus the engine's 3 s hold = the chip at about 20 s from entering Scope.
var ntEngine = SuggestionEngine()
var ntWatch = NoTelescopeWatch()
var ntShownAt: Double?
var tE = 0.0
while tE <= 40, ntShownAt == nil {
    var s = calm
    s.scope = true
    let r = ntWatch.step(now: tE, scope: true, ringFound: false, zoom: 1, mean: s.mean, finderSaysNoTelescope: true)
    s.noTelescopeFor = r.seconds; s.noTelescopeShare = r.share
    for e in ntEngine.step(now: tE, s, enabled: true, off: []) { if case .shown(let c) = e, c.kind == .noTelescope { ntShownAt = tE } }
    tE += 0.5
}
check("engine: the No telescope chip appears at about 20 s (within 25 s)", (ntShownAt ?? 99) >= 19.5 && (ntShownAt ?? 99) <= 25, "\(ntShownAt ?? -1)")
let ntDetail = SmartSuggestions.detail(ntIn, share: 0, shimmer: nil)
check("detail names the no-telescope time and finder share", ntDetail.contains("no telescope 17 s") && ntDetail.contains("finder 100 %"), ntDetail)

// Detail line names the measured values.
let d = SmartSuggestions.detail(dimAuto, share: 0.2, shimmer: 0.31)
check("detail names the values", ["ISO 2000", "mean 0.100", "shutter 1/15 s auto", "shimmer 0.31 px", "hand-held 20 %"].allSatisfy { d.contains($0) }, d)

// MARK: Texts: English and Czech, two lines at 13 pt in the chip on a 320 pt screen
let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath
let view = (try? String(contentsOfFile: root + "/DigiScope/SmartSuggestionsView.swift", encoding: .utf8)) ?? ""
let catalog = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: root + "/DigiScope/Localizable.xcstrings")))) as? [String: Any]
let strings = catalog?["strings"] as? [String: Any] ?? [:]
// The chip's texts (keys as in the catalogue), with sample values for the placeholders.
let chipTexts = [
    "Battery %@: the power saver makes it last longer.",
    "The phone is hot: the power saver lets it cool.",
    "Low Power Mode is on: the power saver uses less.",
    "Hand-held: Lucky needs a steady mount. Burst keeps the sharpest.",
    "Hand-held: this will blur. Burst keeps the sharpest.",
    "Dim and hand-held: %@ with ISO Auto keeps it sharp.",
    "Dim, and the phone is still: Stack combines frames into a cleaner photo.",
    "Very dark, and the phone is still: a 50-frame stack gathers more light.",
    "The air is shimmering at %@: Lucky keeps the steadiest moments.",
    "Bright background, dark subject: Protect highlights keeps the bright parts.",
    "Bright background, dark subject: a 3-photo bracket keeps both.",
    "No telescope seen: focus is fixed at infinity.",
]
let buttons = ["Power saver", "Use Burst", "ISO Auto", "Use Stack", "Stack 50", "Use Lucky", "Protect", "Bracket",
               "Switch to No scope",
               "Don't suggest this again", "Suggestions", "Not now", "Suggestion"]
func czech(_ key: String) -> String? {
    ((((strings[key] as? [String: Any])?["localizations"] as? [String: Any])?["cs"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
}
func sample(_ s: String) -> String {
    s.replacingOccurrences(of: "%@", with: s.contains("Battery") || s.contains("Baterie") ? "15 %" : s.contains("1/") ? "1/125 s" : s.contains("ISO") ? "1/125 s" : "10.0×")
}
func lines(_ text: String, width: CGFloat, size: CGFloat = 13) -> Int {
    let font = NSFont.systemFont(ofSize: size)
    let attr = NSAttributedString(string: text, attributes: [.font: font])
    let setter = CTFramesetterCreateWithAttributedString(attr)
    let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 1000), transform: nil), nil)
    return (CTFrameGetLines(frame) as? [Any])?.count ?? 99
}
// SuggestionChipLayout: chip = picture width − 2 × 8 (at most 360), text = chip − 2 × 12 − the ⓘ (20) − 6.
let textWidth: CGFloat = 320 - 16 - 24 - 26
for key in chipTexts + buttons {
    // An interpolated text appears in the source as its parts around "\(…)".
    let used = key.components(separatedBy: "%@").allSatisfy { $0.isEmpty || view.contains($0) }
    check("text in the catalogue and used: \(key)", strings[key] != nil && used,
          "catalogue \(strings[key] != nil), used in the view \(used)")
    let cs = czech(key)
    check("Czech for: \(key)", cs != nil && !(cs!.isEmpty), "missing")
}
for key in chipTexts {
    for (lang, text) in [("en", key), ("cs", czech(key) ?? key)] {
        let n = lines(sample(text), width: textWidth)
        check("fits two lines at 320 pt (\(lang)): \(text.prefix(40))", n <= 2, "\(n) lines at \(textWidth) pt")
    }
}
// The action button and × beside it: the longest button text fits one line in the room left (chip − × 44 − gaps).
for key in buttons.prefix(9) {
    for (lang, text) in [("en", key), ("cs", czech(key) ?? key)] {
        check("button one line (\(lang)): \(text)", lines(text, width: 304 - 24 - 44 - 8 - 24, size: 15) == 1)
    }
}

// The 320 pt phone's photo is about 187 pt wide (iPhone 12 layout matrix 2027-01-01: the reason was cut after two lines
// and the button read "Switc…"). There the chip is narrow (SuggestionChipLayout.narrowBelow 276): chip 171 pt, the reason
// 171 − 24 − the × (44 + 6) = 97 pt wide in up to 7 lines, the button the chip's width (147 pt, label 123 pt, shrinking to
// 75 %).
let narrowPicture: CGFloat = 187
let narrowText: CGFloat = narrowPicture - 16 - 24 - 50
for key in chipTexts {
    for (lang, text) in [("en", key), ("cs", czech(key) ?? key)] {
        let n = lines(sample(text), width: narrowText)
        check("fits seven lines in the narrow chip (\(lang)): \(text.prefix(40))", n <= 7, "\(n) lines at \(narrowText) pt")
    }
}
for key in buttons.prefix(9) {
    for (lang, text) in [("en", key), ("cs", czech(key) ?? key)] {
        let room = (narrowPicture - 16 - 24 - 24) / 0.75
        check("button one line in the narrow chip (\(lang)): \(text)", lines(text, width: room, size: 15) == 1, "\(room) pt at 15 pt")
    }
}
// The out-of-focus warning (FocusWarningView.swift) on the same photo: plate 171 pt, text 171 − 20 − the icon (about 26)
// − 8 = 117 pt; the title (title3, 20 pt heavy) one line shrinking to 70 %, the second line (footnote, 13 pt) in 3 lines.
let plateText: CGFloat = narrowPicture - 16 - 20 - 26 - 8
func heavyLines(_ text: String, width: CGFloat, size: CGFloat) -> Int {
    let attr = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .heavy)])
    let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(attr), CFRange(location: 0, length: 0),
                                         CGPath(rect: CGRect(x: 0, y: 0, width: width, height: 1000), transform: nil), nil)
    return (CTFrameGetLines(frame) as? [Any])?.count ?? 99
}
for key in ["Out of focus"] {
    for (lang, text) in [("en", key), ("cs", czech(key) ?? key)] {
        check("warning title one line at 70 % (\(lang)): \(text)", heavyLines(text, width: plateText / 0.7, size: 20) == 1)
    }
}
for key in ["Focus fixed at infinity (Scope)", "Focus locked"] {
    for (lang, text) in [("en", key), ("cs", czech(key) ?? key)] {
        let n = lines(text, width: plateText)
        check("warning second line within 3 lines (\(lang)): \(text)", n <= 3, "\(n) lines at \(plateText) pt")
    }
}

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
