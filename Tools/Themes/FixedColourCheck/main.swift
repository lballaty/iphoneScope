//
// File: Tools/Themes/FixedColourCheck/main.swift
// Description: Mac check that every screen takes its colours from the theme (Design/Themes.md): scans DigiScope/**/*.swift
//              for fixed colours used for text, panels, chips, overlays and warnings (Color.white, .black, Color(white:),
//              Color(red:…), Color(.systemGray3), UIColor.black, Color.accentColor, .secondary/.primary, system
//              materials and .bar) and fails on any that is not in the allowlist below, each allowlisted use with its
//              reason. The screens use the theme's roles instead (`.themeText`, `.themeDim`, `.themePanel`, `.themeOn`,
//              `.themeInk(on:)`, `.themeChip`, … in DigiScope/ThemeStore.swift). An allowlist entry that no longer
//              matches anything also fails, so the list cannot go stale. Before scanning it checks itself: known fixed
//              colours must be found and look-alikes (a warning level `.red`, theme roles, comments) must not.
//              Build and run: xcrun swiftc -o /tmp/FixedColourCheck Tools/Themes/FixedColourCheck/main.swift &&
//              /tmp/FixedColourCheck DigiScope   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, themes-everywhere)
// Created: 2026-12-25
//

import Foundation

/// A genuine exception: the file (path below DigiScope/), a piece of the line that identifies it, and why it stays.
struct Allowed {
    let file: String
    let snippet: String
    let reason: String
}

let allowlist: [Allowed] = [
    Allowed(file: "ThemeStore.swift", snippet: "Color(red: c.r, green: c.g, blue: c.b)",
            reason: "the theme's own colour turned into a SwiftUI Color (every role goes through here)"),
    Allowed(file: "ThemeStore.swift", snippet: "UIColor(red: c.r, green: c.g, blue: c.b, alpha: 1)",
            reason: "the theme's own colour turned into a UIKit colour (the Action tint for UIKit)"),
    Allowed(file: "Overlays.swift", snippet: "static let red = Color(red: 1, green: 0, blue: 0)",
            reason: "the night filter itself: pure red multiplied over everything, the same in every theme"),
    Allowed(file: "Overlays.swift", snippet: "static let dim = Color(red: 0, green: 0, blue: 0).opacity(0.35)",
            reason: "the night filter's darkening, for dark-adapted eyes; part of the filter, not a theme colour"),
    Allowed(file: "Overlays.swift", snippet: "static let controlTint = Color(red: 1, green: 1, blue: 1)",
            reason: "controls under the night filter: white comes out as clear red (the system blue came out black)"),
    Allowed(file: "Overlays.swift", snippet: "        Color.black",
            reason: "Screen off (ScreenOffOverlay): pure black at the lowest brightness to save battery, whatever the theme"),
    Allowed(file: "Overlays.swift", snippet: ".foregroundStyle(.white.opacity(0.35))",
            reason: "the faint 'Tap to show' hint on the screen-off black: deliberately dim on pure black"),
    Allowed(file: "CameraScreen.swift", snippet: "                        Color.black",
            reason: "in place of the live picture while the screen is off (nobody sees it; black saves battery)"),
    Allowed(file: "RemoteScreen.swift", snippet: "UIColor.black.setFill()",
            reason: "the diagnostics sample picture (stands in for a camera frame; a picture, not the screen)"),
    Allowed(file: "RemoteScreen.swift", snippet: "UIColor(red: 0.35, green: 0.55, blue: 0.35, alpha: 1).setFill()",
            reason: "the diagnostics sample picture (stands in for a camera frame; a picture, not the screen)"),
    Allowed(file: "RemoteScreen.swift", snippet: "UIColor(red: 0.8, green: 0.4, blue: 0.25, alpha: 1).setFill()",
            reason: "the diagnostics sample picture (stands in for a camera frame; a picture, not the screen)"),
    Allowed(file: "ContentView.swift", snippet: ".border(Color.red.opacity(0.6))",
            reason: "UI-test frame only (-uiTestFrame): marks the simulated screen size, never shown to users"),
    Allowed(file: "Review/ReviewEntry.swift", snippet: ".border(Color.red.opacity(0.6))",
            reason: "UI-test frame only (review test frame): marks the simulated screen size, never shown to users"),
]

// What counts as a fixed colour.
let colourNames = "white|black|gray|grey|yellow|orange|red|green|blue|cyan|mint|pink|purple|indigo|teal|brown|primary|secondary"
let patterns: [(String, NSRegularExpression)] = [
    ("Color.<named>", #"\bColor\.(\#(colourNames)|accentColor)\b"#),
    ("Color(white:/red:/hue:/.system…)", #"\bColor\((white|red|hue|uiColor)\s*:|\bColor\(\."#),
    ("UIColor.<named>", #"\bUIColor\.(\#(colourNames)|system\w+|label|secondaryLabel|tertiaryLabel)\b"#),
    ("UIColor(white:/red:/hue:)", #"\bUIColor\((white|red|hue)\s*:"#),
    ("a system material", #"\.(ultraThin|thin|regular|thick|ultraThick)Material\b|\.background\(\.bar\b"#),
].map { ($0.0, try! NSRegularExpression(pattern: $0.1)) }
/// `.white`, `.secondary`, … written without `Color.`: only where a colour is being set on the same line (a warning
/// level `.red` or an enum case is not a colour).
let styleCall = try! NSRegularExpression(pattern: #"\b(foregroundStyle|foregroundColor|background|fill|stroke|strokeBorder|tint|border|shadow|nightAwareTint|listRowBackground)\("#)
let implicitColour = try! NSRegularExpression(pattern: #"[(,?:]\s*\.(\#(colourNames))\b"#)

func code(of line: String) -> String {
    // Drop a // comment (not the "//" in a URL).
    var s = line
    if let r = s.range(of: #"(?<!:)//"#, options: .regularExpression) { s = String(s[..<r.lowerBound]) }
    return s
}

func found(in line: String) -> String? {
    let c = code(of: line)
    let range = NSRange(c.startIndex..., in: c)
    for (name, re) in patterns where re.firstMatch(in: c, range: range) != nil { return name }
    if styleCall.firstMatch(in: c, range: range) != nil, implicitColour.firstMatch(in: c, range: range) != nil {
        return ".<colour> in a style"
    }
    return nil
}

var failures = 0
func fail(_ s: String) { print("FAIL \(s)"); failures += 1 }

// 1. The check checks itself: what it must find, and what it must leave alone.
let mustFind = [
    #"Text("x").foregroundStyle(.white)"#, #".background(.black.opacity(0.6), in: Capsule())"#,
    #"Circle().fill(Color.yellow)"#, #".foregroundStyle(on ? .black : .white)"#, #".stroke(Color(white: 0.5))"#,
    #"Capsule().fill(Color(.systemGray3))"#, #"UIColor.black.setFill()"#, #".tint(.gray)"#,
    #".foregroundStyle(.secondary)"#, #".background(.regularMaterial, in: Capsule())"#, #".background(.bar)"#,
    #".foregroundStyle(Color.accentColor)"#, #"let c = Color(red: 1, green: 0, blue: 0)"#,
    #".nightAwareTint(loupe ? .yellow : nil)"#, #".foregroundStyle(level == .problem ? .red : .secondary)"#,
]
let mustPass = [
    #"DeviceWarning(id: "thermal", level: .red, text: "test")"#, #".foregroundStyle(.themeText)"#,
    #".background(.themeChip, in: Capsule())"#, #".foregroundStyle(.themeInk(on: .on))"#,
    #"// was .foregroundStyle(.white)"#, #"Text("a") // Color.black once"#, #"let url = "https://example.org/x""#,
    #"CIImage(color: .black).cropped(to: canvas)"#, #".nightAwareTint(role: loupe ? .on : nil)"#,
    #"Rectangle().fill(.themeBackground.opacity(0.4))"#, #"Color.clear.frame(width: 1, height: 1)"#,
]
for s in mustFind where found(in: s) == nil { fail("self-check: not found in \(s)") }
for s in mustPass { if let what = found(in: s) { fail("self-check: wrongly found (\(what)) in \(s)") } }

// 2. The app's sources.
let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "DigiScope"
guard let walker = FileManager.default.enumerator(atPath: root) else {
    print("FAIL cannot read \(root)")
    exit(1)
}
var used = Set<Int>()
var scanned = 0, hits = 0
for case let path as String in walker where path.hasSuffix(".swift") {
    guard let text = try? String(contentsOfFile: root + "/" + path, encoding: .utf8) else {
        fail("cannot read \(root)/\(path)")
        continue
    }
    scanned += 1
    for (n, line) in text.components(separatedBy: "\n").enumerated() {
        guard let what = found(in: line) else { continue }
        hits += 1
        if let i = allowlist.firstIndex(where: { $0.file == path && line.contains($0.snippet) }) {
            used.insert(i)
            print("     allowed \(path):\(n + 1): \(allowlist[i].reason)")
        } else {
            fail("\(root)/\(path):\(n + 1): fixed colour (\(what)): \(line.trimmingCharacters(in: .whitespaces)) — use a theme role (.themeText, .themeDim, .themePanel, .themeOn, .themeInk(on:), .themeChip …; DigiScope/ThemeStore.swift), or add it to the allowlist in Tools/Themes/FixedColourCheck with the reason it must stay")
        }
    }
}
for (i, a) in allowlist.enumerated() where !used.contains(i) {
    fail("allowlist entry no longer matches anything (remove it): \(a.file): \(a.snippet)")
}
if scanned < 50 { fail("only \(scanned) Swift files under \(root): wrong folder?") }
print(failures == 0
      ? "FixedColourCheck: all passed (\(scanned) files, \(hits) fixed colours, all \(allowlist.count) allowlisted with reasons)"
      : "FixedColourCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
