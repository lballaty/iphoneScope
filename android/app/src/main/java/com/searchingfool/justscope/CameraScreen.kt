// File: android/app/src/main/java/com/searchingfool/justscope/CameraScreen.kt
// Description: The justScope Android camera screen (Jetpack Compose), laid out like the iPhone app:
//              - top bar: AF / AE (M) / WB lock indicators, full-screen button, loupe button, ⋯ menu
//                (Grid, Exposure warnings, Night mode (red), Screen off);
//              - the picture: tap to focus/expose and lock (as the Tap setting says), shake dot, histogram and
//                red blown-highlight marks, focus peaking, grid, timer countdown, Steady wait, messages;
//                loupe (4x): drag to move, double-tap to centre, overview box bottom left; a tap in the loupe
//                focuses on exactly that spot;
//              - readout line, tabs Zoom / Focus / Exposure / Colour / Shoot with one fixed-height panel, and
//                the shutter row. Full screen keeps only: leave full screen, loupe, shutter.
//              Night mode turns the whole screen dim red. Controls the camera lacks are not shown.
//              Sized for narrow phones (320 dp wide); nothing scrolls.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.graphics.SurfaceTexture
import android.view.TextureView
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.roundToInt
import kotlin.math.sqrt

private val Yellow = ScopeYellow
private val Panel = Color(0xFF1C1C1E)
private val Dim = Color(0xFF8E8E93)

/** Visible tab names, in the order of CameraSettings.TABS (which stay English: they are stored and used as test tags). */
private val TAB_LABELS = listOf(R.string.tab_zoom, R.string.tab_focus, R.string.tab_exposure, R.string.tab_colour, R.string.tab_shoot)

/** The current view onto the camera picture: in-app zoom (cameras without their own) times the loupe. */
private fun pictureView(ui: CameraUiState): PictureView {
    val s = ui.settings
    val sw = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) s.zoom else 1f
    return if (s.loupe) PictureView.of(s.loupeX, s.loupeY, sw * CameraSettings.LOUPE_SCALE) else PictureView.of(0.5f, 0.5f, sw)
}

@Composable
fun CameraScreen(controller: CameraController) {
    val ui by controller.state.collectAsStateWithLifecycle()
    val s = ui.settings
    val caps = ui.caps
    var screenOff by remember { mutableStateOf(false) }

    LaunchedEffect(ui.message) {
        if (ui.message != null && ui.error == null) { delay(2500); controller.dismissMessage() }
    }

    // testTagsAsResourceId: device tests find controls by name (adb uiautomator), not by screen position.
    @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
    Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }.drawWithContent {
        drawContent()
        if (s.nightMode) {
            // Keep only red, dimmed, so eyes stay adjusted to the dark.
            drawRect(Color(0xFFFF0000), blendMode = BlendMode.Multiply)
            drawRect(Color.Black.copy(alpha = 0.35f))
        }
    }) {
        Column(Modifier.fillMaxSize().background(Color.Black).systemBarsPadding()) {
            if (!s.fullScreen) TopBar(ui, controller, onScreenOff = { screenOff = true })
            Picture(ui, controller, Modifier.weight(1f).fillMaxWidth())
            if (!s.fullScreen) {
                Readout(ui)
                Tabs(s.tab) { t -> controller.updateSettings { it.copy(tab = t) } }
                Box(Modifier.fillMaxWidth().height(136.dp).background(Panel).padding(horizontal = 12.dp, vertical = 4.dp)) {
                    if (caps != null) ControlPanel(ui, caps, controller)
                }
            }
            ShutterRow(ui, controller)
        }
        if (screenOff) {
            Box(Modifier.fillMaxSize().background(Color.Black).clickable { screenOff = false }.testTag("screen-off"))
        }
    }
}

@Composable
private fun TopBar(ui: CameraUiState, c: CameraController, onScreenOff: () -> Unit) {
    val s = ui.settings
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().height(44.dp).padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Indicator("AF", ui.afLocked || s.focusMode == FocusMode.MANUAL)
        Indicator(if (s.exposureMode == ExposureMode.MANUAL) "M" else "AE", ui.aeLocked || s.exposureMode == ExposureMode.MANUAL)
        Indicator("WB", s.wbLocked)
        Spacer(Modifier.weight(1f))
        FullScreenIcon(enter = true, modifier = Modifier.clickable { c.updateSettings { it.copy(fullScreen = true) } }
            .padding(8.dp).testTag("fullscreen"))
        Icon(Icons.Default.Search, stringResource(R.string.loupe), tint = if (s.loupe) Yellow else Color.White,
            modifier = Modifier.clickable { c.updateSettings { it.copy(loupe = !it.loupe) } }.padding(8.dp).testTag("loupe"))
        Box {
            Icon(Icons.Default.MoreVert, stringResource(R.string.more), tint = Color.White,
                modifier = Modifier.clickable { menu = true }.padding(8.dp).testTag("menu"))
            @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false },
                modifier = Modifier.semantics { testTagsAsResourceId = true }) {
                MenuToggle(stringResource(R.string.menu_grid), s.grid, "menu-grid") { menu = false; c.updateSettings { it.copy(grid = !it.grid) } }
                MenuToggle(stringResource(R.string.menu_warnings), s.exposureWarnings, "menu-warnings") {
                    menu = false; c.updateSettings { it.copy(exposureWarnings = !it.exposureWarnings) }
                }
                MenuToggle(stringResource(R.string.menu_night), s.nightMode, "menu-night") {
                    menu = false; c.updateSettings { it.copy(nightMode = !it.nightMode) }
                }
                DropdownMenuItem(text = { Text(stringResource(R.string.menu_screen_off)) },
                    onClick = { menu = false; onScreenOff() }, modifier = Modifier.testTag("menu-screen-off"))
            }
        }
    }
}

@Composable
private fun MenuToggle(label: String, on: Boolean, tag: String, onClick: () -> Unit) {
    DropdownMenuItem(text = { Text((if (on) "✓  " else "     ") + label) }, onClick = onClick, modifier = Modifier.testTag(tag))
}

@Composable
private fun FullScreenIcon(enter: Boolean, modifier: Modifier = Modifier) {
    Canvas(modifier.size(22.dp)) {
        val w = size.width; val k = w * 0.32f; val st = Stroke(2.2f)
        val col = Color.White
        // Four corner brackets: pointing out (enter) or in (leave).
        val corners = listOf(Offset(0f, 0f) to Offset(1f, 1f), Offset(w, 0f) to Offset(-1f, 1f),
            Offset(0f, w) to Offset(1f, -1f), Offset(w, w) to Offset(-1f, -1f))
        corners.forEach { (p, d) ->
            val o = if (enter) p else Offset(p.x + d.x * k, p.y + d.y * k)
            val sx = if (enter) d.x else -d.x; val sy = if (enter) d.y else -d.y
            drawLine(col, o, Offset(o.x + sx * k, o.y), st.width)
            drawLine(col, o, Offset(o.x, o.y + sy * k), st.width)
        }
    }
}

@Composable
private fun Indicator(label: String, on: Boolean) {
    Text(label, color = if (on) Yellow else Dim, fontSize = 14.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(end = 12.dp).testTag("ind-$label"))
}

@Composable
private fun Picture(ui: CameraUiState, c: CameraController, modifier: Modifier) {
    val s = ui.settings
    val caps = ui.caps
    val view = pictureView(ui)
    val currentView by rememberUpdatedState(view)
    val currentUi by rememberUpdatedState(ui)
    LaunchedEffect(view) { c.visibleArea = floatArrayOf(view.x0, view.y0, view.x1, view.y1) }

    BoxWithConstraints(modifier, contentAlignment = Alignment.Center) {
        Box(Modifier.aspectRatio(3f / 4f, matchHeightConstraintsFirst = true).clipToBounds()) {
            AndroidView(
                modifier = Modifier.fillMaxSize().graphicsLayer {
                    scaleX = view.scale; scaleY = view.scale
                    translationX = -(view.cx - 0.5f) * size.width * view.scale
                    translationY = -(view.cy - 0.5f) * size.height * view.scale
                }.testTag("preview"),
                factory = { ctx ->
                    TextureView(ctx).apply {
                        surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                            override fun onSurfaceTextureAvailable(st: SurfaceTexture, w: Int, h: Int) = c.onSurfaceAvailable(st)
                            override fun onSurfaceTextureSizeChanged(st: SurfaceTexture, w: Int, h: Int) {}
                            override fun onSurfaceTextureDestroyed(st: SurfaceTexture): Boolean { c.onSurfaceDestroyed(); return true }
                            override fun onSurfaceTextureUpdated(st: SurfaceTexture) {}
                        }
                    }
                },
            )
            Canvas(Modifier.fillMaxSize()
                .pointerInput(Unit) {
                    detectTapGestures(
                        onTap = { p ->
                            val (u, v) = currentView.toPicture(p.x, p.y, size.width.toFloat(), size.height.toFloat())
                            c.tapToFocus(u, v)
                        },
                        onDoubleTap = {
                            if (currentUi.settings.loupe) c.updateSettings { it.copy(loupeX = 0.5f, loupeY = 0.5f) }
                        },
                    )
                }
                .pointerInput(Unit) {
                    detectDragGestures { change, drag ->
                        if (!currentUi.settings.loupe) return@detectDragGestures
                        change.consume()
                        val v = currentView
                        // The picture follows the finger, so the area moves the other way; stops at the edges.
                        val next = PictureView.of(v.cx - drag.x / (size.width * v.scale), v.cy - drag.y / (size.height * v.scale), v.scale)
                        c.updateSettings { it.copy(loupeX = next.cx, loupeY = next.cy) }
                    }
                }
                .testTag("picture")) {
                if (s.exposureWarnings) ui.frameStats?.let { drawBlown(it.blownMask, view) }
                if (s.peaking) { val m = ui.peakMask; val a = ui.peakArea; if (m != null && a != null) drawPeaking(m, a, view) }
                if (s.grid) drawGrid()
                ui.tapPoint?.let { (u, v) -> drawTapSquare(u, v, view) }
            }
            Column(Modifier.align(Alignment.TopStart).padding(8.dp)) {
                ShakeDot(ui.shake)
                if (ui.waitingSteady) Badge(stringResource(R.string.waiting_steady), Yellow)
            }
            if (s.exposureWarnings) ui.frameStats?.let { Histogram(it, Modifier.align(Alignment.TopEnd).padding(6.dp)) }
            if (s.loupe) {
                LoupeOverview(ui.frameStats, view, Modifier.align(Alignment.BottomStart).padding(6.dp))
                Text("4×", color = Yellow, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.BottomEnd).padding(8.dp))
            }
            ui.countdown?.let {
                Text("$it", color = Color.White, fontSize = 96.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.Center).clickable { c.cancelTimer() }.testTag("countdown"))
            }
            val banner = ui.error ?: ui.message ?: if (caps != null && !ui.ready) stringResource(R.string.starting_camera) else null
            if (banner != null) {
                Text(banner, color = Color.White, fontSize = 13.sp,
                    modifier = Modifier.align(Alignment.TopCenter).padding(top = 30.dp, start = 8.dp, end = 8.dp)
                        .background(if (ui.error != null) Color(0xCCB00020) else Color(0xAA000000), RoundedCornerShape(8.dp))
                        .clickable { c.dismissMessage() }.padding(horizontal = 10.dp, vertical = 6.dp)
                        .testTag("banner"))
            }
        }
    }
}

@Composable
private fun Badge(text: String, color: Color) {
    Text(text, color = color, fontSize = 12.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(top = 4.dp).background(Color(0x99000000), RoundedCornerShape(4.dp)).padding(horizontal = 6.dp, vertical = 2.dp))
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
        modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp).testTag("readout"))
}

@Composable
private fun Tabs(selected: Int, onSelect: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth().background(Panel)) {
        CameraSettings.TABS.forEachIndexed { i, name ->
            Text(stringResource(TAB_LABELS[i]), color = if (i == selected) Yellow else Color.White, fontSize = 13.sp,
                textAlign = TextAlign.Center, maxLines = 1,
                modifier = Modifier.weight(1f).clickable { onSelect(i) }.padding(vertical = 9.dp).testTag("tab-$name"))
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
                else LabeledSlider(stringResource(R.string.zoom), String.format(java.util.Locale.US, "%.1fx", s.zoom), s.zoom, 1f..caps.zoomMax, "zoom") { v ->
                    c.updateSettings { it.copy(zoom = v) }
                }
            }
            "Focus" -> FocusPanel(ui, caps, c)
            "Exposure" -> ExposurePanel(ui, caps, c)
            "Colour" -> {
                Text(stringResource(R.string.white_balance), color = Dim, fontSize = 12.sp)
                if (!caps.awbLock) Note(stringResource(R.string.no_wb_lock))
                else Choice(listOf(stringResource(R.string.auto), stringResource(R.string.locked)), if (s.wbLocked) 1 else 0, "wb") { i ->
                    c.updateSettings { it.copy(wbLocked = i == 1) }
                }
            }
            "Shoot" -> {
                Text(stringResource(R.string.timer), color = Dim, fontSize = 12.sp)
                val off = stringResource(R.string.off)
                val steady = "✋ " + stringResource(R.string.steady)
                val labels = CameraSettings.TIMER_CHOICES.map {
                    when (it) { 0 -> off; CameraSettings.STEADY -> steady; else -> stringResource(R.string.seconds, it) }
                }
                Choice(labels, CameraSettings.TIMER_CHOICES.indexOf(s.timerSeconds), "timer") { i ->
                    c.updateSettings { it.copy(timerSeconds = CameraSettings.TIMER_CHOICES[i]) }
                }
                Note(stringResource(R.string.volume_note))
            }
        }
    }
}

@Composable
private fun FocusPanel(ui: CameraUiState, caps: CameraCaps, c: CameraController) {
    val s = ui.settings
    Row(verticalAlignment = Alignment.CenterVertically) {
        Choice(autoManual(caps.manualFocus), if (s.focusMode == FocusMode.AUTO) 0 else 1, "focus") { i ->
            c.updateSettings { it.copy(focusMode = if (i == 0) FocusMode.AUTO else FocusMode.MANUAL,
                focusDiopters = if (i == 1) (ui.readout.focusDiopters ?: it.focusDiopters) else it.focusDiopters) }
        }
        Spacer(Modifier.width(8.dp))
        SmallButton(stringResource(R.string.af_centre), "af-centre") { c.afCentre() }
        SmallButton(stringResource(R.string.all_auto), "all-auto") { c.allAuto() }
    }
    if (s.focusMode == FocusMode.MANUAL) {
        // Square-root scale: fine steps near infinity, where a scope is focused.
        val p = if (caps.minFocusDiopters > 0) sqrt(s.focusDiopters / caps.minFocusDiopters) else 0f
        LabeledSlider(stringResource(R.string.distance), CameraMath.focusText(s.focusDiopters), p, 0f..1f, "focus") { v ->
            c.updateSettings { it.copy(focusDiopters = v * v * caps.minFocusDiopters) }
        }
    } else {
        Note(stringResource(if (ui.afLocked) R.string.focus_locked_note else R.string.focus_tap_note))
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        if (caps.manualFocus) {
            // A very small step: 1/400 of the focus range, about the depth of field through a scope.
            val step = caps.minFocusDiopters / 400f
            SmallButton("−", "focus-minus") { c.nudgeFocus(step) }   // − = nearer (more diopters)
            SmallButton("+", "focus-plus") { c.nudgeFocus(-step) }   // + = further
            SmallButton("∞", "focus-inf") { c.nudgeFocus(null, infinity = true) }
            Spacer(Modifier.width(6.dp))
        }
        Toggle(stringResource(R.string.peaking), s.peaking, "peaking") { c.updateSettings { it.copy(peaking = !it.peaking) } }
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.tap), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
        val modes = TapMode.entries
        Choice(listOf(stringResource(R.string.tap_focus_expo), stringResource(R.string.tap_focus), stringResource(R.string.tap_expo)),
            modes.indexOf(s.tapMode), "tap") { i -> c.updateSettings { it.copy(tapMode = modes[i]) } }
    }
}

@Composable
private fun ExposurePanel(ui: CameraUiState, caps: CameraCaps, c: CameraController) {
    val s = ui.settings
    Row(verticalAlignment = Alignment.CenterVertically) {
        Choice(autoManual(caps.manualExposure), if (s.exposureMode == ExposureMode.AUTO) 0 else 1, "exposure") { i ->
            c.updateSettings {
                if (i == 0) it.copy(exposureMode = ExposureMode.AUTO)
                else it.copy(exposureMode = ExposureMode.MANUAL,
                    iso = ui.readout.iso ?: it.iso, exposureNs = ui.readout.exposureNs ?: it.exposureNs)
            }
        }
        if (s.exposureMode == ExposureMode.AUTO) {
            Spacer(Modifier.width(8.dp))
            if (caps.aeLock) SmallButton(stringResource(if (ui.aeLocked) R.string.unlock_ae else R.string.lock_ae), "ae-lock") { c.setAeLock(!ui.aeLocked) }
            if (caps.evMax > caps.evMin) SmallButton(stringResource(R.string.ev_zero), "ev-zero") { c.updateSettings { it.copy(evIndex = 0) } }
        }
    }
    if (s.exposureMode == ExposureMode.MANUAL) {
        val isoP = logPos(s.iso.toFloat(), caps.isoMin.toFloat(), caps.isoMax.toFloat())
        LabeledSlider(stringResource(R.string.iso), "${s.iso}", isoP, 0f..1f, "iso") { v ->
            c.updateSettings { it.copy(iso = logVal(v, caps.isoMin.toFloat(), caps.isoMax.toFloat()).roundToInt()) }
        }
        LabeledSlider(stringResource(R.string.shutter), CameraMath.shutterText(s.exposureNs),
            CameraMath.sliderFromShutter(s.exposureNs, caps.exposureMinNs, caps.exposureMaxNs), 0f..1f, "shutter") { v ->
            c.updateSettings { it.copy(exposureNs = CameraMath.shutterFromSlider(v, caps.exposureMinNs, caps.exposureMaxNs)) }
        }
    } else {
        if (caps.evMax > caps.evMin) {
            LabeledSlider(stringResource(R.string.ev), String.format(java.util.Locale.US, "%+.1f", s.evIndex * caps.evStep), s.evIndex.toFloat(),
                caps.evMin.toFloat()..caps.evMax.toFloat(), "ev") { v -> c.updateSettings { it.copy(evIndex = v.roundToInt()) } }
        }
        val r = ui.readout
        if (r.exposureNs != null && r.iso != null) Note(stringResource(R.string.exposure_now, CameraMath.shutterText(r.exposureNs), r.iso))
    }
}

@Composable
private fun autoManual(manualAvailable: Boolean): List<String> =
    if (manualAvailable) listOf(stringResource(R.string.auto), stringResource(R.string.manual))
    else listOf(stringResource(R.string.auto))

private fun logPos(v: Float, lo: Float, hi: Float) = if (hi <= lo) 0f else ((ln(v) - ln(lo)) / (ln(hi) - ln(lo))).coerceIn(0f, 1f)
private fun logVal(p: Float, lo: Float, hi: Float) = exp(ln(lo) + (ln(hi) - ln(lo)) * p)

@Composable
private fun Note(text: String) = Text(text, color = Dim, fontSize = 12.sp, maxLines = 2, modifier = Modifier.padding(vertical = 2.dp))

@Composable
private fun SmallButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = Color.White, fontSize = 13.sp, textAlign = TextAlign.Center,
        modifier = Modifier.padding(end = 6.dp).border(1.dp, Dim, RoundedCornerShape(8.dp)).clip(RoundedCornerShape(8.dp))
            .clickable(onClick = onClick).padding(horizontal = 10.dp, vertical = 4.dp).testTag(tag))
}

@Composable
private fun Toggle(label: String, on: Boolean, tag: String, onClick: () -> Unit) {
    Text(label, color = if (on) Color.Black else Color.White, fontSize = 13.sp,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))
            .background(if (on) Yellow else Color.Transparent).clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 4.dp).testTag(tag))
}

@Composable
private fun LabeledSlider(label: String, value: String, pos: Float, range: ClosedFloatingPointRange<Float>, tag: String, onChange: (Float) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.height(32.dp)) {
        Text(label, color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.width(62.dp))
        Slider(value = pos.coerceIn(range.start, range.endInclusive), onValueChange = onChange, valueRange = range,
            colors = SliderDefaults.colors(thumbColor = Yellow, activeTrackColor = Yellow),
            modifier = Modifier.weight(1f).testTag("slider-$tag"))
        Text(value, color = Color.White, fontSize = 12.sp, textAlign = TextAlign.End, modifier = Modifier.width(58.dp))
    }
}

@Composable
private fun Choice(options: List<String>, selected: Int, tag: String, onSelect: (Int) -> Unit) {
    Row(Modifier.padding(vertical = 3.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))) {
        options.forEachIndexed { i, o ->
            Text(o, color = if (i == selected) Color.Black else Color.White, fontSize = 13.sp, textAlign = TextAlign.Center, maxLines = 1,
                modifier = Modifier.background(if (i == selected) Yellow else Color.Transparent)
                    .clickable { onSelect(i) }.padding(horizontal = 10.dp, vertical = 5.dp).testTag("$tag-$i"))
        }
    }
}

@Composable
private fun ShutterRow(ui: CameraUiState, c: CameraController) {
    val s = ui.settings
    Row(Modifier.fillMaxWidth().height(92.dp).padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
            if (s.fullScreen) {
                FullScreenIcon(enter = false, modifier = Modifier.clickable { c.updateSettings { it.copy(fullScreen = false) } }
                    .padding(8.dp).testTag("leave-fullscreen"))
                Icon(Icons.Default.Search, stringResource(R.string.loupe), tint = if (s.loupe) Yellow else Color.White,
                    modifier = Modifier.clickable { c.updateSettings { it.copy(loupe = !it.loupe) } }.padding(8.dp).testTag("loupe-fs"))
            } else if (ui.afLocked || ui.aeLocked) {
                Text(stringResource(R.string.unlock), color = Yellow, fontSize = 14.sp,
                    modifier = Modifier.clickable { c.unlockTap() }.padding(8.dp).testTag("unlock"))
            }
        }
        val busy = ui.capturing || ui.countdown != null || ui.waitingSteady
        Box(Modifier.size(72.dp).clip(CircleShape).border(4.dp, Color.White, CircleShape)
            .clickable(enabled = ui.ready) { if (ui.countdown != null || ui.waitingSteady) c.cancelTimer() else c.shutter("button") }
            .testTag("shutter"), contentAlignment = Alignment.Center) {
            Box(Modifier.size(58.dp).clip(CircleShape).background(if (busy) Color.Red else if (ui.ready) Color.White else Dim))
            if (ui.waitingSteady) Text("✋", fontSize = 26.sp)
        }
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
            if (!s.fullScreen) {
                Text(when (s.timerSeconds) {
                    0 -> stringResource(R.string.timer_off)
                    CameraSettings.STEADY -> "✋ " + stringResource(R.string.steady)
                    else -> stringResource(R.string.timer_seconds, s.timerSeconds)
                }, color = Dim, fontSize = 12.sp)
            }
        }
    }
}
