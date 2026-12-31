// File: android/app/src/main/java/com/searchingfool/justscope/ReviewStretch.kt
// Description: Stretch for faint star stacks in Review (E8, Design/Stretch.md; the iPhone's Review/ReviewStretchView.swift):
//              Review → a Stack, long stack / Long exposure or star-trail photo → ⋯ → Stretch… opens a preview with Black
//              point, Midtones, White point, Flatten background, Auto (from the histogram) and Reset; Save as copy writes a
//              NEW JPEG (quality 95) beside the original, named like it with "-stretch", carrying its EXIF (orientation 1)
//              and XMP with justscope:stretch = the parameters. The original is never written. Source: a 16-bit TIFF with
//              the same name in the same folder when there is one (Tiff16), else the photo itself. The maths is
//              StretchMath (unit-tested); this file reads, previews (a copy at most 1024 px), saves and checks.
//              Logged ("review.stretch_*"): open (source, size, mode), Auto (median, MADn and the values), save (values,
//              the new photo, bytes, ms) and the save check (the original unchanged: same bytes and modification date; the
//              copy reads back at its size), every failure with its reason.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18/E8)
// Created: 2026-12-30

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Environment
import android.os.SystemClock
import android.provider.MediaStore
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.exifinterface.media.ExifInterface
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException

/** The blocking work of Stretch (call off the main thread). */
internal object StretchWork {
    /** What Stretch works from: the small copy (preview, Auto, background) and where the full picture comes from. */
    class Opened(val small: Triple<FloatArray, Int, Int>, val tiff: Uri?, val fullW: Int, val fullH: Int, val mode: String)

    private fun mode(fields: Map<String, String>): String {
        fields["mode"]?.let { return it }
        val setup = fields["setup"] ?: return "unknown"
        val o = try { org.json.JSONObject(setup) } catch (e: Exception) { return "unknown" }
        val record = o.optString("record", "")
        return when {
            o.optBoolean("starTrails", false) || record.startsWith("justScope Star trails") -> "StarTrails"
            record.startsWith("justScope Long exposure") -> "LongExposure"
            record.startsWith("justScope Long stack") -> "LongStack"
            else -> o.optJSONObject("settings")?.optString("shootMode") ?: "unknown"
        }
    }

    /** Is Stretch offered for [p] (its XMP read from the photo's header only)? */
    fun offered(context: Context, p: ReviewPhoto): Boolean = try {
        val xmp = context.contentResolver.openInputStream(Uri.parse(p.uri))?.use { ReviewMetadata.readXmp(it) }
        StretchMath.offered(ReviewMetadata.fields(xmp))
    } catch (e: Exception) {
        DiagnosticsLog.warn("review.stretch_offer_unknown", mapOf("photo" to ReviewRules.ref(p.id), "exception" to e.javaClass.simpleName))
        false
    }

    /** A 16-bit TIFF with the photo's name beside it (MediaStore Files, same folder), or null. */
    fun findTiff(context: Context, p: ReviewPhoto): Uri? {
        val name = p.name ?: return null
        val path = p.relativePath ?: return null
        val names = StretchMath.tiffNames(name)
        val collection = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val where = "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} IN (${names.joinToString(",") { "?" }})"
        return try {
            context.contentResolver.query(collection, arrayOf(MediaStore.MediaColumns._ID), where, arrayOf(path) + names, null)?.use { c ->
                if (c.moveToFirst()) android.content.ContentUris.withAppendedId(collection, c.getLong(0)) else null
            }
        } catch (e: Exception) {
            DiagnosticsLog.warn("review.stretch_tiff_search_failed", mapOf("photo" to ReviewRules.ref(p.id), "exception" to e.javaClass.simpleName))
            null
        }
    }

    private fun readTiff(context: Context, uri: Uri): Tiff16.Image =
        Tiff16.read(context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: throw IOException("the TIFF could not be read"))

    /** The photo upright at full size ([sample] > 1: smaller), as ARGB. */
    private fun decodeUpright(context: Context, p: ReviewPhoto, sample: Int): Triple<IntArray, Int, Int> {
        val open = { context.contentResolver.openInputStream(Uri.parse(p.uri)) }
        val raw = open()?.use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample }) }
            ?: throw IOException("the photo could not be decoded")
        val b = ReviewLoader.upright(raw, ReviewLoader.readOrientation(open))
        val px = IntArray(b.width * b.height)
        b.getPixels(px, 0, b.width, 0, 0, b.width, b.height)
        val out = Triple(px, b.width, b.height)
        b.recycle()
        return out
    }

    fun open(context: Context, p: ReviewPhoto): Opened {
        val t0 = SystemClock.elapsedRealtime()
        val xmp = context.contentResolver.openInputStream(Uri.parse(p.uri))?.use { ReviewMetadata.readXmp(it) }
        val mode = mode(ReviewMetadata.fields(xmp))
        var tiffUri = findTiff(context, p)
        var opened: Opened? = null
        if (tiffUri != null) {
            try {
                val t = readTiff(context, tiffUri)
                opened = Opened(StretchMath.smallFrom16(t.rgb16, t.w, t.h), tiffUri, t.w, t.h, mode)
            } catch (e: Exception) {
                DiagnosticsLog.warn("review.stretch_tiff_unreadable", mapOf("photo" to ReviewRules.ref(p.id), "why" to e.message,
                    "line" to "stretch: the 16-bit TIFF beside ${ReviewRules.ref(p.id)} could not be read (${e.message}); using the photo"))
                tiffUri = null
            }
        }
        if (opened == null) {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            context.contentResolver.openInputStream(Uri.parse(p.uri))?.use { BitmapFactory.decodeStream(it, null, bounds) }
            if (bounds.outWidth <= 0) throw IOException("the photo could not be read")
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= StretchMath.AUTO_LONG_SIDE) sample *= 2
            val (px, w, h) = decodeUpright(context, p, sample)
            val (fw, fh) = ReviewLoader.uprightSize(bounds.outWidth, bounds.outHeight,
                ReviewLoader.readOrientation { context.contentResolver.openInputStream(Uri.parse(p.uri)) })
            opened = Opened(StretchMath.smallFromArgb(px, w, h), null, fw, fh, mode)
        }
        DiagnosticsLog.info("review.stretch_open", mapOf("photo" to ReviewRules.ref(p.id), "ms" to SystemClock.elapsedRealtime() - t0,
            "line" to "stretch open ${ReviewRules.ref(p.id)}: source ${StretchMath.sourceName(tiffUri != null)} ${opened.fullW}x${opened.fullH}, mode $mode"))
        return opened
    }

    /** The preview: the small copy stretched (a new bitmap). */
    fun preview(o: Opened, bg: StretchMath.Background?, p: StretchParams): Bitmap {
        val (f, w, h) = o.small
        val copy = f.copyOf()
        StretchMath.applyAll(copy, w, h, p, bg)
        return Bitmap.createBitmap(StretchMath.toArgb(copy), w, h, Bitmap.Config.ARGB_8888)
    }

    /** Auto: the histogram of the small copy after flattening (when on). */
    fun auto(o: Opened, bg: StretchMath.Background?, flatten: Double, ref: String): StretchParams {
        val (f, w, h) = o.small
        val copy = f.copyOf()
        if (flatten > 0 && bg != null) StretchMath.flatten(copy, w, h, flatten, bg)
        val hist = StretchMath.histogram(copy)
        val p = StretchMath.auto(hist, flatten)
        DiagnosticsLog.info("review.stretch_auto", mapOf("line" to StretchMath.autoLine(ref, hist, p)))
        return p
    }

    private fun modifiedS(context: Context, uri: Uri): Long = try {
        context.contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.DATE_MODIFIED), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getLong(0) else -1L
        } ?: -1L
    } catch (e: Exception) { -1L }

    private fun nameTaken(context: Context, relativePath: String, name: String): Boolean = try {
        context.contentResolver.query(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), arrayOf(MediaStore.MediaColumns._ID),
            "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} = ?", arrayOf(relativePath, name), null)?.use { it.count > 0 } ?: false
    } catch (e: Exception) { false }

    /** Renders the stretch at full size and saves it as a new photo beside the original. Returns the copy's URI. */
    fun save(context: Context, lib: ReviewLibrary, p: ReviewPhoto, o: Opened, params: StretchParams): Uri {
        val t0 = SystemClock.elapsedRealtime()
        val c = params.clamped()
        val original = context.contentResolver.openInputStream(Uri.parse(p.uri))?.use { it.readBytes() } ?: throw IOException("the photo could not be read")
        val bytesBefore = lib.currentBytes(p)
        val modifiedBefore = modifiedS(context, Uri.parse(p.uri))
        val (argb, w, h) = if (o.tiff != null) {
            val t = readTiff(context, o.tiff)
            val bg = if (c.flatten > 0) StretchMath.backgroundOf(StretchMath.smallFrom16(t.rgb16, t.w, t.h)) else null
            Triple(StretchMath.apply16(t.rgb16, t.w, t.h, c, bg), t.w, t.h)
        } else {
            val (px, pw, ph) = decodeUpright(context, p, 1)
            val bg = if (c.flatten > 0) StretchMath.backgroundOf(StretchMath.smallFromArgb(px, pw, ph)) else null
            StretchMath.applyArgb(px, pw, ph, c, bg)
            Triple(px, pw, ph)
        }
        val jpeg = encode(context, argb, w, h, original, c)
        val relativePath = p.relativePath ?: PhotoNaming.relativePath(context, Environment.DIRECTORY_PICTURES)
        val name = StretchMath.copyName(p.name ?: "justScope.jpg") { nameTaken(context, relativePath, it) }
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            put(MediaStore.Images.Media.RELATIVE_PATH, relativePath)
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw IOException("gallery refused a new photo entry")
        try {
            resolver.openOutputStream(uri)?.use { it.write(jpeg) } ?: throw IOException("could not open the copy for writing")
            values.clear(); values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        DiagnosticsLog.info("review.stretch_save", mapOf("photo" to ReviewRules.ref(p.id), "uri" to uri.toString(), "ms" to SystemClock.elapsedRealtime() - t0,
            "line" to "stretch save ${ReviewRules.ref(p.id)}: ${c.text}, new photo $name, jpeg ${jpeg.size} bytes, ${SystemClock.elapsedRealtime() - t0} ms, source ${StretchMath.sourceName(o.tiff != null)}"))
        // The check: the original is exactly as before, the copy reads back at its size.
        val bytesAfter = lib.currentBytes(p)
        val modifiedAfter = modifiedS(context, Uri.parse(p.uri))
        val back = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, back) }
        val ok = bytesAfter == bytesBefore && modifiedAfter == modifiedBefore && back.outWidth == w && back.outHeight == h
        val line = "stretch save check: original ${if (bytesAfter == bytesBefore && modifiedAfter == modifiedBefore) "unchanged" else "CHANGED"} " +
            "($bytesAfter bytes, ${if (modifiedAfter == modifiedBefore) "same modification date" else "modified $modifiedBefore -> $modifiedAfter"}) " +
            "and the copy reads back ${back.outWidth}x${back.outHeight} (expected ${w}x$h)"
        if (ok) DiagnosticsLog.info("review.stretch_save_check", mapOf("photo" to ReviewRules.ref(p.id), "result" to "PASS", "line" to line))
        else DiagnosticsLog.error("review.stretch_save_check", mapOf("code" to "LOG_SELF_CHECK", "photo" to ReviewRules.ref(p.id), "result" to "FAIL", "line" to line))
        return uri
    }

    /** [argb] as a JPEG (95) with [original]'s EXIF (orientation 1) and XMP plus justscope:stretch. */
    private fun encode(context: Context, argb: IntArray, w: Int, h: Int, original: ByteArray, p: StretchParams): ByteArray {
        val bmp = Bitmap.createBitmap(argb, w, h, Bitmap.Config.ARGB_8888)
        val tmp = File.createTempFile("review-stretch-", ".jpg", context.cacheDir)
        try {
            tmp.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, 95, it) }
            bmp.recycle()
            val src = ExifInterface(ByteArrayInputStream(original))
            val out = ExifInterface(tmp.absolutePath)
            EditWork.COPIED_TAGS.forEach { t -> src.getAttribute(t)?.let { v -> runCatching { out.setAttribute(t, v) } } }
            out.setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL.toString())
            out.saveAttributes()
            val bytes = tmp.readBytes()
            val xmp = StretchMath.xmpWithStretch(ReviewMetadata.readXmp(ByteArrayInputStream(original)), p.text)
            if (xmp == null) {
                DiagnosticsLog.warn("review.stretch_record", mapOf("line" to "stretch: the original's XMP has no rdf:Description to add the stretch to; copy keeps it as it was"))
                return ReviewMetadata.readXmp(ByteArrayInputStream(original))?.let { Captions.insertXmp(bytes, it) } ?: bytes
            }
            return Captions.insertXmp(bytes, xmp)
        } finally {
            if (!bmp.isRecycled) bmp.recycle()
            tmp.delete()
        }
    }
}

/** The Stretch screen. [onClose] gets true after a copy was saved (the library reloads). */
@Composable
fun ReviewStretchScreen(lib: ReviewLibrary, photo: ReviewPhoto, onClose: (Boolean) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var opened by remember { mutableStateOf<StretchWork.Opened?>(null) }
    var bg by remember { mutableStateOf<StretchMath.Background?>(null) }
    var params by remember { mutableStateOf(StretchParams.NEUTRAL) }
    var preview by remember { mutableStateOf<Bitmap?>(null) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    val ref = ReviewRules.ref(photo.id)

    LaunchedEffect(photo.id) {
        val r = withContext(Dispatchers.IO) {
            try { Result.success(StretchWork.open(context, photo)) } catch (t: Throwable) {
                if (t is Error && t !is OutOfMemoryError) throw t
                Result.failure(t)
            }
        }
        r.onSuccess { o ->
            opened = o
            bg = withContext(Dispatchers.Default) { StretchMath.backgroundOf(o.small) }
        }.onFailure { t ->
            problem = if (t is OutOfMemoryError) context.getString(R.string.review_out_of_memory).also {
                DiagnosticsLog.error("review.stretch_open_failed", mapOf("code" to "REVIEW_OUT_OF_MEMORY", "photo" to ref))
            } else context.getString(R.string.stretch_open_failed,
                DiagnosticsLog.error("review.stretch_open_failed", mapOf("code" to "REVIEW_STRETCH_OPEN_FAILED", "photo" to ref), t))
        }
    }
    LaunchedEffect(opened, bg, params) {
        val o = opened ?: return@LaunchedEffect
        delay(40)   // a slider drag sends many values: draw the latest
        val p = params; val b = bg
        val bmp = withContext(Dispatchers.Default) {
            try { StretchWork.preview(o, b, p) } catch (t: Throwable) {
                if (t is Error && t !is OutOfMemoryError) throw t
                DiagnosticsLog.error("review.stretch_preview_failed", mapOf("code" to "REVIEW_PREVIEW_FAILED", "photo" to ref, "params" to p.text), t)
                null
            }
        }
        if (bmp != null) preview = bmp
    }

    fun cancel() {
        DiagnosticsLog.info("review.stretch_cancelled", mapOf("photo" to ref, "params" to params.text))
        onClose(false)
    }
    BackHandler(enabled = !busy) { cancel() }

    Box(Modifier.fillMaxSize().testTag("review-stretch")) {
        Column(Modifier.fillMaxSize()) {
            ReviewTopBar(stringResource(R.string.stretch_title), left = {
                BarTextButton(stringResource(R.string.cancel), "stretch-cancel", enabled = !busy) { cancel() }
            }, right = {
                BarTextButton(stringResource(R.string.stretch_save), "stretch-save", enabled = opened != null && !busy && !params.isNeutral, maxWidth = 120.dp) {
                    val o = opened ?: return@BarTextButton
                    problem = null; busy = true
                    val p = params
                    scope.launch {
                        val error = withContext(Dispatchers.Default) {
                            try { StretchWork.save(context, lib, photo, o, p); null } catch (t: Throwable) {
                                if (t is Error && t !is OutOfMemoryError) throw t
                                if (t is OutOfMemoryError) context.getString(R.string.review_out_of_memory).also {
                                    DiagnosticsLog.error("review.stretch_save_failed", mapOf("code" to "REVIEW_OUT_OF_MEMORY", "photo" to ref, "params" to p.text))
                                } else context.getString(R.string.stretch_failed, AppLanguage.cause(context, t)).also {
                                    DiagnosticsLog.error("review.stretch_save_failed", mapOf("code" to "REVIEW_STRETCH_SAVE_FAILED", "photo" to ref, "params" to p.text), t)
                                }
                            }
                        }
                        busy = false
                        if (error == null) onClose(true) else problem = error
                    }
                }
            })
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                val previewH = maxHeight * 0.42f
                Column(Modifier.fillMaxSize()) {
                    Box(Modifier.fillMaxWidth().height(previewH).background(th.background), contentAlignment = Alignment.Center) {
                        val b = preview
                        if (b != null) Image(b.asImageBitmap(), null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize().testTag("stretch-preview"))
                        else if (problem == null) CircularProgressIndicator(color = th.text)
                    }
                    Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp).testTag("stretch-controls")) {
                        problem?.let { Text(it, color = ReviewRed, fontSize = 13.sp, modifier = Modifier.padding(top = 6.dp).testTag("stretch-problem")) }
                        opened?.let { o ->
                            Text(stringResource(if (o.tiff != null) R.string.stretch_source_tiff else R.string.stretch_source_photo), color = ReviewGrey,
                                fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp).testTag("stretch-source"))
                        }
                        EditSlider(stringResource(R.string.stretch_black), "", params.black, 0.0, 0.5, 0.001, "stretch-black") { params = params.copy(black = it).clamped() }
                        EditSlider(stringResource(R.string.stretch_mid), "", params.mid, 0.001, 0.999, 0.001, "stretch-mid") { params = params.copy(mid = it).clamped() }
                        EditSlider(stringResource(R.string.stretch_white), "", params.white, 0.5, 1.0, 0.001, "stretch-white") { params = params.copy(white = it).clamped() }
                        EditSlider(stringResource(R.string.stretch_flatten), "", params.flatten, 0.0, 1.0, 0.05, "stretch-flatten") { params = params.copy(flatten = it).clamped() }
                        Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            BarTextButton(stringResource(R.string.stretch_auto), "stretch-auto", enabled = opened != null && !busy) {
                                val o = opened ?: return@BarTextButton
                                val flatten = params.flatten
                                scope.launch { params = withContext(Dispatchers.Default) { StretchWork.auto(o, bg, flatten, ref) } }
                            }
                            BarTextButton(stringResource(R.string.stretch_reset), "stretch-reset", enabled = !params.isNeutral && !busy) {
                                params = StretchParams.NEUTRAL
                                DiagnosticsLog.info("review.stretch_reset", mapOf("photo" to ref))
                            }
                        }
                    }
                }
            }
        }
        if (busy) {
            Column(Modifier.align(Alignment.Center).clip(RoundedCornerShape(10.dp)).background(th.panel.copy(alpha = 0.9f)).padding(20.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                CircularProgressIndicator(color = th.text)
                Text(stringResource(R.string.stretch_saving), color = th.text, fontSize = 14.sp, modifier = Modifier.padding(top = 8.dp))
            }
        }
    }
}
