//
// File: android/app/src/main/java/com/searchingfool/justscope/VolumeHold.kt
// Description: Volume-up hold to lock (plan J6, research R5; Design/Volume-Hold-Lock.md), the same rules as the iPhone's
//              DigiScope/VolumeHold.swift. A short press of volume up stays the shutter (Bluetooth clickers send volume
//              up); holding it 500 ms toggles the focus and exposure lock (the picture hold's lock, at the centre).
//              With the hold armed the photo comes when volume up is released (before J6 it came on the key down);
//              volume down is unchanged (photo on the key down). Pure Kotlin, JVM-tested (VolumeHoldTest).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J6)
// Created: 2026-12-30
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 merge): SideButtonsChoice, the Shoot More… card's one "Side buttons" row (Off / Photo / Photo +
//               hold lock) in place of two switches, which pushed Aspect ratio under the card's footer at 320 dp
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

/**
 * Shoot → More… "Side buttons": Off / Photo / Photo + hold lock, one choice row for the two settings
 * (sideButtonsShutter and [VolumeHold.PREF_KEY]; build 13 layout fix after J6: two switches did not fit the card at 320 dp).
 */
object SideButtonsChoice {
    fun index(sideButtons: Boolean, volumeHold: Boolean): Int = when {
        !sideButtons -> 0
        !volumeHold -> 1
        else -> 2
    }

    /** (side buttons on, hold lock on) for a choice; Off keeps the hold setting as it was, for when they come back on. */
    fun settings(index: Int, volumeHoldNow: Boolean): Pair<Boolean, Boolean> = when (index) {
        0 -> false to volumeHoldNow
        1 -> true to false
        else -> true to true
    }
}
