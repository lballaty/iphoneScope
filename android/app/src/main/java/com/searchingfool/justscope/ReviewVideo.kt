// File: android/app/src/main/java/com/searchingfool/justscope/ReviewVideo.kt
// Description: Review's videos (release plan E11, Design/Video-Settings.md "Review" and decision 6), the Android
//              counterpart of the iPhone's ReviewVideoView.swift / VideoFrameRecord.swift:
//                - VideoFrameRecord (pure, JVM-tested): the frame line "Frame 12 of 150 at 0:00.40 from <video>", the
//                  new photo's caption and setup record (the video's record plus mode VideoFrame and the source*
//                  fields, as the iPhone writes them), the grid badge's length text;
//                - VideoFrames: a video's facts (upright size, frame rate, length, frames) and one frame taken from the
//                  file with MediaMetadataRetriever OPTION_CLOSEST (the exact frame, not the nearest key frame),
//                  upright, at full resolution or scaled for the screen;
//                - VideoFrameSave: "Save this frame as a photo": the frame at the video's full resolution, upright,
//                  JPEG 95, with the video's setup record (its MP4 XMP box, Mp4Xmp) carried into the photo's XMP plus
//                  the frame line; saved to Pictures/justScope; every step logged with values;
//                - ReviewVideoView: the frame viewer: play / pause (VideoView), ◀ ▶ one frame, a scrubber,
//                  "Frame 12 of 150 · 0:00.40", and Save this frame as a photo.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30

package com.searchingfool.justscope

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Matrix
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Environment
import android.os.SystemClock
import android.provider.MediaStore
import android.widget.VideoView
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.FileInputStream
import java.util.Locale

// ---- The new photo's record (pure) ---------------------------------------------------------------------------------

object VideoFrameRecord {
    const val MODE = "VideoFrame"

    /** "0:00.40": the frame's start, minutes:seconds with hundredths (as VideoFrameStep.logText). */
    fun timeText(frame: Int, fps: Double): String = VideoFrameStep.timeText(maxOf(0, frame), fps)

    /** A grid badge's length: "0:05", "12:34", "1:02:03" (whole seconds, rounded down). */
    fun durationText(seconds: Double): String {
        val s = if (seconds.isFinite()) maxOf(0, seconds.toInt()) else 0
        return if (s >= 3600) String.format(Locale.US, "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
            else String.format(Locale.US, "%d:%02d", s / 60, s % 60)
    }

    /** "Frame 12 of 150 at 0:00.40 from justScope_…_Video_003" (English, like the rest of the setup record). */
    fun frameLine(index: Int, count: Int, fps: Double, videoName: String) =
        "Frame ${index + 1} of $count at ${timeText(index, fps)} from $videoName"

    /** The video's name without extension. */
    fun baseName(name: String?): String = (name ?: "video").substringBeforeLast('.')

    /** Plain decimal with "." whatever the region, at most 6 decimals, no trailing zeros (as the iPhone's number). */
    fun number(v: Double): String = String.format(Locale.US, "%.6f", v).trimEnd('0').trimEnd('.')

    /**
     * The new photo's caption and setup JSON from the video's [caption] and [setupJson] (null when the video carries
     * none): the caption keeps the video's (its own name at the end replaced) and adds the frame line and the photo's
     * name; the JSON gains mode VideoFrame, photoName and the source* fields.
     */
    fun photo(caption: String?, setupJson: String?, index: Int, count: Int, fps: Double, videoName: String, photoName: String?): Pair<String, String> {
        var base = caption?.takeIf { it.isNotBlank() } ?: "justScope"
        val o = setupJson?.let { runCatching { JSONObject(it) }.getOrNull() } ?: JSONObject()
        listOfNotNull(o.optString("photoName").takeIf { it.isNotEmpty() }, videoName).forEach { n ->
            if (base.endsWith(" · $n")) { base = base.dropLast(n.length + 3); return@forEach }
        }
        val parts = listOfNotNull(base, frameLine(index, count, fps, videoName), photoName?.takeIf { it.isNotEmpty() })
        if (!o.has("schemaVersion")) o.put("schemaVersion", "1")
        o.put("mode", MODE)
        if (!photoName.isNullOrEmpty()) o.put("photoName", photoName) else o.remove("photoName")
        o.put("sourceVideoName", videoName)
        o.put("sourceFrame", "${index + 1}")
        o.put("sourceFrameCount", "$count")
        o.put("sourceFrameSeconds", number(index / maxOf(fps, 1.0)))
        o.put("sourceVideoFPS", number(fps))
        return parts.joinToString(" · ") to o.toString()
    }
}

// ---- Frames from the file ------------------------------------------------------------------------------------------

/** A video's facts: upright pixels, frame rate, length, frames. */
data class VideoFacts(val width: Int, val height: Int, val fps: Double, val duration: Double, val frameCount: Int, val rotation: Int) {
    val logText get() = String.format(Locale.US, "%dx%d, %.2f fps, %.2f s, %d frames", width, height, fps, duration, frameCount)
}

object VideoFrames {
    fun facts(context: Context, uri: Uri): VideoFacts? = try {
        val m = MediaMetadataRetriever()
        try {
            m.setDataSource(context, uri)
            val w = m.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
            val h = m.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
            val rot = m.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            val ms = m.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            val frames = m.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)?.toIntOrNull()
            val captureFps = m.extractMetadata(MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE)?.toDoubleOrNull()
            val d = ms / 1000.0
            // The file's own count over its length; else the recorded capture rate; else 30, the app's own default.
            val fps = when {
                frames != null && frames > 0 && d > 0 -> frames / d
                captureFps != null && captureFps > 0 -> captureFps
                else -> 30.0
            }
            val upright = if (rot % 180 == 90) h to w else w to h
            VideoFacts(upright.first, upright.second, fps, d, frames ?: VideoFrameStep.frameCount(d, fps), rot)
        } finally { m.release() }
    } catch (e: Exception) {
        DiagnosticsLog.warn("review.video_unreadable", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        null
    }

    /**
     * The frame at [timeUs] (OPTION_CLOSEST: the exact frame), upright; [maxSide] > 0 scales it for the screen,
     * 0 = full resolution. The retriever returns frames turned upright on current Android; a frame still in the
     * stored orientation (older versions) is turned here, logged once per call.
     */
    fun frame(context: Context, uri: Uri, timeUs: Long, maxSide: Int, facts: VideoFacts? = null): Bitmap? = try {
        val m = MediaMetadataRetriever()
        try {
            m.setDataSource(context, uri)
            val f = facts ?: facts(context, uri)
            val raw = if (maxSide > 0 && f != null) {
                val scale = minOf(1.0, maxSide.toDouble() / maxOf(f.width, f.height))
                m.getScaledFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST,
                    maxOf(1, (f.width * scale).toInt()), maxOf(1, (f.height * scale).toInt()))
            } else m.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST)
            if (raw != null && f != null && f.rotation % 180 == 90 && (raw.width > raw.height) != (f.width > f.height)) {
                DiagnosticsLog.info("review.video_frame_turned", mapOf("rotation" to f.rotation, "frame" to "${raw.width}x${raw.height}"))
                Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, Matrix().apply { postRotate(f.rotation.toFloat()) }, true)
            } else raw
        } finally { m.release() }
    } catch (e: Exception) {
        DiagnosticsLog.warn("review.video_frame_failed", mapOf("timeUs" to timeUs, "exception" to e.javaClass.simpleName, "message" to e.message))
        null
    }
}

// ---- Save this frame as a photo ------------------------------------------------------------------------------------

object VideoFrameSave {
    /** Saves frame [index] of [p] as a new photo; returns its gallery address. Throws (with the step named) on failure. */
    fun save(context: Context, p: ReviewPhoto, facts: VideoFacts, index: Int): Uri {
        val t0 = SystemClock.elapsedRealtime()
        val uri = Uri.parse(p.uri)
        val videoName = VideoFrameRecord.baseName(p.name)
        val timeUs = (VideoFrameStep.time(index, facts.fps) * 1_000_000).toLong()
        val bmp = VideoFrames.frame(context, uri, timeUs, 0, facts) ?: throw java.io.IOException("the frame could not be read")
        val tFrame = SystemClock.elapsedRealtime()
        DiagnosticsLog.info("review.frame_read", mapOf("photo" to ReviewRules.ref(p.id), "frame" to index + 1, "of" to facts.frameCount,
            "timeUs" to timeUs, "px" to "${bmp.width}x${bmp.height}", "video" to facts.logText, "ms" to tFrame - t0))
        // The video's record (MP4 XMP box): caption, setup JSON and the location fields.
        val xmp = context.contentResolver.openFileDescriptor(uri, "r")?.use { pfd -> FileInputStream(pfd.fileDescriptor).channel.use { Mp4Xmp.read(it) } }
        val record = ReviewMetadata.parse(xmp, null)
        val fields = ReviewMetadata.fields(xmp)
        val geo = fields.filterKeys { ReviewMetadata.isGeoField(it) }.toList()
        val photoName = "${videoName}_frame${String.format(Locale.US, "%04d", index + 1)}"
        val (caption, json) = VideoFrameRecord.photo(record.caption, fields["setup"], index, facts.frameCount, facts.fps, videoName, photoName)
        val jpeg = java.io.ByteArrayOutputStream().use { out ->
            if (!bmp.compress(Bitmap.CompressFormat.JPEG, 95, out)) throw java.io.IOException("the frame could not be made into a JPEG")
            out.toByteArray()
        }
        val bytes = Captions.insertXmp(jpeg, Captions.xmp(caption, json, geo))
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "$photoName.jpg")
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            put(MediaStore.Images.Media.RELATIVE_PATH, PhotoNaming.relativePath(context, Environment.DIRECTORY_PICTURES))
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val out = context.contentResolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values)
            ?: throw java.io.IOException("the gallery refused a new photo")
        try {
            context.contentResolver.openOutputStream(out)?.use { it.write(bytes) } ?: throw java.io.IOException("could not write the photo")
            context.contentResolver.update(out, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            runCatching { context.contentResolver.delete(out, null, null) }
            throw e
        }
        DiagnosticsLog.info("review.frame_saved", mapOf("line" to String.format(Locale.US,
            "review: frame saved %s: %dx%d from %s, setup record %d fields, %d ms", ReviewRules.ref(p.id), bmp.width, bmp.height, videoName,
            fields.size + 5, SystemClock.elapsedRealtime() - t0), "bytes" to bytes.size, "geoFields" to geo.size, "frame" to index + 1))
        return out
    }
}

// ---- The frame viewer ----------------------------------------------------------------------------------------------

/**
 * A video in Review: paused, the exact frame from the file (stepping ◀ ▶, the scrubber); playing, the system's
 * VideoView, its position read 10 times a second for the frame number. "Save this frame as a photo" below.
 * [active]: this page is the one shown (others stay on their first frame and do not play).
 */
@Composable
fun ReviewVideoView(p: ReviewPhoto, active: Boolean, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val uri = remember(p.uri) { Uri.parse(p.uri) }
    var facts by remember(p.id) { mutableStateOf<VideoFacts?>(null) }
    var unreadable by remember(p.id) { mutableStateOf(false) }
    var frame by remember(p.id) { mutableIntStateOf(0) }
    var playing by remember(p.id) { mutableStateOf(false) }
    var shown by remember(p.id) { mutableStateOf<Bitmap?>(null) }
    var message by remember(p.id) { mutableStateOf<String?>(null) }
    var saving by remember(p.id) { mutableStateOf(false) }
    var videoView by remember(p.id) { mutableStateOf<VideoView?>(null) }
    LaunchedEffect(p.id) {
        val f = withContext(Dispatchers.IO) { VideoFrames.facts(context, uri) }
        facts = f; unreadable = f == null
        DiagnosticsLog.info("review.video_shown", mapOf("photo" to ReviewRules.ref(p.id), "facts" to f?.logText))
    }
    // Swiped away: stop playing.
    LaunchedEffect(active) { if (!active && playing) { playing = false; videoView?.pause() } }
    val f = facts
    // The paused frame, read from the file (screen-sized).
    LaunchedEffect(p.id, f, frame, playing) {
        if (f == null || playing) return@LaunchedEffect
        val us = (VideoFrameStep.time(frame, f.fps) * 1_000_000).toLong()
        shown = withContext(Dispatchers.IO) { VideoFrames.frame(context, uri, us, 1440, f) }
    }
    // While playing: the frame number follows the player.
    LaunchedEffect(playing) {
        while (playing && f != null) {
            val v = videoView
            if (v != null) {
                frame = VideoFrameStep.step(VideoFrameStep.frame(v.currentPosition / 1000.0, f.fps), 0, f.frameCount)
                if (!v.isPlaying && v.currentPosition > 0) { playing = false; DiagnosticsLog.info("review.video_play", mapOf("action" to "ended", "frame" to frame + 1)) }
            }
            delay(100)
        }
    }
    fun step(delta: Int) {
        val fc = f ?: return
        if (playing) { playing = false; videoView?.pause() }
        frame = VideoFrameStep.step(frame, delta, fc.frameCount)
        DiagnosticsLog.info("review.video_step", mapOf("line" to "review: video ${VideoFrameStep.logText(frame, fc.frameCount, fc.fps)} (step ${if (delta > 0) "+" else ""}$delta)"))
    }
    Column(modifier.testTag("review-video")) {
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            if (unreadable) Text(stringResource(R.string.review_video_unreadable), color = th.text, fontSize = 14.sp)
            if (active && f != null) {
                AndroidView(factory = { ctx -> VideoView(ctx).apply { setVideoURI(uri) } .also { videoView = it } },
                    modifier = Modifier.fillMaxSize().testTag("review-video-player"))
                DisposableEffect(p.id) { onDispose { videoView?.stopPlayback(); videoView = null } }
            }
            // Paused: the exact frame from the file over the player.
            if (!playing) shown?.let {
                Image(it.asImageBitmap(), null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize().background(th.background)
                    .testTag("review-video-frame"))
            }
        }
        if (f != null && active) {
            Text(stringResource(R.string.review_frame, frame + 1, f.frameCount, VideoFrameRecord.timeText(frame, f.fps)), color = th.text,
                fontSize = 13.sp, textAlign = TextAlign.Center, maxLines = 1, modifier = Modifier.fillMaxWidth().testTag("review-video-position"))
            Slider(value = frame.toFloat(), onValueChange = { v ->
                if (playing) { playing = false; videoView?.pause() }
                frame = v.toInt().coerceIn(0, f.frameCount - 1)
            }, onValueChangeFinished = {
                DiagnosticsLog.info("review.video_scrub", mapOf("line" to "review: video ${VideoFrameStep.logText(frame, f.frameCount, f.fps)} (scrubber)"))
            }, valueRange = 0f..maxOf(1f, (f.frameCount - 1).toFloat()), modifier = Modifier.padding(horizontal = 12.dp).testTag("review-video-scrubber"))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { step(-1) }, enabled = frame > 0, modifier = Modifier.testTag("review-video-back")) {
                    Text("◀", fontSize = 18.sp, color = th.text)
                }
                TextButton(onClick = {
                    val v = videoView ?: return@TextButton
                    if (playing) {
                        v.pause(); playing = false
                        frame = VideoFrameStep.step(VideoFrameStep.frame(v.currentPosition / 1000.0, f.fps), 0, f.frameCount)
                    } else {
                        // Plays from the frame shown (the start again after the last frame).
                        val from = if (frame >= f.frameCount - 1) 0 else frame
                        v.seekTo((VideoFrameStep.time(from, f.fps) * 1000).toInt()); v.start(); playing = true
                    }
                    DiagnosticsLog.info("review.video_play", mapOf("action" to if (playing) "play" else "pause", "frame" to frame + 1, "of" to f.frameCount))
                }, modifier = Modifier.testTag("review-video-play")) {
                    Text(stringResource(if (playing) R.string.review_pause else R.string.review_play), color = th.action, fontSize = 15.sp)
                }
                TextButton(onClick = { step(1) }, enabled = frame < f.frameCount - 1, modifier = Modifier.testTag("review-video-forward")) {
                    Text("▶", fontSize = 18.sp, color = th.text)
                }
            }
            TextButton(enabled = !saving, onClick = {
                saving = true; message = null
                val at = frame
                scope.launch {
                    message = try {
                        withContext(Dispatchers.IO) { VideoFrameSave.save(context, p, f, at) }
                        context.getString(R.string.review_frame_saved)
                    } catch (e: Exception) {
                        context.getString(R.string.review_frame_not_saved, DiagnosticsLog.error("review.frame_not_saved",
                            mapOf("code" to "REVIEW_FRAME_NOT_SAVED", "photo" to ReviewRules.ref(p.id), "frame" to at + 1), e))
                    }
                    saving = false
                }
            }, modifier = Modifier.fillMaxWidth().testTag("review-save-frame")) {
                Text(stringResource(R.string.review_save_frame), color = th.action, fontSize = 14.sp, maxLines = 2, textAlign = TextAlign.Center)
            }
            message?.let { Text(it, color = th.text, fontSize = 12.sp, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().testTag("review-frame-message")) }
        }
    }
}
