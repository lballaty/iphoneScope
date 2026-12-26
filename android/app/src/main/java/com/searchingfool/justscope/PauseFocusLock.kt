// File: android/app/src/main/java/com/searchingfool/justscope/PauseFocusLock.kt
// Description: A focus lock put back after the camera is paused and resumed (the iPhone's CameraModel
//              rememberLockedLensForPause / restoreLockedLensAfterPause, branch feat/macremote). On Android the camera is
//              closed when the app pauses and opened again on resume. Manual focus survives that (it is a saved setting,
//              sent with every request), but a TAP lock does not: it lives in the camera's auto focus, so after the
//              reopen the request asks for auto focus on the tapped spot without a trigger, and the lens stays wherever
//              the camera parks it while the screen still says locked. So the lens distance at the pause is kept and
//              sent as a fixed distance (auto focus off) until the next tap, unlock or manual focus; after the reopen the
//              distance the camera reports is compared with it and logged. Pure Kotlin, JVM-tested (PauseFocusLockTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.abs

object PauseFocusLock {
    /** Frames after the reopen before the lens is read back (the lens takes a few frames to move). */
    const val CHECK_AFTER_MS = 1_000L

    /**
     * The distance (diopters) to keep over the pause, or null: only a tap lock in auto focus (manual focus is kept by
     * the settings), not while the scope focus assistant holds the lens, and only on a camera that can hold a distance.
     */
    fun remember(afLocked: Boolean, tapRegion: Boolean, manualFocus: Boolean, scopeFocus: Boolean, canHoldDistance: Boolean,
                 lensDiopters: Float?): Float? =
        if (afLocked && tapRegion && !manualFocus && !scopeFocus && canHoldDistance && lensDiopters != null && lensDiopters >= 0f)
            lensDiopters else null

    /** The lens counts as put back within this (diopters): 1.5 of the iPhone's 255 lens steps over this camera's range. */
    fun tolerance(minFocusDiopters: Float): Float = maxOf(0.01f, 1.5f / 255f * minFocusDiopters)

    fun reached(wanted: Float, now: Float?, minFocusDiopters: Float): Boolean =
        now != null && abs(now - wanted) <= tolerance(minFocusDiopters)

    fun keptLine(d: Float) = String.format(Locale.US, "focus lock kept over the camera pause: %.3f D", d)

    fun putBackLine(wanted: Float, now: Float?, ok: Boolean) = String.format(Locale.US,
        "focus lock put back after the camera pause: wanted %.3f D, now %s%s", wanted,
        now?.let { String.format(Locale.US, "%.3f D", it) } ?: "unknown", if (ok) "" else " – ERROR: not reached")
}
