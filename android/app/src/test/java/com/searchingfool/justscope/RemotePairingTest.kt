// File: android/app/src/test/java/com/searchingfool/justscope/RemotePairingTest.kt
// Description: Tests who may use the browser remote: the 6-digit code, the session token, one browser at a time,
//              the lock-out after 5 wrong codes (60 s, then longer), Disconnect (token and code both change), the
//              idle time, the Wi-Fi subnet check (loopback only when allowed), the Host and Origin checks, and the
//              browser name shown on the phone; and, without Wi-Fi, the choice of the phone's hotspot, USB or
//              Bluetooth tethering (never the mobile network).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.InetAddress
import java.util.Random

class RemotePairingTest {
    private var now = 1_000_000L
    private fun pairing() = RemotePairing({ now }, Random(7))
    private fun wrong(code: String) = if (code == "000000") "000001" else "000000"

    @Test fun codeIsSixDigitsAndNewEachSwitchOn() {
        val p = pairing()
        assertTrue(p.code.matches(Regex("\\d{6}")))
        val codes = (1..20).map { p.reset(); p.code }.toSet()
        assertTrue("codes should vary", codes.size > 15)
    }

    @Test fun rightCodeGivesUnguessableToken() {
        val p = pairing()
        val r = p.pair(p.code, "Edge on Windows", "192.168.1.20")
        assertTrue(r is RemotePairing.PairResult.Ok)
        val token = (r as RemotePairing.PairResult.Ok).token
        assertTrue(token.length >= 43)   // 32 random bytes, base64url
        assertNotNull(p.check(token))
        assertNull(p.check("x$token"))
        assertNull(p.check(null))
        assertNull(p.check(""))
    }

    @Test fun codeWithSpaceIsAccepted() {
        val p = pairing()
        assertTrue(p.pair(p.code.take(3) + " " + p.code.drop(3), "b", "ip") is RemotePairing.PairResult.Ok)
    }

    @Test fun fiveWrongCodesLockForAMinuteThenLonger() {
        val p = pairing()
        val bad = wrong(p.code)
        repeat(4) { i -> assertEquals(RemotePairing.PairResult.Wrong(4 - i), p.pair(bad, "b", "ip")) }
        assertEquals(RemotePairing.PairResult.Locked(60), p.pair(bad, "b", "ip"))
        // Even the right code is refused during the lock.
        assertTrue(p.pair(p.code, "b", "ip") is RemotePairing.PairResult.Locked)
        assertEquals(60, p.lockedSeconds())
        now += 60_000
        assertEquals(0, p.lockedSeconds())
        repeat(4) { p.pair(bad, "b", "ip") }
        assertEquals(RemotePairing.PairResult.Locked(120), p.pair(bad, "b", "ip"))
        // Capped at 15 minutes.
        repeat(10) { now += 16 * 60_000; repeat(5) { p.pair(bad, "b", "ip") } }
        assertEquals(15 * 60, p.lockedSeconds())
    }

    @Test fun successResetsTheWrongCount() {
        val p = pairing()
        val bad = wrong(p.code)
        repeat(4) { p.pair(bad, "b", "ip") }
        assertTrue(p.pair(p.code, "b", "ip") is RemotePairing.PairResult.Ok)
        assertEquals(RemotePairing.PairResult.Wrong(4), p.pair(bad, "b", "ip"))
    }

    @Test fun secondBrowserIsRefusedWhileTheFirstIsActive() {
        val p = pairing()
        val t1 = (p.pair(p.code, "Edge on Windows", "192.168.1.20") as RemotePairing.PairResult.Ok).token
        assertEquals(RemotePairing.PairResult.Busy("Edge on Windows"), p.pair(p.code, "Chrome on Android", "192.168.1.30"))
        now += RemotePairing.ACTIVE_MS - 1
        assertNotNull(p.check(t1))   // still in use
        now += RemotePairing.ACTIVE_MS - 1
        assertTrue(p.pair(p.code, "Chrome on Android", "192.168.1.30") is RemotePairing.PairResult.Busy)
        // The first one goes quiet: the second may then take over, and the first token stops working.
        now += RemotePairing.ACTIVE_MS
        assertTrue(p.pair(p.code, "Chrome on Android", "192.168.1.30") is RemotePairing.PairResult.Ok)
        assertNull(p.check(t1))
    }

    @Test fun disconnectOnThePhoneEndsTheSessionAndChangesTheCode() {
        val p = pairing()
        val old = p.code
        val t = (p.pair(old, "b", "ip") as RemotePairing.PairResult.Ok).token
        assertEquals("b", p.revokeAndRenew()?.name)
        assertNull(p.check(t))
        assertNotEquals(old, p.code)
        assertTrue(p.pair(old, "b", "ip") is RemotePairing.PairResult.Wrong)
    }

    @Test fun switchingOnAgainEndsEverything() {
        val p = pairing()
        val t = (p.pair(p.code, "b", "ip") as RemotePairing.PairResult.Ok).token
        p.reset()
        assertNull(p.check(t))
        assertNull(p.session)
    }

    @Test fun idleTimeCountsOnlyWithoutABrowser() {
        val p = pairing()
        now += 5 * 60_000
        assertEquals(5 * 60_000L, p.idleMs())
        val t = (p.pair(p.code, "b", "ip") as RemotePairing.PairResult.Ok).token
        now += 10_000
        assertEquals(0L, p.idleMs())
        p.check(t)
        now += RemotePairing.ACTIVE_MS + 60_000
        assertEquals(RemotePairing.ACTIVE_MS + 60_000, p.idleMs())
    }

    // ---- network checks ----

    private fun ip(s: String) = InetAddress.getByName(s)

    @Test fun onlyTheWifiSubnetMayConnect() {
        val iface = ip("192.168.1.20").address
        assertTrue(RemoteAccess.clientAllowed(ip("192.168.1.77"), iface, 24, allowLoopback = false))
        assertFalse(RemoteAccess.clientAllowed(ip("192.168.2.77"), iface, 24, allowLoopback = false))
        assertFalse(RemoteAccess.clientAllowed(ip("8.8.8.8"), iface, 24, allowLoopback = false))
        assertTrue(RemoteAccess.clientAllowed(ip("10.1.200.3"), ip("10.1.0.9").address, 16, allowLoopback = false))
        assertFalse(RemoteAccess.clientAllowed(ip("10.2.0.3"), ip("10.1.0.9").address, 16, allowLoopback = false))
        // IPv4-mapped IPv6 counts as IPv4; real IPv6 is refused.
        assertTrue(RemoteAccess.clientAllowed(ip("::ffff:192.168.1.77"), iface, 24, allowLoopback = false))
        assertFalse(RemoteAccess.clientAllowed(ip("fe80::1"), iface, 24, allowLoopback = false))
        // No Wi-Fi known: nobody from outside.
        assertFalse(RemoteAccess.clientAllowed(ip("192.168.1.77"), null, 0, allowLoopback = true))
    }

    private fun ifa(name: String, ip: String, prefix: Int = 24, up: Boolean = true) =
        RemoteAccess.IfaceAddr(name, ip(ip).address, prefix, up)

    // Operator 2026-12-25: "in the field [a served Wi-Fi] is not likely": the remote must work on the phone's hotspot.
    @Test fun withoutWifiThePhonesHotspotIsUsed() {
        val ifaces = listOf(ifa("lo", "127.0.0.1", 8), ifa("rmnet_data0", "10.45.3.7", 30), ifa("wlan1", "192.168.217.1"))
        val link = RemoteAccess.tetherLink(ifaces, setOf("rmnet_data0"))
        assertEquals("wlan1", link?.name)
        assertEquals(RemoteAccess.LinkKind.HOTSPOT, RemoteAccess.kindOf(link!!.name))
    }

    @Test fun neverTheMobileNetworkOrAPublicAddress() {
        // Mobile data uses a private-looking carrier address on rmnet: never offered, whatever it is called.
        assertNull(RemoteAccess.tetherLink(listOf(ifa("rmnet_data0", "10.45.3.7", 30)), setOf("rmnet_data0")))
        // A hotspot-like name that is a network the phone itself uses (e.g. Wi-Fi client wlan0) is not offered either.
        assertNull(RemoteAccess.tetherLink(listOf(ifa("wlan0", "192.168.1.20")), setOf("wlan0")))
        // Public addresses, VPN tunnels, interfaces that are down: none.
        assertNull(RemoteAccess.tetherLink(listOf(ifa("ap0", "81.2.69.160"), ifa("tun0", "10.8.0.2"), ifa("swlan0", "192.168.43.1", up = false)), emptySet()))
    }

    @Test fun hotspotBeforeUsbBeforeBluetooth() {
        val all = listOf(ifa("bt-pan", "192.168.44.1"), ifa("rndis0", "192.168.42.129"), ifa("ap0", "10.123.4.1"))
        assertEquals("ap0", RemoteAccess.tetherLink(all, emptySet())?.name)
        assertEquals("rndis0", RemoteAccess.tetherLink(all.take(2), emptySet())?.name)
        assertEquals(RemoteAccess.LinkKind.BLUETOOTH, RemoteAccess.kindOf("bt-pan"))
        assertEquals(RemoteAccess.LinkKind.USB, RemoteAccess.kindOf("ncm0"))
    }

    @Test fun hotspotSubnetIsTheOnlyOneAllowed() {
        val hs = ip("192.168.217.1").address
        assertTrue(RemoteAccess.clientAllowed(ip("192.168.217.55"), hs, 24, false))
        assertFalse(RemoteAccess.clientAllowed(ip("192.168.1.55"), hs, 24, false))
    }

    @Test fun loopbackOnlyInDebugBuilds() {
        val iface = ip("192.168.1.20").address
        assertFalse(RemoteAccess.clientAllowed(ip("127.0.0.1"), iface, 24, allowLoopback = false))
        assertTrue(RemoteAccess.clientAllowed(ip("127.0.0.1"), iface, 24, allowLoopback = true))
        assertTrue(RemoteAccess.clientAllowed(ip("127.0.0.1"), null, 0, allowLoopback = true))
    }

    @Test fun hostMustBeThisPhone() {
        assertTrue(RemoteAccess.hostAllowed("192.168.1.20:8766", "192.168.1.20", 8766, false))
        assertFalse(RemoteAccess.hostAllowed("evil.example:8766", "192.168.1.20", 8766, false))
        assertFalse(RemoteAccess.hostAllowed("192.168.1.20", "192.168.1.20", 8766, false))
        assertFalse(RemoteAccess.hostAllowed(null, "192.168.1.20", 8766, false))
        assertFalse(RemoteAccess.hostAllowed("localhost:8766", "192.168.1.20", 8766, false))
        assertTrue(RemoteAccess.hostAllowed("localhost:8766", "192.168.1.20", 8766, true))
        assertTrue(RemoteAccess.hostAllowed("127.0.0.1:8766", null, 8766, true))
    }

    @Test fun originMustBeThisPage() {
        assertTrue(RemoteAccess.originAllowed(null, "192.168.1.20:8766"))   // curl, older browsers
        assertTrue(RemoteAccess.originAllowed("http://192.168.1.20:8766", "192.168.1.20:8766"))
        assertFalse(RemoteAccess.originAllowed("http://evil.example", "192.168.1.20:8766"))
        assertFalse(RemoteAccess.originAllowed("null", "192.168.1.20:8766"))
    }

    @Test fun browserNames() {
        assertEquals("Edge on Windows", RemoteAccess.browserName(
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0"))
        assertEquals("Chrome on Windows", RemoteAccess.browserName(
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"))
        assertEquals("Chrome on Android", RemoteAccess.browserName(
            "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"))
        assertEquals("Safari on iPad", RemoteAccess.browserName(
            "Mozilla/5.0 (iPad; CPU OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"))
        assertEquals("Firefox on Windows", RemoteAccess.browserName("Mozilla/5.0 (Windows NT 10.0; rv:133.0) Gecko/20100101 Firefox/133.0"))
        assertEquals("curl", RemoteAccess.browserName("curl/8.7.1"))
        assertEquals("Browser", RemoteAccess.browserName(null))
    }
}
