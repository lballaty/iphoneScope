// File: android/app/src/test/java/com/searchingfool/justscope/ShutterKeysTest.kt
// Description: Bluetooth shutter clicker keys → shutter press (ShutterKeys): which keys, only on the camera screen
//              with nothing open over it, only the first press of a held key; the volume keys are not handled here.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-play)
// Created: 2026-12-25

package com.searchingfool.justscope

import android.view.KeyEvent
import com.searchingfool.justscope.ShutterKeys.Action
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ShutterKeysTest {
    private val clickerKeys = mapOf(
        KeyEvent.KEYCODE_CAMERA to "camera",
        KeyEvent.KEYCODE_ENTER to "enter",
        KeyEvent.KEYCODE_NUMPAD_ENTER to "numpad_enter",
        KeyEvent.KEYCODE_DPAD_CENTER to "dpad_center",
        KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE to "media_play_pause",
        KeyEvent.KEYCODE_HEADSETHOOK to "headsethook",
        KeyEvent.KEYCODE_SPACE to "space",
    )

    @Test fun clickerKeysAreNamed() {
        clickerKeys.forEach { (code, name) -> assertEquals(name, ShutterKeys.clickerKeyName(code)) }
    }

    @Test fun firstPressOnCameraScreenIsShutter() {
        clickerKeys.keys.forEach { assertEquals(Action.SHUTTER, ShutterKeys.action(it, down = true, repeatCount = 0, cameraOnly = true)) }
    }

    @Test fun heldKeyRepeatsAndKeyUpAreSwallowedOnCameraScreen() {
        clickerKeys.keys.forEach {
            assertEquals(Action.CONSUME, ShutterKeys.action(it, down = true, repeatCount = 1, cameraOnly = true))
            assertEquals(Action.CONSUME, ShutterKeys.action(it, down = true, repeatCount = 7, cameraOnly = true))
            assertEquals(Action.CONSUME, ShutterKeys.action(it, down = false, repeatCount = 0, cameraOnly = true))
        }
    }

    @Test fun withASheetOrTextFieldOpenTheKeysPassOn() {
        clickerKeys.keys.forEach {
            assertEquals(Action.PASS, ShutterKeys.action(it, down = true, repeatCount = 0, cameraOnly = false))
            assertEquals(Action.PASS, ShutterKeys.action(it, down = false, repeatCount = 0, cameraOnly = false))
        }
    }

    /**
     * Regression (android-integration 2026-12-25): Enter and D-pad centre took no photo on their first press after a
     * tap, because Android consumes those keys to leave touch mode when no view is focused. The clicker keys that do
     * that must be exactly the ones MainActivity's focus holder exists for; Camera, Play/pause and headset hook are
     * not touch-mode keys (they always worked).
     */
    @Test fun clickerKeysThatAndroidUsesToLeaveTouchModeAreKnown() {
        assertEquals(listOf("enter", "dpad_center", "space"), ShutterKeys.clickerKeysNeedingFocus())
        listOf(KeyEvent.KEYCODE_CAMERA, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_HEADSETHOOK,
            KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_VOLUME_UP).forEach {
            assertEquals(false, ShutterKeys.leavesTouchMode(it))
        }
        listOf(KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_TAB,
            KeyEvent.KEYCODE_DPAD_LEFT).forEach { assertEquals(true, ShutterKeys.leavesTouchMode(it)) }
    }

    @Test fun otherKeysIncludingVolumeAndBackAreNotHandledHere() {
        listOf(KeyEvent.KEYCODE_VOLUME_UP, KeyEvent.KEYCODE_VOLUME_DOWN, KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_A,
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_MEDIA_NEXT).forEach {
            assertNull(ShutterKeys.clickerKeyName(it))
            assertEquals(Action.PASS, ShutterKeys.action(it, down = true, repeatCount = 0, cameraOnly = true))
        }
    }
}
