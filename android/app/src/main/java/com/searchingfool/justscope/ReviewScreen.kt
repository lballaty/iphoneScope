// File: android/app/src/main/java/com/searchingfool/justscope/ReviewScreen.kt
// Description: Last-photo review (counterpart of the iPhone app's ReviewView.swift): opens from the thumbnail
//              beside the shutter and shows the saved photo either whole ("Fit") or its centre at full
//              resolution ("Centre 100%"), which is where focus and sharpening are judged. Buttons: Open in
//              Gallery, Share, Close. Loading runs off the main thread; a photo that cannot be read says so and
//              is logged with its reference.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Rect
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

object ReviewLoader {
    /** The whole photo, decoded at about [maxSide] pixels on its longer side. */
    fun fit(context: Context, uri: Uri, maxSide: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSide) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        return context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) }
    }

    /** The centre [w] x [h] pixels of the photo at full resolution (saved photos are upright). */
    fun centre(context: Context, uri: Uri, w: Int, h: Int): Bitmap? =
        context.contentResolver.openInputStream(uri)?.use { s ->
            val dec = BitmapRegionDecoder.newInstance(s) ?: return null
            try {
                val cw = minOf(w, dec.width); val ch = minOf(h, dec.height)
                val l = (dec.width - cw) / 2; val t = (dec.height - ch) / 2
                dec.decodeRegion(Rect(l, t, l + cw, t + ch), null)
            } finally {
                dec.recycle()
            }
        }
}

@Composable
fun ReviewScreen(uri: Uri, onClose: () -> Unit) {
    val context = LocalContext.current
    var centre by remember { mutableStateOf(false) }
    var bitmap by remember { mutableStateOf<Bitmap?>(null) }
    var failed by remember { mutableStateOf(false) }
    val density = LocalDensity.current

    Column(Modifier.fillMaxSize().background(Color.Black).systemBarsPadding().testTag("review")) {
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            val wPx = with(density) { maxWidth.roundToPx() }; val hPx = with(density) { maxHeight.roundToPx() }
            LaunchedEffect(uri, centre, wPx, hPx) {
                failed = false
                bitmap = withContext(Dispatchers.IO) {
                    try {
                        if (centre) ReviewLoader.centre(context, uri, wPx, hPx) else ReviewLoader.fit(context, uri, maxOf(wPx, hPx))
                    } catch (e: Exception) {
                        DiagnosticsLog.error("review.load_failed", mapOf("code" to "REVIEW_LOAD_FAILED", "centre" to centre), e)
                        null
                    }
                }
                failed = bitmap == null
                DiagnosticsLog.info("review.show", mapOf("centre" to centre, "loaded" to !failed,
                    "size" to bitmap?.let { "${it.width}x${it.height}" }))
            }
            val b = bitmap
            if (b != null) {
                Image(b.asImageBitmap(), contentDescription = stringResource(R.string.last_photo),
                    contentScale = if (centre) ContentScale.None else ContentScale.Fit,
                    modifier = Modifier.fillMaxSize().testTag("review-image"))
            } else if (failed) {
                Text(stringResource(R.string.photo_not_loaded), color = Color.White)
            }
        }
        Row(Modifier.fillMaxWidth().padding(10.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
            ReviewButton(stringResource(if (centre) R.string.fit else R.string.centre_100), "review-zoom") { centre = !centre }
            ReviewButton(stringResource(R.string.open_gallery), "review-gallery") {
                runCatching {
                    context.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "image/jpeg")
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                }.onFailure { DiagnosticsLog.warn("review.gallery_failed", mapOf("message" to it.message)) }
            }
            ReviewButton(stringResource(R.string.share), "review-share") {
                context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("image/jpeg")
                    .putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null))
            }
            ReviewButton(stringResource(R.string.close), "review-close", onClose)
        }
    }
}

@Composable
private fun ReviewButton(label: String, tag: String, onClick: () -> Unit) {
    Text(label, color = Color.White, fontSize = 13.sp,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).border(1.dp, Color(0xFF8E8E93), RoundedCornerShape(8.dp))
            .clickable(onClick = onClick).padding(horizontal = 10.dp, vertical = 6.dp).testTag(tag))
}
