// File: android/app/src/main/java/com/searchingfool/justscope/ShutterKeys.kt
// Description: Which key presses take a photo besides the volume buttons. Cheap Bluetooth shutter clickers ("AB
//              Shutter3" type) send Volume up from their iOS button, and from their Android button one of Camera,
//              Enter, D-pad centre, Play/pause, headset hook or Space. Those are a shutter press only on the camera
//              screen with nothing open over it (no sheet, card or text field), on the first press only (a held key
//              repeats). Their other events (key up, repeats) are swallowed there, so they do not also press a
//              focused button. Elsewhere they pass on unchanged. Pure, unit-tested (ShutterKeysTest); MainActivity
//              applies it in dispatchKeyEvent. Enter, D-pad centre and Space are also keys Android uses to leave
//              touch mode, so MainActivity keeps a view focused or their first press after a tap never arrives
//              (leavesTouchMode; android-integration 2026-12-25).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-play)
// Created: 2026-12-25

package com.searchingfool.justscope

import android.view.KeyEvent

object ShutterKeys {
    enum class Action { SHUTTER, CONSUME, PASS }

    /** The name logged as source "key:<name>" for a key a clicker sends, or null when the key is not a shutter key. */
    fun clickerKeyName(keyCode: Int): String? = when (keyCode) {
        KeyEvent.KEYCODE_CAMERA -> "camera"
        KeyEvent.KEYCODE_ENTER -> "enter"
        KeyEvent.KEYCODE_NUMPAD_ENTER -> "numpad_enter"
        KeyEvent.KEYCODE_DPAD_CENTER -> "dpad_center"
        KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> "media_play_pause"
        KeyEvent.KEYCODE_HEADSETHOOK -> "headsethook"
        KeyEvent.KEYCODE_SPACE -> "space"
        else -> null
    }

    /**
     * Keys Android itself uses to leave touch mode (ViewRootImpl isNavigationKey): after a tap the window is in touch
     * mode, and when no view holds focus the first such key only moves focus and is consumed before the activity's
     * dispatchKeyEvent sees it. So a clicker sending Enter or D-pad centre lost every first press after a tap
     * (emulator check 2026-12-25). MainActivity therefore keeps a view focused (holdKeyFocus) for these keys.
     */
    fun leavesTouchMode(keyCode: Int): Boolean = keyCode in TOUCH_MODE_NAVIGATION_KEYS

    private val TOUCH_MODE_NAVIGATION_KEYS = setOf(
        KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN,
        KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_PAGE_UP, KeyEvent.KEYCODE_PAGE_DOWN, KeyEvent.KEYCODE_MOVE_HOME,
        KeyEvent.KEYCODE_MOVE_END, KeyEvent.KEYCODE_TAB, KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_ENTER,
    )

    /** Clicker keys that need a focused view to reach the activity after a tap (see [leavesTouchMode]). */
    fun clickerKeysNeedingFocus(): List<String> =
        CLICKER_CODES.filter { leavesTouchMode(it) }.mapNotNull { clickerKeyName(it) }

    private val CLICKER_CODES = listOf(
        KeyEvent.KEYCODE_CAMERA, KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_DPAD_CENTER,
        KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_HEADSETHOOK, KeyEvent.KEYCODE_SPACE,
    )

    /**
     * What to do with a key event. [down]: ACTION_DOWN; [repeatCount]: the event's repeat count; [cameraOnly]: the
     * camera screen is shown with nothing open over it.
     */
    fun action(keyCode: Int, down: Boolean, repeatCount: Int, cameraOnly: Boolean): Action = when {
        clickerKeyName(keyCode) == null || !cameraOnly -> Action.PASS
        down && repeatCount == 0 -> Action.SHUTTER
        else -> Action.CONSUME
    }
}
