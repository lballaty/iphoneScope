// File: android/app/src/test/java/com/searchingfool/justscope/ReviewModelTest.kt
// Description: Unit tests of the review module's pure logic (ReviewModel.kt): Recent (the iPhone's last-24-hours
//              rule plus photos JustTaken reported), sorting and the index after a delete; the Info map's zoom,
//              direction line and offline reason; reject marks; Compare picking; reading the setup record and location detail back from a
//              photo's XMP (as PhotoSaver/Captions write it, and as the iPhone writes its fields); info formatting;
//              the 100 % view's regions, including EXIF-rotated photos; the kept original and edit settings
//              (in a throwaway folder); where an edit starts; the just-taken verdict and log lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb review worker, android-review)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayInputStream
import java.util.Locale

class ReviewModelTest {
    @get:Rule val tmp = TemporaryFolder()

    private fun photo(id: Long, taken: Long, added: Long = taken, w: Int = 4000, h: Int = 3000, o: Int = 0) =
        ReviewPhoto(id, "content://media/external/images/media/$id", taken, added, w, h, o, favorite = false, owned = true,
            relativePath = ReviewSource.ALBUM_PATH)

    // ---- Recent, sorting, delete -------------------------------------------------------------------------------

    @Test fun recentIsLast24HoursAsOnTheIphone() {
        val now = 10L * 24 * 3600 * 1000
        val day = ReviewRules.RECENT_WINDOW_MS
        assertEquals(24 * 3600 * 1000L, day)
        val other = photo(6, now - 3_600_000).copy(owned = false, relativePath = "DCIM/Camera/")   // another app's photo
        val list = listOf(
            photo(1, now - day - 1),             // taken just over 24 h ago: out
            photo(2, now - day + 1),             // just inside: in
            photo(3, now - 60_000),              // a minute ago: in
            photo(4, now - 2 * day, added = now - 1_000),  // imported now but taken two days ago: out (time taken decides)
            photo(5, now - day),                 // exactly 24 h: out (the iPhone's "creationDate > now - 24 h")
            other,
        )
        val r = ReviewRules.recent(list, now, capturedIds = emptySet())
        assertEquals(listOf(3L, 6L, 2L), r.map { it.id })
    }

    @Test fun recentKeepsPhotosJustTakenReportedAndListsEachOnce() {
        val now = 10L * 24 * 3600 * 1000
        // 7's recorded time is off by days (wrong clock), but JustTaken reported it after saving; it is also in the
        // query twice (window match and the reported-id lookup).
        val reported = photo(7, now - 5 * ReviewRules.RECENT_WINDOW_MS)
        val r = ReviewRules.recent(listOf(photo(8, now - 1_000), reported, reported), now, capturedIds = setOf(7L))
        assertEquals(listOf(8L, 7L), r.map { it.id })
        assertTrue(ReviewRules.recent(emptyList(), now, setOf(7L)).isEmpty())
    }

    @Test fun recentAndAllPhotosAskForAccessTheAlbumDoesNot() {
        assertTrue(ReviewSource.RECENT.needsPermission)
        assertTrue(ReviewSource.LIBRARY.needsPermission)
        assertFalse(ReviewSource.ALBUM.needsPermission)
    }

    // ---- Info map ----------------------------------------------------------------------------------------------

    @Test fun mapZoomShowsAbout2KmAcross() {
        // At the equator, 296 dp wide: 2^z = 156543 * 296 / 2000 -> z about 14.5; at 50 N one step less wide.
        assertEquals(14.5, ReviewMapRule.zoomFor(0.0, 296.0), 0.05)
        val z50 = ReviewMapRule.zoomFor(50.0, 296.0)
        val metres = 156_543.03392 * Math.cos(Math.toRadians(50.0)) / Math.pow(2.0, z50) * 296
        assertEquals(2000.0, metres, 1.0)
        assertEquals(19.0, ReviewMapRule.zoomFor(0.0, 1e9), 0.0)    // clamped to what OSM serves
        assertEquals(2.0, ReviewMapRule.zoomFor(0.0, 1.0, spanM = 1e7), 0.0)
    }

    @Test fun directionLineGoesTheRecordedWayWithAnArrowHead() {
        val lat = 50.087; val lon = 14.421
        val east = ReviewMapRule.destination(lat, lon, 90.0, 1000.0)
        assertEquals(lat, east.first, 0.001)
        assertTrue(east.second > lon)
        val north = ReviewMapRule.destination(lat, lon, 0.0, 1000.0)
        assertEquals(1000.0 / 111_195.0, north.first - lat, 1e-5)
        assertEquals(lon, north.second, 1e-9)

        val lines = ReviewMapRule.direction(lat, lon, 0.0)!!
        assertEquals(3, lines.size)                               // the line and two barbs
        assertEquals(lat to lon, lines[0][0])
        val end = lines[0][1]
        lines.drop(1).forEach { barb ->
            assertEquals(end, barb[0])
            assertTrue(barb[1].first < end.first)                // barbs point back towards the position
        }
        assertTrue((lines[1][1].second - lon) * (lines[2][1].second - lon) < 0)   // one barb each side of the line
        assertNull(ReviewMapRule.direction(lat, lon, null))
        assertNull(ReviewMapRule.direction(lat, lon, Double.NaN))
    }

    @Test fun mapHeadingFieldsAndOfflineReason() {
        assertEquals(10.0, ReviewMapRule.heading(mapOf("aimHeadingDeg" to "370"))!!, 1e-9)
        assertEquals(350.0, ReviewMapRule.heading(mapOf("aimHeadingDeg" to "-10"))!!, 1e-9)
        assertNull(ReviewMapRule.heading(mapOf("aimHeadingDeg" to "north")))
        assertNull(ReviewMapRule.heading(emptyMap()))
        assertTrue(ReviewMapRule.headingIsTrue(mapOf("aimHeadingReference" to "true")))
        assertFalse(ReviewMapRule.headingIsTrue(mapOf("aimHeadingReference" to "magnetic")))
        assertEquals(ReviewMapRule.Offline.NO_PERMISSION, ReviewMapRule.offlineReason(false, true))
        assertEquals(ReviewMapRule.Offline.NO_NETWORK, ReviewMapRule.offlineReason(true, false))
        assertNull(ReviewMapRule.offlineReason(true, true))
    }

    @Test fun sortedNewestFirstThenNewerEntry() {
        val r = ReviewRules.sorted(listOf(photo(1, 10), photo(3, 10), photo(2, 20)))
        assertEquals(listOf(2L, 3L, 1L), r.map { it.id })
    }

    @Test fun indexAfterDelete() {
        assertEquals(2, ReviewRules.indexAfterDelete(2, 5))   // the next photo moves into place
        assertEquals(3, ReviewRules.indexAfterDelete(4, 4))   // the last one deleted: the new last
        assertNull(ReviewRules.indexAfterDelete(0, 0))        // none left: back to the grid
    }

    @Test fun shownSizeFollowsRotation() {
        assertEquals(3000, photo(1, 0, o = 90).shownWidth)
        assertEquals(4000, photo(1, 0, o = 270).shownHeight)
        assertEquals(4000, photo(1, 0, o = 180).shownWidth)
    }

    // ---- Reject marks and Compare ------------------------------------------------------------------------------

    @Test fun rejectStorePersistsEveryChange() {
        var saved: Set<Long>? = null
        val s = RejectStore(RejectStore.decode(setOf("7", "x", "9"))) { saved = it }
        assertEquals(setOf(7L, 9L), s.ids)                    // unreadable entries are dropped
        s.set(3, true)
        assertEquals(setOf(3L, 7L, 9L), saved)
        s.set(7, false)
        assertFalse(s.isRejected(7))
        val shown = listOf(photo(9, 1), photo(8, 2), photo(3, 3))
        assertEquals(listOf(9L, 3L), s.rejectedAmong(shown).map { it.id })
        s.removeAll(listOf(9L, 3L))
        assertEquals(emptySet<Long>(), saved)
        assertEquals(setOf("1", "2"), RejectStore.encode(setOf(1L, 2L)))
    }

    @Test fun rejectStoreDoesNotWriteWhenNothingRemoved() {
        var writes = 0
        val s = RejectStore(setOf(1L)) { writes++ }
        s.removeAll(listOf(5L))
        assertEquals(0, writes)
    }

    @Test fun comparePicksTwoAndUnpicks() {
        var (p, pair) = ComparePick().tap(5)
        assertEquals(listOf(5L), p.picked); assertNull(pair)
        p.tap(5).let { (q, r) -> assertEquals(emptyList<Long>(), q.picked); assertNull(r) }
        val t = p.tap(9); p = t.first; pair = t.second
        assertEquals(5L to 9L, pair)
        assertEquals(emptyList<Long>(), p.picked)
    }

    // ---- Metadata ----------------------------------------------------------------------------------------------

    /** A minimal JPEG: SOI, an EXIF-like APP1, DQT, SOS and EOI (enough for the segment walk). */
    private fun jpeg(): ByteArray = byteArrayOf(
        0xFF.toByte(), 0xD8.toByte(),
        0xFF.toByte(), 0xE1.toByte(), 0, 8, 'E'.code.toByte(), 'x'.code.toByte(), 'i'.code.toByte(), 'f'.code.toByte(), 0, 0,
        0xFF.toByte(), 0xDB.toByte(), 0, 4, 1, 2,
        0xFF.toByte(), 0xDA.toByte(), 0, 2, 9, 9, 9,
        0xFF.toByte(), 0xD9.toByte())

    @Test fun readsTheRecordPhotoSaverWrites() {
        val setup = """{"app":"justScope Android 0.1","framing":"Zábradlí & <okno>","details":{"Scope":"Kowa \"TSN\""},""" +
            """"changed":["iso","zoom"],"settings":{"iso":800,"zoom":2.5},"configuration":"Noc"}"""
        val geo = listOf("gpsHorizontalAccuracyM" to "4.5", "aimElevationDeg" to "12.3", "aimHeadingDeg" to "271", "aimHeadingReference" to "true")
        val bytes = Captions.insertXmp(jpeg(), Captions.xmp("justScope · Single · Framing \"Zábradlí\"", setup, geo))
        val xmp = ReviewMetadata.readXmp(ByteArrayInputStream(bytes))!!
        val r = ReviewMetadata.parse(xmp, exifCaption = "ascii caption")
        assertEquals("justScope · Single · Framing \"Zábradlí\"", r.caption)
        assertEquals("app" to "justScope Android 0.1", r.setupRows.first())
        assertTrue(r.setupRows.contains("framing" to "Zábradlí & <okno>"))
        assertTrue(r.setupRows.contains("changed" to "iso, zoom"))
        assertTrue(r.setupRows.contains("iso" to "800"))
        assertTrue(r.setupRows.contains("zoom" to "2.5"))
        assertTrue(r.setupRows.contains("configuration" to "Noc"))
        assertEquals(listOf("Scope: Kowa \"TSN\""), r.framing)
        assertEquals(mapOf("gpsHorizontalAccuracyM" to "4.5", "aimElevationDeg" to "12.3", "aimHeadingDeg" to "271", "aimHeadingReference" to "true"), r.geoFields)
        assertTrue(r.hasSetup)
    }

    @Test fun locationOnlyPhotoHasNoSetup() {
        val bytes = Captions.insertXmp(jpeg(), Captions.xmp(null, null, listOf("aimElevationDeg" to "-3")))
        val r = ReviewMetadata.parse(ReviewMetadata.readXmp(ByteArrayInputStream(bytes)))
        assertFalse(r.hasSetup)
        assertNull(r.caption)
        assertEquals("-3", r.geoFields["aimElevationDeg"])
    }

    @Test fun iphoneStyleFieldsAreRows() {
        val xmp = """<x:xmpmeta><rdf:RDF><rdf:Description justscope:mode="Lucky" justscope:aimElevationDeg="20">""" +
            """<justscope:iso>400</justscope:iso></rdf:Description></rdf:RDF></x:xmpmeta>"""
        val r = ReviewMetadata.parse(xmp)
        assertEquals(listOf("iso" to "400", "mode" to "Lucky"), r.setupRows)
        assertEquals(mapOf("aimElevationDeg" to "20"), r.geoFields)
    }

    @Test fun noXmpUsesTheExifCaption() {
        assertNull(ReviewMetadata.readXmp(ByteArrayInputStream(jpeg())))
        assertNull(ReviewMetadata.readXmp(ByteArrayInputStream(byteArrayOf(1, 2, 3))))
        assertNull(ReviewMetadata.readXmp(ByteArrayInputStream(jpeg().copyOf(9))))   // cut short
        assertEquals("Moon", ReviewMetadata.parse(null, "Moon").caption)
        assertNull(ReviewMetadata.parse(null, "  ").caption)
    }

    @Test fun unescapesEntities() {
        assertEquals("a & b < c > \" ' é", ReviewMetadata.unescape("a &amp; b &lt; c &gt; &quot; &apos; &#233;"))
        assertEquals("&unknown; A", ReviewMetadata.unescape("&unknown; &#x41;"))
    }

    @Test fun badSetupJsonIsShownAsIs() {
        assertEquals(listOf("setup" to "not json") to emptyList<String>(), ReviewMetadata.setupRows("not json"))
    }

    @Test fun formatsPositionInThePhonesNumbers() {
        val p = ReviewPosition(50.087041, -14.42076)
        assertEquals("50.08704, -14.42076", ReviewFormat.position(p, Locale.US))
        assertEquals("50,08704, -14,42076", ReviewFormat.position(p, Locale("cs")))
        assertEquals("geo:50.087041,-14.420760?q=50.087041,-14.420760", ReviewFormat.mapUri(p))
        assertEquals("12,3", ReviewFormat.field("12.3", 1, Locale("cs")))
        assertEquals("abc", ReviewFormat.field("abc", 1, Locale.US))
        assertNull(ReviewFormat.field(null, 1))
    }

    // ---- 100 % regions ---------------------------------------------------------------------------------------

    @Test fun regionIsTheViewportWithMarginsInsideThePicture() {
        val view = ReviewGeometry.viewport(100, 50, 400, 300, 4000, 3000)
        assertEquals(PxRect(100, 50, 500, 350), view)
        assertEquals(PxRect(0, 0, 700, 500), ReviewGeometry.regionFor(view, 4000, 3000))
        val end = ReviewGeometry.viewport(3800, 2900, 400, 300, 4000, 3000)
        assertEquals(PxRect(3800, 2900, 4000, 3000), end)
        assertTrue(ReviewGeometry.regionFor(end, 4000, 3000).contains(end))
        assertFalse(PxRect(0, 0, 10, 10).contains(PxRect(5, 5, 11, 10)))
    }

    /** The stored rectangle holds exactly the pixels shown in the shown rectangle, for every rotation. */
    @Test fun storedRectMatchesTheRotatedPicture() {
        val w = 7; val h = 5
        val stored = IntArray(w * h) { it }
        for (o in listOf(0, 90, 180, 270)) {
            val sw = if (o % 180 == 90) h else w; val sh = if (o % 180 == 90) w else h
            // Shown picture: the stored one turned o degrees clockwise.
            val shown = IntArray(sw * sh)
            for (y in 0 until h) for (x in 0 until w) {
                val (dx, dy) = when (o) {
                    90 -> (h - 1 - y) to x
                    180 -> (w - 1 - x) to (h - 1 - y)
                    270 -> y to (w - 1 - x)
                    else -> x to y
                }
                shown[dy * sw + dx] = stored[y * w + x]
            }
            val r = PxRect(1, 2, 4, 4)
            val inShown = (r.t until r.b).flatMap { y -> (r.l until r.r).map { x -> shown[y * sw + x] } }.toSet()
            val s = ReviewGeometry.storedRect(r, o, w, h)
            val inStored = (s.t until s.b).flatMap { y -> (s.l until s.r).map { x -> stored[y * w + x] } }.toSet()
            assertEquals("orientation $o", inShown, inStored)
        }
    }

    /** Where stored pixel (x, y) of a [w] x [h] picture shows for each EXIF orientation, from the EXIF definition. */
    private fun exifShown(x: Int, y: Int, w: Int, h: Int, o: Int): Pair<Int, Int> = when (o) {
        2 -> (w - 1 - x) to y               // mirrored left–right
        3 -> (w - 1 - x) to (h - 1 - y)     // half turn
        4 -> x to (h - 1 - y)               // mirrored top–bottom
        5 -> y to x                         // transpose
        6 -> (h - 1 - y) to x               // quarter turn clockwise
        7 -> (h - 1 - y) to (w - 1 - x)     // transverse
        8 -> y to (w - 1 - x)               // quarter turn anticlockwise
        else -> x to y
    }

    /** The shown picture for EXIF [o]: built from the definition above. */
    private fun shownPicture(stored: IntArray, w: Int, h: Int, o: Int): Triple<IntArray, Int, Int> {
        val turned = o in 5..8
        val sw = if (turned) h else w; val sh = if (turned) w else h
        val shown = IntArray(sw * sh)
        for (y in 0 until h) for (x in 0 until w) {
            val (dx, dy) = exifShown(x, y, w, h, o)
            shown[dy * sw + dx] = stored[y * w + x]
        }
        return Triple(shown, sw, sh)
    }

    /**
     * Review E13 2026-12-27: Flip picture writes mirrored orientations (2, 4, 5, 7). exifParts (a turn, then a
     * left–right mirror, the order ReviewLoader.upright builds its matrix in) must equal the EXIF definition for all 8.
     */
    @Test fun exifPartsMatchTheExifDefinitionForAllEight() {
        val w = 7; val h = 5
        for (o in 1..8) {
            val (deg, mirror) = ReviewGeometry.exifParts(o)
            val sw = if (deg % 180 == 90) h else w
            for (y in 0 until h) for (x in 0 until w) {
                var (tx, ty) = when (deg) {
                    90 -> (h - 1 - y) to x
                    180 -> (w - 1 - x) to (h - 1 - y)
                    270 -> y to (w - 1 - x)
                    else -> x to y
                }
                if (mirror) tx = sw - 1 - tx
                assertEquals("orientation $o at $x,$y", exifShown(x, y, w, h, o), tx to ty)
            }
        }
        assertEquals(0 to false, ReviewGeometry.exifParts(0))   // undefined: as stored
    }

    /** The 100 % view decodes the right stored region for every orientation, mirrored ones included. */
    @Test fun storedRectExifMatchesTheShownPictureForAllEight() {
        val w = 7; val h = 5
        val stored = IntArray(w * h) { it }
        for (o in 1..8) {
            val (shown, sw, _) = shownPicture(stored, w, h, o)
            val r = PxRect(1, 2, 4, 4)
            val inShown = (r.t until r.b).flatMap { y -> (r.l until r.r).map { x -> shown[y * sw + x] } }.toSet()
            val s = ReviewGeometry.storedRectExif(r, o, w, h)
            val inStored = (s.t until s.b).flatMap { y -> (s.l until s.r).map { x -> stored[y * w + x] } }.toSet()
            assertEquals("orientation $o", inShown, inStored)
        }
    }

    @Test fun mediaStoreTurnsMapToPlainOrientations() {
        assertEquals(1, ReviewGeometry.exifForDegrees(0))
        assertEquals(6, ReviewGeometry.exifForDegrees(90))
        assertEquals(3, ReviewGeometry.exifForDegrees(180))
        assertEquals(8, ReviewGeometry.exifForDegrees(270))
        assertEquals(8, ReviewGeometry.exifForDegrees(-90))
    }

    // ---- Edit originals and where an edit starts ---------------------------------------------------------------

    @Test fun sidecarRoundTripKeepsSettingsAndSize() {
        val e = PhotoEdits(exposureEV = 0.5, haze = HazeLevel.LOW, crop = PhotoEdits.CropRect(0.1, 0.1, 0.8, 0.8))
        val s = EditSidecar(e, 123456)
        assertEquals(s, EditSidecar.fromJson(s.toJson()))
        assertEquals(e, PhotoEdits.fromJson(s.toJson()))          // still plain PhotoEdits JSON
        assertNull(EditSidecar.fromJson("""{"format":"other","formatVersion":"1"}"""))
        assertEquals(-1L, EditSidecar.fromJson(e.toJson())!!.writtenBytes)
    }

    @Test fun originalsAreKeptAndRemoved() {
        val dir = tmp.newFolder("review-originals")
        val o = EditOriginals(dir)
        assertFalse(o.hasOriginal(42))
        assertEquals(3L, o.keep(42, ByteArrayInputStream(byteArrayOf(1, 2, 3))))
        assertTrue(o.hasOriginal(42))
        assertEquals("42", o.original(42).name)
        assertEquals("42.edit.json", o.sidecar(42).name)
        o.writeSidecar(42, EditSidecar(PhotoEdits(tint = 10.0), 99))
        assertEquals(10.0, o.readSidecar(42)!!.edits.tint, 0.0)
        // Keeping again replaces (the photo was changed elsewhere); an empty source never replaces a good original.
        o.keep(42, ByteArrayInputStream(byteArrayOf(9, 9)))
        assertEquals(listOf<Byte>(9, 9), o.readOriginal(42).toList())
        try { o.keep(42, ByteArrayInputStream(ByteArray(0))); throw AssertionError("expected a failure") } catch (e: java.io.IOException) { }
        assertEquals(listOf<Byte>(9, 9), o.readOriginal(42).toList())
        assertEquals(2, o.remove(42))
        assertFalse(o.hasOriginal(42))
        assertNull(o.readSidecar(42))
        assertEquals(0, dir.listFiles()!!.size)                   // no temporary files left behind
    }

    @Test fun unreadableSidecarIsIgnored() {
        val o = EditOriginals(tmp.newFolder("bad"))
        o.sidecar(5).writeText("{broken")
        assertNull(o.readSidecar(5))
    }

    @Test fun whereAnEditStarts() {
        val e = PhotoEdits(sharpening = 1.0)
        assertEquals(EditStart(false, PhotoEdits.NONE, false), EditStart.decide(false, null, 5000))
        assertEquals(EditStart(true, PhotoEdits.NONE, false), EditStart.decide(true, null, 5000))
        assertEquals(EditStart(true, e, false), EditStart.decide(true, EditSidecar(e, 5000), 5000))
        assertEquals(EditStart(false, PhotoEdits.NONE, true), EditStart.decide(true, EditSidecar(e, 5000), 5100))
        assertEquals(EditStart(true, e, false), EditStart.decide(true, EditSidecar(e, -1), 5100))   // size unknown: trust the settings
        assertEquals(EditStart(true, e, false), EditStart.decide(true, EditSidecar(e, 5000), -1))
    }

    // ---- Just taken ------------------------------------------------------------------------------------------

    @Test fun justTakenVerdict() {
        assertEquals(JustTakenRule.Verdict.ARRIVED, JustTakenRule.verdict(true, 20_000))
        assertEquals(JustTakenRule.Verdict.WAITING, JustTakenRule.verdict(false, 9_999))
        assertEquals(JustTakenRule.Verdict.MISSING, JustTakenRule.verdict(false, 10_000))
        assertEquals(10_000L, JustTakenRule.LIMIT_MS)
    }

    @Test fun justTakenLines() {
        assertEquals("just-taken: #7 in the gallery, found 0.35 s after saving, 1.85 s after the shutter",
            JustTakenRule.arrivedLine("#7", takenAtMs = 1_000, savedMs = 2_500, foundMs = 2_850))
        assertEquals("just-taken: #7 in the gallery, found 0.35 s after saving, shutter time unknown",
            JustTakenRule.arrivedLine("#7", 0, 2_500, 2_850))
        assertEquals("just-taken: #7 NOT in the gallery 10.00 s after saving (11.00 s after the shutter); review would not show it",
            JustTakenRule.missingLine("#7", 1_000, 2_000, 12_000))
    }
}
