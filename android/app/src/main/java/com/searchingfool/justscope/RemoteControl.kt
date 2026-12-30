// File: android/app/src/main/java/com/searchingfool/justscope/RemoteControl.kt
// Description: "Remote from a computer": lets a browser on the same Wi-Fi, on the phone's own hotspot or on a USB
//              tethering cable (Edge or Chrome on a Windows PC, or a
//              tablet) control this phone, with nothing installed on the computer. Owns the remote's switch, the
//              pairing code, the server, the live frames and the bridge to the camera, and answers the page's
//              requests:
//                GET  /              the remote page (assets/remote/index.html)
//                POST /api/pair      {"code":"123456"} → session cookie
//                GET  /api/state     what the page shows                    (paired only)
//                POST /api/cmd       one command → the resulting state      (paired only)
//                GET  /api/frame     newest live JPEG after ?after=N         (paired only)
//                GET  /api/photo     the last photo taken while the remote is on (?size=thumb|full, &download=1)
//                POST /api/logout    the browser disconnects itself
//                /api/photos…        the Photos view: the phone's justScope photos (RemotePhotos.kt, paired only)
//              Nothing else is served. The server runs only while the switch is on, the camera screen is shown and
//              the app is in the foreground, and stops by itself after 10 minutes without a connected browser.
//              Every start, stop (with the reason), pairing, refusal and command is logged; codes and tokens never.
//              Remembered computers (operator 2026-12-27): pairing with the code also sets a long-lived js_paired
//              cookie; GET /api/state from a browser without a session but with a remembered cookie opens a session
//              without the code (RememberedComputers). Disconnect from either side and the sheet's Forget remove it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb fork, pairingandroid): remembered computers connect without the code; Forget
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/focusstreamrate): /api/frame reads touch, aid and slow and asks StreamDemandRule (picture changing, aids, the slowdown switch); the switch is logged when it changes

package com.searchingfool.justscope

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.Image
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.Inet4Address
import java.net.InetAddress
import java.net.NetworkInterface
import java.security.SecureRandom

class RemoteControl(private val context: Context, private val controller: CameraController) {

    /** What the phone's Remote sheet shows. */
    data class Ui(
        val on: Boolean = false,
        /** The server is listening now. */
        val listening: Boolean = false,
        /** "http://192.168.1.20:8766" while listening on Wi-Fi. */
        val address: String? = null,
        val code: String? = null,
        /** The connected browser ("Edge on Windows") and its address, while one is connected. */
        val client: String? = null,
        val clientIp: String? = null,
        /** Why it is not listening although switched on (string resource), or null. */
        val problem: Int? = null,
        /** Debug builds without Wi-Fi: listening on 127.0.0.1 only (adb forward). */
        val loopbackOnly: Boolean = false,
        val lockedSeconds: Int = 0,
        /** How the computer reaches the phone while listening: Wi-Fi, the phone's hotspot or USB tethering. */
        val via: RemoteAccess.LinkKind? = null,
    )

    /** The page's slowdown switch as last logged ("1" / "0"; null: not yet). */
    @Volatile private var idleSlowdownLogged: String? = null

    /** The phone's address the computer uses, its subnet and how the computer gets there. */
    data class Link(val ip: Inet4Address, val prefix: Int, val kind: RemoteAccess.LinkKind)

    companion object {
        const val PORT = 8766
        const val COOKIE = "js_session"
        /** The remembered computer's cookie (RememberedComputers). */
        const val PAIRED_COOKIE = "js_paired"
        const val REMEMBERED_KEY = "rememberedComputers"
        const val IDLE_OFF_MS = 10 * 60_000L
        const val FRAME_WAIT_MS = 1_500L
        const val THUMB_SIDE = 480
        const val SEEN_FRAME_KEY = "seenFrame"
    }

    private val main = Handler(Looper.getMainLooper())
    private val _ui = MutableStateFlow(Ui())
    val ui: StateFlow<Ui> = _ui

    /** Whether the Remote sheet is shown (opened from the camera screen's ⋯ menu). */
    private val _sheetOpen = MutableStateFlow(false)
    val sheetOpen: StateFlow<Boolean> = _sheetOpen
    fun openSheet() { _sheetOpen.value = true }
    fun closeSheet() { _sheetOpen.value = false }

    val frames = RemoteFrames().also { f ->
        // Field power saver: a slower, Original live picture for the browser while it is on.
        f.powerSaver = controller.powerSaver.state.value.on
        controller.powerSaver.onChange = { on -> f.powerSaver = on }
    }

    /**
     * "Also save the frame seen on the remote" (sheet switch, off by default, kept between launches): a shutter click
     * on the page also saves the live frame the page showed (RemoteSeenFrame.kt).
     */
    private val prefs = context.getSharedPreferences("remote", Context.MODE_PRIVATE)
    private val _seenFrameOn = MutableStateFlow(prefs.getBoolean(SEEN_FRAME_KEY, false))
    val seenFrameOn: StateFlow<Boolean> = _seenFrameOn
    fun setSeenFrame(on: Boolean) {
        _seenFrameOn.value = on
        prefs.edit().putBoolean(SEEN_FRAME_KEY, on).apply()
        DiagnosticsLog.info("remote.seen_frame_switch", mapOf("on" to on))
    }

    /** The camera keeps the last SeenFrame.KEEP_S seconds of live frames: switch on and a browser watching. */
    val seenFrameWanted: Boolean get() = _seenFrameOn.value && server != null && frames.watching

    private val bridge = RemoteBridge(controller, frames) { _seenFrameOn.value }
    private val pairing = RemotePairing({ SystemClock.elapsedRealtime() }, SecureRandom())

    /** Computers that paired with the code once and connect again without it; the sheet lists them with Forget. */
    private val remembered = RememberedComputers(
        load = { prefs.getString(REMEMBERED_KEY, null) },
        save = { prefs.edit().putString(REMEMBERED_KEY, it).apply() },
        wallClock = { System.currentTimeMillis() },
        random = SecureRandom(),
    )
    private val _rememberedList = MutableStateFlow(remembered.all())
    val rememberedList: StateFlow<List<RememberedComputers.Computer>> = _rememberedList
    private fun publishRemembered() { _rememberedList.value = remembered.all() }

    /** The sheet's Forget: the computer needs the code again; if it is the one connected, its session ends now. */
    fun forget(computer: RememberedComputers.Computer) {
        val had = remembered.forget(computer.hash)
        val endedSession = pairing.revokeRemembered(computer.hash)
        if (endedSession) {
            frames.stop()
            lastConnected = null
            controller.powerSaver.setRemoteWatching(false); lastShowing = false; controller.remoteConnectionChanged(false)
            _ui.update { it.copy(client = null, clientIp = null) }
        }
        DiagnosticsLog.info("remote.forget", mapOf("client" to computer.name, "was_remembered" to had, "session_ended" to endedSession,
            "remaining" to remembered.all().size))
        publishRemembered()
    }
    /** The Photos view's endpoints (RemotePhotos.kt). */
    private val photos by lazy { RemotePhotos(context) }
    private val allowLoopback = BuildConfig.DEBUG

    @Volatile private var server: RemoteServer? = null
    @Volatile private var ifaceIp: Inet4Address? = null
    @Volatile private var ifacePrefix = 0
    private var visible = false
    private var lastConnected: String? = null
    private var lastShowing = false
    private val page: String by lazy { context.assets.open("remote/index.html").use { it.readBytes().toString(Charsets.UTF_8) } }

    /** The page in the app's language ("cs"/"en"): it starts in it, before pairing too. */
    private fun pageIn(language: String): ByteArray = page.replaceFirst("<html lang=\"en\">", "<html lang=\"$language\">").toByteArray()

    // ---- camera side ------------------------------------------------------------------------------

    /**
     * From the camera's analysis thread, for every live frame: cheap unless a paired browser is watching. True when
     * the frame was taken for the browser.
     */
    fun offerFrame(image: Image, caps: CameraCaps): Boolean {
        if (server == null) return false
        val zoom = if (caps.zoomKind == ZoomKind.SOFTWARE) controller.state.value.settings.zoom else 1f
        return frames.offer(image, caps.sensorOrientation, zoom)
    }

    // ---- switch and lifecycle (main thread) -------------------------------------------------------

    fun switchOn() {
        if (_ui.value.on) return
        pairing.reset()
        bridge.startSession()
        frames.loupeOn = false; frames.loupeX = 0.5f; frames.loupeY = 0.5f
        _ui.update { Ui(on = true, code = pairing.code) }
        DiagnosticsLog.info("remote.on")
        main.removeCallbacks(tick)
        main.post(tick)
        refresh("switched on")
    }

    fun switchOff(reason: String) {
        if (!_ui.value.on) return
        stopServer(reason)
        pairing.revoke()
        main.removeCallbacks(tick)
        _ui.value = Ui()
        lastConnected = null
        controller.powerSaver.setRemoteWatching(false); lastShowing = false; controller.remoteConnectionChanged(false)
        DiagnosticsLog.info("remote.off", mapOf("reason" to reason))
    }

    /**
     * The phone's Disconnect button: the browser's session ends at once and the code shown changes, so a browser
     * that was not wanted cannot simply pair again with the old one. A remembered computer is forgotten too, so it
     * cannot come back without the new code.
     */
    fun disconnect() {
        val s = pairing.revokeAndRenew()
        frames.stop()
        val forgot = s?.remembered?.let { remembered.forget(it) } ?: false
        DiagnosticsLog.info("remote.disconnect", mapOf("by" to "phone", "client" to s?.name, "forgotten" to forgot))
        publishRemembered()
        lastConnected = null
        controller.powerSaver.setRemoteWatching(false); lastShowing = false; controller.remoteConnectionChanged(false)
        _ui.update { it.copy(client = null, clientIp = null, code = pairing.code) }
    }

    /** The camera screen is shown and the app is in the foreground (true), or not. */
    fun setVisible(shown: Boolean, why: String) {
        if (visible == shown) return
        visible = shown
        refresh(why)
    }

    /** Starts or stops the server to match the switch, the screen and the Wi-Fi. */
    private fun refresh(why: String) {
        val want = _ui.value.on && visible
        if (!want) { if (server != null) stopServer(why); return }
        val link = localLink()
        val running = server
        if (running != null) {
            if (link?.ip == ifaceIp) return
            stopServer("network address changed")
        }
        startServer(link, why)
    }

    private fun startServer(link: Link?, why: String) {
        val addresses = ArrayList<InetAddress>()
        if (link != null) addresses += link.ip
        if (allowLoopback) addresses += InetAddress.getByName("127.0.0.1")
        if (link == null && !allowLoopback) {
            if (_ui.value.problem != R.string.remote_no_wifi) DiagnosticsLog.warn("remote.no_network", mapOf("code" to "REMOTE_NO_NETWORK"))
            _ui.update { it.copy(listening = false, address = null, via = null, problem = R.string.remote_no_wifi) }
            return
        }
        ifaceIp = link?.ip; ifacePrefix = link?.prefix ?: 0
        val s = RemoteServer(addresses, PORT, ::clientAllowed, ::handle)
        try {
            s.start()
        } catch (e: Exception) {
            val ref = DiagnosticsLog.error("remote.start_failed", mapOf("code" to "REMOTE_START_FAILED", "port" to PORT), e)
            _ui.update { it.copy(listening = false, address = null, problem = R.string.remote_port_busy) }
            DiagnosticsLog.info("remote.start_failed_ref", mapOf("ref" to ref))
            return
        }
        server = s
        val address = link?.let { "http://${it.ip.hostAddress}:$PORT" }
        _ui.update { it.copy(listening = true, address = address, problem = null, loopbackOnly = link == null, via = link?.kind) }
        DiagnosticsLog.info("remote.listening", mapOf("why" to why, "address" to (link?.ip?.hostAddress ?: "none"),
            "prefix" to (link?.prefix ?: 0), "via" to (link?.kind?.name ?: "loopback"), "port" to PORT, "loopback" to allowLoopback))
    }

    private fun stopServer(reason: String) {
        val s = server ?: return
        server = null
        s.stop()
        frames.stop()
        _ui.update { it.copy(listening = false, address = null, via = null) }
        DiagnosticsLog.info("remote.stopped", mapOf("reason" to reason))
    }

    /** Once a second while switched on: Wi-Fi changes, the connected browser, the lock-out, the idle switch-off. */
    private val tick = object : Runnable {
        override fun run() {
            if (!_ui.value.on) return
            if (visible) refresh("Wi-Fi check")
            val c = pairing.connected()
            val name = c?.let { "${it.name} (${it.ip})" }
            if (name != lastConnected) {
                if (c != null) DiagnosticsLog.info("remote.browser_connected", mapOf("client" to c.name, "ip" to c.ip))
                else DiagnosticsLog.info("remote.browser_gone", mapOf("client" to lastConnected))
                lastConnected = name
            }
            _ui.update { it.copy(client = c?.name, clientIp = c?.ip, lockedSeconds = pairing.lockedSeconds()) }
            // With a browser connected, the field power saver also darkens the phone's screen (as the iPhone's remote).
            // Review 2026-12-27: "watching" for the saver means showing the picture (a frame asked for in the last
            // 3 s), not just paired: a hidden tab's state polls keep the pairing but stop the frame requests. A Lucky or
            // long-stack run keeps the page asking (answered "paused"), so a capture pause still counts.
            val showing = RemoteWatch.showingPicture(c != null, frames.watching)
            if (showing != lastShowing) {
                DiagnosticsLog.info("remote.browser_showing", mapOf("showing" to showing, "connected" to (c != null)))
                lastShowing = showing
            }
            controller.powerSaver.setRemoteWatching(showing)
            controller.remoteConnectionChanged(c != null)
            if (pairing.idleMs() >= IDLE_OFF_MS) {
                switchOff("no browser connected for 10 minutes")
                return
            }
            main.postDelayed(this, 1000)
        }
    }

    /**
     * Where a computer can reach this phone: the Wi-Fi network the phone is on; without one, the phone's own
     * hotspot (computer joined to it) or USB tethering (computer on the cable). Never the mobile network.
     */
    private fun localLink(): Link? = try {
        val cm = context.getSystemService(ConnectivityManager::class.java)
        @Suppress("DEPRECATION")
        val networks = cm.allNetworks.toList()
        val wifi = networks.firstNotNullOfOrNull { n ->
            val caps = cm.getNetworkCapabilities(n)
            if (caps == null || !caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) null
            else cm.getLinkProperties(n)?.linkAddresses?.firstOrNull { it.address is Inet4Address }
                ?.let { Link(it.address as Inet4Address, it.prefixLength, RemoteAccess.LinkKind.WIFI) }
        }
        wifi ?: run {
            val used = networks.mapNotNull { cm.getLinkProperties(it)?.interfaceName }.toSet()
            val ifaces = NetworkInterface.getNetworkInterfaces()?.toList().orEmpty().flatMap { ni ->
                val up = runCatching { ni.isUp }.getOrDefault(false)
                ni.interfaceAddresses.mapNotNull { ia ->
                    (ia.address as? Inet4Address)?.let { RemoteAccess.IfaceAddr(ni.name, it.address, ia.networkPrefixLength.toInt(), up) }
                }
            }
            RemoteAccess.tetherLink(ifaces, used)?.let {
                Link(InetAddress.getByAddress(it.ip) as Inet4Address, it.prefix, RemoteAccess.kindOf(it.name)!!)
            }
        }
    } catch (e: SecurityException) {
        DiagnosticsLog.error("remote.network_permission", mapOf("code" to "REMOTE_NO_NETWORK_PERMISSION"), e)
        null
    } catch (e: java.net.SocketException) {
        DiagnosticsLog.error("remote.interfaces_unreadable", mapOf("code" to "REMOTE_INTERFACES_UNREADABLE"), e)
        null
    }

    // ---- requests (server threads) ----------------------------------------------------------------

    private fun clientAllowed(a: InetAddress): Boolean = RemoteAccess.clientAllowed(a, ifaceIp?.address, ifacePrefix, allowLoopback)

    private fun handle(req: HttpRequest, from: InetAddress): HttpResponse {
        val host = req.header("host")
        if (!RemoteAccess.hostAllowed(host, ifaceIp?.hostAddress, PORT, allowLoopback)) {
            DiagnosticsLog.warn("remote.refused", mapOf("reason" to "wrong Host header", "ip" to from.hostAddress))
            return HttpResponse.text(421, "Use the address shown on the phone.")
        }
        val post = req.method == "POST"
        if (req.method != "GET" && !post) return HttpResponse.text(405, "method not allowed")
        if (post) {
            if (!RemoteAccess.originAllowed(req.header("origin"), host)) {
                DiagnosticsLog.warn("remote.refused", mapOf("reason" to "foreign Origin", "ip" to from.hostAddress))
                return HttpResponse.text(403, "forbidden")
            }
            if (req.header("content-type")?.lowercase()?.startsWith("application/json") != true) return HttpResponse.text(415, "JSON only")
        }
        fun only(method: String, f: () -> HttpResponse) = if (req.method == method) f() else HttpResponse.text(405, "method not allowed")
        return when (req.path) {
            "/", "/index.html" -> only("GET") { HttpResponse(200, "text/html; charset=utf-8", pageIn(AppLanguage.current(context))) }
            "/favicon.ico" -> HttpResponse(204)
            // The beginner manual, so it can be read on the computer too (static, no photos or settings in it).
            "/manual-en.html", "/manual-cs.html" -> only("GET") {
                HttpResponse(200, "text/html; charset=utf-8", context.assets.open("manual/${req.path.drop(1)}").use { it.readBytes() })
            }
            "/api/pair" -> only("POST") { pair(req, from) }
            "/api/state" -> only("GET") { resumeRemembered(req, from) ?: authed(req) { stateResponse(200) } }
            "/api/cmd" -> only("POST") { authed(req) { s -> command(req, s) } }
            "/api/frame" -> only("GET") { authed(req) { frame(req) } }
            "/api/photo" -> only("GET") { authed(req) { photo(req) } }
            // The Photos view (RemotePhotos.kt, operator 2026-12-25): the phone's justScope photos, paired session only.
            "/api/photos", "/api/photos/thumb", "/api/photos/file", "/api/photos/delete", "/api/photos/mark" -> photosAuthed(req, from)
            "/api/logout" -> only("POST") { authed(req) { s ->
                pairing.revoke(); frames.stop()
                // The browser's own Disconnect forgets it as well: the next visit asks for the code.
                val forgot = s.remembered?.let { remembered.forget(it) } ?: false
                DiagnosticsLog.info("remote.disconnect", mapOf("by" to "browser", "client" to s.name, "forgotten" to forgot))
                main.post { publishRemembered() }
                HttpResponse.json(200, """{"ok":true}""", listOf(
                    "Set-Cookie" to "$COOKIE=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict",
                    "Set-Cookie" to "$PAIRED_COOKIE=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict"))
            } }
            else -> HttpResponse.text(404, "not found")
        }
    }

    private fun authed(req: HttpRequest, f: (RemotePairing.Session) -> HttpResponse): HttpResponse {
        val token = RemoteHttp.parseCookies(req.header("cookie"))[COOKIE]
        val s = pairing.check(token) ?: return HttpResponse.json(401, """{"error":"PAIR"}""")
        return f(s)
    }

    /** Photos endpoints: the same session check as the controls, and every refusal logged with its reason. */
    private fun photosAuthed(req: HttpRequest, from: InetAddress): HttpResponse {
        val (s, why) = RemotePhotoGate.check(pairing, RemoteHttp.parseCookies(req.header("cookie"))[COOKIE])
        if (s == null) {
            DiagnosticsLog.warn("remote.photos_refused", mapOf("code" to "REMOTE_NOT_PAIRED", "reason" to why, "path" to req.path,
                "ip" to from.hostAddress, "client" to RemoteAccess.browserName(req.header("user-agent"))))
            return HttpResponse.json(401, """{"error":"PAIR"}""")
        }
        return photos.handle(req, s)
    }

    /**
     * GET /api/state from a browser with no live session: when its js_paired cookie belongs to a remembered computer,
     * a session is opened without the code and the state is answered with the new session cookie. Null otherwise
     * (the usual check then answers, PAIR for an unknown browser). Every outcome with a remembered cookie is logged.
     */
    private fun resumeRemembered(req: HttpRequest, from: InetAddress): HttpResponse? {
        val cookies = RemoteHttp.parseCookies(req.header("cookie"))
        val pairedToken = cookies[PAIRED_COOKIE] ?: return null
        if (pairing.check(cookies[COOKIE]) != null) return null
        val name = RemoteAccess.browserName(req.header("user-agent"))
        val ip = from.hostAddress ?: "?"
        val result = remembered.resume(pairing, pairedToken, name, ip, req.header("user-agent"))
        if (result == null) {
            DiagnosticsLog.info("remote.remembered", mapOf("result" to "cookie or browser address / User-Agent mismatch", "client" to name, "ip" to ip))
            return null
        }
        val r = result
        return when (r) {
            is RemotePairing.PairResult.Ok -> {
                DiagnosticsLog.info("remote.pair", mapOf("result" to "ok", "client" to name, "ip" to ip, "by" to "remembered computer"))
                main.post { _ui.update { it.copy(client = name, clientIp = ip) }; publishRemembered() }
                val s = stateResponse(200)
                HttpResponse(s.status, s.contentType, s.body, s.headers + ("Set-Cookie" to "$COOKIE=${r.token}; Path=/; HttpOnly; SameSite=Strict"))
            }
            is RemotePairing.PairResult.Busy -> {
                DiagnosticsLog.info("remote.remembered", mapOf("result" to "another computer connected", "client" to name, "ip" to ip, "other" to r.otherName))
                r.reply()
            }
            is RemotePairing.PairResult.Locked -> {
                DiagnosticsLog.warn("remote.remembered", mapOf("result" to "locked", "client" to name, "ip" to ip, "seconds" to r.secondsLeft))
                r.reply()
            }
            is RemotePairing.PairResult.Wrong -> null
        }
    }

    private fun pair(req: HttpRequest, from: InetAddress): HttpResponse {
        val code = runCatching { JSONObject(req.bodyText).optString("code", "") }.getOrDefault("")
        val name = RemoteAccess.browserName(req.header("user-agent"))
        val ip = from.hostAddress ?: "?"
        return when (val r = pairing.pair(code, name, ip)) {
            is RemotePairing.PairResult.Ok -> {
                // Remembered from now on: the next visit (also after the remote is switched off) needs no code.
                val (pairedToken, entry) = remembered.add(name, ip, req.header("user-agent"))
                pairing.setRemembered(r.token, entry.hash)
                DiagnosticsLog.info("remote.pair", mapOf("result" to "ok", "client" to name, "ip" to ip, "remembered" to true,
                    "rememberedCount" to remembered.all().size))
                main.post { _ui.update { it.copy(client = name, clientIp = ip) }; publishRemembered() }
                HttpResponse.json(200, """{"ok":true}""", listOf(
                    "Set-Cookie" to "$COOKIE=${r.token}; Path=/; HttpOnly; SameSite=Strict",
                    "Set-Cookie" to "$PAIRED_COOKIE=$pairedToken; Path=/; Max-Age=${RememberedComputers.COOKIE_MAX_AGE_S}; HttpOnly; SameSite=Strict"))
            }
            is RemotePairing.PairResult.Wrong -> {
                DiagnosticsLog.warn("remote.pair", mapOf("result" to "wrong code", "client" to name, "ip" to ip, "triesLeft" to r.triesLeft))
                HttpResponse.json(401, """{"error":"WRONG_CODE","triesLeft":${r.triesLeft}}""")
            }
            is RemotePairing.PairResult.Locked -> {
                DiagnosticsLog.warn("remote.pair", mapOf("result" to "locked", "client" to name, "ip" to ip, "seconds" to r.secondsLeft))
                r.reply()
            }
            is RemotePairing.PairResult.Busy -> {
                DiagnosticsLog.info("remote.pair", mapOf("result" to "another computer connected", "client" to name, "ip" to ip, "other" to r.otherName))
                r.reply()
            }
        }
    }

    /** The battery reading last served to the page, and when the page last asked for the state (E5, RemoteBattery.kt). */
    @Volatile private var servedBattery: Int? = null
    @Volatile private var lastStateAtMs: Long? = null

    private fun stateResponse(status: Int, extra: JSONObject? = null): HttpResponse {
        val w = controller.warnings
        // Read fresh each time (the page's Scope phone ring), falling back to the warnings' last broadcast.
        val battery = RemoteBattery.read(context, w.batteryPercent)
        val now = SystemClock.elapsedRealtime()
        RemoteBattery.gapSeconds(lastStateAtMs, now)?.let { s ->
            DiagnosticsLog.info("remote.state_gap", mapOf("seconds" to s, "battery" to "page showed the reading as unavailable"))
        }
        lastStateAtMs = now
        if (battery != servedBattery) {
            DiagnosticsLog.info("remote.battery", RemoteBattery.logFields(battery, servedBattery))
            servedBattery = battery
        }
        val json = JSONObject(bridge.state(w.warnings.value, battery))
        json.put("lang", AppLanguage.current(context))
        extra?.keys()?.forEach { k -> json.put(k, extra.get(k)) }
        return HttpResponse.json(status, json.toString())
    }

    private fun command(req: HttpRequest, s: RemotePairing.Session): HttpResponse {
        val source = "remote: ${s.name}"
        return try {
            bridge.apply(RemoteCommand.parse(req.bodyText), source)
            stateResponse(200)
        } catch (e: CommandError) {
            if (e.code == "BAD_JSON" || e.code == "BAD_VALUE" || e.code == "UNKNOWN_COMMAND" || e.code == "NO_COMMAND") {
                DiagnosticsLog.warn("remote.command_invalid", mapOf("code" to e.code, "source" to source))
            }
            stateResponse(409, JSONObject().put("error", e.code).put("detail", e.message))
        }
    }

    private fun frame(req: HttpRequest): HttpResponse {
        frames.watched()
        // Battery package: the page says how fast it needs pictures (?rate=active|idle|rest); an older page says nothing.
        // Since feat/focusstreamrate the page reports what it sees instead (?touch=ms since a touch, aid=1 while peaking,
        // the loupe or the focus assistant is shown, slow=0 with "slower live picture when idle" off) and the phone adds
        // whether the picture it sends is changing (StreamDemandRule).
        val (demand, why) = StreamDemandRule.fromQuery(req.query["rate"], req.query["touch"], req.query["aid"], req.query["slow"],
            frames.sincePictureChangeMs(), loupeOn = frames.loupeOn, scopeFocusOn = controller.state.value.scopeFocusOn)
        frames.demand = demand
        frames.demandWhy = why
        // The page's "Save battery: slower live picture when idle" switch: logged with the first request and each change.
        val slow = req.query["slow"]
        if (slow != null && slow != idleSlowdownLogged) {
            idleSlowdownLogged = slow
            DiagnosticsLog.info("remote.idle_slowdown", mapOf("on" to (slow != "0"),
                "line" to "slower live picture when idle: ${if (slow != "0") "on" else "off (always the full rate)"} (computer page)"))
        }
        val after = req.query["after"]?.toLongOrNull() ?: 0L
        val f = frames.await(after, FRAME_WAIT_MS) ?: return HttpResponse(204)
        return HttpResponse(200, "image/jpeg", f.jpeg, listOf("X-Frame-Seq" to "${f.seq}", "X-Region" to f.region.header()))
    }

    private fun photo(req: HttpRequest): HttpResponse {
        val (n, uri) = bridge.sessionPhoto() ?: return HttpResponse.json(404, """{"error":"NO_PHOTO"}""")
        val bytes = try {
            context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
        } catch (e: Exception) {
            DiagnosticsLog.warn("remote.photo_unreadable", mapOf("photo" to n, "exception" to e.javaClass.simpleName))
            null
        } ?: return HttpResponse.json(404, """{"error":"NO_PHOTO"}""")
        if (req.query["size"] == "thumb") {
            val thumb = thumbnail(bytes) ?: return HttpResponse.json(404, """{"error":"NO_PHOTO"}""")
            return HttpResponse(200, "image/jpeg", thumb)
        }
        val headers = if (req.query["download"] == "1") listOf("Content-Disposition" to "attachment; filename=\"justScope-photo-$n.jpg\"") else emptyList()
        DiagnosticsLog.info("remote.photo", mapOf("photo" to n, "download" to (req.query["download"] == "1"), "bytes" to bytes.size))
        return HttpResponse(200, "image/jpeg", bytes, headers)
    }

    /**
     * A small copy of a saved photo, turned upright: photos at 1x without adjustments carry an EXIF rotation tag
     * instead of upright pixels, and the thumbnail has no EXIF (found sideways 2026-12-25).
     */
    private fun thumbnail(jpeg: ByteArray): ByteArray? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size, bounds)
        if (bounds.outWidth <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= THUMB_SIDE) sample *= 2
        val decoded = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
        val orientation = runCatching {
            androidx.exifinterface.media.ExifInterface(java.io.ByteArrayInputStream(jpeg)).getAttributeInt(
                androidx.exifinterface.media.ExifInterface.TAG_ORIENTATION, androidx.exifinterface.media.ExifInterface.ORIENTATION_NORMAL)
        }.getOrDefault(androidx.exifinterface.media.ExifInterface.ORIENTATION_NORMAL)
        val bmp = ReviewLoader.upright(decoded, orientation)
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 80, out)
        bmp.recycle()
        return out.toByteArray()
    }
}
