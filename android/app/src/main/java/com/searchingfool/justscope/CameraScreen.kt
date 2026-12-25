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
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.ui.graphics.asImageBitmap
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
// Same order as TABS (Focus, Exposure, Colour, Zoom, Shoot): found 2026-12-24 still in the old Zoom-first order,
// so the Focus panel sat under a "Zoom" label.
private val TAB_LABELS = listOf(R.string.tab_focus, R.string.tab_exposure, R.string.tab_colour, R.string.tab_zoom, R.string.tab_shoot)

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
    // Screen off is kept between launches (as on the iPhone).
    val screenOff = s.screenOff
    var moreCard by remember { mutableStateOf(false) }
    var repeatCard by remember { mutableStateOf(false) }
    var review by remember { mutableStateOf<android.net.Uri?>(null) }
    var setupsOpen by remember { mutableStateOf(false) }
    var aboutOpen by remember { mutableStateOf(false) }
    var manualOpen by remember { mutableStateOf(false) }
    val warnings by controller.warnings.warnings.collectAsStateWithLifecycle()
    val hot = warnings.any { it.kind == WarnKind.HEAT }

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
            if (!s.fullScreen) TopBar(ui, controller, onScreenOff = { controller.updateSettings { it.copy(screenOff = true) } }, onSetups = { setupsOpen = true },
                onAbout = { aboutOpen = true }, onManual = { manualOpen = true })
            Picture(ui, controller, Modifier.weight(1f).fillMaxWidth(), warnings, hot,
                moreCard = moreCard && !s.fullScreen, onCloseMore = { moreCard = false },
                repeatCard = repeatCard && !s.fullScreen, onCloseRepeat = { repeatCard = false })
            if (!s.fullScreen) {
                Readout(ui)
                Tabs(s.tab) { t -> moreCard = false; repeatCard = false; controller.updateSettings { it.copy(tab = t) } }
                Box(Modifier.fillMaxWidth().height(136.dp).background(Panel).padding(horizontal = 12.dp, vertical = 4.dp)) {
                    if (caps != null) ControlPanel(ui, caps, controller, onMore = { repeatCard = false; moreCard = !moreCard },
                        onRepeat = { moreCard = false; repeatCard = !repeatCard })
                }
            }
            ShutterRow(ui, controller, onReview = { review = it })
        }
        review?.let { uri -> ReviewRoot(startUri = uri, onClose = { review = null }) }
        if (setupsOpen) SetupsScreen(controller) { setupsOpen = false }
        if (aboutOpen) AboutScreen { aboutOpen = false }
        if (manualOpen) ManualScreen { manualOpen = false }
        RemoteHost(controller.remote)
        if (screenOff) {
            Box(Modifier.fillMaxSize().background(Color.Black).clickable { controller.updateSettings { it.copy(screenOff = false) } }.testTag("screen-off"))
        }
    }
}

@Composable
private fun TopBar(ui: CameraUiState, c: CameraController, onScreenOff: () -> Unit, onSetups: () -> Unit, onAbout: () -> Unit,
                   onManual: () -> Unit) {
    val s = ui.settings
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().height(44.dp).padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Indicator("AF", ui.afLocked || s.focusMode == FocusMode.MANUAL)
        Indicator(if (s.exposureMode == ExposureMode.MANUAL) "M" else "AE", ui.aeLocked || s.exposureMode == ExposureMode.MANUAL)
        Indicator("WB", s.wbLocked)
        // Setups: the framing in use (or "Setups"), with an orange dot when a setting changed since loading.
        val setups by c.setups.collectAsStateWithLifecycle()
        val changed = remember(setups, s) { !c.setupChanges().isNullOrEmpty() }
        Row(Modifier.weight(1f).clip(RoundedCornerShape(8.dp)).clickable(onClick = onSetups).padding(horizontal = 6.dp, vertical = 6.dp)
            .testTag("setups-open"), verticalAlignment = Alignment.CenterVertically) {
            Text(setups.framingInUse ?: stringResource(R.string.setups), color = Color.White, fontSize = 13.sp, maxLines = 1,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
            if (changed) Box(Modifier.padding(start = 4.dp).size(8.dp).background(Color(0xFFFF9F0A), CircleShape).testTag("setups-dot"))
        }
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
                val context = androidx.compose.ui.platform.LocalContext.current
                DropdownMenuItem(text = { Text("     " + stringResource(R.string.send_diagnostics)) }, modifier = Modifier.testTag("menu-diagnostics"),
                    onClick = {
                        menu = false
                        DiagnosticsSend.intent(context)?.let { runCatching { context.startActivity(it) } }
                    })
                DropdownMenuItem(text = { Text("     " + stringResource(R.string.remote_menu)) }, modifier = Modifier.testTag("menu-remote"),
                    onClick = { menu = false; c.remote.openSheet() })
                DropdownMenuItem(text = { Text("     " + stringResource(R.string.manual_title)) }, modifier = Modifier.testTag("menu-manual"),
                    onClick = { menu = false; onManual() })
                DropdownMenuItem(text = { Text("     " + stringResource(R.string.about)) }, modifier = Modifier.testTag("menu-about"),
                    onClick = { menu = false; onAbout() })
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
private fun Picture(ui: CameraUiState, c: CameraController, modifier: Modifier, warnings: List<PhoneWarning>, hot: Boolean,
                    moreCard: Boolean, onCloseMore: () -> Unit, repeatCard: Boolean, onCloseRepeat: () -> Unit) {
    val s = ui.settings
    val caps = ui.caps
    val view = pictureView(ui)
    // Enhanced live view: the picture adjustments on the GPU; off while the phone is hot (it heats the phone most).
    val enhanced = s.enhancedView && !hot && !s.adjustments.isNeutral
    val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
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
                update = { tv ->
                    val camW = caps?.previewSize?.height ?: 1080  // portrait: the camera's short side runs across
                    // The effect runs in the view's own pixels, before the zoom/loupe scaling of graphicsLayer.
                    AdjustShader.apply(tv, if (enhanced) s.adjustments else null, dark, tv.width.toFloat() / camW)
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
                ui.recordingSince?.let { RecBadge(it) }
                when (ui.triggerState) {
                    TriggerState.ARMED -> Badge(stringResource(R.string.armed_badge), Yellow)
                    TriggerState.PAUSED -> Badge(stringResource(R.string.paused_badge), Color(0xFFFF9F0A))
                    else -> {}
                }
                if (ui.waitingSteady) Badge(stringResource(R.string.waiting_steady), Yellow)
                PhoneWarnings(warnings)
            }
            if (repeatCard) RepeatCard(s, c, onCloseRepeat, Modifier.align(Alignment.BottomCenter))
            ui.repeatStatus?.let { RepeatLine(it, Modifier.align(Alignment.BottomCenter).padding(bottom = 6.dp)) }
            if (moreCard && caps != null) {
                when (CameraSettings.TABS[s.tab]) {
                    "Colour" -> AdjustCard(s, c, onCloseMore, Modifier.align(Alignment.BottomCenter))
                    "Shoot" -> ShootCard(s, caps, ui.darkInfo, c, onCloseMore, Modifier.align(Alignment.BottomCenter))
                }
            }
            if (s.exposureWarnings) ui.frameStats?.let { Histogram(it, Modifier.align(Alignment.TopEnd).padding(6.dp)) }
            if (s.loupe) {
                LoupeOverview(ui.frameStats, view, Modifier.align(Alignment.BottomStart).padding(6.dp))
                Text("4×", color = Yellow, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.BottomEnd).padding(8.dp))
            }
            // Scope focus helper strip (bar, best mark, hint) over the bottom of the picture; else the loupe's focus
            // number (tap starts the best again).
            if (ui.scopeFocusOn) ScopeFocusStrip(ui, onDone = if (s.fullScreen || CameraSettings.TABS[s.tab] != "Focus") ({ c.stopScopeFocus("strip Done") }) else null,
                modifier = Modifier.align(Alignment.BottomCenter))
            else if (s.loupe) ui.focusReading?.let { r ->
                Text(focusNumberText(r.score, r.best, r.starSize), color = Color.White, fontSize = 12.sp, maxLines = 1,
                    modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 34.dp)
                        .background(if (r.atBest) Color(0xCC1E7A35) else Color(0xAA000000), RoundedCornerShape(6.dp))
                        .clickable { c.resetFocusBest() }.padding(horizontal = 8.dp, vertical = 3.dp).testTag("focus-number"))
            }
            ui.countdown?.let {
                Text("$it", color = Color.White, fontSize = 96.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.Center).clickable { c.cancelTimer() }.testTag("countdown"))
            }
            // A camera profile in use (emulator testing) is always visible, so screenshots can't be mistaken for a phone.
            ui.profileName?.let {
                Text(stringResource(R.string.profile_in_use, it), color = Color.Black, fontSize = 10.sp, maxLines = 1,
                    modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 2.dp)
                        .background(Color(0xCCFF9F0A), RoundedCornerShape(4.dp)).padding(horizontal = 6.dp).testTag("profile"))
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

/** "Focus 42 · best 45 · star 3.1 px" in the app's language (one decimal under 10, as the iPhone). */
@Composable
private fun focusNumberText(score: Double, best: Double, star: Double?): String {
    fun n(v: Double) = if (v < 10) String.format("%.1f", v) else String.format("%.0f", v)
    return when {
        star != null -> stringResource(R.string.focus_number_star, n(score), n(best), String.format("%.1f", star))
        best > 0 -> stringResource(R.string.focus_number_best, n(score), n(best))
        else -> stringResource(R.string.focus_number, n(score))
    }
}

/** The scope focus helper's strip: bar with the best mark, the hint, and Done when the Focus tab is not showing. */
@Composable
private fun ScopeFocusStrip(ui: CameraUiState, onDone: (() -> Unit)?, modifier: Modifier) {
    val r = ui.helperReading
    Row(modifier.fillMaxWidth().background(Color(0xCC000000)).padding(horizontal = 8.dp).height(34.dp).testTag("scope-focus-strip"),
        verticalAlignment = Alignment.CenterVertically) {
        if (r != null) {
            val bar = FocusFeedback.bar(r)
            Canvas(Modifier.width(60.dp).height(7.dp).testTag("scope-focus-bar")) {
                drawRoundRect(Color(0x55FFFFFF), cornerRadius = androidx.compose.ui.geometry.CornerRadius(size.height / 2))
                drawRoundRect(Yellow, size = size.copy(width = size.width * bar.fill.toFloat().coerceIn(0f, 1f)),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(size.height / 2))
                bar.bestMark?.let { m -> val x = (size.width - 2f) * m.toFloat().coerceIn(0f, 1f); drawRect(Color.White, Offset(x, 0f), size.copy(width = 2f)) }
            }
            Spacer(Modifier.width(8.dp))
        }
        Text(if (r == null) stringResource(R.string.focus_waiting) else stringResource(when (r.hint) {
                FocusHint.STARTING -> R.string.hint_starting
                FocusHint.SHARPER -> R.string.hint_sharper
                FocusHint.WORSE -> R.string.hint_worse
                FocusHint.PAST_BEST -> R.string.hint_past_best
                FocusHint.AT_BEST -> R.string.hint_at_best
            }), color = Color.White, fontSize = 12.sp, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).testTag("scope-focus-hint"))
        onDone?.let { SmallButton(stringResource(R.string.done), "scope-focus-strip-done", it) }
    }
}

/** REC with the running time, updated every second. */
@Composable
private fun RecBadge(since: Long) {
    var now by remember { mutableStateOf(android.os.SystemClock.elapsedRealtime()) }
    LaunchedEffect(since) { while (true) { now = android.os.SystemClock.elapsedRealtime(); delay(500) } }
    val secs = ((now - since) / 1000).coerceAtLeast(0)
    Text("REC ${secs / 60}:${"%02d".format(secs % 60)}", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(top = 4.dp).background(Color(0xDDFF3B30), RoundedCornerShape(4.dp))
            .padding(horizontal = 6.dp, vertical = 2.dp).testTag("rec"))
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
private fun ControlPanel(ui: CameraUiState, caps: CameraCaps, c: CameraController, onMore: () -> Unit, onRepeat: () -> Unit) {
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
            "Colour" -> ColourPanel(ui, caps, c, onMore)
            "Shoot" -> {
                // Five modes and More… on one row: on a narrow phone (320 dp, Czech) the modes get tighter and More…
                // becomes "⋯", as the iPhone does when the labels need the room.
                BoxWithConstraints(Modifier.fillMaxWidth()) {
                    val narrow = maxWidth < 360.dp
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        val modes = ShootMode.entries
                        Choice(listOf(stringResource(R.string.mode_single), stringResource(R.string.mode_burst),
                            stringResource(R.string.mode_stack), stringResource(R.string.mode_video), stringResource(R.string.mode_lucky)),
                            modes.indexOf(s.shootMode), "mode", compact = narrow) { i ->
                            c.updateSettings { it.copy(shootMode = modes[i]) }
                        }
                        Spacer(Modifier.width(if (narrow) 4.dp else 6.dp))
                        SmallButton(if (narrow) "⋯" else stringResource(R.string.more_card), "shoot-more", onMore)
                    }
                }
                Text(stringResource(R.string.timer), color = Dim, fontSize = 12.sp)
                val off = stringResource(R.string.off)
                val steady = "✋ " + stringResource(R.string.steady)
                val labels = CameraSettings.TIMER_CHOICES.map {
                    when (it) { 0 -> off; CameraSettings.STEADY -> steady; else -> stringResource(R.string.seconds, it) }
                }
                Choice(labels, CameraSettings.TIMER_CHOICES.indexOf(s.timerSeconds), "timer") { i ->
                    c.updateSettings { it.copy(timerSeconds = CameraSettings.TIMER_CHOICES[i]) }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (s.shootMode != ShootMode.VIDEO) {
                        Toggle("${stringResource(R.string.repeat)} …", s.repeatOn, "repeat", onRepeat)
                        Spacer(Modifier.width(6.dp))
                    }
                    // Trigger sensitivity: a tap steps Off → Low → Med → High → Off.
                    val sens = TriggerSensitivity.entries
                    val sensLabel = when (s.trigger) {
                        TriggerSensitivity.OFF -> stringResource(R.string.off)
                        TriggerSensitivity.LOW -> stringResource(R.string.trigger_low)
                        TriggerSensitivity.MED -> stringResource(R.string.trigger_med)
                        TriggerSensitivity.HIGH -> stringResource(R.string.trigger_high)
                    }
                    SmallButton("${stringResource(R.string.trigger)}: $sensLabel", "trigger") {
                        c.updateSettings { it.copy(trigger = sens[(sens.indexOf(it.trigger) + 1) % sens.size]) }
                    }
                    if (s.trigger != TriggerSensitivity.OFF) {
                        Toggle(stringResource(R.string.armed), s.armed, "armed") { c.updateSettings { it.copy(armed = !it.armed) } }
                    }
                }
            }
        }
    }
}

/** Colour tab: White balance (Auto / Lock / Manual with Temp and Tint) or Picture (Haze, Enhanced/Original, More…). */
@Composable
private fun ColourPanel(ui: CameraUiState, caps: CameraCaps, c: CameraController, onMore: () -> Unit) {
    val s = ui.settings
    Choice(listOf(stringResource(R.string.white_balance), stringResource(R.string.picture)), s.colourView, "colour-view") { i ->
        c.updateSettings { it.copy(colourView = i) }
    }
    if (s.colourView == 0) {
        val options = buildList {
            add(stringResource(R.string.auto))
            if (caps.awbLock) add(stringResource(R.string.wb_lock))
            if (caps.manualWb) add(stringResource(R.string.manual))
        }
        val modes = buildList { add("auto"); if (caps.awbLock) add("lock"); if (caps.manualWb) add("manual") }
        val current = when { s.wbManual -> "manual"; s.wbLocked -> "lock"; else -> "auto" }
        Choice(options, modes.indexOf(current).coerceAtLeast(0), "wb") { i ->
            val m = modes[i]
            c.updateSettings {
                // Manual starts from the temperature Auto measured, so the picture does not jump.
                it.copy(wbLocked = m == "lock", wbManual = m == "manual",
                    wbKelvin = if (m == "manual" && !it.wbManual) (ui.readout.kelvin ?: it.wbKelvin) else it.wbKelvin)
            }
        }
        if (s.wbManual) {
            LabeledSlider(stringResource(R.string.temp), "${s.wbKelvin}K", s.wbKelvin.toFloat(),
                WhiteBalance.KELVIN_MIN.toFloat()..WhiteBalance.KELVIN_MAX.toFloat(), "temp") { v ->
                c.updateSettings { it.copy(wbKelvin = (v / 50).roundToInt() * 50) }
            }
            LabeledSlider(stringResource(R.string.tint), String.format(java.util.Locale.US, "%+d", s.wbTint), s.wbTint.toFloat(),
                -WhiteBalance.TINT_RANGE.toFloat()..WhiteBalance.TINT_RANGE.toFloat(), "tint") { v ->
                c.updateSettings { it.copy(wbTint = v.roundToInt()) }
            }
        } else {
            ui.readout.kelvin?.let { Note(stringResource(R.string.measured_k, it)) }
            if (!caps.manualWb) Note(stringResource(R.string.no_manual_wb))
        }
    } else {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.haze), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
            Choice(listOf(stringResource(R.string.off), stringResource(R.string.haze_low), stringResource(R.string.haze_high)), s.haze, "haze") { i ->
                c.updateSettings { it.copy(haze = i) }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Choice(listOf(stringResource(R.string.enhanced), stringResource(R.string.original)), if (s.enhancedView) 0 else 1, "view") { i ->
                c.updateSettings { it.copy(enhancedView = i == 0) }
            }
            Spacer(Modifier.width(8.dp))
            SmallButton(stringResource(R.string.more_card), "adjust-more", onMore)
        }
        Note(listOf("${stringResource(R.string.detail)} ${s.detail}", "${stringResource(R.string.contrast)} ${String.format(java.util.Locale.US, "%+d", s.contrast)}",
            "${stringResource(R.string.shadows)} ${s.shadows}", "${stringResource(R.string.highlights)} ${s.highlights}").joinToString(" · "))
    }
}

private fun everyText(sec: Int) = when {
    sec < 60 -> "$sec s"
    else -> "${sec / 60} min"
}

/** Repeat settings card: on/off, Every, stop after photos / time, stop at battery, timelapse and its speed. */
@Composable
private fun RepeatCard(s: CameraSettings, c: CameraController, onClose: () -> Unit, modifier: Modifier) {
    Column(modifier.fillMaxWidth().padding(6.dp).background(Color(0xEE1C1C1E), RoundedCornerShape(12.dp)).padding(10.dp)
        .testTag("repeat-card")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Toggle(stringResource(R.string.repeat), s.repeatOn, "repeat-on") { c.updateSettings { it.copy(repeatOn = !it.repeatOn) } }
            Spacer(Modifier.weight(1f))
            SmallButton(stringResource(R.string.done), "repeat-done", onClose)
        }
        Text(stringResource(R.string.every), color = Dim, fontSize = 12.sp)
        Choice(RepeatPlan.EVERY_CHOICES.map { everyText(it) }, RepeatPlan.EVERY_CHOICES.indexOf(s.repeatEvery), "every") { i ->
            c.updateSettings { it.copy(repeatEvery = RepeatPlan.EVERY_CHOICES[i]) }
        }
        val off = stringResource(R.string.off)
        Text(stringResource(R.string.stop_after_photos), color = Dim, fontSize = 12.sp)
        val shots = listOf(0, 10, 30, 100, 300)
        Choice(shots.map { if (it == 0) off else "$it" }, shots.indexOf(s.repeatShots).coerceAtLeast(0), "stop-shots") { i ->
            // At least one limit stays on: turning the count off needs a time limit.
            c.updateSettings { it.copy(repeatShots = shots[i], repeatMinutes = if (shots[i] == 0 && it.repeatMinutes == 0) 60 else it.repeatMinutes) }
        }
        Text(stringResource(R.string.stop_after_time), color = Dim, fontSize = 12.sp)
        val mins = listOf(0, 10, 30, 60, 120)
        Choice(mins.map { when { it == 0 -> off; it < 60 -> stringResource(R.string.minutes, it); else -> stringResource(R.string.hours, it / 60) } },
            mins.indexOf(s.repeatMinutes).coerceAtLeast(0), "stop-time") { i ->
            c.updateSettings { it.copy(repeatMinutes = mins[i], repeatShots = if (mins[i] == 0 && it.repeatShots == 0) 30 else it.repeatShots) }
        }
        Text(stringResource(R.string.stop_at_battery), color = Dim, fontSize = 12.sp)
        Choice(RepeatPlan.BATTERY_CHOICES.map { if (it == 0) off else "$it %" }, RepeatPlan.BATTERY_CHOICES.indexOf(s.repeatBattery), "stop-battery") { i ->
            c.updateSettings { it.copy(repeatBattery = RepeatPlan.BATTERY_CHOICES[i]) }
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
            Toggle(stringResource(R.string.make_timelapse), s.repeatTimelapse, "timelapse") { c.updateSettings { it.copy(repeatTimelapse = !it.repeatTimelapse) } }
        }
        if (s.repeatTimelapse) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.photos_per_second), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
                Choice(RepeatPlan.FPS_CHOICES.map { "$it" }, RepeatPlan.FPS_CHOICES.indexOf(s.repeatFps), "fps") { i ->
                    c.updateSettings { it.copy(repeatFps = RepeatPlan.FPS_CHOICES[i]) }
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
            Toggle(stringResource(R.string.star_trails), s.repeatTrails, "trails") { c.updateSettings { it.copy(repeatTrails = !it.repeatTrails) } }
        }
        Note(stringResource(R.string.star_trails_note), lines = 4)
    }
}

/** The blue line while a series runs: "Repeat 3 of 30 · next 0:07 · 82 %". */
@Composable
private fun RepeatLine(r: RepeatStatus, modifier: Modifier) {
    val next = "${r.nextSeconds / 60}:${"%02d".format(r.nextSeconds % 60)}"
    val battery = if (r.battery >= 0) "${r.battery} %" else "–"
    val text = if (r.total > 0) stringResource(R.string.repeat_status, r.taken, r.total, next, battery)
        else stringResource(R.string.repeat_status_open, r.taken, next, battery)
    Text(text, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold,
        modifier = modifier.background(Color(0xDD0A84FF), RoundedCornerShape(6.dp)).padding(horizontal = 10.dp, vertical = 4.dp).testTag("repeat-line"))
}

/** The Shoot tab's More… card: Burst shots and keep, RAW too, video stabilization. */
@Composable
private fun ShootCard(s: CameraSettings, caps: CameraCaps, darkInfo: DarkFrames.Info?, c: CameraController, onClose: () -> Unit,
                      modifier: Modifier) {
    Column(modifier.fillMaxWidth().padding(6.dp).background(Color(0xEE1C1C1E), RoundedCornerShape(12.dp)).padding(10.dp)
        .testTag("shoot-card")) {
        // The chosen mode's own settings first, as on the iPhone: Lucky's target.
        if (s.shootMode == ShootMode.LUCKY) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.target), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.width(60.dp))
                val targets = LuckyImaging.Target.entries
                Choice(listOf(stringResource(R.string.lucky_moon), stringResource(R.string.lucky_planet)), targets.indexOf(s.luckyTarget),
                    "lucky-target") { i -> c.updateSettings { it.copy(luckyTarget = targets[i]) } }
            }
            val t = s.luckyTarget
            Note(stringResource(if (t == LuckyImaging.Target.MOON) R.string.lucky_note_moon else R.string.lucky_note_planet,
                t.frameCount, LuckyImaging.keepCount(t.frameCount, t.keepFraction)), lines = 5)
        }
        // Stack: its frame count (12 = the normal Stack, more = a long astro stack) and its dark frames.
        if (s.shootMode == ShootMode.STACK) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.frames), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.width(60.dp))
                Choice(LongStack.FRAME_CHOICES.map { "$it" }, LongStack.FRAME_CHOICES.indexOf(s.stackFrames).coerceAtLeast(0), "stack-frames") { i ->
                    c.updateSettings { it.copy(stackFrames = LongStack.FRAME_CHOICES[i]) }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.dark), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.width(60.dp))
                Text(darkInfo?.let { c.darkSummary(it) } ?: stringResource(R.string.dark_none_kept), color = Color.White, fontSize = 12.sp,
                    maxLines = 2, modifier = Modifier.weight(1f).testTag("dark-summary"))
                if (darkInfo != null) SmallButton(stringResource(R.string.remove_dark), "remove-dark") { c.removeDarkFrames() }
            }
            SmallButton(stringResource(R.string.take_dark), "take-dark") { c.takeDarkFrames() }
            Note(when {
                s.stackFrames <= Stacker.FRAMES -> stringResource(R.string.stack_note)
                darkInfo != null -> stringResource(R.string.long_stack_note, s.stackFrames, c.darkSummary(darkInfo))
                else -> stringResource(R.string.long_stack_note_no_dark, s.stackFrames)
            }, lines = 5)
        }
        // Burst: shots taken and the sharpest kept (only in Burst, as on the iPhone).
        if (s.shootMode == ShootMode.BURST) {
            Text(stringResource(R.string.mode_burst), color = Dim, fontSize = 12.sp)
            val b = s.burst
            LabeledSlider(stringResource(R.string.taken), "${b.shots}", b.shots.toFloat(),
                BurstSettings.SHOTS.first.toFloat()..BurstSettings.SHOTS.last.toFloat(), "burst-shots",
                steps = BurstSettings.SHOTS.last - BurstSettings.SHOTS.first - 1) { v -> c.updateSettings { it.copy(burstShots = v.roundToInt()) } }
            // Keep: 1..10, and the far right end means "Keep all".
            val keepPos = if (b.keepsAll) 11f else b.keep.toFloat()
            LabeledSlider(stringResource(R.string.keep), if (b.keepsAll) stringResource(R.string.keep_all) else "${b.keep}", keepPos, 1f..11f,
                "burst-keep", steps = 9) { v ->
                val k = v.roundToInt()
                c.updateSettings { it.copy(burstKeep = if (k >= 11) BurstSettings.KEEP_ALL else k) }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
            if (caps.raw) Toggle(stringResource(R.string.raw_too), s.raw, "raw") { c.updateSettings { it.copy(raw = !it.raw) } }
            else Note(stringResource(R.string.raw_unavailable))
            Spacer(Modifier.width(8.dp))
            Toggle(stringResource(R.string.stabilize_video), s.videoStabilization, "stabilize") {
                c.updateSettings { it.copy(videoStabilization = !it.videoStabilization) }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
            Toggle(stringResource(R.string.fast_shutter), s.fastShutter, "fast-shutter") { c.updateSettings { it.copy(fastShutter = !it.fastShutter) } }
            Spacer(Modifier.width(8.dp))
            Toggle(stringResource(R.string.high_speed_burst), s.highSpeedBurst, "high-speed") { c.updateSettings { it.copy(highSpeedBurst = !it.highSpeedBurst) } }
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
            Text(stringResource(R.string.pre_capture), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
            val off = stringResource(R.string.off)
            Choice(CameraSettings.PRE_CAPTURE_CHOICES.map { if (it == 0f) off else "${if (it % 1f == 0f) it.toInt().toString() else it.toString()} s" },
                CameraSettings.PRE_CAPTURE_CHOICES.indexOf(s.preCaptureS).coerceAtLeast(0), "pre") { i ->
                c.updateSettings { it.copy(preCaptureS = CameraSettings.PRE_CAPTURE_CHOICES[i]) }
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Note(stringResource(R.string.volume_note))
            Spacer(Modifier.weight(1f))
            SmallButton(stringResource(R.string.done), "shoot-done", onClose)
        }
    }
}

/** The More… card for the picture adjustments, over the bottom of the picture. */
@Composable
private fun AdjustCard(s: CameraSettings, c: CameraController, onClose: () -> Unit, modifier: Modifier) {
    Column(modifier.fillMaxWidth().padding(6.dp).background(Color(0xEE1C1C1E), RoundedCornerShape(12.dp)).padding(10.dp)
        .testTag("adjust-card")) {
        LabeledSlider(stringResource(R.string.detail), "${s.detail}", s.detail.toFloat(), 0f..10f, "detail", steps = 9) { v ->
            c.updateSettings { it.copy(detail = v.roundToInt()) } }
        LabeledSlider(stringResource(R.string.contrast), String.format(java.util.Locale.US, "%+d", s.contrast), s.contrast.toFloat(), -5f..5f, "contrast", steps = 9) { v ->
            c.updateSettings { it.copy(contrast = v.roundToInt()) } }
        LabeledSlider(stringResource(R.string.shadows), "${s.shadows}", s.shadows.toFloat(), 0f..10f, "shadows", steps = 9) { v ->
            c.updateSettings { it.copy(shadows = v.roundToInt()) } }
        LabeledSlider(stringResource(R.string.highlights), "${s.highlights}", s.highlights.toFloat(), 0f..10f, "highlights", steps = 9) { v ->
            c.updateSettings { it.copy(highlights = v.roundToInt()) } }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Note(stringResource(R.string.adjust_note))
            Spacer(Modifier.weight(1f))
            SmallButton(stringResource(R.string.done), "adjust-done", onClose)
        }
    }
}

/** Phone warnings (heat, battery, storage): the text shows for 6 s, then shrinks to a coloured dot; tap to read again. */
@Composable
private fun PhoneWarnings(warnings: List<PhoneWarning>) {
    val expanded = remember { mutableStateOf(emptyMap<WarnKind, Boolean>()) }
    val seen = remember { mutableStateOf(emptyMap<WarnKind, WarnLevel>()) }
    LaunchedEffect(warnings) {
        // A new or worse warning shows its text again.
        val grow = warnings.filter { (seen.value[it.kind]?.ordinal ?: 0) < it.level.ordinal }.map { it.kind }
        seen.value = warnings.associate { it.kind to it.level }
        if (grow.isNotEmpty()) {
            expanded.value = expanded.value + grow.associateWith { true }
            delay(6000)
            expanded.value = expanded.value - grow.toSet()
        }
    }
    warnings.forEach { w ->
        val colour = if (w.level == WarnLevel.RED) Color(0xFFFF3B30) else Color(0xFFFF9F0A)
        val text = when (w.kind) {
            WarnKind.HEAT -> stringResource(if (w.level == WarnLevel.RED) R.string.warn_too_hot else R.string.warn_hot)
            WarnKind.BATTERY -> stringResource(R.string.warn_battery, w.value.toInt())
            WarnKind.STORAGE -> stringResource(if (w.level == WarnLevel.RED) R.string.warn_storage_full else R.string.warn_storage_low,
                String.format(java.util.Locale.US, "%.1f GB", w.value / 1e9))
        }
        val open = expanded.value[w.kind] == true
        val toggle = Modifier.clickable { expanded.value = expanded.value + (w.kind to !open) }.testTag("warn-${w.kind.name}")
        if (open) {
            Text(text, color = Color.White, fontSize = 12.sp, maxLines = 2,
                modifier = Modifier.padding(top = 4.dp).background(colour.copy(alpha = 0.85f), RoundedCornerShape(6.dp))
                    .then(toggle).padding(horizontal = 6.dp, vertical = 3.dp))
        } else {
            Box(Modifier.padding(top = 4.dp).size(18.dp).background(colour, CircleShape).then(toggle), contentAlignment = Alignment.Center) {
                Text("!", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun FocusPanel(ui: CameraUiState, caps: CameraCaps, c: CameraController) {
    val s = ui.settings
    // Scope focus helper running: the phone's own focus controls give way to Done, Sound and Haptic (as the iPhone).
    if (ui.scopeFocusOn) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SmallButton(stringResource(R.string.done), "scope-focus-done") { c.stopScopeFocus("Done") }
            Spacer(Modifier.width(6.dp))
            Toggle(stringResource(R.string.sound), ui.focusSound, "focus-sound") { c.setFocusSound(!ui.focusSound) }
            Spacer(Modifier.width(6.dp))
            Toggle(stringResource(R.string.haptic), ui.focusHaptic, "focus-haptic") { c.setFocusHaptic(!ui.focusHaptic) }
        }
        Note(stringResource(R.string.hint_starting))
        return
    }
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
    // Scrolls sideways when a narrow phone in Czech cannot fit every button.
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
        if (caps.manualFocus) {
            // A very small step: 1/400 of the focus range, about the depth of field through a scope.
            val step = caps.minFocusDiopters / 400f
            SmallButton("−", "focus-minus") { c.nudgeFocus(step) }   // − = nearer (more diopters)
            SmallButton("+", "focus-plus") { c.nudgeFocus(-step) }   // + = further
            SmallButton("∞", "focus-inf") { c.nudgeFocus(null, infinity = true) }
            Spacer(Modifier.width(6.dp))
        }
        Toggle(stringResource(R.string.peaking), s.peaking, "peaking") { c.updateSettings { it.copy(peaking = !it.peaking) } }
        Spacer(Modifier.width(6.dp))
        SmallButton(stringResource(R.string.scope_focus), "scope-focus") { c.startScopeFocus() }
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
        if (caps.manualExposure) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.slowest), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
                Choice(CameraSettings.SLOWEST_CHOICES.map { if (it == 0L) stringResource(R.string.any) else CameraMath.shutterText(it).removeSuffix(" s") },
                    CameraSettings.SLOWEST_CHOICES.indexOf(s.slowestNs).coerceAtLeast(0), "slowest") { i ->
                    c.updateSettings { it.copy(slowestNs = CameraSettings.SLOWEST_CHOICES[i]) }
                }
            }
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
private fun Note(text: String, lines: Int = 2) = Text(text, color = Dim, fontSize = 12.sp, maxLines = lines, modifier = Modifier.padding(vertical = 2.dp))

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
private fun LabeledSlider(label: String, value: String, pos: Float, range: ClosedFloatingPointRange<Float>, tag: String,
                          steps: Int = 0, onChange: (Float) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.height(32.dp)) {
        Text(label, color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.width(62.dp))
        Slider(value = pos.coerceIn(range.start, range.endInclusive), onValueChange = onChange, valueRange = range, steps = steps,
            colors = SliderDefaults.colors(thumbColor = Yellow, activeTrackColor = Yellow),
            modifier = Modifier.weight(1f).testTag("slider-$tag"))
        Text(value, color = Color.White, fontSize = 12.sp, textAlign = TextAlign.End, modifier = Modifier.width(58.dp))
    }
}

@Composable
private fun Choice(options: List<String>, selected: Int, tag: String, compact: Boolean = false, onSelect: (Int) -> Unit) {
    Row(Modifier.padding(vertical = 3.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))) {
        options.forEachIndexed { i, o ->
            Text(o, color = if (i == selected) Color.Black else Color.White, fontSize = if (compact) 12.sp else 13.sp,
                textAlign = TextAlign.Center, maxLines = 1,
                modifier = Modifier.background(if (i == selected) Yellow else Color.Transparent)
                    .clickable { onSelect(i) }.padding(horizontal = if (compact) 6.dp else 10.dp, vertical = 5.dp).testTag("$tag-$i"))
        }
    }
}

@Composable
private fun ShutterRow(ui: CameraUiState, c: CameraController, onReview: (android.net.Uri) -> Unit) {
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
        val busy = ui.capturing || ui.countdown != null || ui.waitingSteady || ui.progress != null
        Box(Modifier.size(72.dp).clip(CircleShape).border(4.dp, Color.White, CircleShape)
            .clickable(enabled = ui.ready) { if (ui.countdown != null || ui.waitingSteady) c.cancelTimer() else c.shutter("button") }
            .testTag("shutter"), contentAlignment = Alignment.Center) {
            when {
                ui.recordingSince != null || ui.repeatStatus != null || ui.astroRunning -> Box(Modifier.size(30.dp).clip(RoundedCornerShape(6.dp)).background(Color.Red).testTag("shutter-recording"))
                s.shootMode == ShootMode.VIDEO -> Box(Modifier.size(58.dp).clip(CircleShape).background(if (ui.ready) Color.Red else Dim))
                else -> Box(Modifier.size(58.dp).clip(CircleShape).background(if (busy) Color.Red else if (ui.ready) Color.White else Dim))
            }
            if (ui.waitingSteady) Text("✋", fontSize = 26.sp)
            ui.progress?.let { Text(it, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                modifier = Modifier.testTag("shot-progress")) }
            // Photos still being adjusted and saved (the shutter is already free for the next one).
            if (ui.pendingSaves > 0) {
                Text("${ui.pendingSaves}", color = Color.Black, fontSize = 11.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.TopEnd).background(Yellow, CircleShape).padding(horizontal = 5.dp)
                        .testTag("pending-saves"))
            }
        }
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
            if (!s.fullScreen) {
                Text(when (s.timerSeconds) {
                    0 -> stringResource(R.string.timer_off)
                    CameraSettings.STEADY -> "✋ " + stringResource(R.string.steady)
                    else -> stringResource(R.string.timer_seconds, s.timerSeconds)
                }, color = Dim, fontSize = 12.sp, maxLines = 2, textAlign = TextAlign.End, modifier = Modifier.weight(1f, fill = false))
            }
            ui.lastPhoto?.let { uri -> LastPhotoThumb(uri) { onReview(uri) } }
        }
    }
}

@Composable
private fun LastPhotoThumb(uri: android.net.Uri, onClick: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var thumb by remember(uri) { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
    LaunchedEffect(uri) {
        thumb = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            runCatching { ReviewLoader.fit(context, uri, 160)?.asImageBitmap() }.getOrNull()
        }
    }
    Box(Modifier.padding(start = 8.dp).size(48.dp).clip(RoundedCornerShape(6.dp)).border(1.5.dp, Color.White, RoundedCornerShape(6.dp))
        .background(Color.DarkGray).clickable(onClick = onClick).testTag("last-photo")) {
        thumb?.let { androidx.compose.foundation.Image(it, stringResource(R.string.last_photo),
            contentScale = androidx.compose.ui.layout.ContentScale.Crop, modifier = Modifier.fillMaxSize()) }
    }
}
