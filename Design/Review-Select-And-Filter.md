# Review: choose several photos, search and filter

**File:** Design/Review-Select-And-Filter.md
**Description:** One behaviour for the iPhone and Android Review modules: multi-select (delete, flag, reject, share, compare) and a slide-out search-and-filter panel over each photo's recorded setup. Source of truth for both implementations.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, review-filter)
**Created:** 2026-12-25
**Last Updated:** 2026-12-30
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb, E18): section 1b, the session log
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 J1): ⋯ → Select photos (section 1)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures, 2026-12-26; merged into build 13 2026-12-30): Merge in the iPhone/iPad/Mac select bar (experimental)

Operator, 2026-12-25: "for the photo review when i look at the justscope tab which is photos taken with just scope I should be able to choose those I want to delete - also I should be able to search and filter based on the metadata perhaps using a slideout to configure that".

Today (both phones): delete one photo, or Reject several then "Delete rejected". No multi-select, no search, no filter.

Operator, same day: "maybe a long press can be used here rather than adding a bunch of stuff on the main screen of the photo management part". So: **nothing new on the grid's main screen**; selection starts with a long-press, search and filter live in the existing ⋯ menu.

## 1. Choosing several photos

- Grid (any tab): **long-press a thumbnail** starts select mode with that photo ticked (no Select button).
- **⋯ → Select photos** (build 13, J1; operator 2026-12-30: "multi select in edit menu and multi delete is high priority"): the first row of the grid's ⋯ menu on both phones (iPhone, iPad, Mac and Android) enters the same select mode with **nothing ticked**; taps then tick. It is greyed out when the grid is empty. Decision (lead's worker, for the operator's review): it goes in the existing ⋯ menu, not as a new button on the grid, keeping the 2026-12-25 rule "nothing new on the grid's main screen"; it is first so it is the easiest row to find. The grid's one-time tip names both ways: "Tip: hold a photo, or use ⋯ → Select photos, to choose several." Logged: iPhone "select mode on (⋯ → Select photos), source …, N shown" and `hold.reviewSelect`; Android `review.select_mode` on=true how=menu shown=N. In select mode a tap ticks/unticks (tick mark top-right, dimmed tile); the top bar shows **Select all / Select none / Done**; Back (Android) or Done ends select mode. Outside select mode a tap opens the photo as today.
- **Compare** moves into selection (tick 2–4, tap Compare); the separate Compare button in the iPhone's top bar is removed (also frees width at 320 pt).
- Bottom bar: "**N selected**" with **Delete**, **Flag**, **Reject**, **Share**, **Compare** (enabled for 2–4).
- iPhone/iPad/Mac, experimental (2026-12-26, `feat/mergeexposures`): a sixth button **Merge** (enabled for 2–5; VoiceOver "Merge exposures (experimental)") opens Merge exposures (`Design/Development-Plan.md`, "Merge Exposures"); ⋯ → **Merge exposures (experimental)…** starts select mode with a hint line. Not on Android yet.
- **Delete**: one system confirmation for all (iPhone: PhotoKit's own; Android: `MediaStore.createDeleteRequest`/trash request as Review already uses). Items go to Recently deleted / trash where the system has it. Result message "N photos deleted"; partial failures name the count and carry a log ref.
- Leaving select mode or opening a photo keeps the selection only while in the grid. Selection survives scrolling and filter changes (hidden items stay selected; the bar says "N selected, M hidden by the filter").
- Logged: select mode on/off, counts per action, deletions requested/confirmed/refused (counts only, no names).

## 1b. Session log (plan E18, build 12)

- **Where:** in select mode, **Share** opens a small menu: **Photos** (as before) or **Session log**. One button, so the bar keeps five places and fits 320 pt in Czech. To log a whole outing, filter (for example by session), select all, then Share → Session log.
- **What it makes:** two files shared together, `justScope-log-<first photo's UTC date>-<time>.csv` and `.txt`.
  - **CSV** (one row per photo, oldest first; English column names; UTF-8; RFC 4180 quoting; numbers always with a point): Time (UTC, ISO 8601), File, Session, Framing, Configuration, Mode, Marked (flagged / rejected), Latitude, Longitude, Elevation angle (deg), Bearing (deg).
  - **Text summary** in the phone's language: the number of photos, the time span (local time), how many are flagged, an estimate of places on a 0.001° grid, then one line per photo. Nearby photos on opposite sides of a grid boundary count separately.
- **Privacy:** only what is already in each photo. A photo without a location has empty place cells; if none has one, the summary says the place is only recorded with Record location and direction on.
- **Logged:** counts only (photos, with a place, flagged); a failure to write is an error with code `SESSION_LOG_NOT_WRITTEN` and a message on screen.
- **Tests:** `Tools/ReviewMeasurements/SessionLogCheck` (Mac check: columns, quoting, numbers, order, privacy, summary counts, file name); Android `SessionLogTest`.

## 2. Search and filter (slide-out panel)

- Opened from the existing **⋯** menu: **Search and filter…** (no new button on the grid). The panel slides in from the trailing edge (full height; on narrow phones it covers ~85% of the width; on iPad/Mac a side column).
- While any filter is active, one slim line above the grid: "**Filtered: X of Y  ✕**" — tap the line to reopen the panel, ✕ clears all. With no filter nothing is shown.
- Panel sections (each collapsible; only values that exist in the photos are offered):
  1. **Search** text: matches photo name, session name, framing name, configuration name and the setup fields' text (scope, eyepiece, magnification, adapter, notes). Accent- and case-insensitive (Czech: "zabradli" finds "Zábradlí").
  2. **Date**: Today, This week, This month, Custom from–to.
  3. **Kind**: Single, Burst, Stack, Lucky, Star trails, Video, Timelapse (multi-choice).
  4. **Marked**: Flagged, Rejected, Unmarked (multi-choice).
  5. **Setup**: Session, Framing, Configuration (lists built from the photos, with counts).
  6. **Exposure**: shutter range, ISO range, zoom range (two-handle sliders, snapped to the values present).
  7. **Location**: With location / Without; Near here (radius 1 km / 10 km).
  8. **Direction**: compass sector N, NE, E, SE, S, SW, W, NW and Up / Level / Down (from the recorded aim; "scope" aim when calibrated, else phone camera — the chip says which).
  9. **Other**: Edited, Has RAW.
  10. **Sort**: Newest first / Oldest first.
- Filters combine with AND across sections, OR within a multi-choice section. They persist until cleared (also across app restarts), per device.
- Every text in the app's languages (Android EN + CS; iPhone all its languages, natural Czech); fits 320 pt/dp wide.

## 2b. From the remotes

- **iPhone/iPad remote**: Review runs on whichever device "Save photos on" saves to (existing rule); where it runs, it has all of the above.
- **Android browser remote — operator decision 2026-12-25**: "the browser remote should be able to look at all justscope photos which are either on the remote device or on the phone". This replaces the remote's safety condition 3 ("serve only the last photo", 2026-12-24) for **justScope photos only**:
  - **On the phone**: after pairing, a **Photos** view in the page lists the phone's justScope photos only (never the rest of the gallery; the same album rule as Review). Thumbnails, full view, Download (one or a selection, as files), right-click / touch-hold to select, Delete / Flag / Reject / Share(=download), Search and filter with the same panel and fields (served from the phone's index), "Filtered: X of Y ✕".
  - **On this computer**: option "Also save each photo on this computer" (Edge/Chrome File System Access API: the user picks a folder once; the page keeps the handle in IndexedDB and asks again if permission lapses); every new photo the remote sees is saved there too. The Photos view also lists that folder's justScope photos ("on this computer" badge; their setup read from the file's XMP in the page); Delete on those deletes the PC copy only. Browsers without the API: no folder option, Download still works.
  - Unchanged safety: pairing code, one browser, phone's Disconnect, local subnet only, 10-min idle stop; HTTP only → the page states the connection is not encrypted (own Wi-Fi / phone hotspot); photos are served only to the paired session cookie; every list/download/delete logged with counts (no names).
- Remote controller (global fleet controller) informed: condition 3 changed by the operator.

## 3. Where the metadata comes from

- justScope writes the setup into each photo (XMP: caption + full settings JSON + location/aim fields; video: XMP uuid box on Android, QuickTime/XMP on iPhone). Review reads it once per photo and keeps a small **index** (photo id → fields), updated incrementally when photos are added, edited or deleted; rebuilt on demand from ⋯ → "Rebuild photo index". Photos without a setup record are still listed (date, kind from the name, Marked) and match only those filters.
- Reading is off the main thread, in batches; the grid never waits for it ("Indexing 120 of 410…" in the panel until done). Index size and time logged.

## 4. Tests

- Pure logic (both phones): filter predicate, search normalisation, range snapping, index merge; selection bookkeeping (hidden-selected counts).
- UI (emulator / device suites): select 3, delete with the system dialog (emulator: accept), counts update; filter by Kind + Marked + Search; Clear all; Czech labels at 320 wide.
