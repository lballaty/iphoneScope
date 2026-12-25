// File: android/app/src/main/java/com/searchingfool/justscope/RemotePhotos.kt
// Description: The browser remote's Photos view, phone side (Design/Review-Select-And-Filter.md section 2b, operator
//              2026-12-25: "the browser remote should be able to look at all justscope photos which are either on
//              the remote device or on the phone"; controller safeguards 2026-12-25 10:55 UTC). Paired session only
//              (RemoteControl routes /api/photos… here after RemotePhotoGate; every refusal logged with its reason):
//                GET  /api/photos                    the phone's justScope photos with their index fields (JSON)
//                GET  /api/photos/thumb?id=N         a small upright JPEG
//                GET  /api/photos/file?id=N          the photo as stored (&download=1: as a file, its justScope name)
//                POST /api/photos/delete {"ids":[…]} the system's trash request, confirmed on the phone
//                POST /api/photos/mark   {"ids":[…],"flag":true|false} or {"ids":[…],"reject":true|false}
//              Only justScope photos: an id is an opaque MediaStore number the phone looks up in its own justScope
//              album list (Review's album rule, ReviewRules.isJustScope); no path or file name from the browser ever
//              reaches the file system. Deletes follow the phone's rules: one system trash request (recoverable),
//              shown on the phone, which the person there confirms. Logged with ids (never names), the browser's
//              name and IP, counts.
//              RemotePhotoRules and RemotePhotoGate are pure (JVM-tested by RemotePhotosTest); PhoneRequests shows
//              system confirmations on the phone (MainActivity attaches the launcher).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter)
// Created: 2026-12-25

package com.searchingfool.justscope

import android.content.Context
import android.content.IntentSender
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream

/** Pure rules of the Photos endpoints. */
object RemotePhotoRules {
    /** At most this many photos in one delete or mark request (the server takes request bodies up to 4 KB). */
    const val MAX_IDS = 300
    private val DIGITS = Regex("^[0-9]{1,18}$")
    private val SAFE_NAME = Regex("^[A-Za-z0-9][A-Za-z0-9._ -]{0,150}\\.(jpg|jpeg|dng)$", RegexOption.IGNORE_CASE)

    /** An id from the browser: digits only (no path, no URI, no sign), else null. */
    fun parseId(raw: String?): Long? = raw?.takeIf { DIGITS.matches(it) }?.toLongOrNull()?.takeIf { it > 0 }

    /** {"ids":[1,2,…]}: whole numbers only, 1..MAX_IDS of them, else null (the whole request is refused). */
    fun parseIds(body: String): List<Long>? {
        val a = try { JSONObject(body).optJSONArray("ids") } catch (e: Exception) { null }
        if (a == null || a.length() !in 1..MAX_IDS) return null
        val out = ArrayList<Long>()
        for (i in 0 until a.length()) {
            val id = when (val v = a.get(i)) { is Int -> v.toLong(); is Long -> v; is String -> parseId(v); else -> null }
            if (id == null || id <= 0) return null
            out += id
        }
        return out.distinct()
    }

    /** The justScope photo with [id] from the phone's own album list, or null (not one of the app's photos). */
    fun lookup(id: Long?, album: Map<Long, ReviewPhoto>): ReviewPhoto? = id?.let { album[it] }?.takeIf(ReviewRules::isJustScope)

    /** Every id must be a justScope photo; null when any is not (nothing is done then). */
    fun lookupAll(ids: List<Long>, album: Map<Long, ReviewPhoto>): List<ReviewPhoto>? {
        val out = ArrayList<ReviewPhoto>()
        for (id in ids) out += lookup(id, album) ?: return null
        return out
    }

    /** The download's file name: the photo's own justScope name when it is plain, else justScope-<id>.jpg. */
    fun fileName(name: String?, id: Long): String = name?.trim()?.takeIf { SAFE_NAME.matches(it) } ?: "justScope-$id.jpg"

    private val SAFE_UNICODE = Regex("^[\\p{L}\\p{N}][\\p{L}\\p{N}._ –-]{0,150}\\.(jpg|jpeg|dng)$", RegexOption.IGNORE_CASE)

    /**
     * Content-Disposition for a download: the plain name, or for a name with accents (a Czech session) a plain
     * fallback plus the UTF-8 name (RFC 6266 filename*), never anything that could break the header.
     */
    fun contentDisposition(name: String?, id: Long): String {
        val plain = fileName(name, id)
        val n = name?.trim()
        if (n == null || plain == n || !SAFE_UNICODE.matches(n)) return "attachment; filename=\"$plain\""
        val enc = java.net.URLEncoder.encode(n, "UTF-8").replace("+", "%20")
        return "attachment; filename=\"$plain\"; filename*=UTF-8''$enc"
    }

    /** The list the page shows and filters: the photos with the fields of the photo index (no coordinates). */
    fun listJson(photos: List<ReviewPhoto>, index: Map<Long, ReviewIndexEntry>, rejected: Set<Long>, edited: Set<Long>,
                 here: Pair<Double, Double>?, progress: IndexProgress): JSONObject {
        val raws = photos.filter { ReviewNames.isRaw(it.name, it.mime) }.mapTo(HashSet()) { ReviewNames.pairKey(it.relativePath, it.name) }
        val arr = JSONArray()
        photos.forEach { p ->
            val e = index[p.id]
            val subject = FilterSubject(p, e, p.id in rejected, p.id in edited,
                !ReviewNames.isRaw(p.name, p.mime) && ReviewNames.pairKey(p.relativePath, p.name) in raws)
            arr.put(JSONObject().apply {
                put("id", p.id); put("name", ReviewNames.base(p.name) ?: "#${p.id}"); put("taken", p.takenMs)
                put("w", p.shownWidth); put("h", p.shownHeight); put("raw", ReviewNames.isRaw(p.name, p.mime))
                put("flagged", p.favorite); put("rejected", subject.rejected); put("edited", subject.edited); put("hasRaw", subject.hasRaw)
                subject.kind?.let { put("kind", it.key) }
                if (e != null) {
                    put("indexed", true)
                    e.session?.let { put("session", it) }; e.framing?.let { put("framing", it) }; e.configuration?.let { put("config", it) }
                    if (e.text.isNotEmpty()) put("text", e.text)
                    e.exposureNs?.let { put("exposureNs", it) }; e.iso?.let { put("iso", it) }; e.zoom?.let { put("zoom", it) }
                    put("hasLocation", e.hasLocation)
                    if (here != null && e.latitude != null && e.longitude != null) {
                        put("km", Math.round(ReviewDates.distanceKm(here.first, here.second, e.latitude, e.longitude) * 10) / 10.0)
                    }
                    e.headingDeg?.let { put("heading", it) }; e.elevationDeg?.let { put("elevation", it) }
                    e.aimFromScope?.let { put("aimScope", it) }
                }
            })
        }
        return JSONObject().put("photos", arr).put("total", photos.size).put("hereKnown", here != null)
            .put("indexing", JSONObject().put("done", progress.done).put("total", progress.total))
    }
}

/** Who may use the Photos endpoints: the paired browser's session cookie, the same check as the controls. */
object RemotePhotoGate {
    /** The session, or the refusal reason (logged; the page gets 401). */
    fun check(pairing: RemotePairing, token: String?): Pair<RemotePairing.Session?, String?> {
        if (token.isNullOrEmpty()) return null to "no session cookie"
        if (pairing.session == null) return null to "not paired (disconnected, switched off or stopped when idle)"
        val s = pairing.check(token) ?: return null to "not the paired browser's session"
        return s to null
    }
}

/** System confirmations (trash, favourite) asked for by the browser remote, shown on the phone's screen. */
object PhoneRequests {
    private val main by lazy { Handler(Looper.getMainLooper()) }
    @Volatile private var launcher: ((IntentSender) -> Unit)? = null
    private var pending: ((Boolean) -> Unit)? = null

    /** MainActivity: how to show a system confirmation. */
    fun attach(l: (IntentSender) -> Unit) { launcher = l }
    fun detach() { launcher = null; main.post { pending?.invoke(false); pending = null } }

    /** Shows [sender] on the phone; [done] gets whether the person allowed it. False at once when it cannot be shown. */
    fun ask(sender: IntentSender, done: (Boolean) -> Unit) {
        main.post {
            val l = launcher
            if (l == null || pending != null) {
                DiagnosticsLog.warn("remote.photos_request_refused", mapOf("code" to "REMOTE_PHONE_BUSY",
                    "why" to if (l == null) "the app is not on screen" else "another confirmation is open on the phone"))
                done(false)
            } else {
                pending = done
                try {
                    l(sender)
                } catch (e: Exception) {
                    pending = null
                    DiagnosticsLog.error("remote.photos_request_failed", mapOf("code" to "REMOTE_REQUEST_FAILED"), e)
                    done(false)
                }
            }
        }
    }

    /** MainActivity's result. */
    fun finished(allowed: Boolean) { main.post { val p = pending; pending = null; p?.invoke(allowed) } }
}

/** The endpoints (server threads). One per RemoteControl. */
class RemotePhotos(private val context: Context) {
    private val lib = ReviewLibrary(context.applicationContext)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    @Volatile private var album: Map<Long, ReviewPhoto> = emptyMap()
    @Volatile private var albumAtMs = 0L
    @Volatile private var here: Pair<Double, Double>? = null

    /** The phone's justScope photos (Review's album rule), re-read at most every 3 s. */
    private fun albumNow(fresh: Boolean = false): Map<Long, ReviewPhoto> {
        val now = SystemClock.elapsedRealtime()
        if (fresh || albumAtMs == 0L || now - albumAtMs > 3_000) {
            album = lib.open(ReviewSource.ALBUM).filter(ReviewRules::isJustScope).associateBy { it.id }
            albumAtMs = now
        }
        return album
    }

    fun handle(req: HttpRequest, s: RemotePairing.Session): HttpResponse = try {
        fun only(method: String, f: () -> HttpResponse) = if (req.method == method) f() else HttpResponse.text(405, "method not allowed")
        when (req.path) {
            "/api/photos" -> only("GET") { list(s) }
            "/api/photos/thumb" -> only("GET") { thumb(req, s) }
            "/api/photos/file" -> only("GET") { file(req, s) }
            "/api/photos/delete" -> only("POST") { delete(req, s) }
            "/api/photos/mark" -> only("POST") { mark(req, s) }
            else -> HttpResponse.text(404, "not found")
        }
    } catch (e: Exception) {
        val ref = DiagnosticsLog.error("remote.photos_failed", mapOf("code" to "REMOTE_PHOTOS_FAILED", "path" to req.path, "client" to s.name), e)
        HttpResponse.json(500, JSONObject().put("error", "FAILED").put("ref", ref).toString())
    }

    private fun refused(why: String, s: RemotePairing.Session, extra: Map<String, Any?> = emptyMap()): HttpResponse {
        DiagnosticsLog.warn("remote.photos_refused", mapOf("code" to "REMOTE_NOT_JUSTSCOPE", "reason" to why, "client" to s.name, "ip" to s.ip) + extra)
        return HttpResponse.json(404, """{"error":"NOT_JUSTSCOPE"}""")
    }

    private fun list(s: RemotePairing.Session): HttpResponse {
        val t0 = SystemClock.elapsedRealtime()
        val photos = ReviewRules.sorted(albumNow(fresh = true).values.toList())
        if (here == null) here = ReviewHere.lastKnown(context)
        // The index fills in the background; the page asks again while it says "indexing".
        scope.launch { ReviewIndex.update(context, lib, photos) }
        val edited = runCatching { lib.originals.keptIds() }.getOrDefault(emptySet())
        val index = ReviewIndex.entries.value
        val json = RemotePhotoRules.listJson(photos, index, lib.rejects.ids, edited, here, ReviewIndex.progress.value)
        DiagnosticsLog.info("remote.photos_list", mapOf("photos" to photos.size, "indexed" to photos.count { it.id in index },
            "client" to s.name, "ip" to s.ip, "ms" to SystemClock.elapsedRealtime() - t0))
        return HttpResponse.json(200, json.toString())
    }

    private fun thumb(req: HttpRequest, s: RemotePairing.Session): HttpResponse {
        val p = RemotePhotoRules.lookup(RemotePhotoRules.parseId(req.query["id"]), albumNow())
            ?: return refused("thumbnail of an id that is not a justScope photo", s)
        val bmp = lib.thumbnail(p, 320) ?: return HttpResponse.json(404, """{"error":"NO_PHOTO"}""")
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 80, out)
        return HttpResponse(200, "image/jpeg", out.toByteArray(), listOf("Cache-Control" to "private, max-age=300"))
    }

    private fun file(req: HttpRequest, s: RemotePairing.Session): HttpResponse {
        val p = RemotePhotoRules.lookup(RemotePhotoRules.parseId(req.query["id"]), albumNow())
            ?: return refused("file of an id that is not a justScope photo", s)
        val bytes = context.contentResolver.openInputStream(Uri.parse(p.uri))?.use { it.readBytes() }
            ?: return HttpResponse.json(404, """{"error":"NO_PHOTO"}""")
        val download = req.query["download"] == "1"
        DiagnosticsLog.info("remote.photos_file", mapOf("photo" to ReviewRules.ref(p.id), "download" to download, "bytes" to bytes.size,
            "client" to s.name, "ip" to s.ip))
        val type = if (ReviewNames.isRaw(p.name, p.mime)) "image/x-adobe-dng" else "image/jpeg"
        val headers = if (download) listOf("Content-Disposition" to RemotePhotoRules.contentDisposition(p.name, p.id)) else emptyList()
        return HttpResponse(200, type, bytes, headers)
    }

    private fun delete(req: HttpRequest, s: RemotePairing.Session): HttpResponse {
        val ids = RemotePhotoRules.parseIds(req.bodyText) ?: return refused("delete with ids that are not plain numbers", s)
        val list = RemotePhotoRules.lookupAll(ids, albumNow(fresh = true))
            ?: return refused("delete of an id that is not a justScope photo", s, mapOf("photos" to ids.size))
        val sender = lib.deleteRequest(list)
        val refs = list.joinToString(",") { ReviewRules.ref(it.id) }
        DiagnosticsLog.info("remote.photos_delete", mapOf("step" to "asked on the phone", "photos" to list.size, "ids" to refs,
            "client" to s.name, "ip" to s.ip))
        PhoneRequests.ask(sender) { ok ->
            scope.launch {
                val left = if (ok) runCatching { lib.stillThere(list.map { it.id }) }.getOrDefault(emptySet()) else list.map { it.id }.toSet()
                val gone = list.filter { it.id !in left }
                if (gone.isNotEmpty()) { lib.deleted(gone); ReviewIndex.remove(context, gone.map { it.id }) }
                albumAtMs = 0L
                val details = mapOf("step" to if (ok) "confirmed on the phone" else "refused on the phone", "photos" to list.size,
                    "moved" to gone.size, "left" to left.size, "ids" to refs, "client" to s.name, "ip" to s.ip)
                if (ok && left.isNotEmpty()) DiagnosticsLog.error("remote.photos_delete", details + ("code" to "REMOTE_DELETE_PARTIAL"))
                else DiagnosticsLog.info("remote.photos_delete", details)
            }
        }
        return HttpResponse.json(202, JSONObject().put("pending", true).put("count", list.size).toString())
    }

    private fun mark(req: HttpRequest, s: RemotePairing.Session): HttpResponse {
        val body = runCatching { JSONObject(req.bodyText) }.getOrNull() ?: return HttpResponse.json(400, """{"error":"BAD_JSON"}""")
        val ids = RemotePhotoRules.parseIds(req.bodyText) ?: return refused("mark with ids that are not plain numbers", s)
        val list = RemotePhotoRules.lookupAll(ids, albumNow()) ?: return refused("mark of an id that is not a justScope photo", s)
        val base = mapOf("photos" to list.size, "ids" to list.joinToString(",") { ReviewRules.ref(it.id) }, "client" to s.name, "ip" to s.ip)
        return when {
            body.has("reject") -> {
                val on = body.optBoolean("reject")
                lib.setRejectedMany(list, on)
                DiagnosticsLog.info("remote.photos_mark", base + mapOf("reject" to on))
                HttpResponse.json(200, """{"ok":true}""")
            }
            body.has("flag") -> {
                val on = body.optBoolean("flag")
                val sender = lib.setFlaggedMany(list, on)
                albumAtMs = 0L
                DiagnosticsLog.info("remote.photos_mark", base + mapOf("flag" to on, "asked_on_phone" to (sender != null)))
                if (sender == null) HttpResponse.json(200, """{"ok":true}""")
                else {
                    PhoneRequests.ask(sender) { ok ->
                        albumAtMs = 0L
                        DiagnosticsLog.info("remote.photos_mark", base + mapOf("flag" to on, "allowed_on_phone" to ok))
                    }
                    HttpResponse.json(202, """{"pending":true}""")
                }
            }
            else -> HttpResponse.json(400, """{"error":"BAD_VALUE"}""")
        }
    }
}
