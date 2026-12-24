// File: android/app/src/main/java/com/searchingfool/justscope/MainActivity.kt
// Description: Entry point of justScope Android. Asks for camera access, keeps the screen on, passes the
//              app's foreground/background changes to the camera, and turns the volume buttons into the
//              shutter (as on the iPhone), so the phone on the scope need not be touched.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.view.KeyEvent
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class MainActivity : ComponentActivity() {
    private lateinit var controller: CameraController
    private val hasPermission = mutableStateOf(false)

    private val requestCamera = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        DiagnosticsLog.info("permission.camera", mapOf("granted" to granted))
        hasPermission.value = granted
        if (granted) controller.onResume()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        DiagnosticsLog.start(applicationContext)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        controller = CameraController(applicationContext)
        hasPermission.value = checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
        if (!hasPermission.value) requestCamera.launch(Manifest.permission.CAMERA)
        setContent {
            if (hasPermission.value) {
                CameraScreen(controller)
            } else {
                Box(Modifier.fillMaxSize().background(Color.Black).clickable { requestCamera.launch(Manifest.permission.CAMERA) },
                    contentAlignment = Alignment.Center) {
                    Text(stringResource(R.string.permission_needed), color = Color.White, fontSize = 16.sp,
                        textAlign = TextAlign.Center, modifier = Modifier.padding(24.dp))
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        DiagnosticsLog.info("app.foreground")
        controller.onResume()
    }

    override fun onPause() {
        DiagnosticsLog.info("app.background")
        controller.onPause()
        super.onPause()
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        if (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) {
            if (event.repeatCount == 0) controller.shutter("volume")
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean {
        if (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) return true
        return super.onKeyUp(keyCode, event)
    }
}
