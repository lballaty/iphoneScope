// File: android/app/src/main/java/com/searchingfool/justscope/ReviewRoot.kt
// Description: The review module's screens (counterpart of the iPhone app's Review/ReviewRootView.swift and
//              ReviewPhotoView.swift, branch release/build6), fitting a 320 dp wide phone in Czech:
//              - ReviewRoot: the entry point. A grid of thumbnails from Recent (as the iPhone: photos taken in the
//                last 24 hours; asks once for photo access, without it only the app's own), the justScope album
//                (Pictures/justScope) or All photos. Tap a photo to open it; "Compare" picks two; rejected photos are marked and
//                "Delete rejected (n)" deletes them together (the system asks to confirm). Done closes it.
//              - The photo view: whole or 100 % (one photo pixel per screen pixel, scrollable, opening on the
//                centre, decoded region by region so any photo size fits in memory), previous/next by swipe or
//                buttons, Flag (the gallery's Favourite), Reject (kept by the app), Info (setup record, location
//                and direction, with a small OpenStreetMap map, ReviewMap.kt), Delete, Edit, Share, Open in Gallery, Compare with next, Revert to Original.
//              - Compare: two photos side by side (stacked on a tall screen), each fitted or at 100 %.
//              Every step logs a "review.*" line (DiagnosticsLog); failures are shown with their log reference.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb review worker, android-review)
// Created: 2026-12-24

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
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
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

internal val ReviewBg = Color.Black
internal val ReviewBar = Color(0xFF1C1C1E)
internal val ReviewAccent = Color(0xFFFFCC00)
internal val ReviewGrey = Color(0xFF8E8E93)
internal val ReviewRed = Color(0xFFFF453A)

private sealed class ReviewRoute {
    object Grid : ReviewRoute()
    data class Photo(val index: Int) : ReviewRoute()
    data class Compare(val a: Long, val b: Long) : ReviewRoute()
    data class Edit(val photo: ReviewPhoto) : ReviewRoute()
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
    var comparing by remember { mutableStateOf(ComparePick()) }
    var compareMode by remember { mutableStateOf(false) }
    var pendingStart by remember { mutableStateOf(startUri) }
    val arrivals by ReviewSession.arrivals.collectAsState()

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

    /** Deletes [list] through the system's confirmation; [after] runs when they were deleted. */
    fun delete(list: List<ReviewPhoto>, after: () -> Unit = {}) {
        if (list.isEmpty()) return
        val sender = try { lib.deleteRequest(list) } catch (e: Exception) {
            problem = context.getString(R.string.review_delete_failed,
                DiagnosticsLog.error("review.delete_failed", mapOf("code" to "REVIEW_DELETE_FAILED", "photos" to list.size), e))
            return
        }
        launchSender(sender) { ok ->
            if (ok) {
                lib.deleted(list)
                val gone = list.map { it.id }.toSet()
                photos = photos.filter { it.id !in gone }
                rejectVersion++
                after()
            } else {
                DiagnosticsLog.info("review.delete_cancelled", mapOf("photos" to list.size))
            }
        }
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

    BackHandler {
        when (val r = route) {
            ReviewRoute.Grid -> if (compareMode) { compareMode = false; comparing = ComparePick() } else close()
            is ReviewRoute.Edit -> route = ReviewRoute.Photo(photos.indexOfFirst { it.id == r.photo.id }.coerceAtLeast(0))
            else -> route = ReviewRoute.Grid
        }
    }

    Box(Modifier.fillMaxSize().background(ReviewBg).systemBarsPadding().testTag("review-root")) {
        when (val r = route) {
            ReviewRoute.Grid -> BrowserScreen(
                lib = lib, source = source, onSource = {
                    source = it; photos = emptyList(); loaded = false
                    DiagnosticsLog.info("review.source", mapOf("source" to it.logName))
                },
                photos = photos, loaded = loaded, access = access, problem = problem, rejectVersion = rejectVersion,
                compareMode = compareMode, picked = comparing.picked,
                onClose = ::close,
                onCompareMode = { on -> compareMode = on; comparing = ComparePick() },
                onTap = { i, p ->
                    if (!compareMode) route = ReviewRoute.Photo(i) else {
                        val (next, pair) = comparing.tap(p.id)
                        comparing = next
                        if (pair != null) {
                            DiagnosticsLog.info("review.compare", mapOf("a" to ReviewRules.ref(pair.first), "b" to ReviewRules.ref(pair.second)))
                            compareMode = false
                            route = ReviewRoute.Compare(pair.first, pair.second)
                        }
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
                lib = lib, photos = photos, start = r.index, rejectVersion = rejectVersion, launchSender = launchSender,
                onBack = { route = ReviewRoute.Grid },
                onFlag = ::flag,
                onReject = { p -> lib.setRejected(p, !lib.rejects.isRejected(p.id)); rejectVersion++ },
                onDelete = { p, index ->
                    delete(listOf(p)) {
                        val next = ReviewRules.indexAfterDelete(index, photos.size)
                        route = if (next == null) ReviewRoute.Grid else ReviewRoute.Photo(next)
                    }
                },
                onEdit = { p -> route = ReviewRoute.Edit(p) },
                onCompare = { a, b ->
                    DiagnosticsLog.info("review.compare", mapOf("a" to ReviewRules.ref(a), "b" to ReviewRules.ref(b), "with" to "next"))
                    route = ReviewRoute.Compare(a, b)
                },
                onChanged = { p -> refresh(p, again = true) },
            )
            is ReviewRoute.Compare -> CompareScreen(lib, photos.filter { it.id == r.a } + photos.filter { it.id == r.b }) { route = ReviewRoute.Grid }
            is ReviewRoute.Edit -> ReviewEditScreen(lib, r.photo, launchSender) { saved ->
                if (saved) refresh(r.photo, again = true)
                route = ReviewRoute.Photo(photos.indexOfFirst { it.id == r.photo.id }.coerceAtLeast(0))
            }
        }
    }
}

// ---- Shared pieces ---------------------------------------------------------------------------------------------

/** One line of text that shrinks (down to [minSp]) until it fits, like the iPhone's minimumScaleFactor. */
@Composable
internal fun FitText(text: String, modifier: Modifier = Modifier, color: Color = Color.White, maxSp: Float = 13f, minSp: Float = 7f,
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
internal fun BarTextButton(label: String, tag: String, enabled: Boolean = true, color: Color = ReviewAccent,
                           maxWidth: androidx.compose.ui.unit.Dp = 110.dp, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 44.dp).widthIn(max = maxWidth).clip(RoundedCornerShape(8.dp))
        .clickable(enabled = enabled, onClick = onClick).padding(horizontal = 8.dp).testTag(tag), contentAlignment = Alignment.Center) {
        FitText(label, color = if (enabled) color else ReviewGrey, maxSp = 15f, minSp = 9f)
    }
}

@Composable
internal fun BarIconButton(icon: ImageVector, label: String, tag: String, enabled: Boolean = true, tint: Color = Color.White, onClick: () -> Unit) {
    Box(Modifier.size(44.dp).clip(RoundedCornerShape(22.dp)).clickable(enabled = enabled, onClick = onClick).testTag(tag),
        contentAlignment = Alignment.Center) {
        Icon(icon, label, tint = if (enabled) tint else ReviewGrey)
    }
}

/** A centred message (empty source, no access, failure) with optional buttons. */
@Composable
private fun ReviewMessage(title: String, text: String?, tag: String, buttons: @Composable () -> Unit = {}) {
    Column(Modifier.fillMaxSize().padding(24.dp).testTag(tag), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        if (text != null) Text(text, color = ReviewGrey, fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp))
        Spacer(Modifier.height(12.dp))
        buttons()
    }
}

// ---- Browser ---------------------------------------------------------------------------------------------------

@Composable
private fun BrowserScreen(
    lib: ReviewLibrary, source: ReviewSource, onSource: (ReviewSource) -> Unit, photos: List<ReviewPhoto>, loaded: Boolean,
    access: ReviewAccess, problem: String?, rejectVersion: Int, compareMode: Boolean, picked: List<Long>,
    onClose: () -> Unit, onCompareMode: (Boolean) -> Unit, onTap: (Int, ReviewPhoto) -> Unit, onDeleteRejected: () -> Unit,
    onReload: () -> Unit, onAllowAccess: () -> Unit, onOpenSettings: () -> Unit,
) {
    var menu by remember { mutableStateOf(false) }
    @Suppress("UNUSED_EXPRESSION") rejectVersion   // read so a reject change redraws the marks
    val rejected = lib.rejects.rejectedAmong(photos)
    Column(Modifier.fillMaxSize()) {
        ReviewTopBar(stringResource(R.string.review_title), left = {
            BarTextButton(stringResource(R.string.done), "review-close", onClick = onClose)
        }, right = {
            if (compareMode) BarTextButton(stringResource(R.string.cancel), "review-compare-cancel") { onCompareMode(false) }
            else BarTextButton(stringResource(R.string.review_compare), "review-compare", enabled = photos.size >= 2) { onCompareMode(true) }
            Box {
                BarIconButton(Icons.Default.MoreVert, stringResource(R.string.review_more), "review-more") { menu = true }
                // A popup is its own window: the test names must be switched on again inside it.
                @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false },
                    modifier = Modifier.semantics { testTagsAsResourceId = true }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_delete_rejected, rejected.size)) },
                        enabled = rejected.isNotEmpty(), modifier = Modifier.testTag("review-delete-rejected"),
                        onClick = { menu = false; onDeleteRejected() })
                    DropdownMenuItem(text = { Text(stringResource(R.string.review_reload)) }, modifier = Modifier.testTag("review-reload"),
                        onClick = { menu = false; onReload() })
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
                    .background(if (s == source) Color(0xFF48484A) else Color.Transparent)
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
        if (problem != null) {
            Text(problem, color = ReviewRed, fontSize = 13.sp, modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 4.dp)
                .testTag("review-problem"))
        }
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when {
                source == ReviewSource.LIBRARY && access == ReviewAccess.NOT_ALLOWED ->
                    ReviewMessage(stringResource(R.string.review_no_access), stringResource(R.string.review_no_access_text), "review-no-access") {
                        BarTextButton(stringResource(R.string.review_allow_access), "review-allow-access", onClick = onAllowAccess)
                        BarTextButton(stringResource(R.string.review_open_settings), "review-open-settings", onClick = onOpenSettings)
                    }
                !loaded -> CircularProgressIndicator(Modifier.align(Alignment.Center), color = Color.White)
                photos.isEmpty() && problem == null -> ReviewMessage(stringResource(R.string.review_no_photos), stringResource(when (source) {
                    ReviewSource.RECENT -> R.string.review_empty_recent
                    ReviewSource.ALBUM -> R.string.review_empty_album
                    ReviewSource.LIBRARY -> R.string.review_empty_library
                }), "review-empty")
                else -> LazyVerticalGrid(GridCells.Adaptive(92.dp), Modifier.fillMaxSize().padding(3.dp).testTag("review-grid"),
                    horizontalArrangement = Arrangement.spacedBy(3.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    itemsIndexed(photos, key = { _, p -> p.id }) { i, p ->
                        Thumbnail(lib, p, i, rejected = lib.rejects.isRejected(p.id), picked = p.id in picked) { onTap(i, p) }
                    }
                }
            }
        }
        if (compareMode) {
            Text(stringResource(if (picked.size == 1) R.string.review_pick_one_more else R.string.review_pick_two), color = Color.White,
                fontSize = 13.sp, textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().background(ReviewBar).padding(10.dp).testTag("review-compare-hint"))
        }
    }
}

@Composable
private fun Thumbnail(lib: ReviewLibrary, p: ReviewPhoto, index: Int, rejected: Boolean, picked: Boolean, onClick: () -> Unit) {
    var bmp by remember(p.id) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(p.id) { bmp = withContext(Dispatchers.IO) { lib.thumbnail(p, 256) } }
    val states = listOfNotNull(
        stringResource(R.string.review_cell, index + 1),
        if (p.favorite) stringResource(R.string.review_state_flagged) else null,
        if (rejected) stringResource(R.string.review_state_rejected) else null,
        if (picked) stringResource(R.string.review_state_picked) else null,
    ).joinToString(", ")
    Box(Modifier.aspectRatio(1f).background(Color(0x26FFFFFF)).clickable(onClick = onClick)
        .semantics { contentDescription = states }.testTag("review-cell-$index")) {
        bmp?.let {
            Image(it.asImageBitmap(), null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().alpha(if (rejected) 0.55f else 1f))
        }
        Row(Modifier.align(Alignment.TopEnd).padding(3.dp)) {
            if (p.favorite) Icon(Icons.Filled.Star, null, tint = ReviewAccent, modifier = Modifier.size(16.dp))
            if (rejected) Icon(Icons.Filled.Close, null, tint = Color.White,
                modifier = Modifier.size(16.dp).clip(RoundedCornerShape(8.dp)).background(ReviewRed))
        }
        if (picked) Box(Modifier.fillMaxSize().border(4.dp, ReviewAccent))
    }
}

// ---- Photo view ------------------------------------------------------------------------------------------------

@Composable
private fun PhotoScreen(
    lib: ReviewLibrary, photos: List<ReviewPhoto>, start: Int, rejectVersion: Int, launchSender: SenderLauncher,
    onBack: () -> Unit, onFlag: (ReviewPhoto) -> Unit, onReject: (ReviewPhoto) -> Unit, onDelete: (ReviewPhoto, Int) -> Unit,
    onEdit: (ReviewPhoto) -> Unit, onCompare: (Long, Long) -> Unit, onChanged: (ReviewPhoto) -> Unit,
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
    var showInfo by remember { mutableStateOf(false) }
    var holdDetails by remember { mutableStateOf(false) }   // press and hold: setup details while held
    var menu by remember { mutableStateOf(false) }
    var confirmRevert by remember { mutableStateOf(false) }
    var reloadToken by remember { mutableIntStateOf(0) }
    var problem by remember { mutableStateOf<String?>(null) }
    @Suppress("UNUSED_EXPRESSION") rejectVersion
    val rejected = lib.rejects.isRejected(photo.id)
    val edited = remember(photo.id, reloadToken) { lib.originals.hasOriginal(photo.id) }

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
            BarTextButton(stringResource(if (fullSize) R.string.fit else R.string.review_zoom_100), "review-zoom", maxWidth = 84.dp) {
                fullSize = !fullSize
                DiagnosticsLog.info("review.zoom", mapOf("photo" to ReviewRules.ref(photo.id), "full_size" to fullSize))
            }
            BarTextButton(stringResource(R.string.review_edit), "review-edit", maxWidth = 84.dp) { onEdit(photo) }
            Box {
                BarIconButton(Icons.Default.MoreVert, stringResource(R.string.review_more), "review-photo-more") { menu = true }
                // A popup is its own window: the test names must be switched on again inside it.
                @OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false },
                    modifier = Modifier.semantics { testTagsAsResourceId = true }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.share)) }, modifier = Modifier.testTag("review-share"), onClick = {
                        menu = false
                        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("image/jpeg")
                            .putExtra(Intent.EXTRA_STREAM, Uri.parse(photo.uri)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null), "share")
                    })
                    DropdownMenuItem(text = { Text(stringResource(R.string.open_gallery)) }, modifier = Modifier.testTag("review-gallery"), onClick = {
                        menu = false
                        startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse(photo.uri), "image/*")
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
        Box(Modifier.weight(1f).fillMaxWidth()) {
            HorizontalPager(pager, Modifier.fillMaxSize().pressAndHold(stringResource(R.string.hold_action_details), enabled = !fullSize,
                onRelease = { holdDetails = false }, accessibilityAction = { showInfo = true }) { logReviewHold(photo); holdDetails = true },
                userScrollEnabled = !fullSize, key = { photos[it].id }) { page ->
                ReviewImage(lib, photos[page], fullSize = fullSize && page == index, reloadToken = reloadToken, modifier = Modifier.fillMaxSize())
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
                tint = if (photo.favorite) ReviewAccent else Color.White) { onFlag(photo) }
            ActionSlot(Icons.Filled.Close, stringResource(if (rejected) R.string.review_keep else R.string.review_reject), "review-reject",
                tint = if (rejected) ReviewRed else Color.White) { onReject(photo) }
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
                                                                  tint: Color = Color.White, onClick: () -> Unit) {
    Column(Modifier.weight(1f).heightIn(min = 48.dp).clickable(enabled = enabled, onClick = onClick)
        .semantics { contentDescription = label }.testTag(tag),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Icon(icon, null, tint = if (enabled) tint else ReviewGrey, modifier = Modifier.size(22.dp))
        FitText(label, Modifier.fillMaxWidth().padding(horizontal = 1.dp), color = if (enabled) Color.White else ReviewGrey, maxSp = 11f, minSp = 7f)
    }
}

/**
 * A photo fitted to the space, or at 100 % (one photo pixel per screen pixel) in a scroll area opening on the centre.
 * At 100 % only the part around what is on screen is decoded (about four screens), so a 50 MP photo needs no more
 * memory than a 12 MP one.
 */
@Composable
internal fun ReviewImage(lib: ReviewLibrary, p: ReviewPhoto, fullSize: Boolean, reloadToken: Int = 0, modifier: Modifier = Modifier) {
    BoxWithConstraints(modifier.background(Color.Black).clip(RoundedCornerShape(0.dp)), contentAlignment = Alignment.Center) {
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
                b != null -> Image(b.asImageBitmap(), null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize().testTag("review-image-fitted"))
                failed -> Text(stringResource(R.string.photo_not_loaded), color = Color.White, textAlign = TextAlign.Center, modifier = Modifier.padding(16.dp))
                else -> CircularProgressIndicator(color = Color.White)
            }
        }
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
        Text(stringResource(R.string.photo_not_loaded), color = Color.White, textAlign = TextAlign.Center, modifier = Modifier.padding(16.dp))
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
    if (region == null) CircularProgressIndicator(color = Color.White)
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
            LaunchedEffect(Unit) {
                if (pair.size == 2) DiagnosticsLog.info("review.compare_shown", mapOf("photos" to 2, "layout" to if (wide) "side by side" else "stacked",
                    "a" to ReviewRules.ref(pair[0].id), "b" to ReviewRules.ref(pair[1].id)))
                else DiagnosticsLog.error("review.compare_shown", mapOf("code" to "REVIEW_COMPARE_MISSING", "photos" to pair.size))
            }
            if (wide) Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                pair.forEachIndexed { i, p -> ReviewImage(lib, p, fullSize, modifier = Modifier.weight(1f).fillMaxSize().testTag("review-compare-$i")) }
            } else Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                pair.forEachIndexed { i, p -> ReviewImage(lib, p, fullSize, modifier = Modifier.weight(1f).fillMaxSize().testTag("review-compare-$i")) }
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
            if (i == null && problem == null) CircularProgressIndicator(color = Color.White, modifier = Modifier.align(Alignment.CenterHorizontally))
            if (i != null) {
                val locale = java.util.Locale.getDefault()
                InfoSection(stringResource(R.string.review_info_photo))
                InfoRow(stringResource(R.string.review_taken),
                    java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.MEDIUM, locale).format(java.util.Date(p.takenMs)))
                InfoRow(stringResource(R.string.review_size), stringResource(R.string.review_size_px, p.shownWidth, p.shownHeight))
                InfoRow(stringResource(R.string.review_edited), stringResource(if (i.edited) R.string.review_yes else R.string.review_no), "review-info-edited")

                InfoSection(stringResource(R.string.review_setup_record))
                i.record.caption?.let { Text(it, color = Color.White, fontSize = 14.sp, modifier = Modifier.padding(vertical = 4.dp).testTag("review-info-caption")) }
                if (!i.record.hasSetup) {
                    Text(stringResource(R.string.review_no_setup), color = ReviewGrey, fontSize = 14.sp, modifier = Modifier.testTag("review-info-no-setup"))
                } else {
                    i.record.setupRows.forEach { (k, v) -> InfoRow(k, v) }
                    i.record.framing.forEach { Text(it, color = Color.White, fontSize = 14.sp, modifier = Modifier.padding(vertical = 2.dp)) }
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
        Text(name, color = if (small) ReviewGrey else Color.White, fontSize = size, modifier = Modifier.weight(0.45f).padding(end = 8.dp))
        Text(value, color = if (small) ReviewGrey else Color(0xFFD1D1D6), fontSize = size, textAlign = TextAlign.End,
            modifier = Modifier.weight(0.55f).let { if (tag != null) it.testTag(tag) else it })
    }
}
