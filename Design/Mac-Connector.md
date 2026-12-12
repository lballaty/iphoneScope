# The Mac connector: Claude and other assistants control justScope from a Mac

**File:** Design/Mac-Connector.md
**Description:** What the local MCP connector (build 5, AI assistants phase 1) is, how to build it, how to add it to Claude Code, Claude Desktop and the ChatGPT desktop app, what it may and may not do, and how it is tested. Status: **test network only** (the phones' Network.framework link has no encryption yet). Stage A (camera control) is built; stages B (logs) and C (photos) are planned below.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
**Created:** 2026-12-12
**Last Updated:** 2026-12-12
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-assist)

## What it is

`justscope-connector` is a small command-line program for the Mac (no Mac copy of the app). An assistant on the same Mac starts it and talks to it over standard input/output (the Model Context Protocol, MCP). The connector joins the camera phone as **one remote** over the phones' Network.framework link, exactly as a remote iPhone would. Everything it does goes through the same commands as the remote's buttons.

```
Claude Code / Claude Desktop / ChatGPT desktop ──stdio (MCP)──▶ justscope-connector ──link (Wi-Fi)──▶ camera phone
```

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

## Stages B and C (planned, from the operator's ADDs of 2026-12-12 08:21 UTC)

- **B, logs:** `log_summary`, `log_errors`, `log_since` / `log_search` (capped, by capture ID) and `health_check`, over the same package "Send diagnostics" makes (same "no typed text, no identifiers" rules). Needs "Send diagnostics" over the Network.framework link (not built yet; agreed with worker-fieldlink that whoever takes it tells the other first).
- **C, photos:** `live_frame` (the live JPEG the camera already sends, one per request) and `latest_photo` (the review payload the camera already sends after each photo: overview plus full-resolution centre) as MCP image content with the shot's settings; an analysis guide in the descriptions; photos by index and burst/stack frames need new camera-side messages. Images leave the phone only when the assistant asks; the camera phone logs "photo N sent to the Mac connector".
