//
// File: DigiScope/StackHeadroom.swift
// Description: How much of the main thread's stack is left at a deep point of drawing the screens, logged once per
//              launch and place. A Debug build crashed on every launch on the iPhone 12 (2026-12-18 15:07 and
//              2026-12-19 08:40, EXC_BAD_ACCESS "stack guard region" in swift_getTypeByMangledName under
//              CameraScreen.topBarRow): the camera screen was one view nested so deep that the Debug build's frames
//              used up the 1 MB main-thread stack before the top bar was drawn. The screens now box their large parts
//              (AnyView), and this line shows the margin, so a screen growing back towards the limit is seen in the
//              log ("stack headroom … LOW", level error, under a quarter left) before it ever crashes.
//              Logged: "stack headroom at <place>: 812 KB of 1024 KB left (Debug build)".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
//

import Foundation

enum StackHeadroom {
    private static var logged: Set<String> = []

    #if DEBUG
    static let buildKind = "Debug build"
    #else
    static let buildKind = "Release build"
    #endif

    /// Bytes left between here and the end of the current thread's stack (nil: not readable).
    static func bytesLeft() -> (left: Int, size: Int)? {
        let thread = pthread_self()
        let top = UInt(bitPattern: pthread_get_stackaddr_np(thread))  // highest address; the stack grows down
        let size = pthread_get_stacksize_np(thread)
        var marker = 0
        let here = withUnsafeMutablePointer(to: &marker) { UInt(bitPattern: $0) }
        guard size > 0, here <= top, top - here <= UInt(size) else { return nil }
        return (size - Int(top - here), size)
    }

    /// Once per launch and place, main thread only (the screens call it while drawing).
    static func note(_ place: String) {
        guard Thread.isMainThread, !logged.contains(place) else { return }
        logged.insert(place)
        guard let (left, size) = bytesLeft() else {
            CaptureDiagnostics.mark("stack headroom at \(place): not readable (\(buildKind))", level: .warning)
            return
        }
        let low = left < size / 4
        CaptureDiagnostics.mark("stack headroom at \(place): \(left / 1024) KB of \(size / 1024) KB left (\(buildKind))"
                                + (low ? " LOW: the screen's views nest too deep for the main thread's stack" : ""),
                                level: low ? .error : nil)
    }
}
