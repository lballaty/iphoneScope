# Build 3: What to Test (TestFlight text)

**File:** Design/Build-3-What-to-Test.md
**Description:** The "What to Test" text for TestFlight build 3 (paste the section below; TestFlight's limit is 4,000 characters). Draft: final once build 3's device tests pass; items that fail are taken out.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
**Created:** 2026-12-11
**Last Updated:** 2026-12-11
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-7fdc9f)

---

## Text for TestFlight

Thank you for testing justScope (formerly DigiScope). Build 3 fixes the problems from build 1 and adds a lot. RAW is safe to use again.

NEW AND CHANGED
- Shoot quickly: the shutter is ready again as soon as the picture is taken. Saving carries on behind it; a small yellow number on the shutter shows photos still being saved. Bursts are faster.
- Tap setting (Focus tab → Tap): a tap on the picture sets focus and exposure, focus only, or exposure only.
- The picture stays the same size on every tab. Less-used settings (RAW, Stabilize, colour temperature and picture adjustments) are in a More… card; a yellow dot shows when something there isn't at its default.
- Nothing covers the picture: messages, warnings and the Enhanced button (now a small wand) sit in a strip below it. Taps outside the picture do nothing.
- Focus − and + now move the lens one real step each, and the focus number shows where the lens really is.
- Movable loupe: drag it anywhere, double-tap to centre it, tap inside it to focus there. It stays on the picture and keeps its place when you switch tabs.
- Picture notes: "Picture very dark" (with the setting that causes it), "Live picture slow" and "Long shutter" explain what used to look like faults.
- Setups: save framings and full configurations and load them in one tap.
- Your settings are kept when you close the app, restart the phone or update.
- Warning when a manual or locked exposure makes the picture much darker than the light meter suggests (a common cause of very dark photos).
- Hot-phone handling and battery tips; warnings shrink to icons on phones.
- iPad works upright and sideways; the remote's controls always follow the camera.
- Send diagnostics (⋯ menu): emails us the app's log from both phones; View the log shows exactly what is sent (no names you typed, no phone name). Please use it whenever something goes wrong and say what you did and roughly when.

FIXED
- Taking a RAW photo while zoomed in closed the app (RAW is now taken at 1×).
- Videos skipped frames at the start.
- Focus set by a tap or AF centre didn't stay put, and saved focus crept a little at every launch.
- Quick second presses of the shutter were sometimes ignored.

PLEASE TRY
1. Quick shots: tap the shutter as fast as you can in Single, then in Burst. Every accepted tap should give a photo, in order.
2. Each Tap choice, on the camera phone and from the remote.
3. The loupe on a distant subject through your scope, switching tabs while it's on.
4. Save a configuration, change everything, load it back.
5. A long session (30+ min) with the remote: connection, heat, battery.

KNOWN ISSUES
- AF centre can occasionally take long in dim light; after 12 s the app holds focus where it is and says so. Tap AF centre again if needed.
- Focus peaking is coming in the next build.
- Connecting the remote can take from a few seconds to over 40 seconds without a shared Wi-Fi network.

Feedback: use TestFlight's feedback (screenshot), Send diagnostics, or email justscope@searchingfool.com. Thank you!

## Notes for the lead (not for TestFlight)

- Each "NEW" line is removed if its device test fails or the branch isn't merged: peaking (worker-steady), Send diagnostics (worker-logging), ± fix (worker-loupe), low-light warning (worker-steady ef9f8e4).
- "Known issues" is updated from the final run; remove the AF-centre line if fixed.
- Check the character count before pasting (`wc -m` on the section).
