// File: android/app/src/test/java/com/searchingfool/justscope/PhotoNamingTest.kt
// Description: Photo names, session name and albums (PhotoNaming.kt), ported from the iPhone's Mac check
//              Tools/PhotoNaming/PhotoNameCheck (feat/photonaming fae9e10, 28f26fc): the name pattern, the session part,
//              the per-day counter, the album, the album folder, Review's "every justScope album" rule (old photos in
//              Pictures/justScope stay included), the log text that hides the typed session, and the caption's session
//              and name parts.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class PhotoNamingTest {
    private val utc = TimeZone.getTimeZone("UTC")
    private val prague = TimeZone.getTimeZone("Europe/Prague")

    private fun at(y: Int, mo: Int, d: Int, h: Int, mi: Int) = Calendar.getInstance(utc).apply { clear(); set(y, mo - 1, d, h, mi) }.time

    @Test fun nameAsOnTheIphone() {
        val t = at(2026, 12, 25, 9, 22)
        assertEquals("justScope_2026-12-25_0922_Single_001", PhotoNamePattern.name(t, "", "Single", 1, utc))
        assertEquals("justScope_2026-12-17_2245_Jupiter-17-Dec_Lucky_014",
            PhotoNamePattern.name(at(2026, 12, 17, 22, 45), "Jupiter 17 Dec", "Lucky", 14, utc))
        // No mode (the dialog's example) and numbers past 999.
        assertEquals("justScope_2026-12-25_0922_001", PhotoNamePattern.name(t, "", null, 1, utc))
        assertEquals("justScope_2026-12-25_0922_Burst_1000", PhotoNamePattern.name(t, "  ", "Burst", 1000, utc))
    }

    @Test fun dateAndTimeInThePhonesTimeZone() {
        // 23:30 UTC on 31 Dec is already 1 Jan in Prague: the name and the day counter follow the phone's clock.
        val t = at(2026, 12, 31, 23, 30)
        assertEquals("justScope_2027-01-01_0030_Single_001", PhotoNamePattern.name(t, "", "Single", 1, prague))
        assertEquals("2027-01-01", PhotoNamePattern.day(t, prague))
    }

    @Test fun sessionPart() {
        assertEquals("Jupiter-17-Dec", PhotoNamePattern.sessionPart("  Jupiter   17 Dec "))
        assertEquals("Měsíc-nad-Sněžkou", PhotoNamePattern.sessionPart("Měsíc nad Sněžkou"))   // accents kept
        assertEquals("ab", PhotoNamePattern.sessionPart("a/b"))
        assertEquals("Moon-Saturn", PhotoNamePattern.sessionPart("Moon - Saturn"))
        assertEquals("abc", PhotoNamePattern.sessionPart("a_b.c\n"))                             // refused characters dropped
        assertEquals("", PhotoNamePattern.sessionPart(" - "))
        val long = PhotoNamePattern.sessionPart("x".repeat(39) + " yyyy")
        assertEquals(PhotoNamePattern.MAX_SESSION_LENGTH - 1, long.length)                       // no dash left at the cut
        assertFalse(long.endsWith("-"))
    }

    @Test fun counterStartsAgainEachDay() {
        assertEquals(1 to "2026-12-25 1", PhotoNamePattern.nextNumber(null, "2026-12-25"))
        assertEquals(15 to "2026-12-25 15", PhotoNamePattern.nextNumber("2026-12-25 14", "2026-12-25"))
        assertEquals(1 to "2026-12-26 1", PhotoNamePattern.nextNumber("2026-12-25 14", "2026-12-26"))
        assertEquals(1 to "2026-12-25 1", PhotoNamePattern.nextNumber("garbage", "2026-12-25"))
    }

    @Test fun modeNamesAreTheIphones() {
        assertEquals(listOf("Single", "Burst", "Stack", "Video", "Lucky"), ShootMode.entries.map { PhotoNamePattern.modeName(it) })
    }

    @Test fun albumAndItsFolder() {
        assertEquals("justScope", PhotoNamePattern.album("", true))
        assertEquals("justScope – Jupiter 17 Dec", PhotoNamePattern.album(" Jupiter 17 Dec ", true))
        assertEquals("justScope", PhotoNamePattern.album("Jupiter", false))                       // albums off: the app's folder
        assertEquals("Pictures/justScope", PhotoNamePattern.relativePath("Pictures", "justScope"))
        assertEquals("Movies/justScope – Měsíc", PhotoNamePattern.relativePath("Movies", PhotoNamePattern.album("Měsíc", true)))
        // Characters a file system refuses never reach the folder name; the session is kept to a sane length.
        assertEquals("justScope – ab cd", PhotoNamePattern.folderName("justScope – a/b c:d"))
        assertEquals("justScope – x", PhotoNamePattern.folderName("justScope – x..."))
        assertTrue(PhotoNamePattern.folderName("justScope – " + "z".repeat(300)).length <= "justScope – ".length + PhotoNamePattern.MAX_FOLDER_SESSION_LENGTH)
    }

    @Test fun reviewShowsEveryJustScopeAlbum() {
        assertTrue(PhotoNamePattern.isAppFolder("Pictures/justScope/"))                          // photos from before names: still shown
        assertTrue(PhotoNamePattern.isAppFolder("Pictures/justScope"))
        assertTrue(PhotoNamePattern.isAppFolder("Pictures/justScope – Jupiter 17 Dec/"))
        assertTrue(PhotoNamePattern.isAppFolder(PhotoNamePattern.relativePath("Pictures", PhotoNamePattern.album("Měsíc", true)) + "/"))
        assertFalse(PhotoNamePattern.isAppFolder("Pictures/justScopeOther/"))
        assertFalse(PhotoNamePattern.isAppFolder("DCIM/Camera/"))
        assertFalse(PhotoNamePattern.isAppFolder("Movies/justScope/"))                           // Review shows photos only
        assertFalse(PhotoNamePattern.isAppFolder(null))
        // The review source's wide query matches every album folder before the rule decides.
        assertTrue(PhotoNamePattern.relativePath("Pictures", PhotoNamePattern.album("X", true)).startsWith(ReviewSource.ALBUM_PATH.trimEnd('/')))
    }

    @Test fun logNeverCarriesTheTypedSession() {
        val name = PhotoNamePattern.name(at(2026, 12, 25, 9, 22), "Jupiter 17 Dec", "Stack", 3, utc)
        assertEquals("justScope_2026-12-25_0922_‹session›_Stack_003", PhotoNamePattern.logText(name, "Jupiter 17 Dec"))
        assertEquals("justScope_2026-12-25_0922_Stack_003", PhotoNamePattern.logText("justScope_2026-12-25_0922_Stack_003", ""))
        assertEquals("session", PhotoNamePattern.logAlbum("justScope – Jupiter 17 Dec"))
        assertEquals("justScope", PhotoNamePattern.logAlbum("justScope"))
        assertEquals("session set (14 characters), albums on", NameSettings("Jupiter 17 Dec", true).summary)
        assertEquals("session none, albums off", NameSettings("", false).summary)
    }

    @Test fun captionEndsWithSessionAndName() {
        assertEquals("justScope · Single · zoom 1.0× · Session \"Jupiter\" · justScope_2026-12-25_0922_Jupiter_Single_001",
            SetupCaption.caption(ShootMode.SINGLE, null, null, false, null, null, 1f, session = "Jupiter",
                photoName = "justScope_2026-12-25_0922_Jupiter_Single_001"))
        val cs = SetupCaption.Words("Jeden", "Sestava", "Konfigurace", "změněno", "zoom", "Relace")
        assertEquals("justScope · Jeden · zoom 2.0× · Relace \"Měsíc\"",
            SetupCaption.caption(ShootMode.SINGLE, null, null, false, null, null, 2f, cs, session = "Měsíc"))
        // Without a session or name the caption is as before.
        assertEquals("justScope · Single · zoom 1.0×", SetupCaption.caption(ShootMode.SINGLE, null, null, false, null, null, 1f))
    }
}
