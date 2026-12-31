// File: android/app/src/main/java/com/searchingfool/justscope/LiveComposite.kt
// Description: Watch a long exposure build up (J18, Design/Live-Long-Exposure.md) on the Android camera phone: one
//              LiveCompositeSession per run (Long exposure, long stack, 12-frame Stack, star-trail Repeat). The thread
//              that owns the run's accumulator calls combined() after each frame; at most once a second (and only with a
//              new frame in, LiveCompositeRules) the preview is sampled out of the accumulator (960 px), turned upright
//              by the first photo's EXIF orientation, published to the screen (CameraUiState.liveComposite) and, while
//              a browser watches, sent to it as one JPEG (quality 50) in place of the live frames. Logged with the
//              [LIVE_COMPOSITE] lines; end() writes the end line and the self-checks. LiveCompositeOverlay draws the
//              label ("Long exposure · frames: 8 · 0:08", ticking every second) and Stop and keep.
//              Cost per render: ≈ 0.7 M samples out of the accumulator, one 960 x 720 bitmap (2.8 MB), one JPEG only
//              while a browser watches; nothing per frame.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18/E8)
// Created: 2026-12-30

package com.searchingfool.justscope

import android.graphics.Bitmap
import android.os.SystemClock
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.ByteArrayOutputStream

/** What the screen shows: the run's kind, frames combined, when it started, and the latest preview (upright). */
data class LiveCompositeUi(val kind: LiveCompositeRules.Kind, val frames: Int, val startMs: Long, val preview: Bitmap?)

/**
 * One run's live composite. [publish] puts the screen state (null: the run ended); [remoteWatching] says whether a
 * browser watches; [remoteJpeg] sends it a preview. combined() and end() are called on the accumulator's own thread.
 */
class LiveCompositeSession(
    val kind: LiveCompositeRules.Kind,
    val startMs: Long = SystemClock.elapsedRealtime(),
    private val publish: (LiveCompositeUi?) -> Unit,
    private val remoteWatching: () -> Boolean,
    private val remoteJpeg: (ByteArray) -> Unit,
) {
    val tracker = LiveCompositeRules.Tracker(kind)
    /** EXIF orientation of the run's photos (the accumulators hold them as the camera wrote the pixels). */
    @Volatile var orientation = 1
    /** The run ended for the screen (the live view is back); late frames no longer render. */
    @Volatile var closed = false; private set
    @Volatile private var last: Bitmap? = null
    private var ended = false

    private fun elapsedS(now: Long = SystemClock.elapsedRealtime()) = (now - startMs) / 1000.0

    fun start() {
        DiagnosticsLog.info("live_composite.start", mapOf("code" to "LIVE_COMPOSITE", "kind" to kind.key, "blend" to kind.blend.key,
            "line" to LiveCompositeRules.startLine(kind)))
        publish(LiveCompositeUi(kind, 0, startMs, null))
    }

    /** A frame was combined ([frames] in all); renders when due with [render] (pixels, width, height at preview size). */
    fun combined(frames: Int, render: () -> Triple<IntArray, Int, Int>?) {
        if (closed) return
        tracker.combined(frames)
        val now = SystemClock.elapsedRealtime()
        if (!tracker.due(elapsedS(now))) {
            publish(LiveCompositeUi(kind, frames, startMs, last))
            return
        }
        val t0 = System.nanoTime()
        try {
            val (px, pw, ph) = render() ?: return
            val mean = LiveCompositeRules.meanLuma(px)
            val bmp = ReviewLoader.upright(Bitmap.createBitmap(px, pw, ph, Bitmap.Config.ARGB_8888), orientation)
            var jpegBytes = 0
            if (remoteWatching()) {
                val out = ByteArrayOutputStream(96 * 1024)
                bmp.compress(Bitmap.CompressFormat.JPEG, LiveCompositeRules.JPEG_QUALITY, out)
                jpegBytes = out.size()
                remoteJpeg(out.toByteArray())
            }
            val ms = (System.nanoTime() - t0) / 1e6
            val gap = tracker.rendered(elapsedS(now), ms)
            last = bmp
            if (closed) return
            publish(LiveCompositeUi(kind, frames, startMs, bmp))
            DiagnosticsLog.info("live_composite.refresh", mapOf("code" to "LIVE_COMPOSITE", "kind" to kind.key, "remoteJpegBytes" to jpegBytes,
                "line" to LiveCompositeRules.refreshLine(tracker.refreshes, frames, elapsedS(now), bmp.width, bmp.height, ms, mean, gap)))
        } catch (e: Throwable) {
            if (e is Error && e !is OutOfMemoryError) throw e
            // The run goes on without a preview this time; the next frame tries again.
            DiagnosticsLog.warn("live_composite.render_failed", mapOf("code" to "LIVE_COMPOSITE_RENDER_FAILED", "kind" to kind.key,
                "exception" to e.javaClass.simpleName, "message" to e.message))
        }
    }

    /** Stop and keep was pressed (on the phone or the remote). */
    fun stopAsked(from: String) {
        DiagnosticsLog.info("live_composite.stop_and_keep", mapOf("code" to "LIVE_COMPOSITE", "kind" to kind.key,
            "line" to LiveCompositeRules.stopLine(kind, tracker.frames, from)))
    }

    /** The live view comes back (any thread); the end line is written by end(). */
    fun close() {
        if (closed) return
        closed = true
        publish(null)
    }

    /**
     * The end line and the self-checks (the accumulator's thread, after the last frame). [previewMean] / [resultMean]:
     * for mean runs, the preview of the final accumulator and the saved result's mean (both linear luma).
     */
    fun end(previewMean: Double? = null, resultMean: Double? = null) {
        close()
        if (ended) return
        ended = true
        val details = mapOf("code" to "LIVE_COMPOSITE", "kind" to kind.key, "refreshes" to tracker.refreshes, "frames" to tracker.frames)
        DiagnosticsLog.info("live_composite.end", details + ("line" to tracker.endLine(elapsedS())))
        val cadence = details + ("line" to tracker.cadenceLine())
        if (tracker.cadencePass) DiagnosticsLog.info("live_composite.self_check", cadence) else DiagnosticsLog.warn("live_composite.self_check", cadence)
        if (kind.blend == LiveCompositeRules.Blend.MEAN && previewMean != null && resultMean != null) {
            val m = details + ("line" to LiveCompositeRules.meanLine(previewMean, resultMean))
            if (LiveCompositeRules.meanPass(previewMean, resultMean)) DiagnosticsLog.info("live_composite.self_check", m)
            else DiagnosticsLog.warn("live_composite.self_check", m)
        }
    }
}

/** The label (frames and elapsed time, ticking each second) and Stop and keep, over the composite picture. */
@Composable
fun LiveCompositeOverlay(ui: LiveCompositeUi, onStop: () -> Unit, modifier: Modifier = Modifier) {
    var now by remember { mutableLongStateOf(SystemClock.elapsedRealtime()) }
    LaunchedEffect(ui.startMs) {
        while (true) {
            now = SystemClock.elapsedRealtime()
            kotlinx.coroutines.delay(1000)
        }
    }
    val time = LiveCompositeRules.elapsedText((now - ui.startMs) / 1000.0)
    val label = stringResource(when (ui.kind) {
        LiveCompositeRules.Kind.LONG_EXPOSURE -> R.string.live_composite_long_exposure
        LiveCompositeRules.Kind.STACK -> R.string.live_composite_stack
        LiveCompositeRules.Kind.LONG_STACK -> R.string.live_composite_long_stack
        LiveCompositeRules.Kind.STAR_TRAILS -> R.string.live_composite_star_trails
    }, ui.frames, time)
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        // One line that shrinks to fit 320 dp (the longest, Czech "Dlouhé skládání · snímků: 300 · 1:02:03").
        Box(Modifier.padding(horizontal = 8.dp).background(th.action, RoundedCornerShape(6.dp)).padding(horizontal = 10.dp, vertical = 4.dp)
            .testTag("live-composite-label")) {
            FitText(label, color = th.onAction, maxSp = 14f, minSp = 9f, weight = FontWeight.Bold, align = TextAlign.Center)
        }
        Text(stringResource(R.string.live_composite_stop_keep), color = th.onError, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1,
            modifier = Modifier.padding(top = 6.dp).background(th.error, RoundedCornerShape(16.dp)).clickable { onStop() }
                .padding(horizontal = 14.dp, vertical = 7.dp).testTag("live-composite-stop"))
    }
}
