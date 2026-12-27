// File: android/app/src/test/java/com/searchingfool/justscope/RememberedComputersTest.kt
// Description: Tests remembered computers (pairing, operator 2026-12-27: phones and remotes on one network never mix):
//              a computer that paired with the code is let in again without it, also after the remote is switched
//              off and the code changes; a cookie from another phone or a forgotten one is not; only the token's
//              hash is stored; at most 8 kept; unused for 180 days dropped; resume is still one browser at a time and
//              refused during a lock-out; the stored list survives a reload and ignores damaged lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb fork, pairingandroid)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random

class RememberedComputersTest {
    @Test fun refusedResumesReturnTheReasonWithoutRefreshingExpiry() {
        val r = store()
        val (token, entry) = r.add("Edge", ip, ua)
        wall += 5000
        val p = pairing()
        p.pair(p.code, "Chrome", "192.168.1.30")
        val busy = (r.resume(p, token, "Edge", ip, ua) as RemotePairing.PairResult.Busy).reply()
        assertEquals(409, busy.status)
        assertEquals("""{"error":"BUSY","other":"Chrome"}""", busy.body.decodeToString())
        assertEquals(entry, store().all().single())
        val bad = if (p.code == "000000") "000001" else "000000"
        repeat(RemotePairing.MAX_WRONG) { p.pair(bad, "x", ip) }
        val locked = r.resume(p, token, "Edge", ip, ua) as RemotePairing.PairResult.Locked
        val response = locked.reply()
        assertEquals(429, response.status)
        assertEquals("""{"error":"LOCKED","seconds":${locked.secondsLeft}}""", response.body.decodeToString())
        assertTrue("Retry-After" to locked.secondsLeft.toString() in response.headers)
        assertEquals(entry, store().all().single())
    }

    @Test fun forgettingRevokesOnlyTheMatchingIdleSession() {
        val p = pairing()
        val ok = p.resume("Edge", "192.168.1.20", "mine") as RemotePairing.PairResult.Ok
        now += RemotePairing.ACTIVE_MS + 1
        assertNull(p.connected())
        assertFalse(p.revokeRemembered("other"))
        assertTrue(p.revokeRemembered("mine"))
        assertNull(p.check(ok.token))
    }

    private var wall = 1_700_000_000_000L
    private var stored: String? = null
    private fun store(seed: Long = 3) = RememberedComputers({ stored }, { stored = it }, { wall }, Random(seed))

    private val ip = "192.168.1.20"
    private val ua = "Browser/1"

    @Test fun changedAddressOrBrowserRequiresCodeAfterReload() {
        val (token, entry) = store().add("Edge", ip, ua)
        val r = store()
        wall += 1000
        assertNull(r.match(token, "192.168.1.21", ua))
        assertNull(r.match(token, ip, "Browser/2"))
        assertEquals(entry, r.all().single())
        assertNotNull(r.match(token, ip, ua))
    }

    @Test fun pairedComputerIsKnownByItsCookieAndBrowser() {
        val r = store()
        val (token, entry) = r.add("Edge on Windows", ip, ua)
        assertTrue(token.length >= 43)
        assertEquals(entry.hash, r.match(token, ip, ua)?.hash)
        assertNull(r.match("x$token", ip, ua))
        assertNull(r.match(null, ip, ua))
        assertNull(r.match("", ip, ua))
    }

    @Test fun onlyTheHashIsStored() {
        val r = store()
        val (token, entry) = r.add("Chrome on Windows", ip, ua)
        assertFalse("token must not be stored", stored!!.contains(token))
        assertTrue(stored!!.contains(entry.hash))
        assertEquals(64, entry.hash.length)
    }

    @Test fun anotherPhonesCookieIsNotAccepted() {
        val mine = store(1)
        val other = RememberedComputers({ null }, { }, { wall }, Random(2))
        val (otherToken, _) = other.add("Edge on Windows", ip, ua)
        mine.add("Edge on Windows", ip, ua)
        assertNull(mine.match(otherToken, ip, ua))
    }

    @Test fun survivesReloadAndIgnoresDamagedLines() {
        val r = store()
        val (token, _) = r.add("Safari on Mac", ip, ua)
        stored = stored + "\nnot|a|valid line\n" + "x".repeat(64) + "|abc|1|bad number"
        val again = store()
        assertEquals(1, again.all().size)
        assertEquals("Safari on Mac", again.all()[0].name)
        assertNotNull(again.match(token, ip, ua))
    }

    @Test fun namesCannotBreakTheStoredFormat() {
        val r = store()
        r.add("odd|name\nwith breaks", ip, ua)
        val again = store()
        assertEquals(1, again.all().size)
        assertEquals("odd name with breaks", again.all()[0].name)
    }

    @Test fun forgetAndForgetAll() {
        val r = store()
        val (t1, e1) = r.add("A", ip, ua)
        val (t2, _) = r.add("B", ip, ua)
        assertTrue(r.forget(e1.hash))
        assertFalse(r.forget(e1.hash))
        assertNull(r.match(t1, ip, ua))
        assertNotNull(r.match(t2, ip, ua))
        assertEquals(1, r.forgetAll())
        assertNull(r.match(t2, ip, ua))
        assertTrue(r.all().isEmpty())
    }

    @Test fun atMostEightKeepingTheMostRecentlyUsed() {
        val r = store()
        val tokens = (1..9).map { wall += 1000; r.add("PC $it", ip, ua).first }
        assertEquals(RememberedComputers.MAX, r.all().size)
        assertNull("oldest dropped", r.match(tokens[0], ip, ua))
        assertNotNull(r.match(tokens[8], ip, ua))
        assertEquals("PC 9", r.all()[0].name)
    }

    @Test fun unusedFor180DaysIsDropped() {
        val r = store()
        val (old, _) = r.add("Old PC", ip, ua)
        wall += 100L * 24 * 3600_000L
        val (recent, _) = r.add("New PC", ip, ua)
        assertTrue(r.resume(pairing(), old, "Old PC", ip, ua) is RemotePairing.PairResult.Ok)   // used now: its clock restarts
        wall += 179L * 24 * 3600_000L
        assertNotNull(r.match(recent, ip, ua))
        wall += 181L * 24 * 3600_000L
        assertNull(r.match(old, ip, ua))
        assertTrue(r.all().isEmpty())
    }

    @Test fun successfulResumeMarksUsed() {
        val r = store()
        val (token, e) = r.add("A", ip, ua)
        wall += 5000
        assertTrue(r.resume(pairing(), token, "A", ip, ua) is RemotePairing.PairResult.Ok)
        assertEquals(e.pairedAtMs + 5000, r.all().single().lastUsedMs)
        assertEquals(e.pairedAtMs, r.all()[0].pairedAtMs)
    }

    // ---- RemotePairing with a remembered computer --------------------------------------------------------------

    private var now = 1_000_000L
    private fun pairing() = RemotePairing({ now }, Random(7))

    @Test fun resumeOpensASessionWithoutTheCodeAfterSwitchingOff() {
        val p = pairing()
        val ok = p.pair(p.code, "Edge on Windows", "192.168.1.20") as RemotePairing.PairResult.Ok
        p.setRemembered(ok.token, "h1")
        assertEquals("h1", p.connected()?.remembered)
        p.revoke(); p.reset()   // remote switched off and on: a new code
        val r = p.resume("Edge on Windows", "192.168.1.20", "h1")
        assertTrue(r is RemotePairing.PairResult.Ok)
        val s = p.check((r as RemotePairing.PairResult.Ok).token)
        assertEquals("h1", s?.remembered)
        assertNull("the old session token is gone", p.check(ok.token))
    }

    @Test fun resumeIsStillOneBrowserAtATime() {
        val p = pairing()
        p.pair(p.code, "Chrome on Android", "192.168.1.30")
        val r = p.resume("Edge on Windows", "192.168.1.20", "h1")
        assertEquals("Chrome on Android", (r as RemotePairing.PairResult.Busy).otherName)
        now += RemotePairing.ACTIVE_MS + 1
        assertTrue(p.resume("Edge on Windows", "192.168.1.20", "h1") is RemotePairing.PairResult.Ok)
    }

    @Test fun resumeIsRefusedDuringALockOut() {
        val p = pairing()
        val bad = if (p.code == "000000") "000001" else "000000"
        repeat(RemotePairing.MAX_WRONG) { p.pair(bad, "x", "192.168.1.40") }
        assertTrue(p.resume("Edge on Windows", "192.168.1.20", "h1") is RemotePairing.PairResult.Locked)
    }

    @Test fun setRememberedNeedsTheSessionsToken() {
        val p = pairing()
        p.pair(p.code, "Edge on Windows", "192.168.1.20")
        p.setRemembered("not-the-token", "h1")
        assertNull(p.connected()?.remembered)
    }
}
