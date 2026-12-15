# The Mac connector: Claude and other assistants control justScope from a Mac

**File:** Design/Mac-Connector.md
**Description:** What the local MCP connector (build 5, AI assistants phase 1) is, how to build it, how to add it to Claude Code, Claude Desktop and the ChatGPT desktop app, what it may and may not do, and how it is tested. Status: **test network only** (the phones' Network.framework link has no encryption yet). Stages A (camera control), B (logs) and C (photos) are built; device check pending.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
**Created:** 2026-12-12
**Last Updated:** 2026-12-15
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07): on the shared, dual-era protocol code

## What it is

`justscope-connector` is a small command-line program for the Mac (no Mac copy of the app). An assistant on the same Mac starts it and talks to it over standard input/output (the Model Context Protocol, MCP). The connector joins the camera phone as **one remote** over the phones' Network.framework link, exactly as a remote iPhone would. Everything it does goes through the same commands as the remote's buttons.

```
Claude Code / Claude Desktop / ChatGPT desktop ──stdio (MCP)──▶ justscope-connector ──link (Wi-Fi)──▶ camera phone
```

- **Shared protocol code (since 2026-12-15).** The MCP layer is the one the Mac app's connector uses (`DigiScope/Connector/ConnectorServer.swift`, compiled unchanged).
  - It is dual-era: `initialize` for 2025-11-25 and earlier, and per-request `_meta` for 2026-07-28 with `server/discover`.
  - Every refusal is structured, and every call writes one always-on line.
  - The tools, answers, rate limit and `--test-network` refusal are unchanged.
  - `Tools/MacConnector/check-both-eras.py` checks both eras. The move is its own commit, so it can be reverted alone.
- **Same answers as Siri.** Every tool calls the same handler as the matching App Intent (`DigiScope/AssistantControl.swift`, compiled into the connector unchanged), so the answer is word for word what Siri says, for example "Zoom 3.0× (was 1.0×)."
- **The link code is the app's own.** `DigiScope/NWLink.swift` is compiled unchanged (worker-fieldlink's link; wire format in `Design/Link-Transports.md`). The connector's message types are small mirrors of the app's, checked against the app's declarations by `Tools/MacConnector/check-wire-contract.py`.
- **The camera phone logs who asked.** Each command carries the source "Claude (Mac connector)" (or "ChatGPT (Mac connector)", "Gemini (Mac connector)", "Assistant (Mac connector)", from the assistant's client name), and the camera phone writes "asked by Claude (Mac connector)" next to it. No device, camera or connector ID is written anywhere.

## Tools (stage A)

| Tool | Same as App Intent | Changes |
|---|---|---|
| `camera_status` | Camera Status | nothing (read-only) |
| `list_setups` | (the intents' name lookup) | nothing (read-only) |
| `take_photo` (`when`: now, when_steady, after_2/5/10_seconds) | Take Photo | takes a photo |
| `video` (`action`: start/stop, `when`) | Start or Stop Video | records |
| `repeat` (`action`: start/stop, `when`) | Start or Stop Repeat | interval shooting |
| `motion_trigger` (`action`: arm/disarm) | Arm or Disarm Motion Trigger | trigger |
| `set_mode` (`mode`: single/burst/stack/video) | Set Shooting Mode | mode |
| `set_zoom` (`zoom`: 1–20) | Set Zoom | zoom |
| `set_focus` (`focus`: auto/centre/infinity) | Set Focus | focus |
| `set_exposure` (`exposure`: auto, minus_2 … plus_2) | Set Exposure | exposure |
| `set_exposure_compensation` (`ev`: −3…3) | Set Exposure Compensation | exposure |
| `load_configuration` (`configuration`: name) | Load Configuration | settings |
| `select_framing` (`framing`: name) | Select Framing | settings |

## Safety

- **Test network only, for now.** The connector refuses to start unless it is given `--test-network`, and says why. The Network.framework link is not encrypted yet, so anyone on the same network could read or send link messages. TLS with a pairing code comes with the link work, before testers get the connector.
- **Nothing deletes or sends data.** No tool deletes photos, changes or deletes saved setups, or sends anything anywhere. Every tool is marked `destructiveHint: false`; the two read-only tools are marked `readOnlyHint: true`.
- **The phone's own questions stay on the phone.** When the camera phone would ask before a stack, video or Repeat run ("Phone too hot – start anyway?", very low battery, almost no storage), the connector does not start it and answers "Needs confirmation on the phone: …".
- **Rate limit.** At most one camera action a second and 20 a minute; reads at most three a second.
- **Long photos don't block.** A timer, "when steady" or a stack answers "started" within about 5 s; `camera_status` then reports the outcome ("Last Mac connector request: take photo – Stack taken …").
- **One remote at a time.** The connector is a remote like any other: if a remote phone already has the camera, the connector waits and says so.

## Build and add it to an assistant

Build (on the Mac, from the repository):

```
Tools/MacConnector/build.sh
```

The program is then `Tools/MacConnector/build/justscope-connector`. In the commands below, replace `/path/to/iphoneScope` with where the repository is on your Mac.

On the camera phone, open justScope on the Network.framework link (for now a test switch: the launch argument `-diagLinkTransport nw`). The phone and the Mac must be on the same Wi-Fi network.

**Claude Code** ([docs](https://code.claude.com/docs/en/mcp.md)):

```
claude mcp add justscope -- /path/to/iphoneScope/Tools/MacConnector/build/justscope-connector --test-network
```

**Claude Desktop** (Settings → Developer → Edit Config, file `claude_desktop_config.json`; [docs](https://support.claude.com/en/articles/10949351-getting-started-with-local-mcp-servers-on-claude-desktop)):

```json
{
  "mcpServers": {
    "justscope": {
      "command": "/path/to/iphoneScope/Tools/MacConnector/build/justscope-connector",
      "args": ["--test-network"]
    }
  }
}
```

**ChatGPT desktop app** (checked 2026-12-12 in OpenAI's docs, not assumed): the ChatGPT desktop app, Codex CLI and IDE extension "support MCP servers", both "STDIO servers" (a local process) and Streamable HTTP. Add it in **Settings → MCP servers → Add server**, choose **STDIO**, give the command, then **Restart**, or in `~/.codex/config.toml` ([docs](https://learn.chatgpt.com/docs/extend/mcp?surface=cli)):

```toml
[mcp_servers.justscope]
command = "/path/to/iphoneScope/Tools/MacConnector/build/justscope-connector"
args = ["--test-network"]
```

Publishing it in OpenAI's plugin directory as a "desktop-only" plugin (local stdio) is limited to approved partners ([docs](https://developers.openai.com/plugins/deploy/desktop-only)). Not tried with ChatGPT yet. ChatGPT on a phone can use justScope through the Shortcuts route (a shortcut that asks ChatGPT, then runs a justScope action).

Example prompts: "What's the camera doing?", "Zoom to 4 and focus on the centre", "Take a stack when the phone is steady", "Load my Moon configuration".

## Tests

- **Mac, any time** (`Tools/MacConnector/test.sh`, no phone, never on the phones' link):
  - wire contract: every mirrored name, type, raw value, camera number and the preflight rule against the app's sources (it fails on a planted rename, type change, raw-value change or wrong number);
  - tool schema: one tool per App Intent, valid input schemas, annotations, nothing that deletes or sends, the `--test-network` gate, the stdio handshake;
  - loopback: a fake camera on the real `NWLink.swift` (its own test-only Bonjour type) and the tools called as Claude calls them: answers, rate limit, a long stack, the preflight refusal, a spoken configuration name, the source label on every command, no IDs in the log.
- **Devices, only inside a device slot** (`Tools/DeviceTests/run-all.sh --only connector`): the connector joins the real camera phone (Network.framework link) and runs status, setups, zoom, mode, focus and one photo; the camera phone's log must show the commands "asked by Claude (Mac connector)" and no connector ID.

## Log tools (stage B, built; operator's ADD of 2026-12-12 08:21 UTC: "analyze logs to make sure all is working well")

Read-only tools over the camera phone's **always-on log**, exactly as "Send diagnostics" and "View the log" give it, and nothing more:

| Tool | What it returns |
|---|---|
| `log_summary` | The package's `summary.txt` (version, model, session, settings, warnings, self-check results) and the log's line, error, warning and self-check counts |
| `log_errors` (`since` or `minutes`, `context` 0–5) | Every error, warning and self-check line, with the lines around it (» marks the problem lines) |
| `log_since` (`since` or `minutes`, `limit` ≤ 500) | The lines since a time, the newest kept when over the limit |
| `log_search` (`query` and/or `capture`, `since`/`minutes`, `limit` ≤ 500) | Lines containing a text, or every line of one capture ID (a photo from the shutter to Photos) |
| `health_check` (`minutes`, default 30) | One verdict: warnings, battery, heat and storage now; then, over the last N minutes, self-check failures, photos not saved, saves still pending, ignored shutter presses (with reasons), link drops, unexpected ends, memory warnings, heat and log overflow. "All working" or what isn't. |

- **How:** the connector asks the camera phone for its Send-diagnostics package over the link. This was built for this stage: the camera phone now answers the request on the Network.framework link too, through `NWLink`'s file channel; agreed with worker-fieldlink 2026-12-12. The connector unpacks the package with macOS's `ditto` into a temporary folder, reads it and removes it. A package is reused for 20 s, so a few calls in a row ask the phone once.
- **Logged on the camera phone:** "Mac connector asked for this phone's log over the Network.framework link (request N); log read by Mac connector health_check last 30 min". The request carries a fixed label, never an identifier. An older camera that doesn't know the label still answers, because the reply is matched by its request number.
- **Privacy:** the phone has already replaced typed names with ‹text N› and logs no device or install ID. As a second guard, every line and the summary pass again through the app's own redaction (`DiagnosticsText.swift`, compiled into the connector). The tools show time, level, capture ID and event; the per-line app/device/iOS fields are left out.
- **Tests:** in the loopback, the fake camera sends a real zip: 707 lines with a planted self-check failure, a failed save, an ignored press, one capture to follow, and a typed name in curly quotes. `health_check` must report all three problems, `log_since` must cap at 500 lines, and no output may contain the typed name or any camera, connector or device ID. On the devices, `connector.sh` runs `health_check`, `log_summary` and `log_search`, and needs the camera's "log read by Mac connector" line.

## Picture tools (stage C, built; operator's ADD of 2026-12-12 08:21 UTC: "have claude analyze the images being taken for issues"; camera-side changes approved by the lead 08:54, on feat/assist)

| Tool | What it returns |
|---|---|
| `latest_photo` (`back` 0–4, `include_log`, default on) | One of the camera's last 5 photos (`back` 0 = the newest), as two JPEG images the assistant can see: the overview (1280 px on the long side) and the **full-resolution centre** (1024 × 1024 px at 100%, where focus can be judged). With them, the **settings it was taken with** (shutter, ISO, EV, focus and lens position, white balance, zoom, RAW, picture adjustments), its motion peak and "moved during the shot", for a burst or stack the frame scores, and that shot's lines from the camera's log, found by its capture ID. |
| `burst_or_stack_frames` (`back` 0–4) | Every frame of a burst or stack as a 320 px picture, with its score (sharpness, halved when the phone moved), its motion peak and whether it was kept: to explain a ranking or a soft stack. |
| `live_frame` | One fresh live picture (about 540 px wide, or the loupe area when a remote's loupe is on), to check framing before shooting. |

- **On the camera phone** (`DigiScope/ShotRecords.swift`, `ShotInfo.swift`; small hooks in `CameraModel.swift`):
  - The camera keeps its last 5 photos **in memory only**: each one's settings as it was taken, its motion, the frames' scores and 320 px thumbnails, and its review. Nothing is written to disk.
  - The newest photo's record is in the state (`lastShot`, optional; older remotes ignore it).
  - A remote asks for one with message kind 7 and gets kind 8: `[4-byte JSON length][ShotReply][review]`. Kinds 5 and 6 are taken or left free: 5 is main's diagnostics package.
  - The connector asks only a camera whose state has `lastShot`. With an older camera, `latest_photo` falls back to the newest review it received.
  - Logged: "shot record: photo N (…settings…)", and "photo N (review K KB[, 10 frame thumbnails]) sent to the remote Mac connector on request", with no ID.

- **Analysis guide** in both descriptions:
  - focus is judged on the 100% centre;
  - blur with a direction or a high motion peak means shake;
  - wavy detail that changes between shots means heat shimmer;
  - softness everywhere means focus;
  - exposure from the overview: blown whites, too dark;
  - eyepiece vignetting.

  Changes are **suggested as tool calls for the user to confirm**, never made from an analysis unless asked.
- **Where the pictures come from:** what the camera already sends a remote.
  - After every photo it sends a review (overview and centre) to its connected remote, as it does to a phone remote. The connector keeps only the newest in memory and gives it to the assistant only when `latest_photo` is called. Nothing is saved on the Mac.
  - Live frames come one per acknowledgement. The connector doesn't acknowledge frames unless `live_frame` is called, so the camera doesn't stream to the Mac all the time.
- **Logged on the camera phone:** "photo review sent to the remote Mac connector (N KB: overview and full-resolution centre)", with no ID. Every remote gets this line, not only the connector. This needs a line in the privacy text (for Publishing): with the connector, photos reach the user's assistant only when it asks for them.
- **Not done:**
  - A 1600 px review instead of 1280. It would make every remote's review bigger; left as it is unless asked.
  - A sharpness score for Single photos. The camera computes scores only to rank burst and stack frames, and doesn't spend the work on a single photo.
- **Example prompts:** "Why is this blurry?", "Is my focus right?", "Is the exposure OK for the moon?", "Look at the live picture: is the bird in the middle?".
- **Tests:**
  - **Loopback:**
    - The fake camera keeps photo records like the real one and answers kind 7 in the real format.
    - `latest_photo` must say "no photo yet" before any shot.
    - After a stack and a Single photo, the newest must come with the settings it was taken with and its log lines, as two JPEG image contents of 1280 × 960 and 1024 × 1024.
    - `back` 1 must give the stack, with "12 frames, 9 kept"; `back` 3 must say only 2 are kept.
    - `burst_or_stack_frames` must give 12 frame pictures with their scores, and say a Single photo has none.
    - `live_frame` must ask for exactly one frame.
  - **Schema:** the three picture tools are read-only.
  - **Devices:** `connector.sh` takes a Single photo and a burst, then calls `latest_photo` (newest and `back` 1), `burst_or_stack_frames` (10 pictures) and `live_frame`. It needs the camera's "photo review sent to the remote Mac connector" line.
