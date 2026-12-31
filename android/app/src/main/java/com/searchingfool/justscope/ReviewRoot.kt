// File: android/app/src/main/java/com/searchingfool/justscope/ReviewRoot.kt
// Description: The review module's screens (counterpart of the iPhone app's Review/ReviewRootView.swift and
//              ReviewPhotoView.swift, branch release/build6), fitting a 320 dp wide phone in Czech:
//              - ReviewRoot: the entry point. A grid of thumbnails from Recent (as the iPhone: photos taken in the
//                last 24 hours; asks once for photo access, without it only the app's own), the justScope album
//                (Pictures/justScope) or All photos. Tap a photo to open it; rejected photos are marked and
//                "Delete rejected (n)" deletes them together (the system asks to confirm). Done closes it.
//                Long-press a photo to choose several (Design/Review-Select-And-Filter.md): Select all / none / Done,
//                and Delete (one system confirmation for all), Flag, Reject, Share, Compare (2 to 4) for the chosen.
//                ⋯ → "Search and filter…" opens the slide-out panel (ReviewFilterPanel.kt); while a filter is on, one
//                line "Filtered: X of Y ✕" above the grid. Nothing else is added to the grid's screen.
//              - The photo view: whole or 100 % (one photo pixel per screen pixel, scrollable, opening on the
//                centre, decoded region by region so any photo size fits in memory), previous/next by swipe or
//                buttons, Flag (the gallery's Favourite), Reject (kept by the app), Info (setup record, location
//                and direction, with a small OpenStreetMap map, ReviewMap.kt), Delete, Edit, Share, Open in Gallery, Compare with next, Revert to Original.
//              - Compare: two to four photos side by side (stacked on a tall screen, four as 2 by 2), each fitted or at 100 %.
//              Every step logs a "review.*" line (DiagnosticsLog); failures are shown with their log reference.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb review worker, android-review)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter): choose several
//               (long-press), search and filter (⋯ menu), Compare 2 to 4 from the selection
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 J1): ⋯ → Select photos first in the menu (the same select mode, nothing
//               ticked) and the grid's one-time tip (Hold.REVIEW_SELECT)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): photo ⋯ → Blink blown areas (BlownBlinkOverlay, the zebra level's pixels, 0.5 s)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): justScope videos (E11): "▶ Video" on their grid cells, the frame viewer
//               (ReviewVideoView) in the photo view, no 100 % / Edit / hold details for a video, shared and opened as video
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a5c95f3297497ca6c): the photo's menu offers Stretch for stack and star photos (E8, ReviewStretch.kt; route Stretch)

package com.searchingfool.justscope

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.IntentSender
import android.graphics.Bitmap
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.outlined.Star
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import kotlin.math.roundToInt
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Review's colours are the theme's roles (Design/Themes.md, ThemeUi.kt); the photos themselves are never tinted.
internal val ReviewBg: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.background
internal val ReviewBar: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.panel
/** "On / chosen": a flagged star, a selected photo, an active filter. */
internal val ReviewAccent: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.on
internal val ReviewGrey: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.dim
internal val ReviewRed: Color @Composable @androidx.compose.runtime.ReadOnlyComposable get() = th.error

private sealed class ReviewRoute {
    object Grid : ReviewRoute()
    data class Photo(val index: Int) : ReviewRoute()
    /** Two to four photos side by side. */
    data class Compare(val ids: List<Long>) : ReviewRoute()
    data class Edit(val photo: ReviewPhoto) : ReviewRoute()
    /** E8: Stretch for a stack photo (ReviewStretch.kt); saves a new photo beside it. */
    data class Stretch(val photo: ReviewPhoto) : ReviewRoute()
}

/** Launches a system request (delete, favourite, write) and reports whether the user allowed it. */
internal typealias SenderLauncher = (IntentSender, (Boolean) -> Unit) -> Unit

@Composable
internal fun rememberSenderLauncher(): SenderLauncher {
    var pending by remember { mutableStateOf<((Boolean) -> Unit)?>(null) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { r ->
        val cb = pending; pending = null
        cb?.invoke(r.resultCode == Activity.RESULT_OK)
    }
    return remember(launcher) {
        { sender, cb ->
            pending = cb
            try {
                launcher.launch(IntentSenderRequest.Builder(sender).build())
            } catch (e: Exception) {
                pending = null
                DiagnosticsLog.error("review.request_failed", mapOf("code" to "REVIEW_REQUEST_FAILED"), e)
                cb(false)
            }
        }
    }
}

/**
 * The review module. [startUri]: a photo to show at once (the last photo, from the camera's thumbnail), or null
 * for the grid. [onClose]: Done (and Back from the grid).
 */
@Composable
fun ReviewRoot(startUri: Uri?, onClose: () -> Unit) {
    val context = LocalContext.current
    val lib = remember { ReviewLibrary(context.applicationContext) }
    val scope = rememberCoroutineScope()
    val launchSender = rememberSenderLauncher()
    var source by remember { mutableStateOf(ReviewSource.RECENT) }
    var photos by remember { mutableStateOf<List<ReviewPhoto>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    var access by remember { mutableStateOf(lib.libraryAccess()) }
    var reload by remember { mutableIntStateOf(0) }
    var rejectVersion by remember { mutableIntStateOf(0) }
    var route by remember { mutableStateOf<ReviewRoute>(ReviewRoute.Grid) }
    var pendingStart by remember { mutableStateOf(startUri) }
    val arrivals by ReviewSession.arrivals.collectAsState()
    // Choosing several, search and filter (Design/Review-Select-And-Filter.md).
    var selection by remember { mutableStateOf(ReviewSelection()) }
    var filter by remember { mutableStateOf(ReviewFilterStore.load(context)) }
    var panelOpen by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var editedIds by remember { mutableStateOf<Set<Long>>(emptySet()) }
    var here by remember { mutableStateOf<Pair<Double, Double>?>(null) }
    val index by ReviewIndex.entries.collectAsState()
    val indexProgress by ReviewIndex.progress.collectAsState()
    val rawKeys = remember(photos) {
        photos.filter { ReviewNames.isRaw(it.name, it.mime) }.mapTo(HashSet()) { ReviewNames.pairKey(it.relativePath, it.name) }
    }
    val subjects = remember(photos, index, editedIds, rawKeys, rejectVersion) {
        photos.map { p ->
            FilterSubject(p, index[p.id], lib.rejects.isRejected(p.id), p.id in editedIds,
                !ReviewNames.isRaw(p.name, p.mime) && ReviewNames.pairKey(p.relativePath, p.name) in rawKeys)
        }
    }
    val shown = remember(subjects, filter, here) {
        filter.apply(subjects, FilterContext(System.currentTimeMillis(), here = here)).map { it.photo }
    }
    val options = remember(subjects) { FilterOptions.from(subjects) }

    fun setFilter(f: ReviewFilter) {
        filter = f
        ReviewFilterStore.save(context, f)
    }

    // The index is read only while it is needed: the panel is open or a filter is on.
    LaunchedEffect(photos, panelOpen || filter.isActive) {
        if (photos.isNotEmpty() && (panelOpen || filter.isActive)) ReviewIndex.update(context, lib, photos)
    }
    LaunchedEffect(photos) {
        editedIds = withContext(Dispatchers.IO) { runCatching { lib.originals.keptIds() }.getOrDefault(emptySet()) }
        selection = selection.prune(photos.map { it.id })
    }
    LaunchedEffect(panelOpen, filter.nearKm) {
        if (panelOpen || filter.nearKm != null) here = withContext(Dispatchers.IO) { ReviewHere.lastKnown(context) }
    }
    LaunchedEffect(message) {
        if (message != null) { kotlinx.coroutines.delay(5_000); message = null }
    }

    val askAccess = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
        val before = access
        access = lib.libraryAccess()
        DiagnosticsLog.info("review.access", mapOf("before" to before.name, "after" to access.name,
            "granted" to result.filterValues { it }.keys.joinToString(",") { it.substringAfterLast('.') }))
        reload++
    }

    LaunchedEffect(Unit) {
        DiagnosticsLog.info("review.module_opened", mapOf("start_photo" to (startUri != null), "access" to access.name))
        startUri?.let { u -> runCatching { ReviewSession.capturedIds += android.content.ContentUris.parseId(u) } }
    }

    LaunchedEffect(source, reload, arrivals) {
        problem = null
        if (source.needsPermission) {
            access = lib.libraryAccess()
            if (access == ReviewAccess.NOT_ALLOWED) {
                // Asked once, as the iPhone asks when Review first opens; the answer reloads the list.
                val prefs = context.getSharedPreferences("review", android.content.Context.MODE_PRIVATE)
                if (!prefs.getBoolean("askedLibrary", false)) {
                    prefs.edit().putBoolean("askedLibrary", true).apply()
                    askAccess.launch(ReviewLibrary.libraryPermissions())
                }
            }
        }
        if (source == ReviewSource.LIBRARY) {
            if (access == ReviewAccess.NOT_ALLOWED) {
                photos = emptyList(); loaded = true
                DiagnosticsLog.warn("review.open", mapOf("source" to source.logName, "photos" to 0, "access" to access.name))
                return@LaunchedEffect
            }
        }
        val result = withContext(Dispatchers.IO) { runCatching { lib.open(source) } }
        result.onSuccess { list ->
            photos = list
            pendingStart?.let { u ->
                pendingStart = null
                // By gallery id: the camera saves to .../external_primary/..., the library lists .../external/...
                // (found 2026-12-25: matching the address text never found the last photo).
                val startId = runCatching { android.content.ContentUris.parseId(u) }.getOrDefault(-1L)
                val i = list.indexOfFirst { it.uri == u.toString() || (startId >= 0 && it.id == startId) }
                if (i >= 0) route = ReviewRoute.Photo(i)
                else DiagnosticsLog.warn("review.start_photo_missing", mapOf("photos" to list.size))
            }
        }.onFailure { e ->
            photos = emptyList()
            problem = context.getString(R.string.review_list_failed,
                DiagnosticsLog.error("review.open_failed", mapOf("code" to "REVIEW_OPEN_FAILED", "source" to source.logName), e))
        }
        loaded = true
    }

    fun close() {
        DiagnosticsLog.info("review.module_closed", mapOf("source" to source.logName, "photos" to photos.size))
        onClose()
    }

    /**
     * Moves the justScope photos of [chosen] to the trash through one system confirmation (others are left alone and
     * counted in the message); [after] runs when some were moved. Then checks which are really gone, so a partial
     * result is reported with its count and log reference.
     */
    fun delete(chosen: List<ReviewPhoto>, after: () -> Unit = {}) {
        val (list, others) = ReviewRules.deletable(chosen)
        if (others > 0) {
            DiagnosticsLog.info("review.delete_skipped", mapOf("photos" to chosen.size, "not_justscope" to others))
            message = context.getString(R.string.review_delete_only_own, others)
        }
        if (list.isEmpty()) return
        val sender = try { lib.deleteRequest(list) } catch (e: Exception) {
            problem = context.getString(R.string.review_delete_failed,
                DiagnosticsLog.error("review.delete_failed", mapOf("code" to "REVIEW_DELETE_FAILED", "photos" to list.size), e))
            return
        }
        launchSender(sender) { ok ->
            if (!ok) DiagnosticsLog.info("review.delete_cancelled", mapOf("photos" to list.size))
            else scope.launch {
                val left = withContext(Dispatchers.IO) { runCatching { lib.stillThere(list.map { it.id }) }.getOrDefault(emptySet()) }
                val goneList = list.filter { it.id !in left }
                lib.deleted(goneList)
                ReviewIndex.remove(context, goneList.map { it.id })
                val gone = goneList.map { it.id }.toSet()
                photos = photos.filter { it.id !in gone }
                selection = selection.prune(photos.map { it.id })
                rejectVersion++
                DiagnosticsLog.info("review.delete_confirmed", mapOf("photos" to list.size, "moved" to goneList.size, "left" to left.size))
                message = if (left.isEmpty()) context.getString(R.string.review_deleted_count, goneList.size)
                else context.getString(R.string.review_delete_partial, goneList.size, left.size,
                    DiagnosticsLog.error("review.delete_partial", mapOf("code" to "REVIEW_DELETE_PARTIAL", "photos" to list.size, "left" to left.size)))
                if (goneList.isNotEmpty()) after()
            }
        }
    }

    fun endSelection(why: String) {
        if (!selection.active) return
        DiagnosticsLog.info("review.select_mode", mapOf("on" to false, "selected" to selection.count, "why" to why))
        selection = selection.end()
    }

    fun chosen() = photos.filter { it.id in selection.ids }

    fun logAction(action: String, n: Int) = DiagnosticsLog.info("review.selection_action", mapOf("action" to action, "photos" to n,
        "hidden_by_filter" to selection.hiddenCount(shown.map { it.id })))

    fun flagChosen() {
        val list = chosen(); if (list.isEmpty()) return
        val want = ReviewSelection.markAll(list.map { it.favorite })
        logAction(if (want) "flag" else "unflag", list.size)
        scope.launch {
            val r = withContext(Dispatchers.IO) { runCatching { lib.setFlaggedMany(list, want) } }
            r.onSuccess { sender ->
                if (sender == null) reload++ else launchSender(sender) { ok ->
                    DiagnosticsLog.info("review.flag_many", mapOf("photos" to list.size, "flagged" to want, "how" to "system request", "allowed" to ok))
                    if (ok) reload++
                }
            }.onFailure { e ->
                problem = context.getString(R.string.review_flag_failed,
                    DiagnosticsLog.error("review.flag_failed", mapOf("code" to "REVIEW_FLAG_FAILED", "photos" to list.size), e))
            }
        }
    }

    fun rejectChosen() {
        val list = chosen(); if (list.isEmpty()) return
        val want = ReviewSelection.markAll(list.map { lib.rejects.isRejected(it.id) })
        logAction(if (want) "reject" else "keep", list.size)
        lib.setRejectedMany(list, want)
        rejectVersion++
    }

    fun shareChosen() {
        val list = chosen(); if (list.isEmpty()) return
        logAction("share", list.size)
        val uris = ArrayList(list.map { Uri.parse(it.uri) })
        val send = if (uris.size == 1) Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris[0])
        else Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
        send.setType("image/*").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = android.content.ClipData.newRawUri(null, uris[0]).apply { uris.drop(1).forEach { addItem(android.content.ClipData.Item(it)) } }
        try {
            context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            // No app to share with, or too many photos for one hand-over.
            problem = context.getString(R.string.review_open_failed,
                DiagnosticsLog.error("review.share_failed", mapOf("code" to "REVIEW_SHARE_FAILED", "photos" to list.size), e))
        }
    }

    /** The session log of the chosen photos (plan E18, SessionLog.kt): a CSV and a text summary in their own cache
     *  folder, shared through the FileProvider. Only what is in each photo; the log line has counts only. */
    fun shareLogChosen() {
        val list = chosen(); if (list.isEmpty()) return
        logAction("session_log", list.size)
        val rows = list.map { p ->
            val e = index[p.id]
            SessionLogRow(takenMs = p.takenMs, fileName = p.name, session = e?.session, framing = e?.framing,
                configuration = e?.configuration, mode = e?.kind?.key, flagged = p.favorite, rejected = lib.rejects.isRejected(p.id),
                latitude = e?.latitude, longitude = e?.longitude, elevationDeg = e?.elevationDeg, headingDeg = e?.headingDeg,
                scopeMode = e?.scopeMode)
        }
        val words = SessionLog.Words(
            title = context.getString(R.string.session_log_title),
            photos = { context.resources.getQuantityString(R.plurals.session_log_photos, it, it) },
            from = context.getString(R.string.session_log_from), to = context.getString(R.string.session_log_to),
            flagged = { context.getString(R.string.session_log_flagged, it) },
            places = { context.getString(R.string.session_log_places, it) },
            noPlace = context.getString(R.string.session_log_no_place),
            bearing = context.getString(R.string.session_log_bearing), elevation = context.getString(R.string.session_log_elevation))
        val local = java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.SHORT, java.text.DateFormat.MEDIUM)
        try {
            // Never reuse a granted URI. A previous recipient may still be reading its own export.
            val dir = SessionLog.exportDirectory(context.cacheDir)
            val name = SessionLog.baseName(rows, System.currentTimeMillis())
            val csv = java.io.File(dir, "$name.csv").apply { writeText(SessionLog.csv(rows)) }
            val txt = java.io.File(dir, "$name.txt").apply { writeText(SessionLog.summary(rows, words) { local.format(java.util.Date(it)) }) }
            val authority = context.packageName + ".files"
            val uris = ArrayList(listOf(csv, txt).map { androidx.core.content.FileProvider.getUriForFile(context, authority, it) })
            DiagnosticsLog.info("review.session_log", mapOf("photos" to rows.size, "with_place" to rows.count { it.hasLocation },
                "flagged" to rows.count { it.flagged }, "without_record" to list.count { index[it.id]?.hasRecord != true }))
            val send = Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                .setType("text/*").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            send.clipData = android.content.ClipData.newRawUri(null, uris[0]).apply { addItem(android.content.ClipData.Item(uris[1])) }
            context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
            // Exception messages can contain a path or a provider's private details.
            problem = context.getString(R.string.session_log_failed,
                DiagnosticsLog.error("review.session_log_failed", SessionLog.failureCounts(list.size)))
        }
    }

    fun compareChosen() {
        if (!selection.canCompare) { message = context.getString(R.string.review_compare_two_to_four); return }
        val inGrid = shown.map { it.id }.filter { it in selection.ids }
        val ids = inGrid + selection.ids.filter { it !in inGrid }
        logAction("compare", ids.size)
        route = ReviewRoute.Compare(ids)
    }

    /** Reads [p] from the gallery again; [again] also once more after the gallery's rescan of a rewritten file. */
    fun refresh(p: ReviewPhoto, again: Boolean = false) {
        scope.launch {
            repeat(if (again) 2 else 1) { n ->
                if (n > 0) kotlinx.coroutines.delay(1_500)
                val fresh = withContext(Dispatchers.IO) { runCatching { lib.refreshed(p) }.getOrNull() } ?: return@launch
                photos = photos.map { if (it.id == p.id) fresh else it }
            }
        }
    }

    fun flag(p: ReviewPhoto) {
        val want = !p.favorite
        scope.launch {
            val r = withContext(Dispatchers.IO) { runCatching { lib.setFlagged(p, want) } }
            r.onSuccess { sender ->
                if (sender == null) refresh(p) else launchSender(sender) { ok ->
                    DiagnosticsLog.info("review.flag", mapOf("photo" to ReviewRules.ref(p.id), "flagged" to want, "how" to "system request",
                        "allowed" to ok))
                    if (ok) refresh(p)
                }
            }.onFailure { e ->
                problem = context.getString(R.string.review_flag_failed,
                    DiagnosticsLog.error("review.flag_failed", mapOf("code" to "REVIEW_FLAG_FAILED", "photo" to ReviewRules.ref(p.id)), e))
            }
        }
    }

    fun closePanel() {
        if (!panelOpen) return
        panelOpen = false
        DiagnosticsLog.info("review.filter", mapOf("active" to filter.activeCount, "sections" to filter.logSummary(),
            "shown" to shown.size, "of" to photos.size, "indexed" to photos.count { it.id in index }))
    }

    BackHandler {
        when (val r = route) {
            ReviewRoute.Grid -> when {
                panelOpen -> closePanel()
                selection.active -> endSelection("back")
                else -> close()
            }
            is ReviewRoute.Edit -> route = ReviewRoute.Photo(shown.indexOfFirst { it.id == r.photo.id }.coerceAtLeast(0))
            else -> route = ReviewRoute.Grid
        }
    }

    Box(Modifier.fillMaxSize().background(ReviewBg).systemBarsPadding().testTag("review-root")) {
        when (val r = route) {
            ReviewRoute.Grid -> BrowserScreen(
                lib = lib, source = source, onSource = {
                    endSelection("source")
                    source = it; photos = emptyList(); loaded = false
                    DiagnosticsLog.info("review.source", mapOf("source" to it.logName))
                },
                photos = shown, total = photos.size, filterActive = filter.isActive, loaded = loaded, access = access, problem = problem,
                rejectVersion = rejectVersion, selection = selection,
                onClose = ::close,
                onTap = { i, p ->
                    if (!selection.active) route = ReviewRoute.Photo(i) else selection = selection.toggle(p.id)
                },
                onLongPress = { p ->
                    if (!selection.active) {
                        selection = selection.start(p.id)
                        DiagnosticsLog.info("review.select_mode", mapOf("on" to true, "how" to "long-press"))
                    } else selection = selection.toggle(p.id)
                },
                // ⋯ → Select photos (J1, build 13): the same select mode as the long-press, nothing ticked yet.
                onSelectFromMenu = {
                    if (!selection.active) {
                        selection = selection.startEmpty()
                        DiagnosticsLog.info("review.select_mode", mapOf("on" to true, "how" to "menu", "shown" to shown.size))
                    }
                },
                onSelectAll = { selection = selection.selectAll(shown.map { it.id }); DiagnosticsLog.info("review.select_all", mapOf("selected" to selection.count)) },
                onSelectNone = { selection = selection.selectNone(); DiagnosticsLog.info("review.select_none", emptyMap()) },
                onSelectDone = { endSelection("done") },
                onDeleteChosen = { logAction("delete", selection.count); delete(chosen()) { endSelection("deleted") } },
                onFlagChosen = ::flagChosen, onRejectChosen = ::rejectChosen, onShareChosen = ::shareChosen, onShareLogChosen = ::shareLogChosen, onCompareChosen = ::compareChosen,
                onOpenFilter = { panelOpen = true; DiagnosticsLog.info("review.filter_open", mapOf("active" to filter.activeCount)) },
                onClearFilter = {
                    DiagnosticsLog.info("review.filter_cleared", mapOf("active_before" to filter.activeCount, "how" to "line"))
                    setFilter(filter.cleared())
                },
                onRebuildIndex = {
                    scope.launch {
                        ReviewIndex.clear(context)
                        if (panelOpen || filter.isActive) ReviewIndex.update(context, lib, photos)
                    }
                },
                onDeleteRejected = { delete(lib.rejects.rejectedAmong(photos)) },
                onReload = { reload++ },
                onAllowAccess = { askAccess.launch(ReviewLibrary.libraryPermissions()) },
                onOpenSettings = {
                    runCatching {
                        context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    }.onFailure { DiagnosticsLog.warn("review.settings_failed", mapOf("message" to it.message)) }
                },
            )
            is ReviewRoute.Photo -> PhotoScreen(
                lib = lib, photos = shown, start = r.index, rejectVersion = rejectVersion, launchSender = launchSender,
                onBack = { route = ReviewRoute.Grid },
                onFlag = ::flag,
                onReject = { p -> lib.setRejected(p, !lib.rejects.isRejected(p.id)); rejectVersion++ },
                onDelete = { p, index ->
                    val before = shown.size
                    delete(listOf(p)) {
                        val next = ReviewRules.indexAfterDelete(index, before - 1)
                        route = if (next == null) ReviewRoute.Grid else ReviewRoute.Photo(next)
                    }
                },
                onEdit = { p -> route = ReviewRoute.Edit(p) },
                onStretch = { p -> route = ReviewRoute.Stretch(p) },
                onCompare = { a, b ->
                    DiagnosticsLog.info("review.compare", mapOf("a" to ReviewRules.ref(a), "b" to ReviewRules.ref(b), "with" to "next"))
                    route = ReviewRoute.Compare(listOf(a, b))
                },
                onChanged = { p -> refresh(p, again = true) },
            )
            is ReviewRoute.Compare -> CompareScreen(lib, r.ids.mapNotNull { id -> photos.firstOrNull { it.id == id } }) { route = ReviewRoute.Grid }
            is ReviewRoute.Stretch -> ReviewStretchScreen(lib, r.photo) { saved ->
                // The copy is a new photo: the list is read again; back on the original.
                if (saved) { message = context.getString(R.string.stretch_saved); reload++ }
                route = ReviewRoute.Photo(shown.indexOfFirst { it.id == r.photo.id }.coerceAtLeast(0))
            }
            is ReviewRoute.Edit -> ReviewEditScreen(lib, r.photo, launchSender) { saved ->
                if (saved) refresh(r.photo, again = true)
                route = ReviewRoute.Photo(shown.indexOfFirst { it.id == r.photo.id }.coerceAtLeast(0))
            }
        }
        if (route == ReviewRoute.Grid) {
            ReviewFilterPanel(visible = panelOpen, filter = filter, onFilter = ::setFilter, options = options, shown = shown.size,
                total = photos.size, progress = indexProgress, hereKnown = here != null, onClose = ::closePanel)
        }
        // A result ("Moved to the trash: 3"), shown for a few seconds below the top bar on any screen.
        message?.let {
            Text(it, color = th.text, fontSize = 13.sp, textAlign = TextAlign.Center,
                modifier = Modifier.align(Alignment.TopCenter).padding(top = 52.dp, start = 12.dp, end = 12.dp)
                    .clip(RoundedCornerShape(8.dp)).background(th.panel2).clickable { message = null }
                    .padding(horizontal = 12.dp, vertical = 8.dp).testTag("review-message"))
        }
    }
}

// ---- Shared pieces ---------------------------------------------------------------------------------------------

/** One line of text that shrinks (down to [minSp]) until it fits, like the iPhone's minimumScaleFactor. */
@Composable
internal fun FitText(text: String, modifier: Modifier = Modifier, color: Color = th.text, maxSp: Float = 13f, minSp: Float = 7f,
                     weight: FontWeight? = null, align: TextAlign = TextAlign.Center) {
    var size by remember(text, maxSp) { mutableFloatStateOf(maxSp) }
    var ready by remember(text, maxSp) { mutableStateOf(false) }
    Text(text, modifier.drawWithContent { if (ready) drawContent() }, color = color, fontSize = size.sp, maxLines = 1, softWrap = false,
        fontWeight = weight, textAlign = align, overflow = TextOverflow.Clip,
        onTextLayout = { r -> if (r.hasVisualOverflow && size > minSp) size = (size * 0.9f).coerceAtLeast(minSp) else ready = true })
}

/** The top bar: [left] items, a centred title, [right] items; 48 dp high. */
@Composable
internal fun ReviewTopBar(title: String, left: @Composable () -> Unit, right: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth().height(48.dp).background(ReviewBar).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(verticalAlignment = Alignment.CenterVertically) { left() }
        FitText(title, Modifier.weight(1f).padding(horizontal = 4.dp), maxSp = 16f, weight = FontWeight.SemiBold)
        Row(verticalAlignment = Alignment.CenterVertically) { right() }
    }
}

@Composable
internal fun BarTextButton(label: String, tag: String, enabled: Boolean = true, color: Color = th.action,
                           maxWidth: androidx.compose.ui.unit.Dp = 110.dp, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 44.dp).widthIn(max = maxWidth).clip(RoundedCornerShape(8.dp))
        .clickable(enabled = enabled, onClick = onClick).padding(horizontal = 8.dp).testTag(tag), contentAlignment = Alignment.Center) {
        FitText(label, color = if (enabled) color else ReviewGrey, maxSp = 15f, minSp = 9f)
    }
}

@Composable
internal fun BarIconButton(icon: ImageVector, label: String, tag: String, enabled: Boolean = true, tint: Color = th.text, onClick: () -> Unit) {
    Box(Modifier.size(44.dp).clip(RoundedCornerShape(22.dp)).clickable(enabled = enabled, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center) {
        Icon(icon, label, tint = if (enabled) tint else ReviewGrey)
    }
}

/** A centred message (empty source, no access, failure) with optional buttons. */
@Composable
private fun ReviewMessage(title: String, text: String?, tag: String, buttons: @Composable () -> Unit = {}) {
    Column(Modifier.fillMaxSize().padding(24.dp).testTag(tag), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, color = th.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        if (text != null) Text(text, color = ReviewGrey, fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp))
        Spacer(Modifier.height(12.dp))
        buttons()
    }
}

// ---- Browser ---------------------------------------------------------------------------------------------------

@Composable
private fun BrowserScreen(
    lib: ReviewLibrary, source: ReviewSource, onSource: (ReviewSource) -> Unit,
    /** The photos shown (after the filter, in its order); [total]: all of the source. */
    photos: List<ReviewPhoto>, total: Int, filterActive: Boolean, loaded: Boolean,
    access: ReviewAccess, problem: String?, rejectVersion: Int, selection: ReviewSelection,
    onClose: () -> Unit, onTap: (Int, ReviewPhoto) -> Unit, onLongPress: (ReviewPhoto) -> Unit, onSelectFromMenu: () -> Unit,
    onSelectAll: () -> Unit, onSelectNone: () -> Unit, onSelectDone: () -> Unit,
    onDeleteChosen: () -> Unit, onFlagChosen: () -> Unit, onRejectChosen: () -> Unit, onShareChosen: () -> Unit, onShareLogChosen: () -> Unit, onCompareChosen: () -> Unit,
    onOpenFilter: () -> Unit, onClearFilter: () -> Unit, onRebuildIndex: () -> Unit,
    onDeleteRejected: () -> Unit, onReload: () -> Unit, onAllowAccess: () -> Unit, onOpenSettings: () -> Unit,
) {
    var menu by remember { mutableStateOf(false) }
    @Suppress("UNUSED_EXPRESSION") rejectVersion   // read so a reject change redraws the marks
    val rejected = lib.rejects.rejectedAmong(photos)
    Column(Modifier.fillMaxSize()) {
        if (selection.active) {
            // Select mode (long-press started it): Select all / Select none / Done; no title, so it fits 320 dp in Czech.
            ReviewTopBar("", left = {
                BarTextButton(stringResource(R.string.review_select_all), "review-select-all", maxWidth = 104.dp, onClick = onSelectAll)
            }, right = {
                BarTextButton(stringResource(R.string.review_select_none), "review-select-none", enabled = selection.count > 0, maxWidth = 112.dp,
                    onClick = onSelectNone)
                BarTextButton(stringResource(R.string.done), "review-select-done", maxWidth = 88.dp, onClick = onSelectDone)
            })
        } else ReviewTopBar(stringResource(R.string.review_title), left = {
            BarTextButton(stringResource(R.string.done), "review-close", onClick = onClose)
        }, right = {
            Box {
                BarIconButton(Icons.Default.MoreVert, stringResource(R.string.review_more), "review-more") { menu = true }
                // A popup is its own window: the test names must be switched on again inside it.
                @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false },
                    modifier = Modifier.semantics { testTagsAsResourceId = true }) {
                    // First, so choosing several is easy to find without knowing the long-press (J1, build 13).
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_select_photos)) }, enabled = photos.isNotEmpty(),
                        modifier = Modifier.testTag("review-select-photos"), onClick = { menu = false; onSelectFromMenu() })
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_search_filter)) }, modifier = Modifier.testTag("review-search-filter"),
                        onClick = { menu = false; onOpenFilter() })
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_delete_rejected, rejected.size)) },
                        enabled = rejected.isNotEmpty(), modifier = Modifier.testTag("review-delete-rejected"),
                        onClick = { menu = false; onDeleteRejected() })
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_reload)) }, modifier = Modifier.testTag("review-reload"),
                        onClick = { menu = false; onReload() })
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_rebuild_index)) }, modifier = Modifier.testTag("review-rebuild-index"),
                        onClick = { menu = false; onRebuildIndex() })
                }
            }
        })
        // "Photos from": three segments (labels shrink to fit 320 dp in Czech).
        Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp).clip(RoundedCornerShape(8.dp)).background(ReviewBar).testTag("review-source")) {
            ReviewSource.entries.forEach { s ->
                val label = stringResource(when (s) {
                    ReviewSource.RECENT -> R.string.review_source_recent
                    ReviewSource.ALBUM -> R.string.review_source_album
                    ReviewSource.LIBRARY -> R.string.review_source_library
                })
                Box(Modifier.weight(1f).height(36.dp).padding(2.dp).clip(RoundedCornerShape(6.dp))
                    .background(if (s == source) th.panel2 else Color.Transparent)
                    .clickable { if (s != source) onSource(s) }.testTag("review-source-${s.name.lowercase()}"),
                    contentAlignment = Alignment.Center) {
                    FitText(label, Modifier.padding(horizontal = 4.dp), maxSp = 13f, minSp = 8f)
                }
            }
        }
        if (source == ReviewSource.LIBRARY && access == ReviewAccess.LIMITED) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.review_limited_access), color = ReviewGrey, fontSize = 12.sp, modifier = Modifier.weight(1f))
                BarTextButton(stringResource(R.string.review_choose_photos), "review-choose-photos", onClick = onAllowAccess)
            }
        }
        // Recent without the photo permission: only the app's own photos (the iPhone would show the whole library's).
        if (source == ReviewSource.RECENT && access == ReviewAccess.NOT_ALLOWED) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 10.dp).testTag("review-recent-own-only"), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.review_recent_own_only), color = ReviewGrey, fontSize = 12.sp, modifier = Modifier.weight(1f))
                BarTextButton(stringResource(R.string.review_allow_access), "review-recent-allow", onClick = onAllowAccess)
            }
        }
        // While a filter is on: one slim line "Filtered: X of Y ✕" (tap: the panel; ✕: clear all). Nothing otherwise.
        if (filterActive && loaded) {
            Row(Modifier.fillMaxWidth().heightIn(min = 36.dp).clickable(onClick = onOpenFilter).padding(start = 12.dp).testTag("review-filtered"),
                verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.review_filtered, photos.size, total), color = th.action, fontSize = 13.sp,
                    modifier = Modifier.weight(1f).testTag("review-filtered-text"))
                Box(Modifier.size(40.dp).clickable(onClick = onClearFilter).testTag("review-filtered-clear"), contentAlignment = Alignment.Center) {
                    Icon(Icons.Filled.Close, stringResource(R.string.review_clear_filter), tint = th.text, modifier = Modifier.size(18.dp))
                }
            }
        }
        if (problem != null) {
            Text(problem, color = ReviewRed, fontSize = 13.sp, modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 4.dp)
                .testTag("review-problem"))
        }
        // The one-time tip for choosing several (as the iPhone's): the hold or ⋯ → Select photos (J1, build 13). Above the
        // grid, taking its own room: drawn over the grid's bottom it covered the last row (layout matrix 2026-12-31,
        // AND-REVIEW-GRID); the iPhone shows it above its grid too.
        if (loaded && photos.isNotEmpty() && !selection.active) {
            HoldHintChip(setOf(Hold.REVIEW_SELECT), "review grid (above the grid, covering none of it)",
                Modifier.align(Alignment.CenterHorizontally).padding(top = 2.dp, bottom = 4.dp))
        }
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when {
                source == ReviewSource.LIBRARY && access == ReviewAccess.NOT_ALLOWED ->
                    ReviewMessage(stringResource(R.string.review_no_access), stringResource(R.string.review_no_access_text), "review-no-access") {
                        BarTextButton(stringResource(R.string.review_allow_access), "review-allow-access", onClick = onAllowAccess)
                        BarTextButton(stringResource(R.string.review_open_settings), "review-open-settings", onClick = onOpenSettings)
                    }
                !loaded -> CircularProgressIndicator(Modifier.align(Alignment.Center), color = th.text)
                photos.isEmpty() && filterActive && total > 0 -> ReviewMessage(stringResource(R.string.review_no_photos), null, "review-empty-filtered")
                photos.isEmpty() && problem == null -> ReviewMessage(stringResource(R.string.review_no_photos), stringResource(when (source) {
                    ReviewSource.RECENT -> R.string.review_empty_recent
                    ReviewSource.ALBUM -> R.string.review_empty_album
                    ReviewSource.LIBRARY -> R.string.review_empty_library
                }), "review-empty")
                else -> LazyVerticalGrid(GridCells.Adaptive(92.dp), Modifier.fillMaxSize().padding(3.dp).testTag("review-grid"),
                    horizontalArrangement = Arrangement.spacedBy(3.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    itemsIndexed(photos, key = { _, p -> p.id }) { i, p ->
                        Thumbnail(lib, p, i, rejected = lib.rejects.isRejected(p.id), selecting = selection.active, selected = p.id in selection.ids,
                            onClick = { onTap(i, p) }, onLongClick = { onLongPress(p) })
                    }
                }
            }
        }
        if (selection.active) {
            // "N selected" (and how many the filter hides), then Delete, Flag, Reject, Share, Compare (2 to 4).
            val hidden = selection.hiddenCount(photos.map { it.id })
            Column(Modifier.fillMaxWidth().background(ReviewBar).testTag("review-select-bar")) {
                Text(if (hidden > 0) stringResource(R.string.review_selected_hidden, selection.count, hidden)
                    else stringResource(R.string.review_selected, selection.count),
                    color = th.text, fontSize = 13.sp, textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().padding(top = 6.dp).testTag("review-selected-count"))
                Row(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                    val any = selection.count > 0
                    ActionSlot(Icons.Filled.Delete, stringResource(R.string.review_delete), "review-sel-delete", enabled = any, onClick = onDeleteChosen)
                    ActionSlot(Icons.Outlined.Star, stringResource(R.string.review_flag), "review-sel-flag", enabled = any, onClick = onFlagChosen)
                    ActionSlot(Icons.Filled.Close, stringResource(R.string.review_reject), "review-sel-reject", enabled = any, onClick = onRejectChosen)
                    // Share offers the photos or their session log (plan E18): one slot, so the bar keeps five and fits 320 dp.
                    var shareMenu by remember { mutableStateOf(false) }
                    Box(Modifier.weight(1f)) {
                        Row { ActionSlot(Icons.Filled.Share, stringResource(R.string.share), "review-sel-share", enabled = any, onClick = { shareMenu = true }) }
                        DropdownMenu(expanded = shareMenu, onDismissRequest = { shareMenu = false }) {
                            DropdownMenuItem(text = { Text(stringResource(R.string.session_log_share_photos)) },
                                modifier = Modifier.testTag("review-sel-share-photos"), onClick = { shareMenu = false; onShareChosen() })
                            DropdownMenuItem(text = { Text(stringResource(R.string.session_log)) },
                                modifier = Modifier.testTag("review-sel-share-log"), onClick = { shareMenu = false; onShareLogChosen() })
                        }
                    }
                    ActionSlot(Icons.AutoMirrored.Filled.KeyboardArrowRight, stringResource(R.string.review_compare), "review-sel-compare",
                        enabled = selection.canCompare, onClick = onCompareChosen)
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Thumbnail(lib: ReviewLibrary, p: ReviewPhoto, index: Int, rejected: Boolean, selecting: Boolean, selected: Boolean,
                      onClick: () -> Unit, onLongClick: () -> Unit) {
    var bmp by remember(p.id) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(p.id) { bmp = withContext(Dispatchers.IO) { lib.thumbnail(p, 256) } }
    val states = listOfNotNull(
        stringResource(R.string.review_cell, index + 1),
        if (p.favorite) stringResource(R.string.review_state_flagged) else null,
        if (rejected) stringResource(R.string.review_state_rejected) else null,
        if (selected) stringResource(R.string.review_state_selected) else null,
    ).joinToString(", ")
    Box(Modifier.aspectRatio(1f).background(th.panel2).combinedClickable(onClick = onClick, onLongClick = onLongClick)
        .semantics { contentDescription = states }.testTag("review-cell-$index")) {
        bmp?.let {
            Image(it.asImageBitmap(), null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().alpha(if (rejected) 0.55f else 1f))
        }
        // A video: "▶ Video" bottom left.
        if (p.isVideo) Text("▶ " + stringResource(R.string.review_video_badge), color = th.text, fontSize = 10.sp, maxLines = 1,
            modifier = Modifier.align(Alignment.BottomStart).padding(3.dp).background(th.scrim(0.5f), RoundedCornerShape(4.dp))
                .padding(horizontal = 4.dp).testTag("review-cell-video-$index"))
        // In select mode the tick sits top-right, so the flag and reject marks move to the bottom.
        Row(Modifier.align(if (selecting) Alignment.BottomEnd else Alignment.TopEnd).padding(3.dp)) {
            if (p.favorite) Icon(Icons.Filled.Star, null, tint = ReviewAccent, modifier = Modifier.size(16.dp))
            if (rejected) Icon(Icons.Filled.Close, null, tint = th.onError,
                modifier = Modifier.size(16.dp).clip(RoundedCornerShape(8.dp)).background(ReviewRed))
        }
        if (selected) {
            Box(Modifier.fillMaxSize().background(th.scrim(0.4f)).border(3.dp, ReviewAccent))
            Icon(Icons.Filled.CheckCircle, null, tint = ReviewAccent,
                modifier = Modifier.align(Alignment.TopEnd).padding(4.dp).size(22.dp).clip(RoundedCornerShape(11.dp)).background(th.background)
                    .testTag("review-cell-tick-$index"))
        } else if (selecting) {
            Box(Modifier.align(Alignment.TopEnd).padding(5.dp).size(20.dp).border(2.dp, th.text, RoundedCornerShape(10.dp)))
        }
    }
}

// ---- Photo view ------------------------------------------------------------------------------------------------

@Composable
private fun PhotoScreen(
    lib: ReviewLibrary, photos: List<ReviewPhoto>, start: Int, rejectVersion: Int, launchSender: SenderLauncher,
    onBack: () -> Unit, onFlag: (ReviewPhoto) -> Unit, onReject: (ReviewPhoto) -> Unit, onDelete: (ReviewPhoto, Int) -> Unit,
    onEdit: (ReviewPhoto) -> Unit, onStretch: (ReviewPhoto) -> Unit, onCompare: (Long, Long) -> Unit, onChanged: (ReviewPhoto) -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    if (photos.isEmpty()) {
        Column(Modifier.fillMaxSize()) {
            ReviewTopBar("", left = { BarIconButton(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.review_back), "review-back", onClick = onBack) }, right = {})
            ReviewMessage(stringResource(R.string.review_photo_not_available), null, "review-photo-missing")
        }
        return
    }
    val pager = rememberPagerState(initialPage = start.coerceIn(0, photos.size - 1)) { photos.size }
    val index = pager.currentPage.coerceIn(0, photos.size - 1)
    val photo = photos[index]
    var fullSize by remember { mutableStateOf(false) }
    // Blinking blown areas (fitted view), kept while moving between photos until turned off.
    var blinkBlown by remember { mutableStateOf(false) }
    var showInfo by remember { mutableStateOf(false) }
    var holdDetails by remember { mutableStateOf(false) }   // press and hold: setup details while held
    var menu by remember { mutableStateOf(false) }
    var confirmRevert by remember { mutableStateOf(false) }
    var reloadToken by remember { mutableIntStateOf(0) }
    var problem by remember { mutableStateOf<String?>(null) }
    @Suppress("UNUSED_EXPRESSION") rejectVersion
    val rejected = lib.rejects.isRejected(photo.id)
    val edited = remember(photo.id, reloadToken) { lib.originals.hasOriginal(photo.id) }
    // E8: Stretch is offered for stack and star photos (their setup record, read from the photo's header).
    var stretchOffered by remember(photo.id) { mutableStateOf(false) }
    LaunchedEffect(photo.id) { stretchOffered = withContext(Dispatchers.IO) { StretchWork.offered(context, photo) } }

    LaunchedEffect(photo.id) {
        fullSize = false; problem = null
        DiagnosticsLog.info("review.photo_shown", mapOf("photo" to ReviewRules.ref(photo.id), "index" to index + 1, "of" to photos.size,
            "px" to "${photo.shownWidth}x${photo.shownHeight}", "flagged" to photo.favorite, "rejected" to rejected, "own" to photo.owned))
    }

    fun startActivity(intent: Intent, what: String) {
        try {
            context.startActivity(intent)
            DiagnosticsLog.info("review.$what", mapOf("photo" to ReviewRules.ref(photo.id)))
        } catch (e: ActivityNotFoundException) {
            problem = context.getString(R.string.review_open_failed,
                DiagnosticsLog.error("review.${what}_failed", mapOf("code" to "REVIEW_NO_APP", "photo" to ReviewRules.ref(photo.id)), e))
        }
    }

    Column(Modifier.fillMaxSize().testTag("review-photo")) {
        ReviewTopBar(stringResource(R.string.review_position_of, index + 1, photos.size), left = {
            BarIconButton(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.review_back), "review-back", onClick = onBack)
        }, right = {
            // A video has no 100 % view and no Edit (its frames are saved as photos, which can be edited).
            BarTextButton(stringResource(if (fullSize) R.string.fit else R.string.review_zoom_100), "review-zoom", enabled = !photo.isVideo, maxWidth = 84.dp) {
                fullSize = !fullSize
                DiagnosticsLog.info("review.zoom", mapOf("photo" to ReviewRules.ref(photo.id), "full_size" to fullSize))
            }
            BarTextButton(stringResource(R.string.review_edit), "review-edit", enabled = !photo.isVideo, maxWidth = 84.dp) { onEdit(photo) }
            Box {
                BarIconButton(Icons.Default.MoreVert, stringResource(R.string.review_more), "review-photo-more") { menu = true }
                // A popup is its own window: the test names must be switched on again inside it.
                @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false },
                    modifier = Modifier.semantics { testTagsAsResourceId = true }) {
                    if (stretchOffered) DropdownMenuItem(text = { Text(stringResource(R.string.stretch_open)) }, modifier = Modifier.testTag("review-stretch-open"),
                        onClick = { menu = false; DiagnosticsLog.info("review.stretch_menu", mapOf("photo" to ReviewRules.ref(photo.id))); onStretch(photo) })
                    DropdownMenuItem(text = { Text((if (blinkBlown) "✓  " else "     ") + stringResource(R.string.blink_blown)) },
                        modifier = Modifier.testTag("review-blink-toggle"), onClick = {
                            menu = false
                            blinkBlown = !blinkBlown
                            if (blinkBlown) fullSize = false
                            DiagnosticsLog.info("review.blink_toggle", mapOf("code" to "REVIEW_BLINK", "photo" to ReviewRules.ref(photo.id), "on" to blinkBlown,
                                "line" to "review: blinking blown areas ${if (blinkBlown) "on" else "off"}"))
                        })
                    DropdownMenuItem(text = { Text(stringResource(R.string.share)) }, modifier = Modifier.testTag("review-share"), onClick = {
                        menu = false
                        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType(if (photo.isVideo) "video/mp4" else "image/jpeg")
                            .putExtra(Intent.EXTRA_STREAM, Uri.parse(photo.uri)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null), "share")
                    })
                    DropdownMenuItem(text = { Text(stringResource(R.string.open_gallery)) }, modifier = Modifier.testTag("review-gallery"), onClick = {
                        menu = false
                        startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse(photo.uri), if (photo.isVideo) "video/*" else "image/*")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), "gallery")
                    })
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_compare_next)) }, enabled = index < photos.size - 1,
                        modifier = Modifier.testTag("review-compare-next"), onClick = {
                            menu = false
                            if (index < photos.size - 1) onCompare(photo.id, photos[index + 1].id)
                        })
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_revert)) }, enabled = edited,
                        modifier = Modifier.testTag("review-revert"), onClick = { menu = false; confirmRevert = true })
                }
            }
        })
        if (problem != null) {
            Text(problem!!, color = ReviewRed, fontSize = 13.sp, modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 4.dp)
                .testTag("review-photo-problem"))
        }
        // Press and hold the photo (this view only; in the grid a hold selects): how it was taken, while held
        // (ReviewHoldOverlay.kt). TalkBack's action opens Info.
        // Swipe left or right on the fitted photo: the next or previous photo, the photo following the finger, with the
        // iPhone's thresholds (ReviewSwipe.kt). At 100 % the finger scrolls the photo instead.
        var swipeOffset by remember { mutableStateOf(0f) }
        val currentIndex by androidx.compose.runtime.rememberUpdatedState(index)
        Box(Modifier.weight(1f).fillMaxWidth().pointerInput(fullSize, photos.size) {
            if (fullSize) return@pointerInput
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false)
                val tracker = androidx.compose.ui.input.pointer.util.VelocityTracker()
                tracker.addPosition(down.uptimeMillis, down.position)
                var last = down.position
                var taken = true
                while (true) {
                    val ev = awaitPointerEvent()
                    val ch = ev.changes.firstOrNull { it.id == down.id } ?: break
                    // A second finger, or a press and hold that fired, ends the swipe.
                    if (ev.changes.count { it.pressed } > 1 || (ch.isConsumed && swipeOffset == 0f)) { taken = false }
                    if (!ch.pressed) { last = ch.position; break }
                    tracker.addPosition(ch.uptimeMillis, ch.position)
                    last = ch.position
                    val t = (ch.position - down.position) / density
                    if (taken) {
                        swipeOffset = ReviewSwipe.follow(t.x, t.y, currentIndex == 0, currentIndex >= photos.size - 1) * density
                        if (swipeOffset != 0f) ch.consume()
                    }
                }
                val t = (last - down.position) / density
                val v = tracker.calculateVelocity()
                val px = ReviewSwipe.predicted(t.x, v.x / density)
                val move = if (taken) ReviewSwipe.step(t.x, t.y, px) else 0
                val dx = t.x.roundToInt(); val dy = t.y.roundToInt()
                if (move != 0) {
                    val target = currentIndex + move
                    if (target in photos.indices) {
                        DiagnosticsLog.info("review.swipe", mapOf("direction" to if (move > 0) "left" else "right", "dx" to dx, "dy" to dy,
                            "predictedDx" to px.roundToInt(), "to" to target + 1, "of" to photos.size))
                        scope.launch { pager.animateScrollToPage(target) }
                    } else {
                        DiagnosticsLog.info("review.swipe", mapOf("direction" to if (move > 0) "left" else "right", "dx" to dx, "dy" to dy,
                            "result" to "no ${if (move > 0) "next" else "previous"} photo", "at" to currentIndex + 1, "of" to photos.size))
                    }
                } else if (kotlin.math.abs(dx) > 12) {
                    DiagnosticsLog.info("review.swipe_not_taken", mapOf("dx" to dx, "dy" to dy, "predictedDx" to px.roundToInt()))
                }
                swipeOffset = 0f
            }
        }) {
            HorizontalPager(pager, Modifier.fillMaxSize().graphicsLayer { translationX = swipeOffset }
                .pressAndHold(stringResource(R.string.hold_action_details), enabled = !fullSize && !photo.isVideo,
                onRelease = { holdDetails = false }, accessibilityAction = { showInfo = true }) { logReviewHold(photo); holdDetails = true },
                userScrollEnabled = false, key = { photos[it].id }) { page ->
                // A justScope video: the frame viewer (ReviewVideo.kt, E11).
                if (photos[page].isVideo) ReviewVideoView(photos[page], active = page == index, modifier = Modifier.fillMaxSize())
                else ReviewImage(lib, photos[page], fullSize = fullSize && page == index, reloadToken = reloadToken, modifier = Modifier.fillMaxSize(),
                    blink = blinkBlown && page == index)
            }
            if (holdDetails) ReviewSetupOverlay(lib, photo, Modifier.align(Alignment.Center))
            HoldHintChip(setOf(Hold.REVIEW_PHOTO), "review", Modifier.align(Alignment.BottomCenter).padding(bottom = 8.dp))
        }
        // Previous, Flag, Reject, Info, Delete, Next: six equal slots (labels shrink to fit 320 dp in Czech).
        Row(Modifier.fillMaxWidth().background(ReviewBar).padding(vertical = 4.dp)) {
            ActionSlot(Icons.AutoMirrored.Filled.KeyboardArrowLeft, stringResource(R.string.review_previous), "review-previous", enabled = index > 0) {
                scope.launch { pager.animateScrollToPage(index - 1) }
            }
            ActionSlot(if (photo.favorite) Icons.Filled.Star else Icons.Outlined.Star,
                stringResource(if (photo.favorite) R.string.review_unflag else R.string.review_flag), "review-flag",
                tint = if (photo.favorite) ReviewAccent else th.text) { onFlag(photo) }
            ActionSlot(Icons.Filled.Close, stringResource(if (rejected) R.string.review_keep else R.string.review_reject), "review-reject",
                tint = if (rejected) ReviewRed else th.text) { onReject(photo) }
            ActionSlot(Icons.Filled.Info, stringResource(R.string.review_info), "review-info") { showInfo = true }
            ActionSlot(Icons.Filled.Delete, stringResource(R.string.review_delete), "review-delete") { onDelete(photo, index) }
            ActionSlot(Icons.AutoMirrored.Filled.KeyboardArrowRight, stringResource(R.string.review_next), "review-next", enabled = index < photos.size - 1) {
                scope.launch { pager.animateScrollToPage(index + 1) }
            }
        }
    }
    if (showInfo) InfoSheet(lib, photo) { showInfo = false }
    if (confirmRevert) {
        @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
        AlertDialog(onDismissRequest = { confirmRevert = false },
            modifier = Modifier.semantics { testTagsAsResourceId = true }.testTag("review-revert-dialog"),
            text = { Text(stringResource(R.string.review_revert_question)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmRevert = false
                    EditFlow.revert(context, lib, photo, launchSender, scope) { error ->
                        problem = error
                        reloadToken++
                        onChanged(photo)
                    }
                }, modifier = Modifier.testTag("review-revert-confirm")) { Text(stringResource(R.string.review_revert), color = ReviewRed) }
            },
            dismissButton = { TextButton(onClick = { confirmRevert = false }) { Text(stringResource(R.string.cancel)) } })
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.ActionSlot(icon: ImageVector, label: String, tag: String, enabled: Boolean = true,
                                                                  tint: Color = th.text, onClick: () -> Unit) {
    Column(Modifier.weight(1f).heightIn(min = 48.dp).clickable(enabled = enabled, onClick = onClick)
        .semantics { contentDescription = label }.testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Icon(icon, null, tint = if (enabled) tint else ReviewGrey, modifier = Modifier.size(22.dp))
        FitText(label, Modifier.fillMaxWidth().padding(horizontal = 1.dp), color = if (enabled) th.text else ReviewGrey, maxSp = 11f, minSp = 7f)
    }
}

/**
 * A photo fitted to the space, or at 100 % (one photo pixel per screen pixel) in a scroll area opening on the centre.
 * At 100 % only the part around what is on screen is decoded (about four screens), so a 50 MP photo needs no more
 * memory than a 12 MP one.
 */
@Composable
internal fun ReviewImage(lib: ReviewLibrary, p: ReviewPhoto, fullSize: Boolean, reloadToken: Int = 0, modifier: Modifier = Modifier,
                         blink: Boolean = false) {
    BoxWithConstraints(modifier.background(th.background).clip(RoundedCornerShape(0.dp)), contentAlignment = Alignment.Center) {
        val density = LocalDensity.current
        val wPx = with(density) { maxWidth.roundToPx() }; val hPx = with(density) { maxHeight.roundToPx() }
        if (fullSize) {
            FullSizeImage(lib, p, wPx, hPx, reloadToken)
        } else {
            var bmp by remember(p.id, reloadToken) { mutableStateOf<Bitmap?>(null) }
            var failed by remember(p.id, reloadToken) { mutableStateOf(false) }
            LaunchedEffect(p.id, reloadToken, wPx, hPx) {
                val b = withContext(Dispatchers.IO) {
                    try {
                        lib.fitted(p, maxOf(wPx, hPx, 1))
                    } catch (e: OutOfMemoryError) {
                        DiagnosticsLog.error("review.load_failed", mapOf("code" to "REVIEW_OUT_OF_MEMORY", "photo" to ReviewRules.ref(p.id), "what" to "fit"))
                        null
                    } catch (e: Exception) {
                        DiagnosticsLog.error("review.load_failed", mapOf("code" to "REVIEW_LOAD_FAILED", "photo" to ReviewRules.ref(p.id), "what" to "fit"), e)
                        null
                    }
                }
                bmp = b; failed = b == null
            }
            val b = bmp
            when {
                b != null -> {
                    Image(b.asImageBitmap(), null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize().testTag("review-image-fitted"))
                    if (blink) BlownBlinkOverlay(p, b)
                }
                failed -> Text(stringResource(R.string.photo_not_loaded), color = th.text, textAlign = TextAlign.Center, modifier = Modifier.padding(16.dp))
                else -> CircularProgressIndicator(color = th.text)
            }
        }
    }
}

/**
 * Blinking blown areas (Design/Zebras-And-Blinkies.md, BlownBlink in ZebraLevel.kt): the shown photo's pixels at or over
 * the phone's zebra level, red, on for half a second and off for half a second. The mask is made once per photo from
 * a copy at most 480 px on its long side (cheap; never per frame), and logged with the share it marks.
 */
@Composable
private fun BlownBlinkOverlay(p: ReviewPhoto, shown: Bitmap) {
    val context = LocalContext.current
    val level = remember { SettingsStore.load(context).zebraLevel }
    var mask by remember(p.id, shown) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(p.id, shown, level) {
        mask = withContext(Dispatchers.Default) {
            val k = minOf(1f, 480f / maxOf(shown.width, shown.height))
            val small = Bitmap.createScaledBitmap(shown, maxOf(1, (shown.width * k).toInt()), maxOf(1, (shown.height * k).toInt()), true)
            val px = IntArray(small.width * small.height)
            small.getPixels(px, 0, small.width, 0, 0, small.width, small.height)
            val m = BlownBlink.mask(px, small.width, small.height, level)
            DiagnosticsLog.info("review.blink", mapOf("code" to "REVIEW_BLINK", "photo" to ReviewRules.ref(p.id), "line" to String.format(java.util.Locale.US,
                "review: blinking blown areas, %.2f%% of the photo at or over the %d %% zebra level (%d of 255)", m.share * 100, level, ZebraLevel.threshold(level))))
            if (m.share == 0.0) null else {
                val red = IntArray(px.size) { if (m.marked[it]) 0xD0FF0000.toInt() else 0 }
                Bitmap.createBitmap(red, small.width, small.height, Bitmap.Config.ARGB_8888)
            }
        }
    }
    var on by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) { while (true) { kotlinx.coroutines.delay(BlownBlink.BLINK_MS); on = !on } }
    mask?.let { m ->
        Image(m.asImageBitmap(), null, contentScale = ContentScale.Fit, filterQuality = FilterQuality.None,
            modifier = Modifier.fillMaxSize().alpha(if (on) 1f else 0f).testTag("review-blink"))
    }
}

@Composable
private fun FullSizeImage(lib: ReviewLibrary, p: ReviewPhoto, viewW: Int, viewH: Int, reloadToken: Int) {
    val density = LocalDensity.current
    var decoder by remember(p.id, reloadToken) { mutableStateOf<ReviewLibrary.RegionSource?>(null) }
    var failed by remember(p.id, reloadToken) { mutableStateOf(false) }
    var region by remember(p.id, reloadToken) { mutableStateOf<Pair<PxRect, Bitmap>?>(null) }
    val hs = rememberScrollState(); val vs = rememberScrollState()

    DisposableEffect(p.id, reloadToken) {
        onDispose {
            val d = decoder
            decoder = null
            d?.close()
        }
    }
    LaunchedEffect(p.id, reloadToken) {
        val d = withContext(Dispatchers.IO) { lib.regionSource(p) }
        if (d == null || d.shownWidth <= 0 || d.shownHeight <= 0) { d?.close(); failed = true; return@LaunchedEffect }
        decoder = d
    }
    // The size from the file itself (the gallery's figures can lag behind an edit).
    val shownW = decoder?.shownWidth ?: p.shownWidth; val shownH = decoder?.shownHeight ?: p.shownHeight
    // Open on the centre once the scroll range is known.
    LaunchedEffect(p.id, reloadToken, hs.maxValue, vs.maxValue) {
        if (hs.value == 0 && vs.value == 0) { hs.scrollTo(hs.maxValue / 2); vs.scrollTo(vs.maxValue / 2) }
    }
    LaunchedEffect(decoder, viewW, viewH) {
        val d = decoder ?: return@LaunchedEffect
        val shownW = d.shownWidth; val shownH = d.shownHeight
        snapshotFlow { hs.value to vs.value }.collectLatest { (x, y) ->
            val view = ReviewGeometry.viewport(x, y, viewW, viewH, shownW, shownH)
            if (view.width <= 0 || view.height <= 0) return@collectLatest
            val have = region?.first
            if (have != null && have.contains(view)) return@collectLatest
            val want = ReviewGeometry.regionFor(view, shownW, shownH)
            val t0 = android.os.SystemClock.elapsedRealtime()
            val b = withContext(Dispatchers.IO) {
                try {
                    lib.decodeRegion(d, want)
                } catch (e: OutOfMemoryError) {
                    DiagnosticsLog.error("review.load_failed", mapOf("code" to "REVIEW_OUT_OF_MEMORY", "photo" to ReviewRules.ref(p.id), "what" to "100 %"))
                    null
                } catch (e: Exception) {
                    // Also a decoder closed while leaving the 100 % view (IllegalStateException): nothing to show then.
                    DiagnosticsLog.warn("review.region_failed", mapOf("photo" to ReviewRules.ref(p.id), "exception" to e.javaClass.simpleName))
                    null
                }
            }
            if (b != null) {
                region = want to b
                DiagnosticsLog.info("review.load", mapOf("photo" to ReviewRules.ref(p.id), "what" to "100 % region",
                    "px" to "${b.width}x${b.height}", "of" to "${shownW}x$shownH", "ms" to android.os.SystemClock.elapsedRealtime() - t0))
            } else if (region == null) failed = true
        }
    }
    if (failed) {
        Text(stringResource(R.string.photo_not_loaded), color = th.text, textAlign = TextAlign.Center, modifier = Modifier.padding(16.dp))
        return
    }
    Box(Modifier.fillMaxSize().horizontalScroll(hs).verticalScroll(vs).testTag("review-image-full")) {
        Box(Modifier.size(with(density) { shownW.toDp() }, with(density) { shownH.toDp() })) {
            region?.let { (r, b) ->
                Image(b.asImageBitmap(), null, contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.None,
                    modifier = Modifier.offset { IntOffset(r.l, r.t) }.size(with(density) { r.width.toDp() }, with(density) { r.height.toDp() }))
            }
        }
    }
    if (region == null) CircularProgressIndicator(color = th.text)
}

// ---- Compare ---------------------------------------------------------------------------------------------------

@Composable
private fun CompareScreen(lib: ReviewLibrary, pair: List<ReviewPhoto>, onBack: () -> Unit) {
    var fullSize by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().testTag("review-compare-view")) {
        ReviewTopBar(stringResource(R.string.review_compare), left = {
            BarIconButton(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.review_back), "review-back", onClick = onBack)
        }, right = {
            BarTextButton(stringResource(if (fullSize) R.string.fit else R.string.review_zoom_100), "review-zoom", maxWidth = 84.dp) {
                fullSize = !fullSize
                DiagnosticsLog.info("review.compare_zoom", mapOf("full_size" to fullSize))
            }
        })
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val wide = maxWidth >= maxHeight
            val layout = when { pair.size == 4 -> "2 by 2"; wide -> "side by side"; else -> "stacked" }
            LaunchedEffect(Unit) {
                if (pair.size in 2..4) DiagnosticsLog.info("review.compare_shown", mapOf("photos" to pair.size, "layout" to layout,
                    "a" to ReviewRules.ref(pair[0].id), "b" to ReviewRules.ref(pair[1].id)))
                else DiagnosticsLog.error("review.compare_shown", mapOf("code" to "REVIEW_COMPARE_MISSING", "photos" to pair.size))
            }
            @Composable fun cell(i: Int, m: Modifier) = ReviewImage(lib, pair[i], fullSize, modifier = m.fillMaxSize().testTag("review-compare-$i"))
            if (pair.size == 4) Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                for (row in 0..1) Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    cell(row * 2, Modifier.weight(1f)); cell(row * 2 + 1, Modifier.weight(1f))
                }
            } else if (wide) Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                pair.indices.forEach { i -> cell(i, Modifier.weight(1f)) }
            } else Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                pair.indices.forEach { i -> cell(i, Modifier.weight(1f)) }
            }
        }
    }
}

// ---- Info ------------------------------------------------------------------------------------------------------

@Composable
private fun InfoSheet(lib: ReviewLibrary, p: ReviewPhoto, onDone: () -> Unit) {
    val context = LocalContext.current
    var info by remember(p.id) { mutableStateOf<ReviewLibrary.Info?>(null) }
    var problem by remember(p.id) { mutableStateOf<String?>(null) }
    LaunchedEffect(p.id) {
        val r = withContext(Dispatchers.IO) { runCatching { lib.info(p) } }
        r.onSuccess { info = it }.onFailure { e ->
            problem = context.getString(R.string.review_info_failed,
                DiagnosticsLog.error("review.info_failed", mapOf("code" to "REVIEW_INFO_FAILED", "photo" to ReviewRules.ref(p.id)), e))
        }
    }
    BackHandler(onBack = onDone)
    Column(Modifier.fillMaxSize().background(ReviewBg).testTag("review-info-sheet")) {
        ReviewTopBar(stringResource(R.string.review_info), left = { Spacer(Modifier.width(44.dp)) }, right = {
            BarTextButton(stringResource(R.string.done), "review-info-done", onClick = onDone)
        })
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 8.dp)) {
            problem?.let { Text(it, color = ReviewRed, fontSize = 13.sp) }
            val i = info
            if (i == null && problem == null) CircularProgressIndicator(color = th.text, modifier = Modifier.align(Alignment.CenterHorizontally))
            if (i != null) {
                val locale = java.util.Locale.getDefault()
                InfoSection(stringResource(R.string.review_info_photo))
                InfoRow(stringResource(R.string.review_taken),
                    java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.MEDIUM, locale).format(java.util.Date(p.takenMs)))
                InfoRow(stringResource(R.string.review_size), stringResource(R.string.review_size_px, p.shownWidth, p.shownHeight))
                InfoRow(stringResource(R.string.review_edited), stringResource(if (i.edited) R.string.review_yes else R.string.review_no), "review-info-edited")

                InfoSection(stringResource(R.string.review_setup_record))
                i.record.caption?.let { Text(it, color = th.text, fontSize = 14.sp, modifier = Modifier.padding(vertical = 4.dp).testTag("review-info-caption")) }
                if (!i.record.hasSetup) {
                    Text(stringResource(R.string.review_no_setup), color = ReviewGrey, fontSize = 14.sp, modifier = Modifier.testTag("review-info-no-setup"))
                } else {
                    i.record.setupRows.forEach { (k, v) -> InfoRow(k, v) }
                    i.record.framing.forEach { Text(it, color = th.text, fontSize = 14.sp, modifier = Modifier.padding(vertical = 2.dp)) }
                }

                InfoSection(stringResource(R.string.review_location))
                val geo = i.record.geoFields
                val heading = ReviewFormat.field(geo["aimHeadingDeg"], 0, locale)
                val elevation = geo["aimElevationDeg"]?.toDoubleOrNull()
                if (i.position == null && heading == null && elevation == null) {
                    Text(stringResource(R.string.review_no_location), color = ReviewGrey, fontSize = 14.sp, modifier = Modifier.testTag("review-info-no-location"))
                }
                i.position?.let { pos ->
                    InfoRow(stringResource(R.string.review_position), ReviewFormat.position(pos, locale), "review-info-position")
                    pos.altitudeM?.let { InfoRow(stringResource(R.string.review_altitude), stringResource(R.string.review_altitude_m, ReviewFormat.fixed(it, 0, locale))) }
                    // The small map, as the iPhone's (tiles load only now, while Info is open).
                    ReviewInfoMap(p.id, pos, p.takenMs, geo)
                }
                heading?.let {
                    InfoRow(stringResource(R.string.review_direction), stringResource(
                        if (geo["aimHeadingReference"] == "true") R.string.review_direction_true else R.string.review_direction_magnetic, it))
                }
                elevation?.let {
                    InfoRow(stringResource(R.string.review_elevation), stringResource(if (it >= 0) R.string.review_elevation_up else R.string.review_elevation_down,
                        ReviewFormat.fixed(kotlin.math.abs(it), 1, locale)))
                }
                // The rest of the recorded detail (accuracy, times, calibration), as recorded.
                geo.filterKeys { it !in setOf("aimHeadingDeg", "aimElevationDeg", "aimHeadingReference") }.toSortedMap().forEach { (k, v) ->
                    InfoRow(k, v, small = true)
                }
                i.position?.let { pos ->
                    BarTextButton(stringResource(R.string.review_show_map), "review-info-map") {
                        try {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(ReviewFormat.mapUri(pos))))
                            DiagnosticsLog.info("review.map", mapOf("photo" to ReviewRules.ref(p.id)))
                        } catch (e: ActivityNotFoundException) {
                            problem = context.getString(R.string.review_open_failed,
                                DiagnosticsLog.error("review.map_failed", mapOf("code" to "REVIEW_NO_APP", "photo" to ReviewRules.ref(p.id)), e))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun InfoSection(title: String) {
    Text(title.uppercase(), color = ReviewGrey, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 14.dp, bottom = 4.dp))
}

@Composable
private fun InfoRow(name: String, value: String, tag: String? = null, small: Boolean = false) {
    val size = if (small) 12.sp else 14.sp
    Row(Modifier.fillMaxWidth().padding(vertical = 3.dp)) {
        Text(name, color = if (small) ReviewGrey else th.text, fontSize = size, modifier = Modifier.weight(0.45f).padding(end = 8.dp))
        Text(value, color = if (small) ReviewGrey else th.text, fontSize = size, textAlign = TextAlign.End,
            modifier = Modifier.weight(0.55f).let { if (tag != null) it.testTag(tag) else it })
    }
}
