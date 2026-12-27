// File: android/app/src/main/java/com/searchingfool/justscope/ShotProcessing.kt
// Description: Turns the frames of a Burst or Stack into saved photos (runs on the save thread):
//              - Burst: scores every frame's sharpness on a small grey copy, lowers frames taken while the phone
//                moved, saves the sharpest [keep] (or all), each adjusted like a single photo;
//              - Stack: drops the 3 blurriest, lines the rest up on the sharpest (coarse on a 1/8 copy, then
//                refined on the centre at 1/2), leaves out frames that moved too far, averages the rest at full
//                resolution in bands of rows, then adjusts and saves one photo.
//              Every step is logged with its numbers (scores, shifts, frames used, time).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.SystemClock
import java.io.IOException
import kotlin.math.roundToInt

/** One captured frame: the camera's JPEG and how fast the phone was turning when it was taken. */
class CapturedFrame(val jpeg: ByteArray, val rotation: Float)

object ShotProcessing {
    private const val BAND = 128

    fun saveBurst(context: Context, frames: List<CapturedFrame>, settings: BurstSettings, swZoom: Float,
                  adjust: Adjustments, dark: Float): List<Uri> {
        val t0 = SystemClock.elapsedRealtime()
        val scored = frames.mapIndexed { i, f ->
            val (g, w, h) = PhotoSaver.decodeGrey(f.jpeg, 8)
            BurstFrame(i, Sharpness.laplacianVariance(g, w, h), f.rotation)
        }
        val keep = BurstRanking.keep(scored, settings)
        DiagnosticsLog.info("burst.ranked", mapOf("shots" to frames.size, "keep" to keep.joinToString(),
            "scores" to scored.joinToString { "%.0f/%.3f".format(it.sharpness, it.rotation) }))
        // Each kept photo gets its own number, sharpest first (as the iPhone names each burst photo).
        val uris = keep.map { i ->
            val out = PhotoSaver.process(context.cacheDir, frames[i].jpeg, swZoom, adjust, dark)
            PhotoSaver.saveJpeg(context, out, PhotoNaming.next(context, ShootMode.BURST) + ".jpg")
        }
        DiagnosticsLog.info("burst.saved", mapOf("saved" to uris.size, "ms" to SystemClock.elapsedRealtime() - t0))
        return uris
    }

    /**
     * [master]: the kept dark frames with the shutter and ISO the frames were taken at; subtracted from every frame
     * when they match (same size, shutter within 5 %, ISO within 10 %), as the iPhone's Stack does. Logged either way.
     */
    fun saveStack(context: Context, frames: List<CapturedFrame>, swZoom: Float, adjust: Adjustments, dark: Float,
                  master: DarkFrames.Master? = null, exposureS: Double = 0.0, iso: Float = 0f): StackSaved {
        val t0 = SystemClock.elapsedRealtime()
        // Sharpness on small grey copies; drop the blurriest.
        val small = frames.map { PhotoSaver.decodeGrey(it.jpeg, 8) }
        val sharp = small.mapIndexed { i, (g, w, h) -> Sharpness.laplacianVariance(g, w, h) / (1.0 + frames[i].rotation / 0.05) }
        val kept = Stacker.keep(sharp)
        val ref = kept.maxBy { sharp[it] }
        // Coarse shift at 1/8, refined on the centre at 1/2 around it; in full-resolution pixels.
        val (rg, rw, rh) = small[ref]
        val refCentre = PhotoSaver.decodeGreyCentre(frames[ref].jpeg, 2, 384)
        val shifts = HashMap<Int, Pair<Int, Int>>()
        val skipped = ArrayList<Int>()
        shifts[ref] = 0 to 0
        // A frame that moved too far is replaced by the next sharpest, the dropped ones included (plan B6: stacks
        // merged 1–6 of 9 when the sharpest failed, though spare frames were in memory).
        val order = frames.indices.filter { it != ref }.sortedByDescending { sharp[it] }
        val filled = AlignmentFallback.fill(order, kept.size - 1) { i ->
            val (cx, cy) = Stacker.align(rg, small[i].first, rw, rh, 6)
            val c = PhotoSaver.decodeGreyCentre(frames[i].jpeg, 2, 384)
            // Move the frame's centre crop by the coarse shift (in 1/2-scale pixels) before refining.
            val ox = (cx * 4).roundToInt(); val oy = (cy * 4).roundToInt()
            val moved = shiftGrey(c.first, c.second, c.third, ox, oy)
            val (fx, fy) = Stacker.align(refCentre.first, moved, c.second, c.third, 4)
            val dx = ((ox + fx) * 2).roundToInt(); val dy = ((oy + fy) * 2).roundToInt()
            // Evidence for each frame: how well it matches unshifted vs at the shift found (lower = better).
            val atZero = Stacker.matchError(refCentre.first, c.first, c.second, c.third, 0, 0)
            val atShift = Stacker.matchError(refCentre.first, c.first, c.second, c.third, (ox + fx).roundToInt(), (oy + fy).roundToInt())
            DiagnosticsLog.info("stack.frame_shift", mapOf("frame" to i, "coarse" to "%.2f,%.2f".format(cx, cy),
                "fine" to "%.2f,%.2f".format(fx, fy), "full" to "$dx,$dy", "errorAtZero" to "%.2f".format(atZero),
                "errorAtShift" to "%.2f".format(atShift)))
            if (Stacker.tooFar(dx.toFloat(), dy.toFloat(), rw * 8)) { skipped += i; false } else { shifts[i] = dx to dy; true }
        }
        val fromSpares = filled.first.count { it !in kept }
        // Too little detail to line up, but the gyroscope saw the phone still and the frames that did line up barely
        // moved: still frames are combined where they are.
        var unshifted = 0
        if (shifts.size < kept.size && AlignmentFallback.medianShift(shifts.filterKeys { it != ref }.values.toList()) <= AlignmentFallback.STILL_SHIFT_LIMIT) {
            for (i in order) {
                if (shifts.size >= kept.size) break
                if (i in shifts || frames[i].rotation >= AlignmentFallback.STILL_ROTATION) continue
                shifts[i] = 0 to 0; unshifted++
            }
        }
        DiagnosticsLog.info("stack.aligned", mapOf("frames" to frames.size, "kept" to kept.joinToString(), "reference" to ref,
            "shifts" to shifts.entries.sortedBy { it.key }.joinToString { "${it.key}:${it.value.first},${it.value.second}" },
            "movedTooFar" to skipped.joinToString(), "fromSpares" to fromSpares, "unshiftedStill" to unshifted))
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
        val bytes = PhotoSaver.processBitmap(context.cacheDir, out, frames[ref].jpeg, swZoom, adjust, dark)
        val uri = PhotoSaver.saveJpeg(context, bytes, PhotoNaming.next(context, ShootMode.STACK) + ".jpg")
        DiagnosticsLog.info("stack.saved", mapOf("used" to a.frames, "of" to frames.size, "intended" to kept.size,
            "ms" to SystemClock.elapsedRealtime() - t0))
        return StackSaved(uri, a.frames, kept.size)
    }

    /** A saved Stack: the photo, the frames averaged, and the sharpest frames meant to be (FewFramesLinedUp). */
    data class StackSaved(val uri: Uri, val used: Int, val intended: Int)

    /** A grey image moved by (dx, dy): out(x, y) = img(x + dx, y + dy), edges repeated. */
    private fun shiftGrey(g: IntArray, w: Int, h: Int, dx: Int, dy: Int) = IntArray(w * h) { i ->
        val x = (i % w + dx).coerceIn(0, w - 1); val y = (i / w + dy).coerceIn(0, h - 1)
        g[y * w + x]
    }
}
