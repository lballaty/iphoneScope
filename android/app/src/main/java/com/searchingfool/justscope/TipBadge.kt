// File: android/app/src/main/java/com/searchingfool/justscope/TipBadge.kt
// Description: The "!" on the live picture (plan E16; rules in Tips.kt, Design/Tips.md): top right of the photo once a
//              tip has applied for 3 s; a tap opens a small card with the tip, "Don't show this tip" and OK. Logged: the
//              "!" appearing and going, the card opened, a tip turned off (the switch is logged by CameraController).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16)
// Created: 2026-12-27
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 tip badge vs level line): where the "!" went is logged when it shows or moves (tips.badge_place),
//               an error when no place is clear of the level line; the card opens toward the picture from the top left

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
import androidx.compose.runtime.DisposableEffect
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

/** [noScope]: E23, the shake tip worded for a hand rather than a scope. */
fun tipText(tip: Tip, noScope: Boolean = false): Int = when (tip) {
    Tip.SHAKE -> if (noScope) R.string.tip_shake_hand else R.string.tip_shake
    Tip.HIGHLIGHTS -> R.string.tip_highlights
    Tip.DARK -> R.string.tip_dark
    Tip.LEVEL -> R.string.tip_level
}

@Composable
/**
 * [place]: TipBadgePlace's choice ("top right", "top left", ...), null when no place is clear of the level line;
 * [geometry]: the badge, picture, histogram, level line and lock label in words, for the log.
 */
fun TipBadge(inputs: TipInputs, enabled: Boolean, off: Set<Tip>, onTurnOff: (Tip) -> Unit, modifier: Modifier = Modifier,
             place: String? = "top right", geometry: String = "") {
    // Removing the candidate cancels the hold and drops the open card even for a short capture.
    val tip = Tips.applicable(inputs, enabled, off) ?: return
    var ready by remember(tip) { mutableStateOf(false) }
    var card by remember(tip) { mutableStateOf(false) }
    LaunchedEffect(tip) {
        delay(Tips.HOLD_MS)
        ready = true
    }
    if (!ready) return
    DisposableEffect(tip) {
        DiagnosticsLog.info("tips.shown", mapOf("tip" to tip.key, "iso" to inputs.iso,
            "single" to inputs.singleMode, "shaking" to inputs.shaking))
        onDispose { DiagnosticsLog.info("tips.gone", mapOf("tip" to tip.key)) }
    }
    // Always on: where the "!" went when it shows or moves (iPhone: "tip badge: … at top left, badge [x,y 44x44] …").
    LaunchedEffect(tip, place) {
        if (place != null) {
            DiagnosticsLog.info("tips.badge_place", mapOf("tip" to tip.key, "place" to place, "line" to geometry))
        } else {
            DiagnosticsLog.error("tips.badge_place", mapOf("tip" to tip.key, "place" to "none clear",
                "line" to "tip badge ERROR: covers the level line, no clear place: $geometry"))
        }
    }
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
            // From the top left the card opens rightwards, over the picture, as it opens leftwards from the right.
            val fromLeft = place == "top left"
            Popup(alignment = if (fromLeft) Alignment.TopStart else Alignment.TopEnd, onDismissRequest = { card = false }) {
                Column(Modifier.widthIn(max = 280.dp).padding(top = 44.dp, end = if (fromLeft) 0.dp else 4.dp, start = if (fromLeft) 4.dp else 0.dp)
                    .background(th.panel, RoundedCornerShape(10.dp)).padding(14.dp).testTag("tip-card"),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(stringResource(tipText(tip, inputs.noScope)), color = th.text, fontSize = 14.sp, modifier = Modifier.testTag("tip-text"))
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
