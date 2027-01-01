// File: android/app/src/main/java/com/searchingfool/justscope/CameraScreen.kt
// Description: The justScope Android camera screen (Jetpack Compose), laid out like the iPhone app:
//              - top bar: AF / AE (M) / WB lock indicators, full-screen button, loupe button, ⋯ menu
//                (Grid, Exposure warnings, Night theme (red), Appearance…, Screen and power ›, Names and albums…,
//                Language ›, About and diagnostics ›; MenuGroups.kt);
//              - the picture: tap to focus/expose and lock (as the Tap setting says), shake dot, histogram and
//                red blown-highlight marks, focus peaking, grid, timer countdown, Steady wait, messages;
//                loupe (4x): drag to move, double-tap to centre, overview box bottom left; a tap in the loupe
//                focuses on exactly that spot;
//              - readout line, tabs Zoom / Focus / Exposure / Colour / Shoot with one fixed-height panel, and
//                the shutter row. Full screen keeps only: leave full screen, loupe, shutter.
//              Press and hold (Design/Press-And-Hold.md, HoldUi.kt): picture → AE/AF lock there with its label;
//              last-photo thumbnail → Delete / Flag / Reject / Share; Focus, Exposure, Colour tab → automatic; a
//              slider row → its default; 1× → Fit to eyepiece; Settings → full list; quick-choice item → pin; ⋯ →
//              night mode; shutter → the preset list (its press takes no photo); one-time hints over the picture.
//              Night mode turns the whole screen dim red. Controls the camera lacks are not shown.
//              Sized for narrow phones (320 dp wide); nothing scrolls.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard): the
//               Colour and Shoot More… cards take the control panel's place instead of covering the picture, and grow
//               to fit their content up to 45 % of the screen (55 % on a tablet; MoreCardSizing), with a log line and
//               a self-check on each opening
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code): the
//               Settings button and its quick choice show ready-made configurations in the chosen language
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               android-themes): every colour is a theme role (Design/Themes.md, ThemeUi.kt `th`); ⋯ → Appearance…;
//               Night (menu and the ⋯ hold) is the Night theme
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): ⋯ → Send feedback below Send diagnostics (FeedbackSend.kt)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
//               Lucky target Whole picture / Small bright object, label above, hint under it; one Lucky note
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-menu-groups): the ⋯ menu in pages (MenuGroups.kt, the iPhone's build 9 grouping): eight rows,
//               Screen and power › and About and diagnostics ›, choice lists as pages; logs menu.shown, menu.submenu,
//               menu.closed and the self-check menu.page_fits (the page shown needs no scrolling)
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               scopemodeandroid): Scope / No scope (E23): the switch first in the top bar (one button on a phone, both
//               parts on a tablet); No scope's Zoom tab (lens buttons, slider across them, no Fit to eyepiece), no scope
//               focus assistant, the level, the mode's quick choice and presets; the preset list after mounting (Q9)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): a hold on the shutter opens the preset list (PresetMenu); its press takes no photo
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): the Colour and Shoot More… cards slide out OVER the bottom of the screen (tab row,
//               panel, shutter row and, as far as their content needs, the bottom of the picture) instead of taking the
//               panel's place, so the picture never changes size (operator 2026-12-29: the shrunk picture was
//               "useless"). Rounded top, Panel at 90 % (th.chip), drag handle; closes on Done, a tap outside, a swipe
//               down (handle or outside) or Back. Logs layout.more_card_open / layout.more_card_closed and the self-check
//               layout.self_check FAILED "More… card resized the picture"
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): in Scope the focus badge reads ∞ at infinity; off infinity a chip "Focus manual
//               0.83" / "Focus auto" shows, and a tap on it goes back to infinity (ScopeFocusRule)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): the Scope / No scope part that is on has a 2 dp green outline (th.good; the one-button
//               forms: their outline) and TalkBack "selected"; the level's front/back tilt readout beside its degrees
//               ("4.5° up" / "4.5° down" / "Level", th.good within 1°) with its ⋯ switch "Front/back tilt" after Level;
//               the level line's level colour is th.good
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/fullscreengestures): full screen: drag up/down for exposure, sideways for shutter speed (FullScreenGestures.kt)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a6f9e1a7a0e84436a): Exposure tab: manual shutter in 1/3 stops up to 30 s (slow shutter J3;
//               notes "photo 1 s · live view 1/15 s", "Long exposure 8 × 1 s", "live view … EV darker"), the ISO Auto switch
//               and its ceiling menu (J14; the ISO slider shows the chosen ISO and is not draggable, "−1.3 EV at the ISO
//               ceiling"), Slowest as a menu of nine (MenuChoice); "Exposing N s" / "Long exposure k of n" (ExposingLine)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): ⋯ "Calibrate scope level" first (Scope only) with its countdown (ScopeLevelCountdown);
//               the tilt marked "cal." and read as the scope's when calibrated
//               feat/aspectratio): Aspect ratio in the Shoot tab's More… card (Eyepiece square in Scope only, "photos only"
//               note); the live picture dims what a photo will not keep (not in Video, not with the loupe)
//               feat/loglonger): ⋯ → About and diagnostics → "Problem logs kept (N) – send or delete" while problem logs
//               are kept (Send diagnostics / Delete / Keep), and "Delete the kept problem logs now?" back from a share
//               that included them
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J6): Shoot → More… → "Hold volume up to lock focus and exposure" under "Side buttons take a photo"
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): Exposure tab metering button (beside the camera's values), Shoot → More…
//               Bracketing and Step (Single), ⋯ → Zebra level › (100 / 98 / 95 / 90 %)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): J10 video settings: the Photo / Video switch bottom left of the live picture (a hold
//               opens Shoot → More…), the video settings first in the Shoot card in Video mode (VideoSettingsSection;
//               the old Stabilize video switch is gone, its stored value feeds the stabilisation), the sound level bar
//               beside REC; the drift arrow sits above the switch on narrow pictures
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14 Android): Shoot → More… Bracketing is one menu (Off / 3 / 5 photos
//               / Focus 3 / 5 / 9 photos, tag bracket-shots); Step and the Merge switch (tag bracket-merge) on one row
//               while the exposure bracket is on; the note says what a press takes (merged photo, focus near to far)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a7ae900e54c0ea5b5): the last-photo slot shows the quick preview of a Single shot before it
//               is saved (QuickPreview.kt), then the saved photo's thumbnail
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb): No scope Focus tab: Macro (J16) in the scope focus assistant's place,
//               peaking and More… ("⋯" under 360 dp); the Focus More… card with the autofocus range Full / Near / Far (J17)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-ae4bf219993be8a40): video pre-roll and Sharpest from before the press (J11, PreRoll.kt)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): Shoot More… Full resolution (Single only, cameras with a maximum-resolution mode): No
//               scope size choice, Scope switch with the "adds size, not detail" note, as the iPhone
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): the result of a Long exposure, Stack or star-trail run builds up over
//               the live view with its label and Stop and keep (LiveCompositeOverlay)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a13a9803975018289, E29): the smart-suggestion chip (SuggestionChip.kt) at the bottom centre
//               of the picture; ⋯ → Screen and power → Tips and suggestions › (Tips, Suggestions)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): No scope's icons turn with the phone's hold (HoldIcons, turnsWithHold: top bar
//               icons, AF/AE/WB, the last-photo thumbnail; layout fixed; hold.icons logged); D5: the live preview turned
//               and un-stretched when the display is rotated from the device's natural orientation (applyPreviewTurn,
//               hold.preview logged); Aspect ratio Auto (Automaticky) first in Scope's list
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 tip badge vs level line): the "!" placed by TipBadgePlace (clear of the level line at any roll,
//               the histogram, the shake dot and the lock label), the iPhone's 419966f

package com.searchingfool.justscope

import android.graphics.SurfaceTexture
import android.view.TextureView
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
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
import androidx.compose.runtime.withFrameNanos
import androidx.compose.foundation.rememberScrollState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.roundToInt
import kotlin.math.sqrt

// The theme's roles (Design/Themes.md, ThemeUi.kt): "on / locked / selected", the panel, dim text.
private val Yellow: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.on
private val Panel: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.panel
private val Dim: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.dim

/** Visible tab names, in the order of CameraSettings.TABS (which stay English: they are stored and used as test tags). */
// Same order as TABS (Focus, Exposure, Colour, Zoom, Shoot): found 2026-12-24 still in the old Zoom-first order,
// so the Focus panel sat under a "Zoom" label.
/** The More… card's top row holding its drag handle (dp). */
private const val HANDLE_ROW_DP = 18f

private val TAB_LABELS = listOf(R.string.tab_focus, R.string.tab_exposure, R.string.tab_colour, R.string.tab_zoom, R.string.tab_shoot)

/**
 * Photos' aspect ratio over the live picture (AspectRatio.kt): the four bands outside [crop] dimmed and a thin line on
 * its edge. [crop] is in the canvas's own fractions (the photo's picture).
 */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawAspectMask(crop: AspectCrop, dim: Color, edge: Color) {
    val w = size.width; val h = size.height
    val l = (crop.x * w).toFloat(); val t = (crop.y * h).toFloat()
    val r = ((crop.x + crop.width) * w).toFloat(); val b = ((crop.y + crop.height) * h).toFloat()
    fun sz(x: Float, y: Float) = androidx.compose.ui.geometry.Size(x, y)
    if (t > 0f) drawRect(dim, Offset(0f, 0f), sz(w, t))
    if (b < h) drawRect(dim, Offset(0f, b), sz(w, h - b))
    if (l > 0f) drawRect(dim, Offset(0f, t), sz(l, b - t))
    if (r < w) drawRect(dim, Offset(r, t), sz(w - r, b - t))
    drawRect(edge, Offset(l, t), sz(r - l, b - t), style = androidx.compose.ui.graphics.drawscope.Stroke(width = 1.5f))
}

/** The current view onto the camera picture: in-app zoom (cameras without their own) times the loupe. */
private fun pictureView(ui: CameraUiState): PictureView {
    val s = ui.settings
    val sw = if (ui.caps?.zoomKind == ZoomKind.SOFTWARE) s.zoom else 1f
    return if (s.loupe) PictureView.of(s.loupeX, s.loupeY, sw * CameraSettings.LOUPE_SCALE) else PictureView.of(0.5f, 0.5f, sw)
}

/** A downward swipe of more than 48 dp calls [onClose] (the More… card's handle, and the area outside the card). */
private fun Modifier.swipeDownToClose(onClose: () -> Unit): Modifier = pointerInput(Unit) {
    var total = 0f
    detectVerticalDragGestures(onDragStart = { total = 0f }, onDragEnd = { if (total > 48.dp.toPx()) onClose() }) { change, dy ->
        total += dy; change.consume()
    }
}

@Composable
fun CameraScreen(controller: CameraController, onKeyShutterAllowed: (Boolean) -> Unit = {}) {
    val ui by controller.state.collectAsStateWithLifecycle()
    val s = ui.settings
    val caps = ui.caps
    // Build 13 phone hold (spec item 5): No scope's icons turn with the hold (animated, 250 ms); Scope stays upright.
    val phoneHold by controller.phoneHold.collectAsStateWithLifecycle()
    val iconTarget = if (s.cameraMode == CameraMode.NO_SCOPE) PhoneHold.iconTurn(phoneHold) else 0f
    LaunchedEffect(iconTarget) {
        DiagnosticsLog.info("hold.icons", mapOf("code" to PhoneHold.CODE, "turnDeg" to iconTarget, "hold" to phoneHold,
            "mode" to s.cameraMode.logName, "line" to "phone hold: camera screen icons turned ${iconTarget.toInt()}° (hold $phoneHold°, ${s.cameraMode.logName}) [${PhoneHold.CODE}]"))
        // Animated in the draw phase only (HoldIcons): the screen is not recomposed for each step.
        androidx.compose.animation.core.animate(HoldIcons.turn.floatValue, iconTarget, animationSpec = androidx.compose.animation.core.tween(250)) { v, _ ->
            HoldIcons.turn.floatValue = v
        }
    }
    // Screen off is kept between launches (as on the iPhone); the field power saver also darkens it while a remote watches.
    val saver by controller.powerSaver.state.collectAsStateWithLifecycle()
    val screenOff = FieldPowerRules.screenDark(s.screenOff, saver.on, saver.remoteWatching)
    // Field power saver dims the screen to 60 % of the person's brightness (at least 25 %, PowerSaverPolicy). The window's
    // own brightness applies only while the app is in front, so leaving the app restores the person's brightness too.
    val activity = androidx.compose.ui.platform.LocalContext.current as? android.app.Activity
    androidx.compose.runtime.DisposableEffect(saver.on) {
        val w = activity?.window
        if (saver.on && w != null) {
            val setting = runCatching { android.provider.Settings.System.getInt(activity.contentResolver,
                android.provider.Settings.System.SCREEN_BRIGHTNESS) }.getOrNull()
            val user = setting?.let { PowerSaverPolicy.userBrightness(it) }
            val dim = PowerSaverPolicy.dimmedBrightness(user ?: 0.5f)
            w.attributes = w.attributes.apply { screenBrightness = dim }
            DiagnosticsLog.info("power_saver.screen", mapOf("action" to "dimmed", "userSetting" to setting, "user" to user,
                "dimmed" to dim, "note" to if (user == null) "the person's brightness could not be read; 50 % assumed" else null))
        }
        onDispose {
            if (saver.on && w != null) {
                w.attributes = w.attributes.apply { screenBrightness = android.view.WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE }
                DiagnosticsLog.info("power_saver.screen", mapOf("action" to "restored", "why" to "saver off or camera screen closed"))
            }
        }
    }
    // Battery package: while the screen is dark the window goes to its lowest brightness too (the camera has already
    // dropped the preview from its request, CameraController.updateRepeating); lit again, the saver's dim or the
    // person's own brightness comes back.
    // Keyed on the saver too, so the saver switching while dark (its own effect restores brightness) re-applies the dark.
    androidx.compose.runtime.DisposableEffect(screenOff, saver.on) {
        val w = activity?.window
        if (screenOff && w != null) {
            w.attributes = w.attributes.apply { screenBrightness = PreviewPower.DARK_BRIGHTNESS }
            DiagnosticsLog.info("battery.screen", mapOf("action" to "dark", "brightness" to PreviewPower.DARK_BRIGHTNESS))
        }
        onDispose {
            if (screenOff && w != null) {
                val back = if (controller.powerSaver.state.value.on) {
                    val setting = runCatching { android.provider.Settings.System.getInt(activity.contentResolver,
                        android.provider.Settings.System.SCREEN_BRIGHTNESS) }.getOrNull()
                    PowerSaverPolicy.dimmedBrightness(setting?.let { PowerSaverPolicy.userBrightness(it) } ?: 0.5f)
                } else android.view.WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                w.attributes = w.attributes.apply { screenBrightness = back }
                DiagnosticsLog.info("battery.screen", mapOf("action" to "lit", "brightness" to back))
            }
        }
    }
    var moreCard by remember { mutableStateOf(false) }
    var repeatCard by remember { mutableStateOf(false) }
    // The More… card over the picture (2026-12-29): the picture area's size (now, and the last one with the card
    // closed), the covered area's height (tab row + panel + shutter row), the card's size, and why it closed — for the
    // layout.more_card_open / _closed lines and the self-check that the picture kept its size.
    var pictureAreaPx by remember { mutableStateOf(androidx.compose.ui.unit.IntSize.Zero) }
    var pictureClosedPx by remember { mutableStateOf(androidx.compose.ui.unit.IntSize.Zero) }
    var coveredPx by remember { mutableStateOf(0) }
    var cardPx by remember { mutableStateOf(androidx.compose.ui.unit.IntSize.Zero) }
    var cardClosedBy by remember { mutableStateOf<String?>(null) }
    /** Notes why the open More… card is closing (the first reason given wins); the caller then sets moreCard false. */
    fun closeCard(by: String) { if (moreCard && cardClosedBy == null) cardClosedBy = by }
    var review by remember { mutableStateOf<android.net.Uri?>(null) }
    var setupsOpen by remember { mutableStateOf(false) }
    var aboutOpen by remember { mutableStateOf(false) }
    var manualOpen by remember { mutableStateOf(false) }
    var logOpen by remember { mutableStateOf(false) }
    var appearanceOpen by remember { mutableStateOf(false) }
    /** The shutter hold's preset list is open (no clicker photo meanwhile). */
    var presetsOpen by remember { mutableStateOf(false) }
    /** A "?" button's manual section, open while set. */
    var helpAnchor by remember { mutableStateOf<String?>(null) }
    val onHelp: (String) -> Unit = { a -> DiagnosticsLog.info("manual.help_button", mapOf("section" to a)); helpAnchor = a }
    val warnings by controller.warnings.warnings.collectAsStateWithLifecycle()
    val hot = warnings.any { it.kind == WarnKind.HEAT }

    LaunchedEffect(ui.message) {
        if (ui.message != null && ui.error == null) { delay(LaunchFlags.messageSeconds?.let { it * 1000L } ?: 2500L); controller.dismissMessage() }
    }
    // E23 Q9: finishing mounting on this phone opens the current mode's preset list (Done on the remote opens the page's).
    val presetsPrompt by controller.presetsPrompt.collectAsStateWithLifecycle()
    var presetsPromptSeen by remember { mutableStateOf(controller.presetsPrompt.value?.seq ?: 0) }
    LaunchedEffect(presetsPrompt) {
        val p = presetsPrompt ?: return@LaunchedEffect
        if (p.seq <= presetsPromptSeen) return@LaunchedEffect
        presetsPromptSeen = p.seq
        if (!p.remote) { controller.logPresets("shown", null, "after mounting"); presetsOpen = true }
    }
    // Mounting mode: whatever was open over the picture closes; only the banner, the picture and Done remain.
    LaunchedEffect(ui.mounting) {
        if (ui.mounting) {
            closeCard("mounting"); moreCard = false; repeatCard = false; review = null; setupsOpen = false; aboutOpen = false; manualOpen = false
            logOpen = false; appearanceOpen = false; helpAnchor = null; presetsOpen = false
        }
    }

    // ---- Back and Bluetooth clicker keys (android-play, Android 16) ----
    // Bluetooth shutter clicker keys (ShutterKeys) take photos only while nothing is open over the camera picture.
    val remoteSheetOpen by controller.remote.sheetOpen.collectAsStateWithLifecycle()
    val cameraOnly = review == null && !setupsOpen && !aboutOpen && !manualOpen && !logOpen && !appearanceOpen && helpAnchor == null &&
        !remoteSheetOpen && ui.preflight == null && !moreCard && !repeatCard && !presetsOpen
    androidx.compose.runtime.SideEffect { onKeyShutterAllowed(cameraOnly) }
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { onKeyShutterAllowed(false) } }
    // Predictive back (default when targeting Android 16; KEYCODE_BACK is no longer delivered): Back closes what is
    // open over the picture. These are registered first, so the screens' own handlers (Review, Manual, Log, Remote)
    // win while shown; among these the last one wins.
    androidx.activity.compose.BackHandler(enabled = s.fullScreen) { controller.updateSettings { it.copy(fullScreen = false) } }
    androidx.activity.compose.BackHandler(enabled = moreCard || repeatCard) { closeCard("back"); moreCard = false; repeatCard = false }
    androidx.activity.compose.BackHandler(enabled = aboutOpen) { aboutOpen = false }
    androidx.activity.compose.BackHandler(enabled = setupsOpen) { setupsOpen = false }
    androidx.activity.compose.BackHandler(enabled = screenOff) { controller.updateSettings { it.copy(screenOff = false) } }

    // Press and hold (Design/Press-And-Hold.md): the holds possible on screen now, for their one-time hints.
    val tabName = CameraSettings.TABS[s.tab]
    val hintHolds: Set<Hold> = buildSet {
        if (ui.ready) add(Hold.PICTURE)
        if (ui.lastPhoto != null) add(Hold.THUMBNAIL)
        if (ui.ready) add(Hold.PRESETS)
        if (!s.fullScreen) {
            add(Hold.SETTINGS); add(Hold.MORE)
            if (HoldResets.tabFor(tabName) != null) add(Hold.TAB)
            val sliderShown = when (tabName) {
                "Exposure" -> caps != null && (s.exposureMode == ExposureMode.MANUAL || caps.evMax > caps.evMin)
                "Focus" -> s.focusMode == FocusMode.MANUAL
                "Colour" -> s.colourView == 0 && s.wbManual
                else -> false
            }
            if (sliderShown) add(Hold.SLIDER)
            // Hold 1× = Fit to eyepiece: Scope only (in No scope the hold just returns to 1×, nothing to teach).
            if (tabName == "Zoom" && (caps?.zoomMax ?: 1f) > 1.01f && s.cameraMode == CameraMode.SCOPE) add(Hold.ZOOM_1X)
        }
    }
    // System requests the browser remote asked for (move the last photo to the trash) are shown here, on the phone.
    PhoneRequestHost()

    // testTagsAsResourceId: device tests find controls by name (adb uiautomator), not by screen position.
    @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
    Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }.drawWithContent {
        drawContent()
        if (s.nightMode) {
            // Night (the theme, Design/Themes.md) keeps only red, dimmed, so eyes stay adjusted to the dark: the controls and
            // the screen, never the saved photos.
            drawRect(Color(0xFFFF0000), blendMode = BlendMode.Multiply) // fixed colour: Night's red filter multiplies the screen to pure red
            drawRect(Color.Black.copy(alpha = 0.35f)) // fixed colour: Night's filter dims the whole screen by 35 %
        }
    }) {
        // The screen's column, and over its bottom the More… card (operator 2026-12-29: the card slides out over the
        // picture; taking the panel's place shrank the picture, "which is useless of course"). The column never changes
        // when the card opens or closes, so the picture keeps its size; systemBarsPadding on the outer box keeps the
        // card clear of the system bars too.
        val moreTab = CameraSettings.TABS[s.tab]
        val cardShown = moreCard && caps != null && !s.fullScreen && !ui.mounting && (moreTab == "Colour" || moreTab == "Shoot" ||
            (moreTab == "Focus" && FocusRange.offered(s.cameraMode)))
        val density = androidx.compose.ui.platform.LocalDensity.current
        // Always-on lines (DiagnosticsLog): layout.more_card_open {tab, previewDp, cardDp, coverDp, coveredDp} once the
        // card has settled, layout.more_card_closed {tab, previewDp, closedBy}, and the self-check layout.self_check
        // FAILED when the picture with the card open is not the size it was just before (more than 1 dp).
        var cardOpenTab by remember { mutableStateOf<String?>(null) }
        LaunchedEffect(cardShown) {
            fun dp(px: Int) = (px / density.density).roundToInt()
            fun size(s: androidx.compose.ui.unit.IntSize) = "${dp(s.width)}x${dp(s.height)}"
            if (cardShown) {
                cardClosedBy = null; cardOpenTab = moreTab
                delay(700)   // the card measures its content first (MoreCardFrame)
                val before = pictureClosedPx; val open = pictureAreaPx
                val cardH = cardPx.height / density.density; val coveredH = coveredPx / density.density
                DiagnosticsLog.info("layout.more_card_open", mapOf("tab" to moreTab, "previewDp" to size(open),
                    "cardDp" to size(cardPx), "coverDp" to MoreCardSizing.pictureCover(cardH, coveredH).roundToInt(),
                    "coveredDp" to coveredH.roundToInt(), "previewBeforeDp" to size(before)))
                if (before.width > 0 && !MoreCardSizing.pictureKept(before.width / density.density, before.height / density.density,
                        open.width / density.density, open.height / density.density)) {
                    DiagnosticsLog.error("layout.self_check", mapOf("tab" to moreTab, "result" to "FAILED", "check" to "More… card",
                        "previewBeforeDp" to size(before), "previewDp" to size(open),
                        "message" to "layout self-check FAILED: More… card resized the picture: before ${size(before)} dp, open ${size(open)} dp"))
                }
            } else if (cardOpenTab != null) {
                DiagnosticsLog.info("layout.more_card_closed", mapOf("tab" to cardOpenTab, "previewDp" to size(pictureAreaPx),
                    "closedBy" to (cardClosedBy ?: if (s.fullScreen) "full screen" else "other")))
                cardOpenTab = null; cardClosedBy = null
            }
        }
        Box(Modifier.fillMaxSize().background(th.background).systemBarsPadding()) {
        Column(Modifier.fillMaxSize()) {
            // Mounting mode (MountingScreen.kt): the banner, the live picture as large as fits, room for Done below. The
            // picture keeps its place in the composition, so turning mounting on or off never restarts the camera.
            if (ui.mounting) MountingBanner()
            else if (!s.fullScreen) TopBar(ui, controller, onScreenOff = { controller.updateSettings { it.copy(screenOff = true) } }, onSetups = { setupsOpen = true },
                onAbout = { aboutOpen = true }, onManual = { manualOpen = true }, onLog = { logOpen = true },
                onAppearance = { appearanceOpen = true })
            Picture(ui, controller, Modifier.weight(1f).fillMaxWidth().onSizeChanged {
                    pictureAreaPx = it; if (!cardShown) pictureClosedPx = it }, warnings, hot, screenOff,
                moreCard = moreCard && !s.fullScreen && !ui.mounting, onCloseMore = { moreCard = false },
                repeatCard = repeatCard && !s.fullScreen && !ui.mounting, onCloseRepeat = { repeatCard = false }, onHelp = onHelp,
                hintHolds = if (ui.mounting) emptySet() else hintHolds,
                onVideoSettings = {
                    // The switch's hold: the Shoot tab's More… card, where Video mode shows the video settings first.
                    repeatCard = false
                    controller.updateSettings { it.copy(tab = CameraSettings.TABS.indexOf("Shoot")) }
                    moreCard = true
                })
          if (ui.mounting) {
            Spacer(Modifier.height(MOUNTING_DONE_ROW_DP.dp))
          } else {
            if (!s.fullScreen) Readout(ui)
            // The area the More… card lies over: tab row, panel and shutter row (measured: the card is at least this
            // tall). While the card is open it is hidden from accessibility and device tests, as it is from the eye.
            Column(Modifier.fillMaxWidth().onSizeChanged { coveredPx = it.height }
                .then(if (cardShown) Modifier.clearAndSetSemantics { } else Modifier)) {
            if (!s.fullScreen) {
                // The tab row ends with "?" for this tab's part of the manual. A hold on Focus, Exposure or Colour sets
                // that tab back to automatic.
                Tabs(s.tab, onHelp = { onHelp(TAB_HELP[s.tab]) },
                    onHold = { i -> HoldResets.tabFor(CameraSettings.TABS[i])?.let { controller.resetTab(it, "screen") } }) { t ->
                    closeCard("tab"); moreCard = false; repeatCard = false; controller.updateSettings { it.copy(tab = t) }
                }
                // At least the normal panel height, and taller when a tab's controls need it (the Focus tab's four
                // rows did not fit 136 dp: centred, they ran under the tab row and the Tap row was cut off at the
                // bottom on every phone; layout matrix 2026-12-25). It stays while a More… card is open over it.
                Box(Modifier.fillMaxWidth().heightIn(min = MoreCardSizing.PANEL_DP.dp).background(Panel)
                    .padding(horizontal = 12.dp, vertical = 4.dp).testTag("control-panel"), contentAlignment = Alignment.Center) {
                    if (caps != null) ControlPanel(ui, caps, controller, onMore = {
                        repeatCard = false; if (moreCard) closeCard("More… again"); moreCard = !moreCard
                    }, onRepeat = { closeCard("Repeat"); moreCard = false; repeatCard = !repeatCard })
                }
            }
            ShutterRow(ui, controller, onReview = { review = it }, presetsOpen = presetsOpen, onPresets = { presetsOpen = it },
                onSetups = { setupsOpen = true })
            }
          }
        }
        if (cardShown && caps != null) {
            // A tap anywhere outside the card closes it (the first tap does not reach the picture: intended), and so
            // does a downward swipe; then the card itself, bottom-anchored over the tab row, panel and shutter row.
            Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { closeCard("tap outside"); moreCard = false } }
                .swipeDownToClose { closeCard("swipe down"); moreCard = false })
            val config = androidx.compose.ui.platform.LocalConfiguration.current
            val limit = MoreCardSizing.limit(config.screenHeightDp.toFloat(), MoreCardSizing.isTablet(config.smallestScreenWidthDp))
            val coveredDp = with(density) { coveredPx.toDp().value }
            val maxWidth = MoreCardSizing.cardMaxWidth(config.screenWidthDp.toFloat(), config.screenHeightDp.toFloat())
            Box(Modifier.align(Alignment.BottomCenter).widthIn(max = maxWidth.dp).fillMaxWidth().onSizeChanged { cardPx = it }) {
                val done = { closeCard("done"); moreCard = false }
                val dismiss = { by: String -> closeCard(by); moreCard = false }
                when (moreTab) {
                    "Colour" -> AdjustCard(s, controller, done, onHelp, limit, coveredDp, dismiss)
                    "Focus" -> FocusCard(ui, controller, done, onHelp, limit, coveredDp, dismiss)
                    else -> ShootCard(s, caps, ui.darkInfo, controller, done, onHelp, limit, coveredDp, dismiss)
                }
            }
        }
        }
        review?.let { uri -> ReviewRoot(startUri = uri, onClose = { review = null }) }
        if (setupsOpen) SetupsScreen(controller, onHelp = onHelp) { setupsOpen = false }
        if (aboutOpen) AboutScreen { aboutOpen = false }
        if (manualOpen) ManualScreen { manualOpen = false }
        if (logOpen) LogScreen { logOpen = false }
        if (appearanceOpen) AppearanceScreen(controller) { appearanceOpen = false }
        RemoteHost(controller.remote, onHelp = onHelp)
        helpAnchor?.let { a -> ManualScreen(anchor = a) { helpAnchor = null } }
        ui.preflight?.let { p -> PreflightDialog(p, controller) }
        if (screenOff) {
            Box(Modifier.fillMaxSize().background(Color.Black).clickable { // fixed colour: screen off is black in every theme (the display looks off)
                // As the iPhone: a tap on a screen darkened by the power saver switches the saver off.
                if (saver.on && saver.remoteWatching) controller.powerSaver.setOn(false, "phone screen tap")
                if (s.screenOff) controller.updateSettings { it.copy(screenOff = false) }
            }.testTag("screen-off"))
        }
        // Over everything, the screen dark included: every touch ignored except a 1.5 s hold on Done.
        if (ui.mounting) MountingShield(onDone = { how -> controller.setMounting(false, "camera phone ($how)") })
    }
}

@Composable
private fun TopBar(ui: CameraUiState, c: CameraController, onScreenOff: () -> Unit, onSetups: () -> Unit, onAbout: () -> Unit,
                   onManual: () -> Unit, onLog: () -> Unit, onAppearance: () -> Unit) {
    val s = ui.settings
    var menu by remember { mutableStateOf(false) }
    val driftOn by c.driftArrowOn.collectAsStateWithLifecycle()
    val tipsOn by c.tipsOn.collectAsStateWithLifecycle()
    val suggestionsOn by c.suggestionsOn.collectAsStateWithLifecycle()
    // The page the ⋯ menu shows (MenuGroups.kt): the first page, Screen and power, About and diagnostics, or a choice
    // list; each opens in place of the one before so no page runs below the fold at 320 dp.
    var menuPage by remember { mutableStateOf(MenuPage.MAIN) }
    val menuScroll = rememberScrollState()
    var namesOpen by remember { mutableStateOf(false) }
    var diagnosticsOpen by remember { mutableStateOf(false) }
    val saverOn = c.powerSaver.state.collectAsStateWithLifecycle().value.on
    if (namesOpen) PhotoNamesDialog { namesOpen = false }
    if (diagnosticsOpen) DiagnosticsNoteDialog(from = "menu") { diagnosticsOpen = false }
    var feedbackOpen by remember { mutableStateOf(false) }
    if (feedbackOpen) FeedbackDialog(from = "menu") { feedbackOpen = false }
    // Kept problem logs (KeptLogs.kt): the menu row's dialog, and the question after a share that included them.
    var keptOpen by remember { mutableStateOf(false) }
    if (keptOpen) KeptLogsDialog(onSend = { keptOpen = false; diagnosticsOpen = true }, onClose = { keptOpen = false })
    val keptPrompt by DiagnosticsSend.pendingKeptPrompt.collectAsStateWithLifecycle()
    var backFromShare by remember { mutableStateOf(false) }
    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_RESUME) {
        if (DiagnosticsSend.pendingKeptPrompt.value > 0) backFromShare = true
    }
    if (backFromShare && keptPrompt > 0) KeptLogsAfterSendDialog(keptPrompt) { backFromShare = false; DiagnosticsSend.pendingKeptPrompt.value = 0 }
    val context = androidx.compose.ui.platform.LocalContext.current
    // Always-on logs (as the iPhone's "⋯ menu shown / closed"): menu.shown, menu.submenu (open / back), menu.closed
    // (an item chosen, dismissed, or the hold on ⋯), and menu.page_fits, the self-check that the page shown needs no
    // scrolling (FAIL logged as a warning with how far it runs over).
    fun openMenu() {
        menuPage = MenuPage.MAIN; menu = true
        DiagnosticsLog.info("menu.shown", mapOf("page" to MenuPage.MAIN.logName))
    }
    fun closeMenu(how: String, item: String? = null) {
        if (!menu) return
        DiagnosticsLog.info("menu.closed", mapOf("page" to menuPage.logName, "how" to how, "item" to item))
        menu = false   // the page stays while the menu fades out; openMenu() starts again at the first page
    }
    fun openPage(p: MenuPage) {
        DiagnosticsLog.info("menu.submenu", mapOf("action" to "open", "page" to p.logName, "from" to menuPage.logName))
        menuPage = p
    }
    fun pageBack() {
        val to = menuPage.parent ?: MenuPage.MAIN
        DiagnosticsLog.info("menu.submenu", mapOf("action" to "back", "page" to menuPage.logName, "to" to to.logName))
        menuPage = to
    }
    val levelOn by c.levelOn.collectAsStateWithLifecycle()
    val levelPitchOn by c.levelPitchOn.collectAsStateWithLifecycle()
    val keptLogs by DiagnosticsLog.keptCount.collectAsStateWithLifecycle()
    val menuRows = MenuGroups.rows(menuPage, saverOn, AppLanguage.canChoose, AppLanguage.SUPPORTED,
        showsLevel = ScopeModeRules.showsLevel(s.cameraMode), levelOn = levelOn,
        showsCalibrateLevel = ScopeLevelCalibration.offered(s.cameraMode), keptLogs = keptLogs)
    LaunchedEffect(menu, menuPage) {
        if (!menu) return@LaunchedEffect
        menuScroll.scrollTo(0)
        // Two frames, then a short wait: the popup is measured and placed before its scroll range is read.
        withFrameNanos { }; withFrameNanos { }; kotlinx.coroutines.delay(250)
        var tries = 0
        while (menuScroll.maxValue == Int.MAX_VALUE && tries++ < 10) kotlinx.coroutines.delay(100)   // not measured yet
        val over = menuScroll.maxValue
        val details = mapOf("page" to menuPage.logName, "rows" to menuRows.size + (if (menuPage == MenuPage.MAIN) 0 else 1),
            "fits" to if (over == 0) "PASS" else "FAIL", "overflowPx" to over)
        if (over == 0) DiagnosticsLog.info("menu.page_fits", details) else DiagnosticsLog.warn("menu.page_fits", details)
    }
    // E23: on the narrowest phones (under 380 dp: 320 dp with Display-size zoom) the first row has no room for the switch
    // beside Settings (layout matrix 2026-12-29: Settings cut to "…"), so both go to a second row, as on the iPhone at
    // 320 pt; wider, one row.
    val narrowBar = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp < TOP_BAR_SECOND_ROW_BELOW_DP
    Column(Modifier.fillMaxWidth()) {
    Row(Modifier.fillMaxWidth().height(44.dp).padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        // Scope / No scope (E23): first in the top bar; one button on a phone, both parts on a tablet.
        if (!narrowBar) ModeSwitch(s.cameraMode) { c.setCameraMode(it, "camera phone") }
        // MF while the focus is held by hand (or locked by AF centre or a tap); AF while it focuses by itself (iPhone
        // 470a70e). The test tag stays "ind-AF".
        val focusHeld = ui.afLocked || s.focusMode == FocusMode.MANUAL
        // Scope at infinity (the default there, ScopeFocusRule): ∞ instead of MF, no wider than MF (320 dp).
        val scopeInfinity = s.cameraMode == CameraMode.SCOPE && ScopeFocusRule.atInfinity(s, ui.caps?.minFocusDiopters ?: 0f)
        Indicator(if (scopeInfinity) "∞" else if (focusHeld) "MF" else "AF", focusHeld, tag = "AF",
            description = if (scopeInfinity) stringResource(R.string.scope_focus_infinity) else null)
        Indicator(if (s.exposureMode == ExposureMode.MANUAL) "M" else "AE", ui.aeLocked || s.exposureMode == ExposureMode.MANUAL)
        Indicator("WB", s.wbLocked)
        if (narrowBar) Spacer(Modifier.weight(1f)) else SettingsButton(c, s, onSetups, Modifier.weight(1f))
        FullScreenIcon(enter = true, modifier = Modifier.clickable { c.updateSettings { it.copy(fullScreen = true) } }
            .padding(8.dp).testTag("fullscreen"))
        LoupeIcon(s.loupe, "loupe") { c.updateSettings { it.copy(loupe = !it.loupe) } }
        Box {
            // Hold ⋯: Night ↔ the last non-Night theme (the same as ⋯ → Night).
            Icon(Icons.Default.MoreVert, stringResource(R.string.more), tint = th.text,
                modifier = Modifier.turnsWithHold().pressAndHold(stringResource(R.string.hold_action_night)) { closeMenu("hold"); c.toggleNightMode("screen") }
                    .clickable { openMenu() }.padding(8.dp).testTag("menu"))
            @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
            DropdownMenu(expanded = menu, onDismissRequest = { closeMenu("dismissed") }, scrollState = menuScroll,
                modifier = Modifier.semantics { testTagsAsResourceId = true }) {
                // A page other than the first starts with its name, which goes back one page.
                if (menuPage != MenuPage.MAIN) {
                    DropdownMenuItem(text = { Text("‹  " + menuPageTitle(menuPage), fontWeight = FontWeight.Bold) },
                        modifier = Modifier.testTag(MenuGroups.BACK_TAG), onClick = { pageBack() })
                }
                val chosenLanguage = if (menuPage == MenuPage.LANGUAGE) AppLanguage.chosen(context) else null
                menuRows.forEach { tag ->
                    // An item that acts closes the menu first (logged with the item's tag).
                    val pick: (() -> Unit) -> Unit = { act -> closeMenu("chosen", tag); act() }
                    when {
                        // Scope only, first (feat/scopelevelcal): the hold-still countdown, then the level calibration.
                        tag == ScopeLevelCalibration.MENU_TAG -> MenuAction(stringResource(R.string.menu_calibrate_level), tag) {
                            pick { c.startScopeLevelCalibration("the ⋯ menu (camera phone)") }
                        }
                        tag == "menu-grid" -> MenuToggle(stringResource(R.string.menu_grid), s.grid, tag) {
                            pick { c.updateSettings { it.copy(grid = !it.grid) } }
                        }
                        tag == "menu-warnings" -> MenuToggle(stringResource(R.string.menu_warnings), s.exposureWarnings, tag) {
                            pick { c.updateSettings { it.copy(exposureWarnings = !it.exposureWarnings) } }
                        }
                        // Night is a theme (Design/Themes.md): on = Night, off = the theme used before it.
                        tag == "menu-night" -> MenuToggle(stringResource(R.string.menu_night), s.nightMode, tag) {
                            pick { c.toggleNightMode("menu") }
                        }
                        tag == "menu-appearance" -> MenuAction(stringResource(R.string.appearance), tag) { pick { onAppearance() } }
                        tag == "menu-names" -> MenuAction(stringResource(R.string.names_menu), tag) { pick { namesOpen = true } }
                        // Screen and power: Screen off, Field power saver and its battery level (iPhone 3d966a3), and
                        // Bright view (hidden while the saver is on).
                        tag == "menu-screen-off" -> MenuAction(stringResource(R.string.menu_screen_off), tag) { pick { onScreenOff() } }
                        tag == "menu-power-saver" -> PowerSaverMenuRow(c) { closeMenu("chosen", tag) }
                        // The drift arrow on the picture (where the subject drifts, and when it leaves the view).
                        tag == "menu-drift" -> MenuToggle(stringResource(R.string.drift_arrow), driftOn, tag) {
                            pick { c.setDriftArrow(!driftOn, "menu") }
                        }
                        // E23 No scope: the level line (levelIndicator, on by default).
                        tag == "menu-level" -> MenuToggle(stringResource(R.string.menu_level), levelOn, tag) {
                            pick { c.setLevelIndicator(!levelOn, "menu") }
                        }
                        // The level's front/back tilt readout (operator 2026-12-30), listed only while the level is on.
                        tag == "menu-level-pitch" -> MenuToggle(stringResource(R.string.menu_level_pitch), levelPitchOn, tag) {
                            pick { c.setLevelPitch(!levelPitchOn, "menu") }
                        }
                        // The "!" tips on the picture (TipBadge.kt, plan E16).
                        tag == "menu-tips" -> MenuToggle(stringResource(R.string.tips), tipsOn, tag) {
                            pick { c.setTips(!tipsOn, "menu") }
                        }
                        // The smart-suggestion chips (SuggestionChip.kt, plan E29), beside Tips.
                        tag == "menu-suggestions" -> MenuToggle(stringResource(R.string.suggestions), suggestionsOn, tag) {
                            pick { c.setSuggestions(!suggestionsOn, "menu") }
                        }
                        // Flip picture (FlipMode.kt, E13): Off, Mirror, Upside down, Turned round.
                        tag.startsWith("flip-") -> {
                            val mode = FlipMode.of(tag.removePrefix("flip-"))
                            MenuToggle(flipName(mode), c.flip.value == mode, tag) { pick { c.setFlip(mode, "menu") } }
                        }
                        tag.startsWith("power-mode-") -> FieldPowerMode.fromKey(tag.removePrefix("power-mode-"))?.let { m ->
                            PowerModeChoiceRow(c, m) { closeMenu("chosen", tag) }
                        }
                        // Bright view: Off, +1 … +4 stops (the live picture only, never photos), as the iPhone's submenu.
                        tag.startsWith("bright-") -> {
                            val n = tag.removePrefix("bright-").toInt()
                            MenuToggle(if (n == 0) stringResource(R.string.off) else stringResource(R.string.bright_stops, n), s.brightView == n, tag) {
                                pick { c.setBrightView(n, "menu") }
                            }
                        }
                        // Zebra level (ZebraLevel.kt): how bright a part must be to be marked; choosing one turns the
                        // exposure warnings on (the level only shows with them).
                        tag.startsWith("zebra-") -> {
                            val level = tag.removePrefix("zebra-").toInt()
                            MenuToggle(stringResource(R.string.zebra_percent, level), s.zebraLevel == level, tag) {
                                pick { c.setZebraLevel(level, "menu") }
                            }
                        }
                        // Language: one choice for everything shown (app, remote page, manual); Android 13 and later.
                        tag.startsWith("language-") -> {
                            val code = tag.removePrefix("language-").takeIf { it != "phone" }
                            val label = when (code) { null -> stringResource(R.string.language_phone); "cs" -> "Čeština"; else -> "English" }
                            MenuToggle(label, chosenLanguage == code, tag) { pick { AppLanguage.choose(context, code) } }
                        }
                        // About and diagnostics. Send diagnostics: the optional note first (iPhone 97876a4), then the
                        // share sheet. Send feedback (build 10): Idea / Problem / Praise and a note, by e-mail.
                        tag == "menu-about" -> MenuAction(stringResource(R.string.about), tag) { pick { onAbout() } }
                        tag == "menu-manual" -> MenuAction(stringResource(R.string.manual_title), tag) { pick { onManual() } }
                        tag == "menu-diagnostics" -> MenuAction(stringResource(R.string.send_diagnostics), tag) { pick { diagnosticsOpen = true } }
                        tag == "menu-kept" -> MenuAction(stringResource(R.string.kept_logs_row, keptLogs), tag) { pick { keptOpen = true } }
                        tag == "menu-feedback" -> MenuAction(stringResource(R.string.send_feedback), tag) { pick { feedbackOpen = true } }
                        tag == "menu-log" -> MenuAction(stringResource(R.string.view_log), tag) { pick { onLog() } }
                        tag == "menu-remote" -> MenuAction(stringResource(R.string.remote_menu), tag) { pick { c.remote.openSheet() } }
                        else -> {
                            val page = MenuGroups.pageOpenedBy(tag)
                            if (page == null) {
                                // A row MenuGroups lists that this screen cannot draw: a build mistake, never silent.
                                LaunchedEffect(tag) { DiagnosticsLog.error("menu.row_unknown", mapOf("tag" to tag, "page" to menuPage.logName)) }
                            } else {
                                // The current choice beside the › (so a long Czech label does not wrap onto it).
                                val value = when (page) {
                                    MenuPage.BRIGHT -> if (s.brightView > 0) "+${s.brightView}" else null
                                    MenuPage.POWER_AUTO -> powerAutoValue(c)
                                    // Short form beside the › (Zrcadlo, Převráceně, Půl otáčky), so neither the row's name
                                    // nor the value is cut at 320 dp in Czech (review E13 2026-12-27).
                                    MenuPage.FLIP -> c.flip.value.takeIf { it != FlipMode.OFF }?.let { flipShortName(it) }
                                    MenuPage.ZEBRA -> "${s.zebraLevel} %"
                                    else -> null
                                }
                                MenuSubmenu(menuPageTitle(page), tag, on = page == MenuPage.BRIGHT && s.brightView > 0, value = value) {
                                    openPage(page)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if (narrowBar) {
        // The second row (narrowest phones): the switch on one line, then Settings with the room it needs.
        Row(Modifier.fillMaxWidth().height(36.dp).padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            ModeSwitch(s.cameraMode, oneLine = true) { c.setCameraMode(it, "camera phone") }
            SettingsButton(c, s, onSetups, Modifier.weight(1f))
        }
    }
    }
}

/** Narrower than this, the top bar takes a second row for the mode switch and Settings (E23, as the iPhone at 320 pt). */
private const val TOP_BAR_SECOND_ROW_BELOW_DP = 380

/** Narrower than this, the mode switch is one button (icon over its short name); wider, both parts with full names. */
private const val MODE_SPLIT_FROM_DP = 600

/**
 * The Scope / No scope switch (E23 design section 7). On a phone: one button, the current mode's icon over its short
 * name ("Scope" / "No scope", Czech "Dalek." / "Bez"); a tap switches. On a tablet (600 dp and wider): both parts,
 * the current one filled. TalkBack: "Mode: Scope. Double-tap to switch to No scope."
 * The part that is on also has a 2 dp green outline (th.good), and the one-button forms (which show the mode that is on)
 * have it as their outline (operator 2026-12-30: "highlight the outline of the button that is on with a green line so it
 * is clear that one is active"); TalkBack says "selected" on it.
 */
@Composable
private fun ModeSwitch(mode: CameraMode, oneLine: Boolean = false, onSwitch: (CameraMode) -> Unit) {
    val wide = androidx.compose.ui.platform.LocalConfiguration.current.screenWidthDp >= MODE_SPLIT_FROM_DP
    val scopeName = stringResource(R.string.mode_scope)
    val noScopeName = stringResource(R.string.mode_no_scope)
    val name = { m: CameraMode -> if (m == CameraMode.SCOPE) scopeName else noScopeName }
    val icon = { m: CameraMode -> if (m == CameraMode.SCOPE) "🔭" else "📷" }
    val a11y = stringResource(R.string.mode_a11y, name(mode), name(mode.other))
    if (wide) {
        Row(Modifier.padding(end = 10.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))
            .testTag("mode-switch-wide")) {
            CameraMode.entries.forEach { m ->
                val on = m == mode
                // Each part its own control (TalkBack: its name, and "selected" on the current one; the whole sentence on the current).
                Text("${icon(m)} ${name(m)}", color = if (on) th.onOn else th.text, fontSize = 13.sp, maxLines = 1,
                    modifier = Modifier.background(if (on) Yellow else Color.Transparent)
                        .then(if (on) Modifier.border(2.dp, th.good, RoundedCornerShape(8.dp)) else Modifier)
                        .semantics { selected = on; if (on) contentDescription = a11y }.clickable { if (!on) onSwitch(m) }
                        .padding(horizontal = 10.dp, vertical = 5.dp).testTag(if (m == CameraMode.SCOPE) "mode-scope" else "mode-noscope"))
            }
        }
    } else if (oneLine) {
        // The narrow bar's second row: icon and short name on one line (the tags as below).
        val short = stringResource(if (mode == CameraMode.SCOPE) R.string.mode_scope_short else R.string.mode_no_scope_short)
        Text("${icon(mode)} $short", color = th.text, fontSize = 13.sp, maxLines = 1,
            modifier = Modifier.padding(end = 8.dp).clip(RoundedCornerShape(8.dp)).border(2.dp, th.good, RoundedCornerShape(8.dp))
                .clickable { onSwitch(mode.other) }.semantics { contentDescription = a11y; selected = true }
                .padding(horizontal = 8.dp, vertical = 4.dp).testTag(if (mode == CameraMode.SCOPE) "mode-switch-scope" else "mode-switch-noscope"))
    } else {
        val short = stringResource(if (mode == CameraMode.SCOPE) R.string.mode_scope_short else R.string.mode_no_scope_short)
        Column(Modifier.padding(end = 6.dp).clip(RoundedCornerShape(8.dp)).border(2.dp, th.good, RoundedCornerShape(8.dp))
            .clickable { onSwitch(mode.other) }.semantics(mergeDescendants = true) { contentDescription = a11y; selected = true }
            // The tag names the mode shown (device tests read the state from it; TalkBack reads the description).
            // 6 dp across and 3 dp down inside the 2 dp outline: the short name (Czech "Dalek.") clear of the outline
            // (layout matrix 2026-12-31, 411 dp: with 4 / 1 dp it touched the outline and measured as cut short).
            .padding(horizontal = 6.dp, vertical = 3.dp).testTag(if (mode == CameraMode.SCOPE) "mode-switch-scope" else "mode-switch-noscope"),
            horizontalAlignment = Alignment.CenterHorizontally) {
            Text(icon(mode), fontSize = 15.sp, lineHeight = 17.sp, maxLines = 1)
            Text(short, color = th.text, fontSize = 9.sp, lineHeight = 10.sp, maxLines = 1)
        }
    }
}

@Composable
private fun MenuToggle(label: String, on: Boolean, tag: String, onClick: () -> Unit) {
    DropdownMenuItem(text = { Text((if (on) "✓  " else "     ") + label) }, onClick = onClick, modifier = Modifier.testTag(tag))
}

/** A ⋯ menu row that acts (lined up with the toggles' labels). */
@Composable
private fun MenuAction(label: String, tag: String, onClick: () -> Unit) {
    DropdownMenuItem(text = { Text("     $label") }, onClick = onClick, modifier = Modifier.testTag(tag))
}

/** A ⋯ menu row that opens a page of the menu (MenuGroups): its name, then the current choice if any, then ›. */
@Composable
private fun MenuSubmenu(label: String, tag: String, on: Boolean = false, value: String? = null, onClick: () -> Unit) {
    DropdownMenuItem(text = { Text((if (on) "✓  " else "     ") + label) }, onClick = onClick, modifier = Modifier.testTag(tag),
        trailingIcon = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                // Capped so the row's own name keeps most of the width (it never squeezes the name at 320 dp).
                if (value != null) Text(value, color = th.dim, fontSize = 14.sp, maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 96.dp).padding(end = 6.dp))
                Text("›", fontSize = 18.sp)
            }
        })
}

/** The name of a ⋯ menu page, as on the row that opens it and on its back row. */
@Composable
private fun menuPageTitle(page: MenuPage): String = when (page) {
    MenuPage.MAIN -> stringResource(R.string.more)
    MenuPage.SCREEN_POWER -> stringResource(R.string.menu_screen_power)
    MenuPage.POWER_AUTO -> stringResource(R.string.power_mode)
    MenuPage.BRIGHT -> stringResource(R.string.bright_view)
    MenuPage.FLIP -> stringResource(R.string.flip_picture)
    MenuPage.HINTS -> stringResource(R.string.menu_hints)
    MenuPage.ZEBRA -> stringResource(R.string.zebra_level)
    MenuPage.LANGUAGE -> stringResource(R.string.language)
    MenuPage.ABOUT_DIAGNOSTICS -> stringResource(R.string.menu_about_diagnostics)
}

/**
 * Build 13 phone hold, No scope (spec item 5): the camera screen's icons and short labels turn to stay readable while the
 * phone is held sideways or upside down; the layout stays put (as Apple's Camera). The turn (degrees, animated) is set
 * by CameraScreen from the controller's hold (always 0 in Scope) and read in the draw phase only, so a turn redraws the
 * icons without recomposing the screen.
 */
internal object HoldIcons {
    val turn = androidx.compose.runtime.mutableFloatStateOf(0f)
}

/** An icon or short label that turns with the phone's hold (HoldIcons); its place and size do not change. */
internal fun Modifier.turnsWithHold(): Modifier = this.graphicsLayer { rotationZ = HoldIcons.turn.floatValue }

/** D5: what the preview's correction needs (kept on the TextureView's tag; PhoneHold.previewFix). */
private data class PreviewTurn(val bufferW: Int, val bufferH: Int, val rawSensorOrientation: Int, val displayRotation: Int)

/**
 * D5 (build 13): turns and un-stretches the live preview when the display is rotated from the device's natural
 * orientation (a landscape-native tablet or an unfolded foldable shown in portrait); nothing on a phone. Logged once
 * per change of the correction.
 */
private fun applyPreviewTurn(tv: TextureView) {
    val t = tv.tag as? PreviewTurn ?: return
    val fix = PhoneHold.previewFix(tv.width.toFloat(), tv.height.toFloat(), t.bufferW, t.bufferH, t.rawSensorOrientation, t.displayRotation)
    if (fix == null) {
        if (!tv.getTransform(null).isIdentity) tv.setTransform(null)
    } else {
        val cx = tv.width / 2f; val cy = tv.height / 2f
        val content = android.graphics.RectF(0f, 0f, fix.contentW, fix.contentH).apply { offset(cx - centerX(), cy - centerY()) }
        val m = android.graphics.Matrix()
        m.setRectToRect(android.graphics.RectF(0f, 0f, tv.width.toFloat(), tv.height.toFloat()), content, android.graphics.Matrix.ScaleToFit.FILL)
        m.postRotate(fix.rotateDeg.toFloat(), cx, cy)
        m.postScale(fix.scale, fix.scale, cx, cy)
        tv.setTransform(m)
    }
    val key = "$t ${tv.width}x${tv.height} $fix"
    if (key != lastPreviewTurnLogged) {
        lastPreviewTurnLogged = key
        DiagnosticsLog.info("hold.preview", mapOf("code" to PhoneHold.CODE, "displayRotation" to t.displayRotation,
            "sensorOrientation" to t.rawSensorOrientation, "view" to "${tv.width}x${tv.height}", "buffer" to "${t.bufferW}x${t.bufferH}",
            "line" to if (fix == null) "phone hold: live preview not turned (display rotation ${t.displayRotation}°) [${PhoneHold.CODE}]"
                else "phone hold: live preview turned ${fix.rotateDeg}° and scaled ${String.format(java.util.Locale.US, "%.3f", fix.scale)} " +
                    "(display rotation ${t.displayRotation}°, content ${fix.contentW.toInt()}x${fix.contentH.toInt()}) [${PhoneHold.CODE}]"))
    }
}
private var lastPreviewTurnLogged: String? = null

@Composable
private fun FullScreenIcon(enter: Boolean, modifier: Modifier = Modifier) {
    val col = th.text
    Canvas(modifier.size(22.dp).turnsWithHold()) {
        val w = size.width; val k = w * 0.32f; val st = Stroke(2.2f)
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
private fun Indicator(label: String, on: Boolean, tag: String = label, description: String? = null) {
    // Locked: filled with On and black-or-white text (Design/Themes.md: On is text only on panels; this sits on the
    // background, where Daylight's On is 4.1:1).
    Text(label, color = if (on) th.onOn else Dim, fontSize = 14.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(end = 8.dp).turnsWithHold().background(if (on) Yellow else Color.Transparent, RoundedCornerShape(4.dp))
            .padding(horizontal = 3.dp).testTag("ind-$tag")
            .then(if (description != null) Modifier.semantics { contentDescription = description } else Modifier))
}

/**
 * Scope focus not at infinity (ScopeFocusRule.showsChip): "Focus manual 0.83" or "Focus auto" with ∞, in the warning
 * colour; a tap goes back to focus at infinity (the ∞ button's path).
 */
@Composable
private fun ScopeFocusChip(s: CameraSettings, nearestDiopters: Float, onInfinity: () -> Unit) {
    val text = if (s.focusMode == FocusMode.MANUAL)
        stringResource(R.string.scope_focus_manual, String.format(java.util.Locale.getDefault(), "%.2f", ScopeFocusRule.lensOf(s.focusDiopters, nearestDiopters)))
        else stringResource(R.string.scope_focus_auto)
    val back = stringResource(R.string.scope_focus_back)
    Text("$text  ∞", color = th.ink(th.warning), fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1,
        modifier = Modifier.padding(top = 4.dp).background(th.warning, RoundedCornerShape(10.dp))
            .clickable(onClickLabel = back) { onInfinity() }.padding(horizontal = 8.dp, vertical = 3.dp)
            .semantics { contentDescription = "$text – $back" }.testTag("scope-focus-chip"))
}

/**
 * The loupe button. On: a yellow tile with a dark lens, so on and off stay apart in night mode too, where the red
 * filter turns both yellow and white into the same red (iPhone 74bd388 made Loupe visible in night mode).
 */
@Composable
private fun LoupeIcon(on: Boolean, tag: String, onClick: () -> Unit) {
    Icon(Icons.Default.Search, stringResource(R.string.loupe), tint = if (on) th.onOn else th.text,
        modifier = Modifier.padding(horizontal = 2.dp).turnsWithHold().clip(RoundedCornerShape(8.dp)).background(if (on) Yellow else Color.Transparent)
            .clickable(onClick = onClick).padding(6.dp).testTag(tag))
}

/**
 * Settings (called Setups until 2026-12-25; code, logs and test tags keep "setups"), iPhone 0342b20 and 74bd388: shows
 * the framing in use, else the configuration in use, else "Settings", with an orange dot when a setting changed since
 * loading. One tap shows the quick choice (five at most: pinned first, then the most recently loaded, QuickSettings.kt)
 * and All settings…; with nothing saved it opens the Settings screen directly.
 */
@Composable
private fun SettingsButton(c: CameraController, s: CameraSettings, onSetups: () -> Unit, modifier: Modifier) {
    val setups by c.setups.collectAsStateWithLifecycle()
    val changed = remember(setups, s) { !c.setupChanges().isNullOrEmpty() }
    // The current mode's configurations only (E23); All settings… lists both.
    val quick = setups.quickList(s.cameraMode)
    // Ready-made configurations by their name in the chosen language; the stored name is what is loaded and pinned.
    val label = ReadyMade.label(androidx.compose.ui.platform.LocalContext.current)
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        val hint = if (quick.isEmpty()) null else stringResource(R.string.quick_hint)
        // Hold: the full Settings list at once (the same as the quick choice's All settings…).
        Row(Modifier.clip(RoundedCornerShape(8.dp)).pressAndHold(stringResource(R.string.hold_action_all_settings)) {
                open = false
                DiagnosticsLog.info(Hold.SETTINGS.event, mapOf("quick" to quick.size, "source" to "screen"))
                onSetups()
            }.clickable(onClickLabel = hint) {
                if (quick.isEmpty()) onSetups() else open = true
            }.padding(horizontal = 6.dp, vertical = 6.dp).testTag("setups-open"), verticalAlignment = Alignment.CenterVertically) {
            Text(setups.framingInUse ?: setups.configInUse?.takeIf { setups.configs.containsKey(it) }?.let { setups.shownName(it, label) }
                    ?: stringResource(R.string.setups),
                color = th.text, fontSize = 13.sp, maxLines = 1,
                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
            if (changed) Box(Modifier.padding(start = 4.dp).size(8.dp).background(th.warning, CircleShape).testTag("setups-dot"))
        }
        @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, modifier = Modifier.semantics { testTagsAsResourceId = true }) {
            quick.forEachIndexed { i, item ->
                // Pinned: a pin; the one in use: a tick; otherwise a clock (recent or from the list), as the iPhone.
                val mark = when {
                    item.source == QuickSettings.Source.PINNED -> "📌"
                    item.name == setups.configInUse -> "✓"
                    else -> "🕘"
                }
                // Hold an item: pin or unpin it (five at most, as the Settings screen's pins).
                val pinned = item.name in setups.pinned
                DropdownMenuItem(text = { Text("$mark  ${setups.shownName(item.name, label)}", maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis) },
                    modifier = Modifier.pressAndHold(stringResource(if (pinned) R.string.hold_action_unpin else R.string.hold_action_pin)) {
                        c.togglePin(item.name, "screen")
                    }.testTag("quick-$i"),
                    onClick = {
                        open = false
                        // Names the user typed are never logged: position in the library and why it is offered.
                        DiagnosticsLog.info("setups.quick_choice", mapOf("index" to setups.configs.keys.indexOf(item.name), "row" to i,
                            "why" to item.source.name.lowercase(), "count" to quick.size))
                        c.loadConfig(item.name)
                    })
            }
            // The one-time hint for holding an item, at the foot of the list the first time it opens.
            val context = androidx.compose.ui.platform.LocalContext.current
            val quickHint = remember { !HoldHintStore.hints(context).wasShown(Hold.QUICK_ITEM) }
            if (quickHint && quick.isNotEmpty()) {
                LaunchedEffect(Unit) { HoldHintStore.markShown(context, Hold.QUICK_ITEM, "quick choice") }
                Text("💡 " + stringResource(R.string.hold_hint_quick), color = Dim, fontSize = 12.sp, maxLines = 2,
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp).testTag("quick-hold-hint"))
            }
            androidx.compose.material3.HorizontalDivider()
            DropdownMenuItem(text = { Text(stringResource(R.string.quick_all)) }, modifier = Modifier.testTag("quick-all"),
                onClick = {
                    open = false
                    DiagnosticsLog.info("setups.quick_all")
                    onSetups()
                })
        }
    }
}

@Composable
private fun Picture(ui: CameraUiState, c: CameraController, modifier: Modifier, warnings: List<PhoneWarning>, hot: Boolean, screenOff: Boolean,
                    moreCard: Boolean, onCloseMore: () -> Unit, repeatCard: Boolean, onCloseRepeat: () -> Unit,
                    onHelp: (String) -> Unit, hintHolds: Set<Hold>, onVideoSettings: () -> Unit = {}) {
    val s = ui.settings
    val caps = ui.caps
    val view = pictureView(ui)
    var pictureSize by remember { mutableStateOf(androidx.compose.ui.unit.IntSize.Zero) }
    // Enhanced live view: the picture adjustments on the GPU; off while the phone is hot (it heats the phone most).
    // Field power saver: Original live picture without Bright view (the settings stay as chosen).
    val saverOn = c.powerSaver.state.collectAsStateWithLifecycle().value.on
    val enhanced = s.enhancedView && !hot && !s.adjustments.isNeutral && !saverOn
    val brightView = if (saverOn) 0 else s.brightView
    val dark = ui.frameStats?.let { PictureAdjust.darkLevel(it.histogram) } ?: 0f
    val currentView by rememberUpdatedState(view)
    val currentUi by rememberUpdatedState(ui)
    val tapGuard = remember { PinchTapGuard() }
    // Full-screen drags (FullScreenGestures.kt): their readout, texts and whether they are on now.
    val dragReadout = remember { FullScreenDragReadout() }
    val currentDragTexts by rememberUpdatedState(rememberFullScreenDragTexts())
    val fsDrags = s.fullScreen && !ui.mounting && !screenOff
    val currentFsDrags by rememberUpdatedState(fsDrags)
    // Flip picture (FlipMode.kt, E13): the preview and the overlay canvas get the same scale transform, so they agree;
    // taps on the canvas come back through it, so the camera point needs no mapping.
    val flip = c.flip.collectAsStateWithLifecycle().value
    // D5 (build 13): the display's rotation from the device's natural orientation, for the preview's correction.
    val displayRot = c.displayRotation.collectAsStateWithLifecycle().value
    LaunchedEffect(view) { c.visibleArea = floatArrayOf(view.x0, view.y0, view.x1, view.y1) }

    Box(modifier, contentAlignment = Alignment.Center) {
        Box(Modifier.aspectRatio(3f / 4f, matchHeightConstraintsFirst = true).clipToBounds()) {
            AndroidView(
                modifier = Modifier.fillMaxSize().graphicsLayer {
                    // Scale about the centre, flipped per axis; the loupe's centre (cx, cy) is then shown at the
                    // flipped place, so the shift that brings it to the middle uses the flipped offset.
                    scaleX = view.scale * flip.scaleX; scaleY = view.scale * flip.scaleY
                    translationX = -(view.cx - 0.5f) * size.width * view.scale * flip.scaleX
                    translationY = -(view.cy - 0.5f) * size.height * view.scale * flip.scaleY
                }.testTag("preview"),
                factory = { ctx ->
                    TextureView(ctx).apply {
                        // D5: the correction needs the view's laid-out size, so it is applied again after each layout.
                        addOnLayoutChangeListener { v, _, _, _, _, _, _, _, _ -> applyPreviewTurn(v as TextureView) }
                        surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                            override fun onSurfaceTextureAvailable(st: SurfaceTexture, w: Int, h: Int) = c.onSurfaceAvailable(st)
                            override fun onSurfaceTextureSizeChanged(st: SurfaceTexture, w: Int, h: Int) {}
                            override fun onSurfaceTextureDestroyed(st: SurfaceTexture): Boolean { c.onSurfaceDestroyed(); return true }
                            override fun onSurfaceTextureUpdated(st: SurfaceTexture) {}
                        }
                    }
                },
                update = { tv ->
                    // D5 (build 13): a display rotated from the device's natural orientation (a landscape-native tablet
                    // shown in portrait) gets the preview turned and un-stretched (PhoneHold.previewFix); phones: none.
                    tv.tag = PreviewTurn(caps?.previewSize?.width ?: 0, caps?.previewSize?.height ?: 0, caps?.rawSensorOrientation ?: 90, displayRot)
                    applyPreviewTurn(tv)
                    val camW = caps?.previewSize?.height ?: 1080  // portrait: the camera's short side runs across
                    // The effect runs in the view's own pixels, before the zoom/loupe scaling of graphicsLayer.
                    AdjustShader.apply(tv, if (enhanced) s.adjustments else null, dark, tv.width.toFloat() / camW, brightView)
                },
            )
            // J18: the result built so far covers the live view (which keeps running underneath); the aids stay on top.
            ui.liveComposite?.preview?.let { b ->
                androidx.compose.foundation.Image(b.asImageBitmap(), null, contentScale = androidx.compose.ui.layout.ContentScale.Fit,
                    modifier = Modifier.fillMaxSize().background(th.background).testTag("live-composite-picture"))
            }
            // Grid and the tapped-spot square in the theme's colours (the picture itself is never tinted).
            val gridColour = th.text.copy(alpha = 0.45f); val tapColour = th.on
            // Photos' aspect ratio: the theme's background over what a photo will not keep (dark in every ready-made theme).
            val maskColour = th.background.copy(alpha = 0.6f)
            Canvas(Modifier.fillMaxSize()
                // Flip picture: the overlays and the touches share the preview's flip (taps arrive un-flipped).
                .graphicsLayer { scaleX = flip.scaleX; scaleY = flip.scaleY }
                // First, so it sees the fingers before the tap and loupe-drag handlers and cancels them once a pinch starts.
                .pinchControls(c, tapGuard) { currentUi }
                // Full screen: one finger up/down for exposure, sideways for shutter speed (FullScreenGestures.kt).
                .fullScreenDrags(c, enabled = { currentFsDrags }, ui = { currentUi }, readout = dragReadout, texts = { currentDragTexts })
                // Hold (0.5 s, one finger, not moving): focus and expose there and lock both, "AE/AF LOCK" (as Apple's
                // Camera). After the pinch, which cancels it; before the tap and loupe drag, which it then stops.
                .onSizeChanged { pictureSize = it }
                .pressAndHold(stringResource(R.string.hold_action_lock), enabled = ui.ready) { p ->
                    val (u, v) = if (p.isSpecified && pictureSize.width > 0)
                        currentView.toPicture(p.x, p.y, pictureSize.width.toFloat(), pictureSize.height.toFloat()) else 0.5f to 0.5f
                    c.holdLockAt(u, v, "screen")
                }
                .pointerInput(Unit) {
                    detectTapGestures(
                        onTap = { p ->
                            val (u, v) = currentView.toPicture(p.x, p.y, size.width.toFloat(), size.height.toFloat())
                            val why = tapGuard.ignoreReason(android.os.SystemClock.uptimeMillis())
                            if (why != null) {
                                DiagnosticsLog.info("touch.tap_ignored", mapOf("x" to u, "y" to v, "why" to why))
                            } else c.tapToFocus(u, v)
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
                if (s.grid) drawGrid(gridColour)
                // Photos' aspect ratio: the area outside the part a photo keeps is dimmed (the picture keeps its size).
                // The canvas is the photo's picture (in-app zoom included); not in Video mode (no mask then) nor while
                // the loupe magnifies.
                if (!s.loupe) ui.aspectMask?.let { drawAspectMask(it, maskColour, gridColour) }
                ui.tapPoint?.let { (u, v) -> drawTapSquare(u, v, view, tapColour) }
            }
            // The badge column's height (px): the banner goes below it (it lay over ARMED / PAUSED, build 13 leftovers).
            var badgeColumnPx by remember { mutableStateOf(0) }
            Column(Modifier.align(Alignment.TopStart).padding(8.dp).onSizeChanged { badgeColumnPx = it.height }) {
                ShakeDot(ui.shake)
                ui.recordingSince?.let { RecBadge(it, c) }
                // Video pre-roll armed (J11): the last seconds are being kept; a press saves them with what follows.
                if (ui.preRollArmed && ui.recordingSince == null) Badge(stringResource(R.string.preroll_armed), th.error, filled = true)
                when (ui.triggerState) {
                    TriggerState.ARMED -> Badge(stringResource(R.string.armed_badge), Yellow, filled = true)
                    TriggerState.PAUSED -> Badge(stringResource(R.string.paused_badge), th.warning, filled = true)
                    else -> {}
                }
                if (ui.waitingSteady) Badge(stringResource(R.string.waiting_steady), Yellow, filled = true)
                // Scope focus off infinity: says so, and one tap goes back (ScopeFocusRule, operator 2026-12-30).
                val nearest = ui.caps?.minFocusDiopters ?: 0f
                if (ScopeFocusRule.showsChip(s.cameraMode, ui.mounting, ui.scopeFocusOn, ScopeFocusRule.atInfinity(s, nearest))) {
                    ScopeFocusChip(s, nearest) { c.scopeFocusBackToInfinity("camera phone chip") }
                }
                // Bright view is on: say so, so nobody judges exposure from a brightened picture; a tap turns it off.
                if (saverOn) PowerSaverChip(c)
                else if (brightView > 0) {
                    Text("☀ " + stringResource(R.string.bright_chip, s.brightView), color = th.onAction, fontSize = 12.sp, fontWeight = FontWeight.Bold,
                        maxLines = 1, modifier = Modifier.padding(top = 4.dp).background(th.action, RoundedCornerShape(10.dp))
                            .clickable { c.setBrightView(0, "chip") }.padding(horizontal = 8.dp, vertical = 3.dp).testTag("bright-chip"))
                }
                PhoneWarnings(warnings)
                PictureNotesView(ui.notes)
            }
            // After a hold on the picture: the yellow lock label, by what is locked now (a tap or Unlock ends it).
            // Its size (px) is kept for the "!", which keeps clear of it (TipBadgePlace); none while it is not shown.
            var lockLabelPx by remember { mutableStateOf(androidx.compose.ui.unit.IntSize.Zero) }
            val lockLabel = HoldLock.label(ui.holdLock, ui.afLocked, ui.aeLocked)
            lockLabel?.let { l ->
                Text(stringResource(when (l) {
                    HoldLock.Label.BOTH -> R.string.hold_lock_label_both
                    HoldLock.Label.AF -> R.string.hold_lock_label_af
                    HoldLock.Label.AE -> R.string.hold_lock_label_ae
                }), color = th.onOn, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                    modifier = Modifier.align(Alignment.TopCenter).padding(top = 6.dp).onSizeChanged { lockLabelPx = it }
                        .background(Yellow, RoundedCornerShape(4.dp))
                        .padding(horizontal = 6.dp, vertical = 2.dp).testTag("hold-lock-label"))
            }
            // The Photo / Video switch (J10), bottom left of the live picture: Video picks Video mode, Photo the photo
            // mode used last; a hold opens the video settings. Not over the loupe's position box, a card or mounting, nor
            // during a Repeat run (its status line takes the bottom of the picture; the switch is refused then anyway).
            val pvShown = !s.loupe && !moreCard && !repeatCard && !ui.mounting && !s.fullScreen && ui.repeatStatus == null
            if (pvShown) {
                PhotoVideoSwitch(s.shootMode == ShootMode.VIDEO, enabled = ui.recordingSince == null,
                    onSwitch = { video -> c.setPhotoVideo(video, "screen") },
                    onHold = { c.setPhotoVideo(true, "screen hold"); onVideoSettings() },
                    modifier = Modifier.align(Alignment.BottomStart).padding(6.dp))
            }
            if (repeatCard) RepeatCard(s, c, onCloseRepeat, onHelp, Modifier.align(Alignment.BottomCenter))
            ui.repeatStatus?.let { RepeatLine(it, Modifier.align(Alignment.BottomCenter).padding(bottom = 6.dp)) }
            // Slow shutter J3: "Exposing 2 s" / "Long exposure 3 of 8 · 6 s" while a slow photo exposes.
            ui.exposing?.let { ExposingLine(it, Modifier.align(Alignment.TopCenter).padding(top = 8.dp)) }
            // J18: "Long exposure · frames: 8 · 0:08" and Stop and keep over the result building up.
            ui.liveComposite?.let { lc ->
                LiveCompositeOverlay(lc, { c.stopAndKeep("camera") },
                    Modifier.align(Alignment.TopCenter).padding(top = if (ui.exposing != null) 42.dp else 8.dp))
            }
            // The More… cards are drawn by CameraScreen over the bottom of the whole screen (MoreCardFrame, 2026-12-29),
            // so they cover the tab row, panel and shutter row as well as the bottom of the picture.
            // Not over an open card (it covered the Stack card's frame choices at 320 dp).
            val histogram = ui.frameStats?.takeIf { s.exposureWarnings && !moreCard && !repeatCard }
            var histogramWidth by remember { mutableStateOf(0) }
            var histogramHeight by remember { mutableStateOf(0) }
            if (histogram != null) Histogram(histogram, Modifier.align(Alignment.TopEnd).padding(6.dp)
                .onSizeChanged { histogramWidth = it.width; histogramHeight = it.height })
            // The scope focus strip's height (below): the loupe's mini-map and label sit above it while it shows (layout
            // matrix 2026-12-31: with the assistant on, "Loupe 4×" was under the strip on every form factor).
            var stripPx by remember { mutableStateOf(0) }
            val stripLift = if (ui.scopeFocusOn) with(androidx.compose.ui.platform.LocalDensity.current) { stripPx.toDp() } else 0.dp
            if (s.loupe) {
                // A clear frame round the magnified picture and "Loupe 4×" in words, so the loupe cannot be taken for
                // the whole picture (the operator did on the iPhone, 2026-12-25; the iPhone gets the same fix).
                Box(Modifier.fillMaxSize().border(3.dp, Yellow).testTag("loupe-frame"))
                // Flipped like the picture: its thumbnail and area are in the frames' own (unflipped) coordinates, so
                // the whole mini-map takes the same flip and the area moves the way the shown picture does (review E13
                // 2026-12-27: with Mirror on, dragging the loupe left moved the box right).
                LoupeOverview(ui.frameStats, view, Modifier.align(Alignment.BottomStart).padding(bottom = stripLift).padding(6.dp)
                    .graphicsLayer { scaleX = flip.scaleX; scaleY = flip.scaleY })
                Text(stringResource(R.string.loupe_badge), color = th.onOn, fontSize = 11.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                    modifier = Modifier.align(Alignment.BottomEnd).padding(bottom = stripLift).padding(8.dp).background(Yellow, RoundedCornerShape(4.dp))
                        .padding(horizontal = 5.dp, vertical = 1.dp).testTag("loupe-label"))
            }
            // Scope focus helper strip (bar, best mark, hint) over the bottom of the picture; else the loupe's focus
            // number (tap starts the best again).
            if (ui.scopeFocusOn) ScopeFocusStrip(ui, onDone = if (s.fullScreen || CameraSettings.TABS[s.tab] != "Focus") ({ c.stopScopeFocus("strip Done") }) else null,
                modifier = Modifier.align(Alignment.BottomCenter).onSizeChanged { stripPx = it.height })
            else if (s.loupe) ui.focusReading?.let { r ->
                Text(focusNumberText(r.score, r.best, r.starSize), color = th.text, fontSize = 12.sp, maxLines = 1,
                    modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 34.dp)
                        .background(th.chip, RoundedCornerShape(6.dp))
                        .border(if (r.atBest) 2.dp else 0.dp, if (r.atBest) th.on else Color.Transparent, RoundedCornerShape(6.dp))
                        .clickable { c.resetFocusBest() }.padding(horizontal = 8.dp, vertical = 3.dp).testTag("focus-number"))
            }
            // Drift arrow (DriftArrowBadge.kt): bottom middle, clear of the Repeat line; with the loupe, lifted above its
            // position box and the focus number (DriftArrow.loupeLift with the 54 dp box). Hidden while the More or Repeat
            // card covers the picture (layout matrix 2026-12-27: it was drawn over the Repeat card's text on every form).
            val driftOn by c.driftArrowOn.collectAsStateWithLifecycle()
            val density = androidx.compose.ui.platform.LocalDensity.current
            val pictureWidthDp = with(density) { pictureSize.width.toDp().value }
            val driftLift = (if (s.loupe) DriftArrow.loupeLift(54.0).toFloat() else 8f) + (if (ui.repeatStatus != null) 28f else 0f) +
                // Clear of the Photo / Video switch where the picture is too narrow for both side by side.
                (if (pvShown && pictureWidthDp < PV_BESIDE_DRIFT_DP) 32f else 0f)
            val driftShown = driftOn && !ui.scopeFocusOn && !moreCard && !repeatCard && ui.driftArrow != null
            DriftArrowBadge(if (driftShown) ui.driftArrow else null, short = pictureWidthDp < DRIFT_SHORT_BELOW_DP,
                flip = flip, modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = driftLift.dp))
            // The one-time "Tip: hold … to …" line, one hold at a time; above the drift arrow badge when that shows
            // (build 13 leftovers: it covered the badge on the first screen after the data was cleared; HintPlace).
            if (!moreCard && !repeatCard && !ui.scopeFocusOn) {
                HoldHintChip(hintHolds, "camera", Modifier.align(Alignment.BottomCenter).padding(bottom = HintPlace.bottom(driftShown, driftLift).dp))
            }
            // No scope's level (E23 Q4): a horizon line through the middle, green when level, with the tilt beside it;
            // redrawn only when the tilt shown changes by half a degree (LevelMonitor). Not over the loupe or the assistant.
            // Not over the Repeat card either (it was drawn across the card's Stop rows, layout matrix 2026-12-31).
            val levelShown = ScopeModeRules.showsLevel(s.cameraMode) && !s.loupe && !ui.mounting && !repeatCard
            if (levelShown) LevelIndicator(c, flip, Modifier.align(Alignment.Center))
            // "Calibrate scope level" (⋯, Scope): one line of instruction, 3 – 2 – 1 and Cancel, in the upper part of the
            // photo, clear of the level line in the middle.
            ScopeLevelCountdown(c, Modifier.align(Alignment.TopCenter).padding(top = 56.dp))
            // The "!" tips (TipBadge.kt, plan E16): top right of the photo.
            val tipsEnabled by c.tipsOn.collectAsStateWithLifecycle()
            val tipsOff by c.tipsOff.collectAsStateWithLifecycle()
            val tipInputs = TipInputs(singleMode = s.shootMode == ShootMode.SINGLE, videoMode = s.shootMode == ShootMode.VIDEO,
                mounting = ui.mounting, screenDark = screenOff,
                busy = ui.capturing || ui.repeatStatus != null || ui.recordingSince != null || ui.astroRunning ||
                    ui.countdown != null || ui.waitingSteady || ui.progress != null,
                autoExposure = s.exposureMode != ExposureMode.MANUAL, iso = ui.readout.iso ?: 100,
                meanBrightness = ui.frameStats?.let { Tips.meanBrightness(it.histogram) },
                clippedFraction = ui.frameStats?.blownFraction?.toDouble(), shaking = ui.shake == Shake.SHAKING,
                // The level tip reads only "tilted past its limit" (changes rarely), not every 0.5° step.
                noScope = s.cameraMode == CameraMode.NO_SCOPE,
                levelTilt = if (c.levelTilted.collectAsStateWithLifecycle().value) Tips.LEVEL_TIP_DEG + 1 else null)
            // With the histogram shown the "!" sits to its left, not below it: below, on a 320 dp phone the badge came
            // down onto the level line in the middle of the picture (layout matrix 2026-12-31, AND-STATE-WARNINGS).
            // With the level line on (its switch, in a mode that draws it), the first of top right, top left, middle
            // right, bottom right that keeps clear of the line at any roll, its readings, the histogram, the shake dot
            // and the lock label (TipBadgePlace, the iPhone's 419966f): on the 320 dp emulator the turned line reached
            // the "!" beside the histogram.
            val levelSwitchOn by c.levelOn.collectAsStateWithLifecycle()
            val badgePlacement = with(density) {
                TipBadgePlace.place(w = pictureSize.width.toDp().value, h = pictureSize.height.toDp().value,
                    histogramWidth = if (histogram == null) 0f else histogramWidth.toDp().value,
                    histogramHeight = if (histogram == null) 0f else histogramHeight.toDp().value,
                    levelShown = levelShown && levelSwitchOn,
                    lockLabelWidth = if (lockLabel == null) 0f else lockLabelPx.width.toDp().value,
                    lockLabelHeight = if (lockLabel == null) 0f else lockLabelPx.height.toDp().value,
                    bottomInset = stripLift.value)
            }
            val badgeGeometry = with(density) {
                "badge ${badgePlacement.box} on a ${pictureSize.width.toDp().value.toInt()}x${pictureSize.height.toDp().value.toInt()} dp picture, " +
                    "histogram ${if (histogram == null) 0 else histogramWidth.toDp().value.toInt()} dp, level line ${if (levelShown && levelSwitchOn) "on" else "off"}, " +
                    "lock label ${if (lockLabel == null) 0 else lockLabelPx.width.toDp().value.toInt()} dp"
            }
            // Not over the Repeat card (drawn in this box, below it): the "!" covered its Done (layout matrix 2026-12-31).
            if (!repeatCard && pictureSize.width > 0) TipBadge(tipInputs, tipsEnabled, tipsOff, onTurnOff = c::turnOffTip,
                place = badgePlacement.place, geometry = badgeGeometry,
                modifier = Modifier.align(Alignment.TopStart).offset(badgePlacement.box.left.dp, badgePlacement.box.top.dp))
            // The smart-suggestion chip (SuggestionChip.kt, plan E29): bottom centre of the picture, above the Photo /
            // Video switch and the Repeat line; not over an open More… or Repeat card or the scope focus strip.
            val suggestionChip by c.suggestion.collectAsStateWithLifecycle()
            if (!moreCard && !repeatCard && !ui.scopeFocusOn) {
                // Above the drift arrow too when it shows (build 13 merge: on a narrow picture the drift arrow is lifted
                // 40 dp over the switch and the chip at 46 dp lay on it).
                val driftShown = driftOn && ui.driftArrow != null
                val chipLift = maxOf(6 + (if (pvShown) 40 else 0) + (if (ui.repeatStatus != null) 28 else 0),
                    if (driftShown) driftLift.toInt() + DRIFT_BADGE_DP + 6 else 0)
                SuggestionChip(suggestionChip, onAnswer = { a, k -> c.answerSuggestion(a, k) },
                    modifier = Modifier.align(Alignment.BottomCenter).padding(start = 8.dp, end = 8.dp, bottom = chipLift.dp))
            }
            // The full-screen drags' readout and one-time tip (FullScreenGestures.kt).
            FullScreenDragOverlay(dragReadout, fsDrags, tipsEnabled, Modifier.align(Alignment.TopCenter))
            ui.countdown?.let {
                Text("$it", color = th.text, fontSize = 96.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.Center).clickable { c.cancelTimer() }.testTag("countdown"))
            }
            // A camera profile in use (emulator testing) is always visible, so screenshots can't be mistaken for a phone.
            ui.profileName?.let {
                Text(stringResource(R.string.profile_in_use, it), color = th.background, fontSize = 10.sp, maxLines = 1,
                    // Above the Photo / Video switch when it shows (at 320 dp the label covered it, layout matrix 2026-12-31).
                    modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = if (pvShown) 50.dp else 2.dp)
                        .background(th.warning, RoundedCornerShape(4.dp)).padding(horizontal = 6.dp).testTag("profile"))
            }
            val banner = ui.error ?: ui.message ?: if (caps != null && !ui.ready) stringResource(R.string.starting_camera) else null
            // Below the top-left badges (REC, Pre-roll armed, ARMED / PAUSED, Steady, chips): centred at 30 dp it covered the
            // ARMED badge when a trigger photo was saved (layout matrix 2026-12-31, AND-STATE-TRIGGER-SAVED). The column
            // holds only the shake dot most of the time, so the banner stays at 30 dp then.
            val bannerTop = BannerPlace.top(with(density) { badgeColumnPx.toDp().value })
            if (banner != null) {
                LaunchedEffect(banner, bannerTop) {
                    DiagnosticsLog.info("layout.banner", mapOf("top_dp" to bannerTop.toInt(),
                        "badges_dp" to with(density) { badgeColumnPx.toDp().value.toInt() }, "error" to (ui.error != null),
                        "line" to "banner at ${bannerTop.toInt()} dp from the picture's top (badge column ${with(density) { badgeColumnPx.toDp().value.toInt() }} dp)"))
                }
                Text(banner, color = if (ui.error != null) th.onError else th.text, fontSize = 13.sp,
                    modifier = Modifier.align(Alignment.TopCenter).padding(top = bannerTop.dp, start = 8.dp, end = 8.dp)
                        .background(if (ui.error != null) th.error else th.chip, RoundedCornerShape(8.dp))
                        // The tag before the inner padding: the layout matrix then sees the whole chip, not only its
                        // text (with the tag after it, the chip's 10 dp edge over ARMED was not reported as an overlap).
                        .clickable { c.dismissMessage() }.testTag("banner").padding(horizontal = 10.dp, vertical = 6.dp))
            }
        }
    }
}

/**
 * Pinch on the live picture (PinchGestures.kt, iPhone 3b23e2b and 470a70e): two fingers zoom, three fingers focus
 * (spread = farther). Sets the same settings as the Zoom and Focus sliders; a started pinch consumes the fingers so a
 * tap or a loupe drag does not happen as well. One log line per pinch.
 */
private fun Modifier.pinchControls(c: CameraController, tapGuard: PinchTapGuard, ui: () -> CameraUiState): Modifier = pointerInput(Unit) {
    val tracker = PinchTracker()
    val session = PinchSession("camera phone")
    var lastScale = 1.0
    fun send(out: PinchSession.Out?) {
        val caps = ui().caps ?: return
        when (out) {
            is PinchSession.Out.Zoom -> c.updateSettings { it.copy(zoom = out.value.toFloat()) }
            is PinchSession.Out.Lens -> c.updateSettings {
                it.copy(focusMode = FocusMode.MANUAL, focusDiopters = PinchMapping.dioptersFromLens(out.value, caps.minFocusDiopters))
            }
            null -> {}
        }
    }
    awaitPointerEventScope {
        while (true) {
            val e = awaitPointerEvent(androidx.compose.ui.input.pointer.PointerEventPass.Initial)
            val down = e.changes.filter { it.pressed }.associate { it.id.value to (it.position.x to it.position.y) }
            val now = android.os.SystemClock.uptimeMillis()
            // Two or more fingers down: a tap in the next 0.5 s is the end of a pinch, not a tap (PinchTapGuard).
            if (down.size >= 2) tapGuard.noteMultiTouch(now)
            when (tracker.update(down)) {
                PinchTracker.Event.BEGAN -> {
                    val u = ui()
                    val caps = u.caps
                    val kind = tracker.kind ?: PinchMapping.Kind.ZOOM
                    val why = when {
                        caps == null -> "no camera yet"
                        kind == PinchMapping.Kind.FOCUS && u.scopeFocusOn -> "the scope focus assistant holds the lens"
                        kind == PinchMapping.Kind.FOCUS && !caps.manualFocus -> "this camera has no manual focus"
                        kind == PinchMapping.Kind.ZOOM && caps.bounds(u.settings.cameraMode).let { it.max - it.min } <= 0.01f -> "this camera has no zoom"
                        else -> null
                    }
                    val nearest = caps?.minFocusDiopters ?: 0f
                    val diopters = if (u.settings.focusMode == FocusMode.MANUAL) u.settings.focusDiopters
                        else (u.readout.focusDiopters ?: u.settings.focusDiopters)
                    // The mode's zoom range (E23: No scope reaches the ultra wide below 1×).
                    val zb = caps?.bounds(u.settings.cameraMode)
                    session.begin(kind, tracker.segment, u.settings.zoom.toDouble(), (zb?.max ?: 1f).toDouble(),
                        PinchMapping.lensFromDiopters(diopters, nearest), why, minZoom = (zb?.min ?: 1f).toDouble())
                    DiagnosticsLog.info("touch.pinch_began", mapOf("kind" to kind.name.lowercase(), "fingers" to down.size,
                        "phone" to "camera phone", "note" to "other touches on the picture cancelled"))
                    lastScale = tracker.scale
                    send(session.apply(lastScale, now, final = false))
                }
                PinchTracker.Event.CHANGED -> { lastScale = tracker.scale; send(session.apply(lastScale, now, final = false)) }
                PinchTracker.Event.ENDED -> {
                    send(session.apply(lastScale, now, final = true))
                    session.finish()?.let { (event, details) -> DiagnosticsLog.info(event, details) }
                }
                PinchTracker.Event.NONE -> {}
            }
            if (tracker.active) e.changes.forEach { it.consume() }
        }
    }
}

/**
 * The No scope level (E23 Q4): a short horizon line through the middle of the picture, turned against the phone's tilt
 * so it lies along the real horizon, lit within 1° (LevelMath), and the tilt in degrees under it. Mirrored with the
 * picture when Flip picture mirrors it. Beside the degrees, when its switch is on, the front/back tilt (operator 2026-12-30):
 * where the camera points, "↑ 4.5° up" / "↓ 4.5° down", or "Level" within 1°, beside the degrees; it does not turn with
 * the line.
 */
@Composable
private fun LevelIndicator(c: CameraController, flip: FlipMode, modifier: Modifier) {
    // Its own small state (review 2026-12-29): a 0.5° step recomposes this line only, not the camera screen.
    val roll = c.levelRoll.collectAsStateWithLifecycle().value ?: return
    // The front/back tilt: hidden with the line (no roll: the phone lies flat), and when its own switch is off.
    val pitchOn = c.levelPitchOn.collectAsStateWithLifecycle().value
    val pitch = c.levelPitch.collectAsStateWithLifecycle().value.takeIf { pitchOn }
    // The scope's own elevation (Scope, after "Calibrate scope level"): marked "cal." and read as the scope's.
    val calibrated = c.levelPitchCalibrated.collectAsStateWithLifecycle().value
    val tilt = LevelMath.tilt(roll)
    val level = LevelMath.isLevel(roll)
    // Lit in the theme's "good" colour when level (green; On in Night, ThemeGood), the text colour while tilted.
    val colour = if (level) th.good else th.text
    val shadow = th.background.copy(alpha = 0.5f)
    val text = String.format(java.util.Locale.US, "%+.1f°", tilt).replace("+0.0", "0.0").replace("-0.0", "0.0")
    val rollDesc = stringResource(R.string.level_a11y, text.removeSuffix("°"))
    // One decimal in the app's language (4.5 / 4,5); within 1° it says level instead of a number.
    val locale = androidx.compose.ui.platform.LocalConfiguration.current.locales[0]
    val pitchNumber = pitch?.let { String.format(locale, "%.1f", abs(it)) }
    val pitchLevel = pitch != null && LevelMath.isPitchLevel(pitch)
    val calMark = if (calibrated) " " + stringResource(R.string.level_pitch_cal) else ""
    val pitchText = when {
        pitch == null -> null
        pitchLevel -> stringResource(R.string.level_pitch_level) + calMark
        pitch > 0 -> "↑ " + stringResource(R.string.level_pitch_up, pitchNumber!!) + calMark
        else -> "↓ " + stringResource(R.string.level_pitch_down, pitchNumber!!) + calMark
    }
    val pitchDesc = when {
        pitch == null -> null
        calibrated && pitchLevel -> stringResource(R.string.level_pitch_a11y_scope_level)
        calibrated && pitch > 0 -> stringResource(R.string.level_pitch_a11y_scope_up, pitchNumber!!)
        calibrated -> stringResource(R.string.level_pitch_a11y_scope_down, pitchNumber!!)
        pitchLevel -> stringResource(R.string.level_pitch_a11y_level)
        pitch > 0 -> stringResource(R.string.level_pitch_a11y_up, pitchNumber!!)
        else -> stringResource(R.string.level_pitch_a11y_down, pitchNumber!!)
    }
    val desc = listOfNotNull(rollDesc, pitchDesc).joinToString(". ")
    // Beside the degrees, on its own chip (it does not turn with the line).
    // The screen is portrait-only: the line is turned by minus the whole roll, so it lies along the real horizon held
    // upright or sideways (a square box, so a quarter turn is not clipped). Mirrored with the picture.
    val turn = LevelMath.lineRotation(roll).toFloat() * flip.scaleX * flip.scaleY
    // One node for TalkBack and the tests (its text is not exposed separately: it is the description).
    // A small node (the line, turned a quarter, is drawn past it: nothing clips it), so the one-time hint chip and the
    // other overlays do not overlap it in the layout matrix.
    // With the front/back tilt the node grows sideways, never taller: the one-time hint chip sits just under it (layout
    // matrix 2026-12-30: an 18 dp taller node overlapped "Tip: hold the shutter…"). The line keeps its 140 dp.
    Box(modifier.width(if (pitchText != null) 220.dp else 140.dp).height(48.dp).clearAndSetSemantics { contentDescription = desc }.testTag("level"),
        contentAlignment = Alignment.TopCenter) {
        Canvas(Modifier.width(140.dp).height(24.dp).graphicsLayer { scaleX = flip.scaleX; rotationZ = turn }) {
            val y = size.height / 2
            drawLine(shadow, Offset(0f, y + 1.5f), Offset(size.width, y + 1.5f), 4f)
            drawLine(colour, Offset(0f, y), Offset(size.width * 0.38f, y), 3f)
            drawLine(colour, Offset(size.width * 0.62f, y), Offset(size.width, y), 3f)
        }
        Row(Modifier.align(Alignment.BottomCenter), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(text, color = colour, fontSize = 11.sp, maxLines = 1,
                modifier = Modifier.background(th.chip, RoundedCornerShape(4.dp)).padding(horizontal = 4.dp))
            if (pitchText != null) Text(pitchText, color = if (pitchLevel) th.good else th.text, fontSize = 11.sp, maxLines = 1,
                modifier = Modifier.background(th.chip, RoundedCornerShape(4.dp)).padding(horizontal = 4.dp))
        }
    }
}

/** The hold-still countdown of "Calibrate scope level" (feat/scopelevelcal): instruction, 3 – 2 – 1, Cancel. */
@Composable
private fun ScopeLevelCountdown(c: CameraController, modifier: Modifier) {
    val left = c.scopeLevelCountdown.collectAsStateWithLifecycle().value ?: return
    Column(modifier.widthIn(max = 300.dp).background(th.chip, RoundedCornerShape(10.dp)).padding(12.dp).testTag("scope-level-calibration"),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(stringResource(R.string.scope_level_instruction), color = th.text, fontSize = 13.sp, textAlign = TextAlign.Center)
        Text("$left", color = th.text, fontSize = 22.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.semantics { contentDescription = "$left" })
        androidx.compose.material3.TextButton(onClick = { c.cancelScopeLevelCalibration("camera phone") },
            modifier = Modifier.testTag("scope-level-cancel")) {
            Text(stringResource(R.string.cancel), color = th.text)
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
    Row(modifier.fillMaxWidth().background(th.chip).padding(horizontal = 8.dp).height(34.dp).testTag("scope-focus-strip"),
        verticalAlignment = Alignment.CenterVertically) {
        if (r != null) {
            val bar = FocusFeedback.bar(r)
            val track = th.text.copy(alpha = 0.33f); val fill = th.on; val mark = th.text
            Canvas(Modifier.width(60.dp).height(7.dp).testTag("scope-focus-bar")) {
                drawRoundRect(track, cornerRadius = androidx.compose.ui.geometry.CornerRadius(size.height / 2))
                drawRoundRect(fill, size = size.copy(width = size.width * bar.fill.toFloat().coerceIn(0f, 1f)),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(size.height / 2))
                bar.bestMark?.let { m -> val x = (size.width - 2f) * m.toFloat().coerceIn(0f, 1f); drawRect(mark, Offset(x, 0f), size.copy(width = 2f)) }
            }
            Spacer(Modifier.width(8.dp))
        }
        Text(if (r == null) stringResource(R.string.focus_waiting) else stringResource(when (r.hint) {
                FocusHint.STARTING -> R.string.hint_starting
                FocusHint.SHARPER -> R.string.hint_sharper
                FocusHint.WORSE -> R.string.hint_worse
                FocusHint.PAST_BEST -> R.string.hint_past_best
                FocusHint.AT_BEST -> R.string.hint_at_best
            // Two lines where the picture is narrow (320 dp: Czech "Nejostřejší – zde zastavte" was cut short on one;
            // layout matrix 2026-12-31), never cut.
            }), color = th.text, fontSize = 12.sp, lineHeight = 14.sp, maxLines = 2,
            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).testTag("scope-focus-hint"))
        onDone?.let { SmallButton(stringResource(R.string.done), "scope-focus-strip-done", it) }
    }
}

/** REC with the running time, updated every second, and the sound level bar beside it while sound is recorded. */
@Composable
private fun RecBadge(since: Long, c: CameraController) {
    var now by remember { mutableStateOf(android.os.SystemClock.elapsedRealtime()) }
    LaunchedEffect(since) { while (true) { now = android.os.SystemClock.elapsedRealtime(); delay(500) } }
    val secs = ((now - since) / 1000).coerceAtLeast(0)
    val level by c.videoControls.audioLevel.collectAsStateWithLifecycle()
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
        Text("REC ${secs / 60}:${"%02d".format(secs % 60)}", color = th.onError, fontSize = 12.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.background(th.error, RoundedCornerShape(4.dp)).padding(horizontal = 6.dp, vertical = 2.dp).testTag("rec"))
        level?.let { LevelBar(it, Modifier.padding(start = 6.dp)) }
    }
}

/** The sound level (dBFS): good (green), warning (amber) above −12, error (red) above −3 (AudioLevelRule), in the theme's roles. */
@Composable
private fun LevelBar(dbfs: Double, modifier: Modifier = Modifier) {
    val desc = stringResource(R.string.video_level_desc, dbfs.roundToInt())
    val colour = when (AudioLevelRule.band(dbfs)) {
        AudioLevelRule.Band.NORMAL -> th.good
        AudioLevelRule.Band.LOUD -> th.warning
        AudioLevelRule.Band.CLIPPING -> th.error
    }
    Box(modifier.size(width = 56.dp, height = 8.dp).clip(RoundedCornerShape(3.dp)).background(th.chip)
        .semantics { contentDescription = desc }.testTag("audio-level")) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(AudioLevelRule.fill(dbfs).toFloat()).background(colour))
    }
}

/**
 * Video settings in Shoot → More… (Video mode): Resolution, Frame rate, Sound, Microphone (only when an external one is
 * attached), Stabilisation (only what the camera offers at that size and rate), the "About N MB a minute · X fit" line,
 * and what a recording uses when a stored choice fell back. Each label sits above its choice and the choices scroll
 * sideways if needed, so the section fits 320 dp in Czech. The microphone permission is asked only when sound is turned on.
 */
@Composable
private fun VideoSettingsSection(c: CameraController) {
    val vs by c.videoControls.settings.collectAsStateWithLifecycle()
    val offered by c.videoControls.offered.collectAsStateWithLifecycle()
    val mode = c.state.collectAsStateWithLifecycle().value.settings.cameraMode.key
    val o = offered
    if (o == null) { Note(stringResource(R.string.video_not_ready)); return }
    val askMic = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { granted ->
        DiagnosticsLog.info("video.mic_permission", mapOf("granted" to granted))
        if (granted) c.setVideoSettings(vs.copy(sound = true), "screen") else c.micPermissionDenied()
    }
    val used = o.used ?: vs
    @Composable fun label(id: Int) = Text(stringResource(id), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.padding(top = 2.dp))
    @Composable fun scrollRow(content: @Composable () -> Unit) =
        Row(Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState())) { content() }
    label(R.string.video_resolution)
    scrollRow {
        Choice(o.resolutions.map { it.shownName }, o.resolutions.indexOf(used.resolution).coerceAtLeast(0), "video-resolution", compact = true) { i ->
            c.setVideoSettings(vs.copy(resolution = o.resolutions[i]), "screen")
        }
    }
    label(R.string.video_frame_rate)
    scrollRow {
        Choice(o.frameRates.map { "$it" }, o.frameRates.indexOf(used.fps).coerceAtLeast(0), "video-fps", compact = true) { i ->
            c.setVideoSettings(vs.copy(fps = o.frameRates[i]), "screen")
        }
    }
    label(R.string.video_stabilisation)
    val stabLabels = mapOf(VideoStabilization.OFF to stringResource(R.string.video_stab_off),
        VideoStabilization.STANDARD to stringResource(R.string.video_stab_standard), VideoStabilization.CINEMATIC to stringResource(R.string.video_stab_cinematic))
    val usedStab = used.effectiveStabilization(mode)
    scrollRow {
        Choice(o.stabilization.map { stabLabels.getValue(it) }, o.stabilization.indexOf(usedStab).coerceAtLeast(0), "video-stab", compact = true) { i ->
            c.setVideoSettings(vs.copy(stabilization = o.stabilization[i]), "screen")
        }
    }
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
        Toggle(stringResource(R.string.video_sound), vs.sound, "video-sound") {
            if (!vs.sound && !c.videoControls.hasMicPermission()) askMic.launch(android.Manifest.permission.RECORD_AUDIO)
            else c.setVideoSettings(vs.copy(sound = !vs.sound), "screen")
        }
    }
    if (vs.sound && o.microphones.isNotEmpty()) {
        label(R.string.video_microphone)
        val chosen = o.microphones.indexOfFirst { it.id == (vs.microphone ?: VideoControls.BUILT_IN) }.coerceAtLeast(0)
        scrollRow {
            Choice(o.microphones.map { it.name }, chosen, "video-mic", compact = true) { i ->
                val id = o.microphones[i].id
                c.setVideoSettings(vs.copy(microphone = if (id == VideoControls.BUILT_IN) null else id), "screen")
            }
        }
    }
    val mb = o.megabytesPerMinute.roundToInt()
    val fit = o.minutesFit
    Text(if (fit == null) stringResource(R.string.video_size_line_unknown, mb)
        else stringResource(R.string.video_size_line, mb, if (fit >= 60) stringResource(R.string.video_hours_minutes, fit / 60, fit % 60)
            else stringResource(R.string.video_minutes, fit)),
        color = th.text, fontSize = 12.sp, maxLines = 2, modifier = Modifier.padding(top = 4.dp).testTag("video-size-line"))
    // A stored choice the camera cannot do: say what a recording uses.
    if (used.resolution != vs.resolution || used.fps != vs.fps || (vs.stabilization != null && usedStab != vs.stabilization)) {
        Note(stringResource(R.string.video_used, "${used.resolution.shownName} ${used.fps} fps · ${stabLabels.getValue(usedStab)}"))
    }
}

/** Below this picture width (dp) the drift arrow sits above the Photo / Video switch rather than beside it. */
private const val PV_BESIDE_DRIFT_DP = 420f

/** The drift arrow badge's height (12 sp text, 5 dp padding top and bottom), for what must sit above it. */
private const val DRIFT_BADGE_DP = 24

/**
 * Photo / Video (J10): two segments on the live picture; the chosen one filled. Disabled while recording or during a
 * Repeat run; a hold opens the video settings.
 */
@Composable
private fun PhotoVideoSwitch(video: Boolean, enabled: Boolean, onSwitch: (Boolean) -> Unit, onHold: () -> Unit, modifier: Modifier = Modifier) {
    val desc = stringResource(R.string.pv_desc)
    Row(modifier.clip(RoundedCornerShape(14.dp)).background(th.chip)
        .pressAndHold(stringResource(R.string.video_settings_title), enabled = enabled) { onHold() }
        .semantics { contentDescription = desc }.testTag("photo-video")) {
        listOf(false to stringResource(R.string.pv_photo), true to stringResource(R.string.pv_video)).forEach { (isVideo, label) ->
            val on = isVideo == video
            Text(label, color = if (on) th.onOn else th.text, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                modifier = Modifier.clip(RoundedCornerShape(14.dp)).background(if (on) Yellow else Color.Transparent)
                    .clickable(enabled = enabled && !on) { onSwitch(isVideo) }
                    .padding(horizontal = 10.dp, vertical = 5.dp).testTag(if (isVideo) "pv-video" else "pv-photo"))
        }
    }
}

@Composable
private fun Badge(text: String, color: Color, filled: Boolean = false) {
    // Filled with its role and black-or-white text (ARMED, PAUSED, Steady), else the role's text on a chip.
    Text(text, color = if (filled) th.ink(color) else color, fontSize = 12.sp, fontWeight = FontWeight.Bold,
        modifier = Modifier.padding(top = 4.dp).background(if (filled) color else th.chip, RoundedCornerShape(4.dp)).padding(horizontal = 6.dp, vertical = 2.dp))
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
    Text(parts.joinToString("   "), color = th.text, fontSize = 12.sp, textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp).testTag("readout"))
}

@Composable
private fun Tabs(selected: Int, onHelp: () -> Unit, onHold: (Int) -> Unit, onSelect: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth().background(Panel), verticalAlignment = Alignment.CenterVertically) {
        CameraSettings.TABS.forEachIndexed { i, name ->
            val label = stringResource(TAB_LABELS[i])
            // Focus, Exposure, Colour: a hold sets the tab back to automatic (Zoom and Shoot have none).
            val holds = HoldResets.tabFor(name) != null
            // The chosen tab is filled with On (as every chosen segment, Design/Themes.md).
            Text(label, color = if (i == selected) th.onOn else th.text, fontSize = 13.sp,
                textAlign = TextAlign.Center, maxLines = 1,
                modifier = Modifier.weight(1f).background(if (i == selected) Yellow else Color.Transparent, RoundedCornerShape(6.dp)).pressAndHold(stringResource(R.string.hold_action_reset_tab, label), enabled = holds) { onHold(i) }
                    .clickable { onSelect(i) }.padding(vertical = 9.dp).testTag("tab-$name"))
        }
        HelpMark("help-tab", onHelp, Modifier.padding(end = 6.dp))
    }
}

/** The manual section for each tab's "?" (same order as CameraSettings.TABS). */
private val TAB_HELP = listOf(Manual.FOCUS, Manual.EXPOSURE, Manual.COLOUR, Manual.ZOOM, Manual.SHOOT)

/** A small round "?" that opens the manual (iPhone help buttons). */
@Composable
internal fun HelpMark(tag: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier.size(24.dp).clip(CircleShape).border(1.dp, Dim, CircleShape).clickable(onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center) {
        Text("?", color = th.text, fontSize = 13.sp, fontWeight = FontWeight.Bold)
    }
}

/** "?" opening [anchor] of the manual. */
@Composable
internal fun HelpButton(anchor: String, tag: String, onHelp: (String) -> Unit, modifier: Modifier = Modifier) =
    HelpMark(tag, { onHelp(anchor) }, modifier)

/** "Phone too hot – start anyway?" before a video, stack, Lucky run or Repeat series while a red warning is up. */
@Composable
private fun PreflightDialog(p: Preflight, c: CameraController) {
    @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
    androidx.compose.material3.AlertDialog(
        onDismissRequest = { c.answerPreflight(false) },
        modifier = Modifier.semantics { testTagsAsResourceId = true },
        title = { Text(stringResource(when (p.warning) {
            WarnKind.HEAT -> R.string.preflight_hot
            WarnKind.BATTERY -> R.string.preflight_battery
            WarnKind.STORAGE -> R.string.preflight_storage
        }), modifier = Modifier.testTag("preflight-question")) },
        text = { Text(stringResource(R.string.preflight_message)) },
        confirmButton = { androidx.compose.material3.TextButton(onClick = { c.answerPreflight(true) }, modifier = Modifier.testTag("preflight-start")) {
            Text(stringResource(R.string.start_anyway)) } },
        dismissButton = { androidx.compose.material3.TextButton(onClick = { c.answerPreflight(false) }, modifier = Modifier.testTag("preflight-cancel")) {
            Text(stringResource(R.string.cancel)) } },
    )
}

@Composable
private fun ControlPanel(ui: CameraUiState, caps: CameraCaps, c: CameraController, onMore: () -> Unit, onRepeat: () -> Unit) {
    val s = ui.settings
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.Center) {
        when (CameraSettings.TABS[s.tab]) {
            "Zoom" -> if (s.cameraMode == CameraMode.NO_SCOPE) NoScopeZoomPanel(s, caps, c) else {
                if (caps.zoomMax <= 1.01f) Note(stringResource(R.string.no_zoom))
                else {
                    LabeledSlider(stringResource(R.string.zoom), String.format(java.util.Locale.US, "%.1fx", s.zoom), s.zoom, 1f..caps.zoomMax, "zoom") { v ->
                        c.updateSettings { it.copy(zoom = v) }
                    }
                    // 1×, 1.5×, 2×, 3×, 4× within this camera's limit (iPhone zoom panel).
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        CameraSettings.ZOOM_BUTTONS.filter { it <= caps.zoomMax + 0.001f }.forEach { z ->
                            val label = (if (z % 1f == 0f) z.toInt().toString() else z.toString()) + "×"
                            val on = kotlin.math.abs(s.zoom - z) < 0.01f
                            Text(label, color = if (on) th.onOn else th.text, fontSize = 13.sp, textAlign = TextAlign.Center,
                                modifier = Modifier.padding(end = 6.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))
                                    .background(if (on) Yellow else Color.Transparent)
                                    // Hold 1×: Fit to eyepiece (the same as the button below).
                                    .pressAndHold(stringResource(R.string.ring_fit), enabled = z == 1f) { c.holdFitToEyepiece("screen") }
                                    .clickable { DiagnosticsLog.info("zoom.button", mapOf("zoom" to z)); c.updateSettings { it.copy(zoom = z) } }
                                    .padding(horizontal = 10.dp, vertical = 4.dp).testTag("zoom-btn-" + label.removeSuffix("×")))
                        }
                    }
                    // The eyepiece's black ring (EyepieceRing.kt): one tap zooms just far enough to crop it away; with a
                    // ring seen the button shows the zoom it will set, and an off-centre circle names its side.
                    val ring = ui.eyepieceRing
                    Spacer(Modifier.height(6.dp))
                    SmallButton(if (ring == null) stringResource(R.string.ring_fit)
                        else stringResource(R.string.ring_fit_zoom, String.format(java.util.Locale.US, "%.1f", ring.fitZoom)), "fit-eyepiece") {
                        c.fitToEyepiece("screen")
                    }
                    // Flip picture: the hint names the side the black shows on screen and keeps the turn that moves the
                    // real image (FlipMode.hint).
                    val flipMode = c.flip.collectAsStateWithLifecycle().value
                    ring?.side?.let { side -> Note(stringResource(ringHintRes(flipMode.hint(side)))) }
                }
            }
            "Focus" -> FocusPanel(ui, caps, c, onMore)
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
                        MoreButton(if (narrow) "⋯" else stringResource(R.string.more_card), "shoot-more", "Shoot",
                            s.hiddenChanges("Shoot", ui.darkInfo != null) +
                                (if (c.videoControls.settings.collectAsStateWithLifecycle().value != VideoSettings()) listOf("video settings changed") else emptyList()),
                            onMore)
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

/**
 * The Zoom tab in No scope (E23): the phone's lens buttons (0.5×, 1×, 3×/5× where it has them; a hold on 1× just
 * returns to 1×) and the slider across them; no Fit to eyepiece. A phone that shows apps one lens: the slider on the
 * main lens and a note saying so. While a run is going on the lens stays (the camera refuses and says so).
 */
@Composable
private fun NoScopeZoomPanel(s: CameraSettings, caps: CameraCaps, c: CameraController) {
    val b = caps.bounds(CameraMode.NO_SCOPE)
    val lenses = caps.lensButtons(CameraMode.NO_SCOPE)
    if (b.max - b.min <= 0.01f) { Note(stringResource(R.string.no_zoom)); return }
    LabeledSlider(stringResource(R.string.zoom), String.format(java.util.Locale.US, "%.1fx", s.zoom), s.zoom, b.min..b.max, "zoom") { v ->
        c.updateSettings { it.copy(zoom = v) }
    }
    if (lenses.isEmpty()) { Note(stringResource(R.string.lens_one)); return }
    val lit = LensChoice.litButton(s.zoom, lenses)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.lens), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
        lenses.forEach { lens ->
            val on = lens == lit
            Text(lens.label, color = if (on) th.onOn else th.text, fontSize = 13.sp, textAlign = TextAlign.Center, maxLines = 1,
                modifier = Modifier.padding(end = 6.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))
                    .background(if (on) Yellow else Color.Transparent)
                    .pressAndHold(stringResource(R.string.hold_action_default, lens.label), enabled = lens.kind == LensKind.WIDE) {
                        c.holdFitToEyepiece("screen")   // No scope: back to 1×
                    }
                    .clickable {
                        DiagnosticsLog.info("lens.button", mapOf("lens" to lens.kind.key, "ratio" to lens.ratio, "from" to s.zoom))
                        c.updateSettings { it.copy(zoom = lens.ratio) }
                    }
                    .padding(horizontal = 12.dp, vertical = 6.dp).testTag("lens-" + lens.kind.key + "-" + lens.label.removeSuffix("×")))
        }
    }
}

/** The white-balance preset's name on screen (WbPreset, plan J7). */
@Composable
private fun wbPresetName(p: WbPreset): String = stringResource(when (p) {
    WbPreset.AUTO -> R.string.auto
    WbPreset.DAYLIGHT -> R.string.wb_daylight
    WbPreset.CLOUDY -> R.string.wb_cloudy
    WbPreset.SHADE -> R.string.wb_shade
    WbPreset.TUNGSTEN -> R.string.wb_tungsten
    WbPreset.FLUORESCENT -> R.string.wb_fluorescent
})

/**
 * "Light: Daylight ▾" beside Temp (plan J7): one menu so six names fit 320 dp in Czech. Only the presets this camera
 * can take (its own AWB mode, or the Temp/Tint gains); hidden when it can take none but Auto.
 */
@Composable
private fun WbPresetMenu(s: CameraSettings, caps: CameraCaps, c: CameraController) {
    val offered = WbPreset.offered(caps.awbModes, caps.manualWb)
    if (offered.size < 2) return
    var open by remember { mutableStateOf(false) }
    val current = WbPreset.matching(s)
    val label = current?.let { wbPresetName(it) } ?: stringResource(if (s.wbLocked) R.string.wb_lock else R.string.custom)
    Box {
        Text("${stringResource(R.string.wb_light)}: $label ▾", color = th.text, fontSize = 13.sp, maxLines = 1,
            modifier = Modifier.padding(vertical = 3.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))
                .clickable { open = true }.padding(horizontal = 10.dp, vertical = 5.dp).testTag("wb-preset"))
        @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, modifier = Modifier.semantics { testTagsAsResourceId = true }) {
            offered.forEach { p ->
                DropdownMenuItem(text = { Text(wbPresetName(p) + (p.kelvin?.let { " · $it K" } ?: "")) },
                    modifier = Modifier.testTag("wb-preset-${p.key}"),
                    onClick = { open = false; c.setWbPreset(p, "camera phone") })
            }
        }
    }
}

/** Colour tab: White balance (Auto / Lock / Manual with Temp and Tint, the Light presets) or Picture (Haze, Enhanced/Original, More…). */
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
        // A preset on a camera without Manual (its own AWB mode, WbPreset) highlights none of Auto / Lock.
        Choice(options, if (current == "manual" && "manual" !in modes) -1 else modes.indexOf(current).coerceAtLeast(0), "wb") { i ->
            val m = modes[i]
            c.updateSettings {
                // Manual starts from the temperature Auto measured, so the picture does not jump.
                it.copy(wbLocked = m == "lock", wbManual = m == "manual",
                    wbKelvin = if (m == "manual" && !it.wbManual) (ui.readout.kelvin ?: it.wbKelvin) else it.wbKelvin)
            }
        }
        WbPresetMenu(s, caps, c)
        if (s.wbManual && caps.manualWb) {
            LabeledSlider(stringResource(R.string.temp), "${s.wbKelvin}K", s.wbKelvin.toFloat(),
                WhiteBalance.KELVIN_MIN.toFloat()..WhiteBalance.KELVIN_MAX.toFloat(), "temp",
                onReset = { c.resetControl(ResetControl.TEMP, "screen") }) { v ->
                c.updateSettings { it.copy(wbKelvin = (v / 50).roundToInt() * 50) }
            }
            LabeledSlider(stringResource(R.string.tint), String.format(java.util.Locale.US, "%+d", s.wbTint), s.wbTint.toFloat(),
                -WhiteBalance.TINT_RANGE.toFloat()..WhiteBalance.TINT_RANGE.toFloat(), "tint",
                onReset = { c.resetControl(ResetControl.TINT, "screen") }) { v ->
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
            MoreButton(stringResource(R.string.more_card), "adjust-more", "Colour", s.hiddenChanges("Colour", false), onMore)
        }
        Note(listOf("${stringResource(R.string.detail)} ${s.detail}", "${stringResource(R.string.contrast)} ${String.format(java.util.Locale.US, "%+d", s.contrast)}",
            "${stringResource(R.string.shadows)} ${s.shadows}", "${stringResource(R.string.highlights)} ${s.highlights}").joinToString(" · "))
    }
}

private fun everyText(sec: Int) = RepeatPlan.durationText(sec)

/** "−  value  +" for a Repeat custom value. */
@Composable
private fun Stepper(text: String, tag: String, onMinus: () -> Unit, onPlus: () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 2.dp)) {
        SmallButton("−", "$tag-minus", onMinus)
        Text(text, color = th.text, fontSize = 13.sp, maxLines = 1, modifier = Modifier.padding(end = 6.dp).testTag("$tag-value"))
        SmallButton("+", "$tag-plus", onPlus)
    }
}

/**
 * Repeat settings card: on/off, Every (presets or Custom 1 s – 60 min), stop after a number of photos and/or a
 * length of time (free values; at least one stays on), stop at battery, timelapse and its speed, star trails.
 */
@Composable
private fun RepeatCard(s: CameraSettings, c: CameraController, onClose: () -> Unit, onHelp: (String) -> Unit, modifier: Modifier) {
    var custom by remember { mutableStateOf(s.repeatEvery !in RepeatPlan.EVERY_CHOICES) }
    fun change(what: String, value: Any, f: (CameraSettings) -> CameraSettings) {
        DiagnosticsLog.info("repeat.setting", mapOf("setting" to what, "value" to value))
        c.updateSettings(f)
    }
    // Taller than the picture on a small phone: the card scrolls (the iPhone's Repeat sheet scrolls too).
    Column(modifier.fillMaxWidth().padding(6.dp).background(th.panel.copy(alpha = 0.93f), RoundedCornerShape(12.dp))
        .let { m -> th.panelBorder?.let { m.border(it, RoundedCornerShape(12.dp)) } ?: m }
        .verticalScroll(androidx.compose.foundation.rememberScrollState()).padding(10.dp)
        .testTag("repeat-card")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Toggle(stringResource(R.string.repeat), s.repeatOn, "repeat-on") { c.updateSettings { it.copy(repeatOn = !it.repeatOn) } }
            Spacer(Modifier.weight(1f))
            HelpButton(Manual.REPEAT, "help-repeat", onHelp, Modifier.padding(end = 6.dp))
            SmallButton(stringResource(R.string.done), "repeat-done", onClose)
        }
        Text(stringResource(R.string.every), color = Dim, fontSize = 12.sp)
        // Presets (scroll sideways if a narrow phone cannot fit them all), then Custom on its own line so it is
        // never hidden off the edge (found 2026-12-25 at 320 dp in Czech).
        Row(Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
            val labels = RepeatPlan.EVERY_CHOICES.map { everyText(it) }
            Choice(labels, if (custom) -1 else RepeatPlan.EVERY_CHOICES.indexOf(s.repeatEvery), "every", compact = true) { i ->
                custom = false; change("every", RepeatPlan.EVERY_CHOICES[i]) { it.copy(repeatEvery = RepeatPlan.EVERY_CHOICES[i]) }
            }
        }
        // A gap below the presets: their enlarged touch areas otherwise took taps meant for Custom ("2 s" got
        // chosen instead, found 2026-12-25).
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 8.dp)) {
            Toggle(stringResource(R.string.custom), custom, "every-custom") { custom = !custom }
            if (custom) {
                Spacer(Modifier.width(6.dp))
                Stepper(everyText(s.repeatEvery), "every-custom",
                    onMinus = { val v = RepeatPlan.step(s.repeatEvery, up = false); change("every", v) { it.copy(repeatEvery = v) } },
                    onPlus = { val v = RepeatPlan.step(s.repeatEvery, up = true); change("every", v) { it.copy(repeatEvery = v) } })
            }
        }
        // Stop: after a number of photos and/or a length of time, whichever comes first; at least one stays on.
        Row(verticalAlignment = Alignment.CenterVertically) {
            Toggle(stringResource(R.string.stop_after_photos), s.repeatShots > 0, "stop-shots") {
                val on = s.repeatShots == 0
                change("stopAfterPhotos", on) { it.copy(repeatShots = if (on) 30 else 0, repeatMinutes = if (!on && it.repeatMinutes == 0) 10 else it.repeatMinutes) }
            }
        }
        if (s.repeatShots > 0) Stepper(pluralStringResource(R.plurals.photos_count, s.repeatShots, s.repeatShots), "shots",
            onMinus = { val v = RepeatPlan.countStep(s.repeatShots, up = false); change("shots", v) { it.copy(repeatShots = v) } },
            onPlus = { val v = RepeatPlan.countStep(s.repeatShots, up = true); change("shots", v) { it.copy(repeatShots = v) } })
        Row(verticalAlignment = Alignment.CenterVertically) {
            Toggle(stringResource(R.string.stop_after_time), s.repeatMinutes > 0, "stop-time") {
                val on = s.repeatMinutes == 0
                change("stopAfterTime", on) { it.copy(repeatMinutes = if (on) 10 else 0, repeatShots = if (!on && it.repeatShots == 0) 30 else it.repeatShots) }
            }
        }
        if (s.repeatMinutes > 0) Stepper(stringResource(R.string.minutes_count, s.repeatMinutes), "minutes",
            onMinus = { val v = RepeatPlan.minutesStep(s.repeatMinutes, up = false); change("minutes", v) { it.copy(repeatMinutes = v) } },
            onPlus = { val v = RepeatPlan.minutesStep(s.repeatMinutes, up = true); change("minutes", v) { it.copy(repeatMinutes = v) } })
        val off = stringResource(R.string.off)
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
    Text(text, color = th.onAction, fontSize = 13.sp, fontWeight = FontWeight.Bold,
        modifier = modifier.background(th.action, RoundedCornerShape(6.dp)).padding(horizontal = 10.dp, vertical = 4.dp).testTag("repeat-line"))
}

/** The slow photo's countdown (slow shutter J3), ticking 4 times a second until the exposure ends. */
@Composable
private fun ExposingLine(e: Exposing, modifier: Modifier) {
    var now by remember { mutableStateOf(android.os.SystemClock.elapsedRealtime()) }
    LaunchedEffect(e) {
        while (true) {
            now = android.os.SystemClock.elapsedRealtime()
            if (now >= e.untilMs) break
            kotlinx.coroutines.delay(250)
        }
    }
    val left = e.secondsLeft(now)
    val text = if (e.frames > 0) stringResource(R.string.slow_shutter_long_progress, e.frame, e.frames, left)
        else stringResource(R.string.slow_shutter_exposing, left)
    Text(text, color = th.onAction, fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1,
        modifier = modifier.background(th.action, RoundedCornerShape(6.dp)).padding(horizontal = 12.dp, vertical = 5.dp).testTag("exposing-line"))
}

/** The Shoot tab's More… card: Burst shots and keep, RAW too, video stabilization, pre-capture, photos' aspect ratio. */
@Composable
private fun ShootCard(s: CameraSettings, caps: CameraCaps, darkInfo: DarkFrames.Info?, c: CameraController, onClose: () -> Unit,
                      onHelp: (String) -> Unit, limitDp: Float, coveredDp: Float, onDismiss: (String) -> Unit) {
    // Over the bottom of the screen, as tall as its content up to the limit (MoreCardSizing); scrolls only above it
    // (Stack's dark-frame rows in Czech at 320 dp). The note, "?" and Done stay below the scrolling part, always visible.
    MoreCardFrame("Shoot", "shoot-card", limitDp, coveredDp, onDismiss, footer = {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            // The note takes what is left, so "?" and Done always fit (Czech at 320 dp pushed Done off the card).
            Box(Modifier.weight(1f)) { Note(stringResource(R.string.volume_note)) }
            HelpButton(when (s.shootMode) {
                ShootMode.LUCKY -> Manual.LUCKY
                ShootMode.STACK -> if (s.stackFrames > Stacker.FRAMES) Manual.STARS else Manual.SHOOT
                else -> Manual.SHOOT
            }, "help-shoot", onHelp, Modifier.padding(end = 6.dp))
            SmallButton(stringResource(R.string.done), "shoot-done", onClose)
        }
    }) {
        // Video mode: the video settings first (J10, Design/Video-Settings.md).
        if (s.shootMode == ShootMode.VIDEO) VideoSettingsSection(c)
        // The chosen mode's own settings first, as on the iPhone: Lucky's target.
        // E30: Whole picture / Small bright object (were Moon / Planet), with what the chosen one is for under them. The
        // label sits above the choice so the two longer names fit 320 dp in Czech too.
        if (s.shootMode == ShootMode.LUCKY) {
            Text(stringResource(R.string.target), color = Dim, fontSize = 12.sp, maxLines = 1)
            val targets = LuckyImaging.Target.entries
            Choice(listOf(stringResource(R.string.lucky_moon), stringResource(R.string.lucky_planet)), targets.indexOf(s.luckyTarget),
                "lucky-target") { i -> c.updateSettings { it.copy(luckyTarget = targets[i]) } }
            val t = s.luckyTarget
            Text(stringResource(if (t == LuckyImaging.Target.MOON) R.string.lucky_hint_moon else R.string.lucky_hint_planet),
                color = Dim, fontSize = 12.sp, maxLines = 2, modifier = Modifier.testTag("lucky-target-hint"))
            Note(stringResource(R.string.lucky_note, t.frameCount, LuckyImaging.keepCount(t.frameCount, t.keepFraction)), lines = 5)
        }
        // Stack: its frame count (12 = the normal Stack, more = a long astro stack) and its dark frames.
        if (s.shootMode == ShootMode.STACK) {
            // Scrolls sideways when 300 does not fit (320 dp).
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
                Text(stringResource(R.string.frames), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.width(60.dp))
                Choice(LongStack.FRAME_CHOICES.map { "$it" }, LongStack.FRAME_CHOICES.indexOf(s.stackFrames).coerceAtLeast(0), "stack-frames",
                    compact = true) { i ->
                    c.updateSettings { it.copy(stackFrames = LongStack.FRAME_CHOICES[i]) }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.dark), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.width(60.dp))
                Text(darkInfo?.let { c.darkSummary(it) } ?: stringResource(R.string.dark_none_kept), color = th.text, fontSize = 12.sp,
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
        if (!caps.raw) Note(stringResource(R.string.raw_unavailable))
        // The switches wrap onto the next line when a narrow phone in Czech cannot fit them side by side
        // (found 2026-12-25 at 320 dp: "Stabilizovat video" broke into one letter group per line).
        @OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
        androidx.compose.foundation.layout.FlowRow(Modifier.padding(top = 4.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (caps.raw) Toggle(stringResource(R.string.raw_too), s.raw, "raw") { c.updateSettings { it.copy(raw = !it.raw) } }
            Toggle(stringResource(R.string.fast_shutter), s.fastShutter, "fast-shutter") { c.updateSettings { it.copy(fastShutter = !it.fastShutter) } }
            // Burst only, as on the iPhone (build 13 merge: one line less in Single at 320 dp).
            if (s.shootMode == ShootMode.BURST)
                Toggle(stringResource(R.string.high_speed_burst), s.highSpeedBurst, "high-speed") { c.updateSettings { it.copy(highSpeedBurst = !it.highSpeedBurst) } }
        }
        // Build 13 Full resolution (FullResolutionRule): Single photos only, only on a camera with a maximum-resolution
        // mode, as on the iPhone: No scope a size choice "Resolution: Standard / Full", Scope a switch with the note that
        // a scope adds size, not detail. The choice is kept per Scope mode.
        caps.fullPhoto?.let { full ->
            if (s.shootMode == ShootMode.SINGLE) {
                val res by c.photoResolution.collectAsStateWithLifecycle()
                val fullMp = ((full.width.toLong() * full.height + 500_000) / 1_000_000).toInt()
                if (s.cameraMode == CameraMode.NO_SCOPE) {
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)
                        .horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
                        Text(stringResource(R.string.full_resolution_label), color = Dim, fontSize = 12.sp, maxLines = 1,
                            modifier = Modifier.padding(end = 6.dp))
                        val stdMp = ((caps.jpegSize.width.toLong() * caps.jpegSize.height + 500_000) / 1_000_000).toInt()
                        Choice(listOf(stringResource(R.string.full_resolution_standard, stdMp), stringResource(R.string.full_resolution_full, fullMp)),
                            if (res == PhotoResolution.FULL) 1 else 0, "resolution", compact = true) { i ->
                            c.setPhotoResolution(if (i == 1) PhotoResolution.FULL else PhotoResolution.STANDARD, "screen")
                        }
                    }
                    // The note while Full is chosen only (layout matrix 2026-12-31: always shown, it pushed Bracketing
                    // under the card's footer at 320 dp in English and Czech, AND-CARD-SHOOT-MORE-FULL-NOSCOPE).
                    if (res == PhotoResolution.FULL) Note(stringResource(R.string.full_resolution_note))
                } else {
                    Toggle(stringResource(R.string.full_resolution_switch, fullMp), res == PhotoResolution.FULL, "full-resolution") {
                        c.setPhotoResolution(if (res == PhotoResolution.FULL) PhotoResolution.STANDARD else PhotoResolution.FULL, "screen")
                    }
                    if (res == PhotoResolution.FULL) Note(stringResource(R.string.full_resolution_scope_note))
                }
            }
        }
        // Side buttons as one choice row: Off / Photo / Photo + hold lock. Off: the volume keys change the volume again
        // (for a clamp that presses them; Design/Mounting-Mode.md). J6: with "Photo + hold lock" a short press of volume
        // up stays the shutter and a 500 ms hold locks or unlocks focus and exposure. One row instead of two switches:
        // the two switches pushed Aspect ratio under the card's footer at 320 dp in English and Czech (layout matrix
        // AND-CARD-SHOOT-MORE, build 13 merge). Scrolls sideways if it does not fit beside its label.
        val sideButtons by c.sideButtons.collectAsStateWithLifecycle()
        val volumeHold by c.volumeHold.collectAsStateWithLifecycle()
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)
            .horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
            Text(stringResource(R.string.side_buttons), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
            Choice(listOf(stringResource(R.string.off), stringResource(R.string.side_buttons_photo), stringResource(R.string.side_buttons_photo_lock)),
                SideButtonsChoice.index(sideButtons, volumeHold), "side-buttons", compact = true) { i ->
                val (on, hold) = SideButtonsChoice.settings(i, volumeHold)
                if (on != sideButtons) c.setSideButtons(on, "screen")
                if (hold != volumeHold) c.setVolumeHold(hold, "screen")
            }
        }
        // Scrolls sideways if the five choices do not fit beside the label (Czech at 320 dp). Single and Burst only, as on
        // the iPhone (the only modes that save it).
        if (s.shootMode == ShootMode.SINGLE || s.shootMode == ShootMode.BURST) Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)
            .horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
            Text(stringResource(R.string.pre_capture), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
            val off = stringResource(R.string.off)
            Choice(CameraSettings.PRE_CAPTURE_CHOICES.map { if (it == 0f) off else "${if (it % 1f == 0f) it.toInt().toString() else it.toString()} s" },
                CameraSettings.PRE_CAPTURE_CHOICES.indexOf(s.preCaptureS).coerceAtLeast(0), "pre", compact = true) { i ->
                c.updateSettings { it.copy(preCaptureS = CameraSettings.PRE_CAPTURE_CHOICES[i]) }
            }
        }
        // Bracketing (Bracketing.kt, FocusBracket.kt), a Single drive option: ONE menu (Off / 3 / 5 photos / Focus 3 / 5 / 9
        // photos, E14) so the crowded card gets no new row; while the exposure bracket is on, the step and the Merge switch
        // (E3) share the next row. Each row scrolls sideways if it does not fit beside its label (Czech at 320 dp).
        if (s.shootMode == ShootMode.SINGLE) {
            val b = s.bracket
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)
                .horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
                Text(stringResource(R.string.bracketing), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.padding(end = 6.dp))
                val off = stringResource(R.string.off)
                val labels = BracketSettings.MENU_CHOICES.map { v ->
                    when {
                        v == 0 -> off
                        v > 0 -> pluralStringResource(R.plurals.photos_count, v, v)
                        else -> pluralStringResource(R.plurals.focus_photos_count, -v, -v)
                    }
                }
                MenuChoice(labels, BracketSettings.MENU_CHOICES.indexOf(b.menuValue).coerceAtLeast(0), "bracket-shots") { i ->
                    c.setBracket(b.choosing(BracketSettings.MENU_CHOICES[i]), "screen")
                }
            }
            if (b.isOn) Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)
                .horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
                Text(stringResource(R.string.bracket_step), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.padding(end = 6.dp))
                MenuChoice(BracketSettings.STEP_CHOICES.map { BracketSettings.stepText(it) },
                    BracketSettings.STEP_CHOICES.indexOf(b.stepThirds).coerceAtLeast(0), "bracket-step") { i ->
                    c.setBracket(b.copy(stepThirds = BracketSettings.STEP_CHOICES[i]), "screen")
                }
                Spacer(Modifier.width(10.dp))
                Toggle(stringResource(R.string.bracket_merge), b.merge == true, "bracket-merge") {
                    c.setBracket(b.copy(merge = if (b.merge == true) null else true), "screen")
                }
            }
            when {
                b.isOn -> Note(stringResource(if (b.merge == true) R.string.bracket_note_merge else R.string.bracket_note))
                b.isFocusOn -> Note(stringResource(R.string.bracket_note_focus))
            }
        }
        // J11: the sharpest live frame of the last second before the press, saved beside the photo (Burst; Single with
        // Fast shutter), and video pre-roll (the last seconds before the press kept in the clip; Video mode). Each shows
        // only where it applies, as on the iPhone (build 13 merge: shown always, they pushed Aspect ratio under the card's
        // footer at 320 dp in English and Czech, layout matrix AND-CARD-SHOOT-MORE).
        if (s.shootMode == ShootMode.BURST || (s.shootMode == ShootMode.SINGLE && s.fastShutter))
            Toggle(stringResource(R.string.sharpest_before_press), s.preCaptureBest, "sharpest-before") {
                c.updateSettings { it.copy(preCaptureBest = !s.preCaptureBest) }
            }
        if (s.shootMode == ShootMode.VIDEO) Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)
            .horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
            Text(stringResource(R.string.pre_roll), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
            val offRoll = stringResource(R.string.off)
            Choice(PreRollRules.offered.map { if (it == 0) offRoll else "$it s" },
                PreRollRules.offered.indexOf(s.preRollS).coerceAtLeast(0), "preroll", compact = true) { i ->
                c.updateSettings { it.copy(preRollS = PreRollRules.offered[i]) }
            }
        }
        // Photos' aspect ratio (AspectRatio.kt): Eyepiece square in Scope only. The label beside the choice, the row
        // scrolling sideways when it does not fit (Czech at 320 dp), as the rows above; the note ("photos only") while a
        // crop is chosen. Label above and note always pushed the choice under the card's footer at 320 dp with No scope's
        // Full resolution row (layout matrix AND-CARD-SHOOT-MORE-FULL-NOSCOPE, EN and CS, build 13).
        val ratios = AspectRatio.offered(s.cameraMode.key)
        val eyepieceWord = stringResource(R.string.aspect_eyepiece)
        // Build 13: Auto (Scope's default) first in Scope.
        val autoWord = stringResource(R.string.aspect_auto)
        val shownRatio = AspectRatio.usable(s.aspectRatio, s.cameraMode.key)
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)
            .horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
            Text(stringResource(R.string.aspect_ratio), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.padding(end = 6.dp))
            Choice(ratios.map { when (it) { AspectRatio.EYEPIECE_SQUARE -> eyepieceWord; AspectRatio.AUTO -> autoWord; else -> it.raw } },
                ratios.indexOf(shownRatio).coerceAtLeast(0), "aspect-ratio", compact = true) { i ->
                c.setAspectRatio(ratios[i], "screen")
            }
        }
        if (shownRatio != AspectRatio.STANDARD) Note(stringResource(R.string.aspect_note))
    }
}

/**
 * A More… card sliding out over the bottom of the screen (operator 2026-12-29: taking the panel's place shrank the
 * picture, "which is useless of course"; 2026-12-25: not a tiny scrolling window). Anchored by the caller to the
 * bottom of the shutter row; as tall as its content, between [coveredDp] (the tab row, panel and shutter row it lies
 * over, so they are hidden completely) and [limitDp] (MoreCardSizing); the body scrolls only above the limit; [footer]
 * (note, "?", Done) stays below it, always visible. Rounded top corners, the theme's over-the-picture chip colour
 * (Panel at 90 %, Design/Themes.md), a drag handle at the top: a downward swipe there calls [onDismiss] with
 * "swipe down". Logs one line per opening ("layout.more_card": content, card and limit in dp, scrolls yes/no) and the
 * self-check "layout.self_check" FAILED at error level when the content would fit the limit but the card still scrolls.
 */
@Composable
private fun MoreCardFrame(tab: String, tag: String, limitDp: Float, coveredDp: Float, onDismiss: (String) -> Unit,
                          footer: @Composable () -> Unit,
                          body: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
    val density = androidx.compose.ui.platform.LocalDensity.current
    var bodyPx by remember { mutableStateOf(0) }
    var footerPx by remember { mutableStateOf(0) }
    // Round the content: the handle row (HANDLE_ROW_DP) on top, 10 dp padding at the bottom, 4 dp above the footer.
    val chromeDp = HANDLE_ROW_DP + 10f + 4f
    val natural = if (bodyPx > 0 && footerPx > 0) with(density) { bodyPx.toDp().value + footerPx.toDp().value } + chromeDp else 0f
    val floor = if (coveredDp > 0f) coveredDp else MoreCardSizing.PANEL_DP
    val card = MoreCardSizing.cardHeight(natural, floor, limitDp)
    val shape = RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp)
    Column(Modifier.fillMaxWidth().height(card.dp).clip(shape).background(th.chip, shape)
        .let { m -> th.panelBorder?.let { m.border(it, shape) } ?: m }
        // Taps on the card's own empty parts stay on the card (they would otherwise reach the catcher behind it and close it).
        .pointerInput(Unit) { detectTapGestures { } }
        .padding(start = 10.dp, end = 10.dp, bottom = 10.dp).testTag(tag)) {
        // The drag handle: swipe down to close (Done, Back and a tap outside close it too; no tap target here, so no
        // control smaller than 44 dp).
        Box(Modifier.fillMaxWidth().height(HANDLE_ROW_DP.dp).swipeDownToClose { onDismiss("swipe down") }
            .testTag("$tag-handle"), contentAlignment = Alignment.Center) {
            Box(Modifier.width(36.dp).height(4.dp).background(Dim, RoundedCornerShape(2.dp)))
        }
        Box(Modifier.weight(1f).fillMaxWidth().verticalScroll(androidx.compose.foundation.rememberScrollState())) {
            Column(Modifier.fillMaxWidth().onSizeChanged { bodyPx = it.height }, content = body)
        }
        Box(Modifier.fillMaxWidth().padding(top = 4.dp).onSizeChanged { footerPx = it.height }) { footer() }
    }
    // Once the sizes have settled (each change restarts the wait): one line, and the self-check.
    LaunchedEffect(natural.roundToInt(), card.roundToInt(), limitDp.roundToInt()) {
        delay(600)
        val scrolls = MoreCardSizing.scrolls(natural, card)
        val details = mapOf("tab" to tab, "contentDp" to natural.roundToInt(), "cardDp" to card.roundToInt(),
            "limitDp" to limitDp.roundToInt(), "scrolls" to if (natural <= 0f) "unmeasured" else if (scrolls) "yes" else "no")
        DiagnosticsLog.info("layout.more_card", details)
        if (natural > 0f && MoreCardSizing.clipped(natural, card, limitDp)) {
            DiagnosticsLog.error("layout.self_check", details + mapOf("result" to "FAILED", "check" to "More… card",
                "message" to "layout self-check FAILED: More… card on the $tab tab scrolls although its content fits: " +
                    "content ${natural.roundToInt()} dp in a ${card.roundToInt()} dp card, limit ${limitDp.roundToInt()} dp"))
        }
    }
}

/**
 * The Focus tab's More… card in No scope (J17, Design/Focus-Range-Limit.md): the autofocus range Full / Near / Far, the
 * label above the choice (Czech at 320 dp), with a note saying what is in effect: not offered by this camera, Near while
 * Macro is on, focus held at the edge (the fallback), or what the choices do.
 */
@Composable
private fun FocusCard(ui: CameraUiState, c: CameraController, onClose: () -> Unit, onHelp: (String) -> Unit, limitDp: Float,
                      coveredDp: Float, onDismiss: (String) -> Unit) {
    val s = ui.settings
    MoreCardFrame("Focus", "focus-card", limitDp, coveredDp, onDismiss, footer = {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Spacer(Modifier.weight(1f))
            HelpButton(Manual.FOCUS, "help-focus", onHelp, Modifier.padding(end = 6.dp))
            SmallButton(stringResource(R.string.done), "focus-done", onClose)
        }
    }) {
        Text(stringResource(R.string.focus_range), color = Dim, fontSize = 12.sp, maxLines = 1)
        val ranges = FocusRange.entries
        val shown = if (s.macro) FocusRange.NEAR else s.focusRange
        Row(Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
            Choice(listOf(stringResource(R.string.focus_range_full), stringResource(R.string.focus_range_near), stringResource(R.string.focus_range_far)),
                ranges.indexOf(shown), "focus-range", compact = true) { i -> c.setFocusRange(ranges[i], "screen") }
        }
        val hold = ui.focusRangeHold
        Note(when {
            !ui.focusRangeSupported -> stringResource(R.string.focus_range_unsupported)
            s.macro -> stringResource(R.string.focus_range_macro_note)
            hold != null -> stringResource(R.string.focus_range_holding, CameraMath.focusText(hold))
            else -> stringResource(R.string.focus_range_note)
        }, lines = 3)
    }
}

/** The More… card for the picture adjustments, over the bottom of the screen (MoreCardFrame). */
@Composable
private fun AdjustCard(s: CameraSettings, c: CameraController, onClose: () -> Unit, onHelp: (String) -> Unit, limitDp: Float,
                       coveredDp: Float, onDismiss: (String) -> Unit) {
    MoreCardFrame("Colour", "adjust-card", limitDp, coveredDp, onDismiss, footer = {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { Note(stringResource(R.string.adjust_note)) }
            HelpButton(Manual.COLOUR, "help-adjust", onHelp, Modifier.padding(end = 6.dp))
            SmallButton(stringResource(R.string.done), "adjust-done", onClose)
        }
    }) {
        LabeledSlider(stringResource(R.string.detail), "${s.detail}", s.detail.toFloat(), 0f..10f, "detail", steps = 9,
            onReset = { c.resetControl(ResetControl.DETAIL, "screen") }) { v ->
            c.updateSettings { it.copy(detail = v.roundToInt()) } }
        // Edge protection 0 (off) … 10: keeps Detail and the tone changes from drawing halos at strong edges (iPhone).
        LabeledSlider(stringResource(R.string.edge_protection), if (s.edgeProtection == 0) stringResource(R.string.off) else "${s.edgeProtection}",
            s.edgeProtection.toFloat(), 0f..10f, "edge", steps = 9, labelWidth = 96,
            onReset = { c.resetControl(ResetControl.EDGE, "screen") }) { v ->
            c.updateSettings { it.copy(edgeProtection = v.roundToInt()) } }
        LabeledSlider(stringResource(R.string.contrast), String.format(java.util.Locale.US, "%+d", s.contrast), s.contrast.toFloat(), -5f..5f, "contrast", steps = 9,
            onReset = { c.resetControl(ResetControl.CONTRAST, "screen") }) { v ->
            c.updateSettings { it.copy(contrast = v.roundToInt()) } }
        LabeledSlider(stringResource(R.string.shadows), "${s.shadows}", s.shadows.toFloat(), 0f..10f, "shadows", steps = 9,
            onReset = { c.resetControl(ResetControl.SHADOWS, "screen") }) { v ->
            c.updateSettings { it.copy(shadows = v.roundToInt()) } }
        LabeledSlider(stringResource(R.string.highlights), "${s.highlights}", s.highlights.toFloat(), 0f..10f, "highlights", steps = 9,
            onReset = { c.resetControl(ResetControl.HIGHLIGHTS, "screen") }) { v ->
            c.updateSettings { it.copy(highlights = v.roundToInt()) } }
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
        val colour = if (w.level == WarnLevel.RED) th.error else th.warning
        val onColour = if (w.level == WarnLevel.RED) th.onError else th.onWarning
        val text = when (w.kind) {
            WarnKind.HEAT -> stringResource(if (w.level == WarnLevel.RED) R.string.warn_too_hot else R.string.warn_hot)
            WarnKind.BATTERY -> stringResource(R.string.warn_battery, w.value.toInt())
            WarnKind.STORAGE -> stringResource(if (w.level == WarnLevel.RED) R.string.warn_storage_full else R.string.warn_storage_low,
                String.format(java.util.Locale.US, "%.1f GB", w.value / 1e9))
        }
        val open = expanded.value[w.kind] == true
        val toggle = Modifier.clickable { expanded.value = expanded.value + (w.kind to !open) }.testTag("warn-${w.kind.name}")
        if (open) {
            Text(text, color = onColour, fontSize = 12.sp, maxLines = 2,
                modifier = Modifier.padding(top = 4.dp).background(colour, RoundedCornerShape(6.dp))
                    .then(toggle).padding(horizontal = 6.dp, vertical = 3.dp))
        } else {
            Box(Modifier.padding(top = 4.dp).size(18.dp).background(colour, CircleShape).then(toggle), contentAlignment = Alignment.Center) {
                Text("!", color = onColour, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}

/** Live-picture notes (iPhone CameraPictureChecks): very dark with its cause, long shutter or slow live picture, manual far off. */
@Composable
private fun PictureNotesView(n: PictureNoteState) {
    if (n.isEmpty) return
    @Composable
    fun note(text: String, tag: String) = Text(text, color = th.onWarning, fontSize = 11.sp, maxLines = 2,
        modifier = Modifier.padding(top = 4.dp).background(th.warning, RoundedCornerShape(6.dp))
            .padding(horizontal = 6.dp, vertical = 2.dp).testTag(tag))
    n.darkCause?.let { d ->
        val parts = listOfNotNull(
            d.evStops?.let { stringResource(R.string.note_dark_ev, String.format(java.util.Locale.getDefault(), "%+.1f", it).replace("-", "−")) },
            if (d.manualShutterNs != null && d.manualIso != null) stringResource(R.string.note_dark_manual, CameraMath.shutterText(d.manualShutterNs), d.manualIso) else null,
            if (d.locked) stringResource(R.string.note_dark_locked) else null)
        note(stringResource(R.string.note_dark, parts.joinToString(", ")), "note-dark")
    }
    n.longShutterNs?.let { note(stringResource(R.string.note_long_shutter, CameraMath.shutterText(it)), "note-long") }
    n.slowFps?.let { note(stringResource(R.string.note_slow, it), "note-slow") }
    n.meterStops?.let { note(stringResource(R.string.note_meter, it), "note-meter") }
}

@Composable
private fun FocusPanel(ui: CameraUiState, caps: CameraCaps, c: CameraController, onMore: () -> Unit) {
    val s = ui.settings
    // Scope focus assistant running: the phone's own focus controls give way to Done, Sound and Vibrate, each a button
    // carrying its own name and symbol, lit when on (iPhone ddcb3ca: the switches' labels sat apart from them).
    if (ui.scopeFocusOn) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SmallButton(stringResource(R.string.done), "scope-focus-done") { c.stopScopeFocus("Done") }
            Spacer(Modifier.width(6.dp))
            Toggle((if (ui.focusSound) "🔊 " else "🔇 ") + stringResource(R.string.sound), ui.focusSound, "focus-sound") { c.setFocusSound(!ui.focusSound) }
            Spacer(Modifier.width(6.dp))
            Toggle((if (ui.focusHaptic) "📳 " else "📴 ") + stringResource(R.string.haptic), ui.focusHaptic, "focus-haptic") { c.setFocusHaptic(!ui.focusHaptic) }
        }
        Note(stringResource(R.string.hint_starting))
        return
    }
    // Focus mode in the button row, as the iPhone's (5bee8c0): Auto | Manual, then − + ∞ in Manual or AF centre and
    // All auto in Auto. Scrolls sideways when a narrow phone in Czech cannot fit every button.
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
        Choice(autoManual(caps.manualFocus), if (s.focusMode == FocusMode.AUTO) 0 else 1, "focus") { i ->
            // Manual holds the lens where it is now (no jump); the slider, − + ∞ and a three-finger pinch then move it.
            DiagnosticsLog.info("focus.mode", mapOf("mode" to if (i == 0) "auto" else "manual", "from" to "focus tab"))
            c.updateSettings { it.copy(focusMode = if (i == 0) FocusMode.AUTO else FocusMode.MANUAL,
                focusDiopters = if (i == 1) (ui.readout.focusDiopters ?: it.focusDiopters) else it.focusDiopters) }
        }
        Spacer(Modifier.width(8.dp))
        if (s.focusMode == FocusMode.MANUAL && caps.manualFocus) {
            // A very small step: 1/400 of the focus range, about the depth of field through a scope.
            val step = caps.minFocusDiopters / 400f
            SmallButton("−", "focus-minus") { c.nudgeFocus(step) }   // − = nearer (more diopters)
            SmallButton("+", "focus-plus") { c.nudgeFocus(-step) }   // + = further
            SmallButton("∞", "focus-inf") { c.nudgeFocus(null, infinity = true) }
        } else {
            SmallButton(stringResource(R.string.af_centre), "af-centre") { c.afCentre() }
            SmallButton(stringResource(R.string.all_auto), "all-auto") { c.allAuto() }
        }
    }
    if (s.focusMode == FocusMode.MANUAL) {
        // Square-root scale: fine steps near infinity, where a scope is focused.
        val p = if (caps.minFocusDiopters > 0) sqrt(s.focusDiopters / caps.minFocusDiopters) else 0f
        // 72 dp: Czech "Vzdálenost" needed 115 % of the default 62 dp at 320 dp (layout matrix AND-TAB-FOCUS, build 13).
        LabeledSlider(stringResource(R.string.distance), CameraMath.focusText(s.focusDiopters), p, 0f..1f, "focus",
            labelWidth = 72, onReset ={ c.resetControl(ResetControl.FOCUS, "screen") }) { v ->
            c.updateSettings { it.copy(focusDiopters = v * v * caps.minFocusDiopters) }
        }
    } else {
        Note(stringResource(if (ui.afLocked) R.string.focus_locked_note else R.string.focus_tap_note))
    }
    // The scope focus assistant (named in full, iPhone ddcb3ca) and peaking in one row. No scope (J16/J17): Macro in the
    // assistant's place, peaking, and More… for the autofocus range ("⋯" on a narrow phone, as the Shoot tab).
    BoxWithConstraints(Modifier.fillMaxWidth()) {
    val narrow = maxWidth < 360.dp
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState())) {
        // Scope only (E23): No scope has no scope focus knob to guide.
        if (ScopeModeRules.showsScopeFocus(s.cameraMode)) SmallButton(stringResource(R.string.scope_focus), "scope-focus") { c.startScopeFocus() }
        if (MacroRules.allowed(s.cameraMode)) {
            Toggle(stringResource(R.string.macro), s.macro, "macro") {
                DiagnosticsLog.info("macro.switch", mapOf("on" to !s.macro, "from" to "focus tab"))
                c.setMacro(!s.macro, "screen")
            }
            Spacer(Modifier.width(6.dp))
        }
        Toggle(stringResource(R.string.peaking), s.peaking, "peaking") { c.updateSettings { it.copy(peaking = !it.peaking) } }
        if (FocusRange.offered(s.cameraMode)) {
            Spacer(Modifier.width(6.dp))
            MoreButton(if (narrow) "⋯" else stringResource(R.string.more_card), "focus-more", "Focus", s.hiddenChanges("Focus", false), onMore)
        }
    }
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
            if (caps.evMax > caps.evMin) SmallButton(stringResource(R.string.ev_zero), "ev-zero") { c.updateSettings { it.copy(evIndex = 0) } }
            // AE lock shaped like EV 0 beside it: the lock symbol and "AE" in one text (iPhone 447a847; the words do not
            // fit this row at 320 dp). Lit yellow while locked, so it shows in night mode too (iPhone 74bd388).
            if (caps.aeLock) {
                val desc = stringResource(if (ui.aeLocked) R.string.unlock_ae else R.string.lock_ae)
                Text((if (ui.aeLocked) "🔒" else "🔓") + " AE", color = if (ui.aeLocked) th.onOn else th.text, fontSize = 13.sp,
                    textAlign = TextAlign.Center, maxLines = 1,
                    modifier = Modifier.padding(end = 6.dp).border(1.dp, Dim, RoundedCornerShape(8.dp)).clip(RoundedCornerShape(8.dp))
                        .background(if (ui.aeLocked) Yellow else Color.Transparent)
                        .semantics { contentDescription = desc }
                        .clickable { c.setAeLock(!ui.aeLocked) }.padding(horizontal = 10.dp, vertical = 4.dp).testTag("ae-lock"))
            }
        }
    }
    if (s.exposureMode == ExposureMode.MANUAL) {
        // ISO Auto (J14): the app picks ISO for the user's shutter, within the ceiling (a menu: five choices).
        Row(verticalAlignment = Alignment.CenterVertically) {
            Toggle(stringResource(R.string.iso_auto), s.isoAuto, "iso-auto") {
                // Off keeps the ISO ISO Auto had chosen as the manual ISO.
                c.updateSettings { it.copy(isoAuto = !it.isoAuto, iso = if (it.isoAuto) (ui.isoAuto?.photoIso ?: it.iso) else it.iso) }
            }
            if (s.isoAuto) {
                Text(stringResource(R.string.iso_ceiling), color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.padding(start = 8.dp, end = 6.dp))
                val max = stringResource(R.string.iso_ceiling_max)
                MenuChoice(SlowShutterRules.CEILING_SETTINGS.map { if (it == SlowShutterRules.CEILING_MAX_SETTING) max else "$it" },
                    SlowShutterRules.CEILING_SETTINGS.indexOf(s.isoCeiling).coerceAtLeast(0), "iso-ceiling") { i ->
                    c.updateSettings { it.copy(isoCeiling = SlowShutterRules.CEILING_SETTINGS[i]) }
                }
            }
        }
        val shownIso = if (s.isoAuto) ui.isoAuto?.photoIso ?: s.iso else s.iso
        val isoP = logPos(shownIso.toFloat(), caps.isoMin.toFloat(), caps.isoMax.toFloat())
        LabeledSlider(stringResource(R.string.iso), "$shownIso", isoP, 0f..1f, "iso", enabled = !s.isoAuto,
            onReset = { c.resetControl(ResetControl.ISO, "screen") }) { v ->
            c.updateSettings { it.copy(iso = logVal(v, caps.isoMin.toFloat(), caps.isoMax.toFloat()).roundToInt()) }
        }
        // Slow shutter J3: 1/3 stops up to 30 s in photo modes (a Long exposure beyond the camera's longest), the camera's
        // own longest in Video.
        val stops = SlowShutterRules.photoStops(FullScreenGestureRules.STOPS, caps.exposureMinNs / 1e9, caps.exposureMaxNs / 1e9,
            longExposure = s.shootMode != ShootMode.VIDEO).ifEmpty { listOf(s.exposureNs / 1e9) }
        val idx = FullScreenGestureRules.nearestIndex(s.exposureNs / 1e9, stops)
        LabeledSlider(stringResource(R.string.shutter), CameraMath.shutterText(s.exposureNs),
            if (stops.size > 1) idx.toFloat() / (stops.size - 1) else 0f, 0f..1f, "shutter",
            onReset = { c.resetControl(ResetControl.SHUTTER, "screen") }) { v ->
            val i = (v * (stops.size - 1)).roundToInt().coerceIn(0, stops.size - 1)
            c.updateSettings { it.copy(exposureNs = FullScreenGestureRules.ns(stops[i])) }
        }
        val photoS = s.exposureNs / 1e9
        val notes = buildList {
            when (val n = SlowShutterRules.dragNote(photoS, caps.exposureMaxNs / 1e9)) {
                is SlowShutterRules.DragNote.None -> {}
                is SlowShutterRules.DragNote.Split -> add(stringResource(R.string.slow_shutter_split_note,
                    CameraMath.shutterText(s.exposureNs), CameraMath.shutterText(FullScreenGestureRules.ns(n.live))))
                is SlowShutterRules.DragNote.LongExposure -> add(stringResource(R.string.slow_shutter_long_note, n.frames,
                    CameraMath.shutterText(FullScreenGestureRules.ns(n.frameDuration))))
            }
            val live = SlowShutterRules.live(photoS, shownIso.toDouble(), caps.isoMin.toDouble(), caps.isoMax.toDouble())
            if (live.darkerStops > 0.05) add(stringResource(R.string.slow_shutter_live_darker, String.format(java.util.Locale.getDefault(), "%.1f", live.darkerStops)))
            val short = ui.isoAuto?.shortStops ?: 0.0
            if (s.isoAuto && short > 0.05) add(stringResource(R.string.iso_auto_short_ceiling, FullScreenGestureRules.evText(-short)))
            if (s.isoAuto && short < -0.05) add(stringResource(R.string.iso_auto_short_lowest, FullScreenGestureRules.evText(-short)))
        }
        if (notes.isNotEmpty()) Note(notes.joinToString(" · "))
    } else {
        if (caps.evMax > caps.evMin) {
            LabeledSlider(stringResource(R.string.ev), String.format(java.util.Locale.US, "%+.1f", s.evIndex * caps.evStep), s.evIndex.toFloat(),
                caps.evMin.toFloat()..caps.evMax.toFloat(), "ev", onReset = { c.resetControl(ResetControl.EV, "screen") }) { v -> c.updateSettings { it.copy(evIndex = v.roundToInt()) } }
        }
        if (caps.manualExposure) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.slowest), color = Dim, fontSize = 12.sp, modifier = Modifier.padding(end = 6.dp))
                // Nine choices (J14: Any, 1/15 … 1/2000 s) do not fit a 320 dp row as segments: a menu, as on the iPhone.
                val any = stringResource(R.string.any)
                MenuChoice(CameraSettings.SLOWEST_CHOICES.map { if (it == 0L) any else CameraMath.shutterText(it) },
                    CameraSettings.SLOWEST_CHOICES.indexOf(s.slowestNs).coerceAtLeast(0), "slowest") { i ->
                    c.updateSettings { it.copy(slowestNs = CameraSettings.SLOWEST_CHOICES[i]) }
                }
            }
        }
        // The metering choice (Metering.kt) shares the row with the values the camera chose, so the panel keeps its
        // height: a small button showing the choice, opening the four.
        val r = ui.readout
        Row(verticalAlignment = Alignment.CenterVertically) {
            MeteringMenu(s.metering) { c.setMetering(it, "screen") }
            Spacer(Modifier.width(8.dp))
            if (r.exposureNs != null && r.iso != null) Note(stringResource(R.string.exposure_now, CameraMath.shutterText(r.exposureNs), r.iso), lines = 1)
        }
    }
}

@Composable
private fun meteringName(m: MeteringMode): String = stringResource(when (m) {
    MeteringMode.WHOLE -> R.string.metering_whole
    MeteringMode.CENTRE -> R.string.metering_centre
    MeteringMode.SPOT -> R.string.metering_spot
    MeteringMode.HIGHLIGHTS -> R.string.metering_highlights
})

/** "Metering: Whole picture ▾": the choice, opening Whole picture / Centre-weighted / Spot / Protect highlights. */
@Composable
private fun MeteringMenu(current: MeteringMode, onPick: (MeteringMode) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val desc = stringResource(R.string.metering) + ": " + meteringName(current)
    Box {
        Text(meteringName(current) + " ▾", color = th.text, fontSize = 13.sp, maxLines = 1,
            modifier = Modifier.border(1.dp, Dim, RoundedCornerShape(8.dp)).clip(RoundedCornerShape(8.dp))
                .semantics { contentDescription = desc }.clickable { open = true }
                .padding(horizontal = 10.dp, vertical = 4.dp).testTag("metering"))
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            DropdownMenuItem(text = { Text(stringResource(R.string.metering), fontWeight = FontWeight.Bold) }, onClick = {}, enabled = false)
            MeteringMode.entries.forEach { m ->
                DropdownMenuItem(text = { Text((if (m == current) "✓  " else "     ") + meteringName(m)) },
                    modifier = Modifier.testTag("metering-${m.raw}"), onClick = { open = false; onPick(m) })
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
private fun Note(text: String, lines: Int = 2) = Text(text, color = Dim, fontSize = 12.sp, maxLines = lines, modifier = Modifier.padding(vertical = 2.dp))

@Composable
private fun SmallButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = th.text, fontSize = 13.sp, textAlign = TextAlign.Center,
        modifier = Modifier.padding(end = 6.dp).border(1.dp, Dim, RoundedCornerShape(8.dp)).clip(RoundedCornerShape(8.dp))
            .clickable(onClick = onClick).padding(horizontal = 10.dp, vertical = 4.dp).testTag(tag))
}

/**
 * More… with a yellow dot while a setting inside is not at its usual value (iPhone moreButton), so a hidden
 * change is never forgotten. Opening it logs what is changed.
 */
@Composable
private fun MoreButton(label: String, tag: String, tab: String, changes: List<String>, onClick: () -> Unit) {
    Row(Modifier.padding(end = 6.dp).border(1.dp, Dim, RoundedCornerShape(8.dp)).clip(RoundedCornerShape(8.dp))
        .clickable {
            DiagnosticsLog.info("more_card.open", mapOf("tab" to tab, "not_at_default" to changes.joinToString(", ").ifEmpty { null }))
            onClick()
        }.padding(horizontal = 10.dp, vertical = 4.dp).testTag(tag), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = th.text, fontSize = 13.sp, maxLines = 1)
        if (changes.isNotEmpty()) Box(Modifier.padding(start = 3.dp).size(6.dp).background(Yellow, CircleShape).testTag("$tag-dot"))
    }
}

@Composable
private fun Toggle(label: String, on: Boolean, tag: String, onClick: () -> Unit) {
    Text(label, color = if (on) th.onOn else th.text, fontSize = 13.sp,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))
            .background(if (on) Yellow else Color.Transparent).clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 4.dp).testTag(tag))
}

/** One choice of several as a button showing the current one ("1600 ▾") and a menu (rows too long for segments). */
@Composable
private fun MenuChoice(options: List<String>, selected: Int, tag: String, onSelect: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Text((options.getOrNull(selected) ?: "–") + "  ▾", color = th.text, fontSize = 13.sp, maxLines = 1,
            modifier = Modifier.padding(vertical = 3.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))
                .clickable { open = true }.padding(horizontal = 10.dp, vertical = 5.dp).testTag(tag))
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            options.forEachIndexed { i, o ->
                DropdownMenuItem(text = { Text((if (i == selected) "✓  " else "     ") + o) }, modifier = Modifier.testTag("$tag-$i"),
                    onClick = { open = false; if (i != selected) onSelect(i) })
            }
        }
    }
}

@Composable
private fun LabeledSlider(label: String, value: String, pos: Float, range: ClosedFloatingPointRange<Float>, tag: String,
                          steps: Int = 0, labelWidth: Int = 62, enabled: Boolean = true, onReset: (() -> Unit)? = null, onChange: (Float) -> Unit) {
    // A hold on the name, the knob or the value sets it back to its default ([onReset]; PressHold.kt HoldResets).
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.height(32.dp)
        .pressAndHold(stringResource(R.string.hold_action_default, label), enabled = onReset != null) { onReset?.invoke() }) {
        Text(label, color = Dim, fontSize = 12.sp, maxLines = 1, modifier = Modifier.width(labelWidth.dp).testTag("slider-$tag-label"))
        Slider(value = pos.coerceIn(range.start, range.endInclusive), onValueChange = onChange, valueRange = range, steps = steps, enabled = enabled,
            colors = SliderDefaults.colors(thumbColor = Yellow, activeTrackColor = Yellow),
            modifier = Modifier.weight(1f).testTag("slider-$tag"))
        Text(value, color = th.text, fontSize = 12.sp, textAlign = TextAlign.End, modifier = Modifier.width(58.dp))
    }
}

@Composable
private fun Choice(options: List<String>, selected: Int, tag: String, compact: Boolean = false, onSelect: (Int) -> Unit) {
    Row(Modifier.padding(vertical = 3.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, Dim, RoundedCornerShape(8.dp))) {
        options.forEachIndexed { i, o ->
            Text(o, color = if (i == selected) th.onOn else th.text, fontSize = if (compact) 12.sp else 13.sp,
                textAlign = TextAlign.Center, maxLines = 1,
                modifier = Modifier.background(if (i == selected) Yellow else Color.Transparent)
                    .clickable { onSelect(i) }.padding(horizontal = if (compact) 6.dp else 10.dp, vertical = 5.dp).testTag("$tag-$i"))
        }
    }
}

@Composable
private fun ShutterRow(ui: CameraUiState, c: CameraController, onReview: (android.net.Uri) -> Unit, presetsOpen: Boolean,
                       onPresets: (Boolean) -> Unit, onSetups: () -> Unit) {
    val s = ui.settings
    Row(Modifier.fillMaxWidth().height(92.dp).padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
            if (s.fullScreen) {
                FullScreenIcon(enter = false, modifier = Modifier.clickable { c.updateSettings { it.copy(fullScreen = false) } }
                    .padding(8.dp).testTag("leave-fullscreen"))
                LoupeIcon(s.loupe, "loupe-fs") { c.updateSettings { it.copy(loupe = !it.loupe) } }
            } else {
                // Mounting mode (Design/Mounting-Mode.md): one tap turns the shutter off while the phone goes on the scope.
                MountingButton { c.setMounting(true, "camera phone") }
                if (ui.afLocked || ui.aeLocked) {
                    Text(stringResource(R.string.unlock), color = th.action, fontSize = 14.sp,
                        modifier = Modifier.clickable { c.unlockTap("screen") }.padding(8.dp).testTag("unlock"))
                }
            }
        }
        val busy = ui.capturing || ui.countdown != null || ui.waitingSteady || ui.progress != null
        // Hold: the preset list (Design/Press-And-Hold.md). pressAndHold takes the rest of the press once it fires, so
        // the shutter's click never follows it: the hold takes no photo.
        Box { Box(Modifier.size(72.dp).clip(CircleShape).border(4.dp, th.text, CircleShape)
            .pressAndHold(stringResource(R.string.hold_action_presets), enabled = ui.ready && ui.countdown == null && !ui.waitingSteady,
                accessibilityAction = { c.logPresets("shown", null, "screen talkback"); onPresets(true) }) {
                c.logPresets("shown", null, "screen")
                onPresets(true)
            }
            .clickable(enabled = ui.ready) { if (ui.countdown != null || ui.waitingSteady) c.cancelTimer() else c.shutter("button") }
            .testTag("shutter"), contentAlignment = Alignment.Center) {
            when {
                ui.recordingSince != null || ui.repeatStatus != null || ui.astroRunning -> Box(Modifier.size(30.dp).clip(RoundedCornerShape(6.dp)).background(th.error).testTag("shutter-recording"))
                s.shootMode == ShootMode.VIDEO -> Box(Modifier.size(58.dp).clip(CircleShape).background(if (ui.ready) th.error else Dim))
                else -> Box(Modifier.size(58.dp).clip(CircleShape).background(if (busy) th.error else if (ui.ready) th.text else Dim))
            }
            if (ui.waitingSteady) Text("✋", fontSize = 26.sp)
            ui.progress?.let { Text(it, color = th.onError, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1,
                modifier = Modifier.testTag("shot-progress")) }
            // Photos still being adjusted and saved (the shutter is already free for the next one).
            if (ui.pendingSaves > 0) {
                Text("${ui.pendingSaves}", color = th.onOn, fontSize = 11.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.TopEnd).background(Yellow, CircleShape).padding(horizontal = 5.dp)
                        .testTag("pending-saves"))
            }
        }
        PresetMenu(c, presetsOpen, onClose = { chosen -> onPresets(false); if (!chosen) c.logPresets("closed", null, "screen") }, onSetups) }
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
            if (!s.fullScreen) {
                Text(when (s.timerSeconds) {
                    0 -> stringResource(R.string.timer_off)
                    CameraSettings.STEADY -> "✋ " + stringResource(R.string.steady)
                    else -> stringResource(R.string.timer_seconds, s.timerSeconds)
                }, color = Dim, fontSize = 12.sp, maxLines = 2, textAlign = TextAlign.End, modifier = Modifier.weight(1f, fill = false))
            }
            // The quick preview (QuickPreview.kt) shows the newest shot before it is saved, then its saved thumbnail.
            if (ui.lastPhoto != null || ui.quickPreview != null) {
                LastPhotoThumb(ui.lastPhoto, ui, c) { ui.lastPhoto?.let(onReview) }
            }
        }
    }
}

/**
 * The shutter hold's preset list (QuickSettings.presets): pinned (📌), then ready-made (★), then recent (🕘), the one in
 * use ticked, All settings… at the foot. A tap loads it as the quick choice does (loadConfig: same message and night
 * note); a tap outside closes it ([onClose] with false).
 */
@Composable
private fun PresetMenu(c: CameraController, expanded: Boolean, onClose: (chosen: Boolean) -> Unit, onSetups: () -> Unit) {
    val setups by c.setups.collectAsStateWithLifecycle()
    val mode = c.state.collectAsStateWithLifecycle().value.settings.cameraMode
    // The current mode's presets, pinned first (E23); the title names the mode.
    val presets = setups.presetList(mode)
    val label = ReadyMade.label(androidx.compose.ui.platform.LocalContext.current)
    @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
    DropdownMenu(expanded = expanded, onDismissRequest = { onClose(false) },
        modifier = Modifier.widthIn(max = 280.dp).semantics { testTagsAsResourceId = true }.testTag("presets-menu")) {
        // J4: and the current mount, whose presets come first.
        Text(stringResource(R.string.presets_title_mode, stringResource(if (mode == CameraMode.SCOPE) R.string.mode_scope else R.string.mode_no_scope)) +
            " · " + mountName(setups.currentMount(mode)),
            color = th.dim, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1,
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp).semantics { heading() }.testTag("presets-title"))
        if (presets.isEmpty()) Text(stringResource(R.string.presets_none), color = th.dim, fontSize = 13.sp,
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp).testTag("presets-none"))
        presets.forEachIndexed { i, p ->
            val mark = when (p.source) {
                QuickSettings.PresetSource.PINNED -> "📌"
                QuickSettings.PresetSource.READY_MADE -> "★"
                QuickSettings.PresetSource.RECENT -> "🕘"
            }
            val why = stringResource(when (p.source) {
                QuickSettings.PresetSource.PINNED -> R.string.presets_pinned
                QuickSettings.PresetSource.READY_MADE -> R.string.presets_ready_made
                QuickSettings.PresetSource.RECENT -> R.string.presets_recent
            })
            val inUse = if (p.name == setups.configInUse) "  ✓" else ""
            DropdownMenuItem(text = { Text("$mark  ${setups.shownName(p.name, label)}$inUse", maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis) },
                modifier = Modifier.semantics { stateDescription = why }.testTag("presets-$i"),
                onClick = {
                    c.logPresets("chosen", i, "screen")
                    onClose(true)
                    c.loadConfig(p.name)
                })
        }
        androidx.compose.material3.HorizontalDivider()
        DropdownMenuItem(text = { Text(stringResource(R.string.quick_all)) }, modifier = Modifier.testTag("presets-all"),
            onClick = {
                DiagnosticsLog.info(Hold.PRESETS.event, mapOf("result" to "all settings", "source" to "screen"))
                onClose(true)
                onSetups()
            })
    }
}

@Composable
private fun LastPhotoThumb(uri: android.net.Uri?, ui: CameraUiState, c: CameraController, onClick: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var saved by remember(uri) { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
    var holdMenu by remember { mutableStateOf(false) }
    LaunchedEffect(uri) {
        if (uri == null) return@LaunchedEffect
        saved = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            runCatching { ReviewLoader.fit(context, uri, 160)?.asImageBitmap() }.getOrNull()
        }
    }
    val quick = ui.quickPreview
    val quickImage = remember(quick) { quick?.asImageBitmap() }
    val thumb = if (QuickPreview.shows(quick != null, ui.quickPreviewSeq, ui.lastPhotoSeq, saved != null)) quickImage else saved
    Box {
        // Hold: Delete / Flag / Reject / Share for this photo (the same as Review → photo → its actions).
        Box(Modifier.padding(start = 8.dp).size(48.dp).turnsWithHold().clip(RoundedCornerShape(6.dp)).border(1.5.dp, th.text, RoundedCornerShape(6.dp))
            .background(th.panel2)
            .pressAndHold(stringResource(R.string.hold_action_menu)) {
                DiagnosticsLog.info(Hold.THUMBNAIL.event, mapOf("action" to "menu", "source" to "screen"))
                holdMenu = true
            }
            .clickable(onClick = onClick).testTag("last-photo")) {
            thumb?.let { androidx.compose.foundation.Image(it, stringResource(R.string.last_photo),
                contentScale = androidx.compose.ui.layout.ContentScale.Crop, modifier = Modifier.fillMaxSize()) }
        }
        // The hold menu acts on a saved photo only (none yet while only the quick preview shows).
        if (uri != null) LastPhotoHoldMenu(c, uri, holdMenu) { holdMenu = false }
    }
}

/** A Flip picture choice's short name, beside the ⋯ menu row's arrow, in the phone's language. */
@Composable
internal fun flipShortName(mode: FlipMode): String = stringResource(when (mode) {
    FlipMode.OFF -> R.string.off
    FlipMode.MIRROR -> R.string.flip_short_mirror
    FlipMode.UPSIDE_DOWN -> R.string.flip_short_upside_down
    FlipMode.TURNED_ROUND -> R.string.flip_short_turned_round
})

/** The flip choice's full name (the Flip picture page's rows). */
@Composable
internal fun flipName(mode: FlipMode): String = stringResource(when (mode) {
    FlipMode.OFF -> R.string.off
    FlipMode.MIRROR -> R.string.flip_mirror
    FlipMode.UPSIDE_DOWN -> R.string.flip_upside_down
    FlipMode.TURNED_ROUND -> R.string.flip_turned_round
})

/** The eyepiece hint's text for a flip-aware hint (FlipMode.hint): the side shown and the turn on the real image. */
internal fun ringHintRes(h: FlipMode.Hint): Int = when (h.black) {
    FlipMode.Black.LEFT -> if (h.clockwise == true) R.string.ring_black_left_cw else R.string.ring_right
    FlipMode.Black.RIGHT -> if (h.clockwise == false) R.string.ring_black_right_acw else R.string.ring_left
    FlipMode.Black.TOP -> R.string.ring_low
    FlipMode.Black.BOTTOM -> R.string.ring_high
}

/**
 * Where the camera screen's banner ("Photo saved", errors) sits from the picture's top: 30 dp, or below the top-left
 * badge column when that reaches further (build 13 leftovers: centred at 30 dp it covered ARMED when a trigger photo was
 * saved, AND-STATE-TRIGGER-SAVED). Checked by BannerPlaceTest.
 */
object BannerPlace {
    const val TOP_DP = 30f
    /** The badge column's own padding from the picture's top, and the gap left under it. */
    const val COLUMN_PAD_DP = 8f
    const val GAP_DP = 4f

    /** The banner's top when the badge column (inside its padding) is [columnDp] tall. */
    fun below(columnDp: Float): Float = COLUMN_PAD_DP + columnDp + GAP_DP
    fun top(columnDp: Float): Float = maxOf(TOP_DP, below(columnDp))
}
