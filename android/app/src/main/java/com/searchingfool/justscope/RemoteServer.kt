// File: android/app/src/main/java/com/searchingfool/justscope/RemoteServer.kt
// Description: The browser remote's socket server: listens on the given addresses only (the phone's Wi-Fi address;
//              in debug builds also 127.0.0.1 for adb forward), drops at once any connection whose address is not
//              allowed (outside the Wi-Fi subnet), and serves each connection on a small thread pool (8 at most;
//              more get 503). Requests are read with RemoteHttp's limits and answered by the handler given; a
//              connection is kept open between requests for up to 20 s. Refusals and failures are logged (at most
//              once a minute per address), never request contents.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.os.SystemClock
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

class RemoteServer(
    private val addresses: List<InetAddress>,
    val port: Int,
    private val clientAllowed: (InetAddress) -> Boolean,
    private val handler: (HttpRequest, InetAddress) -> HttpResponse,
) {
    companion object {
        const val MAX_CONNECTIONS = 8
        const val IDLE_TIMEOUT_MS = 20_000
    }

    private val sockets = ArrayList<ServerSocket>()
    private val open = ConcurrentHashMap.newKeySet<Socket>()
    private val lastLogged = ConcurrentHashMap<String, Long>()
    @Volatile private var running = false
    private val pool = ThreadPoolExecutor(0, MAX_CONNECTIONS, 30, TimeUnit.SECONDS, SynchronousQueue()) { r ->
        Thread(r, "justScope-remote-http").apply { isDaemon = true }
    }

    /** Binds every address; throws (and binds none) if one fails, e.g. the port is taken. */
    @Synchronized fun start() {
        check(!running) { "already running" }
        try {
            for (a in addresses) {
                val ss = ServerSocket()
                ss.reuseAddress = true
                ss.bind(InetSocketAddress(a, port), 16)
                sockets += ss
            }
        } catch (e: Exception) {
            sockets.forEach { runCatching { it.close() } }
            sockets.clear()
            throw e
        }
        running = true
        sockets.forEach { ss -> Thread({ acceptLoop(ss) }, "justScope-remote-accept").apply { isDaemon = true }.start() }
    }

    @Synchronized fun stop() {
        running = false
        sockets.forEach { runCatching { it.close() } }
        sockets.clear()
        open.forEach { runCatching { it.close() } }
        open.clear()
    }

    private fun acceptLoop(ss: ServerSocket) {
        while (running) {
            val s = try { ss.accept() } catch (e: Exception) {
                if (running) DiagnosticsLog.warn("remote.accept_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
                return
            }
            val from = s.inetAddress
            if (!clientAllowed(from)) {
                logOnce("refused:${from.hostAddress}") {
                    DiagnosticsLog.warn("remote.refused", mapOf("reason" to "outside the Wi-Fi network", "ip" to from.hostAddress))
                }
                runCatching { s.close() }
                continue
            }
            try {
                pool.execute { serve(s, from) }
            } catch (e: RejectedExecutionException) {
                logOnce("busy") { DiagnosticsLog.warn("remote.too_many_connections", mapOf("limit" to MAX_CONNECTIONS)) }
                runCatching {
                    s.soTimeout = 2000
                    RemoteHttp.write(s.getOutputStream(), HttpResponse.text(503, "busy"), keepAlive = false)
                }
                runCatching { s.close() }
            }
        }
    }

    private fun serve(s: Socket, from: InetAddress) {
        open += s
        try {
            s.soTimeout = IDLE_TIMEOUT_MS
            s.tcpNoDelay = true
            val input = BufferedInputStream(s.getInputStream())
            val output = BufferedOutputStream(s.getOutputStream(), 64 * 1024)
            while (running) {
                val req = try {
                    RemoteHttp.read(input) ?: break
                } catch (e: HttpError) {
                    RemoteHttp.write(output, HttpResponse.text(e.status, e.message ?: "error"), keepAlive = false)
                    break
                }
                val res = try {
                    handler(req, from)
                } catch (e: Throwable) {
                    val ref = DiagnosticsLog.error("remote.request_failed", mapOf("code" to "REMOTE_REQUEST_FAILED", "path" to req.path), e)
                    HttpResponse.json(500, """{"error":"FAILED","ref":"$ref"}""")
                }
                val keep = req.keepAlive && running
                RemoteHttp.write(output, res, keep)
                if (!keep) break
            }
        } catch (_: SocketTimeoutException) {
            // idle kept-alive connection: normal end
        } catch (e: Exception) {
            if (running) logOnce("io:${from.hostAddress}") {
                DiagnosticsLog.info("remote.connection_ended", mapOf("exception" to e.javaClass.simpleName))
            }
        } finally {
            open -= s
            runCatching { s.close() }
        }
    }

    private inline fun logOnce(key: String, log: () -> Unit) {
        val now = SystemClock.elapsedRealtime()
        val last = lastLogged[key]
        if (last == null || now - last > 60_000) { lastLogged[key] = now; log() }
    }
}
