// File: android/app/src/main/java/com/searchingfool/justscope/TipBadge.kt
// Description: The "!" on the live picture (plan E16; rules in Tips.kt, Design/Tips.md): top right of the photo once a
//              tip has applied for 3 s; a tap opens a small card with the tip, "Don't show this tip" and OK. Logged: the
//              "!" appearing and going, the card opened, a tip turned off (the switch is logged by CameraController).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16)
// Created: 2026-12-27

package com.searchingfool.justscope

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import kotlinx.coroutines.delay

fun tipText(tip: Tip): Int = when (tip) {
    Tip.SHAKE -> R.string.tip_shake
    Tip.HIGHLIGHTS -> R.string.tip_highlights
    Tip.DARK -> R.string.tip_dark
}

@Composable
fun TipBadge(inputs: TipInputs, enabled: Boolean, off: Set<Tip>, onTurnOff: (Tip) -> Unit, modifier: Modifier = Modifier) {
    var candidate by remember { mutableStateOf<Tip?>(null) }
    var sinceMs by remember { mutableStateOf<Long?>(null) }
    var shown by remember { mutableStateOf<Tip?>(null) }
    var card by remember { mutableStateOf(false) }
    val now by rememberUpdatedState(Triple(inputs, enabled, off))
    LaunchedEffect(Unit) {
        while (true) {
            val (i, e, o) = now
            val next = Tips.settle(System.currentTimeMillis(), Tips.applicable(i, e, o), candidate, sinceMs)
            candidate = next.candidate; sinceMs = next.sinceMs
            if (next.shown != shown) {
                if (next.shown != null) DiagnosticsLog.info("tips.shown", mapOf("tip" to next.shown.key, "iso" to i.iso,
                    "single" to i.singleMode, "shaking" to i.shaking))
                else shown?.let { DiagnosticsLog.info("tips.gone", mapOf("tip" to it.key)); card = false }
                shown = next.shown
            }
            delay(500)
        }
    }
    val tip = shown ?: return
    val label = stringResource(R.string.tip_badge)
    Box(modifier) {
        Box(Modifier.size(44.dp).clickable {
                card = true
                DiagnosticsLog.info("tips.card_opened", mapOf("tip" to tip.key))
            }.semantics { contentDescription = label }.testTag("tip-badge"),
            contentAlignment = Alignment.Center) {
            Text("!", color = th.warning, fontWeight = FontWeight.Bold, fontSize = 15.sp,
                modifier = Modifier.size(28.dp).background(th.chip, CircleShape).padding(top = 3.dp),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
        if (card) {
            Popup(alignment = Alignment.TopEnd, onDismissRequest = { card = false }) {
                Column(Modifier.widthIn(max = 280.dp).padding(top = 44.dp, end = 4.dp)
                    .background(th.panel, RoundedCornerShape(10.dp)).padding(14.dp).testTag("tip-card"),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(stringResource(tipText(tip)), color = th.text, fontSize = 14.sp, modifier = Modifier.testTag("tip-text"))
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        TextButton(onClick = { card = false; onTurnOff(tip) }, modifier = Modifier.testTag("tip-off")) {
                            Text(stringResource(R.string.tip_dont_show), color = th.action, fontSize = 13.sp)
                        }
                        TextButton(onClick = { card = false }, modifier = Modifier.testTag("tip-ok")) {
                            Text(stringResource(R.string.tip_ok), color = th.action, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }
        }
    }
}
