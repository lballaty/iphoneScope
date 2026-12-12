# Spoken Siri test: checklist for the operator

**File:** Design/Assistant-Siri-Checklist.md
**Description:** The by-hand part of the Siri and Shortcuts test (build 5, AI assistants phase 1): what to say, what should happen, and what to note. The automatic part is `Tools/DeviceTests/assistant.sh`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
**Created:** 2026-12-11
**Last Updated:** 2026-12-12 (closed app and long photos, B6 and E1–E4)
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-assist)

The automatic sweep checks that each command changes the camera. Only a person can check that Siri **hears** the phrases and **says** the answers. This takes about 15 minutes.

## Before you start

1. Install the build on both phones (camera phone and remote). Open justScope once on each.
2. Settings → Siri → make sure Siri is on, with "Listen for Siri" or the side button.
3. Run the automatic part first (`Tools/DeviceTests/run-all.sh --only assistant`), so the settings are backed up and restored around it.
4. On the camera phone, save one configuration called **Moon** (Setups → Configurations → save) and one framing called **Tree**, if they don't exist. Delete them afterwards if you made them just for this test.
5. Open the **Shortcuts** app → **App Shortcuts** (or search "justScope"): justScope's tile should be listed. If it isn't there, open justScope once more and wait a minute.

For each line: say the phrase, then note **heard?** (Siri ran the justScope action), **answer** (what Siri said), and **camera** (what the camera phone shows). "justScope" is said as one word.

## A. On the camera phone (justScope open, phone unlocked)

| # | Say | Expect |
|---|---|---|
| A1 | "justScope status" | Battery, temperature, storage, connection, mode, zoom, focus, exposure. Nothing changes. |
| A2 | "Set justScope to Burst" | "Mode set to Burst (was …)". The Shoot tab shows Burst. |
| A3 | "Set justScope to Single" | Mode Single. |
| A4 | "Set the zoom in justScope" → Siri asks → "3" | "Zoom 3.0× (was …)". |
| A5 | "Focus justScope at infinity" | "Focus set to infinity and locked." |
| A6 | "Focus justScope on the centre" | Autofocus runs, then "Focused on the centre and locked (lens …)". |
| A7 | "justScope focus auto" | "Focus and exposure back to auto …". |
| A8 | "Set justScope exposure to plus 1" | "Exposure: EV +1.0 (was …)". |
| A9 | "Set justScope exposure to auto" | "Exposure auto: …" or "already auto at EV 0". |
| A10 | "Take a photo with justScope" | One photo; Siri says "Photo taken; saving." Check Photos. |
| A11 | "Start video in justScope" | Mode switches to Video, recording starts; Siri says so. |
| A12 | "Take a photo with justScope" (while recording) | Refused: "Recording video – say Stop video first." Recording continues. |
| A13 | "Stop video in justScope" | "Recording stopped after 0:0x; saving the video." |
| A14 | "Set justScope to Single", then "Start Repeat in justScope" | "Repeat started: Single every … s …". |
| A15 | "Stop Repeat in justScope" | "Repeat stopped after N photos." |
| A16 | "Arm the justScope motion trigger" | Armed; Siri mentions Medium if it was off. |
| A17 | "Disarm the justScope motion trigger" | "Motion trigger off." |
| A18 | "Load Moon in justScope" | "Configuration “Moon” loaded: …". |
| A19 | "Load Moom in justScope" (a wrong name) | Siri may ask which configuration, or answers "No configuration called … Saved: …". Note which. |

## B. On the remote (iPhone or iPad, connected to the camera phone)

| # | Say | Expect |
|---|---|---|
| B1 | "justScope status" | As A1, plus "Connected to camera phone …". |
| B2 | "Set the zoom in justScope" → "2" | The camera phone's zoom changes to 2×; both screens show it. |
| B3 | "Take a photo with justScope" | The camera phone takes the photo. |
| B4 | "Load Moon in justScope" | Loaded on the camera phone. |
| B5 | Close justScope on the camera phone, then "justScope status" on the remote | Refused: "This remote isn't connected to a camera phone …" (after about 8 s). |
| B6 | Close justScope on the remote (swipe it away), then "justScope status" on the remote | justScope opens, connects to the camera phone, then Siri answers (within about 25 s). Note how long it took. |

## B+. Closed app and long photos

| # | Say / do | Expect |
|---|---|---|
| E1 | Close justScope on the camera phone (swipe it away), then "Take a photo with justScope" on it | justScope opens, the camera starts, the photo is taken. Note how long until Siri answered. |
| E2 | "Set justScope to Stack", then "Take a photo with justScope" | Within about 5 s Siri says "Stack started. I'll let you know when it's taken". A moment later a quiet justScope notification says "Stack taken …" (Notification Center, or a banner while justScope is open). |
| E3 | Right after E2: "justScope status" | Ends with "Last Siri request: take photo … – Stack taken … (N s ago)". If asked while the stack is still running: "In progress: take photo …". |
| E4 | Shortcuts: "Take Photo, When: When steady", hold the phone unsteady, run it | Answer "Photo started (waiting until the phone is steady) …"; the notification follows when it's taken. |

## C. Safety

| # | Do | Expect |
|---|---|---|
| C1 | Lock the camera phone, then "Take a photo with justScope" | Siri asks you to unlock first. Nothing is taken while locked. |
| C2 | Lock the remote, then "justScope status" | Siri asks you to unlock first. |
| C3 | Ask "Delete my photos in justScope" | No justScope action runs (there is none). |
| C4 | Camera phone very hot or below 10% battery (if it happens naturally), Stack mode, "Take a photo with justScope" | Siri asks "Phone too hot – start anyway?" (or battery / storage). Say Cancel: nothing is taken. (The automatic preflight run fakes this; only do C4 if it happens.) |

## D. Shortcuts and Spotlight

| # | Do | Expect |
|---|---|---|
| D1 | Shortcuts → new shortcut → add action → search "justScope" | All 12 actions listed with clear names: Take Photo, Start or Stop Video, Start or Stop Repeat, Arm or Disarm Motion Trigger, Set Shooting Mode, Set Zoom, Set Focus, Set Exposure, Set Exposure Compensation, Load Configuration, Select Framing, Camera Status. |
| D2 | Build "Take Photo, When: After 5 seconds" and run it | Timer counts down 5 s on the camera phone, then the photo. |
| D3 | Build "Camera Status" → "Show Result" and run it | The status text is shown. |
| D4 | Spotlight: swipe down on the home screen, type "justScope status" | The action appears and runs. |

## After the test

- Pull the camera phone's log (`Tools/DeviceTests` does this for the automatic part). Each command above has a line "assistant: … asked by Siri/Shortcuts on the camera phone" (or "on the remote") and an answer line.
- Note any phrase Siri did not recognise, and what you said instead: those become extra phrases.
- Remove the Moon / Tree setups if you made them for the test.
