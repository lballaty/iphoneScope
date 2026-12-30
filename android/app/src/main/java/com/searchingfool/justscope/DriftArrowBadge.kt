// File: android/app/src/main/java/com/searchingfool/justscope/DriftArrowBadge.kt
// Description: The drift arrow on the live picture (the iPhone's DriftArrowView.swift; rules in DriftArrow.kt): a small
//              badge at the bottom middle of the photo with an arrow turned the way the subject drifts and the time until
//              it leaves the view ("Leaves view in 38 s", "… 4 min", "Left view? Re-centre"; the short form "38 s",
//              "4 min", "Re-centre" on a narrow picture). Shown while ⋯ → Screen and power → Drift arrow is on and a steady
//              drift is measured. TalkBack reads the direction in words, then the text. Logs when it appears and goes.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowForward
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Below this picture width (dp) the badge uses its short text (the iPhone cut the long one on a 320 pt phone). */
const val DRIFT_SHORT_BELOW_DP = 240f

/** The badge's text: full, or short for a narrow picture. */
@Composable
fun driftText(r: DriftArrowReading, short: Boolean): String = when (val l = DriftArrow.label(r.leavesIn)) {
    is DriftArrow.Label.Seconds -> stringResource(if (short) R.string.drift_short_s else R.string.drift_leaves_s, l.seconds)
    is DriftArrow.Label.Minutes -> stringResource(if (short) R.string.drift_short_min else R.string.drift_leaves_min, l.minutes)
    DriftArrow.Label.Recentre -> stringResource(if (short) R.string.drift_recentre else R.string.drift_recentre_long)
}

@Composable
private fun driftDirection(degrees: Int): String = stringResource(when (DriftArrow.compass(degrees)) {
    DriftArrow.Compass.right -> R.string.drift_right
    DriftArrow.Compass.downRight -> R.string.drift_down_right
    DriftArrow.Compass.down -> R.string.drift_down
    DriftArrow.Compass.downLeft -> R.string.drift_down_left
    DriftArrow.Compass.left -> R.string.drift_left
    DriftArrow.Compass.upLeft -> R.string.drift_up_left
    DriftArrow.Compass.up -> R.string.drift_up
    DriftArrow.Compass.upRight -> R.string.drift_up_right
})

/** The badge, or nothing while [reading] is null; logs "drift arrow on screen" / "off screen" (no badge words quoted). */
@Composable
fun DriftArrowBadge(reading: DriftArrowReading?, short: Boolean, flip: FlipMode = FlipMode.current, modifier: Modifier = Modifier) {
    LaunchedEffect(reading != null) {
        if (reading != null) {
            val shows = when (val l = DriftArrow.label(reading.leavesIn)) {
                is DriftArrow.Label.Seconds -> "leaves view in ${l.seconds} s"
                is DriftArrow.Label.Minutes -> "leaves view in ${l.minutes} min"
                DriftArrow.Label.Recentre -> "time run out: re-centre"
            }
            DiagnosticsLog.info("drift_arrow.on_screen", mapOf("degrees" to reading.degrees, "leavesIn" to reading.leavesIn,
                "line" to "drift arrow on screen (camera phone): heading ${reading.degrees}° (${DriftArrow.compass(reading.degrees).name}), $shows"))
        } else DiagnosticsLog.info("drift_arrow.off_screen", mapOf("line" to "drift arrow off screen (camera phone)"))
    }
    reading ?: return
    val name = stringResource(R.string.drift_arrow)
    // The observed flip (CameraController.flip state), so a change turns the arrow at once, not on the next reading
    // (review E13 2026-12-27).
    val shownDeg = flip.shownDegrees(reading.degrees)
    val spoken = driftDirection(shownDeg) + ", " + driftText(reading, short = false)
    val longText = driftText(reading, short = false)
    val shortText = driftText(reading, short = true)
    val style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    BoxWithConstraints(modifier) {
        // The long words only where they fit (layout matrix 2026-12-27: Czech "Opustí záběr za 110 s" ran 12 px past
        // the badge while recording on a 411 dp phone); arrow 16 + gap 6 + padding 2 × 10 dp around the text.
        val needPx = measurer.measure(longText, style).size.width + with(density) { 42.dp.roundToPx() }
        val useShort = short || needPx > constraints.maxWidth
        Row(Modifier.background(th.chip, RoundedCornerShape(12.dp)).padding(horizontal = 10.dp, vertical = 4.dp)
            .semantics { contentDescription = name; stateDescription = spoken }.testTag("drift-arrow"),
            verticalAlignment = Alignment.CenterVertically) {
            // The arrow points right at 0° and turns clockwise (degrees clockwise from right on the upright picture).
            @Suppress("DEPRECATION")
            // Flip picture (FlipMode.kt): the heading is measured on the camera's picture and turned to the side shown.
            Icon(Icons.Filled.ArrowForward, null, tint = th.text, modifier = Modifier.size(16.dp).rotate(shownDeg.toFloat()))
            Spacer(Modifier.size(6.dp))
            Text(if (useShort) shortText else longText, color = th.text, style = style, maxLines = 1)
        }
    }
}
