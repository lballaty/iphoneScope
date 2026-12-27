// File: android/app/src/main/java/com/searchingfool/justscope/RemoteSheet.kt
// Description: The phone's side of "Remote from a computer" (⋯ menu): the on/off switch, the address to open on the
//              computer (as text and as a QR code for a tablet), the 6-digit pairing code, which computer is
//              connected (browser and address) with Disconnect, and why the remote is not listening when it cannot
//              (no Wi-Fi, port in use, wrong codes), and the "Also save the picture seen in the browser" switch
//              (android-play, RemoteSeenFrame.kt), and the remembered computers with Forget (pairing, 2026-12-27).
//              RemoteHost is placed once on the camera screen: it tells the
//              remote when the screen is shown and when the app goes to the background (the server then stops),
//              and shows the sheet when asked.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.common.BitMatrix
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel

private val SheetDim: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.dim

/**
 * Place once on the camera screen (last, so the sheet covers it). Reports the screen being shown / the app going to
 * the background to the remote (the server only runs while the camera screen is in the foreground), and shows the
 * sheet while it is open (RemoteControl.openSheet(), from the ⋯ menu).
 */
@Composable
fun RemoteHost(remote: RemoteControl, onHelp: (String) -> Unit = {}) {
    val open by remote.sheetOpen.collectAsStateWithLifecycle()
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, remote) {
        val observer = LifecycleEventObserver { _, e ->
            when (e) {
                Lifecycle.Event.ON_START -> remote.setVisible(true, "app in the foreground")
                Lifecycle.Event.ON_STOP -> remote.setVisible(false, "app went to the background")
                else -> {}
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose {
            owner.lifecycle.removeObserver(observer)
            remote.setVisible(false, "camera screen closed")
        }
    }
    if (open) RemoteSheet(remote, onHelp) { remote.closeSheet() }
}

@Composable
fun RemoteSheet(remote: RemoteControl, onHelp: (String) -> Unit = {}, onClose: () -> Unit) {
    val ui by remote.ui.collectAsStateWithLifecycle()
    BackHandler(onBack = onClose)
    Column(Modifier.fillMaxSize().background(th.background).systemBarsPadding().verticalScroll(rememberScrollState())
        .padding(16.dp).testTag("remote-sheet")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.remote_menu), color = th.text, fontSize = 20.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f))
            HelpButton(Manual.REMOTE, "help-remote", onHelp, Modifier.padding(end = 6.dp))
            SheetButton(stringResource(R.string.done), "remote-done", onClose)
        }
        Text(stringResource(R.string.remote_intro), color = th.text, fontSize = 14.sp, modifier = Modifier.padding(top = 10.dp))
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 14.dp)) {
            Text(stringResource(R.string.remote_switch), color = th.text, fontSize = 16.sp, modifier = Modifier.weight(1f))
            Switch(checked = ui.on, onCheckedChange = { on -> if (on) remote.switchOn() else remote.switchOff("switched off on the phone") },
                colors = SwitchDefaults.colors(checkedThumbColor = th.onOn, checkedTrackColor = th.on),
                modifier = Modifier.testTag("remote-switch"))
        }
        if (ui.on) {
            ui.problem?.let { Text(stringResource(it), color = th.warning, fontSize = 14.sp, modifier = Modifier.padding(top = 10.dp).testTag("remote-problem")) }
            if (ui.loopbackOnly) Text(stringResource(R.string.remote_usb_only), color = th.warning, fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp))
            if (!ui.listening && ui.problem == null) Text(stringResource(R.string.remote_starting), color = SheetDim, fontSize = 14.sp, modifier = Modifier.padding(top = 10.dp))
            ui.via?.let { via ->
                val res = when (via) {
                    RemoteAccess.LinkKind.WIFI -> R.string.remote_via_wifi
                    RemoteAccess.LinkKind.HOTSPOT -> R.string.remote_via_hotspot
                    RemoteAccess.LinkKind.USB -> R.string.remote_via_usb
                    RemoteAccess.LinkKind.BLUETOOTH -> R.string.remote_via_bluetooth
                }
                Text(stringResource(res), color = SheetDim, fontSize = 13.sp, modifier = Modifier.padding(top = 10.dp).testTag("remote-via"))
            }
            ui.address?.let { address ->
                Text(stringResource(R.string.remote_open_address), color = SheetDim, fontSize = 13.sp, modifier = Modifier.padding(top = 14.dp))
                Text(address, color = th.text, fontSize = 22.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace,
                    modifier = Modifier.padding(top = 2.dp).testTag("remote-address"))
                QrCode(address, Modifier.padding(top = 10.dp).size(168.dp).semantics { contentDescription = "qr" }.testTag("remote-qr"))
            }
            ui.code?.let { code ->
                Text(stringResource(R.string.remote_code_label), color = SheetDim, fontSize = 13.sp, modifier = Modifier.padding(top = 14.dp))
                Text("${code.take(3)} ${code.drop(3)}", color = th.text, fontSize = 36.sp, fontWeight = FontWeight.Bold,
                    fontFamily = FontFamily.Monospace, modifier = Modifier.testTag("remote-code"))
                Text(stringResource(R.string.remote_code_hint), color = SheetDim, fontSize = 12.sp)
            }
            if (ui.lockedSeconds > 0) {
                Text(stringResource(R.string.remote_locked, ui.lockedSeconds), color = th.error, fontSize = 14.sp,
                    modifier = Modifier.padding(top = 10.dp).testTag("remote-locked"))
            }
            Box(Modifier.padding(top = 14.dp).fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(th.panel).padding(12.dp)) {
                val client = ui.client
                if (client == null) {
                    Text(stringResource(R.string.remote_waiting), color = SheetDim, fontSize = 15.sp, modifier = Modifier.testTag("remote-waiting"))
                } else {
                    Column {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(10.dp).clip(RoundedCornerShape(5.dp)).background(th.on))
                            Text(stringResource(R.string.remote_connected, client, ui.clientIp ?: "?"), color = th.text, fontSize = 15.sp,
                                fontWeight = FontWeight.Bold, modifier = Modifier.padding(start = 8.dp).weight(1f).testTag("remote-client"))
                        }
                        SheetButton(stringResource(R.string.remote_disconnect), "remote-disconnect") { remote.disconnect() }
                        Text(stringResource(R.string.remote_disconnect_note), color = SheetDim, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
                    }
                }
            }
        }
        // Remembered computers (operator 2026-12-27): they connect again without the code; Forget removes one.
        val rememberedList by remote.rememberedList.collectAsStateWithLifecycle()
        Text(stringResource(R.string.remote_remembered_title), color = th.text, fontSize = 16.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(top = 18.dp))
        if (rememberedList.isEmpty()) {
            Text(stringResource(R.string.remote_remembered_none), color = SheetDim, fontSize = 13.sp,
                modifier = Modifier.padding(top = 4.dp).testTag("remote-remembered-none"))
        }
        val dateFormat = remember { java.text.DateFormat.getDateInstance(java.text.DateFormat.MEDIUM) }
        rememberedList.forEachIndexed { i, computer ->
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 6.dp).fillMaxWidth()
                .testTag("remote-remembered-$i")) {
                Column(Modifier.weight(1f)) {
                    Text(computer.name, color = th.text, fontSize = 15.sp)
                    Text(stringResource(R.string.remote_remembered_last_used, dateFormat.format(java.util.Date(computer.lastUsedMs))),
                        color = SheetDim, fontSize = 12.sp)
                }
                SheetButton(stringResource(R.string.remote_forget), "remote-forget-$i") { remote.forget(computer) }
            }
        }
        Text(stringResource(R.string.remote_remembered_note), color = SheetDim, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp))
        // Also save the picture seen in the browser (off by default; RemoteSeenFrame.kt).
        val seenOn by remote.seenFrameOn.collectAsStateWithLifecycle()
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 14.dp)) {
            Text(stringResource(R.string.remote_seen_frame), color = th.text, fontSize = 15.sp, modifier = Modifier.weight(1f))
            Switch(checked = seenOn, onCheckedChange = { remote.setSeenFrame(it) },
                colors = SwitchDefaults.colors(checkedThumbColor = th.onOn, checkedTrackColor = th.on),
                modifier = Modifier.testTag("remote-seen-frame"))
        }
        Text(stringResource(R.string.remote_seen_frame_note), color = SheetDim, fontSize = 12.sp, modifier = Modifier.padding(top = 2.dp))
        Spacer(Modifier.size(12.dp))
        Text(stringResource(R.string.remote_off_note), color = SheetDim, fontSize = 12.sp)
    }
}

@Composable
private fun QrCode(text: String, modifier: Modifier) {
    val matrix: BitMatrix? = remember(text) {
        runCatching {
            QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0,
                mapOf(EncodeHintType.MARGIN to 2, EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M))
        }.onFailure { DiagnosticsLog.warn("remote.qr_failed", mapOf("exception" to it.javaClass.simpleName)) }.getOrNull()
    }
    if (matrix == null) return
    Canvas(modifier.background(Color.White)) { // fixed colour: a QR code is black on white in every theme (scanners need it)
        val n = matrix.width
        val cell = size.minDimension / n
        for (y in 0 until n) for (x in 0 until n) {
            if (matrix[x, y]) drawRect(Color.Black, Offset(x * cell, y * cell), Size(cell + 0.5f, cell + 0.5f)) // fixed colour: the QR code's black modules (scanners need black on white)
        }
    }
}

@Composable
private fun SheetButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = th.text, fontSize = 14.sp,
        modifier = Modifier.padding(top = 8.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, SheetDim, RoundedCornerShape(8.dp))
            .clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 7.dp).testTag(tag))
}
