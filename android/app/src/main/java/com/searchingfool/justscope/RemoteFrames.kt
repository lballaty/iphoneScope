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
//              - FrameLook (pure, unit-tested): while the phone's live view shows Enhanced and the picture
//                adjustments are not neutral, the frame gets the same adjustments (PictureAdjust.applyInPlace, Haze's
//                dark level from the frame's own histogram) on the encoder thread before the JPEG. Its cost is
//                measured and logged; if it averages more than 55 ms the whole picture steps down to 720, then 480 px
//                so the remote keeps ~10 frames a second.
//              - Field power saver on (powerSaver): at most 6 frames a second and no Enhanced look (iPhone 3d966a3).
//              - Battery package (2026-12-27, BatteryPolicy.kt StreamPolicy): the page asks for a rate with each frame
//                request (active 12/s, idle 4/s, resting 1/s, nothing while its tab is hidden); the saver and the
//                phone's heat cap it at 6/s; a Lucky or long-stack run pauses it. Smaller frames and lower JPEG
//                quality go with the slower rates. Logged as remote.stream_rate on every change.
//              - await(): the page asks for "a frame newer than N" and waits up to a moment for it, so a slow
//                browser simply gets fewer frames and nothing queues up.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c, J18): while a run's result builds up (LiveComposite.kt) the browser gets
//               that picture, one JPEG per render (at most one a second), and no live frames (publishComposite)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb
//               worker, feat/focusstreamrate): each sent frame's 48 x 64 grey copy feeds PictureActivity (is the picture
//               changing: focusing the scope by hand), read by RemoteControl's StreamDemandRule; the plan's log line
//               names why the page's rate was chosen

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

/**
 * The phone's Enhanced look on a remote frame: NV21 → ARGB → PictureAdjust.applyInPlace (the same maths as saved
 * photos and the phone's live shader) → NV21, so the JPEG encoder stays as it is. Full-range BT.601, the camera's
 * YUV. Pure (unit-tested).
 */
object FrameLook {
    /** Dark level for Haze from the frame's brightness (64-bin histogram, as PictureAdjust.darkLevel takes). */
    fun darkLevel(nv21: ByteArray, w: Int, h: Int): Float {
        val hist = IntArray(64)
        // Every 4th pixel each way is plenty for a 1 % level.
        for (y in 0 until h step 4) { val row = y * w; for (x in 0 until w step 4) hist[(nv21[row + x].toInt() and 0xFF) shr 2]++ }
        return PictureAdjust.darkLevel(hist)
    }

    fun toArgb(nv21: ByteArray, w: Int, h: Int, out: IntArray) {
        val uv0 = w * h
        for (y in 0 until h) {
            val row = y * w; val uvRow = uv0 + (y shr 1) * w
            for (x in 0 until w) {
                val yy = (nv21[row + x].toInt() and 0xFF) shl 10
                val i = uvRow + (x and 1.inv())
                val v = (nv21[i].toInt() and 0xFF) - 128
                val u = (nv21[i + 1].toInt() and 0xFF) - 128
                // 10-bit fixed point: 1.402, 0.344136, 0.714136, 1.772.
                val r = (yy + 1436 * v + 512) shr 10
                val g = (yy - 352 * u - 731 * v + 512) shr 10
                val b = (yy + 1815 * u + 512) shr 10
                out[row + x] = (0xFF shl 24) or (r.coerceIn(0, 255) shl 16) or (g.coerceIn(0, 255) shl 8) or b.coerceIn(0, 255)
            }
        }
    }

    /** ARGB → NV21 in [out]; each 2x2 block's colour is the average of its four pixels. [w] and [h] are even. */
    fun toNv21(px: IntArray, w: Int, h: Int, out: ByteArray) {
        val uv0 = w * h
        for (y in 0 until h) {
            val row = y * w
            for (x in 0 until w) {
                val p = px[row + x]
                val r = (p shr 16) and 255; val g = (p shr 8) and 255; val b = p and 255
                out[row + x] = ((306 * r + 601 * g + 117 * b + 512) shr 10).coerceIn(0, 255).toByte()
            }
        }
        for (by in 0 until h / 2) {
            val r0 = 2 * by * w; val r1 = r0 + w
            for (bx in 0 until w / 2) {
                val x = 2 * bx
                val p0 = px[r0 + x]; val p1 = px[r0 + x + 1]; val p2 = px[r1 + x]; val p3 = px[r1 + x + 1]
                val r = ((p0 shr 16) and 255) + ((p1 shr 16) and 255) + ((p2 shr 16) and 255) + ((p3 shr 16) and 255)
                val g = ((p0 shr 8) and 255) + ((p1 shr 8) and 255) + ((p2 shr 8) and 255) + ((p3 shr 8) and 255)
                val b = (p0 and 255) + (p1 and 255) + (p2 and 255) + (p3 and 255)
                // Sums of 4 pixels: 10-bit coefficients (0.5, 0.418688, 0.081312 / 0.168736, 0.331264, 0.5), and
                // the division by 4 within the shift (10 + 2 bits).
                val v = ((512 * r - 429 * g - 83 * b + 2048) shr 12) + 128
                val u = ((-173 * r - 339 * g + 512 * b + 2048) shr 12) + 128
                val o = uv0 + by * w + x
                out[o] = v.coerceIn(0, 255).toByte(); out[o + 1] = u.coerceIn(0, 255).toByte()
            }
        }
    }

    /** Applies [a] to the frame in place (NV21, even sides). */
    fun apply(nv21: ByteArray, w: Int, h: Int, a: Adjustments) {
        if (a.isNeutral) return
        val dark = if (a.haze > 0) darkLevel(nv21, w, h) else 0f
        val px = IntArray(w * h)
        toArgb(nv21, w, h, px)
        PictureAdjust.applyInPlace(px, w, h, a, dark)
        toNv21(px, w, h, nv21)
    }
}

class RemoteFrames {
    class Frame(val seq: Long, val jpeg: ByteArray, val region: FrameRegion, val atMs: Long)

    companion object {
        const val INTERVAL_MS = 100L          // ~10 frames a second, as the iPhone's remote
        const val WATCH_MS = 3_000L           // a browser that stops asking is no longer watching
        const val WHOLE_MAX_LONG = 960
        const val JPEG_QUALITY = 70
        /** The Enhanced look may take this long per frame (the rest of the 100 ms is the copy and the JPEG). */
        const val ADJUST_BUDGET_MS = 55.0
        /** Sizes the whole picture steps down through when the Enhanced look is too slow at 960 px. */
        val ADJUST_SIZES = listOf(960, 720, 480)
    }

    /** The phone's picture adjustments while its live view shows Enhanced and they are not neutral, else null. */
    @Volatile var adjustments: Adjustments? = null
    /**
     * Field power saver (FieldPowerSaver.kt, iPhone 3d966a3): at most 6 frames a second, Original (no adjustments).
     * Set by RemoteControl whenever the saver switches.
     */
    @Volatile var powerSaver = false
    /**
     * Battery package (BatteryPolicy.kt StreamPolicy): what the page asked for with its last frame request (null: an
     * older page, ~10 a second as before), whether the phone is warm (CameraController's heat rule), and whether a
     * Lucky or long-stack run is using every frame (the stream pauses).
     */
    @Volatile var demand: StreamDemand? = null
    /** Why [demand] was chosen (StreamDemandRule), for the remote.stream_rate log line; null for an older page. */
    @Volatile var demandWhy: String? = null
    /** Is the sent picture changing (feat/focusstreamrate)? Fed and reset on the encoder thread. */
    private val activity = PictureActivity()
    /** Milliseconds since the sent picture last changed (Long.MAX_VALUE: not since the stream started). */
    fun sincePictureChangeMs(nowMs: Long = SystemClock.elapsedRealtime()): Long = activity.sinceChangeMs(nowMs)
    @Volatile var warm = false
    @Volatile var runActive = false
    /** J18: a run's result so far is shown instead of the live picture (publishComposite); live frames are not sent. */
    @Volatile var compositeActive = false
    @Volatile private var planLogged: String? = null
    // Written on the encoder thread (reset by stop()): the measured cost of the look and the size it is applied at.
    @Volatile private var adjustMs = 0.0
    @Volatile private var adjustSizeIndex = 0
    @Volatile private var adjustedFrames = 0L

    private val lock = Object()
    private var latest: Frame? = null
    private val seq = AtomicLong(0)
    /**
     * Review 2026-12-27: stop() moves this on; an encode that started before it finishes into nothing, so a late frame
     * can never be republished to the next paired viewer after the stream was cleared.
     */
    private val generation = AtomicLong(0)
    /** The generation an encoder result must still match to be published (pure, for the unit test). */
    fun publishable(startedIn: Long): Boolean = startedIn == generation.get()
    @Volatile private var watchedUntilMs = 0L
    @Volatile private var encoding = false
    @Volatile private var lastOfferMs = 0L
    private val failures = AtomicLong(0)
    private val encoder = Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-remote-frames") }

    /** When the camera took each frame sent (android-play: the remote's "frame seen" photo, RemoteSeenFrame.kt). */
    val seen = SeenFrameIndex()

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
        generation.incrementAndGet()
        // The next browser measures the Enhanced look's cost afresh, from 960 px.
        adjustSizeIndex = 0; adjustedFrames = 0L
        synchronized(lock) { latest = null; lock.notifyAll() }
        seen.clear()
        encoder.execute { activity.reset() }
    }

    /**
     * Called on the camera's analysis thread with each live frame (before it is closed). Cheap when nobody watches:
     * two field reads. [softwareZoom] is the app's own zoom on cameras that cannot zoom themselves (else 1).
     * True when this frame was taken for the browser.
     */
    fun offer(image: Image, orientation: Int, softwareZoom: Float): Boolean {
        val now = SystemClock.elapsedRealtime()
        if (now >= watchedUntilMs) return false
        if (compositeActive) return false
        val saving = powerSaver
        val plan = StreamPolicy.plan(demand, saving, warm, runActive, demandWhy)
        logPlan(plan)
        if (plan.paused || encoding || now - lastOfferMs < maxOf(INTERVAL_MS / 2, plan.intervalMs)) return false
        val sensorNs = image.timestamp
        lastOfferMs = now
        encoding = true
        val w = image.width; val h = image.height
        val nv21 = try {
            Yuv.fromImage(image)
        } catch (e: Exception) {
            encoding = false
            failed("copy", e)
            return false
        }
        val loupe = loupeOn
        val region = RemoteGeometry.frameRegion(softwareZoom, loupe, loupeX, loupeY)
        val look = if (saving) null else adjustments
        val gen = generation.get()
        encoder.execute {
            try {
                val maxLong = when {
                    loupe -> Int.MAX_VALUE
                    look != null -> minOf(ADJUST_SIZES[adjustSizeIndex], plan.maxLong)
                    else -> plan.maxLong
                }
                val r = UprightFrame.convert(nv21, w, h, orientation, region, maxLong)
                // Is the picture changing (the scope's knob turned)? From the plain frame, before the Enhanced look.
                if (r.w >= PictureActivity.WIDTH && r.h >= PictureActivity.HEIGHT) {
                    activity.feed(PictureActivity.thumbnail(r.nv21, r.w, r.h), r.w, r.h, SystemClock.elapsedRealtime())
                }
                if (look != null) adjust(r, look, loupe)
                val out = ByteArrayOutputStream(64 * 1024)
                YuvImage(r.nv21, ImageFormat.NV21, r.w, r.h, null).compressToJpeg(Rect(0, 0, r.w, r.h), plan.quality, out)
                val f = Frame(seq.incrementAndGet(), out.toByteArray(), region, SystemClock.elapsedRealtime())
                synchronized(lock) {
                    if (!publishable(gen)) {
                        DiagnosticsLog.info("remote.frame_discarded", mapOf("why" to "stream stopped while it was encoding"))
                        return@execute
                    }
                    seen.record(f.seq, sensorNs, now)
                    latest = f; lock.notifyAll()
                }
            } catch (e: Throwable) {
                failed("encode", e)
            } finally {
                encoding = false
            }
        }
        return true
    }

    /**
     * The Enhanced look on the encoder thread, timed. When it costs more than ADJUST_BUDGET_MS on average (so the
     * remote would drop below ~10 frames a second), the whole picture is made at the next smaller size (960 → 720 →
     * 480 px) and that is logged once per step; the cost is logged with the first adjusted frame and then once a
     * minute.
     */
    private fun adjust(r: UprightFrame.Result, look: Adjustments, loupe: Boolean) {
        val t0 = System.nanoTime()
        FrameLook.apply(r.nv21, r.w, r.h, look)
        val ms = (System.nanoTime() - t0) / 1e6
        adjustMs = if (adjustedFrames == 0L) ms else adjustMs * 0.8 + ms * 0.2
        adjustedFrames++
        if (adjustedFrames == 1L || adjustedFrames % 600 == 0L) {
            DiagnosticsLog.info("remote.frame_adjusted", mapOf("w" to r.w, "h" to r.h, "ms" to "%.1f".format(java.util.Locale.US, ms),
                "averageMs" to "%.1f".format(java.util.Locale.US, adjustMs), "loupe" to loupe, "detail" to look.detail, "haze" to look.haze,
                "edge" to look.edge))
        }
        if (!loupe && adjustedFrames >= 5 && adjustMs > ADJUST_BUDGET_MS && adjustSizeIndex < ADJUST_SIZES.size - 1) {
            adjustSizeIndex++
            DiagnosticsLog.info("remote.frame_adjust_smaller", mapOf("averageMs" to "%.1f".format(java.util.Locale.US, adjustMs),
                "budgetMs" to ADJUST_BUDGET_MS, "from" to ADJUST_SIZES[adjustSizeIndex - 1], "to" to ADJUST_SIZES[adjustSizeIndex]))
            adjustedFrames = 0   // measure afresh at the new size
        }
    }

    /** Logs the stream's rate, size and quality whenever they change (with why: the page, the saver, the heat, a run). */
    private fun logPlan(p: StreamPolicy.Plan) {
        val text = if (p.paused) p.reason else "${p.fps}/s, ${p.maxLong} px, quality ${p.quality} (${p.reason})"
        if (text == planLogged) return
        planLogged = text
        DiagnosticsLog.info("remote.stream_rate", mapOf("line" to text, "fps" to p.fps, "maxLong" to p.maxLong,
            "quality" to p.quality, "paused" to p.paused))
    }

    /** J18: the result so far (an upright JPEG, the whole picture) as the browser's next frame. */
    fun publishComposite(jpeg: ByteArray) {
        if (!watching) return
        val f = Frame(seq.incrementAndGet(), jpeg, FrameRegion(0f, 0f, 1f, 1f), SystemClock.elapsedRealtime())
        synchronized(lock) { latest = f; lock.notifyAll() }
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
