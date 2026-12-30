//
// File: android/app/src/main/java/com/searchingfool/justscope/VolumeHold.kt
// Description: Volume-up hold to lock (plan J6, research R5; Design/Volume-Hold-Lock.md), the same rules as the iPhone's
//              DigiScope/VolumeHold.swift. A short press of volume up stays the shutter (Bluetooth clickers send volume
//              up); holding it 500 ms toggles the focus and exposure lock (the picture hold's lock, at the centre).
//              With the hold armed the photo comes when volume up is released (before J6 it came on the key down);
//              volume down is unchanged (photo on the key down). Pure Kotlin, JVM-tested (VolumeHoldTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6)
// Created: 2026-12-30
//

package com.searchingfool.justscope

object VolumeHold {
    /** The hold that toggles the lock, as every other hold (Design/Press-And-Hold.md). */
    const val HOLD_MS = 500L
    /** "Hold volume up to lock focus and exposure" (preferences file "mounting", beside sideButtonsShutter). */
    const val PREF_KEY = "volumeUpHoldLock"

    enum class Release(val log: String) {
        SHUTTER("shutter"),
        NOTHING_HOLD_DONE("nothing (the hold already toggled the lock)"),
        TOGGLE_LOCK_LATE("lock toggled at release (the hold's timer had not run)"),
    }

    /** Whether volume up waits for a hold: the setting on, mounting mode off. False: the press is exactly as before. */
    fun armsHold(enabled: Boolean, mounting: Boolean): Boolean = enabled && !mounting

    /** The end of a press that waited for a hold. */
    fun release(heldMs: Long, holdFired: Boolean): Release = when {
        holdFired -> Release.NOTHING_HOLD_DONE
        heldMs >= HOLD_MS -> Release.TOGGLE_LOCK_LATE
        else -> Release.SHUTTER
    }

    enum class Step(val log: String) { LOCK("lock at the centre"), UNLOCK("unlock: focus and exposure back to auto") }

    /** Toggling: a hold lock on → unlock (Android's unlock keeps manual focus or exposure as they are), else lock. */
    fun toggle(holdLockOn: Boolean): Step = if (holdLockOn) Step.UNLOCK else Step.LOCK

    /** The always-on log line, with the press's length. */
    fun logLine(what: String, heldMs: Long, outcome: String): String =
        "side button: volume up $what after $heldMs ms [VOLUME_HOLD] – $outcome"
}
