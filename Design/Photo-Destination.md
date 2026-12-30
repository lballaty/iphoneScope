# Save photos on: camera phone, remote, or both (design for build 4)

**File:** Design/Photo-Destination.md
**Description:** Design for choosing which device keeps the photos taken: the camera phone, the remote (iPhone or iPad), or both, without losing any photo when the link drops. Status: **confirmed by the operator 2026-12-11** (answers below, relayed by the lead at 14:45 UTC); to be built after Part 1 (connection speed).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink, 2026-12-11-worker-fieldlink-01)
**Created:** 2026-12-11
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopeui): the setup reminder only when it matters, opaque, after Settings closes (Q5 below). Before that (worker-fieldlink): Photos permission per the operator's requirement of 2026-12-11 18:01

## Decisions from the operator (2026-12-11, operator's words in quotes)

These answers override the proposal text below wherever the two differ.

- **Q1, what is sent:** "it should be configurable". Photos (single, and stack and burst results) always go. **RAW** and
  **video** each have their own on/off switch. Anything not sent stays on the camera phone, and the screen says so.
  The switches show the sizes, and the measured transfer times are recorded here.
- **Q2, the camera phone's copy with `Remote`:** "no but it must make sure that the transfer worked via a hash". The
  camera phone keeps no copy in its Photos. It deletes its queued file only once the remote has confirmed **both**
  that the SHA-256 of the bytes it received matches the hash the camera phone computed before sending, **and** that
  the item is saved in the remote's Photos. A hash mismatch means resend: it is logged, and the file is never
  deleted. `Both` uses the same hash check.
- **Q3, no remote connected:** "agree". Photos wait on the camera phone and go to the next remote that connects.
- **Q4, storage:** "agree a warning should come before it fills". The warning comes **before** the camera phone's
  storage runs out: when free space falls below what the waiting items need plus a margin. It says how many are
  waiting and what to do.
- **Q5, Setups:** "agree but a reminder would be nice that this needs to be checked when a new setup is loaded". The
  setting stays out of configurations. Loading a framing or configuration shows a short reminder on both screens,
  e.g. "Photos are saved on: Remote – check this is right", with a way to change it right there.
  **Changed 2026-12-30** (operator, iPhone 13 alone, build 12: "when I change the settings from like landscape and birds
  and so on there is a notification that weirdly overlaps the configuration and is semi transparent ... why does that
  happen?"): it came after every load, even with no remote, where there is only one place to save. Now
  (`TransferReminderRule.swift`, checked by `TransferReminderRuleCheck`) it is shown only when a remote is connected, or
  when no remote is connected but photos are set to go to one (they wait on the camera phone), and at most once per
  session for each destination (a changed destination asks again). Every decision is logged with its reason
  ("transfer: reminder shown after loading … (remote connected, first time this session for Camera phone)" or
  "transfer: reminder not shown after loading …: no remote connected and photos stay on this phone"). It is opaque
  (Panel colour with an Action edge, not the see-through chip) and waits while Settings or the More… card is open,
  then appears over the panel's top edge ("transfer: reminder waits while Settings is open"). Android has no Save
  photos on setting, so no reminder.

## What the operator asked for (2026-12-11, operator's words in quotes)

- The remote and the camera phone should "talk directly" in the field (no shared Wi-Fi network). That is Part 1 of the
  assignment, the connection speed fix. This design relies on it.
- "to be able to configure which camera will hold the photos that are taken – this of course applies also to ipad if
  it is the remote".

## How it works today (build 3)

- Every photo, burst, stack, RAW and video is saved to Photos **on the camera phone**. All of it goes through one
  place in the code (`PhotoLibrary.save` / `PhotoLibrary.saveVideo` in `PhotoCapture.swift`).
- The remote gets only a **review**: a small overview of the photo plus a full-resolution centre crop. It never gets
  the photo file itself.

## Proposal

### 1. The setting

**Save photos on:** `Camera phone` (today's behaviour, the default) · `Remote` · `Both`.

- The iPad counts as a remote. It behaves exactly like an iPhone remote.
- Shown in the settings on **both** devices. Changed from either one, like the other link settings. The camera phone
  holds the value and sends it to the remote.
- `Remote` and `Both` describe **whichever remote is connected**. Photos taken while no remote is connected wait on the
  camera phone (section 3) and go to the next remote that connects. *Question Q3 below.*

### 2. What "saved" means for each choice

| Choice | Camera phone's Photos | Remote's Photos | Camera phone deletes its copy |
|---|---|---|---|
| Camera phone | yes, at once (as today) | no | never |
| Both | yes, at once | yes, when sent | never (it is a second copy) |
| Remote | **no**; kept in the app's own storage until the remote confirms | yes, when sent | after the remote confirms it is in the remote's Photos |

With `Remote`, a photo is **never only in transit**: the camera phone keeps its file until the remote says "saved in
Photos". If the remote reports a save failure, the camera phone keeps the photo and shows the failure.

### 3. Nothing lost

- **Queue on the camera phone.** Every photo that must reach the remote is written to a queue folder inside the app
  (Application Support, not the cache, so iOS does not purge it), together with a small record of what it is
  (photo, RAW, stack, video), when it was taken, and its size.
- **The queue survives an app relaunch or crash.** On start, the camera phone reads the queue folder and resumes.
- **Sending:** one item at a time over the direct link, in the order taken, as a file transfer (not the live-picture
  channel, so the live picture and the controls keep working while it sends). The remote saves the item to its
  Photos, then confirms. Only then is the item removed from the queue.
- **Link drops mid-transfer:** the partly sent item stays queued and is sent again from the start on the next
  connection. A duplicate is impossible, because the remote confirms by item ID and ignores an ID it has already
  saved.
- **Shown on both screens:** "3 photos waiting to send" (and "sending 2 of 3" while it sends), on the camera phone
  and on the remote. Shown in red if a send or save failed, with the reason.
- **Logged:** each item queued, sent (bytes, ms), confirmed, failed (reason), and the queue size at every start.
- **Storage guard:** if the camera phone's free storage gets low while photos are waiting, the existing storage
  warning says so and names the waiting photos. *Question Q4 below.*

### 4. Photos permission on the remote

- The remote needs **add-only** Photos access (it can add photos but never sees the library). This is the same access
  the camera phone already asks for.
- **Superseded by the operator's requirement of 2026-12-11 18:01** (after the device run at 17:50, where a prompt
  triggered by arriving photos was recorded as a refusal within a second): "it is unlikely that someone is just
  sitting there ready to pounce with an allow". Now:
  1. The question comes **only from a user action**: choosing Remote or Both, pairing when Remote/Both is already
     set, or "Allow…" in the warning line. **Never** from an arriving photo.
  2. An **explanation comes first**: one sentence why, **Continue** (shows the system prompt) and **Not now**.
  3. **Without access**, the camera phone sends nothing: photos wait there, and both screens show a compact warning
     ("3 waiting … allow justScope to add photos on the remote"), never a modal.
  4. **Refused or restricted**: the remote's warning has **Open Settings**. Access is checked again when the app comes
     back on screen, and a grant sends the queue at once.
  5. **Every step is logged**: the access status, and every held, sent, saved and failed item by ID.
- **Changed from the first design:** a refusal no longer switches the setting back to Camera phone. The photos stay
  queued and the warning shows, so granting access later in Settings simply resumes sending. The lead should confirm
  this with the operator.

### 5. Where the setting lives: not in Setups

**Recommendation: keep "Save photos on" out of the saved configurations (Setups).** It is saved on its own on the
camera phone and survives a relaunch.

Why:
- A configuration describes **how the camera shoots** (zoom, focus, exposure, mode). Where photos end up describes
  **which devices are in use today**. Loading "Moon, 2x" should not silently stop photos reaching the iPad.
- With `Remote`, loading a configuration saved without a remote would leave photos waiting for a remote that is not
  coming, or the reverse.
- It matches screen-off, which is kept out of configurations because it is about the moment, not the shot.

If the operator prefers it inside configurations, it fits there without design changes; say so in the confirmation.

## Sizes and transfer time (to inform Q1)

Measured from the lead's iPhone 12 logs (2026-12-11, 12 MP camera):

| Item | Size |
|---|---|
| Photo (HEIC), single, stack or burst result | 0.9–5.9 MB (most 4–6 MB) |
| RAW (DNG) | about 10 MB per photo, sent **in addition to** the HEIC |
| Video, 1920 px HEVC | not measured yet; roughly tens of MB per minute (to be measured) |

The lead's planning figure of about 25 MB per RAW applies to 48 MP ProRAW, which the iPhone 12 does not shoot. It
could apply to a later camera phone.

**Transfer time over the direct link: not measured yet.** It needs the devices (after Part 1, with the lead's go). I
will measure a 5 MB photo, a 10 MB RAW and a 1-minute video with no shared Wi-Fi network and add the numbers here
before building. Until then: the live picture already carries about 10 frames a second over this link, so a 5 MB
photo is expected to take seconds, not minutes. Unverified.

## Questions for the operator (answered 2026-12-11; see "Decisions" at the top)

- **Q1. What is sent to the remote?** (a) photos, stack and burst results only (recommended for build 4: small, fast,
  covers the field use) · (b) also RAW (about 10 MB more per photo) · (c) also video. Anything not sent stays on the
  camera phone, as today, even with `Remote` chosen, and the screen says so.
- **Q2. With `Remote`, should a photo that has reached the remote also be removed from the camera phone?** The proposal
  says yes: the camera phone never puts it in its own Photos, and deletes its app copy once the remote confirms. Say
  "keep a copy" and `Remote` becomes the same as `Both`.
- **Q3. If no remote is connected when a photo is taken with `Remote` chosen:** (a) keep it waiting on the camera
  phone and send it to the next remote that connects (proposed) · (b) save it on the camera phone instead.
- **Q4. If the camera phone's storage runs low while photos are waiting to be sent:** (a) warn only (proposed) ·
  (b) also save the waiting photos to the camera phone's Photos.
- **Q5. Setups:** keep the setting out of configurations (recommended, section 5)?

## Not in this design

- Choosing per photo. The setting applies to everything taken until it is changed.
- Sending photos already in the library before the setting was changed.
- More than one remote at a time (the camera phone already takes one remote at a time).

## Tests before "done" (once built)

- Phone remote and iPad remote, each with `Remote` and `Both`: photos arrive and appear in the remote's Photos;
  with `Remote`, none appear in the camera phone's Photos.
- Link dropped mid-transfer (remote's Wi-Fi and Bluetooth off, then on): the item is resent, no duplicate, nothing lost.
- Camera app relaunched with 3 items queued: the queue survives and is sent on reconnect.
- Photos permission refused on the remote: the setting falls back and says why; nothing is lost.
- Regression and settings test pass; devices returned to their found state.
