# Pairing a remote with its camera phone

**File:** design/Pairing.md
**Description:** How a remote (iPhone, iPad, Mac, Android) and a camera phone pair, so several sets can run on one network without joining each other's phones: the two IDs, the 4-digit code both screens show, the camera's Allow/Deny prompt, what each side remembers, the invite filter, the denied message, upgrades, mounting mode, the test switch and the logging. Written for the iPhone/iPad/Mac build (feat/pairing) and for the Android build to match.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairing)
**Created:** 2026-12-27
**Last Updated:** 2026-12-27
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairing)

## Why

The operator asked for this on 2026-12-27 at 11:3x UTC: "let's get that in so that we can do more simultaneous testing on the same network, I consider that a high priority now". Then, on the code: "a matching code showing on each at pairing time should confirm".

Until build 11, a free camera phone accepted the first remote that asked. A remote went back to the camera it used last, and otherwise joined any camera it found. Test benches and the operator's own phones kept joining each other (2026-12-18, 2026-12-26).

## The two IDs (unchanged from build 10)

| Side | ID | Where it travels |
|---|---|---|
| Camera phone | `cameraID`: the first 8 characters of iOS's per-app device identifier (`identifierForVendor`), e.g. `3F2A9C1B`. It is not stored as a setting. | Multipeer advertiser discovery info `{"id": "<cameraID>"}`; Network.framework hello `id`. |
| Remote | `installID`: 8 characters of a random UUID, stored as `linkInstallID` the first time the device runs as a remote. | Multipeer invitation context (UTF-8 bytes of the ID); Network.framework hello `id`. |

Android uses the same 8-character format: uppercase hex digits and `-`, as the first 8 characters of a UUID string. It may make either ID however it likes, as long as the ID stays stable for the install.

## The code (both screens, no extra message)

```
code = SHA-256( UTF-8( "justScope pairing v1|" + cameraID + "|" + remoteID ) )
       → first 4 bytes as a big-endian unsigned 32-bit number → modulo 10000 → 4 digits with leading zeros
```

Each side already knows both IDs at invitation time. The remote knows the camera's ID from discovery, and the camera knows the remote's from the invitation. So each computes the same code locally and nothing new goes on the wire.

Test vector: camera `CAFE0001`, remote `BEEF0002` → **8618** (checked by `Tools/MacTests/PairingCheck`). An Android build must produce the same digits.

The code is a visual check that the right two phones are talking. It is not a secret, and it does not protect against an attacker who can see both IDs. Encryption stays Multipeer's own.

## Camera phone

1. An invitation from a remote whose `installID` is in **paired remotes** is accepted at once (log: `pairing: <name> is a paired remote, accepted`).
2. An invitation from a remote that is not paired opens the prompt: **"Allow <remote name> to control this camera?"** with the code in large digits, the line **"Check that the remote shows the same code."**, and **Deny** and **Allow** buttons. Only one prompt shows at a time. Another unpaired remote asking meanwhile is declined quietly, and it asks again later.
3. **The invitation and the prompt have separate lifetimes.** The Multipeer invitation times out after 10 s on the remote. The camera holds its answer for up to 8 s. If the person has not decided by then, the camera declines that invitation (log: `pairing: waiting for Allow or Deny; the invitation from <name> lapsed, the remote asks again`), and the prompt stays up. The remote invites again within about 4 s, and that invitation attaches to the open prompt. The prompt closes by itself 60 s after the last invitation from that remote.
4. **Allow** adds the remote (ID and name) to paired remotes and accepts the waiting invitation. If none is waiting, the next one is accepted.
5. **Deny** declines, and turns that remote away for 10 minutes. Each further invitation from it is let in on a side session only to receive one packet, `{"pairing": "denied"}`, after which the camera disconnects (the same mechanism as the "busy" message). The 10 minutes are in memory only and end with the app.
6. A paired remote asking while the camera is connected to another remote gets the usual busy message. Pairing changes nothing there.

**Stored:** `linkPairedRemotes`, an array of strings `"<installID>\t<name>"`, newest first, at most 20.

## Remote

1. **Which cameras it invites:** only cameras whose advertised `id` is in **paired cameras**. Unpaired cameras are ignored (log: once per camera per search, `pairing: <name> is not paired; not invited`).
2. **No paired camera yet (first use):** if exactly one camera is in view, the remote invites it as a new pairing. If several are in view, it shows **"Choose your camera phone"** with one button per camera name.
3. **Pair a new camera:** a button on the "Looking for…" screen whenever the remote is not connected. It shows the same list of cameras in view, and the remote invites the one tapped.
4. **While inviting an unpaired camera,** the remote shows: **"Pairing with <camera name>"**, the code in large digits, and **"Check that the camera phone shows the same code, then tap Allow there."**
5. **Connected to an unpaired camera** (the camera's person tapped Allow): the camera is added to paired cameras, and the code screen goes away.
6. **`{"pairing": "denied"}` received:** the camera is not invited again until the remote stops looking (the app closes or switches role). The screen says **"<camera name> did not allow this <device>."**
7. **A camera with no `id`** (a build before 10): it can't pair. It is listed under Pair a new camera, the remote invites it without a code, and nothing is stored.

**Stored:** `linkPairedCameras`, an array of strings `"<cameraID>\t<name>"`, newest first, at most 20. `linkLastCamera` stays as before: among paired cameras in view, the one used last is tried first.

## Upgrading from build 10 or 11

- **Remote:** on the first start with no `linkPairedCameras` key, the camera in `linkLastCamera` is added to paired cameras, if it has an ID. That remote then goes straight back to its usual camera without a list.
- **Camera:** it never stored its remotes, so it shows the Allow prompt once, the first time its usual remote connects after the update. That is one tap per set.

## Mounting mode (camera)

You mount the phone first and connect the remote after, so the prompt has to work while mounting mode ignores touches. It appears **above** the mounting cover, and its two buttons take taps; the rest of the screen still ignores touches. A stray touch while handling the phone could press Allow. That risk is accepted, because the remote must also be the one inviting, and its screen shows the matching code.

## Forgetting

**⋯ → About and diagnostics → Paired phones…** lists **Remotes allowed to control this camera** and **Camera phones this remote pairs with**, each name with a **Forget** button. The option sits in About and diagnostics because the top level of the ⋯ menu must stay at seven rows to fit a 320 pt phone in Czech. Forgetting a connected phone does not disconnect it; it matters from the next connection on. On the Mac, the same sheet opens from the remote's ⋯ menu.

## Test switch (diagnostics only)

`-diagLinkAutoAllow YES|NO`, read only with `-diagCapture YES`. **Default YES when diagnostics are on,** so every device test and UI test (they all launch with `-diagCapture YES`) behaves as before pairing:
- the camera accepts any remote without a prompt;
- the remote invites any camera, keeping the `-diagLinkPreferCamera` and last-camera order;
- neither side writes `linkPairedRemotes` or `linkPairedCameras`.

`-diagLinkAutoAllow NO` turns pairing on under diagnostics, for a pairing test. `Tools/DeviceTests/lib.sh` passes `-diagLinkAutoAllow YES` explicitly on every launch, so the scripts state it. Both keys are on the put-back list, so a pairing test leaves the device as found.

With pairing, a test remote cannot join the operator's camera phone unless they are paired. An operator's remote cannot join a test camera either, because it only invites paired cameras.

## Logging (no IDs in the log: operator rule 2026-12-11)

These lines name the device only, never an ID or the code:
- `pairing: <name> is a paired remote, accepted`
- `pairing: asking whether to allow <name>`
- `pairing: <name> allowed`
- `pairing: <name> denied (turned away for 10 min)`
- `pairing: <name> turned away (denied earlier)`
- `pairing: prompt for <name> closed (no answer in 60 s)`
- `pairing: <name> is not paired; not invited`
- `pairing: inviting <name> to pair`
- `pairing: <name> paired (remembered)`
- `pairing: <name> did not allow this remote`
- `pairing: <name> forgotten`
- `pairing: auto-allow (diagnostics) …`

At link start, each side logs `pairing: N paired remotes, M paired cameras, auto-allow on|off`.

## Network.framework prototype

`-diagLinkTransport nw` is a test switch only and is not covered yet: it behaves as auto-allow. The TLS-with-a-code idea in Link-Transports.md section 2 would build on this code.

## Android

Android must match: the code formula and its test vector, `{"pairing": "denied"}` in the packet, the camera ID in discovery info, the remote ID as invitation context (or its own transport's equivalent), the same prompt and screen texts, and the same diagnostics switch name. Until the cross-platform link (E19) exists, an Android phone pairs only with Android phones, but the rules are the same.
