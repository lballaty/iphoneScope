// File: android/app/src/test/java/com/searchingfool/justscope/ReviewFilterTest.kt
// Description: JVM tests of Review's choose-several and search-and-filter logic (ReviewFilter.kt), per
//              Design/Review-Select-And-Filter.md section 4: the filter predicate, search normalisation (Czech), range
//              snapping, index merge and building an entry from the XMP the app writes, selection bookkeeping
//              (hidden-selected counts), the justScope-only delete rule, and the saved filter's round trip.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

class ReviewFilterTest {
    private val tz = TimeZone.getTimeZone("Europe/Prague")
    private fun ms(y: Int, m: Int, d: Int, h: Int = 12) = Calendar.getInstance(tz).apply { clear(); set(y, m - 1, d, h, 0) }.timeInMillis
    private val now = ms(2026, 12, 25, 15)   // a Friday
    private val ctx = FilterContext(now, tz, Locale("cs", "CZ"), here = 50.0870 to 14.4207)

    private fun photo(id: Long, taken: Long = now, name: String? = null, fav: Boolean = false, path: String? = "Pictures/justScope/",
                      owned: Boolean = true) =
        ReviewPhoto(id, "content://media/external/images/media/$id", taken, taken, 4000, 3000, 0, fav, owned, path, name, 1, 100, "image/jpeg")

    private fun subject(p: ReviewPhoto, e: ReviewIndexEntry? = null, rejected: Boolean = false, edited: Boolean = false, raw: Boolean = false) =
        FilterSubject(p, e, rejected, edited, raw)

    private fun entry(id: Long, session: String? = null, framing: String? = null, config: String? = null, text: String = "",
                      kind: PhotoKind? = null, exposureNs: Long? = null, iso: Int? = null, zoom: Double? = null,
                      lat: Double? = null, lon: Double? = null, heading: Double? = null, elevation: Double? = null) =
        ReviewIndexEntry(id, "1:100", null, session, framing, config, text, kind, exposureNs, iso, zoom, lat, lon, heading, elevation, null, true)

    // ---- Search normalisation ----

    @Test fun searchIgnoresAccentsAndCase() {
        assertEquals("zabradli", SearchText.normalise("Zábradlí"))
        assertEquals("prilis zlutoucky kun", SearchText.normalise("Příliš ŽLUŤOUČKÝ kůň"))
        assertTrue(SearchText.matches("zabradli", "Sestava \"Zábradlí\""))
        assertTrue(SearchText.matches("ZÁBRADLÍ", "zabradli"))
        assertTrue("every word, any order", SearchText.matches("kun zlut", "žluťoučký kůň"))
        assertFalse(SearchText.matches("kun pes", "žluťoučký kůň"))
        assertTrue("empty query matches", SearchText.matches("  ", "anything"))
    }

    // ---- The predicate ----

    @Test fun searchCoversNameSessionFramingConfigAndSetupText() {
        val p = photo(1, name = "justScope_2026-12-25_0922_Jupiter_Single_001.jpg")
        val e = entry(1, session = "Jupiter", framing = "Zábradlí", config = "Noc", text = "eyepiece: Baader 8-24 mm")
        fun m(q: String) = ReviewFilter(search = q).matches(subject(p, e), ctx)
        assertTrue(m("0922")); assertTrue(m("jupiter")); assertTrue(m("zabradli")); assertTrue(m("noc")); assertTrue(m("baader"))
        assertFalse(m("saturn"))
        assertFalse("not indexed yet and not in the name", ReviewFilter(search = "zabradli").matches(subject(p), ctx))
        assertTrue("the name is searched before indexing", ReviewFilter(search = "jupiter").matches(subject(p), ctx))
    }

    @Test fun dateChoicesFollowThePhonesCalendar() {
        fun m(d: DateChoice, taken: Long, from: Long? = null, to: Long? = null) = ReviewFilter(date = d, fromMs = from, toMs = to).matches(subject(photo(1, taken)), ctx)
        assertTrue(m(DateChoice.TODAY, ms(2026, 12, 25, 1)))
        assertFalse(m(DateChoice.TODAY, ms(2026, 12, 24, 23)))
        // Czech week starts on Monday 21 December.
        assertTrue(m(DateChoice.WEEK, ms(2026, 12, 21, 0)))
        assertFalse(m(DateChoice.WEEK, ms(2026, 12, 20, 23)))
        assertTrue(m(DateChoice.MONTH, ms(2026, 12, 1, 0)))
        assertFalse(m(DateChoice.MONTH, ms(2026, 11, 30, 23)))
        // Custom: whole days, both ends included.
        assertTrue(m(DateChoice.CUSTOM, ms(2026, 12, 10, 23), ms(2026, 12, 1, 12), ms(2026, 12, 10, 12)))
        assertFalse(m(DateChoice.CUSTOM, ms(2026, 12, 11, 0), ms(2026, 12, 1, 12), ms(2026, 12, 10, 12)))
        assertTrue("open end", m(DateChoice.CUSTOM, ms(2030, 1, 1), ms(2026, 12, 1)))
    }

    @Test fun orWithinASectionAndAcrossSections() {
        val single = subject(photo(1, name = "justScope_2026-12-25_0922_Single_001.jpg", fav = true))
        val burst = subject(photo(2, name = "justScope_2026-12-25_0923_Burst_002.jpg"), rejected = true)
        val lucky = subject(photo(3, name = "justScope_2026-12-25_0924_Lucky_003.jpg"))
        val all = listOf(single, burst, lucky)
        fun ids(f: ReviewFilter) = f.apply(all, ctx).map { it.photo.id }.toSet()
        assertEquals(setOf(1L, 2L), ids(ReviewFilter(kinds = setOf(PhotoKind.SINGLE, PhotoKind.BURST))))
        assertEquals(setOf(1L, 2L), ids(ReviewFilter(marks = setOf(MarkChoice.FLAGGED, MarkChoice.REJECTED))))
        assertEquals(setOf(3L), ids(ReviewFilter(marks = setOf(MarkChoice.UNMARKED))))
        // AND across: Burst and Flagged -> none; Single and Flagged -> 1.
        assertEquals(emptySet<Long>(), ids(ReviewFilter(kinds = setOf(PhotoKind.BURST), marks = setOf(MarkChoice.FLAGGED))))
        assertEquals(setOf(1L), ids(ReviewFilter(kinds = setOf(PhotoKind.SINGLE), marks = setOf(MarkChoice.FLAGGED), search = "0922")))
    }

    @Test fun photosWithoutARecordMatchOnlyDateMarkedKindAndOther() {
        val bare = subject(photo(1, name = "IMG_0001.jpg"), edited = true)
        assertTrue(ReviewFilter(marks = setOf(MarkChoice.UNMARKED), other = setOf(OtherChoice.EDITED), date = DateChoice.TODAY).matches(bare, ctx))
        assertFalse(ReviewFilter(sessions = setOf("Jupiter")).matches(bare, ctx))
        assertFalse(ReviewFilter(iso = NumRange(0.0, 99999.0)).matches(bare, ctx))
        assertFalse(ReviewFilter(compass = Compass.entries.toSet()).matches(bare, ctx))
        assertTrue(ReviewFilter(location = setOf(LocationChoice.WITHOUT)).matches(bare, ctx))
        assertFalse("no kind from a foreign name", ReviewFilter(kinds = PhotoKind.entries.toSet()).matches(bare, ctx))
    }

    @Test fun exposureLocationDirectionAndOther() {
        val e = entry(1, exposureNs = 4_000_000, iso = 400, zoom = 2.0, lat = 50.0900, lon = 14.4200, heading = 92.0, elevation = 30.0)
        val s = subject(photo(1), e, raw = true)
        assertTrue(ReviewFilter(shutter = NumRange(1_000_000.0, 4_000_000.0), iso = NumRange(400.0, 800.0), zoom = NumRange(1.5, 2.0)).matches(s, ctx))
        assertFalse(ReviewFilter(iso = NumRange(800.0, 1600.0)).matches(s, ctx))
        assertTrue(ReviewFilter(location = setOf(LocationChoice.WITH), nearKm = 1).matches(s, ctx))
        assertFalse("about 30 km away", ReviewFilter(nearKm = 10).matches(subject(photo(2), entry(2, lat = 50.35, lon = 14.42)), ctx))
        assertFalse("position unknown: Near here finds nothing", ReviewFilter(nearKm = 10).matches(s, ctx.copy(here = null)))
        assertTrue(ReviewFilter(compass = setOf(Compass.E), tilt = setOf(Tilt.UP)).matches(s, ctx))
        assertFalse(ReviewFilter(compass = setOf(Compass.N)).matches(s, ctx))
        assertTrue(ReviewFilter(other = setOf(OtherChoice.HAS_RAW)).matches(s, ctx))
        assertFalse(ReviewFilter(other = setOf(OtherChoice.EDITED)).matches(s, ctx))
    }

    @Test fun compassSectorsAndTilt() {
        assertEquals(Compass.N, Compass.of(0.0)); assertEquals(Compass.N, Compass.of(359.0)); assertEquals(Compass.N, Compass.of(22.4))
        assertEquals(Compass.NE, Compass.of(22.5)); assertEquals(Compass.S, Compass.of(180.0)); assertEquals(Compass.NW, Compass.of(-30.0))
        assertEquals(Tilt.LEVEL, Tilt.of(4.9)); assertEquals(Tilt.UP, Tilt.of(5.1)); assertEquals(Tilt.DOWN, Tilt.of(-12.0))
    }

    @Test fun sortAndCount() {
        val a = subject(photo(1, ms(2026, 12, 1))); val b = subject(photo(2, ms(2026, 12, 20)))
        assertEquals(listOf(2L, 1L), ReviewFilter().apply(listOf(a, b), ctx).map { it.photo.id })
        assertEquals(listOf(1L, 2L), ReviewFilter(sort = SortChoice.OLDEST).apply(listOf(b, a), ctx).map { it.photo.id })
        assertEquals("sort is not a filter", 0, ReviewFilter(sort = SortChoice.OLDEST).activeCount)
        val f = ReviewFilter(search = "x", kinds = setOf(PhotoKind.SINGLE), nearKm = 1, sort = SortChoice.OLDEST)
        assertEquals(3, f.activeCount)
        assertEquals(ReviewFilter(sort = SortChoice.OLDEST), f.cleared())
        assertFalse("the log line never carries the search text", "x" in f.logSummary().split(",").filter { it != "search" }.joinToString())
    }

    @Test fun savedFilterRoundTripsAndToleratesJunk() {
        val f = ReviewFilter("Zábradlí", DateChoice.CUSTOM, 1L, 2L, setOf(PhotoKind.LUCKY), setOf(MarkChoice.FLAGGED), setOf("Jupiter"),
            setOf("Zábradlí"), setOf("Noc"), NumRange(1e6, 4e6), NumRange(100.0, 800.0), NumRange(1.0, 3.5), setOf(LocationChoice.WITH), 10,
            setOf(Compass.E, Compass.SE), setOf(Tilt.UP), setOf(OtherChoice.HAS_RAW), SortChoice.OLDEST)
        assertEquals(f, ReviewFilter.fromJson(f.toJson()))
        assertEquals(ReviewFilter(), ReviewFilter.fromJson("not json"))
        assertEquals(ReviewFilter(kinds = setOf(PhotoKind.STACK)), ReviewFilter.fromJson("{\"kinds\":[\"STACK\",\"NO_SUCH\"]}"))
    }

    // ---- Range snapping ----

    @Test fun slidersSnapToTheValuesPresent() {
        val r = RangeSnap(listOf(800.0, 100.0, 400.0, 100.0, Double.NaN))
        assertEquals(listOf(100.0, 400.0, 800.0), r.values)
        assertEquals(400.0, r.snap(500.0), 0.0)
        assertEquals(800.0, r.snap(10_000.0), 0.0)
        assertEquals("tie goes low", 100.0, r.snap(250.0), 0.0)
        assertEquals(NumRange(400.0, 800.0), r.range(2, 1))
        assertEquals(1 to 2, r.indices(NumRange(390.0, 790.0)))
        assertEquals(0 to 2, r.indices(null))
        assertNull("both handles at the ends: no filter", r.rangeOrNull(0, 2))
        assertEquals(NumRange(100.0, 400.0), r.rangeOrNull(0, 1))
        assertFalse(RangeSnap(listOf(1.0)).usable)
    }

    // ---- Names, index entries and merging ----

    @Test fun namesGiveSessionAndKind() {
        assertEquals(NameParts("Jupiter 25 Dec", PhotoKind.LUCKY), ReviewNames.parse("justScope_2026-12-25_0922_Jupiter-25-Dec_Lucky_014.jpg"))
        assertEquals(NameParts(null, PhotoKind.SINGLE), ReviewNames.parse("justScope_2026-12-25_0922_Single_001.jpg"))
        assertEquals(NameParts("Zábradlí", null), ReviewNames.parse("justScope_2026-12-25_0922_Zábradlí_001.jpg"))
        assertNull(ReviewNames.parse("IMG_20261225_0922.jpg"))
        assertNull(ReviewNames.parse(null))
        assertEquals(ReviewNames.pairKey("Pictures/justScope/", "a_001.jpg"), ReviewNames.pairKey("Pictures/justScope", "a_001.dng"))
        assertTrue(ReviewNames.isRaw("a.DNG", null)); assertFalse(ReviewNames.isRaw("a.jpg", "image/jpeg"))
    }

    @Test fun entryFromTheXmpTheAppWrites() {
        val json = org.json.JSONObject().apply {
            put("app", "justScope Android 1.0"); put("framing", "Zábradlí"); put("configuration", "Noc"); put("sessionName", "Jupiter")
            put("details", org.json.JSONObject().put("Scope", "Kowa 883").put("Eyepiece", "TE-11WZ"))
            put("settings", org.json.JSONObject().put("zoom", 2.5).put("shootMode", "STACK"))
            put("starTrails", true)
        }.toString()
        val geo = listOf("aimElevationDeg" to "12.5", "aimHeadingDeg" to "271.0", "aimHeadingReference" to "true", "aimSource" to "scope")
        val xmp = Captions.xmp("justScope · Stack · Sestava \"Zábradlí\"", json, geo)
        val e = ReviewIndexEntry.build(7, "9:99", "justScope_2026-12-25_2201_Jupiter_Stack_003.jpg", "image/jpeg", xmp, null, 0.004, 800, 50.0, 14.0)
        assertEquals("Jupiter", e.session); assertEquals("Zábradlí", e.framing); assertEquals("Noc", e.configuration)
        assertEquals(PhotoKind.STAR_TRAILS, e.kind)
        assertEquals(4_000_000L, e.exposureNs); assertEquals(800, e.iso); assertEquals(2.5, e.zoom!!, 1e-9)
        assertEquals(271.0, e.headingDeg!!, 1e-9); assertEquals(12.5, e.elevationDeg!!, 1e-9); assertEquals(true, e.aimFromScope)
        assertTrue(e.hasRecord); assertTrue(e.hasLocation)
        assertTrue(SearchText.matches("kowa te-11", e.text))
        assertEquals("justScope_2026-12-25_2201_Jupiter_Stack_003", e.name)
        assertEquals(e, ReviewIndexEntry.fromJson(e.toJson()))
        // No record at all: kind and session from the name only.
        val bare = ReviewIndexEntry.build(8, "1:1", "justScope_2026-12-25_0922_Burst_004.jpg", "image/jpeg", null, null, null, null, null, null)
        assertEquals(PhotoKind.BURST, bare.kind); assertFalse(bare.hasRecord); assertNull(bare.aimFromScope)
    }

    @Test fun indexReadsOnlyNewOrChangedAndForgetsDeleted() {
        val a = entry(1); val b = entry(2).copy(signature = "5:500")
        val index = mapOf(1L to a, 2L to b)
        assertEquals(listOf(2L, 3L), ReviewIndexMerge.needsRead(index, listOf(1L to "1:100", 2L to "6:600", 3L to "1:1")))
        val merged = ReviewIndexMerge.merge(index, listOf(entry(3), entry(2)), removed = listOf(1L))
        assertEquals(setOf(2L, 3L), merged.keys); assertEquals("1:100", merged.getValue(2L).signature)
        assertEquals(merged, ReviewIndexMerge.fromJson(ReviewIndexMerge.toJson(merged)))
        assertEquals("another version is rebuilt", emptyMap<Long, ReviewIndexEntry>(), ReviewIndexMerge.fromJson("{\"version\":0,\"entries\":[]}"))
        assertEquals(emptyMap<Long, ReviewIndexEntry>(), ReviewIndexMerge.fromJson("garbage"))
    }

    @Test fun optionsOfferOnlyWhatThePhotosHave() {
        val s1 = subject(photo(1, name = "justScope_2026-12-25_0922_Single_001.jpg", fav = true), entry(1, session = "Jupiter", iso = 100, heading = 10.0))
        val s2 = subject(photo(2), entry(2, session = "Jupiter", iso = 400, lat = 1.0, lon = 2.0), edited = true)
        val o = FilterOptions.from(listOf(s1, s2, subject(photo(3))))
        assertEquals(mapOf("Jupiter" to 2), o.sessions)
        assertEquals(mapOf(PhotoKind.SINGLE to 1), o.kinds)
        assertEquals(listOf(100.0, 400.0), o.isos)
        assertEquals(mapOf(LocationChoice.WITH to 1, LocationChoice.WITHOUT to 2), o.location)
        assertEquals(mapOf(Compass.N to 1), o.compass)
        assertEquals(mapOf(OtherChoice.EDITED to 1), o.other)
        assertEquals(1, o.marks[MarkChoice.FLAGGED]); assertEquals(2, o.marks[MarkChoice.UNMARKED])
    }

    // ---- Selection ----

    @Test fun selectionKeepsHiddenTicksAndCounts() {
        var s = ReviewSelection().start(5)
        assertTrue(s.active); assertEquals(setOf(5L), s.ids)
        s = s.toggle(6).toggle(7).toggle(6)
        assertEquals(setOf(5L, 7L), s.ids)
        // The filter now shows 7, 8, 9: 5 stays ticked but hidden.
        assertEquals(1, s.hiddenCount(listOf(7L, 8L, 9L)))
        s = s.selectAll(listOf(7L, 8L, 9L))
        assertEquals(setOf(5L, 7L, 8L, 9L), s.ids); assertTrue(s.canCompare)
        assertFalse(s.toggle(10).canCompare)
        assertEquals(setOf(7L, 9L), s.prune(listOf(7L, 9L, 11L)).ids)
        assertEquals(emptySet<Long>(), s.selectNone().ids); assertTrue(s.selectNone().active)
        assertFalse(s.end().active); assertEquals(0, s.end().count)
        assertFalse(ReviewSelection().toggle(1).canCompare)
    }

    /** ⋯ → Select photos (J1, build 13): the long-press's select mode with nothing ticked; two taps tick two. */
    @Test fun selectFromMenuStartsEmpty() {
        var s = ReviewSelection().startEmpty()
        assertTrue(s.active); assertEquals(0, s.count); assertFalse(s.canCompare)
        s = s.toggle(3).toggle(4)
        assertEquals(setOf(3L, 4L), s.ids); assertTrue(s.canCompare)
        assertFalse(s.end().active)
    }

    @Test fun markAllSetsUnlessAllHaveIt() {
        assertTrue(ReviewSelection.markAll(listOf(true, false)))
        assertFalse(ReviewSelection.markAll(listOf(true, true)))
        assertTrue(ReviewSelection.markAll(emptyList()))
    }

    @Test fun onlyJustScopePhotosAreDeletable() {
        val own = photo(1)
        val inSessionAlbum = photo(2, owned = false, path = "Pictures/justScope – Jupiter/")
        val other = photo(3, owned = false, path = "DCIM/Camera/")
        val (ok, left) = ReviewRules.deletable(listOf(own, inSessionAlbum, other))
        assertEquals(listOf(1L, 2L), ok.map { it.id }); assertEquals(1, left)
        assertFalse(ReviewRules.isJustScope(photo(4, owned = false, path = "Pictures/justScopeX/")))
    }

    @Test fun reviewMetadataFieldsExposesTheSetup() {
        val xmp = Captions.xmp(null, "{\"framing\":\"A &amp; B\"}", listOf("aimSource" to "phone camera"))
        val f = ReviewMetadata.fields(xmp)
        assertTrue(f.containsKey("setup")); assertEquals("phone camera", f["aimSource"])
        assertTrue(ReviewMetadata.fields(null).isEmpty())
    }
}
