// File: android/app/src/main/java/com/searchingfool/justscope/RemoteHttp.kt
// Description: The small HTTP/1.1 layer of the browser remote ("Remote from a computer"), hand-written so the app
//              needs no server library: reads one request from a socket stream with hard limits (8 KB of request
//              line and headers, 4 KB of body, no chunked bodies), and writes one response. Only what the remote
//              page uses is supported; anything else is refused with a plain status. Pure JVM code, unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.net.URLDecoder

/** One parsed request. Header names are lower case; query values are decoded. */
class HttpRequest(
    val method: String,
    val path: String,
    val query: Map<String, String>,
    val headers: Map<String, String>,
    val body: ByteArray,
) {
    fun header(name: String): String? = headers[name.lowercase()]
    val bodyText: String get() = String(body, Charsets.UTF_8)
    /** HTTP/1.1 keeps the connection unless the client says close. */
    val keepAlive: Boolean get() = header("connection")?.lowercase()?.contains("close") != true
}

/** A request that cannot be served; [status] is sent back and the connection closed. */
class HttpError(val status: Int, message: String) : Exception(message)

class HttpResponse(
    val status: Int,
    val contentType: String? = null,
    val body: ByteArray = ByteArray(0),
    val headers: List<Pair<String, String>> = emptyList(),
) {
    companion object {
        fun text(status: Int, text: String) = HttpResponse(status, "text/plain; charset=utf-8", text.toByteArray())
        fun json(status: Int, json: String, headers: List<Pair<String, String>> = emptyList()) =
            HttpResponse(status, "application/json; charset=utf-8", json.toByteArray(), headers)
    }
}

object RemoteHttp {
    const val MAX_HEAD_BYTES = 8 * 1024
    const val MAX_BODY_BYTES = 4 * 1024

    /**
     * Reads one request. Returns null when the client closed the connection before sending anything (the normal end
     * of a kept-alive connection). Throws HttpError for anything malformed or over the limits.
     */
    fun read(input: InputStream): HttpRequest? {
        val head = readHead(input) ?: return null
        val lines = head.split("\r\n")
        val parts = lines[0].split(" ")
        if (parts.size != 3 || !parts[2].startsWith("HTTP/1.")) throw HttpError(400, "bad request line")
        val method = parts[0]
        if (method.isEmpty() || !method.all { it in 'A'..'Z' }) throw HttpError(400, "bad method")
        val target = parts[1]
        // Only origin-form targets ("/path?query"); no absolute URLs, no "*".
        if (!target.startsWith("/") || target.length > 2048) throw HttpError(400, "bad target")
        val q = target.indexOf('?')
        val path = if (q < 0) target else target.substring(0, q)
        val query = if (q < 0) emptyMap() else parseQuery(target.substring(q + 1))
        val headers = HashMap<String, String>()
        for (line in lines.drop(1)) {
            if (line.isEmpty()) continue
            val c = line.indexOf(':')
            if (c <= 0) throw HttpError(400, "bad header")
            val name = line.substring(0, c).trim().lowercase()
            if (name.isEmpty() || name.any { it == ' ' || it == '\t' }) throw HttpError(400, "bad header name")
            val value = line.substring(c + 1).trim()
            // A second Host or Content-Length could make two readers see two different requests.
            if ((name == "host" || name == "content-length") && headers.containsKey(name)) throw HttpError(400, "duplicate $name")
            headers[name] = if (headers.containsKey(name)) headers[name] + ", " + value else value
        }
        if (headers.containsKey("transfer-encoding")) throw HttpError(501, "chunked bodies not supported")
        val lengthText = headers["content-length"]
        val length = when {
            lengthText == null -> 0
            lengthText.isEmpty() || lengthText.length > 6 || !lengthText.all { it.isDigit() } -> throw HttpError(400, "bad content-length")
            else -> lengthText.toInt()
        }
        if (length > MAX_BODY_BYTES) throw HttpError(413, "body too large")
        val body = ByteArray(length)
        var got = 0
        while (got < length) {
            val n = input.read(body, got, length - got)
            if (n < 0) throw HttpError(400, "body cut short")
            got += n
        }
        return HttpRequest(method, path, query, headers, body)
    }

    /** Request line and headers up to the blank line (ISO-8859-1, as HTTP defines), without the final CRLFCRLF. */
    private fun readHead(input: InputStream): String? {
        val buf = ByteArrayOutputStream(512)
        var last4 = 0
        while (true) {
            val b = input.read()
            if (b < 0) {
                if (buf.size() == 0) return null
                throw HttpError(400, "headers cut short")
            }
            // Tolerate blank lines before a request (RFC 9112 2.2).
            if (buf.size() == 0 && (b == '\r'.code || b == '\n'.code)) continue
            buf.write(b)
            if (buf.size() > MAX_HEAD_BYTES) throw HttpError(431, "headers too large")
            last4 = (last4 shl 8) or b
            if (last4 == 0x0D0A0D0A) break
        }
        val bytes = buf.toByteArray()
        return String(bytes, 0, bytes.size - 4, Charsets.ISO_8859_1)
    }

    fun parseQuery(q: String): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        for (pair in q.split('&')) {
            if (pair.isEmpty()) continue
            val e = pair.indexOf('=')
            val k = if (e < 0) pair else pair.substring(0, e)
            val v = if (e < 0) "" else pair.substring(e + 1)
            val dk = runCatching { URLDecoder.decode(k, "UTF-8") }.getOrNull() ?: throw HttpError(400, "bad query")
            val dv = runCatching { URLDecoder.decode(v, "UTF-8") }.getOrNull() ?: throw HttpError(400, "bad query")
            out[dk] = dv
        }
        return out
    }

    /** Cookie header → name/value pairs (first value wins). */
    fun parseCookies(header: String?): Map<String, String> {
        if (header.isNullOrBlank()) return emptyMap()
        val out = LinkedHashMap<String, String>()
        header.split(';').forEach { part ->
            val e = part.indexOf('=')
            if (e > 0) {
                val k = part.substring(0, e).trim()
                if (k !in out) out[k] = part.substring(e + 1).trim().removeSurrounding("\"")
            }
        }
        return out
    }

    /**
     * Headers every response carries: nothing cached, nothing framed, no MIME sniffing, no referrer, and a content
     * policy that only lets the page talk to this phone. No CORS header is ever sent, so other sites cannot read it.
     */
    val SECURITY_HEADERS = listOf(
        "Cache-Control" to "no-store",
        "X-Content-Type-Options" to "nosniff",
        "X-Frame-Options" to "DENY",
        "Referrer-Policy" to "no-referrer",
        "Content-Security-Policy" to "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; " +
            "img-src 'self' blob: data:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    )

    fun write(out: OutputStream, r: HttpResponse, keepAlive: Boolean) {
        val sb = StringBuilder()
        sb.append("HTTP/1.1 ").append(r.status).append(' ').append(reason(r.status)).append("\r\n")
        if (r.contentType != null) sb.append("Content-Type: ").append(r.contentType).append("\r\n")
        sb.append("Content-Length: ").append(r.body.size).append("\r\n")
        sb.append("Connection: ").append(if (keepAlive) "keep-alive" else "close").append("\r\n")
        for ((k, v) in SECURITY_HEADERS) sb.append(k).append(": ").append(v).append("\r\n")
        for ((k, v) in r.headers) {
            require('\r' !in k && '\n' !in k && '\r' !in v && '\n' !in v) { "header injection" }
            sb.append(k).append(": ").append(v).append("\r\n")
        }
        sb.append("\r\n")
        out.write(sb.toString().toByteArray(Charsets.ISO_8859_1))
        out.write(r.body)
        out.flush()
    }

    fun reason(status: Int): String = when (status) {
        200 -> "OK"; 204 -> "No Content"; 400 -> "Bad Request"; 401 -> "Unauthorized"; 403 -> "Forbidden"
        404 -> "Not Found"; 405 -> "Method Not Allowed"; 409 -> "Conflict"; 413 -> "Payload Too Large"
        415 -> "Unsupported Media Type"; 421 -> "Misdirected Request"; 429 -> "Too Many Requests"
        431 -> "Request Header Fields Too Large"; 500 -> "Internal Server Error"; 501 -> "Not Implemented"
        503 -> "Service Unavailable"
        else -> "Status"
    }
}
