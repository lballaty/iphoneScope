// File: android/app/src/main/java/com/searchingfool/justscope/ReviewFilterPanel.kt
// Description: Review's search-and-filter panel (Design/Review-Select-And-Filter.md section 2): opened from the grid's
//              ⋯ menu, it slides in from the trailing edge (85 % of a phone's width, a 360 dp column on wide screens)
//              over a dimmed grid. Sections (each collapsible, offering only values the photos have, with counts):
//              Search, Date, Kind, Marked, Setup, Exposure (sliders snapped to the values present), Location,
//              Direction, Other, Sort. "Showing X of Y", Clear all and the indexing progress at the top. Fits 320 dp
//              in Czech (chips wrap, labels shrink). The logic lives in ReviewFilter.kt.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter)
// Created: 2026-12-25

package com.searchingfool.justscope

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.RangeSlider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Calendar
import java.util.Locale

/** Everything the panel shows; [onFilter] receives every change (saved at once). */
@Composable
internal fun ReviewFilterPanel(
    visible: Boolean, filter: ReviewFilter, onFilter: (ReviewFilter) -> Unit, options: FilterOptions,
    shown: Int, total: Int, progress: IndexProgress, hereKnown: Boolean, onClose: () -> Unit,
) {
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    Box(Modifier.fillMaxSize()) {
        AnimatedVisibility(visible, enter = fadeIn(), exit = fadeOut()) {
            Box(Modifier.fillMaxSize().background(Color(0x99000000))
                .clickable(remember { MutableInteractionSource() }, indication = null, onClick = onClose).testTag("review-filter-scrim"))
        }
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val panelWidth = if (maxWidth < 600.dp) maxWidth * 0.85f else 360.dp
            AnimatedVisibility(visible, modifier = Modifier.align(Alignment.CenterEnd),
                enter = slideInHorizontally { w -> if (rtl) -w else w }, exit = slideOutHorizontally { w -> if (rtl) -w else w }) {
                Column(Modifier.width(panelWidth).fillMaxHeight().background(ReviewBar).testTag("review-filter-panel")) {
                    ReviewTopBar(stringResource(R.string.review_filter_title), left = {}, right = {
                        BarTextButton(stringResource(R.string.done), "review-filter-done", maxWidth = 96.dp, onClick = onClose)
                    })
                    Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(R.string.review_showing, shown, total), color = Color.White, fontSize = 13.sp,
                            modifier = Modifier.weight(1f).testTag("review-filter-showing"))
                        BarTextButton(stringResource(R.string.review_clear_all), "review-filter-clear", enabled = filter.isActive, maxWidth = 120.dp) {
                            onFilter(filter.cleared())
                        }
                    }
                    if (progress.running) {
                        Text(stringResource(R.string.review_indexing, progress.done, progress.total), color = ReviewGrey, fontSize = 12.sp,
                            modifier = Modifier.padding(horizontal = 12.dp).testTag("review-filter-indexing"))
                    }
                    Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 4.dp)) {
                        FilterSections(filter, onFilter, options, hereKnown)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FilterSections(f: ReviewFilter, onFilter: (ReviewFilter) -> Unit, o: FilterOptions, hereKnown: Boolean) {
    val open = remember { mutableStateMapOf<String, Boolean>() }
    fun <T> toggled(set: Set<T>, v: T) = if (v in set) set - v else set + v
    @Composable fun count(label: String, n: Int?) = if (n == null) label else stringResource(R.string.review_f_with_count, label, n)

    // 1. Search
    Section("search", stringResource(R.string.review_f_search), f.search.isNotBlank(), open, defaultOpen = true) {
        OutlinedTextField(f.search, { onFilter(f.copy(search = it)) }, Modifier.fillMaxWidth().testTag("review-filter-search"),
            placeholder = { Text(stringResource(R.string.review_f_search_hint), fontSize = 13.sp) }, singleLine = true,
            colors = OutlinedTextFieldDefaults.colors(focusedTextColor = Color.White, unfocusedTextColor = Color.White,
                focusedBorderColor = ReviewAccent, unfocusedBorderColor = ReviewGrey, cursorColor = ReviewAccent,
                focusedPlaceholderColor = ReviewGrey, unfocusedPlaceholderColor = ReviewGrey))
    }
    // 2. Date
    Section("date", stringResource(R.string.review_f_date), f.date != null, open) {
        Chips {
            listOf(DateChoice.TODAY to R.string.review_f_today, DateChoice.WEEK to R.string.review_f_week,
                DateChoice.MONTH to R.string.review_f_month, DateChoice.CUSTOM to R.string.review_f_custom).forEach { (d, res) ->
                Chip(stringResource(res), f.date == d, "review-filter-date-${d.name.lowercase()}") {
                    onFilter(if (f.date == d) f.copy(date = null) else f.copy(date = d))
                }
            }
        }
        if (f.date == DateChoice.CUSTOM) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 4.dp)) {
                DateButton(stringResource(R.string.review_f_from), f.fromMs, "review-filter-from") { onFilter(f.copy(fromMs = it)) }
                DateButton(stringResource(R.string.review_f_to), f.toMs, "review-filter-to") { onFilter(f.copy(toMs = it)) }
            }
        }
    }
    // 3. Kind
    val kinds = (o.kinds.keys + f.kinds).sortedBy { it.ordinal }
    Section("kind", stringResource(R.string.review_f_kind), f.kinds.isNotEmpty(), open, defaultOpen = true) {
        if (kinds.isEmpty()) NoneYet() else Chips {
            kinds.forEach { k ->
                Chip(count(kindLabel(k), o.kinds[k]), k in f.kinds, "review-filter-kind-${k.key.lowercase()}") { onFilter(f.copy(kinds = toggled(f.kinds, k))) }
            }
        }
    }
    // 4. Marked
    Section("marked", stringResource(R.string.review_f_marked), f.marks.isNotEmpty(), open, defaultOpen = true) {
        val marks = MarkChoice.entries.filter { (o.marks[it] ?: 0) > 0 || it in f.marks }
        if (marks.isEmpty()) NoneYet() else Chips {
            marks.forEach { m ->
                Chip(count(stringResource(when (m) {
                    MarkChoice.FLAGGED -> R.string.review_f_flagged; MarkChoice.REJECTED -> R.string.review_f_rejected
                    MarkChoice.UNMARKED -> R.string.review_f_unmarked
                }), o.marks[m]), m in f.marks, "review-filter-mark-${m.name.lowercase()}") { onFilter(f.copy(marks = toggled(f.marks, m))) }
            }
        }
    }
    // 5. Setup
    Section("setup", stringResource(R.string.review_f_setup), f.sessions.isNotEmpty() || f.framings.isNotEmpty() || f.configurations.isNotEmpty(), open) {
        val groups = listOf(
            Triple(R.string.review_f_session, o.sessions.keys + f.sessions, "session"),
            Triple(R.string.review_f_framing, o.framings.keys + f.framings, "framing"),
            Triple(R.string.review_f_configuration, o.configurations.keys + f.configurations, "config"),
        )
        if (groups.all { it.second.isEmpty() }) NoneYet()
        groups.forEach { (res, values, key) ->
            if (values.isEmpty()) return@forEach
            SubTitle(stringResource(res))
            Chips {
                values.sortedWith(String.CASE_INSENSITIVE_ORDER).forEachIndexed { i, v ->
                    val (chosen, counts) = when (key) {
                        "session" -> f.sessions to o.sessions; "framing" -> f.framings to o.framings; else -> f.configurations to o.configurations
                    }
                    Chip(count(v, counts[v]), v in chosen, "review-filter-$key-$i") {
                        onFilter(when (key) {
                            "session" -> f.copy(sessions = toggled(f.sessions, v))
                            "framing" -> f.copy(framings = toggled(f.framings, v))
                            else -> f.copy(configurations = toggled(f.configurations, v))
                        })
                    }
                }
            }
        }
    }
    // 6. Exposure
    Section("exposure", stringResource(R.string.review_f_exposure), f.shutter != null || f.iso != null || f.zoom != null, open) {
        val shutter = remember(o.shutters) { RangeSnap(o.shutters) }
        val iso = remember(o.isos) { RangeSnap(o.isos) }
        val zoom = remember(o.zooms) { RangeSnap(o.zooms) }
        if (!shutter.usable && !iso.usable && !zoom.usable) NoneYet()
        SnapSlider(stringResource(R.string.review_f_shutter), shutter, f.shutter, "review-filter-shutter",
            { CameraMath.shutterText(it.toLong()) }) { onFilter(f.copy(shutter = it)) }
        SnapSlider(stringResource(R.string.review_f_iso), iso, f.iso, "review-filter-iso", { it.toInt().toString() }) { onFilter(f.copy(iso = it)) }
        SnapSlider(stringResource(R.string.review_f_zoom), zoom, f.zoom, "review-filter-zoom",
            { String.format(Locale.getDefault(), "%.1f×", it) }) { onFilter(f.copy(zoom = it)) }
    }
    // 7. Location
    Section("location", stringResource(R.string.review_f_location), f.location.isNotEmpty() || f.nearKm != null, open) {
        Chips {
            LocationChoice.entries.filter { (o.location[it] ?: 0) > 0 || it in f.location }.forEach { l ->
                Chip(count(stringResource(if (l == LocationChoice.WITH) R.string.review_f_with_location else R.string.review_f_without_location),
                    o.location[l]), l in f.location, "review-filter-location-${l.name.lowercase()}") { onFilter(f.copy(location = toggled(f.location, l))) }
            }
            if ((o.location[LocationChoice.WITH] ?: 0) > 0 || f.nearKm != null) {
                listOf(1 to R.string.review_f_near_1, 10 to R.string.review_f_near_10).forEach { (km, res) ->
                    Chip(stringResource(res), f.nearKm == km, "review-filter-near-$km") { onFilter(f.copy(nearKm = if (f.nearKm == km) null else km)) }
                }
            }
        }
        if (!hereKnown && f.nearKm != null) Note(stringResource(R.string.review_f_here_unknown), "review-filter-here-unknown")
    }
    // 8. Direction
    Section("direction", stringResource(R.string.review_f_direction), f.compass.isNotEmpty() || f.tilt.isNotEmpty(), open) {
        val compass = Compass.entries.filter { (o.compass[it] ?: 0) > 0 || it in f.compass }
        val tilt = Tilt.entries.filter { (o.tilt[it] ?: 0) > 0 || it in f.tilt }
        if (compass.isEmpty() && tilt.isEmpty()) NoneYet()
        if (compass.isNotEmpty()) Chips {
            compass.forEach { c ->
                Chip(count(compassLabel(c), o.compass[c]), c in f.compass, "review-filter-compass-${c.name.lowercase()}") {
                    onFilter(f.copy(compass = toggled(f.compass, c)))
                }
            }
        }
        if (tilt.isNotEmpty()) Chips {
            tilt.forEach { t ->
                Chip(count(stringResource(when (t) { Tilt.UP -> R.string.review_f_up; Tilt.LEVEL -> R.string.review_f_level; Tilt.DOWN -> R.string.review_f_down }),
                    o.tilt[t]), t in f.tilt, "review-filter-tilt-${t.name.lowercase()}") { onFilter(f.copy(tilt = toggled(f.tilt, t))) }
            }
        }
        if (o.aimScope + o.aimPhone > 0) Note(stringResource(R.string.review_f_aim_source, o.aimScope, o.aimPhone), "review-filter-aim-source")
    }
    // 9. Other
    Section("other", stringResource(R.string.review_f_other), f.other.isNotEmpty(), open) {
        val other = OtherChoice.entries.filter { (o.other[it] ?: 0) > 0 || it in f.other }
        if (other.isEmpty()) NoneYet() else Chips {
            other.forEach { c ->
                Chip(count(stringResource(if (c == OtherChoice.EDITED) R.string.review_f_edited else R.string.review_f_has_raw), o.other[c]),
                    c in f.other, "review-filter-other-${c.name.lowercase()}") { onFilter(f.copy(other = toggled(f.other, c))) }
            }
        }
    }
    // 10. Sort
    Section("sort", stringResource(R.string.review_f_sort), false, open) {
        Chips {
            Chip(stringResource(R.string.review_f_newest), f.sort == SortChoice.NEWEST, "review-filter-sort-newest") { onFilter(f.copy(sort = SortChoice.NEWEST)) }
            Chip(stringResource(R.string.review_f_oldest), f.sort == SortChoice.OLDEST, "review-filter-sort-oldest") { onFilter(f.copy(sort = SortChoice.OLDEST)) }
        }
    }
}

@Composable
internal fun kindLabel(k: PhotoKind): String = stringResource(when (k) {
    PhotoKind.SINGLE -> R.string.mode_single; PhotoKind.BURST -> R.string.mode_burst; PhotoKind.STACK -> R.string.mode_stack
    PhotoKind.LUCKY -> R.string.mode_lucky; PhotoKind.STAR_TRAILS -> R.string.review_f_star_trails; PhotoKind.VIDEO -> R.string.mode_video
    PhotoKind.TIMELAPSE -> R.string.review_f_timelapse
})

@Composable
private fun compassLabel(c: Compass): String = stringResource(when (c) {
    Compass.N -> R.string.review_f_n; Compass.NE -> R.string.review_f_ne; Compass.E -> R.string.review_f_e; Compass.SE -> R.string.review_f_se
    Compass.S -> R.string.review_f_s; Compass.SW -> R.string.review_f_sw; Compass.W -> R.string.review_f_w; Compass.NW -> R.string.review_f_nw
})

/** A collapsible section; open by default when [defaultOpen] or when it has an active filter. */
@Composable
private fun Section(key: String, title: String, active: Boolean, open: MutableMap<String, Boolean>, defaultOpen: Boolean = false,
                    content: @Composable () -> Unit) {
    val isOpen = open[key] ?: (defaultOpen || active)
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable { open[key] = !isOpen }.testTag("review-filter-section-$key"),
        verticalAlignment = Alignment.CenterVertically) {
        Text(title.uppercase(), color = if (active) ReviewAccent else ReviewGrey, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.weight(1f))
        Text(if (isOpen) "▾" else "▸", color = ReviewGrey, fontSize = 14.sp)
    }
    if (isOpen) Column(Modifier.fillMaxWidth().padding(bottom = 8.dp)) { content() }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Chips(content: @Composable () -> Unit) {
    FlowRow(Modifier.fillMaxWidth().padding(vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)) { content() }
}

@Composable
private fun Chip(label: String, selected: Boolean, tag: String, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 36.dp).clip(RoundedCornerShape(18.dp))
        .background(if (selected) ReviewAccent else Color.Transparent)
        .border(1.dp, if (selected) ReviewAccent else ReviewGrey, RoundedCornerShape(18.dp))
        .clickable(onClick = onClick).semantics { this.selected = selected; role = Role.Checkbox }
        .padding(horizontal = 12.dp).testTag(tag), contentAlignment = Alignment.Center) {
        Text(label, color = if (selected) Color.Black else Color.White, fontSize = 13.sp, maxLines = 1)
    }
}

@Composable
private fun SubTitle(text: String) = Text(text, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
    modifier = Modifier.padding(top = 6.dp, bottom = 2.dp))

@Composable
private fun Note(text: String, tag: String) = Text(text, color = ReviewGrey, fontSize = 12.sp, modifier = Modifier.padding(top = 4.dp).testTag(tag))

@Composable
private fun NoneYet() = Text(stringResource(R.string.review_f_none_yet), color = ReviewGrey, fontSize = 12.sp)

/** A two-handle slider whose handles stop only on the values present; hidden with fewer than two values. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SnapSlider(label: String, snap: RangeSnap, value: NumRange?, tag: String, text: (Double) -> String, onChange: (NumRange?) -> Unit) {
    if (!snap.usable) return
    val (a, b) = snap.indices(value)
    var moving by remember(snap.values, value) { mutableStateOf(a.toFloat()..b.toFloat()) }
    val lo = snap.values[moving.start.toInt().coerceIn(0, snap.values.lastIndex)]
    val hi = snap.values[moving.endInclusive.toInt().coerceIn(0, snap.values.lastIndex)]
    Row(Modifier.fillMaxWidth().padding(top = 6.dp)) {
        Text(label, color = Color.White, fontSize = 13.sp, modifier = Modifier.weight(1f))
        Text("${text(lo)} – ${text(hi)}", color = Color(0xFFD1D1D6), fontSize = 13.sp, modifier = Modifier.testTag("$tag-value"))
    }
    RangeSlider(value = moving, onValueChange = { r -> moving = Math.round(r.start).toFloat()..Math.round(r.endInclusive).toFloat() },
        valueRange = 0f..snap.values.lastIndex.toFloat(), steps = (snap.values.size - 2).coerceAtLeast(0),
        onValueChangeFinished = { onChange(snap.rangeOrNull(moving.start.toInt(), moving.endInclusive.toInt())) },
        colors = SliderDefaults.colors(thumbColor = ReviewAccent, activeTrackColor = ReviewAccent, inactiveTrackColor = ReviewGrey),
        modifier = Modifier.fillMaxWidth().testTag(tag))
}

/** "From" / "To" with the chosen day; opens the system's date picker. */
@Composable
private fun DateButton(label: String, ms: Long?, tag: String, onPick: (Long?) -> Unit) {
    val context = LocalContext.current
    val shown = ms?.let { java.text.DateFormat.getDateInstance(java.text.DateFormat.MEDIUM, Locale.getDefault()).format(java.util.Date(it)) } ?: "–"
    Box(Modifier.heightIn(min = 40.dp).clip(RoundedCornerShape(8.dp)).border(1.dp, ReviewGrey, RoundedCornerShape(8.dp))
        .clickable {
            val c = Calendar.getInstance().apply { if (ms != null) timeInMillis = ms }
            try {
                android.app.DatePickerDialog(context, { _, y, m, d ->
                    onPick(Calendar.getInstance().apply { clear(); set(y, m, d, 12, 0) }.timeInMillis)
                }, c.get(Calendar.YEAR), c.get(Calendar.MONTH), c.get(Calendar.DAY_OF_MONTH)).show()
            } catch (e: Exception) {
                DiagnosticsLog.error("review.date_picker_failed", mapOf("code" to "REVIEW_DATE_PICKER_FAILED"), e)
            }
        }.padding(horizontal = 10.dp).testTag(tag), contentAlignment = Alignment.CenterStart) {
        Text("$label: $shown", color = Color.White, fontSize = 13.sp)
    }
}
