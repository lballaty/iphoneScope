// File: android/app/src/main/java/com/searchingfool/justscope/ReviewEdit.kt
// Description: The review module's editor (counterpart of the iPhone app's Review/ReviewEditView.swift and the
//              save/revert parts of ReviewPhotoLibrary.swift, branch release/build6): a live preview (at most
//              1600 px, computed off the main thread) with crop, straighten, exposure, temperature, tint, haze,
//              scope vignette, colour fringe, sharpening and noise reduction (PhotoEditPipeline).
//              Android has no Photos-style editable adjustments, so: before the first save the untouched photo is
//              copied to app storage (filesDir/review/originals/<id>) and the settings are kept beside it
//              (<id>.edit.json); Save renders the original at full size with the settings and writes the JPEG over
//              the gallery photo (the app's own photos directly, other apps' photos after the system asks),
//              keeping its EXIF (camera, time, GPS, caption) and its XMP setup record; reopening Edit starts from
//              the original with the same settings; "Revert to Original" (asks first) writes the original back and
//              removes the kept copy. A save is read back and checked (self-check line in the log on mismatch).
//              Memory: a 12 MP photo is processed in place in one pixel array; bitmaps are released as soon as
//              their pixels are copied; OutOfMemoryError is caught, logged and shown.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb review worker, android-review)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c): COPIED_TAGS and EditSlider internal (Stretch uses them, E8)

package com.searchingfool.justscope

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.SystemClock
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.exifinterface.media.ExifInterface
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException
import kotlin.math.roundToInt

/** The blocking work of Edit and Revert (call off the main thread). */
object EditWork {
    /** EXIF kept when the edited photo is written: camera, time, exposure, lens, caption, credits; plus every GPS tag. */
    internal val COPIED_TAGS: List<String> by lazy {
        val base = listOf(
            ExifInterface.TAG_MAKE, ExifInterface.TAG_MODEL, ExifInterface.TAG_SOFTWARE, ExifInterface.TAG_DATETIME,
            ExifInterface.TAG_DATETIME_ORIGINAL, ExifInterface.TAG_DATETIME_DIGITIZED, ExifInterface.TAG_OFFSET_TIME,
            ExifInterface.TAG_OFFSET_TIME_ORIGINAL, ExifInterface.TAG_OFFSET_TIME_DIGITIZED, ExifInterface.TAG_SUBSEC_TIME,
            ExifInterface.TAG_SUBSEC_TIME_ORIGINAL, ExifInterface.TAG_SUBSEC_TIME_DIGITIZED, ExifInterface.TAG_EXPOSURE_TIME,
            ExifInterface.TAG_F_NUMBER, ExifInterface.TAG_PHOTOGRAPHIC_SENSITIVITY, ExifInterface.TAG_FOCAL_LENGTH,
            ExifInterface.TAG_FOCAL_LENGTH_IN_35MM_FILM, ExifInterface.TAG_EXPOSURE_BIAS_VALUE, ExifInterface.TAG_EXPOSURE_PROGRAM,
            ExifInterface.TAG_METERING_MODE, ExifInterface.TAG_WHITE_BALANCE, ExifInterface.TAG_FLASH, ExifInterface.TAG_APERTURE_VALUE,
            ExifInterface.TAG_SHUTTER_SPEED_VALUE, ExifInterface.TAG_DIGITAL_ZOOM_RATIO, ExifInterface.TAG_LENS_MAKE,
            ExifInterface.TAG_LENS_MODEL, ExifInterface.TAG_IMAGE_DESCRIPTION, ExifInterface.TAG_USER_COMMENT,
            ExifInterface.TAG_ARTIST, ExifInterface.TAG_COPYRIGHT,
        )
        val gps = ExifInterface::class.java.fields.filter {
            java.lang.reflect.Modifier.isStatic(it.modifiers) && it.name.startsWith("TAG_GPS_") && it.type == String::class.java
        }.map { it.get(null) as String }
        (base + gps).distinct()
    }

    fun start(lib: ReviewLibrary, p: ReviewPhoto): EditStart {
        val s = EditStart.decide(lib.originals.hasOriginal(p.id), lib.originals.readSidecar(p.id), lib.currentBytes(p))
        DiagnosticsLog.info("review.edit_open", mapOf("photo" to ReviewRules.ref(p.id), "from_original" to s.fromOriginal,
            "edits" to s.edits.summary, "changed_elsewhere" to s.changedElsewhere, "own" to p.owned))
        return s
    }

    /** The full EXIF orientation (1–8): mirrored forms too, which Flip picture writes (review E13 2026-12-27). */
    private fun orientationOf(read: () -> java.io.InputStream?): Int = ReviewLoader.readOrientation(read)

    /** The upright picture for the preview, at most 1600 px on its long side. */
    fun previewSource(context: Context, lib: ReviewLibrary, p: ReviewPhoto, start: EditStart): EditedImage {
        val t0 = SystemClock.elapsedRealtime()
        val open: () -> java.io.InputStream? = if (start.fromOriginal) ({ lib.originals.original(p.id).inputStream() })
            else ({ context.contentResolver.openInputStream(Uri.parse(p.uri)) })
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        open()?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0) throw IOException("the photo could not be read")
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= PhotoEditPipeline.PREVIEW_LONG_SIDE) sample *= 2
        val raw = open()?.use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample }) }
            ?: throw IOException("the photo could not be decoded")
        val b = ReviewLoader.upright(raw, orientationOf(open))
        val w = b.width; val h = b.height
        val px = IntArray(w * h)
        b.getPixels(px, 0, w, 0, 0, w, h)
        b.recycle()
        val small = PhotoEditPipeline.downscale(px, w, h, PhotoEditPipeline.PREVIEW_LONG_SIDE)
        DiagnosticsLog.info("review.edit_preview", mapOf("photo" to ReviewRules.ref(p.id), "original_px" to "${bounds.outWidth}x${bounds.outHeight}",
            "preview_px" to "${small.w}x${small.h}", "sample" to sample, "ms" to SystemClock.elapsedRealtime() - t0))
        return small
    }

    /** Decodes [jpeg] upright and applies [edits] at full size. The pixel array is changed in place. */
    private fun render(lib: ReviewLibrary, jpeg: ByteArray, edits: PhotoEdits): EditedImage {
        val raw = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size) ?: throw IOException("the original could not be decoded")
        // Upright with the mirror applied too, so the saved edit (written with orientation 1) is the picture as shown.
        val b = ReviewLoader.upright(raw, ReviewLoader.readOrientation { ByteArrayInputStream(jpeg) })
        val w = b.width; val h = b.height
        val px = IntArray(w * h)
        b.getPixels(px, 0, w, 0, 0, w, h)
        b.recycle()
        return PhotoEditPipeline.apply(px, w, h, edits)
    }

    /** [edited] as a JPEG carrying [original]'s EXIF (upright) and XMP. */
    private fun encode(context: Context, edited: EditedImage, original: ByteArray): ByteArray {
        val bmp = Bitmap.createBitmap(edited.px, edited.w, edited.h, Bitmap.Config.ARGB_8888)
        val tmp = File.createTempFile("review-edit-", ".jpg", context.cacheDir)
        try {
            tmp.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, 95, it) }
            bmp.recycle()
            val src = ExifInterface(ByteArrayInputStream(original))
            val out = ExifInterface(tmp.absolutePath)
            COPIED_TAGS.forEach { t -> src.getAttribute(t)?.let { v -> runCatching { out.setAttribute(t, v) } } }
            out.setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL.toString())
            out.saveAttributes()
            val bytes = tmp.readBytes()
            val xmp = ReviewMetadata.readXmp(ByteArrayInputStream(original))
            return if (xmp != null) Captions.insertXmp(bytes, xmp) else bytes
        } finally {
            if (!bmp.isRecycled) bmp.recycle()
            tmp.delete()
        }
    }

    /**
     * Saves [edits]: keeps the untouched original first (if not kept yet, or the photo changed elsewhere), renders
     * it at full size, writes the result over the gallery photo and the settings beside the original. Throws on
     * failure (SecurityException when the app may not write the photo); the gallery photo is put back on a write
     * failure. Returns the bytes written.
     */
    fun save(context: Context, lib: ReviewLibrary, p: ReviewPhoto, start: EditStart, edits: PhotoEdits): Int {
        val t0 = SystemClock.elapsedRealtime()
        if (!start.fromOriginal) {
            val n = context.contentResolver.openInputStream(Uri.parse(p.uri))?.use { lib.originals.keep(p.id, it) }
                ?: throw IOException("could not read the photo to keep its original")
            DiagnosticsLog.info("review.original_kept", mapOf("photo" to ReviewRules.ref(p.id), "bytes" to n, "replaced" to start.changedElsewhere))
        }
        val original = lib.originals.readOriginal(p.id)
        if (edits.clamped().isNeutral) {
            // Nothing to apply: the same as Revert.
            lib.overwrite(p, original)
            lib.originals.remove(p.id)
            DiagnosticsLog.info("review.save", mapOf("photo" to ReviewRules.ref(p.id), "edits" to "no edits", "result" to "original restored",
                "bytes" to original.size, "ms" to SystemClock.elapsedRealtime() - t0))
            return original.size
        }
        val rendered = render(lib, original, edits)
        val outW = rendered.w; val outH = rendered.h
        val out = encode(context, rendered, original)
        try {
            lib.overwrite(p, out)
        } catch (e: Exception) {
            // The photo may be half written: put the original back (best effort), then report.
            val restored = runCatching { lib.overwrite(p, original) }.isSuccess
            DiagnosticsLog.warn("review.save_write_failed", mapOf("photo" to ReviewRules.ref(p.id), "restored" to restored,
                "exception" to e.javaClass.simpleName))
            throw e
        }
        lib.originals.writeSidecar(p.id, EditSidecar(edits.clamped(), out.size.toLong()))
        DiagnosticsLog.info("review.save", mapOf("photo" to ReviewRules.ref(p.id), "edits" to edits.summary, "px" to "${outW}x$outH",
            "bytes" to out.size, "ms" to SystemClock.elapsedRealtime() - t0))
        checkSaved(context, lib, p, out.size.toLong(), original, edits)
        return out.size
    }

    /** Self-check: the gallery photo has the written size, the settings read back, and the metadata survived. */
    private fun checkSaved(context: Context, lib: ReviewLibrary, p: ReviewPhoto, written: Long, original: ByteArray, edits: PhotoEdits) {
        val problems = mutableListOf<String>()
        val now = lib.currentBytes(p)
        if (now != written) problems += "gallery photo has $now bytes, $written written"
        val back = lib.originals.readSidecar(p.id)
        if (back?.edits != edits.clamped()) problems += "settings read back as ${back?.edits?.summary ?: "none"}"
        try {
            val before = ExifInterface(ByteArrayInputStream(original))
            val after = context.contentResolver.openInputStream(Uri.parse(p.uri))?.use { it.readBytes() } ?: ByteArray(0)
            val ex = ExifInterface(ByteArrayInputStream(after))
            if ((before.latLong != null) != (ex.latLong != null)) problems += "GPS position not kept"
            if (before.getAttribute(ExifInterface.TAG_IMAGE_DESCRIPTION) != ex.getAttribute(ExifInterface.TAG_IMAGE_DESCRIPTION)) problems += "caption not kept"
            val xBefore = ReviewMetadata.readXmp(ByteArrayInputStream(original)); val xAfter = ReviewMetadata.readXmp(ByteArrayInputStream(after))
            if (xBefore != xAfter) problems += "XMP not kept"
        } catch (e: Exception) {
            problems += "metadata could not be read back (${e.javaClass.simpleName})"
        }
        if (problems.isEmpty()) DiagnosticsLog.info("review.save_check", mapOf("photo" to ReviewRules.ref(p.id), "result" to "matches"))
        else DiagnosticsLog.error("review.save_check", mapOf("code" to "LOG_SELF_CHECK", "photo" to ReviewRules.ref(p.id), "problems" to problems.joinToString("; ")))
    }

    /** Writes the kept original back over the gallery photo and removes the kept copy and settings. */
    fun revert(lib: ReviewLibrary, p: ReviewPhoto) {
        val t0 = SystemClock.elapsedRealtime()
        if (!lib.originals.hasOriginal(p.id)) throw IOException("no original is kept for this photo")
        val original = lib.originals.readOriginal(p.id)
        lib.overwrite(p, original)
        val removed = lib.originals.remove(p.id)
        val now = lib.currentBytes(p)
        if (now != original.size.toLong()) {
            DiagnosticsLog.error("review.revert_check", mapOf("code" to "LOG_SELF_CHECK", "photo" to ReviewRules.ref(p.id),
                "problems" to "gallery photo has $now bytes, original ${original.size}"))
        }
        DiagnosticsLog.info("review.revert", mapOf("photo" to ReviewRules.ref(p.id), "bytes" to original.size, "kept_files_removed" to removed,
            "ms" to SystemClock.elapsedRealtime() - t0))
    }
}

/** Edit and Revert with the gallery's permission and the user-visible outcome. */
internal object EditFlow {
    /** Runs [work] once the app may write [p]: own photos at once, other apps' photos after the system asks. */
    fun withWriteAccess(context: Context, lib: ReviewLibrary, p: ReviewPhoto, launchSender: SenderLauncher, onRefused: (String) -> Unit, work: () -> Unit) {
        if (lib.canWrite(p)) { work(); return }
        val sender = try { lib.writeRequest(p) } catch (e: Exception) {
            DiagnosticsLog.error("review.write_request_failed", mapOf("code" to "REVIEW_WRITE_REQUEST_FAILED", "photo" to ReviewRules.ref(p.id)), e)
            onRefused(context.getString(R.string.review_write_refused)); return
        }
        launchSender(sender) { ok ->
            DiagnosticsLog.info("review.write_request", mapOf("photo" to ReviewRules.ref(p.id), "allowed" to ok))
            if (ok) work() else onRefused(context.getString(R.string.review_write_refused))
        }
    }

    /** The text to show for a failed save or revert ([message] = R.string.review_save_failed or review_revert_failed). */
    fun failure(context: Context, message: Int, event: String, p: ReviewPhoto, t: Throwable): String = when (t) {
        is OutOfMemoryError -> {
            DiagnosticsLog.error(event, mapOf("code" to "REVIEW_OUT_OF_MEMORY", "photo" to ReviewRules.ref(p.id), "px" to "${p.shownWidth}x${p.shownHeight}"))
            context.getString(R.string.review_out_of_memory)
        }
        is SecurityException -> {
            DiagnosticsLog.error(event, mapOf("code" to "REVIEW_WRITE_REFUSED", "photo" to ReviewRules.ref(p.id)), t)
            context.getString(R.string.review_write_refused)
        }
        else -> context.getString(message, AppLanguage.cause(context, t),
            DiagnosticsLog.error(event, mapOf("code" to "REVIEW_WRITE_FAILED", "photo" to ReviewRules.ref(p.id)), t))
    }

    /** Revert to the kept original; [done] gets null when done, else the text to show. */
    fun revert(context: Context, lib: ReviewLibrary, p: ReviewPhoto, launchSender: SenderLauncher, scope: CoroutineScope, done: (String?) -> Unit) {
        withWriteAccess(context, lib, p, launchSender, onRefused = done) {
            scope.launch {
                val r = withContext(Dispatchers.IO) {
                    try { EditWork.revert(lib, p); null } catch (t: Throwable) {
                        if (t is Error && t !is OutOfMemoryError) throw t
                        failure(context, R.string.review_revert_failed, "review.revert_failed", p, t)
                    }
                }
                done(r)
            }
        }
    }

    fun save(context: Context, lib: ReviewLibrary, p: ReviewPhoto, start: EditStart, edits: PhotoEdits, launchSender: SenderLauncher,
             scope: CoroutineScope, busy: (Boolean) -> Unit, done: (String?) -> Unit) {
        withWriteAccess(context, lib, p, launchSender, onRefused = done) {
            busy(true)
            scope.launch {
                val r = withContext(Dispatchers.Default) {
                    try { EditWork.save(context, lib, p, start, edits); null } catch (t: Throwable) {
                        if (t is Error && t !is OutOfMemoryError) throw t
                        failure(context, R.string.review_save_failed, "review.save_failed", p, t)
                    }
                }
                busy(false)
                done(r)
            }
        }
    }
}

/** The editor. [onClose] gets true after a save or revert (the photo changed). */
@Composable
fun ReviewEditScreen(lib: ReviewLibrary, photo: ReviewPhoto, launchSender: SenderLauncher, onClose: (Boolean) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var start by remember { mutableStateOf<EditStart?>(null) }
    var source by remember { mutableStateOf<EditedImage?>(null) }
    var edits by remember { mutableStateOf(PhotoEdits.NONE) }
    var preview by remember { mutableStateOf<Bitmap?>(null) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    var confirmRevert by remember { mutableStateOf(false) }

    LaunchedEffect(photo.id) {
        val r = withContext(Dispatchers.IO) {
            try {
                val s = EditWork.start(lib, photo)
                Result.success(s to EditWork.previewSource(context, lib, photo, s))
            } catch (t: Throwable) {
                if (t is Error && t !is OutOfMemoryError) throw t
                Result.failure(t)
            }
        }
        r.onSuccess { (s, src) -> start = s; edits = s.edits; source = src }.onFailure { t ->
            problem = if (t is OutOfMemoryError) {
                DiagnosticsLog.error("review.edit_open_failed", mapOf("code" to "REVIEW_OUT_OF_MEMORY", "photo" to ReviewRules.ref(photo.id)))
                context.getString(R.string.review_out_of_memory)
            } else context.getString(R.string.review_edit_open_failed,
                DiagnosticsLog.error("review.edit_open_failed", mapOf("code" to "REVIEW_EDIT_OPEN_FAILED", "photo" to ReviewRules.ref(photo.id)), t))
        }
    }
    LaunchedEffect(source, edits) {
        val src = source ?: return@LaunchedEffect
        delay(40)   // a slider drag sends many values: draw the latest
        val e = edits
        val t0 = SystemClock.elapsedRealtime()
        val b = withContext(Dispatchers.Default) {
            try {
                val out = PhotoEditPipeline.apply(src.px.copyOf(), src.w, src.h, e)
                Bitmap.createBitmap(out.px, out.w, out.h, Bitmap.Config.ARGB_8888)
            } catch (t: OutOfMemoryError) {
                DiagnosticsLog.error("review.edit_preview_failed", mapOf("code" to "REVIEW_OUT_OF_MEMORY", "photo" to ReviewRules.ref(photo.id), "edits" to e.summary))
                null
            } catch (t: Exception) {
                DiagnosticsLog.error("review.edit_preview_failed", mapOf("code" to "REVIEW_PREVIEW_FAILED", "photo" to ReviewRules.ref(photo.id), "edits" to e.summary), t)
                null
            }
        }
        if (b != null) {
            preview = b
            val ms = SystemClock.elapsedRealtime() - t0
            if (ms > 500) DiagnosticsLog.info("review.edit_preview_slow", mapOf("photo" to ReviewRules.ref(photo.id), "ms" to ms, "edits" to e.summary))
        }
    }

    fun cancel() {
        DiagnosticsLog.info("review.edit_cancelled", mapOf("photo" to ReviewRules.ref(photo.id), "edits" to edits.summary))
        onClose(false)
    }
    BackHandler(enabled = !busy) { cancel() }

    Box(Modifier.fillMaxSize().testTag("review-edit")) {
        Column(Modifier.fillMaxSize()) {
            ReviewTopBar(stringResource(R.string.review_edit), left = {
                BarTextButton(stringResource(R.string.cancel), "edit-cancel", enabled = !busy) { cancel() }
            }, right = {
                BarTextButton(stringResource(R.string.save), "edit-save", enabled = start != null && !busy) {
                    val s = start ?: return@BarTextButton
                    problem = null
                    EditFlow.save(context, lib, photo, s, edits, launchSender, scope, busy = { busy = it }) { error ->
                        if (error == null) onClose(true) else problem = error
                    }
                }
            })
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                val previewH = maxHeight * 0.42f
                Column(Modifier.fillMaxSize()) {
                    Box(Modifier.fillMaxWidth().height(previewH).background(th.background), contentAlignment = Alignment.Center) {
                        val b = preview
                        if (b != null) Image(b.asImageBitmap(), null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize().testTag("edit-preview"))
                        else if (problem == null) CircularProgressIndicator(color = th.text)
                    }
                    Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp).testTag("edit-controls")) {
                        problem?.let { Text(it, color = ReviewRed, fontSize = 13.sp, modifier = Modifier.padding(top = 6.dp).testTag("edit-problem")) }
                        if (start?.changedElsewhere == true) {
                            Text(stringResource(R.string.review_changed_elsewhere), color = ReviewGrey, fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp))
                        }
                        EditSection(stringResource(R.string.review_light_colour))
                        EditSlider(stringResource(R.string.review_exposure), "EV", edits.exposureEV, -3.0, 3.0, 0.05, "edit-exposure") { edits = edits.copy(exposureEV = it) }
                        EditSlider(stringResource(R.string.review_temperature), "K", edits.temperatureShift, -3000.0, 3000.0, 50.0, "edit-temperature") { edits = edits.copy(temperatureShift = it) }
                        EditSlider(stringResource(R.string.review_tint), "", edits.tint, -100.0, 100.0, 1.0, "edit-tint") { edits = edits.copy(tint = it) }
                        HazePicker(edits.haze) { edits = edits.copy(haze = it) }
                        EditSection(stringResource(R.string.review_scope_corrections))
                        EditSlider(stringResource(R.string.review_vignette), "", edits.vignetteCorrection, 0.0, 1.0, 0.05, "edit-vignette") { edits = edits.copy(vignetteCorrection = it) }
                        EditSlider(stringResource(R.string.review_fringe), "‰", edits.colourFringe, -10.0, 10.0, 0.5, "edit-fringe") { edits = edits.copy(colourFringe = it) }
                        EditSection(stringResource(R.string.review_detail))
                        EditSlider(stringResource(R.string.review_sharpening), "", edits.sharpening, 0.0, 2.0, 0.05, "edit-sharpening") { edits = edits.copy(sharpening = it) }
                        EditSlider(stringResource(R.string.review_noise), "", edits.noiseReduction, 0.0, 0.2, 0.005, "edit-noise") { edits = edits.copy(noiseReduction = it) }
                        EditSection(stringResource(R.string.review_crop_straighten))
                        EditSlider(stringResource(R.string.review_straighten), "°", edits.straightenDegrees, -45.0, 45.0, 0.1, "edit-straighten") { edits = edits.copy(straightenDegrees = it) }
                        val c = edits.crop
                        val left = c.x; val right = 1 - c.x - c.width; val top = c.y; val bottom = 1 - c.y - c.height
                        EditSlider(stringResource(R.string.review_crop_left), "", left.coerceAtLeast(0.0), 0.0, 0.45, 0.01, "edit-crop-left") {
                            edits = edits.copy(crop = PhotoEdits.CropRect.fromMargins(it, right, top, bottom)) }
                        EditSlider(stringResource(R.string.review_crop_right), "", right.coerceAtLeast(0.0), 0.0, 0.45, 0.01, "edit-crop-right") {
                            edits = edits.copy(crop = PhotoEdits.CropRect.fromMargins(left, it, top, bottom)) }
                        EditSlider(stringResource(R.string.review_crop_top), "", top.coerceAtLeast(0.0), 0.0, 0.45, 0.01, "edit-crop-top") {
                            edits = edits.copy(crop = PhotoEdits.CropRect.fromMargins(left, right, it, bottom)) }
                        EditSlider(stringResource(R.string.review_crop_bottom), "", bottom.coerceAtLeast(0.0), 0.0, 0.45, 0.01, "edit-crop-bottom") {
                            edits = edits.copy(crop = PhotoEdits.CropRect.fromMargins(left, right, top, it)) }
                        Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            BarTextButton(stringResource(R.string.review_reset_all), "edit-reset", enabled = !edits.isNeutral) {
                                edits = PhotoEdits.NONE
                                DiagnosticsLog.info("review.edit_reset", mapOf("photo" to ReviewRules.ref(photo.id)))
                            }
                            BarTextButton(stringResource(R.string.review_revert), "edit-revert", enabled = start?.fromOriginal == true && !busy,
                                color = ReviewRed) { confirmRevert = true }
                        }
                    }
                }
            }
        }
        if (busy) {
            Column(Modifier.align(Alignment.Center).clip(RoundedCornerShape(10.dp)).background(th.panel.copy(alpha = 0.9f)).padding(20.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                CircularProgressIndicator(color = th.text)
                Text(stringResource(R.string.review_saving), color = th.text, fontSize = 14.sp, modifier = Modifier.padding(top = 8.dp))
            }
        }
    }
    if (confirmRevert) {
        @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
        AlertDialog(onDismissRequest = { confirmRevert = false },
            modifier = Modifier.semantics { testTagsAsResourceId = true }.testTag("edit-revert-dialog"),
            text = { Text(stringResource(R.string.review_revert_question)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmRevert = false
                    busy = true
                    EditFlow.revert(context, lib, photo, launchSender, scope) { error ->
                        busy = false
                        if (error == null) onClose(true) else problem = error
                    }
                }, modifier = Modifier.testTag("edit-revert-confirm")) { Text(stringResource(R.string.review_revert), color = ReviewRed) }
            },
            dismissButton = { TextButton(onClick = { confirmRevert = false }) { Text(stringResource(R.string.cancel)) } })
    }
}

@Composable
private fun EditSection(title: String) {
    Text(title.uppercase(), color = ReviewGrey, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 12.dp, bottom = 2.dp))
}

/**
 * A slider with its name and value (a number in the phone's format and a unit symbol: EV, K, ‰, °). The value is
 * rounded to [step]; decimals as on the iPhone (3 below 0.01, 2 below 1, else none).
 */
@Composable
internal fun EditSlider(name: String, unit: String, value: Double, min: Double, max: Double, step: Double, tag: String, onChange: (Double) -> Unit) {
    val decimals = if (step < 0.01) 3 else if (step < 1) 2 else 0
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().padding(top = 4.dp)) {
            Text(name, color = th.text, fontSize = 14.sp, modifier = Modifier.weight(1f))
            Text(ReviewFormat.fixed(value, decimals) + if (unit.isEmpty()) "" else " $unit", color = ReviewGrey, fontSize = 14.sp,
                modifier = Modifier.testTag("$tag-value"))
        }
        Slider(value = value.toFloat(), valueRange = min.toFloat()..max.toFloat(),
            onValueChange = { v -> onChange(((v / step).roundToInt() * step).coerceIn(min, max)) },
            colors = SliderDefaults.colors(thumbColor = th.text, activeTrackColor = ReviewAccent, inactiveTrackColor = th.panel2),
            modifier = Modifier.fillMaxWidth().height(36.dp).semantics { contentDescription = name }.testTag(tag))
    }
}

@Composable
private fun HazePicker(value: HazeLevel, onChange: (HazeLevel) -> Unit) {
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.review_haze), color = th.text, fontSize = 14.sp, modifier = Modifier.weight(1f))
        Row(Modifier.clip(RoundedCornerShape(8.dp)).background(ReviewBar).testTag("edit-haze")) {
            HazeLevel.entries.forEach { h ->
                val label = stringResource(when (h) {
                    HazeLevel.OFF -> R.string.review_haze_off
                    HazeLevel.LOW -> R.string.review_haze_low
                    HazeLevel.HIGH -> R.string.review_haze_high
                })
                Box(Modifier.padding(2.dp).clip(RoundedCornerShape(6.dp)).background(if (h == value) th.panel2 else Color.Transparent)
                    .clickable { onChange(h) }.padding(horizontal = 10.dp, vertical = 6.dp).testTag("edit-haze-${h.json.lowercase()}")) {
                    Text(label, color = th.text, fontSize = 13.sp)
                }
            }
        }
    }
}
