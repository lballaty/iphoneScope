# Pairing a remote with its camera phone

**File:** Design/Pairing.md
**Description:** How a remote (iPhone, iPad, Mac, and Android to match) pairs with a camera phone, so several sets can run on one network without joining each other's phones. Covers the IDs, the cryptographic handshake (numeric comparison: both screens show the same 4-digit code), what each screen shows, what is kept, the test switches and the logging. The protocol is written precisely enough for the Android build to interoperate later.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairing)
**Created:** 2026-12-27
**Last Updated:** 2026-12-27
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/pairing)

## Why

- 2026-12-17, operator: "the user should decide which phone to connect to … if a pair of devices is used by two different users they should never talk to each other so there should be some kind of key exchanged between them". The cryptography and handshake were built on 2026-12-18 (`origin/feat/pairing`: `PairingCrypto.swift`, `PairingHandshake.swift`, `PairingStore.swift`, the link gate), but no screens.
- 2026-12-27, operator: "let's get that in so that we can do more simultaneous testing on the same network, I consider that a high priority now". Then: "a matching code showing on each at pairing time should confirm".

Before this, a free camera phone accepted the first remote that asked. A remote went back to the camera it used last, and otherwise joined any camera it found. Test benches and the operator's own phones joined each other (2026-12-18 and 2026-12-26).

## Rule in one line

A remote connects only to camera phones it is paired with. A camera phone lets through only remotes that prove they hold the key from pairing. Pairing happens once per pair: both screens show the same 4-digit code, and the person at the camera checks it and taps **Allow**.

## IDs

| Side | ID | Travels in |
|---|---|---|
| Camera phone | `cameraID`: the first 8 characters of the per-app device identifier (`identifierForVendor`). It is not stored as a setting. | Multipeer advertiser discovery info `{"id": cameraID}`, the Network.framework hello, and the handshake. |
| Remote | `installID`: 8 characters of a random UUID, kept as `linkInstallID`. | The Multipeer invitation context, the Network.framework hello, and the handshake. |

## Where the handshake runs

The transport connects first: Multipeer accepts the invitation, or the Network.framework TCP connection opens. Then the **handshake** runs as messages of wire kind **9** (`auth`), whose payload is the JSON `AuthMessage`.

**Until the handshake passes, each side reads nothing else from that connection:** no commands, state, live pictures, review or files. The only exception is the camera's busy notice to a remote. The link reports "connected" to the screens only once the handshake passes.

`AuthMessage` fields (JSON; `Data` fields are base64, as `JSONEncoder` writes them):

`kind` · `version` · `id` · `name` · `nonce` · `proof` · `publicKey` · `commitment` · `reason`

`kind` is one of: `hello`, `challenge`, `notPaired`, `proof`, `ok`, `denied`, `pairStart`, `pairCommit`, `pairNonce`, `pairReveal`, `pairConfirm`, `pairCancel`.

`reason` (refusals) is one of: `notPaired`, `wrongKey`, `otherVersion`, `declined`, `busy`, `broken`, `noAnswer`.

`version` = 1. Nonces are 32 random bytes. Public keys are P-256 in X9.63 form, 65 bytes.

### Connecting (already paired)

```
remote → hello(version, id=installID, name, nonce=Nr)
camera → challenge(id=cameraID, name, nonce=Nc, proof=P(camera))   or notPaired(id, name)
remote → proof(proof=P(remote))      (after checking the camera's proof first)
camera → ok
```

`P(role) = HMAC-SHA256(key, "justScope connect v1 <role>" ‖ len‖installID ‖ len‖cameraID ‖ len‖Nr ‖ len‖Nc)`, where each `len` is a 4-byte big-endian length of the field after it.

The camera proves itself first, so a remote never reveals a proof to a stranger. A wrong proof on either side ends in `denied(wrongKey)`.

### Pairing (numeric comparison, like Bluetooth)

```
remote → pairStart(version, id=installID, name, publicKey=PKr)
camera → pairCommit(version, id=cameraID, name, publicKey=PKc, commitment=SHA256("commit" ‖ PKc ‖ Nc))
remote → pairNonce(nonce=Nr)
camera → pairReveal(nonce=Nc)        (the remote checks the commitment)
both   : show code;  each side's confirmation → pairConfirm;  with its own and the other's: keep the key, connected
```

- `transcript = "justScope pairing v1" ‖ len‖installID ‖ len‖cameraID ‖ len‖PKr ‖ len‖PKc ‖ len‖Nr ‖ len‖Nc`
- `code = SHA256("code" ‖ transcript)`, first 4 bytes as a big-endian `UInt32`, **mod 10 000**, 4 digits with leading zeros (`"0427"`)
- `key = HKDF-SHA256(ECDH(P-256), salt = SHA256(transcript), info = "justScope pairing key v1", 32 bytes)`

**Test vector** (checked by `PairingCryptoCheck`; Android must match): installID `BEEF0002`, cameraID `CAFE0001`, PKr = `04` then 64 bytes `11`, PKc = `04` then 64 bytes `22`, Nr = 32 bytes `33`, Nc = 32 bytes `44` → code **5817**.

The camera commits to its random number before it sees the remote's. A device in the middle, with keys of its own, gets codes that differ on the two screens, and it matches by chance only once in 10 000 tries. Each try needs someone to tap Allow on a code that does not match.

`PairingCryptoCheck` and `PairingHandshakeCheck` (Mac checks) cover the formulas, both state machines wired together, a device in the middle, a stranger, Don't pair, and a busy camera.

## Screens

**Camera phone: when a remote asks to pair.** A card above everything, including the mounting cover:

> **Allow iPad Pro 12.9 to control this camera?**
> **0427** (large digits)
> Check that the remote shows the same code.
> [Deny] [Allow]

- **Allow** confirms and keeps the pairing.
- **Deny** refuses that remote's pairing requests for 10 minutes.
- If neither is tapped within 120 s, it closes as "no answer".

**Mounting mode:** you mount the phone first and connect the remote after, so the card has to work while the screen ignores touches. Its two buttons take taps; the rest of the screen still ignores them. A stray touch could still press Allow while you handle the phone. That risk is accepted, because the remote must also be the one asking, and its screen shows the matching code.

**Remote: not connected.** Below "Looking for…":

- **Camera phones nearby:** one row per camera in view.
  - A paired camera shows "Paired" and a **Connect** button, which is used only when another paired camera was chosen.
  - An unpaired camera shows a **Pair** button.
  - A camera on a build before 10 sends no ID and can't pair. It is listed as "needs a newer justScope".
- **No camera paired yet, and exactly one camera in view:** the remote starts pairing with it by itself, once per search, so a new user doesn't have to look for a button. With several cameras in view, the person chooses.

**Remote: while pairing.**

> **Pairing with iPhone 12**
> **0427** (large digits)
> Check that the camera phone shows the same code, then tap Allow there.
> [Cancel]

The remote's own confirmation is sent as soon as the code shows, because tapping Pair, or starting the first pairing, already was the person's choice. The comparison and the decision are made at the camera, as the operator described it. Cancel sends `pairCancel`.

**Remote: refused.** The card names the camera and the reason:
- **not paired:** "<camera> is not paired with this <device>. Tap Pair to pair again."
- **wrong key:** "<camera> was paired again or forgotten. Pair again."
- **declined:** "<camera> did not allow this <device>."
- **busy:** "<camera> is connected to another remote."
- **other version:** "update justScope on both devices."
- **no answer:** "no answer from <camera>."

A refused camera is not tried again by itself until the person taps Pair or Connect.

**Paired phones** (⋯ → About and diagnostics → **Paired phones…**, on the camera phone, the remote and the Mac): each paired device with its role ("Remote" or "Camera phone") and the date it was paired, with a **Forget** button. Forgetting the connected device closes the connection.

This sits in About and diagnostics because the top level of the ⋯ menu must stay at seven rows to fit a 320 pt phone in Czech.

## What is kept

One Keychain item per paired device holds its ID, name, role, 32-byte key and the date it was paired. The item is kept on this device only (`AfterFirstUnlockThisDeviceOnly`, so a locked phone on a scope still reconnects). It is never written to UserDefaults, so nothing pairing keeps shows up in the device tests' settings diff.

**Upgrading from build 10 or 11:** no keys exist yet, so each set pairs once after the update. A remote with no pairings and its one camera in view starts that pairing by itself.

## Test switches (diagnostics only, `-diagCapture YES`)

| Switch | Meaning |
|---|---|
| `-diagPairWithAny YES` (**default YES when diagnostics are on**) | Every device counts as paired, with one fixed test key. Nothing is kept. Device tests and UI tests that are not about pairing work as before, and only with other test devices: a test camera never lets in the operator's own remote, and a test remote never reaches the operator's camera. `NO` turns real pairing on, for a pairing test. |
| `-diagPairWithFirstCamera YES` | The remote pairs with the first unpaired camera it finds, once per launch. |
| `-diagPairingAutoAnswer YES` | The code is confirmed after 1 s, so a test can pair both devices unattended. |
| `-diagPairingPreview prompt\|nearby\|notice` | Shows the pairing screens with sample names and the code 0427, and starts no link at all, so a simulator layout check never reaches a real phone. Checked at 320 × 693 pt (`-diagScreenFrame 320x693`) in English and Czech on 2026-12-27: the Allow card, the code panel, and a notice with five cameras listed. |
| `-diagPairingForgetTests YES` | At launch, empties the **tests'** Keychain service. It never touches the user's pairings. |

Test runs keep their pairings in a separate Keychain service (`justScope pairing (tests)`), so a test never sees, changes or removes the user's pairings. `Tools/DeviceTests/lib.sh` passes `-diagPairWithAny YES` explicitly on every launch.

## Logging (no IDs, keys or codes; operator rule 2026-12-11)

Lines name the device only:
- `pairing: N device(s) paired` / `test run: every device counts as paired`
- `pairing: <name> connected; waiting for it to prove its pairing`
- `pairing: code shown; comparing it with <name>` (test runs add a 2-byte code label, so a test can see that both devices showed the same code)
- `pairing: the user tapped Pair|Don't pair`
- `pairing: kept remote|camera <name> (key <6-hex label>)`
- `pairing: <name> proved its pairing; connected`
- `pairing: refused [by] <name> (<reason>)`
- `pairing: <name> did not finish the pairing check in N s`
- `pairing: forgot <name>`
- `link: message from <name> not read: the pairing check has not passed` (once per connection)
- Keychain failures, with their status codes.

## Not covered yet

- **Network.framework prototype** (`-diagLinkTransport nw`): the handshake runs on it as well (`NWLink` holds a connection's frames until the camera decides). It is still a test switch.
- **Mac connector / local connector:** they talk to the Mac app, not to the camera phone's link, so they are unchanged.
- **Android:** to match this document exactly, including the code formula, `AuthMessage` JSON, wire kind 9, the screens and the switch names. Until the cross-platform link (E19) exists, Android phones pair only with each other.
