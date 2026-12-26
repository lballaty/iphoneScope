// File: android/app/src/main/java/com/searchingfool/justscope/AppearanceScreen.kt
// Description: ⋯ → Appearance (Design/Themes.md): the list of themes (ready-made first, then up to five of the user's
//              own), tap to use (immediate); New theme copies the theme in use; Change / Duplicate / Delete (with
//              confirmation, never the one in use). The editor: name, text size (100/115/130 %), each role's colour (a
//              colour picker with hue, saturation and brightness, suggested swatches and the #RRGGBB code), a live
//              preview of a control panel and a menu in the edited theme, and the readability of every pair; Save is
//              refused below 4.5:1, naming the pair ("Action on panel 3.1:1 – needs 4.5"). The same rules as the
//              iPhone's AppearanceView.swift; the rules themselves are Themes.kt.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, languages-de-pt): decimal comma for German and Portuguese

package com.searchingfool.justscope

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId

/** A dialog is its own window: its test tags are exposed to adb/uiautomator only with this (as SetupsScreen's). */
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
private val appearanceDialogTags = Modifier.semantics { testTagsAsResourceId = true }

/** A ready-made theme's name in the app's language; the user's own as they named it. */
@Composable
fun themeLabel(t: ThemeDefinition): String = when (t.id) {
    ThemeCatalog.STANDARD -> stringResource(R.string.theme_standard)
    ThemeCatalog.HIGH_CONTRAST -> stringResource(R.string.theme_high_contrast)
    ThemeCatalog.DAYLIGHT -> stringResource(R.string.theme_daylight)
    ThemeCatalog.NIGHT -> stringResource(R.string.theme_night)
    else -> t.name
}

@Composable
private fun roleLabel(r: ThemeRole): String = stringResource(when (r) {
    ThemeRole.BACKGROUND -> R.string.theme_role_background
    ThemeRole.PANEL -> R.string.theme_role_panel
    ThemeRole.TEXT -> R.string.theme_role_text
    ThemeRole.DIM_TEXT -> R.string.theme_role_dim
    ThemeRole.ACTION -> R.string.theme_role_action
    ThemeRole.ON -> R.string.theme_role_on
    ThemeRole.WARNING -> R.string.theme_role_warning
    ThemeRole.ERROR -> R.string.theme_role_error
})

@Composable
fun pairLabel(p: ThemeGuard.Pair): String = stringResource(when (p) {
    ThemeGuard.Pair.TEXT_ON_BACKGROUND -> R.string.theme_pair_text_background
    ThemeGuard.Pair.TEXT_ON_PANEL -> R.string.theme_pair_text_panel
    ThemeGuard.Pair.DIM_TEXT_ON_BACKGROUND -> R.string.theme_pair_dim_background
    ThemeGuard.Pair.DIM_TEXT_ON_PANEL -> R.string.theme_pair_dim_panel
    ThemeGuard.Pair.ACTION_ON_BACKGROUND -> R.string.theme_pair_action_background
    ThemeGuard.Pair.ACTION_ON_PANEL -> R.string.theme_pair_action_panel
    ThemeGuard.Pair.ON_ON_PANEL -> R.string.theme_pair_on_panel
    ThemeGuard.Pair.WARNING_ON_BACKGROUND -> R.string.theme_pair_warning_background
    ThemeGuard.Pair.WARNING_ON_PANEL -> R.string.theme_pair_warning_panel
    ThemeGuard.Pair.ERROR_ON_BACKGROUND -> R.string.theme_pair_error_background
    ThemeGuard.Pair.ERROR_ON_PANEL -> R.string.theme_pair_error_panel
})

/** "Action on panel 3.1:1 – needs 4.5" in the app's language (the ratio with the language's decimal mark). */
@Composable
fun refusalLine(f: ThemeGuard.Result): String {
    val decimal = if (androidx.compose.ui.platform.LocalConfiguration.current.locales[0].language in setOf("cs", "de", "pt")) "," else "."
    return stringResource(R.string.theme_refused, pairLabel(f.pair), "%.1f".format(java.util.Locale.US, f.ratio).replace(".", decimal))
}

@Composable
fun AppearanceScreen(c: CameraController, onClose: () -> Unit) {
    val lib by c.themes.collectAsStateWithLifecycle()
    val ui by c.state.collectAsStateWithLifecycle()
    val inUse = lib.inUse(ui.settings.nightMode, ui.settings.themeId)
    var editing by remember { mutableStateOf<ThemeDefinition?>(null) }
    var deleting by remember { mutableStateOf<ThemeDefinition?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    val tooMany = stringResource(R.string.theme_too_many)
    val inUseMsg = stringResource(R.string.theme_delete_in_use)
    val copyName = stringResource(R.string.theme_copy_name, themeLabel(inUse))
    val context = androidx.compose.ui.platform.LocalContext.current
    BackHandler(enabled = editing == null, onBack = onClose)

    editing?.let { t -> ThemeEditor(c, t, onDone = { saved -> editing = null; saved?.let { message = it } }); return }

    Column(Modifier.fillMaxSize().background(th.background).systemBarsPadding().testTag("appearance-screen")) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.appearance_title), color = th.text, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            Text(stringResource(R.string.done), color = th.action, fontSize = 15.sp,
                modifier = Modifier.clickable(onClick = onClose).padding(8.dp).testTag("appearance-done"))
        }
        Column(Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 12.dp)) {
            message?.let { Text(it, color = th.text, fontSize = 14.sp, modifier = Modifier.padding(vertical = 6.dp).testTag("appearance-message")) }
            Section(stringResource(R.string.appearance_ready_made))
            ThemeCatalog.readyMade.forEach { t ->
                ThemeRow(t, t.id == inUse.id, onUse = { message = null; c.chooseTheme(t.id, "appearance") })
            }
            Section(stringResource(R.string.appearance_own))
            if (lib.custom.isEmpty()) Text(stringResource(R.string.appearance_none_own), color = th.dim, fontSize = 13.sp,
                modifier = Modifier.padding(vertical = 4.dp))
            lib.custom.forEachIndexed { i, t ->
                ThemeRow(t, t.id == inUse.id, onUse = { message = null; c.chooseTheme(t.id, "appearance") }, tag = "theme-custom-$i",
                    onChange = { editing = t },
                    onDuplicate = {
                        val copy = lib.newTheme(t, context.getString(R.string.theme_copy_name, t.name), "custom-${System.currentTimeMillis()}")
                        if (copy == null) message = tooMany else editing = copy
                    },
                    onDelete = { if (t.id == inUse.id || t.id == ui.settings.themeId) message = inUseMsg else deleting = t })
            }
            Spacer(Modifier.height(8.dp))
            ActionButton(stringResource(R.string.theme_new), "theme-new") {
                val t = lib.newTheme(inUse, copyName, "custom-${System.currentTimeMillis()}")
                if (t == null) message = tooMany else editing = t
            }
            Text(stringResource(R.string.appearance_hold_tip), color = th.dim, fontSize = 13.sp, modifier = Modifier.padding(vertical = 10.dp))
        }
    }
    deleting?.let { t ->
        AlertDialog(onDismissRequest = { deleting = null }, modifier = appearanceDialogTags,
            title = { Text(stringResource(R.string.theme_delete_title, t.name)) },
            confirmButton = {
                TextButton(onClick = {
                    if (c.deleteTheme(t.id, "appearance") != null) message = inUseMsg
                    deleting = null
                }, modifier = Modifier.testTag("theme-delete-confirm")) { Text(stringResource(R.string.delete).trimEnd('…'), color = th.error) }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text(stringResource(R.string.cancel)) } })
    }
}

@Composable
private fun Section(title: String) {
    Text(title, color = th.dim, fontSize = 13.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 12.dp, bottom = 4.dp))
}

@Composable
private fun ActionButton(label: String, tag: String, enabled: Boolean = true, onClick: () -> Unit) {
    Box(Modifier.background(if (enabled) th.action else th.panel2, RoundedCornerShape(8.dp))
        .clickable(enabled = enabled, onClick = onClick).padding(horizontal = 14.dp, vertical = 10.dp).testTag(tag)) {
        Text(label, color = if (enabled) th.onAction else th.dim, fontSize = 15.sp, fontWeight = FontWeight.Bold)
    }
}

/** Five small squares showing a theme's background, panel, text, action and "on" colours. */
@Composable
private fun Swatches(t: ThemeDefinition) {
    Row(Modifier.border(1.dp, th.line, RoundedCornerShape(4.dp)).padding(2.dp)) {
        listOf(ThemeRole.BACKGROUND, ThemeRole.PANEL, ThemeRole.TEXT, ThemeRole.ACTION, ThemeRole.ON).forEach { r ->
            Box(Modifier.size(14.dp).background(t.roles[r].compose))
        }
    }
}

@Composable
private fun ThemeRow(t: ThemeDefinition, used: Boolean, onUse: () -> Unit, tag: String = "theme-${t.id}",
                     onChange: (() -> Unit)? = null, onDuplicate: (() -> Unit)? = null, onDelete: (() -> Unit)? = null) {
    Column(Modifier.fillMaxWidth().padding(vertical = 3.dp)
        .background(th.panel, RoundedCornerShape(8.dp))
        .let { m -> if (used) m.border(2.dp, th.on, RoundedCornerShape(8.dp)) else th.panelBorder?.let { m.border(it, RoundedCornerShape(8.dp)) } ?: m }
        .clickable(onClick = onUse).padding(horizontal = 10.dp, vertical = 8.dp).testTag(tag)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Swatches(t)
            Spacer(Modifier.width(10.dp))
            Text(themeLabel(t), color = th.text, fontSize = 15.sp, modifier = Modifier.weight(1f))
            if (used) Text("✓ " + stringResource(R.string.appearance_in_use), color = th.on, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.testTag("$tag-in-use"))
        }
        if (onChange != null) {
            @OptIn(ExperimentalLayoutApi::class)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Text(stringResource(R.string.theme_change), color = th.action, fontSize = 14.sp,
                    modifier = Modifier.clickable(onClick = onChange).padding(vertical = 6.dp).testTag("$tag-change"))
                Text(stringResource(R.string.theme_duplicate), color = th.action, fontSize = 14.sp,
                    modifier = Modifier.clickable(onClick = onDuplicate ?: {}).padding(vertical = 6.dp).testTag("$tag-duplicate"))
                Text(stringResource(R.string.delete), color = th.error, fontSize = 14.sp,
                    modifier = Modifier.clickable(onClick = onDelete ?: {}).padding(vertical = 6.dp).testTag("$tag-delete"))
            }
        }
    }
}

/** The editor. [onDone] gets the "saved" message, or null when cancelled. */
@Composable
private fun ThemeEditor(c: CameraController, start: ThemeDefinition, onDone: (String?) -> Unit) {
    var t by remember { mutableStateOf(start) }
    var picking by remember { mutableStateOf<ThemeRole?>(null) }
    var refusal by remember { mutableStateOf<List<String>>(emptyList()) }
    // The refusal is shown at the top of the editor; Save is usually pressed while scrolled down to the colours, so
    // the editor scrolls up to it (it was off screen: Save seemed to do nothing; emulator run 2026-12-25, 320 dp).
    val editorScroll = rememberScrollState()
    androidx.compose.runtime.LaunchedEffect(refusal) { if (refusal.isNotEmpty()) editorScroll.animateScrollTo(0) }
    val emptyName = stringResource(R.string.theme_name_empty)
    val savedMsg = stringResource(R.string.theme_saved, t.name)
    val tooMany = stringResource(R.string.theme_too_many)
    val failures = ThemeGuard.failures(t.roles)
    val failLines = failures.map { refusalLine(it) }
    BackHandler { if (picking != null) picking = null else onDone(null) }

    Column(Modifier.fillMaxSize().background(th.background).systemBarsPadding().testTag("theme-editor")) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.cancel), color = th.action, fontSize = 15.sp,
                modifier = Modifier.clickable { onDone(null) }.padding(8.dp).testTag("theme-cancel"))
            Text(stringResource(R.string.theme_edit_title), color = th.text, fontSize = 16.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            Text(stringResource(R.string.save), color = th.action, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.clickable {
                    when (val p = c.saveTheme(t, "appearance")) {
                        null -> onDone(savedMsg)
                        is ThemeLibrary.Problem.Unreadable -> refusal = failLines
                        is ThemeLibrary.Problem.EmptyName -> refusal = listOf(emptyName)
                        is ThemeLibrary.Problem.TooMany -> refusal = listOf(tooMany)
                        else -> refusal = listOf(p.toString())
                    }
                }.padding(8.dp).testTag("theme-save"))
        }
        Column(Modifier.fillMaxWidth().weight(1f).verticalScroll(editorScroll).padding(horizontal = 12.dp)) {
            if (refusal.isNotEmpty()) Column(Modifier.fillMaxWidth().border(1.5.dp, th.error, RoundedCornerShape(8.dp)).padding(8.dp)
                .testTag("theme-refusal")) {
                refusal.forEach { Text(it, color = th.error, fontSize = 14.sp, fontWeight = FontWeight.Bold) }
            }
            OutlinedTextField(t.name, { t = t.copy(name = it.take(40)); refusal = emptyList() }, singleLine = true,
                label = { Text(stringResource(R.string.theme_name)) },
                modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp).testTag("theme-name"))
            Text(stringResource(R.string.theme_text_size), color = th.dim, fontSize = 13.sp)
            Row(Modifier.padding(vertical = 4.dp)) {
                ThemeDefinition.TEXT_SIZES.forEach { size ->
                    val on = t.textSize == size
                    Box(Modifier.padding(end = 6.dp).background(if (on) th.on else th.panel2, RoundedCornerShape(6.dp))
                        .clickable { t = t.copy(textSize = size) }.padding(horizontal = 14.dp, vertical = 8.dp).testTag("theme-size-$size")) {
                        Text("$size %", color = if (on) th.onOn else th.text, fontSize = 14.sp)
                    }
                }
            }
            Text(stringResource(R.string.theme_preview), color = th.dim, fontSize = 13.sp, modifier = Modifier.padding(top = 8.dp))
            ThemePreview(t)
            Text(stringResource(R.string.theme_readability), color = th.dim, fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp))
            ThemeGuard.results(t.roles).forEach { r ->
                Row(Modifier.fillMaxWidth().padding(vertical = 2.dp).testTag("theme-pair-${r.pair.name}")) {
                    Text((if (r.passes) "✓ " else "✗ ") + pairLabel(r.pair), color = if (r.passes) th.text else th.error, fontSize = 14.sp,
                        modifier = Modifier.weight(1f))
                    Text("%.1f:1".format(java.util.Locale.US, r.ratio), color = if (r.passes) th.text else th.error, fontSize = 14.sp,
                        fontWeight = if (r.passes) FontWeight.Normal else FontWeight.Bold)
                }
            }
            Text(stringResource(R.string.theme_colours), color = th.dim, fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp))
            ThemeRole.entries.forEach { role ->
                Row(Modifier.fillMaxWidth().clickable { picking = role }.padding(vertical = 6.dp).testTag("theme-role-${role.key}"),
                    verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(28.dp).background(t.roles[role].compose, RoundedCornerShape(6.dp)).border(1.dp, th.line, RoundedCornerShape(6.dp)))
                    Spacer(Modifier.width(10.dp))
                    Text(roleLabel(role), color = th.text, fontSize = 15.sp, modifier = Modifier.weight(1f))
                    Text(t.roles[role].hex, color = th.dim, fontSize = 13.sp)
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
    picking?.let { role ->
        ColourPicker(roleLabel(role), t.roles[role], onPick = { t = t.copy(roles = t.roles.with(role, it)); refusal = emptyList() },
            onClose = { picking = null })
    }
}

/** A control panel and a menu drawn in the edited theme (its colours; the text size stays the screen's). */
@Composable
private fun ThemePreview(t: ThemeDefinition) {
    CompositionLocalProvider(LocalPalette provides ScopePalette(t)) {
        Column(Modifier.fillMaxWidth().padding(vertical = 4.dp).background(th.background, RoundedCornerShape(8.dp)).padding(8.dp)
            .testTag("theme-preview")) {
            Column(Modifier.fillMaxWidth().background(th.panel, RoundedCornerShape(8.dp))
                .let { m -> th.panelBorder?.let { m.border(it, RoundedCornerShape(8.dp)) } ?: m }.padding(8.dp)) {
                Text(stringResource(R.string.theme_preview_text), color = th.text, fontSize = 15.sp,
                    fontWeight = if (t.bold) FontWeight.Bold else FontWeight.Normal)
                Text(stringResource(R.string.theme_preview_dim), color = th.dim, fontSize = 13.sp)
                Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.background(th.action, RoundedCornerShape(6.dp)).padding(horizontal = 10.dp, vertical = 6.dp)) {
                        Text(stringResource(R.string.theme_preview_button), color = th.onAction, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                    }
                    Spacer(Modifier.width(8.dp))
                    Box(Modifier.background(th.on, RoundedCornerShape(6.dp)).padding(horizontal = 10.dp, vertical = 6.dp)) {
                        Text(stringResource(R.string.theme_preview_on), color = th.onOn, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                    }
                }
                Row(Modifier.padding(top = 6.dp)) {
                    Text(stringResource(R.string.theme_preview_warning), color = th.warning, fontSize = 13.sp)
                    Spacer(Modifier.width(10.dp))
                    Text(stringResource(R.string.theme_preview_error), color = th.error, fontSize = 13.sp)
                }
            }
            Column(Modifier.padding(top = 6.dp).background(th.panel, RoundedCornerShape(6.dp))
                .let { m -> th.panelBorder?.let { m.border(it, RoundedCornerShape(6.dp)) } ?: m }.padding(horizontal = 10.dp, vertical = 4.dp)) {
                Text("✓  " + stringResource(R.string.menu_grid), color = th.text, fontSize = 14.sp, modifier = Modifier.padding(vertical = 3.dp))
                Text("     " + stringResource(R.string.theme_preview_menu), color = th.action, fontSize = 14.sp, modifier = Modifier.padding(vertical = 3.dp))
            }
        }
    }
}

/** Hue, saturation and brightness, the suggested swatches and the #RRGGBB code. */
@Composable
private fun ColourPicker(title: String, start: ThemeColor, onPick: (ThemeColor) -> Unit, onClose: () -> Unit) {
    val hsv0 = remember { start.toHsv() }
    var h by remember { mutableStateOf(hsv0[0]) }
    var s by remember { mutableStateOf(hsv0[1]) }
    var v by remember { mutableStateOf(hsv0[2]) }
    var hex by remember { mutableStateOf(start.hex) }
    fun set(c: ThemeColor) { val x = c.toHsv(); h = x[0]; s = x[1]; v = x[2]; hex = c.hex; onPick(c) }
    fun fromSliders() { val c = ThemeColor.fromHsv(h, s, v); hex = c.hex; onPick(c) }
    AlertDialog(onDismissRequest = onClose, modifier = appearanceDialogTags,
        title = { Text(stringResource(R.string.colour_pick_title, title)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()).testTag("colour-picker")) {
                Box(Modifier.fillMaxWidth().height(36.dp).background(ThemeColor.fromHsv(h, s, v).compose, RoundedCornerShape(6.dp))
                    .border(1.dp, th.line, RoundedCornerShape(6.dp)))
                Text(stringResource(R.string.colour_hue), color = th.dim, fontSize = 13.sp, modifier = Modifier.padding(top = 6.dp))
                // The hue spectrum: the real colours of each hue (built from hue values, not fixed colours).
                Box(Modifier.fillMaxWidth().height(10.dp).background(
                    Brush.horizontalGradient((0..6).map { Color.hsv(it * 60f % 360f, 1f, 1f) }), RoundedCornerShape(5.dp)))
                Slider(h, { h = it; fromSliders() }, valueRange = 0f..359f, modifier = Modifier.testTag("colour-hue"))
                Text(stringResource(R.string.colour_saturation), color = th.dim, fontSize = 13.sp)
                Slider(s, { s = it; fromSliders() }, valueRange = 0f..1f, modifier = Modifier.testTag("colour-saturation"))
                Text(stringResource(R.string.colour_brightness), color = th.dim, fontSize = 13.sp)
                Slider(v, { v = it; fromSliders() }, valueRange = 0f..1f, modifier = Modifier.testTag("colour-brightness"))
                Text(stringResource(R.string.colour_suggested), color = th.dim, fontSize = 13.sp)
                @OptIn(ExperimentalLayoutApi::class)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.padding(vertical = 4.dp)) {
                    ThemeCatalog.SUGGESTED.forEach { sw ->
                        Box(Modifier.size(30.dp).background(sw.compose, RoundedCornerShape(6.dp)).border(1.dp, th.line, RoundedCornerShape(6.dp))
                            .clickable { set(sw) }.testTag("swatch-${sw.hex.drop(1)}"))
                    }
                }
                OutlinedTextField(hex, { text ->
                    hex = text.take(7)
                    ThemeColor.parse(text)?.let { c -> val x = c.toHsv(); h = x[0]; s = x[1]; v = x[2]; onPick(c) }
                }, singleLine = true, label = { Text(stringResource(R.string.colour_hex)) },
                    modifier = Modifier.fillMaxWidth().testTag("colour-hex"))
            }
        },
        confirmButton = { TextButton(onClick = onClose, modifier = Modifier.testTag("colour-done")) { Text(stringResource(R.string.done)) } })
}
