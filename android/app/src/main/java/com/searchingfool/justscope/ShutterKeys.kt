// File: android/app/src/main/java/com/searchingfool/justscope/ShutterKeys.kt
// Description: Which key presses take a photo besides the volume buttons. Cheap Bluetooth shutter clickers ("AB
//              Shutter3" type) send Volume up from their iOS button, and from their Android button one of Camera,
//              Enter, D-pad centre, Play/pause, headset hook or Space. Those are a shutter press only on the camera
//              screen with nothing open over it (no sheet, card or text field), on the first press only (a held key
//              repeats). Their other events (key up, repeats) are swallowed there, so they do not also press a
//              focused button. Elsewhere they pass on unchanged. Pure, unit-tested (ShutterKeysTest); MainActivity
//              applies it in dispatchKeyEvent.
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
     * What to do with a key event. [down]: ACTION_DOWN; [repeatCount]: the event's repeat count; [cameraOnly]: the
     * camera screen is shown with nothing open over it.
     */
    fun action(keyCode: Int, down: Boolean, repeatCount: Int, cameraOnly: Boolean): Action = when {
        clickerKeyName(keyCode) == null || !cameraOnly -> Action.PASS
        down && repeatCount == 0 -> Action.SHUTTER
        else -> Action.CONSUME
    }
}
