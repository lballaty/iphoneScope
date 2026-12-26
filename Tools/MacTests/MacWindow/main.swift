// File: Tools/MacTests/MacWindow/main.swift
// Description: Test helper for the Mac app's window (Mac remote tests and layout screenshots): finds justScope's main
//              window (owner "DigiScope" or "justScope") and prints its id and frame; takes a screenshot of only that
//              window; clicks, double-clicks or drags at a point given in window points; presses a key (with
//              modifiers). Clicks and keys need Accessibility permission for the program that runs this (the
//              terminal); without it macOS drops them silently, so every action prints what it posted.
//              Build: xcrun swiftc -O -o /tmp/macwindow Tools/MacTests/MacWindow/main.swift
//              Use:   macwindow info | shot <file.png> | click X Y | doubleclick X Y | drag X1 Y1 X2 Y2 |
//                     key space|escape|left|right|l|1|2 [cmd] [shift] | front
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote)
// Created: 2026-12-26

import AppKit
import CoreGraphics
import Foundation

struct Win { let id: CGWindowID; let pid: pid_t; let frame: CGRect; let title: String }

func mainWindow() -> Win? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    var best: Win?
    for w in list {
        let owner = w[kCGWindowOwnerName as String] as? String ?? ""
        guard owner == "DigiScope" || owner == "justScope", (w[kCGWindowLayer as String] as? Int) == 0,
              let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
        let frame = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
        guard frame.width > 200, frame.height > 200 else { continue }
        let win = Win(id: w[kCGWindowNumber as String] as? CGWindowID ?? 0, pid: w[kCGWindowOwnerPID as String] as? pid_t ?? 0,
                      frame: frame, title: w[kCGWindowName as String] as? String ?? "")
        if best == nil || frame.width * frame.height > best!.frame.width * best!.frame.height { best = win }
    }
    return best
}

func post(_ type: CGEventType, _ p: CGPoint, clicks: Int64 = 1) {
    let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)
    e?.setIntegerValueField(.mouseEventClickState, value: clicks)
    e?.post(tap: .cghidEventTap)
}

func activate(_ w: Win) {
    NSRunningApplication(processIdentifier: w.pid)?.activate()
    usleep(300_000)
}

let args = CommandLine.arguments.dropFirst()
guard let cmd = args.first else { print("usage: info|shot|click|doubleclick|drag|key|front"); exit(2) }
guard let w = mainWindow() else { print("no justScope window on screen"); exit(1) }
// Window content starts below the title bar (28 pt on macOS 26 for Catalyst windows).
let titleBar: CGFloat = 28
func point(_ x: String, _ y: String) -> CGPoint {
    CGPoint(x: w.frame.minX + CGFloat(Double(x) ?? 0), y: w.frame.minY + titleBar + CGFloat(Double(y) ?? 0))
}
let rest = Array(args.dropFirst())
switch cmd {
case "info":
    print("window \(w.id) pid \(w.pid) frame \(Int(w.frame.minX)),\(Int(w.frame.minY)) \(Int(w.frame.width))x\(Int(w.frame.height)) pt (content \(Int(w.frame.width))x\(Int(w.frame.height - titleBar)) pt) title \"\(w.title)\"")
    print("accessibility trusted: \(AXIsProcessTrusted())")
case "front":
    activate(w); print("activated pid \(w.pid)")
case "shot":
    let out = rest.first ?? "/tmp/justscope-window.png"
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-o", "-l", "\(w.id)", out]
    try p.run(); p.waitUntilExit()
    print("screenshot of window \(w.id) (\(Int(w.frame.width))x\(Int(w.frame.height)) pt) -> \(out), exit \(p.terminationStatus)")
case "click", "doubleclick":
    guard rest.count >= 2 else { exit(2) }
    activate(w)
    let p = point(rest[0], rest[1])
    post(.mouseMoved, p)
    let n: Int64 = cmd == "click" ? 1 : 2
    usleep(150_000)
    for i in 1...n { post(.leftMouseDown, p, clicks: i); usleep(60_000); post(.leftMouseUp, p, clicks: i); usleep(80_000) }
    print("\(cmd) at window \(rest[0]),\(rest[1]) = screen \(Int(p.x)),\(Int(p.y))")
case "drag":
    guard rest.count >= 4 else { exit(2) }
    activate(w)
    let a = point(rest[0], rest[1]), b = point(rest[2], rest[3])
    post(.mouseMoved, a); post(.leftMouseDown, a)
    for i in 1...20 {
        let t = CGFloat(i) / 20
        post(.leftMouseDragged, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)); usleep(20_000)
    }
    post(.leftMouseUp, b)
    print("drag from window \(rest[0]),\(rest[1]) to \(rest[2]),\(rest[3])")
case "key":
    guard let name = rest.first else { exit(2) }
    let codes: [String: CGKeyCode] = ["space": 49, "escape": 53, "left": 123, "right": 124, "l": 37, "f": 3, "1": 18, "2": 19, "q": 12, "w": 13]
    guard let code = codes[name] else { print("unknown key \(name)"); exit(2) }
    var flags: CGEventFlags = []
    if rest.contains("cmd") { flags.insert(.maskCommand) }
    if rest.contains("shift") { flags.insert(.maskShift) }
    activate(w)
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
        e?.flags = flags
        e?.post(tap: .cghidEventTap)
        usleep(50_000)
    }
    print("key \(name)\(rest.dropFirst().isEmpty ? "" : " + " + rest.dropFirst().joined(separator: "+")) posted to pid \(w.pid)")
default:
    print("unknown command \(cmd)"); exit(2)
}
