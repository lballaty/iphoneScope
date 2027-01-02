// File: android/app/src/main/java/com/searchingfool/justscope/SuggestionChip.kt
// Description: The smart-suggestion chip on the live picture (plan E29, Design/Smart-Suggestions.md; rules in
//              SmartSuggestions.kt, driven by CameraController): bottom centre of the picture, at most 360 dp wide, the
//              reason with the real value (13 sp, at most two lines, the whole chip width so it fits 320 dp in Czech),
//              then the action button and × ("not now"), each a 44 dp touch target. A tap on the reason opens a small card
//              with one more sentence, "Don't suggest this again" and OK (as TipBadge's card). Nothing changes until the
//              action is tapped. Logged once when drawn (suggest.chip_drawn) and when the card opens (suggest.card_opened);
//              the answers are logged by CameraController.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
// Created: 2026-12-31
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): the No telescope chip (reason, "Switch to No scope", its card sentence)

package com.searchingfool.justscope

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup

/** The chip's widest (Design/Smart-Suggestions.md: at most 360 pt). */
const val SUGGESTION_CHIP_MAX_DP = 360

private fun chipTextRes(t: ChipText): Int = when (t) {
    ChipText.POWER_BATTERY -> R.string.suggest_power_battery
    ChipText.POWER_HOT -> R.string.suggest_power_hot
    ChipText.POWER_LOW -> R.string.suggest_power_low
    ChipText.SHAKE_LUCKY -> R.string.suggest_shake_lucky
    ChipText.SHAKE_OTHER -> R.string.suggest_shake_other
    ChipText.LOW_HANDHELD -> R.string.suggest_low_handheld
    ChipText.LOW_MOUNTED_STACK -> R.string.suggest_low_mounted_stack
    ChipText.LOW_MOUNTED_LONG -> R.string.suggest_low_mounted_long
    ChipText.SHIMMER -> R.string.suggest_shimmer
    ChipText.BACKLIT_PROTECT -> R.string.suggest_backlit_protect
    ChipText.BACKLIT_BRACKET -> R.string.suggest_backlit_bracket
    ChipText.NO_TELESCOPE -> R.string.suggest_no_telescope
}

private fun actionRes(a: SuggestionAction): Int = when (a) {
    SuggestionAction.POWER_SAVER -> R.string.suggest_action_power_saver
    SuggestionAction.BURST -> R.string.suggest_action_burst
    SuggestionAction.ISO_AUTO -> R.string.suggest_action_iso_auto
    SuggestionAction.STACK -> R.string.suggest_action_stack
    SuggestionAction.LONG_STACK -> R.string.suggest_action_long_stack
    SuggestionAction.LUCKY -> R.string.suggest_action_lucky
    SuggestionAction.PROTECT_HIGHLIGHTS -> R.string.suggest_action_protect
    SuggestionAction.BRACKET -> R.string.suggest_action_bracket
    SuggestionAction.NO_SCOPE -> R.string.suggest_action_no_scope
}

private fun whyRes(k: Suggestion): Int = when (k) {
    Suggestion.POWER -> R.string.suggest_why_power
    Suggestion.HANDHELD_SHAKE -> R.string.suggest_why_handheld_shake
    Suggestion.LOW_LIGHT_HANDHELD -> R.string.suggest_why_low_light_handheld
    Suggestion.LOW_LIGHT_MOUNTED -> R.string.suggest_why_low_light_mounted
    Suggestion.SHIMMER -> R.string.suggest_why_shimmer
    Suggestion.BACKLIT -> R.string.suggest_why_backlit
    Suggestion.NO_TELESCOPE -> R.string.suggest_why_no_telescope
}

/** The reason as shown, with its real value (battery %, suggested shutter, zoom). */
@Composable
fun suggestionReason(chip: ShownSuggestion): String {
    val res = chipTextRes(SmartSuggestions.chipText(chip))
    val arg = SmartSuggestions.chipArg(chip)
    return if (arg == null) stringResource(res) else stringResource(res, arg)
}

/**
 * [chip]: the chip on screen (CameraController.suggestion), or null. [onAnswer] carries accept, dismiss or neverAgain
 * back to the controller with the chip's kind.
 */
@Composable
fun SuggestionChip(chip: ShownSuggestion?, onAnswer: (SuggestionAnswer, Suggestion) -> Unit, modifier: Modifier = Modifier) {
    chip ?: return
    var card by remember(chip.at, chip.kind) { mutableStateOf(false) }
    // Proof that it was drawn, once per chip (the device test looks for it).
    LaunchedEffect(chip.at, chip.kind) {
        DiagnosticsLog.info("suggest.chip_drawn", mapOf("kind" to chip.kind.key, "action" to chip.action.key,
            "line" to "SUGGEST_CHIP drawn kind=${chip.kind.key} (camera phone)"))
    }
    val description = stringResource(R.string.suggest_chip)
    val reason = suggestionReason(chip)
    Box(modifier) {
        Column(Modifier.widthIn(max = SUGGESTION_CHIP_MAX_DP.dp).fillMaxWidth()
            .background(th.panel.copy(alpha = 0.92f), RoundedCornerShape(12.dp))
            .then(th.panelBorder?.let { Modifier.border(it, RoundedCornerShape(12.dp)) } ?: Modifier)
            .semantics { contentDescription = description }.testTag("suggestion-chip")
            .padding(start = 10.dp, end = 2.dp, top = 8.dp)) {
            Text(reason, color = th.text, fontSize = 13.sp, lineHeight = 17.sp, maxLines = 2, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.fillMaxWidth().padding(end = 8.dp).clickable {
                    card = true
                    DiagnosticsLog.info("suggest.card_opened", mapOf("kind" to chip.kind.key))
                }.testTag("suggestion-text"))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Spacer(Modifier.weight(1f))
                TextButton(onClick = { onAnswer(SuggestionAnswer.ACCEPT, chip.kind) },
                    modifier = Modifier.heightIn(min = 44.dp).testTag("suggestion-action")) {
                    Text(stringResource(actionRes(chip.action)), color = th.onAction, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
                        maxLines = 1, modifier = Modifier.background(th.action, RoundedCornerShape(8.dp)).padding(horizontal = 10.dp, vertical = 4.dp))
                }
                val notNow = stringResource(R.string.suggest_dismiss)
                Box(Modifier.size(44.dp).clickable { onAnswer(SuggestionAnswer.DISMISS, chip.kind) }
                    .semantics { contentDescription = notNow }.testTag("suggestion-dismiss"), contentAlignment = Alignment.Center) {
                    Text("×", color = th.dim, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
        if (card) {
            Popup(alignment = Alignment.BottomCenter, onDismissRequest = { card = false }) {
                Column(Modifier.widthIn(max = 300.dp).padding(bottom = 8.dp, start = 8.dp, end = 8.dp)
                    .background(th.panel, RoundedCornerShape(10.dp)).padding(14.dp).testTag("suggestion-card"),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(reason, color = th.text, fontSize = 14.sp)
                    Text(stringResource(whyRes(chip.kind)), color = th.dim, fontSize = 13.sp)
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        TextButton(onClick = { card = false; onAnswer(SuggestionAnswer.NEVER_AGAIN, chip.kind) },
                            modifier = Modifier.weight(1f, fill = false).testTag("suggestion-never")) {
                            Text(stringResource(R.string.suggest_never), color = th.action, fontSize = 13.sp)
                        }
                        TextButton(onClick = { card = false }, modifier = Modifier.testTag("suggestion-ok")) {
                            Text(stringResource(R.string.suggest_ok), color = th.action, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }
        }
    }
}
