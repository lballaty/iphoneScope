// File: android/app/src/main/java/com/searchingfool/justscope/RemoteFrames.kt
// Description: The browser remote's live picture: about 10 JPEGs a second made from the camera's live-analysis
//              frames, only while a paired browser is watching (nothing is copied or encoded otherwise).
//              - offer(): called by the camera for every live frame; at most one frame every 100 ms is copied
//                (NV21) and handed to the remote's own encoder thread, so the camera thread never waits on JPEG.
//              - UprightFrame.convert() (pure, unit-tested): turns the camera's sensor-oriented frame upright with the
//                same mapping as tap focus (CameraMath.viewToSensor), crops the shown area (app zoom on cameras that
//                zoom in the app, or the remote's 4x loupe) and scales the whole picture to at most 960 px on its long
//                side. The loupe area is sent at the live frame's own resolution, not scaled down (as the iPhone's
//                remote loupe).
//              - await(): the page asks for "a frame newer than N" and waits up to a moment for it, so a slow
//                browser simply gets fewer frames and nothing queues up.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.Image
import android.os.SystemClock
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

object UprightFrame {
    class Result(val nv21: ByteArray, val w: Int, val h: Int)

    /**
     * NV21 frame [w] x [h] in the sensor's layout → the upright NV21 of [region], at most [maxLong] px on the long side
     * (never enlarged). Output sides are even (NV21 needs it). Nearest-pixel sampling.
     */
    fun convert(nv21: ByteArray, w: Int, h: Int, orientation: Int, region: FrameRegion, maxLong: Int): Result {
        require(w >= 2 && h >= 2 && nv21.size >= w * h * 3 / 2) { "frame too small" }
        val o = ((orientation % 360) + 360) % 360
        val upW = if (o == 90 || o == 270) h else w
        val upH = if (o == 90 || o == 270) w else h
        val rw = region.w * upW
        val rh = region.h * upH
        val s = minOf(1f, maxLong / maxOf(rw, rh))
        val outW = maxOf(2, (rw * s).toInt() and 1.inv())
        val outH = maxOf(2, (rh * s).toInt() and 1.inv())
        // The upright → sensor mapping is affine; take it from CameraMath at three corners so both always agree.
        val p00 = CameraMath.viewToSensor(0f, 0f, o)
        val p10 = CameraMath.viewToSensor(1f, 0f, o)
        val p01 = CameraMath.viewToSensor(0f, 1f, o)
        val xu = (p10.first - p00.first) * w; val xv = (p01.first - p00.first) * w
        val yu = (p10.second - p00.second) * h; val yv = (p01.second - p00.second) * h
        val x0 = p00.first * w; val y0 = p00.second * h
        val colU = FloatArray(outW) { region.x0 + (it + 0.5f) / outW * region.w }
        val out = ByteArray(outW * outH * 3 / 2)
        val uvBase = w * h
        val outUv = outW * outH
        for (oy in 0 until outH) {
            val v = region.y0 + (oy + 0.5f) / outH * region.h
            val bx = x0 + xv * v
            val by = y0 + yv * v
            val row = oy * outW
            val chromaRow = oy and 1 == 0
            for (ox in 0 until outW) {
                val u = colU[ox]
                val sx = (bx + xu * u).toInt().coerceIn(0, w - 1)
                val sy = (by + yu * u).toInt().coerceIn(0, h - 1)
                out[row + ox] = nv21[sy * w + sx]
                if (chromaRow && ox and 1 == 0) {
                    val si = uvBase + (sy shr 1) * w + (sx and 1.inv())
                    val oi = outUv + (oy shr 1) * outW + ox
                    out[oi] = nv21[si]; out[oi + 1] = nv21[si + 1]
                }
            }
        }
        return Result(out, outW, outH)
    }
}

class RemoteFrames {
    class Frame(val seq: Long, val jpeg: ByteArray, val region: FrameRegion, val atMs: Long)

    companion object {
        const val INTERVAL_MS = 100L          // ~10 frames a second, as the iPhone's remote
        const val WATCH_MS = 3_000L           // a browser that stops asking is no longer watching
        const val WHOLE_MAX_LONG = 960
        const val JPEG_QUALITY = 70
    }

    private val lock = Object()
    private var latest: Frame? = null
    private val seq = AtomicLong(0)
    @Volatile private var watchedUntilMs = 0L
    @Volatile private var encoding = false
    @Volatile private var lastOfferMs = 0L
    private val failures = AtomicLong(0)
    private val encoder = Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-remote-frames") }

    /** The remote's own loupe (the phone's screen keeps its own). */
    @Volatile var loupeOn = false
    @Volatile var loupeX = 0.5f
    @Volatile var loupeY = 0.5f

    /** A browser asked for a frame: keep encoding for a little while. */
    fun watched() { watchedUntilMs = SystemClock.elapsedRealtime() + WATCH_MS }

    val watching: Boolean get() = SystemClock.elapsedRealtime() < watchedUntilMs

    /** Stop encoding at once and drop the last frame (remote switched off, browser disconnected). */
    fun stop() {
        watchedUntilMs = 0L
        synchronized(lock) { latest = null; lock.notifyAll() }
    }

    /**
     * Called on the camera's analysis thread with each live frame (before it is closed). Cheap when nobody watches:
     * two field reads. [softwareZoom] is the app's own zoom on cameras that cannot zoom themselves (else 1).
     */
    fun offer(image: Image, orientation: Int, softwareZoom: Float) {
        val now = SystemClock.elapsedRealtime()
        if (now >= watchedUntilMs || encoding || now - lastOfferMs < INTERVAL_MS) return
        lastOfferMs = now
        encoding = true
        val w = image.width; val h = image.height
        val nv21 = try {
            Yuv.fromImage(image)
        } catch (e: Exception) {
            encoding = false
            failed("copy", e)
            return
        }
        val loupe = loupeOn
        val region = RemoteGeometry.frameRegion(softwareZoom, loupe, loupeX, loupeY)
        encoder.execute {
            try {
                val r = UprightFrame.convert(nv21, w, h, orientation, region, if (loupe) Int.MAX_VALUE else WHOLE_MAX_LONG)
                val out = ByteArrayOutputStream(64 * 1024)
                YuvImage(r.nv21, ImageFormat.NV21, r.w, r.h, null).compressToJpeg(Rect(0, 0, r.w, r.h), JPEG_QUALITY, out)
                val f = Frame(seq.incrementAndGet(), out.toByteArray(), region, SystemClock.elapsedRealtime())
                synchronized(lock) { latest = f; lock.notifyAll() }
            } catch (e: Throwable) {
                failed("encode", e)
            } finally {
                encoding = false
            }
        }
    }

    /** The newest frame after [afterSeq], waiting up to [timeoutMs] for one; null if none came. */
    fun await(afterSeq: Long, timeoutMs: Long): Frame? {
        val deadline = SystemClock.elapsedRealtime() + timeoutMs
        synchronized(lock) {
            while (true) {
                val f = latest
                if (f != null && f.seq > afterSeq) return f
                val left = deadline - SystemClock.elapsedRealtime()
                if (left <= 0) return null
                lock.wait(left)
            }
        }
    }

    /** Logged the first time and then every 100th, so a broken frame source cannot flood the log. */
    private fun failed(stage: String, e: Throwable) {
        val n = failures.incrementAndGet()
        if (n == 1L || n % 100 == 0L) {
            DiagnosticsLog.warn("remote.frame_failed", mapOf("stage" to stage, "count" to n,
                "exception" to e.javaClass.simpleName, "message" to e.message))
        }
    }
}
