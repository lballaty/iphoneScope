// File: android/app/src/main/java/com/searchingfool/justscope/SetupsScreen.kt
// Description: The Setups sheet (opened from "Setups" in the top bar), as on the iPhone: In use (framing, its
//              details, configuration, and what changed since it was loaded), Framings (tap to use; Edit…, Delete…;
//              New framing…), Configurations (tap to load; Save current settings here…, Rename…, Delete…; Save
//              current settings as new…), Framing fields (rename the five details), and Record setup in photos.
//              One scrolling sheet; names are typed in small dialogs; replacing or deleting asks first.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle

private val SheetDim = Color(0xFF8E8E93)

/** Dialogs are separate windows: expose their test names too, for device tests. */
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
private val dialogTags = Modifier.semantics { testTagsAsResourceId = true }
private val Orange = Color(0xFFFF9F0A)

/** A field name shown in the phone's language when it is still one of the defaults. */
@Composable
fun fieldLabel(name: String): String = when (name) {
    "Scope" -> stringResource(R.string.field_scope)
    "Eyepiece" -> stringResource(R.string.field_eyepiece)
    "Magnification" -> stringResource(R.string.field_magnification)
    "Adapter" -> stringResource(R.string.field_adapter)
    "Notes" -> stringResource(R.string.field_notes)
    else -> name
}

/** Setting keys grouped into the names the user knows from the tabs. */
@Composable
fun changeLabels(keys: List<String>): String = keys.map { k ->
    when {
        k == "zoom" -> stringResource(R.string.zoom)
        k.startsWith("focus") -> stringResource(R.string.tab_focus)
        k in setOf("exposureMode", "evIndex", "iso", "exposureNs") -> stringResource(R.string.tab_exposure)
        k.startsWith("wb") -> stringResource(R.string.white_balance)
        k in setOf("haze", "detail", "contrast", "shadows", "highlights", "enhancedView") -> stringResource(R.string.picture)
        k in setOf("shootMode", "burstShots", "burstKeep", "raw", "videoStabilization") -> stringResource(R.string.mode)
        k == "timerSeconds" -> stringResource(R.string.timer)
        k.startsWith("repeat") -> stringResource(R.string.repeat)
        k == "trigger" || k == "armed" -> stringResource(R.string.trigger)
        k == "tapMode" -> stringResource(R.string.tap)
        k == "peaking" -> stringResource(R.string.peaking)
        k == "nightMode" -> stringResource(R.string.menu_night)
        else -> k
    }
}.distinct().joinToString(", ")

private sealed class SetupDialog {
    object NewConfig : SetupDialog()
    data class RenameConfig(val name: String) : SetupDialog()
    data class ConfirmSaveHere(val name: String) : SetupDialog()
    data class ConfirmDeleteConfig(val name: String) : SetupDialog()
    data class EditFraming(val framing: Framing?) : SetupDialog()
    data class ConfirmDeleteFraming(val name: String) : SetupDialog()
    data class RenameField(val index: Int) : SetupDialog()
}

@Composable
fun SetupsScreen(c: CameraController, onClose: () -> Unit) {
    val m by c.setups.collectAsStateWithLifecycle()
    val ui by c.state.collectAsStateWithLifecycle()
    val geoStatus by c.geo.status.collectAsStateWithLifecycle()
    val context = androidx.compose.ui.platform.LocalContext.current
    val askLocation = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestMultiplePermissions()) { result ->
        DiagnosticsLog.info("permission.location", result.mapKeys { it.key.substringAfterLast('.') })
        c.geo.markAsked()
        c.geo.refreshPermission()
    }
    var dialog by remember { mutableStateOf<SetupDialog?>(null) }
    val changes = remember(m, ui.settings) { c.setupChanges() }

    Column(Modifier.fillMaxSize().background(Color(0xFF111113)).systemBarsPadding().verticalScroll(rememberScrollState())
        .padding(14.dp).testTag("setups")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.setups), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            SheetButton(stringResource(R.string.done), "setups-done", onClose)
        }

        Section(stringResource(R.string.in_use))
        val framing = m.framings.firstOrNull { it.name == m.framingInUse }
        Text(framing?.name ?: stringResource(R.string.no_framing), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        framing?.let { f -> m.fieldNames.zip(f.details).filter { it.second.isNotBlank() }.forEach { (k, v) ->
            Text("${fieldLabel(k)}: $v", color = SheetDim, fontSize = 13.sp) } }
        val configName = m.configInUse
        when {
            configName == null -> Text(stringResource(R.string.no_configuration), color = SheetDim, fontSize = 13.sp)
            !m.configs.containsKey(configName) -> Text(stringResource(R.string.not_found, configName), color = Orange, fontSize = 13.sp)
            else -> Text("${stringResource(R.string.configuration)}: $configName", color = Color.White, fontSize = 13.sp)
        }
        if (!changes.isNullOrEmpty()) Text(stringResource(R.string.changed, changeLabels(changes)), color = Orange, fontSize = 13.sp,
            modifier = Modifier.testTag("setups-changed"))

        Section(stringResource(R.string.framings))
        m.framings.forEachIndexed { i, f ->
            Column(Modifier.padding(vertical = 3.dp)) {
                Column(Modifier.fillMaxWidth().clickable { c.useFraming(f.name) }.testTag("framing-$i")) {
                    Text((if (f.name == m.framingInUse) "● " else "") + f.name, color = Color.White, fontSize = 15.sp)
                    Text(if (m.configs.containsKey(f.config)) f.config else stringResource(R.string.not_found, f.config),
                        color = if (m.configs.containsKey(f.config)) SheetDim else Orange, fontSize = 12.sp)
                }
                Row {
                    SheetButton(stringResource(R.string.edit), "framing-edit-$i") { dialog = SetupDialog.EditFraming(f) }
                    SheetButton(stringResource(R.string.delete), "framing-delete-$i") { dialog = SetupDialog.ConfirmDeleteFraming(f.name) }
                }
            }
        }
        SheetButton(stringResource(R.string.new_framing), "framing-new") { dialog = SetupDialog.EditFraming(null) }

        Section(stringResource(R.string.configurations))
        m.configs.keys.forEachIndexed { i, name ->
            // Name on its own line (full width, tap to load), its actions below: fits 320 dp in every language.
            Column(Modifier.padding(vertical = 3.dp)) {
                Text((if (name == m.configInUse) "● " else "") + name, color = Color.White, fontSize = 15.sp,
                    modifier = Modifier.fillMaxWidth().clickable { c.loadConfig(name) }.padding(vertical = 4.dp).testTag("config-$i"))
                Row {
                    SheetButton(stringResource(R.string.save), "config-save-$i") { dialog = SetupDialog.ConfirmSaveHere(name) }
                    SheetButton(stringResource(R.string.rename), "config-rename-$i") { dialog = SetupDialog.RenameConfig(name) }
                    SheetButton(stringResource(R.string.delete), "config-delete-$i") { dialog = SetupDialog.ConfirmDeleteConfig(name) }
                }
            }
        }
        SheetButton(stringResource(R.string.save_as_new), "config-new") { dialog = SetupDialog.NewConfig }

        Section(stringResource(R.string.framing_fields))
        m.fieldNames.forEachIndexed { i, n ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(fieldLabel(n), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
                SheetButton(stringResource(R.string.rename), "field-rename-$i") { dialog = SetupDialog.RenameField(i) }
            }
        }

        Section(stringResource(R.string.photos_section))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.record_in_photos), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
            SheetButton(if (m.recordInPhotos) "✓" else "–", "record-in-photos") { c.setRecordInPhotos(!m.recordInPhotos) }
        }
        Text(stringResource(R.string.record_note), color = SheetDim, fontSize = 12.sp)

        // "Record location and direction" (off by default): turning it on asks for location once.
        Section(stringResource(R.string.location))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.record_location), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
            SheetButton(if (m.recordLocation) "✓" else "–", "record-location") {
                val on = !m.recordLocation
                c.setRecordLocation(on)
                if (on && !c.geo.hasFinePermission()) {
                    DiagnosticsLog.info("location.ask")
                    askLocation.launch(arrayOf(android.Manifest.permission.ACCESS_FINE_LOCATION, android.Manifest.permission.ACCESS_COARSE_LOCATION))
                }
            }
        }
        if (m.recordLocation) {
            val statusText = when (geoStatus) {
                GeoStatus.OFF -> null
                GeoStatus.WAITING_PERMISSION -> stringResource(R.string.loc_waiting_permission)
                GeoStatus.DENIED -> stringResource(R.string.loc_denied)
                GeoStatus.APPROXIMATE -> stringResource(R.string.loc_approximate)
                GeoStatus.WAITING_FIX -> stringResource(R.string.loc_waiting_fix)
                GeoStatus.RECORDING -> stringResource(R.string.loc_recording)
            }
            statusText?.let {
                Text(it, color = if (geoStatus == GeoStatus.RECORDING) Color(0xFF7CD67C) else Color(0xFFFFB74D), fontSize = 12.sp,
                    modifier = Modifier.testTag("location-status"))
            }
            if (geoStatus == GeoStatus.DENIED || geoStatus == GeoStatus.APPROXIMATE) {
                SheetButton(stringResource(R.string.open_settings), "location-settings") {
                    DiagnosticsLog.info("location.open_settings")
                    context.startActivity(android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.fromParts("package", context.packageName, null)).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
                }
            }
        }
        Text(stringResource(R.string.location_note), color = SheetDim, fontSize = 12.sp)
    }

    when (val d = dialog) {
        null -> {}
        is SetupDialog.NewConfig -> NameDialog(stringResource(R.string.save_as_new), "", onDismiss = { dialog = null }) { n ->
            c.saveConfigNew(n); dialog = null }
        is SetupDialog.RenameConfig -> NameDialog(stringResource(R.string.rename), d.name, onDismiss = { dialog = null }) { n ->
            c.renameConfig(d.name, n); dialog = null }
        is SetupDialog.ConfirmSaveHere -> Confirm(stringResource(R.string.save_here_confirm, d.name), { dialog = null }) {
            c.saveConfigHere(d.name); dialog = null }
        is SetupDialog.ConfirmDeleteConfig -> Confirm(stringResource(R.string.delete_confirm, d.name), { dialog = null }) {
            c.deleteConfig(d.name); dialog = null }
        is SetupDialog.ConfirmDeleteFraming -> Confirm(stringResource(R.string.delete_confirm, d.name), { dialog = null }) {
            c.deleteFraming(d.name); dialog = null }
        is SetupDialog.RenameField -> NameDialog(stringResource(R.string.rename), m.fieldNames[d.index], onDismiss = { dialog = null }) { n ->
            c.renameField(d.index, n); dialog = null }
        is SetupDialog.EditFraming -> FramingDialog(d.framing, m, onDismiss = { dialog = null }) { f ->
            c.saveFraming(d.framing?.name, f); dialog = null }
    }
}

@Composable
private fun Section(title: String) {
    Text(title, color = SheetDim, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 18.dp, bottom = 4.dp))
}

@Composable
private fun SheetButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = Color.White, fontSize = 13.sp,
        modifier = Modifier.padding(start = 6.dp, top = 2.dp, bottom = 2.dp).clip(RoundedCornerShape(8.dp))
            .border(1.dp, SheetDim, RoundedCornerShape(8.dp)).clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 5.dp).testTag(tag))
}

@Composable
private fun NameDialog(title: String, initial: String, onDismiss: () -> Unit = {}, onOk: (String) -> Unit) {
    var text by remember { mutableStateOf(initial) }
    AlertDialog(onDismissRequest = onDismiss, modifier = dialogTags,title = { Text(title) },
        text = { OutlinedTextField(text, { text = it }, label = { Text(stringResource(R.string.name)) }, singleLine = true,
            modifier = Modifier.testTag("name-field")) },
        confirmButton = { TextButton(onClick = { if (text.isNotBlank()) onOk(text.trim()) }, modifier = Modifier.testTag("name-ok")) {
            Text(stringResource(R.string.save)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } })
}

@Composable
private fun Confirm(text: String, onDismiss: () -> Unit, onOk: () -> Unit) {
    AlertDialog(onDismissRequest = onDismiss, modifier = dialogTags,text = { Text(text) },
        confirmButton = { TextButton(onClick = onOk, modifier = Modifier.testTag("confirm-ok")) { Text("OK") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } })
}

/** New or edited framing: name, the five details, and which configuration it uses. */
@Composable
private fun FramingDialog(f: Framing?, m: SetupsModel, onDismiss: () -> Unit, onSave: (Framing) -> Unit) {
    var name by remember { mutableStateOf(f?.name ?: "") }
    val details = remember { mutableStateOf(f?.details ?: List(m.fieldNames.size) { "" }) }
    var config by remember { mutableStateOf(f?.config ?: m.configInUse ?: m.configs.keys.firstOrNull() ?: "") }
    AlertDialog(onDismissRequest = onDismiss, modifier = dialogTags,title = { Text(stringResource(R.string.framing)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(name, { name = it }, label = { Text(stringResource(R.string.name)) }, singleLine = true,
                    modifier = Modifier.testTag("framing-name"))
                m.fieldNames.forEachIndexed { i, fn ->
                    OutlinedTextField(details.value.getOrElse(i) { "" }, { v -> details.value = details.value.toMutableList().also { l ->
                        while (l.size <= i) l += ""; l[i] = v } }, label = { Text(fieldLabel(fn)) }, singleLine = true,
                        modifier = Modifier.testTag("framing-detail-$i"))
                }
                Text(stringResource(R.string.configuration), color = SheetDim, fontSize = 12.sp, modifier = Modifier.padding(top = 8.dp))
                m.configs.keys.forEachIndexed { i, cn ->
                    Text((if (cn == config) "● " else "○ ") + cn, fontSize = 14.sp,
                        modifier = Modifier.fillMaxWidth().clickable { config = cn }.padding(vertical = 4.dp).testTag("framing-config-$i"))
                }
            }
        },
        confirmButton = { TextButton(onClick = { if (name.isNotBlank()) onSave(Framing(name.trim(), details.value, config)) },
            modifier = Modifier.testTag("framing-ok")) { Text(stringResource(R.string.save)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } })
}
