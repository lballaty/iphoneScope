// File: android/app/src/main/java/com/searchingfool/justscope/RemotePairing.kt
// Description: Who may use the browser remote. Pure JVM code (clock and random number source passed in),
//              unit-tested:
//              - RemotePairing: a fresh 6-digit code each time the remote is switched on; a browser that types it
//                gets an unguessable session token (HttpOnly cookie). One paired browser at a time: another gets
//                "connected to another computer" while the first is active. 5 wrong codes in a row lock pairing
//                for 60 s, each later lock twice as long (at most 15 min). Codes and tokens are compared in
//                constant time and are never logged.
//              - RemoteAccess: the request checks done before anything else: the browser's address must be in the
//                phone's Wi-Fi subnet (loopback only in debug builds, for adb forward), the Host header must name
//                this phone (stops DNS rebinding), and a command's Origin, when sent, must be this page. Without
//                Wi-Fi, tetherLink picks the phone's own hotspot (or USB tethering) so the remote works in the field.
//              - browserName: "Edge on Windows" from the User-Agent, for the phone's sheet and the log.
//              - RememberedComputers (operator 2026-12-27, pairing so phones and remotes on one network never mix): a
//                computer that paired with the code once is remembered (a second, long-lived HttpOnly cookie whose
//                SHA-256 only is kept on the phone) and is let in again without the code, also after the remote was
//                switched off; nobody else is. Disconnect (phone or browser) and Forget remove it. At most 8, and one
//                unused for 180 days is dropped. Tokens and their hashes are never logged.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb fork, pairingandroid): remembered computers

package com.searchingfool.justscope

import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.security.MessageDigest
import java.util.Base64
import java.util.Random

class RemotePairing(private val clock: () -> Long, private val random: Random) {

    /** [remembered]: the hash of the remembered computer this session belongs to (RememberedComputers), if any. */
    data class Session(val token: String, val name: String, val ip: String, val startedMs: Long, val lastSeenMs: Long,
                       val remembered: String? = null)

    sealed class PairResult {
        data class Ok(val token: String) : PairResult()
        /** Wrong code; [triesLeft] before the lock-out. */
        data class Wrong(val triesLeft: Int) : PairResult()
        data class Locked(val secondsLeft: Int) : PairResult()
        /** Right code, but another browser is connected and active. */
        data class Busy(val otherName: String) : PairResult()
    }

    companion object {
        const val MAX_WRONG = 5
        const val FIRST_LOCK_MS = 60_000L
        const val MAX_LOCK_MS = 15 * 60_000L
        /** A paired browser that has sent nothing for this long counts as gone; another may then pair. */
        const val ACTIVE_MS = 20_000L
        const val TOKEN_BYTES = 32
    }

    var code: String = newCode(); private set
    @Volatile var session: Session? = null; private set
    private var wrongInRow = 0
    private var locks = 0
    private var lockedUntil = 0L
    /** When the remote was switched on or a browser was last seen; drives the idle switch-off. */
    private var lastActivityMs = clock()

    private fun newCode(): String = String.format(java.util.Locale.US, "%06d", random.nextInt(1_000_000))

    /** Switching the remote on: new code, nobody paired, no lock-out. */
    @Synchronized fun reset() {
        code = newCode()
        session = null
        wrongInRow = 0; locks = 0; lockedUntil = 0L
        lastActivityMs = clock()
    }

    @Synchronized fun pair(typed: String, clientName: String, clientIp: String): PairResult {
        val now = clock()
        if (now < lockedUntil) return PairResult.Locked(((lockedUntil - now + 999) / 1000).toInt())
        val clean = typed.filter { it.isDigit() }
        if (clean.length != 6 || !same(clean, code)) {
            wrongInRow++
            if (wrongInRow >= MAX_WRONG) {
                wrongInRow = 0
                val lockMs = minOf(MAX_LOCK_MS, FIRST_LOCK_MS shl minOf(locks, 10))
                locks++
                lockedUntil = now + lockMs
                return PairResult.Locked((lockMs / 1000).toInt())
            }
            return PairResult.Wrong(MAX_WRONG - wrongInRow)
        }
        wrongInRow = 0
        return open(clientName, clientIp, null, now)
    }

    /**
     * A remembered computer (its cookie matched RememberedComputers): a session without the code. Still one browser
     * at a time, and not during a lock-out (wrong codes typed from somewhere).
     */
    @Synchronized fun resume(clientName: String, clientIp: String, rememberedHash: String): PairResult {
        val now = clock()
        if (now < lockedUntil) return PairResult.Locked(((lockedUntil - now + 999) / 1000).toInt())
        return open(clientName, clientIp, rememberedHash, now)
    }

    private fun open(clientName: String, clientIp: String, remembered: String?, now: Long): PairResult {
        val current = session
        if (current != null && now - current.lastSeenMs < ACTIVE_MS) return PairResult.Busy(current.name)
        val bytes = ByteArray(TOKEN_BYTES).also { random.nextBytes(it) }
        val token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
        session = Session(token, clientName, clientIp, now, now, remembered)
        lastActivityMs = now
        return PairResult.Ok(token)
    }

    /** After a code pairing: the session's computer is now remembered under [hash]. */
    @Synchronized fun setRemembered(token: String, hash: String) {
        val s = session ?: return
        if (same(token, s.token)) session = s.copy(remembered = hash)
    }

    /** The session the token belongs to (and marks it seen), or null. */
    @Synchronized fun check(token: String?): Session? {
        val s = session ?: return null
        if (token.isNullOrEmpty() || !same(token, s.token)) return null
        val now = clock()
        val seen = s.copy(lastSeenMs = now)
        session = seen
        lastActivityMs = now
        return seen
    }

    /** Disconnect (phone's button, or the browser's own): the token stops working at once. */
    @Synchronized fun revokeRemembered(hash: String): Boolean {
        if (session?.remembered != hash) return false
        revoke()
        return true
    }

    @Synchronized fun revoke(): Session? = session.also { session = null; lastActivityMs = clock() }

    /** The phone's Disconnect: the token stops working and the old code too (the lock-out state is kept). */
    @Synchronized fun revokeAndRenew(): Session? = revoke().also { code = newCode() }

    /** Whether a paired browser has been heard from recently. */
    @Synchronized fun connected(): Session? = session?.takeIf { clock() - it.lastSeenMs < ACTIVE_MS }

    @Synchronized fun lockedSeconds(): Int = ((lockedUntil - clock()).coerceAtLeast(0) + 999).toInt() / 1000

    /** How long no browser has been connected (0 while one is). */
    @Synchronized fun idleMs(): Long {
        val now = clock()
        if (session != null && now - session!!.lastSeenMs < ACTIVE_MS) return 0
        return now - lastActivityMs
    }

    private fun same(a: String, b: String) = MessageDigest.isEqual(a.toByteArray(), b.toByteArray())
}

object RemoteAccess {
    /** How the computer reaches the phone. */
    enum class LinkKind { WIFI, HOTSPOT, USB, BLUETOOTH }

    /** One IPv4 address of one of the phone's network interfaces (from java.net.NetworkInterface). */
    data class IfaceAddr(val name: String, val ip: ByteArray, val prefix: Int, val up: Boolean)

    private val HOTSPOT_NAMES = listOf("ap", "swlan", "softap", "wlan")
    private val USB_NAMES = listOf("rndis", "ncm", "usb")
    private val BT_NAMES = listOf("bt-pan")

    /** Private IPv4 ranges only (10/8, 172.16/12, 192.168/16): a tethering link is never a public address. */
    fun isPrivateIpv4(b: ByteArray): Boolean {
        if (b.size != 4) return false
        val a0 = b[0].toInt() and 0xFF; val a1 = b[1].toInt() and 0xFF
        return a0 == 10 || (a0 == 172 && a1 in 16..31) || (a0 == 192 && a1 == 168)
    }

    fun kindOf(name: String): LinkKind? {
        val n = name.lowercase()
        return when {
            HOTSPOT_NAMES.any { n.startsWith(it) } -> LinkKind.HOTSPOT
            USB_NAMES.any { n.startsWith(it) } -> LinkKind.USB
            BT_NAMES.any { n.startsWith(it) } -> LinkKind.BLUETOOTH
            else -> null
        }
    }

    /**
     * When the phone is not on a Wi-Fi network: the phone's own hotspot (a computer joined to it), else USB
     * tethering (a computer on the cable), else Bluetooth tethering (slow: the live picture gets few frames). [networkIfaces] are the interfaces of networks the phone itself uses
     * (mobile data, VPN, Wi-Fi): never offered, so the remote is never reachable from the mobile network. Only
     * hotspot and USB interface names, only private addresses, only interfaces that are up.
     */
    fun tetherLink(ifaces: List<IfaceAddr>, networkIfaces: Set<String>): IfaceAddr? =
        ifaces.filter { it.up && it.name !in networkIfaces && kindOf(it.name) != null && isPrivateIpv4(it.ip) && it.prefix in 8..30 }
            .minByOrNull { kindOf(it.name)!!.ordinal }

    /** IPv4 [client] inside [iface]/[prefix]; IPv4-mapped IPv6 addresses count as IPv4. */
    fun inSubnet(client: ByteArray, iface: ByteArray, prefix: Int): Boolean {
        if (client.size != 4 || iface.size != 4 || prefix !in 1..32) return false
        val c = toInt(client); val i = toInt(iface)
        val mask = if (prefix == 32) -1 else ((-1L shl (32 - prefix)).toInt())
        return (c and mask) == (i and mask)
    }

    private fun toInt(b: ByteArray) = ((b[0].toInt() and 0xFF) shl 24) or ((b[1].toInt() and 0xFF) shl 16) or
        ((b[2].toInt() and 0xFF) shl 8) or (b[3].toInt() and 0xFF)

    /** An IPv4 address's bytes, also from an IPv4-mapped IPv6 address; null for real IPv6. */
    fun ipv4Bytes(a: InetAddress): ByteArray? = when (a) {
        is Inet4Address -> a.address
        is Inet6Address -> a.address.let { b ->
            if (b.size == 16 && (0 until 10).all { b[it].toInt() == 0 } && b[10].toInt() == -1 && b[11].toInt() == -1) b.copyOfRange(12, 16) else null
        }
        else -> null
    }

    fun isLoopback(a: InetAddress): Boolean = a.isLoopbackAddress || ipv4Bytes(a)?.get(0)?.toInt() == 127

    /**
     * Whether a browser at [client] may talk to the remote at all: inside the Wi-Fi subnet; from the phone itself
     * (adb forward on the emulator) only when [allowLoopback] (debug builds).
     */
    fun clientAllowed(client: InetAddress, ifaceIp: ByteArray?, prefix: Int, allowLoopback: Boolean): Boolean {
        if (isLoopback(client)) return allowLoopback
        val c = ipv4Bytes(client) ?: return false
        return ifaceIp != null && inSubnet(c, ifaceIp, prefix)
    }

    /** The Host header must name this phone's address and port (a page on another site cannot borrow it). */
    fun hostAllowed(host: String?, ifaceIp: String?, port: Int, allowLoopback: Boolean): Boolean {
        if (host.isNullOrBlank()) return false
        val h = host.trim().lowercase()
        if (ifaceIp != null && h == "$ifaceIp:$port") return true
        return allowLoopback && (h == "127.0.0.1:$port" || h == "localhost:$port")
    }

    /** A command's Origin, when the browser sends one, must be this page (http://<Host>). */
    fun originAllowed(origin: String?, host: String?): Boolean {
        if (origin == null) return true
        if (host == null) return false
        return origin.trim().lowercase() == "http://${host.trim().lowercase()}"
    }

    /** A short name for the browser: "Edge on Windows", "Chrome on Android", … (no version numbers, no ids). */
    fun browserName(ua: String?): String {
        if (ua.isNullOrBlank()) return "Browser"
        val browser = when {
            "Edg/" in ua || "EdgA/" in ua || "EdgiOS/" in ua -> "Edge"
            "OPR/" in ua -> "Opera"
            "Firefox/" in ua || "FxiOS/" in ua -> "Firefox"
            "SamsungBrowser/" in ua -> "Samsung Internet"
            "Chrome/" in ua || "CriOS/" in ua -> "Chrome"
            "Safari/" in ua -> "Safari"
            "curl/" in ua -> "curl"
            else -> "Browser"
        }
        val os = when {
            "Windows" in ua -> "Windows"
            "Android" in ua -> "Android"
            "iPad" in ua -> "iPad"
            "iPhone" in ua -> "iPhone"
            "Mac OS X" in ua || "Macintosh" in ua -> "Mac"
            "CrOS" in ua -> "ChromeOS"
            "Linux" in ua -> "Linux"
            else -> null
        }
        return if (os == null) browser else "$browser on $os"
    }
}

/**
 * Computers that paired with the code once and may connect again without it. Pure JVM: storage, wall clock and
 * random source are passed in. Stored as one line per computer: hash|pairedAtMs|lastUsedMs|name. Only the
 * SHA-256 of each token is kept, so the stored list cannot be used as a cookie.
 */
class RememberedComputers(
    private val load: () -> String?,
    private val save: (String) -> Unit,
    private val wallClock: () -> Long,
    private val random: Random,
) {
    data class Computer(val hash: String, val name: String, val pairedAtMs: Long, val lastUsedMs: Long)

    companion object {
        const val MAX = 8
        const val UNUSED_MS = 180L * 24 * 3600_000L
        const val TOKEN_BYTES = 32
        /** Cookie lifetime: 400 days, the most Chrome keeps. */
        const val COOKIE_MAX_AGE_S = 400L * 24 * 3600

        fun hashOf(token: String): String =
            MessageDigest.getInstance("SHA-256").digest(token.toByteArray()).joinToString("") { "%02x".format(it) }

        fun encode(list: List<Computer>): String = list.joinToString("\n") {
            "${it.hash}|${it.pairedAtMs}|${it.lastUsedMs}|${it.name.replace('|', ' ').replace('\n', ' ')}"
        }

        fun decode(text: String?): List<Computer> = text.orEmpty().lines().mapNotNull { line ->
            val parts = line.split('|', limit = 4)
            if (parts.size != 4 || parts[0].length != 64) return@mapNotNull null
            val paired = parts[1].toLongOrNull() ?: return@mapNotNull null
            val used = parts[2].toLongOrNull() ?: return@mapNotNull null
            Computer(parts[0], parts[3], paired, used)
        }
    }

    private var list: List<Computer> = decode(load())

    /** The remembered computers, most recently used first (ones unused for 180 days are dropped). */
    @Synchronized fun all(): List<Computer> {
        prune()
        return list.sortedByDescending { it.lastUsedMs }
    }

    /** Remembers a computer that just paired with the code; returns its new cookie token and its entry. */
    @Synchronized fun add(name: String, ip: String, userAgent: String?): Pair<String, Computer> {
        val bytes = ByteArray(TOKEN_BYTES).also { random.nextBytes(it) }
        val token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
        val now = wallClock()
        val entry = Computer(boundHash(token, ip, userAgent), name, now, now)
        prune()
        list = (list + entry).sortedByDescending { it.lastUsedMs }.take(MAX)
        save(encode(list))
        return token to entry
    }

    // Legacy token-only hashes require a fresh code. Keep address and browser details out of storage.
    private fun boundHash(token: String, ip: String, userAgent: String?): String =
        hashOf("$token\u0000$ip\u0000${userAgent.orEmpty()}")

    /** Lookup alone does not count as a successful visit. */
    @Synchronized fun match(token: String?, ip: String, userAgent: String?): Computer? {
        if (token.isNullOrEmpty()) return null
        prune()
        val h = boundHash(token, ip, userAgent).toByteArray()
        return list.firstOrNull { MessageDigest.isEqual(h, it.hash.toByteArray()) }
    }

    @Synchronized fun resume(pairing: RemotePairing, token: String, name: String, ip: String,
                             userAgent: String?): RemotePairing.PairResult? {
        val found = match(token, ip, userAgent) ?: return null
        val result = pairing.resume(name, ip, found.hash)
        if (result !is RemotePairing.PairResult.Ok) return result
        val used = found.copy(lastUsedMs = wallClock())
        list = list.map { if (it.hash == found.hash) used else it }
        save(encode(list))
        return result
    }

    /** Forgets one computer; true when it was remembered. */
    @Synchronized fun forget(hash: String): Boolean {
        val before = list.size
        list = list.filter { it.hash != hash }
        if (list.size != before) save(encode(list))
        return list.size != before
    }

    @Synchronized fun forgetAll(): Int {
        val n = list.size
        list = emptyList()
        save(encode(list))
        return n
    }

    private fun prune() {
        val now = wallClock()
        val kept = list.filter { now - it.lastUsedMs < UNUSED_MS }
        if (kept.size != list.size) { list = kept; save(encode(list)) }
    }
}

internal fun RemotePairing.PairResult.Locked.reply() =
    HttpResponse.json(429, """{"error":"LOCKED","seconds":$secondsLeft}""", listOf("Retry-After" to secondsLeft.toString()))

// otherName comes from RemoteAccess.browserName's fixed list of browser and OS labels.
internal fun RemotePairing.PairResult.Busy.reply() =
    HttpResponse.json(409, """{"error":"BUSY","other":"$otherName"}""")
