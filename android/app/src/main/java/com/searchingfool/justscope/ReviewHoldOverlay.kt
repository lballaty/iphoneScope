// File: android/app/src/main/java/com/searchingfool/justscope/ReviewHoldOverlay.kt
// Description: Press and hold on a photo in Review's single-photo view (Design/Press-And-Hold.md; in the grid a hold
//              selects, Design/Review-Select-And-Filter.md): while the finger stays down, an overlay shows how the
//              photo was taken, read from its setup record (ReviewLibrary.info, the same as Info): the setup rows
//              (scope, eyepiece, magnification, framing/configuration, mode, shutter, ISO, EV, zoom, focus, white
//              balance), the framing lines, date and time, whether a location was recorded, and direction/elevation;
//              it goes on release. Info (the ⓘ button) is the non-hold path and the TalkBack action. Kept out of
//              ReviewRoot.kt, which only places it (another worker changes the Review module). Logged hold.review_photo.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-hold)
// Created: 2026-12-25

package com.searchingfool.justscope

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Logs the hold that opened the overlay (photo reference only). */
internal fun logReviewHold(p: ReviewPhoto) =
    DiagnosticsLog.info(Hold.REVIEW_PHOTO.event, mapOf("photo" to ReviewRules.ref(p.id), "source" to "screen"))

/** The setup details of [p], shown while a finger holds the photo. */
@Composable
internal fun ReviewSetupOverlay(lib: ReviewLibrary, p: ReviewPhoto, modifier: Modifier = Modifier) {
    var info by remember(p.id) { mutableStateOf<ReviewLibrary.Info?>(null) }
    var failed by remember(p.id) { mutableStateOf(false) }
    LaunchedEffect(p.id) {
        val r = withContext(Dispatchers.IO) { runCatching { lib.info(p) } }
        r.onSuccess { info = it }.onFailure { e ->
            failed = true
            DiagnosticsLog.error("hold.review_photo_failed", mapOf("code" to "HOLD_DETAILS_FAILED", "photo" to ReviewRules.ref(p.id)), e)
        }
    }
    val locale = java.util.Locale.getDefault()
    Column(modifier.fillMaxWidth().padding(10.dp).background(Color(0xE6000000), RoundedCornerShape(10.dp)).padding(12.dp)
        .testTag("review-hold-details")) {
        Text(stringResource(R.string.hold_details_title), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        row(stringResource(R.string.hold_details_when),
            java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.SHORT, locale).format(java.util.Date(p.takenMs)))
        val i = info
        when {
            failed -> Text(stringResource(R.string.review_no_setup), color = Color.LightGray, fontSize = 13.sp)
            i == null -> Text("…", color = Color.LightGray, fontSize = 13.sp)
            else -> {
                i.record.caption?.let { Text(it, color = Color.White, fontSize = 13.sp, maxLines = 3, modifier = Modifier.padding(vertical = 2.dp)) }
                if (!i.record.hasSetup) Text(stringResource(R.string.review_no_setup), color = Color.LightGray, fontSize = 13.sp)
                else {
                    i.record.setupRows.forEach { (k, v) -> row(k, v) }
                    i.record.framing.forEach { Text(it, color = Color.White, fontSize = 13.sp, maxLines = 2) }
                }
                row(stringResource(R.string.hold_details_location), stringResource(if (i.position != null) R.string.review_yes else R.string.review_no))
                val geo = i.record.geoFields
                ReviewFormat.field(geo["aimHeadingDeg"], 0, locale)?.let {
                    row(stringResource(R.string.review_direction), stringResource(
                        if (geo["aimHeadingReference"] == "true") R.string.review_direction_true else R.string.review_direction_magnetic, it))
                }
                geo["aimElevationDeg"]?.toDoubleOrNull()?.let {
                    row(stringResource(R.string.review_elevation), stringResource(if (it >= 0) R.string.review_elevation_up else R.string.review_elevation_down,
                        ReviewFormat.fixed(kotlin.math.abs(it), 1, locale)))
                }
            }
        }
    }
}

@Composable
private fun row(k: String, v: String) {
    Row(Modifier.padding(vertical = 1.dp)) {
        Text(k, color = Color.LightGray, fontSize = 13.sp, maxLines = 1, modifier = Modifier.width(120.dp))
        Text(v, color = Color.White, fontSize = 13.sp, maxLines = 2)
    }
}
