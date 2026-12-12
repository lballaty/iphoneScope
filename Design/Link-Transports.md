# Link transports: MultipeerConnectivity and the Network.framework prototype

**File:** Design/Link-Transports.md
**Description:** Why the phones' link is slow or fails without a shared network (build 4 Part 1), the second link built to compare against it (Network.framework with peer-to-peer Wi-Fi, behind a test switch), the wire format both carry (documented for a cross-platform link later), how the two are measured, and the results so far.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
**Created:** 2026-12-11
**Last Updated:** 2026-12-11
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-fieldlink)

## 1. The problem (measured 2026-12-11)

The remote finds and joins the camera phone over Apple's MultipeerConnectivity. With both phones on the same Wi-Fi it connects in under a second. In the field case (neither phone on a network, so only the direct peer-to-peer Wi-Fi, AWDL, is left) it is slow or fails:

| Case | Launches | Connected | Median time to connect | Source |
|---|---|---|---|---|
| Shared Wi-Fi, Multipeer | 5 | 5 | 0.7 s | 22:21–22:27 UTC, `link.sh` checker on the pulled logs |
| No network, Multipeer | 10 | 8 | 8.7 s (2 never within 40 s) | 16:51–16:59 UTC, same checker |

What the attempt log shows: a Multipeer invitation either connects in 2.3–4.1 s or hangs in "connecting" and is given up by the framework after about 10 s, whatever the invitation timeout. Ruled out so far: the invitation timeout, a fresh session per attempt, encryption off, camera CPU or heat. Not ruled out: Control Center "Wi-Fi off" itself (to test with the operator: Wi-Fi off versus Wi-Fi on but not joined to a network).

## 2. The second link (prototype)

`DigiScope/NWLink.swift`, chosen on both phones with the launch argument `-diagLinkTransport nw` (diagnostics only). Multipeer stays the default (`mc`).

- **Discovery:** Bonjour, service type `_digiscope-nw._tcp` (listed in `NSBonjourServices`; a simulator build gets its own type so it never meets the phones). The camera phone advertises under its model name ("iPhone 12"); the remote browses.
- **Connection:** one TCP connection, `includePeerToPeer = true`, so it runs over AWDL when there is no shared network. TCP keep-alive (2 s idle, 1 s interval, 3 probes) notices a dropped link in about 5 s; Multipeer noticed one only when the remote came back (22:26).
- **One remote at a time,** as on Multipeer: a second remote is sent the usual "camera is connected to …" message and closed 1.5 s later; the same remote (by install ID) coming back replaces its stale connection.
- **Same messages, same logs:** both links feed one message handler and one attempt log (`LinkAttemptLog`), so the screens, the photo transfer and `Tools/DeviceTests/link.sh` work unchanged and the numbers compare directly. The log line `link: starting as …` names the transport.
- **Tested so far:** `Tools/MacTests/NWLinkLoopback/run.sh` builds the real `NWLink.swift` on the Mac and passes 9/9: connect (1.0 s), messages both ways, a 3 MB file with matching SHA-256, the busy message to a second remote, the same remote replacing its stale connection. Not yet on the phones.

**Known gap: no encryption.** Multipeer's link is encrypted (required). The prototype's TCP is not; acceptable behind a test switch, not as a default. Before it could become the default: TLS with a pre-shared key agreed at first pairing (for example a short code shown on the camera phone), so a stranger nearby can neither read photos nor send commands.

## 3. Wire format (both links)

Groundwork for a cross-platform link (Android, Windows later): the messages are the same on both links; only the framing differs.

**Message** = `[kind: 1 byte][payload]`
| Kind | Payload |
|---|---|
| 1 packet | JSON `Packet`: `command` (a `RemoteCommand`), `state` (`RemoteState`), `busyWith`, `transfer` (`TransferMessage`), `source` (optional string, sent by a remote only with a `command`: who asked, a fixed label with no device or user identifier — "Siri/Shortcuts on the remote", or "<client> (Mac connector)" with client one of Claude, ChatGPT, Gemini, other; the camera logs "asked by <source>", or "asked by remote" when absent; added by worker-assist, `feat/assist` 70479d8). Optional fields are added over time; older builds ignore unknown fields, and a packet they cannot read is logged ("could not read a message … different app versions?"). |
| 2 live frame | JPEG of the live picture; the remote answers each with the `frameAck` command (flow control). |
| 3 review | `[4-byte big-endian length][overview JPEG][centre JPEG]`. |
| 4 diagnostics request | Remote → camera: the request ID (UTF-8, a short random number), optionally followed by `\|<reason>` (fixed labels, no identifiers; `feat/assist`). The camera answers with kind 5. |
| 5 diagnostics package | Camera → remote (main `c24ebf3`): `[1 byte: request ID length][request ID][zip]`, packages up to 2 MB, on the reliable channel (a Multipeer resource transfer of a 10 KB package stalled silently, 2026-12-12 08:44). Larger packages still go as a file named `camera-diagnostics-<id>.zip` (Multipeer resource; Network.framework file frames). The remote matches the reply by request ID. Received on either link by the same message handler. |

**Multipeer:** each message is one reliable `MCSession` send; files use `sendResource`.

**Network.framework (TCP):** frames `[type: 1 byte][length: 4 bytes big-endian][body]`, body up to 64 MB:
| Type | Body |
|---|---|
| 1 hello | JSON `{"v":1,"name":"iPhone 12","id":"<install ID>","role":"camera"|"remote"}`, sent by each side once connected |
| 2 message | one message as above |
| 3 file begin | JSON `{"name":"<transfer name>","size":<bytes>}` |
| 4 file chunk | up to 256 KB; each sent when the one before has been handed to the network, so live frames go between chunks |
| 5 file end | empty |

Transfer names are `xfer|<item id>|<kind>|<role>|<index>|<count>|<extension>` (`PhotoTransferService`); the receiver checks each file's SHA-256 against the sender's before saving.

## 4. Measuring both

`Tools/DeviceTests/link.sh [launches] [mc|nw]`: the camera phone runs, the remote is relaunched N times (40 s each); `check-link-logs.py` reports per launch the attempts, the time from starting to look to connected, and the network state; PASS needs every launch connected and a median within 5 s.

| Case | Multipeer | Network.framework | When |
|---|---|---|---|
| Shared Wi-Fi | 0.7 s median, 5/5 (2026-12-11 22:21–22:27); **12.3 s median, 6/6, every launch 2 attempts** (2026-12-12 00:57–01:01, see below) | **0.98 s median, 6/6, 1 attempt each** (2026-12-12 01:01–01:05) | done (device session 4) |
| No network (Control Center Wi-Fi off) | 8.7 s median, 8/10 | to measure | morning, with the operator |
| Wi-Fi on, not joined to a network | to measure | to measure | morning, with the operator |
| After a network change | 47 s to reconnect (once) | to measure | morning |

**Why Multipeer took 12 s on shared Wi-Fi in session 4:** in all six launches the remote's first invitation went to a peer named plain "iPhone" (older justScope builds name themselves so), found 0.8 s after starting to look; it never answered, the attempt ended after 10.6 s, and the second invitation, to "iPhone 12", connected in under 0.6 s. So another phone nearby was running justScope as a camera on the Multipeer service (not identified; the iPhone 13 belongs to another fleet tonight and was not touched). The Network.framework prototype uses its own service type and never saw it, so this comparison is not like for like; it does show a real weakness of the current link: with two cameras nearby the remote invites whichever it found last and loses ~10 s on one that does not answer. To fix whichever link stays: prefer the camera phone last connected (by name and install ID), and try another found camera at once instead of waiting out a silent one.

Transfers: `transfer.sh` runs on either link (add `-diagLinkTransport nw` to its launches) for the photo, RAW and video times.

## 5. Decision rule

Network.framework becomes the default only if, on the phones, it connects faster and more reliably in the no-network case, matches Multipeer on shared Wi-Fi, transfers at least as fast, and has encryption (section 2). Otherwise Multipeer stays, with whatever the A/B test shows about Wi-Fi off.

Cross-platform note (to check, not built): AWDL is Apple-only, so an Android or Windows device would meet the phones over a shared network (or a phone's hotspot), or over Wi-Fi Aware where both sides support it. The TCP framing above works on any of those.
