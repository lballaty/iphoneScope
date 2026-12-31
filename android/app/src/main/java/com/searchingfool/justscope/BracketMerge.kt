// File: android/app/src/main/java/com/searchingfool/justscope/BracketMerge.kt
// Description: Merge bracket (build 13 E3; Design/Merge-Exposures.md) on Android: after an exposure bracket of 3 or 5 with
//              "Merge" on, CameraController.bracketFrame calls merge() on the save thread once the bracket's photos are
//              saved (each still saved on its own). Steps, each logged with its numbers ([MERGE_BRACKET]):
//              1. Memory guard: free heap (Runtime maxMemory - used) against 1.5 x the estimate; a smaller long side
//                 (3000, then 2000 px) when short, refused when even 2000 px does not fit (BracketMergePlan.longSide).
//              2. Each saved JPEG decoded upright at the merge size (inSampleSize, then one scale), as grey only.
//              3. Alignment to photo 1 (the metered 0 EV photo, the reference): MtbAlign (translation, exposure-invariant);
//                 refused beyond 10 % of the long side ("framing changed").
//              4. Shared crop (refused below 60 %), motion mask on 1024 px grey copies of the crop (refused above 30 %).
//              5. Blend: ExposureFusion.Accumulator, one photo decoded and added at a time, then the result.
//              6. JPEG 95 with the reference's camera EXIF copied (PhotoSaver.copyMetadata: upright, the merged size).
//              The caller saves it (PhotoSaver.saveJpeg) and writes the setup record (mode MergedBracket, merge fields).
//              Never on the camera thread: the shutter is never blocked, and a second press queues behind on the save thread.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.os.SystemClock
import androidx.exifinterface.media.ExifInterface
import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException
import kotlin.math.max

object BracketMerge {
    /** One saved photo of the bracket: its bytes as saved (adjusted and cropped), its place (1-based), EV and name. */
    class Input(val bytes: ByteArray, val index: Int, val ev: Double, val name: String?)

    /** The merged photo (null when refused or failed), its record fields and the verdict line already logged. */
    class Outcome(val jpeg: ByteArray?, val fields: Map<String, Any>, val caption: String, val refused: BracketMergePlan.Refusal?,
                  val failure: String?, val width: Int, val height: Int)

    /** Free Java heap, MB (what the fusion's float arrays need). */
    fun availableMB(): Double {
        val r = Runtime.getRuntime()
        return (r.maxMemory() - (r.totalMemory() - r.freeMemory())) / 1_048_576.0
    }

    private fun usedMB(): Double { val r = Runtime.getRuntime(); return (r.totalMemory() - r.freeMemory()) / 1_048_576.0 }

    /** Upright size of a JPEG (its EXIF orientation applied) and that orientation. */
    private fun uprightSize(bytes: ByteArray): Triple<Int, Int, Int> {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, o)
        if (o.outWidth <= 0 || o.outHeight <= 0) throw IOException("could not read a bracket photo")
        val orientation = ExifInterface(ByteArrayInputStream(bytes)).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        val turned = orientation == ExifInterface.ORIENTATION_ROTATE_90 || orientation == ExifInterface.ORIENTATION_ROTATE_270
        return Triple(if (turned) o.outHeight else o.outWidth, if (turned) o.outWidth else o.outHeight, orientation)
    }

    /** The photo decoded upright at exactly [w] x [h] (the merge size), as packed ARGB pixels. */
    private fun decodeUpright(bytes: ByteArray, w: Int, h: Int, orientation: Int): IntArray {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, o)
        val long = max(o.outWidth, o.outHeight); val want = max(w, h)
        var sample = 1
        while (long / (sample * 2) >= want) sample *= 2
        val src = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply {
            inSampleSize = sample; inPreferredConfig = Bitmap.Config.ARGB_8888 }) ?: throw IOException("could not decode a bracket photo")
        val turned = orientation == ExifInterface.ORIENTATION_ROTATE_90 || orientation == ExifInterface.ORIENTATION_ROTATE_270
        val sw = if (turned) src.height else src.width; val sh = if (turned) src.width else src.height
        val m = Matrix().apply {
            when (orientation) {
                ExifInterface.ORIENTATION_ROTATE_90 -> postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> postRotate(270f)
            }
            postScale(w.toFloat() / sw, h.toFloat() / sh)
        }
        val bmp = if (sw == w && sh == h && orientation == ExifInterface.ORIENTATION_NORMAL) src
            else Bitmap.createBitmap(src, 0, 0, src.width, src.height, m, true)
        if (bmp !== src) src.recycle()
        // createBitmap may round a pixel off: read exactly w x h, edge pixels repeated if short.
        val bw = bmp.width; val bh = bmp.height
        val px = IntArray(bw * bh)
        bmp.getPixels(px, 0, bw, 0, 0, bw, bh)
        bmp.recycle()
        if (bw == w && bh == h) return px
        val out = IntArray(w * h)
        for (y in 0 until h) for (x in 0 until w) out[y * w + x] = px[minOf(y, bh - 1) * bw + minOf(x, bw - 1)]
        return out
    }

    /** What the plan found: each photo's shift to photo 1, the shared crop, motion masks and the share moved. */
    private class Planned(val shifts: List<Pair<Int, Int>>, val crop: BracketMergePlan.Crop,
                          val masks: Array<BracketMergePlan.MotionMask?>, val moving: List<Float>)

    /** Grey copies at the merge size, alignment to photo 1, crop and motion: a [Planned] or the refusal. */
    private fun plan(inputs: List<Input>, orientations: List<Int>, w: Int, h: Int, id: String, sample: () -> Unit): Any {
        val greys = inputs.mapIndexed { i, input -> BracketMergePlan.grey(decodeUpright(input.bytes, w, h, orientations[i])).also { sample() } }
        val maxShift = (max(w, h) * BracketMergePlan.MAX_SHIFT_FRACTION).toInt()
        val ref = MtbAlign.Grey(w, h, greys[0])
        val shifts = ArrayList<Pair<Int, Int>>().apply { add(0 to 0) }
        for (i in 1 until inputs.size) {
            val r = MtbAlign.align(ref, MtbAlign.Grey(w, h, greys[i]), maxShift)
            DiagnosticsLog.info("merge_bracket.align", mapOf("code" to "MERGE_BRACKET", "photo" to i + 1, "dx" to r.dx, "dy" to r.dy,
                "line" to BracketMergePlan.alignLine(id, i + 1, r)))
            if (r.usable < MtbAlign.MIN_USABLE) return BracketMergePlan.Refusal.NotEnoughDetail(i)
            val moved = kotlin.math.hypot(r.dx.toDouble(), r.dy.toDouble())
            if (moved > maxShift) return BracketMergePlan.Refusal.FramingChanged(i, String.format(java.util.Locale.US, "moved %.0f px", moved))
            shifts.add(r.dx to r.dy)
        }
        val crop = BracketMergePlan.crop(shifts, w, h)
        val coverage = crop.coverage(w, h)
        if (crop.w <= 16 || crop.h <= 16 || coverage < BracketMergePlan.MIN_COVERAGE) return BracketMergePlan.Refusal.SmallOverlap((coverage * 100).toInt())
        // Motion against the reference on 1024 px copies of the crop.
        val tMotion = SystemClock.elapsedRealtime()
        val work = greys.mapIndexed { i, g -> BracketMergePlan.workGrey(g, w, crop, shifts[i].first, shifts[i].second) }
        sample()
        val masks = arrayOfNulls<BracketMergePlan.MotionMask>(inputs.size)
        val moving = MutableList(inputs.size) { 0f }
        for (i in 1 until inputs.size) {
            val (mask, fraction) = BracketMergePlan.motionMask(work[i].first, work[0].first, work[0].second, work[0].third)
            masks[i] = mask; moving[i] = fraction
        }
        DiagnosticsLog.info("merge_bracket.motion", mapOf("code" to "MERGE_BRACKET", "moving" to BracketMergePlan.movingText(moving),
            "line" to BracketMergePlan.motionLine(id, moving, crop, w, h, SystemClock.elapsedRealtime() - tMotion)))
        val worst = moving.indices.maxBy { moving[it] }
        if (moving[worst] > BracketMergePlan.MAX_MOVING_FRACTION) return BracketMergePlan.Refusal.TooMuchMotion(worst, (moving[worst] * 100).toInt())
        return Planned(shifts, crop, masks, moving)
    }

    /**
     * Merges the bracket ([inputs] in the order taken; inputs[0] is the metered reference). Logs every step with [id];
     * [cacheDir] holds the temporary JPEG. Never throws: a failure is the outcome's [Outcome.failure] (logged).
     */
    fun merge(inputs: List<Input>, id: String, cacheDir: File, software: String): Outcome {
        val t0 = SystemClock.elapsedRealtime()
        val before = availableMB()
        val baseUsed = usedMB()
        var peak = 0.0
        fun sample() { peak = max(peak, usedMB() - baseUsed) }
        val sources = inputs.map { BracketMergePlan.Source(it.index, it.ev, it.name) }
        val caption = BracketMergePlan.caption(id, inputs.map { it.ev })
        fun refuse(r: BracketMergePlan.Refusal): Outcome {
            DiagnosticsLog.warn("merge_bracket.refused", mapOf("code" to "MERGE_BRACKET", "reason" to r.code,
                "line" to BracketMergePlan.refusedLine(id, r, SystemClock.elapsedRealtime() - t0, before, availableMB())))
            return Outcome(null, emptyMap(), caption, r, null, 0, 0)
        }
        try {
            if (inputs.size !in 2..5) return refuse(BracketMergePlan.Refusal.Count(inputs.size))
            val sizes = inputs.map { uprightSize(it.bytes) }
            val (fullW, fullH, _) = sizes[0]
            sizes.forEachIndexed { i, s ->
                if (s.first != fullW || s.second != fullH) return refuse(BracketMergePlan.Refusal.DifferentShapes(
                    "photo 1 ${fullW}x$fullH, photo ${i + 1} ${s.first}x${s.second}"))
            }
            val choice = BracketMergePlan.longSide(fullW, fullH, before)
            DiagnosticsLog.info("merge_bracket.start", mapOf("code" to "MERGE_BRACKET", "photos" to inputs.size, "width" to fullW, "height" to fullH,
                "availableMB" to before.toInt(), "line" to BracketMergePlan.startLine(id, inputs.size, fullW, fullH, before, choice)))
            if (choice.refused) return refuse(BracketMergePlan.Refusal.Memory(BracketMergePlan.estimateMB(2000, 2000 * fullH / max(fullW, 1)).toInt(), before.toInt()))
            val (w, h) = BracketMergePlan.scaledSize(fullW, fullH, choice.longSide)

            // Alignment, crop and motion (the grey copies live only inside plan(), so they are gone before the blend).
            val p = when (val r = plan(inputs, sizes.map { it.third }, w, h, id, ::sample)) {
                is BracketMergePlan.Refusal -> return refuse(r)
                else -> r as Planned
            }
            val shifts = p.shifts; val crop = p.crop; val masks = p.masks; val moving = p.moving
            val alignMs = SystemClock.elapsedRealtime() - t0

            // Blend, one photo resident at a time.
            val tBlend = SystemClock.elapsedRealtime()
            val acc = ExposureFusion.Accumulator(crop.w, crop.h)
            for (i in inputs.indices) {
                val px = BracketMergePlan.cropShifted(decodeUpright(inputs[i].bytes, w, h, sizes[i].third), w, crop, shifts[i].first, shifts[i].second)
                acc.add(px, masks[i]?.keep(crop.w, crop.h))
                sample()
            }
            val out = acc.result()
            sample()
            val blendMs = SystemClock.elapsedRealtime() - tBlend

            // Encode with the reference's camera details.
            val bmp = Bitmap.createBitmap(out, crop.w, crop.h, Bitmap.Config.ARGB_8888)
            val tmp = File.createTempFile("justscope-merge-", ".jpg", cacheDir)
            val jpeg = try {
                tmp.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, AspectCrop.ENCODE_QUALITY, it) }
                bmp.recycle()
                PhotoSaver.copyMetadata(ExifInterface(ByteArrayInputStream(inputs[0].bytes)), tmp.absolutePath, crop.w, crop.h, software)
                tmp.readBytes()
            } finally { tmp.delete() }
            val total = SystemClock.elapsedRealtime() - t0
            val fields = BracketMergePlan.recordFields(id, sources, 0, shifts, crop, w, h, moving, total, peak, choice.longSide)
            DiagnosticsLog.info("merge_bracket.done", mapOf("code" to "MERGE_BRACKET", "ms" to total, "alignMs" to alignMs, "blendMs" to blendMs,
                "peakMB" to peak.toInt(), "width" to crop.w, "height" to crop.h,
                "line" to BracketMergePlan.doneLine(id, inputs.size, fullW, fullH, crop.w, crop.h, total, alignMs, blendMs, peak, before, availableMB(), choice.longSide)))
            return Outcome(jpeg, fields, caption, null, null, crop.w, crop.h)
        } catch (e: Throwable) {
            // OutOfMemoryError included: the bracket's own photos are already saved; only the merged one is missing.
            val why = (e.javaClass.simpleName + (e.message?.let { ": $it" } ?: ""))
            DiagnosticsLog.error("merge_bracket.failed", mapOf("code" to "MERGE_BRACKET", "line" to BracketMergePlan.failedLine(id, why, before, availableMB())), e)
            return Outcome(null, emptyMap(), caption, null, why, 0, 0)
        }
    }
}
