// File: android/app/src/test/java/com/searchingfool/justscope/VideoSettingsTest.kt
// Description: JVM tests for the video settings' rules (VideoSettings.kt, Design/Video-Settings.md), the same cases as
//              the iPhone's Mac check Tools/VideoSettings/VideoSettingsCheck: the format chosen for each setting on an
//              iPhone 12/13-like format list (4:3 only, the 16:9 video a centre crop), every fallback and its reason,
//              the offered choices, the crop and the live mask, the bitrate and MB a minute, minutes that fit, the
//              slowest shutter for a frame rate, the heat advice, frame-by-frame stepping, the stabilisation default per
//              Scope mode, decoding of old or unknown stored values, the refusals while recording, what the remote is
//              told and the sound level bar. Android only: Camera2's lists as candidates (VideoCandidates), the AE
//              target range for an exact rate, Android's thermal status mapped to the four states, getMaxAmplitude as
//              dBFS, the old "Stabilize video" switch read, and Review's saved-frame record (ReviewVideo.kt
//              VideoFrameRecord: frame line, caption, source* fields).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class VideoSettingsTest {
    private val std = VideoStabilization.STANDARD
    private val cin = VideoStabilization.CINEMATIC

    /** An iPhone 12/13 wide camera's formats as AVFoundation lists them, shortened (same list as the Mac check). */
    private val iphone = listOf(
        VideoFormatCandidate(0, 640, 480, 1.0, 30.0, setOf(std), binned = true),
        VideoFormatCandidate(1, 1280, 720, 1.0, 240.0, setOf(std), binned = true),
        VideoFormatCandidate(2, 1920, 1080, 1.0, 60.0, setOf(std, cin)),
        VideoFormatCandidate(3, 1920, 1440, 1.0, 60.0, setOf(std, cin), fullRange = false),
        VideoFormatCandidate(4, 1920, 1440, 1.0, 60.0, setOf(std, cin), fullRange = true),
        VideoFormatCandidate(5, 3840, 2160, 1.0, 60.0, setOf(std, cin)),
        VideoFormatCandidate(6, 4032, 3024, 1.0, 30.0, setOf(std)),
    )

    private fun choose(s: VideoSettings, mode: String? = "scope", list: List<VideoFormatCandidate> = iphone) =
        VideoFormatRules.choose(s, mode, list)!!

    // ---- usable and offered ----

    @Test fun usableFormatsAreTheFourByThreeOnes() = assertEquals(listOf(0, 3, 4, 6), VideoFormatRules.usable(iphone).map { it.index })

    @Test fun offeredResolutions() = assertEquals(VideoResolution.entries.toList(), VideoFormatRules.offeredResolutions(iphone))

    @Test fun frameRatesAt1080pHaveNo120() = assertEquals(listOf(24, 25, 30, 60), VideoFormatRules.offeredFrameRates(iphone, VideoResolution.HD1080))

    @Test fun frameRatesAt4k() = assertEquals(listOf(24, 25, 30), VideoFormatRules.offeredFrameRates(iphone, VideoResolution.UHD4K))

    @Test fun stabilisationOffered() {
        assertEquals(listOf(VideoStabilization.OFF, std), VideoFormatRules.offeredStabilization(iphone, VideoResolution.UHD4K, 30))
        assertEquals(VideoStabilization.entries.toList(), VideoFormatRules.offeredStabilization(iphone, VideoResolution.HD1080, 30))
    }

    // ---- the default setting ----

    @Test fun defaultIs1080p30From1920x1440FullRange() {
        val c = choose(VideoSettings())
        assertEquals(VideoResolution.HD1080, c.resolution)
        assertEquals(30, c.fps)
        assertEquals(4, c.candidate.index)
        assertEquals(VideoStabilization.OFF, c.stabilization)
        assertTrue(c.fallbacks.isEmpty())
        assertEquals(VideoCrop(0, 180, 1920, 1080), c.crop)
        val line = VideoFormatRules.logLine(c, "hvc1", hevc = true, sound = false)
        assertTrue(line, line.contains("[VIDEO_FORMAT]") && line.contains("from 1920x1440") && line.contains("crop 1920x1080 at 0,180") &&
            line.contains("~8.0 Mb/s") && line.contains("fallbacks: none"))
        assertEquals("video format [VIDEO_FORMAT]: 1080p 30 fps from 1920x1440 (format's fps 1-60, binned no, full range yes), crop 1920x1080 at 0,180, stabilisation Off, hvc1 ~8.0 Mb/s (60 MB/min), sound off; fallbacks: none", line)
    }

    @Test fun stabilisationDefaultPerScopeMode() {
        assertEquals(std, choose(VideoSettings(), "noScope").stabilization)
        assertEquals(VideoStabilization.OFF, VideoFormatRules.defaultStabilization(null))
        assertEquals(VideoStabilization.OFF, VideoSettings().effectiveStabilization("scope"))
    }

    // ---- 4K and fallbacks ----

    @Test fun fourK30From4032x3024() {
        val c = choose(VideoSettings(VideoResolution.UHD4K, 30))
        assertEquals(6, c.candidate.index)
        assertTrue(c.fallbacks.isEmpty())
        assertEquals(VideoCrop(0, 378, 4032, 2268), c.crop)
    }

    @Test fun fourK60FallsBackTo4K30() {
        val c = choose(VideoSettings(VideoResolution.UHD4K, 60))
        assertEquals(VideoResolution.UHD4K, c.resolution)
        assertEquals(30, c.fps)
        assertEquals(listOf("60 fps not offered at 4K: 30 fps"), c.fallbacks)
    }

    @Test fun fourKCinematicFallsBackToStandard() {
        val c = choose(VideoSettings(VideoResolution.UHD4K, 30, stabilization = cin))
        assertEquals(std, c.stabilization)
        assertEquals(1, c.fallbacks.size)
    }

    @Test fun hundredTwentyNotOfferedFallsBackTo60() {
        val c = choose(VideoSettings(VideoResolution.HD1080, 120))
        assertEquals(60, c.fps)
        assertEquals(4, c.candidate.index)
    }

    @Test fun seven20p25FromThe1920x1440Format() {
        val c = choose(VideoSettings(VideoResolution.HD720, 25))
        assertEquals(1920, c.candidate.width)
        assertEquals(25, c.fps)
    }

    @Test fun phoneWithoutALargeFourByThreeFormat() {
        val small = listOf(VideoFormatCandidate(0, 1440, 1080, 15.0, 30.0, emptySet()),
            VideoFormatCandidate(1, 3840, 2160, 15.0, 30.0, setOf(std)))
        assertEquals(listOf(VideoResolution.HD720), VideoFormatRules.offeredResolutions(small))
        val c = choose(VideoSettings(VideoResolution.UHD4K, 30, stabilization = std), list = small)
        assertEquals(VideoResolution.HD720, c.resolution)
        assertEquals(3, c.fallbacks.size)
        assertEquals(VideoStabilization.OFF, c.stabilization)
    }

    @Test fun noUsableFormatIsNull() = assertNull(VideoFormatRules.choose(VideoSettings(), null, listOf(iphone[1])))

    @Test fun aFastFourByThreeFormatOffers120ButThirtyStaysOnTheFullFormat() {
        val fast = iphone + VideoFormatCandidate(7, 1920, 1440, 1.0, 120.0, setOf(std), binned = true)
        assertTrue(VideoFormatRules.offeredFrameRates(fast, VideoResolution.HD1080).contains(120))
        assertEquals(4, choose(VideoSettings(), list = fast).candidate.index)
    }

    // ---- crop and mask ----

    @Test fun liveMask() {
        val m = VideoFormatRules.uprightMask(1920, 1440)
        assertEquals(0.0, m[1], 1e-6); assertEquals(1.0, m[3], 1e-6)
        assertEquals(0.75, m[2], 1e-6); assertEquals(0.125, m[0], 1e-6)
    }

    // ---- bitrate and sizes ----

    @Test fun bitrates() {
        val b1080 = VideoFormatRules.bitrate(1920, 1080, 30, true)
        assertTrue("$b1080", abs(b1080 - 8_000_000) < 100_000)
        assertTrue(abs(VideoFormatRules.bitrate(1920, 1080, 30, false) - b1080 * 2) <= 1)
        val b4k60 = VideoFormatRules.bitrate(3840, 2160, 60, true)
        assertTrue("$b4k60", b4k60 in 40_000_001..59_999_999)
        assertEquals(60.0, VideoFormatRules.megabytesPerMinute(8_000_000, false), 1e-9)
        assertEquals(60.96, VideoFormatRules.megabytesPerMinute(8_000_000, true), 1e-9)
        assertEquals(100, VideoFormatRules.minutesThatFit(6_500_000_000, 8_000_000, false))
        assertEquals(0, VideoFormatRules.minutesThatFit(400_000_000, 8_000_000, false))
    }

    // ---- shutter while recording ----

    @Test fun shutterClampedTo1OverFps() {
        assertEquals(1.0 / 30, VideoFormatRules.slowestShutter(30), 1e-12)
        assertEquals(1.0 / 30, VideoFormatRules.shutterForRecording(1.0 / 15, 30)!!, 1e-12)
        assertNull(VideoFormatRules.shutterForRecording(1.0 / 60, 60))
        assertEquals(1.0 / 60, VideoFormatRules.shutterForRecording(1.0 / 30, 60)!!, 1e-12)
    }

    // ---- heat ----

    @Test fun heatAdvice() {
        val r = VideoFormatRules
        assertNull(r.heatAdvice(0, VideoResolution.UHD4K, 60, cin))
        assertNull(r.heatAdvice(1, VideoResolution.HD1080, 30, std))
        assertEquals(VideoFormatRules.HeatAdvice.WARM_HEAVY, r.heatAdvice(1, VideoResolution.UHD4K, 30, VideoStabilization.OFF))
        assertEquals(VideoFormatRules.HeatAdvice.WARM_HEAVY, r.heatAdvice(1, VideoResolution.HD720, 60, VideoStabilization.OFF))
        assertEquals(VideoFormatRules.HeatAdvice.WARM_HEAVY, r.heatAdvice(1, VideoResolution.HD1080, 30, cin))
        assertEquals(VideoFormatRules.HeatAdvice.HOT, r.heatAdvice(2, VideoResolution.HD720, 24, VideoStabilization.OFF))
        assertEquals(VideoFormatRules.HeatAdvice.CRITICAL, r.heatAdvice(3, VideoResolution.HD720, 24, VideoStabilization.OFF))
        assertEquals(VideoSettings(VideoResolution.HD1080, 30, true, std),
            r.lighter(VideoSettings(VideoResolution.UHD4K, 60, true, cin)))
        assertFalse(r.droppedWorthWarning(2)); assertTrue(r.droppedWorthWarning(3))
        assertEquals(2.0, r.droppedPercent(3, 5.0, 30), 1e-9)
    }

    @Test fun androidThermalStatusAsFourStates() {
        assertEquals(listOf(0, 1, 2, 3, 3, 3, 3), (0..6).map { VideoFormatRules.thermalStateOf(it) })
        val line = VideoFormatRules.heatLine(1, VideoSettings(VideoResolution.UHD4K, 30), VideoFormatRules.HeatAdvice.WARM_HEAVY)
        assertEquals("video heat [VIDEO_HEAT]: thermal fair with 4K 30 fps: warned warmHeavy (lighter: 1080p 30 fps)", line)
    }

    // ---- frame stepping ----

    @Test fun frameStepping() {
        assertEquals(0, VideoFrameStep.frame(0.0, 30.0))
        assertEquals(12, VideoFrameStep.frame(0.4, 30.0))
        assertEquals(12, VideoFrameStep.frame(VideoFrameStep.time(12, 30.0), 30.0))
        assertTrue((0 until 300).all { VideoFrameStep.frame(VideoFrameStep.time(it, 29.97), 29.97) == it })
        assertEquals(150, VideoFrameStep.frameCount(5.0, 30.0))
        assertEquals(0, VideoFrameStep.step(0, -1, 150))
        assertEquals(149, VideoFrameStep.step(149, 1, 150))
        assertEquals("frame 13 of 150 · 0:00.40", VideoFrameStep.logText(12, 150, 30.0))
        assertEquals("0:00.40", VideoFrameStep.timeText(12, 30.0))
    }

    // ---- refusals while recording ----

    private fun hold(kind: String, manual: Boolean = false, locked: Boolean = false, wbAuto: Boolean = true, focus: Boolean = false) =
        VideoRecordingHold.refusal(kind, manual, locked, wbAuto, focus)

    @Test fun manualSettingsHeldWhileRecording() {
        assertEquals(VideoRecordingHold.Held.EXPOSURE, hold("autoExposure", manual = true))
        assertNull(hold("autoExposure"))
        assertEquals(VideoRecordingHold.Held.EXPOSURE, hold("toggleExposureLock", locked = true))
        assertNull(hold("toggleExposureLock"))
        assertEquals(VideoRecordingHold.Held.WHITE_BALANCE, hold("autoWhiteBalance", wbAuto = false))
        assertEquals(VideoRecordingHold.Held.FOCUS, hold("focusAt", focus = true))
        assertEquals(VideoRecordingHold.Held.EXPOSURE, hold("focusAt", manual = true))
        assertNull(hold("focusAt"))
        assertNull(hold("setManualExposure", manual = true))
        assertNull(hold("setLensPosition", focus = true))
        assertNull(hold("setWhiteBalance", wbAuto = false))
        assertTrue(VideoRecordingHold.logLine(VideoRecordingHold.Held.EXPOSURE, "autoExposure", "remote").contains("[VIDEO_EXPOSURE]"))
    }

    // ---- what the remote is told ----

    @Test fun offeredForTheRemote() {
        val o = VideoOffered.make(VideoSettings(VideoResolution.UHD4K, 60, true), "scope", iphone, true,
            listOf(VideoMicrophone("built-in", "iPhone Microphone")), 10_000_000_000)!!
        assertEquals(VideoResolution.UHD4K, o.used!!.resolution)
        assertEquals(30, o.used!!.fps)
        assertEquals(listOf(24, 25, 30), o.frameRates)
        assertTrue(o.microphones.isEmpty())
        assertTrue("${o.minutesFit} at ${o.megabytesPerMinute}", o.minutesFit!! in 31..59)
        val j = o.toJson()
        assertEquals("4K", j.getJSONArray("resolutions").getString(2))
        assertEquals(30, j.getJSONObject("used").getInt("fps"))
        assertEquals(0, j.getJSONArray("microphones").length())
        val two = VideoOffered.make(VideoSettings(), "scope", iphone, true,
            listOf(VideoMicrophone("built-in", "Phone"), VideoMicrophone("usb-1", "USB mic")), null)!!
        assertEquals(2, two.microphones.size)
        assertNull(two.minutesFit)
        assertFalse(two.toJson().has("minutesFit"))
    }

    @Test fun soundLevelBar() {
        assertEquals(0.0, AudioLevelRule.fill(-50.0), 0.0)
        assertEquals(1.0, AudioLevelRule.fill(0.0), 0.0)
        assertEquals(AudioLevelRule.Band.NORMAL, AudioLevelRule.band(-20.0))
        assertEquals(AudioLevelRule.Band.LOUD, AudioLevelRule.band(-6.0))
        assertEquals(AudioLevelRule.Band.CLIPPING, AudioLevelRule.band(-1.0))
        assertEquals(-32.0, AudioLevelRule.quantised(-31.2), 0.0)
        assertEquals(-50.0, AudioLevelRule.quantised(-80.0), 0.0)
        // Android: getMaxAmplitude 32767 = 0 dBFS, half = about −6 dBFS, 0 = silence.
        assertEquals(0.0, AudioLevelRule.dbfs(32767), 1e-9)
        assertEquals(-6.02, AudioLevelRule.dbfs(16384), 0.01)
        assertEquals(-160.0, AudioLevelRule.dbfs(0), 0.0)
    }

    // ---- stored values ----

    @Test fun storedValues() {
        val stored = VideoSettings(VideoResolution.UHD4K, 25, true, cin, "usb-1")
        assertEquals(stored, VideoSettings.load(stored.stored))
        val read = VideoSettings.load("""{"resolution":"8K","fps":30,"sound":true,"stabilization":"Hyper","future":1}""")
        assertEquals(VideoResolution.HD1080, read.resolution)
        assertTrue(read.sound)
        assertNull(read.stabilization)
        assertEquals(30, read.fps)
        assertEquals(VideoSettings(), VideoSettings.load(null))
        assertEquals(VideoSettings(), VideoSettings.load("not json"))
        assertEquals(240, VideoSettings.load("""{"fps":10000}""").fps)
        assertEquals("1080p 30 fps, sound off, stabilisation Off (mode default)", VideoSettings().logText("scope"))
        assertEquals("video settings [VIDEO_SETTINGS]: 1080p 30 fps, sound off, stabilisation Off (mode default), from screen",
            VideoFormatRules.settingsLine(VideoSettings(), "scope", "screen"))
    }

    @Test fun oldStabilizeSwitchRead() {
        assertNull(VideoSettings.fromOldSwitch(true).stabilization)
        assertEquals(VideoStabilization.OFF, VideoSettings.fromOldSwitch(false).stabilization)
    }

    // ---- Android: Camera2's lists as candidates ----

    @Test fun camera2Candidates() {
        val sizes = listOf(1920 to 1440, 1920 to 1080, 1280 to 720, 3840 to 2160, 640 to 480)
        val frameNs = { s: Pair<Int, Int> -> if (s == 3840 to 2160) 33_333_333L else 16_666_666L }
        val ae = listOf(15 to 30, 30 to 30, 24 to 24, 60 to 60)
        val c = VideoCandidates.of(sizes, frameNs, ae, standard = true, cinematic = false)
        assertEquals(3, c.size)
        assertTrue(c.all { it.isFourByThree })
        // Each candidate's centre crop is exactly the recorder size (the camera crops the 16:9 stream itself).
        assertEquals(listOf(1280 to 720, 1920 to 1080, 3840 to 2160), c.map { it.crop() })
        assertEquals(listOf(24, 25, 30, 60), VideoFormatRules.offeredFrameRates(c, VideoResolution.HD1080))
        assertEquals(listOf(24, 25, 30), VideoFormatRules.offeredFrameRates(c, VideoResolution.UHD4K))
        assertEquals(listOf(VideoStabilization.OFF, std), VideoFormatRules.offeredStabilization(c, VideoResolution.HD1080, 30))
        val choice = VideoFormatRules.choose(VideoSettings(), "scope", c)!!
        assertEquals(1920, choice.crop.width); assertEquals(1080, choice.crop.height)
        // No 4K recorder size: 4K not offered.
        assertEquals(listOf(VideoResolution.HD720, VideoResolution.HD1080),
            VideoFormatRules.offeredResolutions(VideoCandidates.of(sizes - (3840 to 2160), frameNs, ae, true, true)))
        // Without stabilisation the choice is Off only.
        assertEquals(listOf(VideoStabilization.OFF),
            VideoFormatRules.offeredStabilization(VideoCandidates.of(sizes, frameNs, ae, false, false), VideoResolution.HD1080, 30))
    }

    private fun VideoFormatCandidate.crop() = VideoFormatRules.centreCrop(width, height).let { it.width to it.height }

    @Test fun aeRangeForAnExactRate() {
        val ae = listOf(15 to 30, 30 to 30, 24 to 24, 7 to 60, 60 to 60)
        assertEquals(30 to 30, VideoCandidates.aeRange(ae, 30))
        assertEquals(24 to 24, VideoCandidates.aeRange(ae, 24))
        assertEquals(60 to 60, VideoCandidates.aeRange(ae, 60))
        // No range ends at 25: the narrowest one holding it.
        assertEquals(15 to 30, VideoCandidates.aeRange(listOf(15 to 30, 7 to 60), 25))
        assertEquals(15 to 25, VideoCandidates.aeRange(listOf(15 to 25, 15 to 30), 25))
    }

    // ---- Review: the saved frame's record (ReviewVideo.kt VideoFrameRecord) ----

    @Test fun frameRecord() {
        assertEquals("Frame 13 of 150 at 0:00.40 from justScope_V_003", VideoFrameRecord.frameLine(12, 150, 30.0, "justScope_V_003"))
        assertEquals("0:05", VideoFrameRecord.durationText(5.9))
        assertEquals("1:02:03", VideoFrameRecord.durationText(3723.0))
        assertEquals("justScope_V_003", VideoFrameRecord.baseName("justScope_V_003.mp4"))
        assertEquals("0.4", VideoFrameRecord.number(0.4))
        assertEquals("30", VideoFrameRecord.number(30.0))
        val (caption, json) = VideoFrameRecord.photo("justScope · Video · justScope_V_003", """{"schemaVersion":"1","mode":"Video","iso":200}""",
            12, 150, 30.0, "justScope_V_003", "justScope_V_003_frame0013")
        // The video's own name at the end is replaced by the frame line and the photo's name.
        assertEquals("justScope · Video · Frame 13 of 150 at 0:00.40 from justScope_V_003 · justScope_V_003_frame0013", caption)
        val o = JSONObject(json)
        assertEquals("VideoFrame", o.getString("mode"))
        assertEquals(200, o.getInt("iso"))
        assertEquals("13", o.getString("sourceFrame"))
        assertEquals("150", o.getString("sourceFrameCount"))
        assertEquals("0.4", o.getString("sourceFrameSeconds"))
        assertEquals("30", o.getString("sourceVideoFPS"))
        assertEquals("justScope_V_003", o.getString("sourceVideoName"))
        // A video without a record: "justScope" and the frame line, a fresh record.
        val (c2, j2) = VideoFrameRecord.photo(null, null, 0, 10, 25.0, "clip", null)
        assertEquals("justScope · Frame 1 of 10 at 0:00.00 from clip", c2)
        assertEquals("1", JSONObject(j2).getString("schemaVersion"))
        assertFalse(JSONObject(j2).has("photoName"))
    }

    @Test fun jsonKeysMatchTheIphone() {
        val j = VideoSettings(VideoResolution.HD720, 60, true, std, null).toJson()
        assertEquals("720p", j.getString("resolution"))
        assertEquals(60, j.getInt("fps"))
        assertTrue(j.getBoolean("sound"))
        assertEquals("Standard", j.getString("stabilization"))
        assertFalse(j.has("microphone"))
        assertNotNull(VideoSettings.fromJson(JSONObject(j.toString())))
    }
}
