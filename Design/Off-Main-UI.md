# On-screen state on the main thread only

**File:** /Design/Off-Main-UI.md (in the justScope repository)
**Description:** Why build 12 crashed on a hot iPhone 13 during Stack, the fix (every on-screen message set on the main
thread, the cool-down wait on the main actor), the always-on log line, the self-check for Debug builds and test launches,
and the checks that catch the pattern again. Also the focus-lock setup check on cameras that cannot hold a lens position,
found in the same log.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-afcdf55e167454309)
**Created:** 2026-12-31
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-afcdf55e167454309)

## The crash

Build 12, operator's iPhone 13, 2026-12-31 16:06:32 UTC, No scope, ultra wide, Stack, phone hot (thermal serious since
16:05:17). The shutter was pressed for a second Stack 3 s after the first was saved. MetricKit: SIGBUS, a stack-guard hit
on secondary thread 12. Symbolicated with the build 12 dSYM: `shutter(delay:)` closure → `runCapture` → `heavyRun` →
`show(_:)` → Combine → SwiftUI/AttributeGraph → `ControlPanel.body` → `ControlPanel.tallestTab`.

Cause: `CameraModel` is not on the main actor. `heavyRun` is an `async` function without `@MainActor`, so since Swift 5.7
it runs on a Swift concurrency thread even when called from the main actor. On a hot phone it calls
`show("Phone hot – waiting…")`, which set the published `message` on that thread. SwiftUI then re-evaluated the control
panel's body there, on a thread with a small stack, and overflowed it. The same call at 16:05:48 did not crash: whether it
does depends on what SwiftUI re-evaluates synchronously at that moment.

## The fix

- `show(shown:english:file:line:)` (every on-screen message) begins with a main-thread check. Called from any other thread
  it moves itself to the main queue (`OffMainUI.onMain`) and logs, once per call site and launch, as a warning:
  `[OFF_MAIN_UI] message from CameraModel.swift:2454 set off the main thread; moved to main`.
- `heavyRun` is `@MainActor` (build 13). Its waits are `await`s, so the main thread is never held, and its cool-down
  flags, which the shutter reads on the main thread, are no longer written from another thread. The run bodies were
  already main-actor functions.
- Build 12 patch: only the `show` hop and its log line (and the focus-lock check below). `heavyRun` stays as it was, so
  on build 12 the hop line comes from the cool-down wait itself.

## Audit of the capture paths (build 13, 2026-12-31)

Every `async` function of `CameraModel` and its extensions without `@MainActor` was listed, with each published write and
`show` call in it, and every published write or `show` call inside a background-queue closure (session, frame, timelapse,
detached tasks). Result: `heavyRun` was the only one. Stack, Lucky, Long exposure, trails, timelapse, exposure and focus
brackets, high-speed burst, Repeat, slow shutter and the save queue run on the main actor or hop with
`DispatchQueue.main.async` / `Task { @MainActor in }`. Calls from background queues into synchronous helpers cannot all be
seen by a source scan, so the runtime self-check below covers them on the devices.

## Self-check (Debug builds and test launches)

`OffMainSelfCheck` watches `CameraModel.objectWillChange`. On the main thread it costs one `Thread.isMainThread` test
per change. A write from any other thread (a defect) is named by reading every published value before the write and
again on the main queue after it, and logged once per name as an error:
`[OFF_MAIN_UI] SELF-CHECK FAIL: CameraModel.<name> written off the main thread (<thread or queue>)`.

Decision (no one to ask overnight): the device tests build Release, so a Debug-only check would never run there. It is on
in Debug builds and in test launches (`-diagCapture YES`) of any build; users' launches pay nothing.
`-diagOffMainProbe YES` proves both halves 4 s after the start: a message raised on a background queue (hop line, then
"message shown: Off-main test message") and a write to an unobserved probe model ("SELF-CHECK PROBE OK"). The probe
model is separate so the proof never makes SwiftUI rebuild a screen off the main thread.

## Checks

- Mac: `Tools/OffMainUI/OffMainUICheck` (in `Tools/run-mac-checks.sh`): hop line text, onMain and its once-per-site log,
  the self-check (named, silent on main, once per name, subscribed values, probe), and a source scan: `show(shown:)`
  hops first, `message` is assigned nowhere else, no `async` member off the main actor writes a published value or calls
  `show` without the hop, `heavyRun` is `@MainActor`, `start()` starts the self-check. The scan proves itself on the
  build 12 code (must fail) and was run on the unfixed build 13 tree: 3 failures.
- Device: `Tools/DeviceTests/offmainui.sh` (part `offmainui`, default and camera-only runs): fake heat, Stack, the
  cool-down wait and its message, a press that cancels it, in Scope and No scope; hop line, probe OK, no self-check FAIL,
  no new crash report.

## Focus lock on a camera that cannot hold a lens position

Same log, 16:08:15–16:08:19: a configuration with focus locked at 1.0 and the ultra wide was loaded in No scope. No
scope's virtual camera refused ("focus set to lens 1.0 refused: this camera can't lock a lens position"); the check logged
"check FAIL – app: focus; camera: focus auto 0.0" and showed "the camera did not take focus – load it again". Not a
crash, but misleading: loading again can never help on that camera. Now (`SetupFocusLock.swift`) that case passes the
check, is logged as `[SETUP_FOCUS_UNSUPPORTED]`, and the message says "this camera can't hold a set focus – focus stays
automatic". A camera that can hold a lens position still fails as before. Mac check:
`Tools/Setups/SetupFocusLockCheck`.
