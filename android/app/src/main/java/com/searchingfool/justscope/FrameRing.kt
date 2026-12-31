// File: android/app/src/main/java/com/searchingfool/justscope/FrameRing.kt
// Description: Live-frame shooting (counterpart of the iPhone app's FrameBurst.swift):
//              - pre-capture: while on (0.5–2 s), the last moments of the live picture are kept in memory, 10 frames
//                a second, and a press saves them with the shot, so a take-off just before the press is not missed;
//              - high-speed burst: Burst takes its frames from the live stream (every frame, ~30 a second, at the
//                live frames' resolution) instead of full-size photos, then ranks and keeps them like Burst.
//              Frames are copied out of the camera's buffers as NV21 (the camera's small pool must never run dry)
//              and turned into upright JPEGs only when saved. yuvToNv21 is pure (unit-tested).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 Android press queue): PreCaptureRing.takeBefore, a press's frames end at the press

package com.searchingfool.justscope

import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.ExifInterface
import android.media.Image
import java.io.ByteArrayOutputStream
import java.io.File

/** One copied live frame. [sensorNs]: the camera's own time stamp (Image.timestamp), 0 when not known. */
class LiveFrame(val nv21: ByteArray, val w: Int, val h: Int, val atMs: Long, val rotation: Float, val sensorNs: Long = 0L,
                /** The phone's added-up gyroscope angles when the frame arrived (MotionMonitor.turn), for Lucky's line-up. */
                val turn: FloatArray? = null)

object Yuv {
    /**
     * YUV_420_888 planes → NV21 (Y, then V/U interleaved). [y], [u], [v] are the planes' bytes from their start,
     * with the given row and pixel strides.
     */
    fun yuvToNv21(y: ByteArray, u: ByteArray, v: ByteArray, w: Int, h: Int, yRowStride: Int, uvRowStride: Int, uvPixelStride: Int): ByteArray {
        val out = ByteArray(w * h * 3 / 2)
        var o = 0
        for (r in 0 until h) { System.arraycopy(y, r * yRowStride, out, o, w); o += w }
        for (r in 0 until h / 2) for (c in 0 until w / 2) {
            val i = r * uvRowStride + c * uvPixelStride
            out[o++] = v[i]; out[o++] = u[i]
        }
        return out
    }

    fun fromImage(img: Image): ByteArray {
        // From the start of each plane: the analysis has usually read the brightness plane already, and a
        // duplicate keeps that read position (found in testing: the copied pictures came out black).
        fun bytes(p: Image.Plane) = p.buffer.duplicate().also { it.rewind() }.let { b -> ByteArray(b.remaining()).also { b.get(it) } }
        val p = img.planes
        // Rows can stop short of the stride on the last line; pad so indexing by stride stays in range.
        fun padded(b: ByteArray, need: Int) = if (b.size >= need) b else b.copyOf(need)
        val y = padded(bytes(p[0]), p[0].rowStride * img.height)
        val uvNeed = p[1].rowStride * (img.height / 2)
        return yuvToNv21(y, padded(bytes(p[1]), uvNeed), padded(bytes(p[2]), uvNeed), img.width, img.height,
            p[0].rowStride, p[1].rowStride, p[1].pixelStride)
    }

    /**
     * NV21 (Y plane [w] x [h], then V/U interleaved at half resolution) → ARGB, full-range BT.601 (the JPEG/JFIF
     * conversion the camera's YUV and YuvImage use). Rows top first, opaque.
     */
    fun nv21ToArgb(nv21: ByteArray, w: Int, h: Int): IntArray {
        require(w > 0 && h > 0 && nv21.size >= w * h + (w / 2) * (h / 2) * 2) { "NV21 buffer too small for $w x $h" }
        val out = IntArray(w * h)
        val uvStart = w * h
        val uvRow = (w / 2) * 2
        for (y in 0 until h) {
            val uvLine = uvStart + minOf(y / 2, h / 2 - 1).coerceAtLeast(0) * uvRow
            for (x in 0 until w) {
                val yy = nv21[y * w + x].toInt() and 0xFF
                val c = minOf(x / 2, w / 2 - 1).coerceAtLeast(0) * 2
                val v = (nv21[uvLine + c].toInt() and 0xFF) - 128
                val u = (nv21[uvLine + c + 1].toInt() and 0xFF) - 128
                val r = (yy + 1.402f * v).toInt().coerceIn(0, 255)
                val g = (yy - 0.344136f * u - 0.714136f * v).toInt().coerceIn(0, 255)
                val b = (yy + 1.772f * u).toInt().coerceIn(0, 255)
                out[y * w + x] = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
            }
        }
        return out
    }

    /**
     * A JPEG of an ARGB picture in the camera's layout, tagged with the EXIF orientation from the sensor (as the
     * other live-frame photos), for the normal save path (PhotoSaver.process turns it upright).
     */
    fun argbToJpeg(argb: IntArray, w: Int, h: Int, orientation: Int, cacheDir: File): ByteArray {
        val bmp = android.graphics.Bitmap.createBitmap(argb, w, h, android.graphics.Bitmap.Config.ARGB_8888)
        val out = ByteArrayOutputStream()
        bmp.compress(android.graphics.Bitmap.CompressFormat.JPEG, 95, out)
        bmp.recycle()
        return tagOrientation(out.toByteArray(), orientation, cacheDir)
    }

    private fun tagOrientation(jpeg: ByteArray, orientation: Int, cacheDir: File): ByteArray {
        val tmp = File.createTempFile("justscope-live-", ".jpg", cacheDir)
        try {
            tmp.writeBytes(jpeg)
            ExifInterface(tmp.absolutePath).apply {
                setAttribute(ExifInterface.TAG_ORIENTATION, RawSaver.exifOrientation(orientation).toString())
                saveAttributes()
            }
            return tmp.readBytes()
        } finally {
            tmp.delete()
        }
    }

    /** An upright-tagged JPEG of a live frame (EXIF orientation from the sensor), for the normal save path. */
    fun toJpeg(f: LiveFrame, orientation: Int, cacheDir: File): ByteArray {
        val out = ByteArrayOutputStream()
        YuvImage(f.nv21, ImageFormat.NV21, f.w, f.h, null).compressToJpeg(Rect(0, 0, f.w, f.h), 92, out)
        return tagOrientation(out.toByteArray(), orientation, cacheDir)
    }
}

/** The pre-capture ring: the last [seconds] of live frames at 10 a second. Thread-safe. */
class PreCaptureRing {
    private val frames = ArrayDeque<LiveFrame>()
    private var lastAddMs = 0L

    @Synchronized fun wants(nowMs: Long, seconds: Float) = seconds > 0f && nowMs - lastAddMs >= 100

    @Synchronized fun add(f: LiveFrame, seconds: Float) {
        lastAddMs = f.atMs
        frames.addLast(f)
        while (frames.isNotEmpty() && f.atMs - frames.first().atMs > seconds * 1000) frames.removeFirst()
    }

    /** Frames taken before [beforeMs], oldest first; the ring is emptied. */
    @Synchronized fun take(beforeMs: Long): List<LiveFrame> = frames.filter { it.atMs < beforeMs }.also { frames.clear() }

    /**
     * Pre-capture's frames when the ring also keeps longer for the remote's seen frame: only the last [seconds]
     * before [beforeMs], oldest first; the ring is emptied.
     */
    @Synchronized fun take(beforeMs: Long, seconds: Float): List<LiveFrame> =
        frames.filter { it.atMs < beforeMs && beforeMs - it.atMs <= seconds * 1000 }.also { frames.clear() }

    /**
     * A press's pre-capture frames (build 13, the iPhone's window that ends at the press): the last [seconds] before the
     * press at [pressMs], oldest first. Only frames before the press leave the ring; later ones stay for the next press,
     * so a press whose capture waited behind an earlier shot never saves frames from after it, and no frame is saved twice.
     */
    @Synchronized fun takeBefore(pressMs: Long, seconds: Float): List<LiveFrame> {
        val taken = frames.filter { it.atMs < pressMs && pressMs - it.atMs <= seconds * 1000 }
        frames.removeAll { it.atMs < pressMs }
        return taken
    }

    /** The frames now, oldest first; the ring is left as it is (the remote's seen frame). */
    @Synchronized fun peek(): List<LiveFrame> = frames.toList()

    @Synchronized fun clear() = frames.clear()
}
