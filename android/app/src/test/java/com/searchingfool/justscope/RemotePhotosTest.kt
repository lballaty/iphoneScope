// File: android/app/src/test/java/com/searchingfool/justscope/RemotePhotosTest.kt
// Description: JVM tests of the browser remote's Photos endpoints (RemotePhotos.kt), controller safeguards
//              2026-12-25: (1) only the paired session gets photos (wrong code, second browser, after Disconnect, a
//              direct URL with no session: all refused, each with its reason); (3) ids are opaque numbers looked up in
//              the phone's own justScope list (a non-justScope MediaStore id and path-like ids are refused); the
//              listing carries the index fields and no coordinates; download names are safe.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random

class RemotePhotosTest {
    private var now = 1_000_000L
    private fun pairing() = RemotePairing({ now }, Random(7))

    private fun photo(id: Long, path: String? = "Pictures/justScope/", owned: Boolean = true, name: String? = "justScope_2026-12-25_0922_Single_00$id.jpg",
                      mime: String = "image/jpeg") =
        ReviewPhoto(id, "content://media/external/images/media/$id", 1000L * id, 1000L * id, 4000, 3000, 0, false, owned, path, name, 1, 100, mime)

    // ---- (1) paired session only ----

    @Test fun directUrlWithoutASessionIsRefused() {
        val p = pairing()
        val (s, why) = RemotePhotoGate.check(p, null)
        assertNull(s); assertEquals("no session cookie", why)
        assertEquals("no session cookie", RemotePhotoGate.check(p, "").second)
    }

    @Test fun wrongCodeGivesNoSession() {
        val p = pairing()
        val r = p.pair("000000".takeIf { it != p.code } ?: "111111", "Edge on Windows", "192.168.1.5")
        assertTrue(r is RemotePairing.PairResult.Wrong)
        assertEquals("not paired (disconnected, switched off or stopped when idle)", RemotePhotoGate.check(p, "guessed-token").second)
    }

    @Test fun pairedBrowserGetsInSecondBrowserDoesNot() {
        val p = pairing()
        val ok = p.pair(p.code, "Edge on Windows", "192.168.1.5") as RemotePairing.PairResult.Ok
        val (s, why) = RemotePhotoGate.check(p, ok.token)
        assertNotNull(s); assertNull(why); assertEquals("Edge on Windows", s!!.name)
        // A second browser: pairing is refused while the first is active, and a made-up cookie does not work.
        assertTrue(p.pair(p.code, "Chrome on Windows", "192.168.1.6") is RemotePairing.PairResult.Busy)
        assertEquals("not the paired browser's session", RemotePhotoGate.check(p, "another-browsers-token").second)
    }

    @Test fun afterDisconnectOrIdleTheOldCookieIsRefused() {
        val p = pairing()
        val ok = p.pair(p.code, "Edge on Windows", "192.168.1.5") as RemotePairing.PairResult.Ok
        p.revokeAndRenew()   // the phone's Disconnect
        assertEquals("not paired (disconnected, switched off or stopped when idle)", RemotePhotoGate.check(p, ok.token).second)
        // Switched on again (after the idle stop): new code, the old cookie still refused.
        val p2 = pairing(); val ok2 = p2.pair(p2.code, "Edge", "10.0.0.2") as RemotePairing.PairResult.Ok
        p2.reset()
        assertNull(RemotePhotoGate.check(p2, ok2.token).first)
    }

    // ---- (3) opaque ids, justScope photos only ----

    @Test fun idsArePlainNumbersOnly() {
        assertEquals(42L, RemotePhotoRules.parseId("42"))
        for (bad in listOf(null, "", "0", "-1", "4 2", "42abc", "../../etc/passwd", "/sdcard/DCIM/a.jpg", "content://media/external/images/media/5",
                "%2e%2e%2f", "1e3", "0x10", "9999999999999999999")) {
            assertNull("refused: $bad", RemotePhotoRules.parseId(bad))
        }
        assertEquals(listOf(1L, 2L), RemotePhotoRules.parseIds("""{"ids":[1,2,2]}"""))
        assertEquals(listOf(3L), RemotePhotoRules.parseIds("""{"ids":["3"]}"""))
        assertNull(RemotePhotoRules.parseIds("""{"ids":[1,"../x"]}"""))
        assertNull(RemotePhotoRules.parseIds("""{"ids":[1.5]}"""))
        assertNull(RemotePhotoRules.parseIds("""{"ids":[]}"""))
        assertNull(RemotePhotoRules.parseIds("""{"paths":["/sdcard/a.jpg"]}"""))
        assertNull(RemotePhotoRules.parseIds("not json"))
        assertNull(RemotePhotoRules.parseIds("""{"ids":[${(1..RemotePhotoRules.MAX_IDS + 1).joinToString(",")}]}"""))
    }

    @Test fun onlyTheAppsOwnPhotosAreFound() {
        val mine = photo(1)
        val session = photo(2, path = "Pictures/justScope – Jupiter/", owned = false)
        val other = photo(3, path = "DCIM/Camera/", owned = false, name = "IMG_0003.jpg")
        // The album map holds what the phone listed; even if a foreign item were in it, lookup refuses it.
        val album = listOf(mine, session, other).associateBy { it.id }
        assertEquals(mine, RemotePhotoRules.lookup(1, album))
        assertEquals(session, RemotePhotoRules.lookup(2, album))
        assertNull("another app's photo", RemotePhotoRules.lookup(3, album))
        assertNull("an id the phone does not list", RemotePhotoRules.lookup(99, album))
        assertNull(RemotePhotoRules.lookup(null, album))
        assertEquals(listOf(mine, session), RemotePhotoRules.lookupAll(listOf(1, 2), album))
        assertNull("one foreign id refuses the whole request", RemotePhotoRules.lookupAll(listOf(1, 3), album))
    }

    @Test fun downloadNamesAreSafe() {
        assertEquals("justScope_2026-12-25_0922_Single_001.jpg", RemotePhotoRules.fileName("justScope_2026-12-25_0922_Single_001.jpg", 1))
        assertEquals("justScope-5.jpg", RemotePhotoRules.fileName("a\"; filename=evil.exe; x=.jpg", 5))
        assertEquals("justScope-5.jpg", RemotePhotoRules.fileName("../x.jpg", 5))
        assertEquals("justScope-5.jpg", RemotePhotoRules.fileName("justScope_2026_Zábradlí_001.jpg", 5))
        assertEquals("justScope-5.jpg", RemotePhotoRules.fileName(null, 5))
        assertEquals("a_001.dng", RemotePhotoRules.fileName("a_001.dng", 5))
        assertEquals("attachment; filename=\"a_001.jpg\"", RemotePhotoRules.contentDisposition("a_001.jpg", 5))
        assertEquals("attachment; filename=\"justScope-5.jpg\"; filename*=UTF-8''justScope_2026_Z%C3%A1bradl%C3%AD_001.jpg",
            RemotePhotoRules.contentDisposition("justScope_2026_Zábradlí_001.jpg", 5))
        assertEquals("attachment; filename=\"justScope-5.jpg\"", RemotePhotoRules.contentDisposition("a\"\r\nX: y.jpg", 5))
    }

    // ---- the listing ----

    @Test fun listingCarriesIndexFieldsButNoCoordinates() {
        val a = photo(1); val raw = photo(2, name = "justScope_2026-12-25_0922_Single_001.dng", mime = "image/x-adobe-dng")
        val b = photo(3, name = "justScope_2026-12-25_0923_Jupiter_Lucky_002.jpg")
        val entry = ReviewIndexEntry(1, "1:100", "justScope_2026-12-25_0922_Single_001", "Jupiter", "Zábradlí", "Noc", "eyepiece: TE-11",
            PhotoKind.SINGLE, 4_000_000, 400, 2.0, 50.0, 14.0, 90.0, 10.0, true, true)
        val j = RemotePhotoRules.listJson(listOf(a, raw, b), mapOf(1L to entry), setOf(3L), setOf(1L), 50.0 to 14.01, IndexProgress(1, 3))
        assertEquals(3, j.getInt("total")); assertTrue(j.getBoolean("hereKnown"))
        assertEquals(1, j.getJSONObject("indexing").getInt("done"))
        val arr = j.getJSONArray("photos")
        val first = arr.getJSONObject(0)
        assertEquals("Zábradlí", first.getString("framing")); assertEquals(400, first.getInt("iso")); assertTrue(first.getBoolean("edited"))
        assertTrue("its DNG is beside it", first.getBoolean("hasRaw"))
        assertEquals(0.7, first.getDouble("km"), 0.1)
        assertFalse("no latitude to the browser", first.has("lat") || first.has("latitude") || first.toString().contains("50.0,"))
        val third = arr.getJSONObject(2)
        assertTrue(third.getBoolean("rejected")); assertEquals("Lucky", third.getString("kind")); assertFalse(third.has("indexed"))
        assertTrue(arr.getJSONObject(1).getBoolean("raw"))
    }
}
