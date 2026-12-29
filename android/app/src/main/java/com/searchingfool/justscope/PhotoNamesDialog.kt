// File: android/app/src/main/java/com/searchingfool/justscope/PhotoNamesDialog.kt
// Description: Screen pieces for the feat/photonaming ports, kept out of CameraScreen.kt so it only gains a few calls:
//              - PhotoNamesDialog (⋯ → Names and albums…): the session name and "Put photos in albums", with how the
//                next photo will be named and which album it goes to (the iPhone's "Names and albums" section of its
//                Save photos on sheet, fae9e10). The session is applied when the dialog closes.
//              - PowerSaverMenuRow, powerAutoValue, PowerModeChoiceRow (⋯ → Screen and power): "Field power saver"
//                on/off (for this session) and "Power saver setting" › Off / Automatic (default) / Always on (build 11,
//                the iPhone's FieldPowerModePicker; was "Auto power saver at" › Off, 10–50 %; a page of its own since
//                android-menu-groups, MenuGroups.kt).
//              - PowerSaverChip: shown on the picture while the saver is on, in place of the Bright chip (the iPhone
//                shows a leaf); a tap switches the saver off.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-menu-groups): the power saver rows are drawn one by one on ⋯ → Screen and power
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b11battery): Power saver setting Off / Automatic / Always on in place of the threshold page

package com.searchingfool.justscope

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import java.util.Date

@Composable
fun PhotoNamesDialog(onClose: () -> Unit) {
    val context = LocalContext.current
    val saved = remember { PhotoNaming.settings(context) }
    var session by remember { mutableStateOf(saved.sessionName) }
    var albums by remember { mutableStateOf(saved.useAlbums) }
    LaunchedEffect(Unit) { DiagnosticsLog.info("photo_names.opened", mapOf("summary" to saved.summary)) }
    val close = {
        PhotoNaming.save(context, NameSettings(session, albums), "phone")
        onClose()
    }
    Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
        Column(Modifier.padding(16.dp).fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(th.panel)
            .semantics { testTagsAsResourceId = true }.verticalScroll(rememberScrollState()).padding(16.dp).testTag("names-dialog")) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.names_title), color = th.text, fontSize = 16.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f))
                Text(stringResource(R.string.done), color = th.action, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp)).clickable(onClick = close).padding(8.dp).testTag("names-done"))
            }
            OutlinedTextField(session, { session = it }, Modifier.fillMaxWidth().padding(top = 8.dp).testTag("names-session"),
                placeholder = { Text(stringResource(R.string.names_session_hint)) }, singleLine = true,
                colors = OutlinedTextFieldDefaults.colors(focusedTextColor = th.text, unfocusedTextColor = th.text,
                    cursorColor = th.action, focusedBorderColor = th.action))
            Row(Modifier.fillMaxWidth().padding(top = 8.dp).clickable { albums = !albums }, verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.names_use_albums), color = th.text, fontSize = 14.sp, modifier = Modifier.weight(1f))
                Switch(albums, { albums = it }, Modifier.testTag("names-albums"))
            }
            val example = PhotoNamePattern.name(Date(), session, null, 1)
            Text(stringResource(R.string.names_footer, example, PhotoNamePattern.album(session, albums)), color = th.dim,
                fontSize = 12.sp, modifier = Modifier.padding(top = 8.dp).testTag("names-example"))
        }
    }
}

/** ⋯ → Screen and power → Field power saver (the iPhone's toggle). [close] closes the menu. */
@Composable
fun PowerSaverMenuRow(c: CameraController, close: () -> Unit) {
    val saver by c.powerSaver.state.collectAsStateWithLifecycle()
    DropdownMenuItem(text = {
            androidx.compose.foundation.layout.Column {
                Text((if (saver.on) "✓  " else "     ") + stringResource(R.string.power_saver))
                // Battery package: Android's own Battery saver switched it on; say so, so it is not a mystery.
                if (saver.systemSaver && saver.on) Text("     " + stringResource(R.string.power_saver_system_note), color = th.dim,
                    fontSize = 12.sp, modifier = Modifier.testTag("menu-power-saver-system"))
            }
        },
        modifier = Modifier.testTag("menu-power-saver"),
        onClick = { close(); c.powerSaver.setOn(!saver.on, "menu") })
}

/** A Field power saver setting's name: "Off", "Automatic (50 % or less)", "Always on". */
@Composable
fun powerModeName(mode: FieldPowerMode, threshold: Int): String = when (mode) {
    FieldPowerMode.OFF -> stringResource(R.string.off)
    FieldPowerMode.AUTOMATIC -> stringResource(R.string.power_mode_automatic, threshold)
    FieldPowerMode.ALWAYS_ON -> stringResource(R.string.power_mode_on)
}

/** The value beside "Power saver setting ›" (the row that opens the setting's page): "Off", "Auto" or "On" (short, 320 dp). */
@Composable
fun powerAutoValue(c: CameraController): String {
    val saver by c.powerSaver.state.collectAsStateWithLifecycle()
    return when (saver.mode) {
        FieldPowerMode.OFF -> stringResource(R.string.off)
        FieldPowerMode.AUTOMATIC -> stringResource(R.string.power_mode_auto_short)
        FieldPowerMode.ALWAYS_ON -> stringResource(R.string.power_mode_on_short)
    }
}

/** One choice on the Power saver setting page (Off / Automatic / Always on, build 11). [close] closes the menu. */
@Composable
fun PowerModeChoiceRow(c: CameraController, mode: FieldPowerMode, close: () -> Unit) {
    val saver by c.powerSaver.state.collectAsStateWithLifecycle()
    DropdownMenuItem(text = { Text((if (saver.mode == mode) "✓  " else "     ") + powerModeName(mode, saver.threshold)) },
        modifier = Modifier.testTag(MenuGroups.powerModeTag(mode)),
        onClick = { close(); c.powerSaver.setMode(mode, "menu") })
}

/** On the picture while the saver is on (where the Bright chip would be); a tap switches it off. */
@Composable
fun PowerSaverChip(c: CameraController) {
    Text("● " + stringResource(R.string.power_chip), color = th.onOn, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1,
        modifier = Modifier.padding(top = 4.dp).background(th.on, RoundedCornerShape(10.dp))
            .clickable { c.powerSaver.setOn(false, "chip") }.padding(horizontal = 8.dp, vertical = 3.dp).testTag("power-saver-chip"))
}
