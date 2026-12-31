// File: android/app/src/main/java/com/searchingfool/justscope/ShotProcessing.kt
// Description: Turns the frames of a Burst or Stack into saved photos (runs on the save thread):
//              - Burst: scores every frame's sharpness on a small grey copy, lowers frames taken while the phone
//                moved, saves the sharpest [keep] (or all), each adjusted like a single photo;
//              - Stack: scores each photo inside the eyepiece circle at half resolution (Lucky's brightness-normalised
//                gradient measure, on the patch with the most detail), drops the 3 blurriest, lines the rest up on the
//                sharpest photo (StackAlign: phase correlation inside the circle on a 1/8 copy, then the iPhone's fine
//                step on the half-resolution patch: phase correlation at 1:1 and ±2 px, refused on a weak, wrapped or
//                edge match, checked against the drift line over the photos' times; failures replaced by the next
//                sharpest; review fixes H2, M1, M3 of 2026-12-27),
//                averages the rest at full resolution in bands of rows, then adjusts and saves one photo.
//              Reworked 2026-12-27 after RESEARCH-alignment-lucky-stacking.md (B6): the old 1/8 SAD search returned
//              edge-of-range minima as matches (a ~150 px move was accepted wrongly) and the Laplacian variance on a
//              1/8 copy was neither brightness-normalised nor limited to the circle.
//              Every step is logged with its numbers (scores, shifts, frames used, time).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): photos' aspect ratio taken at the press, applied to the saved photos only (Burst's
//               kept photos, Stack's combined photo)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): each frame's sensor timestamp, and saveBurstKept (which frame each kept photo was and its
//               name) so a burst's RAW follows its kept photos

package com.searchingfool.justscope

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.SystemClock
import java.io.IOException
import kotlin.math.roundToInt

/**
 * One captured frame: the camera's JPEG, how fast the phone was turning when it was taken, and when it was taken
 * ([atNs], elapsed-realtime nanoseconds; 0 = unknown), for Stack's drift line (review M3, 2026-12-27).
 */
class CapturedFrame(val jpeg: ByteArray, val rotation: Float, val atNs: Long = 0L, val sensorNs: Long = 0L)

object ShotProcessing {
    private const val BAND = 128

    /** A saved burst photo: its gallery entry, which frame it was, and its name (its RAW, if any, takes the same). */
    data class KeptPhoto(val uri: Uri, val frame: Int, val baseName: String)

    fun saveBurst(context: Context, frames: List<CapturedFrame>, settings: BurstSettings, swZoom: Float,
                  adjust: Adjustments, dark: Float, flip: FlipMode, crop: AspectCrop? = null,
                  nativeTo: java.io.File? = null): List<Uri> =
        saveBurstKept(context, frames, settings, swZoom, adjust, dark, flip, crop, nativeTo).map { it.uri }

    fun saveBurstKept(context: Context, frames: List<CapturedFrame>, settings: BurstSettings, swZoom: Float,
                      adjust: Adjustments, dark: Float, flip: FlipMode, crop: AspectCrop? = null,
                      nativeTo: java.io.File? = null): List<KeptPhoto> {
        val t0 = SystemClock.elapsedRealtime()
        val scored = frames.mapIndexed { i, f ->
            val (g, w, h) = PhotoSaver.decodeGrey(f.jpeg, 8)
            BurstFrame(i, Sharpness.laplacianVariance(g, w, h), f.rotation)
        }
        val keep = BurstRanking.keep(scored, settings)
        DiagnosticsLog.info("burst.ranked", mapOf("shots" to frames.size, "keep" to keep.joinToString(),
            "scores" to scored.joinToString { "%.0f/%.3f".format(it.sharpness, it.rotation) }))
        // Each kept photo gets its own number, sharpest first (as the iPhone names each burst photo).
        // Photos' aspect ratio (taken at the press): each kept photo cropped; the whole-picture copy for a Repeat
        // timelapse from the sharpest (the one the series' timelapse uses).
        val uris = keep.mapIndexed { n, i ->
            val out = PhotoSaver.process(context.cacheDir, frames[i].jpeg, swZoom, adjust, dark, crop, if (n == 0) nativeTo else null)
            val base = PhotoNaming.next(context, ShootMode.BURST)
            KeptPhoto(PhotoSaver.saveJpeg(context, out, "$base.jpg", flip), i, base)
        }
        DiagnosticsLog.info("burst.saved", mapOf("saved" to uris.size, "ms" to SystemClock.elapsedRealtime() - t0))
        return uris
    }

    /**
     * [master]: the kept dark frames with the shutter and ISO the frames were taken at; subtracted from every frame
     * when they match (same size, shutter within 5 %, ISO within 10 %), as the iPhone's Stack does. Logged either way.
     */
    fun saveStack(context: Context, frames: List<CapturedFrame>, swZoom: Float, adjust: Adjustments, dark: Float,
                  master: DarkFrames.Master? = null, exposureS: Double = 0.0, iso: Float = 0f, flip: FlipMode = FlipMode.OFF,
                  crop: AspectCrop? = null, nativeTo: java.io.File? = null, tiff: Boolean = false): StackSaved {
        val t0 = SystemClock.elapsedRealtime()
        // Small grey copies (1/8) of every photo: the eyepiece circle and the first, whole-photo shift.
        val small = frames.map { PhotoSaver.decodeGrey(it.jpeg, 8) }
        val circle = StackRegion.circle(small[0].first, small[0].second, small[0].third)
        val (sw, sh) = small[0].second to small[0].third
        val fullW = sw * 8; val fullH = sh * 8
        // Half-resolution patches (the same place in every photo) on the part of the circle with the most detail
        // (review M1, 2026-12-27: at the circle's centre an off-centre bird or crescent left blank sky, every photo
        // failed the gates and the stack fell back to one photo). Chosen on the small copy with the most detail.
        val smallLuma = small.map { (g, w, h) -> LumaImage(w, h, FloatArray(g.size) { LinearLight.fromLevel(g[it]) }) }
        val richest = smallLuma.indices.maxBy { LuckyImaging.sharpness(smallLuma[it].v, smallLuma[it].w, smallLuma[it].h,
            AstroPixels.percentile(smallLuma[it].v, 0.2)) }
        val tileSmall = StackRegion.PATCH * 2 / 8
        val (tx, ty) = Registration.bestTile(smallLuma[richest], tileSmall, circle)
        val cx = (tx + tileSmall / 2.0) * 8; val cy = (ty + tileSmall / 2.0) * 8
        val patches = frames.map { PhotoSaver.decodeGreyRegion(it.jpeg, 2, StackRegion.PATCH, cx, cy) }
        val luma = patches.map { p -> FloatArray(p.g.size) { LinearLight.fromLevel(p.g[it]) } }
        val sharp = luma.mapIndexed { i, v ->
            val p = patches[i]
            LuckyImaging.sharpness(v, p.w, p.h, AstroPixels.percentile(v, 0.2)).toDouble() / (1.0 + frames[i].rotation / 0.05)
        }
        val kept = Stacker.keep(sharp)
        // When each photo was taken, in seconds (review M3: photo numbers made uneven gaps look like a bent drift and
        // good photos were refused); photo numbers only when a time is missing.
        val times = StackTiming.seconds(frames.map { it.atNs })
        // Reference: the sharpest photo, as the iPhone's Stack (a 12-photo run spans a few seconds, so the middle-of-run
        // choice Lucky uses gains little here; both platforms decide the same way).
        val ref = kept.maxBy { sharp[it] }
        val input = frames.indices.map { i ->
            val (_, w, h) = small[i]
            StackAlign.Frame(smallLuma[i].v, w, h, 1.0 / 8,
                luma[i], patches[i].w, patches[i].h, 0.5, patches[i].left, patches[i].top, times[i])
        }
        // A photo that does not line up is replaced by the next sharpest, the dropped ones included (plan B6: stacks
        // merged 1–6 of 9 when the sharpest failed, though spare frames were in memory).
        val order = frames.indices.filter { it != ref }.sortedByDescending { sharp[it] }
        val aligned = StackAlign.align(input, ref, order, kept.size - 1, circle, fullW, kept.toSet())
        // StackAccumulator places a photo's pixel at (x - dx, y - dy): the opposite of the shift onto the reference.
        val shifts = HashMap<Int, Pair<Int, Int>>()
        for ((i, s) in aligned.shifts) shifts[i] = (-s.dx).roundToInt() to (-s.dy).roundToInt()
        val d = aligned.drift
        DiagnosticsLog.info("stack.aligned", mapOf("frames" to frames.size, "kept" to kept.joinToString(), "reference" to ref,
            "circle" to (circle?.let { "%.0f,%.0f r%.0f (1/8)".format(java.util.Locale.US, it.cx, it.cy, it.r) } ?: "none"),
            "patchCentre" to "%.0f,%.0f".format(java.util.Locale.US, cx, cy), "timed" to StackTiming.timed(frames.map { it.atNs }),
            "scores" to sharp.joinToString { "%.1f".format(java.util.Locale.US, it) },
            "shifts" to shifts.entries.sortedBy { it.key }.joinToString { "${it.key}:${it.value.first},${it.value.second}" },
            "movedTooFar" to aligned.tooFar.joinToString(), "fromSpares" to aligned.fromSpares, "offDrift" to aligned.offDrift,
            "byDrift" to aligned.byDrift,
            "drift" to (d?.let { "%.1f,%.1f px/s spread %.1f px".format(java.util.Locale.US, it.vx, it.vy, it.spread) } ?: "none")))
        DiagnosticsLog.info("stack.align_frames", mapOf("frames" to aligned.notes.joinToString(" | ")))
        // Average at full resolution, a band of rows at a time.
        var acc: StackAccumulator? = null
        var useDark: Boolean? = null
        for ((i, s) in shifts.entries.sortedBy { it.key }) {
            val b = BitmapFactory.decodeByteArray(frames[i].jpeg, 0, frames[i].jpeg.size) ?: throw IOException("could not read a frame")
            val a = acc ?: StackAccumulator(b.width, b.height).also { acc = it }
            if (useDark == null) {
                useDark = master != null && DarkFrames.matches(master.info, exposureS, iso, a.w, a.h)
                DiagnosticsLog.info("stack.dark", mapOf("used" to useDark, "master" to master?.info?.summary,
                    "masterSize" to master?.info?.let { "${it.width}x${it.height}" }, "frames" to "${a.w}x${a.h}",
                    "exposureS" to exposureS, "iso" to iso))
            }
            val band = IntArray(a.w * BAND)
            var y = 0
            while (y < a.h) {
                val rows = minOf(BAND, a.h - y)
                b.getPixels(band, 0, a.w, 0, y, a.w, rows)
                if (useDark == true) DarkBands.subtract(master!!, band, y, rows)
                a.addBand(band, y, rows, s.first, s.second)
                y += rows
            }
            b.recycle(); a.frameDone()
        }
        val a = acc ?: throw IOException("no frames to stack")
        val out = Bitmap.createBitmap(a.w, a.h, Bitmap.Config.ARGB_8888)
        val band = IntArray(a.w * BAND)
        var y = 0
        while (y < a.h) {
            val rows = minOf(BAND, a.h - y)
            a.averageBand(band, y, rows)
            out.setPixels(band, 0, a.w, 0, y, a.w, rows)
            y += rows
        }
        // Photos' aspect ratio (taken at the press): only the combined photo is cropped; the frames were lined up whole.
        val bytes = PhotoSaver.processBitmap(context.cacheDir, out, frames[ref].jpeg, swZoom, adjust, dark, crop, nativeTo)
        val base = PhotoNaming.next(context, ShootMode.STACK)
        val uri = PhotoSaver.saveJpeg(context, bytes, "$base.jpg", flip)
        DiagnosticsLog.info("stack.saved", mapOf("used" to a.frames, "of" to frames.size, "intended" to kept.size,
            "ms" to SystemClock.elapsedRealtime() - t0))
        // J15: with RAW on, the 16-bit TIFF from the same linear sums (before the 8-bit photo and its adjustments).
        if (tiff) {
            val tt = SystemClock.elapsedRealtime()
            try {
                val orientation = android.media.ExifInterface(java.io.ByteArrayInputStream(frames[ref].jpeg))
                    .getAttributeInt(android.media.ExifInterface.TAG_ORIENTATION, android.media.ExifInterface.ORIENTATION_NORMAL)
                val (tiffUri, size) = StackTiff.save(context, a, base, flip.composeExif(orientation))
                DiagnosticsLog.info("stack.tiff_saved", mapOf("uri" to tiffUri.toString(), "ms" to SystemClock.elapsedRealtime() - tt,
                    "line" to SavedPhotoLine.text(PhotoNaming.logName(context, "${base}_16bit.tif"),
                        SavedPhotoLine.Part("TIFF", PixelSize(a.w, a.h), size), null, null)))
            } catch (e: Exception) {
                DiagnosticsLog.error("stack.tiff_failed", mapOf("code" to "STACK_TIFF_NOT_SAVED", "error" to (e.message ?: e.javaClass.simpleName),
                    "note" to "the stack photo is saved; only its 16-bit TIFF is missing"))
            }
        }
        return StackSaved(uri, a.frames, kept.size)
    }

    /** A saved Stack: the photo, the frames averaged, and the sharpest frames meant to be (FewFramesLinedUp). */
    data class StackSaved(val uri: Uri, val used: Int, val intended: Int)
}

/** Stack's photo times (review M3): seconds from the first photo, or photo numbers when any time is missing. Pure. */
object StackTiming {
    fun timed(atNs: List<Long>) = atNs.isNotEmpty() && atNs.all { it > 0 }

    fun seconds(atNs: List<Long>): List<Double> {
        if (!timed(atNs)) return atNs.indices.map { it.toDouble() }
        val first = atNs.min()
        return atNs.map { (it - first) / 1e9 }
    }
}

/**
 * Diagnostics-only switches for the line-up (plan B6, 2026-12-27). The gyroscope line-up is off in normal use: it cannot
 * see the sky drift and is tens of pixels uncertain at 60×. On a debug build, a file "diag-align-gyro" in the app's files
 * folder turns it on for a test (logged with every Lucky run).
 */
object AlignDiagnostics {
    const val GYRO_FILE = "diag-align-gyro"

    fun gyroAssist(context: Context): Boolean = BuildConfig.DEBUG && java.io.File(context.filesDir, GYRO_FILE).isFile
}
