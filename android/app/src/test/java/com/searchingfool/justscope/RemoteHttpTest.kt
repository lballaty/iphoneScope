// File: android/app/src/test/java/com/searchingfool/justscope/RemoteHttpTest.kt
// Description: Tests the browser remote's hand-written HTTP/1.1 reading and writing: normal GET and POST, kept-alive
//              requests one after another, the limits (header size, body size), and refusals of malformed or
//              unsupported requests (bad request line, chunked body, duplicate Host or Content-Length).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-remote)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream

class RemoteHttpTest {
    private fun stream(s: String) = ByteArrayInputStream(s.toByteArray(Charsets.ISO_8859_1))

    private fun status(raw: String): Int = try {
        RemoteHttp.read(stream(raw)); fail("expected an error for: $raw"); 0
    } catch (e: HttpError) { e.status }

    @Test fun readsGetWithQuery() {
        val r = RemoteHttp.read(stream("GET /api/frame?after=42&x=a%20b HTTP/1.1\r\nHost: 192.168.1.5:8766\r\nCookie: js_session=abc\r\n\r\n"))!!
        assertEquals("GET", r.method)
        assertEquals("/api/frame", r.path)
        assertEquals("42", r.query["after"])
        assertEquals("a b", r.query["x"])
        assertEquals("192.168.1.5:8766", r.header("Host"))
        assertTrue(r.keepAlive)
        assertEquals(0, r.body.size)
    }

    @Test fun readsPostBody() {
        val body = """{"cmd":"zoom","value":2}"""
        val r = RemoteHttp.read(stream("POST /api/cmd HTTP/1.1\r\nHost: h\r\nContent-Type: application/json\r\nContent-Length: ${body.length}\r\nConnection: close\r\n\r\n$body"))!!
        assertEquals(body, r.bodyText)
        assertFalse(r.keepAlive)
    }

    @Test fun readsTwoRequestsOnOneConnectionThenEnd() {
        val s = stream("GET /a HTTP/1.1\r\nHost: h\r\n\r\nGET /b HTTP/1.1\r\nHost: h\r\n\r\n")
        assertEquals("/a", RemoteHttp.read(s)!!.path)
        assertEquals("/b", RemoteHttp.read(s)!!.path)
        assertNull(RemoteHttp.read(s))   // clean end
    }

    @Test fun refusesWhatTheRemoteDoesNotNeed() {
        assertEquals(400, status("GARBAGE\r\n\r\n"))
        assertEquals(400, status("GET http://evil/ HTTP/1.1\r\nHost: h\r\n\r\n"))
        assertEquals(400, status("get / HTTP/1.1\r\nHost: h\r\n\r\n"))
        assertEquals(400, status("GET / HTTP/1.1\r\nHost: a\r\nHost: b\r\n\r\n"))
        assertEquals(400, status("POST / HTTP/1.1\r\nContent-Length: 1\r\nContent-Length: 2\r\n\r\nab"))
        assertEquals(400, status("POST / HTTP/1.1\r\nContent-Length: -1\r\n\r\n"))
        assertEquals(400, status("GET / HTTP/1.1\r\nNoColon\r\n\r\n"))
        assertEquals(501, status("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n"))
        assertEquals(413, status("POST / HTTP/1.1\r\nContent-Length: ${RemoteHttp.MAX_BODY_BYTES + 1}\r\n\r\n"))
        assertEquals(400, status("POST / HTTP/1.1\r\nContent-Length: 10\r\n\r\nabc"))   // body cut short
        assertEquals(400, status("GET / HTTP/1.1\r\nHost: h\r\n"))                       // headers cut short
    }

    @Test fun headerSizeIsLimited() {
        val big = "X-Pad: " + "a".repeat(RemoteHttp.MAX_HEAD_BYTES) + "\r\n"
        assertEquals(431, status("GET / HTTP/1.1\r\n$big\r\n"))
    }

    @Test fun cookiesParse() {
        assertEquals(mapOf("a" to "1", "js_session" to "tok"), RemoteHttp.parseCookies("a=1; js_session=tok; a=2"))
        assertEquals(emptyMap<String, String>(), RemoteHttp.parseCookies(null))
    }

    @Test fun writesResponseWithSecurityHeadersAndNoCors() {
        val out = ByteArrayOutputStream()
        RemoteHttp.write(out, HttpResponse.json(200, "{}", listOf("Set-Cookie" to "js_session=t; HttpOnly")), keepAlive = true)
        val text = out.toString("ISO-8859-1")
        assertTrue(text.startsWith("HTTP/1.1 200 OK\r\n"))
        assertTrue(text.contains("Content-Length: 2\r\n"))
        assertTrue(text.contains("X-Frame-Options: DENY\r\n"))
        assertTrue(text.contains("Cache-Control: no-store\r\n"))
        assertTrue(text.contains("Set-Cookie: js_session=t; HttpOnly\r\n"))
        assertFalse(text.contains("Access-Control-Allow"))
        assertTrue(text.endsWith("\r\n\r\n{}"))
    }

    @Test fun headerInjectionIsRefused() {
        try {
            RemoteHttp.write(ByteArrayOutputStream(), HttpResponse(200, headers = listOf("X" to "a\r\nSet-Cookie: x")), false)
            fail("expected a refusal")
        } catch (_: IllegalArgumentException) {}
    }
}
