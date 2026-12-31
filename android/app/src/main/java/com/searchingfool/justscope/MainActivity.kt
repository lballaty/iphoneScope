// File: android/app/src/main/java/com/searchingfool/justscope/MainActivity.kt
// Description: Entry point of justScope Android. Asks for camera access, keeps the screen on, passes the
//              app's foreground/background changes to the camera, and turns the volume buttons into the
//              shutter (as on the iPhone), so the phone on the scope need not be touched. A Bluetooth shutter
//              clicker's Android button (Camera, Enter, D-pad centre, Play/pause, …; ShutterKeys) is a shutter press
//              too, on the camera screen with nothing open over it; there a 1-pixel view holds focus so Android does
//              not spend the first Enter / D-pad centre after a tap on leaving touch mode (holdKeyFocus). Back is handled only through Compose BackHandler
//              (predictive back, on by default when targeting Android 16): KEYCODE_BACK is never used here.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J6): volume up waits for a 500 ms hold (VolumeHold.kt): the hold toggles the focus and exposure lock,
//               a shorter press takes the photo at the key up; volume down unchanged
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): debug extras diagFakeSuggestion / diagSuggestionAnswer (smart
//               suggestions' device test, the iPhone's -diagFakeSuggestion / -diagSuggestionAnswer); (android-rawgaps):
//               debug launch switch diagFakeFullResolution (layout checks of the Full choice)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): debug extra diagFakeHold (0 / 90 / 180 / 270, iOS -diagFakeHold); the display's
//               rotation passed to the camera at start and on every configuration change (D5); debug extra
//               diagResetHoldHints (the one-time hold hints shown again, layout matrix only)

package com.searchingfool.justscope

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class MainActivity : ComponentActivity() {
    private lateinit var controller: CameraController
    private val hasPermission = mutableStateOf(false)
    /** The camera screen is shown with nothing open over it (set by CameraScreen): clicker keys take photos. */
    @Volatile private var keyShutterAllowed = false

    private val requestCamera = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        DiagnosticsLog.info("permission.camera", mapOf("granted" to granted))
        hasPermission.value = granted
        if (granted) controller.onResume()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        DiagnosticsLog.start(applicationContext)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        // E23 Q9: the device test tools mark their launches (debug builds only); the layout matrix also asks for the
        // preset list after mounting (iOS: -diagPresetsAfterMounting YES).
        if (BuildConfig.DEBUG) {
            LaunchFlags.testLaunch = intent?.getBooleanExtra("diagTestLaunch", false) == true
            LaunchFlags.presetsAfterMounting = intent?.getBooleanExtra("diagPresetsAfterMounting", false) == true
            // Smart suggestions' device test (E29): one kind's fixed measurements, and optionally the answer.
            LaunchFlags.fakeSuggestion = intent?.getStringExtra("diagFakeSuggestion")
            LaunchFlags.fakeSuggestionAnswer = intent?.getStringExtra("diagSuggestionAnswer")
            // Build 13: the Full resolution choice on a camera without one (layout matrix; iOS -diagFake48MP).
            LaunchFlags.fakeFullResolution = intent?.getBooleanExtra("diagFakeFullResolution", false) == true
            // Build 13 leftovers: a banner stays this long, so the layout matrix can capture it (2.5 s is shorter than a capture).
            LaunchFlags.messageSeconds = intent?.getIntExtra("diagMessageSeconds", 0)?.takeIf { it > 0 }
            // Build 13 phone hold: photos as if held this way (device test of sideways photos; iOS -diagFakeHold).
            LaunchFlags.fakeHold = intent?.takeIf { it.hasExtra("diagFakeHold") }?.getIntExtra("diagFakeHold", 90)
                ?.takeIf { it in setOf(0, 90, 180, 270) }
            // Build 13 leftovers: the one-time hold hints shown again (the layout matrix captures a hint over the picture).
            if (intent?.getBooleanExtra("diagResetHoldHints", false) == true) HoldHintStore.reset(applicationContext, "diagResetHoldHints")
            if (LaunchFlags.testLaunch || LaunchFlags.fakeHold != null) DiagnosticsLog.info("launch.test", mapOf("presetsAfterMounting" to LaunchFlags.presetsAfterMounting,
                "fakeSuggestion" to LaunchFlags.fakeSuggestion, "suggestionAnswer" to LaunchFlags.fakeSuggestionAnswer,
                "fakeFullResolution" to LaunchFlags.fakeFullResolution, "messageSeconds" to LaunchFlags.messageSeconds,
                "fakeHold" to LaunchFlags.fakeHold))
        }
        controller = CameraController(applicationContext)
        // Intercept before focused views using the public Window callback. Delegate every other
        // event to the original callback so AndroidX retains its normal key dispatch.
        val original = window.callback
        window.callback = object : Window.Callback by original {
            override fun dispatchKeyEvent(event: KeyEvent): Boolean =
                handleShutterKey(event) || original.dispatchKeyEvent(event)
        }
        hasPermission.value = checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
        if (!hasPermission.value) requestCamera.launch(Manifest.permission.CAMERA)
        setContent {
            // The theme in use (Design/Themes.md, ThemeUi.kt): every screen, dialog and menu takes its colours from it.
            val ui by controller.state.collectAsStateWithLifecycle()
            val lib by controller.themes.collectAsStateWithLifecycle()
            val theme = lib.inUse(ui.settings.nightMode, ui.settings.themeId)
            val view = androidx.compose.ui.platform.LocalView.current
            androidx.compose.runtime.SideEffect {
                // Dark status-bar icons on Daylight's light background, light ones otherwise.
                androidx.core.view.WindowCompat.getInsetsController(window, view).let {
                    it.isAppearanceLightStatusBars = theme.isLight; it.isAppearanceLightNavigationBars = theme.isLight
                }
            }
            ScopeTheme(theme) {
                if (hasPermission.value) {
                    CameraScreen(controller, onKeyShutterAllowed = { allowed ->
                        val was = keyShutterAllowed
                        keyShutterAllowed = allowed
                        if (allowed && !was) window.decorView.post { if (keyShutterAllowed) holdKeyFocus("camera_screen") }
                    })
                } else {
                    Box(Modifier.fillMaxSize().background(th.background).clickable { requestCamera.launch(Manifest.permission.CAMERA) },
                        contentAlignment = Alignment.Center) {
                        Text(stringResource(R.string.permission_needed), color = th.text, fontSize = 16.sp,
                            textAlign = TextAlign.Center, modifier = Modifier.padding(24.dp))
                    }
                }
            }
        }
        keyFocusHolder = View(this).apply {
            isFocusable = true
            isFocusableInTouchMode = true
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            defaultFocusHighlightEnabled = false
        }.also { addContentView(it, ViewGroup.LayoutParams(1, 1)) }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && keyShutterAllowed) holdKeyFocus("window_focus")
    }

    /**
     * Gives View focus to [keyFocusHolder] while the camera screen is shown with nothing open over it. Without a
     * focused view, Android spends the first Enter, D-pad centre or Space after a tap on leaving touch mode and the
     * activity never sees it (ShutterKeys.leavesTouchMode), so a clicker's first press did nothing. With a plain view
     * focused, Android leaves touch mode without consuming the key. (The Compose root refuses focus in touch mode when
     * nothing in it is focusable, so it cannot be the holder.) Never called with a sheet open, so a Setups name being
     * typed keeps its focus.
     */
    private fun holdKeyFocus(why: String) {
        val holder = keyFocusHolder
        if (holder == null) {
            DiagnosticsLog.error("shutter.key_focus_failed", mapOf("code" to "SHUTTER_KEY_FOCUS_NO_VIEW",
                "why" to why, "keys" to ShutterKeys.clickerKeysNeedingFocus()))
            return
        }
        if (holder.isFocused) return
        if (holder.requestFocus()) {
            DiagnosticsLog.info("shutter.key_focus", mapOf("why" to why))
        } else {
            DiagnosticsLog.error("shutter.key_focus_failed", mapOf("code" to "SHUTTER_KEY_FOCUS_REFUSED",
                "why" to why, "keys" to ShutterKeys.clickerKeysNeedingFocus()))
        }
    }

    /** An invisible 1-pixel view that only holds focus for the clicker keys (see [holdKeyFocus]). */
    private var keyFocusHolder: View? = null

    override fun onResume() {
        super.onResume()
        DiagnosticsLog.info("app.foreground")
        // D5: the display's rotation before the camera opens (a landscape-native tablet shown in portrait: 90 / 270).
        reportDisplayRotation("resume")
        controller.onResume()
    }

    /** D5: the activity's configuration changed (a tablet turned, a foldable opened, a window resized). */
    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        reportDisplayRotation("configuration change")
    }

    /** Passes the display's rotation (as this activity sees it) and the window's size to the camera (PhoneHold, D5). */
    private fun reportDisplayRotation(why: String) {
        val rot = PhoneHold.rotationDegrees(display?.rotation ?: 0)
        val cfg = resources.configuration
        controller.setDisplayRotation(rot, cfg.screenWidthDp, cfg.screenHeightDp, why)
    }

    override fun onPause() {
        DiagnosticsLog.info("app.background")
        controller.onPause()
        super.onPause()
    }

    /**
     * Bluetooth shutter clickers, before the screen's views see the key (so a focused button is not pressed too).
     * The volume keys stay in onKeyDown below, unchanged.
     */
    private fun handleShutterKey(event: KeyEvent): Boolean {
        val down = event.action == KeyEvent.ACTION_DOWN
        when (ShutterKeys.action(event.keyCode, down, event.repeatCount, keyShutterAllowed)) {
            ShutterKeys.Action.SHUTTER -> { controller.shutter("key:${ShutterKeys.clickerKeyName(event.keyCode)}"); return true }
            ShutterKeys.Action.CONSUME -> return true
            ShutterKeys.Action.PASS -> {
                val name = ShutterKeys.clickerKeyName(event.keyCode)
                // Space is typed in names (Setups): not logged, it would flood the log.
                if (name != null && name != "space" && down && event.repeatCount == 0) {
                    DiagnosticsLog.info("shutter.key_ignored", mapOf("key" to name, "why" to "camera screen not shown or something open over it"))
                }
            }
        }
        return false
    }

    // J6 (VolumeHold.kt): volume up waits for a hold when the setting is on and mounting mode is off. Its 500 ms timer
    // toggles the lock while the key is still down; a shorter press takes the photo at the key up.
    private val keyHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private var volumeUpDownAt = -1L
    private var volumeHoldFired = false
    private val volumeHoldRunnable = Runnable {
        if (volumeUpDownAt < 0) return@Runnable
        volumeHoldFired = true
        controller.volumeHoldToggleLock("held", android.os.SystemClock.uptimeMillis() - volumeUpDownAt)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        // "Side buttons take a photo" off (Shoot → More…): the keys are left to Android, for a clamp that presses them.
        if ((keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) && controller.volumeKeyTakesPhoto()) {
            if (event.repeatCount == 0) {
                if (keyCode == KeyEvent.KEYCODE_VOLUME_UP && controller.volumeUpWaitsForHold()) {
                    volumeUpDownAt = event.downTime
                    volumeHoldFired = false
                    keyHandler.removeCallbacks(volumeHoldRunnable)
                    keyHandler.postAtTime(volumeHoldRunnable, event.downTime + VolumeHold.HOLD_MS)
                } else controller.sideButtonPressed()
            }
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean {
        if (keyCode == KeyEvent.KEYCODE_VOLUME_UP && volumeUpDownAt >= 0) {
            keyHandler.removeCallbacks(volumeHoldRunnable)
            val held = event.eventTime - volumeUpDownAt
            volumeUpDownAt = -1L
            // A cancelled key (e.g. the screen turned off meanwhile) does nothing, as a cancelled press on the iPhone.
            if (!event.isCanceled) controller.volumeUpReleased(VolumeHold.release(held, volumeHoldFired), held)
            return true
        }
        if ((keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) && controller.volumeKeyTakesPhoto()) return true
        return super.onKeyUp(keyCode, event)
    }
}
