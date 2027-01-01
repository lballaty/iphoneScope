# Main-thread load: the build 13 CPU report

**File:** Design/Main-Thread-Load.md
**Description:** Why iOS wrote a CPU use report on the iPhone 12 during the build 13 fast-shutter test, where the CPU went, the fix (camera readouts paced to 5 a second), the always-on main-thread line, and why the device tests keep a CPU report as a FAIL, now labelled apart from crashes.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 cpu report)
**Created:** 2026-12-31
**Last Updated:** 2027-01-01 (second report: the control panel's hidden sizing copies)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 gate2 cpu)

## What happened

Build 13 regression 2 (2026-12-31, iPhone 12 as the camera phone, iPad Air as the remote). iOS wrote
`DigiScope.cpu_resource-2026-12-31-093634.ips`: **90 s of CPU in 166 s (54 % average), over the limit of 50 % over
180 s**, 09:33:40–09:36:25 UTC, action none (the app was not stopped). The window starts at the app's relaunch for the
remote half of the fast-shutter test and covers R05–R14 (8 fast Singles, 2 Bursts, 4 RAW, the adjustment steps, Repeat
with a timelapse) and the controls steps after it. The phone was charging at 100 % and in the **serious** thermal state
the whole time. The device tests counted the report as "1 new crash report".

## Where the CPU went (measured)

Symbolicated with the matching dSYM (UUID 9AC1D8C9-34B6-3AD9-9F9A-A44F17B530FF, the Release build in the regression's
build folder; that folder has since been rebuilt, so later runs must symbolicate during the run, which the harness now
does). The report holds 14 samples (one per 10 gigacycles; 67 lost):

| Samples | Where |
|---|---|
| 3 | Main thread: run loop → UIKit/SwiftUI update cycle → AttributeGraph (view bodies) |
| 7 | SwiftUI/AttributeGraph/CoreFoundation stacks cut short (deep view updates; one in `ProportionalRow.placeSubviews`) |
| 2 | Photo saving (Swift task): `CameraModel.finishAndSave` → `CaptureStamp.stamped` (CaptureGeo.swift:460) and → `PhotoTools.encode` (PhotoTools.swift:88) → ImageIO / Core Image |
| 1 | Frame queue: `CameraModel.handleFrame` → `LiveLuma.upright` (LiveLuma.swift:90) → vImage |
| 1 | MultipeerConnectivity thread |

So about 10 of 14 samples were screen updates, 3 were the photo and frame work the test is meant to exercise.

The app's own 10-second load lines say the same from the other side. Between shots (09:33:39–09:34:01, 09:36:45) the app
used **31–47 % of a core**, while everything the app measures itself (peaking, picture steadiness, remote stream, grey
copy, eyepiece ring) added up to **7–9 %** (for example 09:36:45: 77 × 4.26 + 51 × 2.43 + 35 × 6.4 + 20 × 3.0 + 20 × 0.53
ms = 0.75 s in 10 s). During saves it rose to 77–114 %. The difference is work nothing measured: the main thread.

## Cause

The camera reports ISO, shutter, white-balance gains and lens position through key-value observing as they change,
which in auto exposure and auto white balance is up to every frame (30 a second). Each report hopped to the main thread
and set a published value of `CameraModel` (temperature and tint as well, four or five sets a frame). Every set of a
published value, even an unchanged one, tells SwiftUI to rebuild `CameraScreen`, which builds the full `RemoteState`
snapshot 19 times per pass (`camera.snapshot`), compares it for `onChange` and sends it to the remote (up to 10 a
second). Android already paced the same readouts (`CameraController.readoutCallback`: every 200 ms, set only when
changed).

Inference, not yet measured on a phone: the per-frame rate of these reports. The new log line counts them, so the next
device run measures it.

## Fix

`DigiScope/MainThreadLoad.swift` `ReadoutPacer`, used by the four observers in `CameraModel.observe`: the latest values
are kept under a lock; the first change after a quiet 0.2 s goes to the main thread at once, later ones join one update
at most every 0.2 s (5 a second), and each value is set only when it differs. Manual exposure and manual white balance
still win (checked when the update is applied, as before). Lens moves still drive the Camera Control slider.

Measured on the Mac (Tools/MainThreadLoad/MainThreadLoadCheck): for 10 s of frames at 30 a second with four readouts a
frame, **1200 main-thread updates before, 51 after** (24× fewer); the last value is always applied, within 0.2 s; the
pacer costs **5.6 ns per change**. Why 5 a second: a number read by a person needs no more, Android uses 200 ms, and the
remote's state is sent at most 10 a second anyway.

Not done here (recorded as the next step if the main-thread line still shows a high share): build the snapshot once per
`CameraScreen` pass instead of 19 times.

## Always-on logging

- `main thread [MAIN_THREAD] 30 s: CPU N% of a core (whole app N%), screen updates asked N (N/s), camera readouts N from
  the camera -> N applied (at most 5/s), main queue delay longest N ms, mean N ms, N over 100 ms, N over 1 s (N probes)`,
  every 30 s (every 10 s in test mode). Warning level when the main thread is over 50 % of a core (a provisional budget)
  or a stall happened. Cost: one `thread_info` and one `getrusage` per line, a counter per published change, one
  main-queue probe a second posted from the frame queue (no new timer or wake-up).
- `main thread STALL [MAIN_STALL]: work posted to the main thread waited N ms …` at once when a probe waited over 1 s
  (at most one every 10 s; the rest are counted in the line). The remote's readback replies took ~5.7 s on the hot iPhone
  12; this makes such a wait visible.

## Device tests: a CPU report is labelled, and stays a FAIL

`Tools/DeviceTests/run-all.sh` now splits the new reports: `crash-reports` counts crashes only; `resource-reports` lists
each `*_resource` report (CPU, wake-ups, disk writes), copied from the phone and summarized by
`summarize-resource-report.py`: "CPU use report (not a crash) …: 90 s CPU over 166 s (54%), iOS limit 50% over 180 s,
09:33:40–09:36:25 UTC, action none; 14 samples: screen updates (stack cut short) 7, main thread 3, Swift tasks 2, …;
heaviest app frames (symbolicated): …". `crashlog.sh` no longer counts a CPU report as its deliberate crash.

Decision: **a CPU report stays a FAIL.** The measurement above shows the 54 % was mostly screen-update waste, not the
expected cost of encoding, RAW or the pre-capture buffers, so it is a defect the test should keep catching. If a later
report shows the samples in photo work with the main thread under budget, the decision can be revisited with that
evidence.

## Not yet verified

- On a phone: the iPhone 13 was taken by the operator and the iPhone 12 is shared; no device run was made for this fix.
  Pending: the fast-shutter test both ways with the new build, checking that no CPU report appears, the `[MAIN_THREAD]`
  line's readout counts (how many reports the camera really sends) and main-thread share, and no `[MAIN_STALL]`.
- The harness's copy of a report from the phone (`resource_report_line`, devicectl `systemCrashLogs`) has not run on a
  device; its summary was checked on the real report and on a shortened copy (test-resource-reports.py).

## Second report, build 13 gate part 2 (2027-01-01): the control panel's hidden sizing copies

**What happened.** The build 13 gate (camera-only, iPhone 12, charging, thermal critical most of the run) wrote
`DigiScope.cpu_resource-2027-01-01-110419.ips`: **90 s of CPU over 164 s (55 %)**, 11:01:28–11:04:13 UTC, action none.
run.log puts that window exactly on the camera's fast-shutter test (`shutter-camera_test` 11:01:28, next step 11:04:37).
The readout pacer above was in this build (camera readouts 1–46 from the camera → at most 10 applied per 10 s).

**Where the CPU went (measured).** Symbolicated with the run's own dSYM (UUID 16FAF592-F24B-34A0-BD04-264690A5A73C): 19
samples (66 lost); 9 on the main thread, 8 of them in the UIKit/SwiftUI update cycle → AttributeGraph (view bodies). The
app frames inside it: `ControlPanel.body` → `ControlPanel.tallestTab` → `colourPanel` → `moreButton`;
`ControlPanel.tallestTab` → `shootPanel` → `repeatRow` → `RepeatSettings.shownSummary`; `FitSegments.segmentButton` →
`FitSegmentCheck.floorWidth` → NSString sizing; `ProportionalRow.placeSubviews`. The rest: a Swift task encoding a
photo (`PhotoTools.encode`), the frame queue (`ImageMotionMeter` → `TileCorrelator.shifts`), the log writer.
The app's `[MAIN_THREAD]` lines over the same minutes: the main thread at **36–92 % of a core with only 2.0–5.6 screen
updates asked a second**, so each update cost roughly 100–300 ms of main-thread time.

**Cause.** `tallestTab` keeps the picture from changing size with the tab by laying every tab, in every state that
changes its rows, under the open one, hidden: 9 tab copies plus one Shoot copy per capture mode, about 20 in all. They
were built from the live `RemoteState`, inside `ControlPanel.body`, so every rebuild of the panel (every published
change of the camera model: readouts, capture progress, saves) also rebuilt all of them, and every FitSegments row in
them measured its labels' longest word with UIKit again (`floorWidth`, called from `segmentButton` on every drawing).
The panel's bodies contain closures and bindings, so SwiftUI could never skip them as unchanged.

**Fix.** `PanelSizingTabs` (ControlPanel.swift), an Equatable view drawn with `.equatable()`: the copies are drawn from
`ControlPanel.sizingKey`, the state with the values that change while shooting held still (focus, shutter, ISO, EV,
white balance, counters, progress, readings no tab shows; zoom to the tenth the RAW note prints), and SwiftUI skips them
while the key is equal. None of the held values adds or removes a row: their texts are all one line (lineLimit(1)).
`FitSegmentCheck.floorWidth` measures a label once per text and text size (`LabelWidthCache`, PanelSizing.swift; a
cached width costs about 74 ns on the Mac). The check's purpose is unchanged: every label still gets its floor width
and the after-layout self-check (`FitSegmentCheck.check`) still runs on every width change.

**Always-on logging.** `panel sizing [PANEL_SIZING]: hidden tab copies drawn again (N since launch), changed: <fields>;
label widths measured N, reused N` for the first 30 drawings and every 100th after (they should be a handful a
minute: a mode or manual/auto change), and `panel sizing SELF-CHECK FAIL [PANEL_SIZING]: hidden tab copies drawn again N
times a second, N s in a row (last change: <fields>)` at error level when they come more than 3 a second for 3 s, naming
the field that reached the key. Mac check: `Tools/PanelSizing/PanelSizingCheck` (cache, meter lines and self-check on the
build 13 pattern of 5 a second for 164 s, field diff, source scan).

**Not yet verified on a phone.** The fast-shutter test on the iPhone 12 with this build (no CPU report over its window,
the `[PANEL_SIZING]` drawings few, the `[MAIN_THREAD]` share down) is the acceptance; the gate rerun owns it.
