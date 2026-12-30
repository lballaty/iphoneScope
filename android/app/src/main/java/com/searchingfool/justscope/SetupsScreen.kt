// File: android/app/src/main/java/com/searchingfool/justscope/SetupsScreen.kt
// Description: The Settings sheet (called Setups until 2026-12-25; code, logs and test tags keep "setups"; opened
//              from the Settings button's All settings…), as on the iPhone: In use (framing, its
//              details, configuration, and what changed since it was loaded), Framings (tap to use; Edit…, Delete…;
//              New framing…), Configurations (tap to load; 📌 pins it to the Settings button's quick choice, five at
//              most; Save current settings here…, Rename…, Delete…; Save
//              current settings as new…), Framing fields (rename the five details), and Record setup in photos.
//              One scrolling sheet; names are typed in small dialogs; replacing or deleting asks first.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code):
//              ready-made configurations shown in the chosen language (stored name still loaded, pinned and linked);
//              configurations listed in the order of their shown names; Rename… starts from the shown name
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               scopemodeandroid): E23: configurations under two headings, the current mode's first (nothing hidden for
//               good; loading one of the other mode switches mode); each framing shows its mode; scope aim in Scope only
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopelevelcal): a plain-words note under Calibrate aim… pointing to ⋯ → Calibrate scope level
//               feat/aspectratio): "Aspect ratio" in the changed list
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J4): each configuration's mount row ("Mount:" and its mode's two mounts)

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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle

// The theme's roles (Design/Themes.md, ThemeUi.kt).
private val SheetDim: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.dim

/** Dialogs are separate windows: expose their test names too, for device tests. */
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
private val dialogTags = Modifier.semantics { testTagsAsResourceId = true }
private val Orange: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.warning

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

/** A mode's name in the phone's language (E23: Scope / No scope, Czech Dalekohled / Bez dalekohledu). */
@Composable
fun modeName(mode: CameraMode): String = stringResource(if (mode == CameraMode.SCOPE) R.string.mode_scope else R.string.mode_no_scope)

/** J4: a mount's name on screen. */
@Composable
fun mountName(m: Mount): String = stringResource(when (m) {
    Mount.SCOPE -> R.string.mount_scope
    Mount.TRIPOD -> R.string.mount_tripod
    Mount.HANDHELD -> R.string.mount_handheld
    Mount.ADAPTER -> R.string.mount_adapter
})

/** Setting keys grouped into the names the user knows from the tabs. */
@Composable
fun changeLabels(keys: List<String>): String = keys.map { k ->
    when {
        k == "zoom" -> stringResource(R.string.zoom)
        k == CameraMode.SETTINGS_KEY -> stringResource(R.string.mode_scope) + " / " + stringResource(R.string.mode_no_scope)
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
        k == "themeId" -> stringResource(R.string.appearance_title)
        k == AspectRatio.KEY -> stringResource(R.string.aspect_ratio)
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
fun SetupsScreen(c: CameraController, onHelp: (String) -> Unit = {}, onClose: () -> Unit) {
    val m by c.setups.collectAsStateWithLifecycle()
    val ui by c.state.collectAsStateWithLifecycle()
    val geoStatus by c.geo.status.collectAsStateWithLifecycle()
    val aimCal by c.geo.aimCalibration.collectAsStateWithLifecycle()
    var calibrating by remember { mutableStateOf(false) }
    var aimMessage by remember { mutableStateOf<String?>(null) }
    val context = androidx.compose.ui.platform.LocalContext.current
    val askLocation = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestMultiplePermissions()) { result ->
        DiagnosticsLog.info("permission.location", result.mapKeys { it.key.substringAfterLast('.') })
        c.geo.markAsked()
        c.geo.refreshPermission()
    }
    var dialog by remember { mutableStateOf<SetupDialog?>(null) }
    val changes = remember(m, ui.settings) { c.setupChanges() }
    // Ready-made configurations by their name in the chosen language (stored name = the key, ReadyMade in Setups.kt).
    val label = ReadyMade.label(context)
    fun shown(name: String) = m.shownName(name, label)

    Column(Modifier.fillMaxSize().background(th.background).systemBarsPadding().verticalScroll(rememberScrollState())
        .padding(14.dp).testTag("setups")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.setups), color = th.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            HelpButton(Manual.SETUPS, "help-setups", onHelp)
            SheetButton(stringResource(R.string.done), "setups-done", onClose)
        }

        Section(stringResource(R.string.in_use))
        val framing = m.framings.firstOrNull { it.name == m.framingInUse }
        Text(framing?.name ?: stringResource(R.string.no_framing), color = th.text, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        framing?.let { f -> m.fieldNames.zip(f.details).filter { it.second.isNotBlank() }.forEach { (k, v) ->
            Text("${fieldLabel(k)}: $v", color = SheetDim, fontSize = 13.sp) } }
        val configName = m.configInUse
        when {
            configName == null -> Text(stringResource(R.string.no_configuration), color = SheetDim, fontSize = 13.sp)
            !m.configs.containsKey(configName) -> Text(stringResource(R.string.not_found, configName), color = Orange, fontSize = 13.sp)
            else -> Text("${stringResource(R.string.configuration)}: ${shown(configName)}", color = th.text, fontSize = 13.sp)
        }
        if (!changes.isNullOrEmpty()) Text(stringResource(R.string.changed, changeLabels(changes)), color = Orange, fontSize = 13.sp,
            modifier = Modifier.testTag("setups-changed"))

        Section(stringResource(R.string.framings), "help-framings") { onHelp(Manual.SETUPS) }
        m.framings.forEachIndexed { i, f ->
            Column(Modifier.padding(vertical = 3.dp)) {
                Column(Modifier.fillMaxWidth().clickable { c.useFraming(f.name) }.testTag("framing-$i")) {
                    Text((if (f.name == m.framingInUse) "● " else "") + f.name, color = th.text, fontSize = 15.sp)
                    // E23 Q1: the framing's mode (choosing it switches to that mode), then its configuration.
                    Text(modeName(f.mode) + " · " + (if (m.configs.containsKey(f.config)) shown(f.config) else stringResource(R.string.not_found, f.config)),
                        color = if (m.configs.containsKey(f.config)) SheetDim else Orange, fontSize = 12.sp, modifier = Modifier.testTag("framing-mode-$i"))
                }
                Row {
                    SheetButton(stringResource(R.string.edit), "framing-edit-$i") { dialog = SetupDialog.EditFraming(f) }
                    SheetButton(stringResource(R.string.delete), "framing-delete-$i") { dialog = SetupDialog.ConfirmDeleteFraming(f.name) }
                }
            }
        }
        SheetButton(stringResource(R.string.new_framing), "framing-new") { dialog = SetupDialog.EditFraming(null) }

        Section(stringResource(R.string.configurations), "help-configurations") { onHelp(Manual.SETUPS) }
        // E23: two headings, the current mode's first; in the order of the shown names within each. The test tags keep
        // each configuration's place in the saved list.
        val byName = m.configsByShownName(label)
        listOf(ui.settings.cameraMode, ui.settings.cameraMode.other).forEach { mode ->
          val names = byName.filter { m.modeOf(it) == mode }
          if (names.isNotEmpty()) Text(stringResource(R.string.setups_heading_mode, modeName(mode)), color = SheetDim, fontSize = 13.sp,
              fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 6.dp).testTag("configs-heading-${mode.key}"))
          names.forEach { name ->
            val i = m.configs.keys.indexOf(name)
            // Name on its own line (full width, tap to load), its actions below: fits 320 dp in every language.
            Column(Modifier.padding(vertical = 3.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text((if (name == m.configInUse) "● " else "") + shown(name), color = th.text, fontSize = 15.sp,
                        modifier = Modifier.weight(1f).clickable { c.loadConfig(name) }.padding(vertical = 4.dp).testTag("config-$i"))
                    // Pinned ones lead the Settings button's quick choice (five at most; iPhone 0342b20).
                    val pinned = name in m.pinned
                    val desc = stringResource(if (pinned) R.string.unpin_from_quick else R.string.pin_to_quick, shown(name))
                    Text("📌", fontSize = 16.sp, color = th.text,
                        modifier = Modifier.clip(RoundedCornerShape(8.dp)).border(1.dp, if (pinned) Orange else SheetDim, RoundedCornerShape(8.dp))
                            .background(if (pinned) Orange.copy(alpha = 0.35f) else Color.Transparent)
                            .semantics { contentDescription = desc }
                            .clickable { c.pinConfig(name, !pinned) }
                            .graphicsLayer { alpha = if (pinned) 1f else 0.45f }
                            .padding(horizontal = 10.dp, vertical = 6.dp).testTag("config-pin-$i"))
                }
                Row {
                    SheetButton(stringResource(R.string.save), "config-save-$i") { dialog = SetupDialog.ConfirmSaveHere(name) }
                    SheetButton(stringResource(R.string.rename), "config-rename-$i") { dialog = SetupDialog.RenameConfig(name) }
                    SheetButton(stringResource(R.string.delete), "config-delete-$i") { dialog = SetupDialog.ConfirmDeleteConfig(name) }
                }
                // J4: its mount, the configuration's mode's two (loading it sets the current mount; MountRules).
                val mount = m.mountOf(name)
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.testTag("config-mount-$i")) {
                    Text(stringResource(R.string.mount_label), color = SheetDim, fontSize = 12.sp, modifier = Modifier.padding(start = 6.dp))
                    Mount.EDITOR_ORDER.filter { it.mode == mount.mode }.forEach { choice ->
                        SheetButton((if (choice == mount) "✓ " else "") + mountName(choice), "config-mount-$i-${choice.key}") {
                            if (choice != mount) c.setConfigMount(name, choice)
                        }
                    }
                }
            }
          }
        }
        SheetButton(stringResource(R.string.save_as_new), "config-new") { dialog = SetupDialog.NewConfig }
        Text(stringResource(R.string.configs_note), color = SheetDim, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))

        Section(stringResource(R.string.framing_fields))
        m.fieldNames.forEachIndexed { i, n ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(fieldLabel(n), color = th.text, fontSize = 14.sp, modifier = Modifier.weight(1f))
                SheetButton(stringResource(R.string.rename), "field-rename-$i") { dialog = SetupDialog.RenameField(i) }
            }
        }

        Section(stringResource(R.string.photos_section))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.record_in_photos), color = th.text, fontSize = 14.sp, modifier = Modifier.weight(1f))
            SheetButton(if (m.recordInPhotos) "✓" else "–", "record-in-photos") { c.setRecordInPhotos(!m.recordInPhotos) }
        }
        Text(stringResource(R.string.record_note), color = SheetDim, fontSize = 12.sp)

        // "Record location and direction" (off by default): turning it on asks for location once.
        Section(stringResource(R.string.location), "help-location") { onHelp(Manual.LOCATION) }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.record_location), color = th.text, fontSize = 14.sp, modifier = Modifier.weight(1f))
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
                Text(it, color = if (geoStatus == GeoStatus.RECORDING) th.text else th.warning, fontSize = 12.sp,
                    modifier = Modifier.testTag("location-status"))
            }
            if (geoStatus == GeoStatus.DENIED || geoStatus == GeoStatus.APPROXIMATE) {
                SheetButton(stringResource(R.string.open_settings), "location-settings") {
                    DiagnosticsLog.info("location.open_settings")
                    context.startActivity(android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.fromParts("package", context.packageName, null)).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
                }
            }
            // Battery package: how often location is read (operator 2026-12-27: configurable, "since the user may be
            // walking around"). One choice per line so the Czech labels fit 320 dp.
            val locMode by c.geo.mode.collectAsStateWithLifecycle()
            Text(stringResource(R.string.location_updates), color = th.text, fontSize = 14.sp, modifier = Modifier.padding(top = 8.dp))
            for ((m, label) in listOf(LocationMode.WHEN_MOVING to R.string.location_when_moving,
                    LocationMode.ONCE to R.string.location_once, LocationMode.ALWAYS_PRECISE to R.string.location_always)) {
                SheetButton((if (locMode == m) "✓ " else "") + stringResource(label), "location-mode-${m.key}") { c.geo.setMode(m) }
            }
            Text(stringResource(when (locMode) {
                LocationMode.WHEN_MOVING -> R.string.location_when_moving_note
                LocationMode.ONCE -> R.string.location_once_note
                LocationMode.ALWAYS_PRECISE -> R.string.location_always_note
            }), color = SheetDim, fontSize = 12.sp, modifier = Modifier.testTag("location-mode-note"))
            // Scope aim: calibrated after each mounting (the phone can sit at an angle to the scope, e.g. on an
            // angled eyepiece); until then the phone camera's direction is recorded. Scope only (E23: in No scope the
            // camera's own direction is the aim).
            if (ScopeModeRules.showsAimCalibration(ui.settings.cameraMode)) {
            val cal = aimCal
            Text(if (cal == null) stringResource(R.string.aim_not_calibrated)
                else stringResource(R.string.aim_calibrated,
                    java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.SHORT, java.text.DateFormat.SHORT).format(java.util.Date(cal.timeMs)),
                    if (cal.method == "level") stringResource(R.string.aim_method_level)
                    else stringResource(R.string.aim_method_landmark, CaptureGeo.number(cal.bearingDeg ?: 0.0)),
                    "%.0f".format(cal.offsetDeg)),
                color = if (cal == null) th.warning else th.text, fontSize = 12.sp,
                modifier = Modifier.padding(top = 6.dp).testTag("aim-status"))
            aimMessage?.let { Text(it, color = th.error, fontSize = 12.sp, modifier = Modifier.testTag("aim-message")) }
            Row {
                SheetButton(stringResource(R.string.calibrate_aim), "aim-calibrate") { aimMessage = null; calibrating = true }
                if (cal != null) SheetButton(stringResource(R.string.clear_calibration), "aim-clear") { c.geo.clearAimCalibration() }
            }
            // Plain words (operator 2026-12-30: "the calibration function doesn't make sense to me"): what this one is
            // for, and that ⋯ → Calibrate scope level is the quick one for the up/down reading.
            Text(stringResource(R.string.calibrate_aim_note), color = SheetDim, fontSize = 12.sp, modifier = Modifier.testTag("aim-note"))
            }
        }
        Text(stringResource(R.string.location_note), color = SheetDim, fontSize = 12.sp)
    }

    if (calibrating) {
        val failedNoReadings = stringResource(R.string.aim_calibrate_failed)
        val failedMoved = stringResource(R.string.aim_calibrate_moved)
        AimDialog(onDismiss = { calibrating = false }) { bearing, elevation ->
            calibrating = false
            aimMessage = when (c.geo.calibrateAim(bearing, elevation)) {
                GeoSource.CalibrateResult.OK -> null
                GeoSource.CalibrateResult.NO_READINGS -> failedNoReadings
                GeoSource.CalibrateResult.MOVED -> failedMoved
            }
        }
    }

    when (val d = dialog) {
        null -> {}
        is SetupDialog.NewConfig -> NameDialog(stringResource(R.string.save_as_new), "", onDismiss = { dialog = null }) { n ->
            c.saveConfigNew(n); dialog = null }
        is SetupDialog.RenameConfig -> NameDialog(stringResource(R.string.rename), shown(d.name), onDismiss = { dialog = null }) { n ->
            c.renameConfig(d.name, n); dialog = null }
        is SetupDialog.ConfirmSaveHere -> Confirm(stringResource(R.string.save_here_confirm, shown(d.name)), { dialog = null }) {
            c.saveConfigHere(d.name); dialog = null }
        is SetupDialog.ConfirmDeleteConfig -> Confirm(stringResource(R.string.delete_confirm, shown(d.name)), { dialog = null }) {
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
private fun Section(title: String, helpTag: String? = null, onHelp: (() -> Unit)? = null) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 18.dp, bottom = 4.dp)) {
        Text(title, color = SheetDim, fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        if (helpTag != null && onHelp != null) HelpMark(helpTag, onHelp)
    }
}

@Composable
private fun SheetButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = th.text, fontSize = 13.sp,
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

/** Number as typed, with a comma or a point (Czech uses a comma); null if empty or not a number. */
internal fun parseDegrees(s: String): Double? = s.trim().replace(',', '.').takeIf { it.isNotEmpty() }?.toDoubleOrNull()

/**
 * Scope-aim calibration: the steps, the landmark's bearing (empty: tilt only, scope level) and its angle above the
 * horizon. The readings of the second before "Calibrate" are used, so the scope is held on the target meanwhile.
 */
@Composable
private fun AimDialog(onDismiss: () -> Unit, onCalibrate: (Double?, Double) -> Unit) {
    var bearing by remember { mutableStateOf("") }
    var elevation by remember { mutableStateOf("0") }
    val b = parseDegrees(bearing)
    val e = parseDegrees(elevation)
    val valid = (bearing.isBlank() || (b != null && b >= 0 && b <= 360)) && e != null && e >= -90 && e <= 90
    AlertDialog(onDismissRequest = onDismiss, modifier = dialogTags, title = { Text(stringResource(R.string.calibrate_title)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Text(stringResource(R.string.calibrate_steps), fontSize = 13.sp)
                OutlinedTextField(bearing, { bearing = it }, label = { Text(stringResource(R.string.bearing_field)) }, singleLine = true,
                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Decimal),
                    modifier = Modifier.padding(top = 8.dp).testTag("aim-bearing"))
                OutlinedTextField(elevation, { elevation = it }, label = { Text(stringResource(R.string.elevation_field)) }, singleLine = true,
                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Decimal),
                    modifier = Modifier.padding(top = 4.dp).testTag("aim-elevation"))
                if (!valid) Text(stringResource(R.string.aim_invalid), color = th.error, fontSize = 12.sp)
            }
        },
        confirmButton = { TextButton(onClick = { if (valid) onCalibrate(b, e!!) }, enabled = valid, modifier = Modifier.testTag("aim-ok")) {
            Text(stringResource(R.string.calibrate)) } },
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
                val label = ReadyMade.label(androidx.compose.ui.platform.LocalContext.current)
                m.configsByShownName(label).forEach { cn ->
                    val i = m.configs.keys.indexOf(cn)
                    Text((if (cn == config) "● " else "○ ") + m.shownName(cn, label), fontSize = 14.sp,
                        modifier = Modifier.fillMaxWidth().clickable { config = cn }.padding(vertical = 4.dp).testTag("framing-config-$i"))
                }
            }
        },
        confirmButton = { TextButton(onClick = { if (name.isNotBlank()) onSave(Framing(name.trim(), details.value, config)) },
            modifier = Modifier.testTag("framing-ok")) { Text(stringResource(R.string.save)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } })
}
