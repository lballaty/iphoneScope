// File: android/app/src/main/java/com/searchingfool/justscope/CameraScreen.kt
// Description: The justScope Android camera screen (Jetpack Compose), laid out like the iPhone app:
//              top bar (AF / AE / WB lock indicators, grid), the picture (tap to focus and lock, grid,
//              focus square, timer countdown, messages), a readout line (ISO, shutter, focus), tabs
//              Zoom / Focus / Exposure / Colour / Shoot with one fixed-height panel, and the shutter row.
//              Controls the current camera lacks (manual focus or exposure on an emulator) are not shown.
//              Sized for narrow phones: every row fits 320 dp wide; nothing scrolls.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.graphics.SurfaceTexture
import android.view.TextureView
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlin.math.ln
import kotlin.math.exp
import kotlin.math.roundToInt
import kotlin.math.sqrt

private val Yellow = Color(0xFFFFCC00)
private val Panel = Color(0xFF1C1C1E)
private val Dim = Color(0xFF8E8E93)

/** Visible tab names, in the order of CameraSettings.TABS (which stay English: they are stored and used as test tags). */
private val TAB_LABELS = listOf(R.string.tab_zoom, R.string.tab_focus, R.string.tab_exposure, R.string.tab_colour, R.string.tab_shoot)

@Composable
fun CameraScreen(controller: CameraController) {
    val ui by controller.state.collectAsStateWithLifecycle()
    val s = ui.settings
    val caps = ui.caps

    LaunchedEffect(ui.message) {
        if (ui.message != null && ui.error == null) { delay(2000); controller.dismissMessage() }
    }

    Column(Modifier.fillMaxSize().background(Color.Black).systemBarsPadding()) {
        TopBar(ui, onGrid = { controller.updateSettings { it.copy(grid = !it.grid) } })

        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            Box(Modifier.aspectRatio(3f / 4f, matchHeightConstraintsFirst = true).clipToBounds()) {
                // In-app zoom (cameras with no zoom of their own): enlarge the picture; the photo is cropped to match.
                val swZoom = if (caps?.zoomKind == ZoomKind.SOFTWARE) s.zoom else 1f
                AndroidView(
                    modifier = Modifier.fillMaxSize().graphicsLayer(scaleX = swZoom, scaleY = swZoom).testTag("preview"),
                    factory = { ctx ->
                        TextureView(ctx).apply {
                            surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                                override fun onSurfaceTextureAvailable(st: SurfaceTexture, w: Int, h: Int) = controller.onSurfaceAvailable(st)
                                override fun onSurfaceTextureSizeChanged(st: SurfaceTexture, w: Int, h: Int) {}
                                override fun onSurfaceTextureDestroyed(st: SurfaceTexture): Boolean { controller.onSurfaceDestroyed(); return true }
                                override fun onSurfaceTextureUpdated(st: SurfaceTexture) {}
                            }
                        }
                    },
                )
                // Tap layer, grid, focus square.
                Canvas(Modifier.fillMaxSize().pointerInput(Unit) {
                    detectTapGestures { p -> controller.tapToFocus(p.x / size.width, p.y / size.height) }
                }) {
                    if (s.grid) {
                        val c = Color.White.copy(alpha = 0.45f)
                        for (i in 1..2) {
                            drawLine(c, Offset(size.width * i / 3, 0f), Offset(size.width * i / 3, size.height), 1.5f)
                            drawLine(c, Offset(0f, size.height * i / 3), Offset(size.width, size.height * i / 3), 1.5f)
                        }
                        val m = Offset(size.width / 2, size.height / 2)
                        drawLine(c, m.copy(x = m.x - 18f), m.copy(x = m.x + 18f), 1.5f)
                        drawLine(c, m.copy(y = m.y - 18f), m.copy(y = m.y + 18f), 1.5f)
                    }
                    ui.tapPoint?.let { (x, y) ->
                        val half = size.minDimension * 0.08f
                        drawRect(Yellow, Offset(x * size.width - half, y * size.height - half),
                            androidx.compose.ui.geometry.Size(half * 2, half * 2),
                            style = androidx.compose.ui.graphics.drawscope.Stroke(3f))
                    }
                }
                ui.countdown?.let {
                    Text("$it", color = Color.White, fontSize = 96.sp, fontWeight = FontWeight.Bold,
                        modifier = Modifier.align(Alignment.Center).clickable { controller.cancelTimer() }.testTag("countdown"))
                }
                val banner = ui.error ?: ui.message ?: if (caps != null && !ui.ready) stringResource(R.string.starting_camera) else null
                if (banner != null) {
                    Text(banner, color = Color.White, fontSize = 13.sp,
                        modifier = Modifier.align(Alignment.TopCenter).padding(8.dp)
                            .background(if (ui.error != null) Color(0xCCB00020) else Color(0xAA000000), RoundedCornerShape(8.dp))
                            .clickable { controller.dismissMessage() }.padding(horizontal = 10.dp, vertical = 6.dp)
                            .testTag("banner"))
                }
            }
        }

        Readout(ui)
        Tabs(s.tab) { t -> controller.updateSettings { it.copy(tab = t) } }
        Box(Modifier.fillMaxWidth().height(112.dp).background(Panel).padding(horizontal = 14.dp, vertical = 6.dp)) {
            if (caps != null) ControlPanel(ui, caps, controller)
        }
        ShutterRow(ui, controller)
    }
}

@Composable
private fun TopBar(ui: CameraUiState, onGrid: () -> Unit) {
    val s = ui.settings
    Row(Modifier.fillMaxWidth().height(40.dp).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Indicator("AF", ui.afLocked || s.focusMode == FocusMode.MANUAL)
        Indicator(if (s.exposureMode == ExposureMode.MANUAL) "M" else "AE", ui.aeLocked || s.exposureMode == ExposureMode.MANUAL)
        Indicator("WB", s.wbLocked)
        Spacer(Modifier.weight(1f))
        Text(stringResource(if (s.grid) R.string.grid_on else R.string.grid_off), color = if (s.grid) Yellow else Dim, fontSize = 14.sp,
            modifier = Modifier.clickable(onClick = onGrid).padding(8.dp).testTag("grid"))
    }
}

@Composable
private fun Indicator(label: String, on: Boolean) {
    Text(label, color = if (on) Yellow else Dim, fontSize = 14.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(end = 14.dp).testTag("ind-$label"))
}

@Composable
private fun Readout(ui: CameraUiState) {
    val r = ui.readout
    val parts = listOfNotNull(
        r.iso?.let { stringResource(R.string.readout_iso, it) },
        r.exposureNs?.let { CameraMath.shutterText(it) },
        r.focusDiopters?.let { stringResource(R.string.readout_focus, CameraMath.focusText(it)) },
        stringResource(R.string.readout_zoom, String.format(java.util.Locale.US, "%.1f", ui.settings.zoom)),
    )
    Text(parts.joinToString("   "), color = Color.White, fontSize = 12.sp, textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp).testTag("readout"))
}

@Composable
private fun Tabs(selected: Int, onSelect: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth().background(Panel)) {
        CameraSettings.TABS.forEachIndexed { i, name ->
            Text(stringResource(TAB_LABELS[i]), color = if (i == selected) Yellow else Color.White, fontSize = 13.sp, textAlign = TextAlign.Center,
                maxLines = 1,
                modifier = Modifier.weight(1f).clickable { onSelect(i) }.padding(vertical = 10.dp).testTag("tab-$name"))
        }
    }
}

@Composable
private fun ControlPanel(ui: CameraUiState, caps: CameraCaps, c: CameraController) {
    val s = ui.settings
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center) {
        when (CameraSettings.TABS[s.tab]) {
            "Zoom" -> {
                if (caps.zoomMax <= 1.01f) Note(stringResource(R.string.no_zoom))
                else LabeledSlider(stringResource(R.string.zoom), String.format(java.util.Locale.US, "%.1fx", s.zoom), s.zoom, 1f..caps.zoomMax) { v ->
                    c.updateSettings { it.copy(zoom = v) }
                }
            }
            "Focus" -> {
                Choice(autoManual(caps.manualFocus),
                    if (s.focusMode == FocusMode.AUTO) 0 else 1) { i ->
                    c.updateSettings { it.copy(focusMode = if (i == 0) FocusMode.AUTO else FocusMode.MANUAL,
                        focusDiopters = if (i == 1) (ui.readout.focusDiopters ?: it.focusDiopters) else it.focusDiopters) }
                }
                if (s.focusMode == FocusMode.MANUAL) {
                    // Square-root scale: fine steps near infinity, where a scope is focused.
                    val p = if (caps.minFocusDiopters > 0) sqrt(s.focusDiopters / caps.minFocusDiopters) else 0f
                    LabeledSlider(stringResource(R.string.distance), CameraMath.focusText(s.focusDiopters), p, 0f..1f) { v ->
                        c.updateSettings { it.copy(focusDiopters = v * v * caps.minFocusDiopters) }
                    }
                } else {
                    Note(stringResource(if (ui.afLocked) R.string.focus_locked_note else R.string.focus_tap_note))
                }
            }
            "Exposure" -> {
                Choice(autoManual(caps.manualExposure),
                    if (s.exposureMode == ExposureMode.AUTO) 0 else 1) { i ->
                    c.updateSettings {
                        if (i == 0) it.copy(exposureMode = ExposureMode.AUTO)
                        else it.copy(exposureMode = ExposureMode.MANUAL,
                            iso = ui.readout.iso ?: it.iso, exposureNs = ui.readout.exposureNs ?: it.exposureNs)
                    }
                }
                if (s.exposureMode == ExposureMode.MANUAL) {
                    val isoP = logPos(s.iso.toFloat(), caps.isoMin.toFloat(), caps.isoMax.toFloat())
                    LabeledSlider(stringResource(R.string.iso), "${s.iso}", isoP, 0f..1f) { v ->
                        c.updateSettings { it.copy(iso = logVal(v, caps.isoMin.toFloat(), caps.isoMax.toFloat()).roundToInt()) }
                    }
                    LabeledSlider(stringResource(R.string.shutter), CameraMath.shutterText(s.exposureNs),
                        CameraMath.sliderFromShutter(s.exposureNs, caps.exposureMinNs, caps.exposureMaxNs), 0f..1f) { v ->
                        c.updateSettings { it.copy(exposureNs = CameraMath.shutterFromSlider(v, caps.exposureMinNs, caps.exposureMaxNs)) }
                    }
                } else if (caps.evMax > caps.evMin) {
                    LabeledSlider(stringResource(R.string.ev), String.format(java.util.Locale.US, "%+.1f", s.evIndex * caps.evStep), s.evIndex.toFloat(),
                        caps.evMin.toFloat()..caps.evMax.toFloat()) { v -> c.updateSettings { it.copy(evIndex = v.roundToInt()) } }
                }
            }
            "Colour" -> {
                Text(stringResource(R.string.white_balance), color = Dim, fontSize = 12.sp)
                if (!caps.awbLock) Note(stringResource(R.string.no_wb_lock))
                else Choice(listOf(stringResource(R.string.auto), stringResource(R.string.locked)), if (s.wbLocked) 1 else 0) { i -> c.updateSettings { it.copy(wbLocked = i == 1) } }
            }
            "Shoot" -> {
                Text(stringResource(R.string.timer), color = Dim, fontSize = 12.sp)
                val off = stringResource(R.string.off)
                val secs = CameraSettings.TIMER_CHOICES.map { if (it == 0) off else stringResource(R.string.seconds, it) }
                Choice(secs,
                    CameraSettings.TIMER_CHOICES.indexOf(s.timerSeconds)) { i ->
                    c.updateSettings { it.copy(timerSeconds = CameraSettings.TIMER_CHOICES[i]) }
                }
                Note(stringResource(R.string.volume_note))
            }
        }
    }
}

@Composable
private fun autoManual(manualAvailable: Boolean): List<String> =
    if (manualAvailable) listOf(stringResource(R.string.auto), stringResource(R.string.manual))
    else listOf(stringResource(R.string.auto))

private fun logPos(v: Float, lo: Float, hi: Float) = if (hi <= lo) 0f else ((ln(v) - ln(lo)) / (ln(hi) - ln(lo))).coerceIn(0f, 1f)
private fun logVal(p: Float, lo: Float, hi: Float) = exp(ln(lo) + (ln(hi) - ln(lo)) * p)

@Composable
private fun Note(text: String) = Text(text, color = Dim, fontSize = 12.sp, modifier = Modifier.padding(vertical = 4.dp))

@Composable
private fun LabeledSlider(label: String, value: String, pos: Float, range: ClosedFloatingPointRange<Float>, onChange: (Float) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.height(36.dp)) {
        Text(label, color = Dim, fontSize = 12.sp, modifier = Modifier.width(58.dp))
        Slider(value = pos.coerceIn(range.start, range.endInclusive), onValueChange = onChange, valueRange = range,
            colors = SliderDefaults.colors(thumbColor = Yellow, activeTrackColor = Yellow),
            modifier = Modifier.weight(1f).testTag("slider-$label"))
        Text(value, color = Color.White, fontSize = 12.sp, textAlign = TextAlign.End, modifier = Modifier.width(62.dp))
    }
}

@Composable
private fun Choice(options: List<String>, selected: Int, onSelect: (Int) -> Unit) {
    Row(Modifier.padding(vertical = 4.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))) {
        options.forEachIndexed { i, o ->
            Text(o, color = if (i == selected) Color.Black else Color.White, fontSize = 13.sp, textAlign = TextAlign.Center,
                modifier = Modifier.background(if (i == selected) Yellow else Color.Transparent)
                    .clickable { onSelect(i) }.padding(horizontal = 14.dp, vertical = 6.dp).testTag("choice-$i"))
        }
    }
}

@Composable
private fun ShutterRow(ui: CameraUiState, c: CameraController) {
    Row(Modifier.fillMaxWidth().height(96.dp).padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) {
            if (ui.afLocked || ui.aeLocked) {
                Text(stringResource(R.string.unlock), color = Yellow, fontSize = 14.sp,
                    modifier = Modifier.clickable { c.unlockTap() }.padding(8.dp).testTag("unlock"))
            }
        }
        val busy = ui.capturing || ui.countdown != null
        Box(Modifier.size(72.dp).clip(CircleShape).border(4.dp, Color.White, CircleShape)
            .clickable(enabled = ui.ready) { if (ui.countdown != null) c.cancelTimer() else c.shutter("button") }
            .testTag("shutter"), contentAlignment = Alignment.Center) {
            Box(Modifier.size(58.dp).clip(CircleShape).background(if (busy) Color.Red else if (ui.ready) Color.White else Dim))
        }
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
            Text(if (ui.settings.timerSeconds == 0) stringResource(R.string.timer_off)
                else stringResource(R.string.timer_seconds, ui.settings.timerSeconds),
                color = Dim, fontSize = 12.sp)
        }
    }
}
