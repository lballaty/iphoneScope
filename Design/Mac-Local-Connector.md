# The Mac app's local connector (Build 6, phase 2, step 1)

**File:** Design/Mac-Local-Connector.md
**Description:** How desktop assistants on a Mac (Claude Desktop, ChatGPT for Mac, Antigravity, Gemini CLI, Claude Code) reach justScope through the Mac Catalyst app with no hosting. Covers how each assistant adds a local MCP server, how a sandboxed App Store app can provide one, which tools come first, and the one tool layer and approval model that the later hosted relay also uses. Status: **design accepted by the lead (a790523); first slice and step 2 built (§6): eight tools (three read, four reversible, revert_edit which always asks), catalogue, policy, dual-era server, helper, socket host, approval card and assistants screen, checked on the Mac and in the simulator. Not yet signed or run with a real assistant (§7).** Vendor facts checked against primary documentation on 2026-12-15.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
**Created:** 2026-12-15
**Last Updated:** 2026-12-27
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, assistants-off-by-default): Assistants off until turned on, and how it is found

Operator decisions this follows (`Design/Development-Plan.md`, "Build 6: AI assistants, phase 2"):
- "for macos we can combine as you suggested no reason not to" (2026-12-15, about 11:37 UTC): the Mac app carries the connector itself, with no hosting.
- "continue the builds which are not blocked" (about 11:45 UTC): the hosted relay waits for the hosting decision. This connector does not.

## 0. What already exists (read before anything else)

Build 5 left a working local MCP server: **`Tools/MacConnector`** (`justscope-connector`, described in `Design/Mac-Connector.md`).
- It is a command-line program built from the repository with `swiftc`. It is not part of the app, and it is not signed for distribution.
- It joins the camera phone as **one remote** over the phones' Network.framework link. It offers 22 tools:
  - 13 camera tools, one per App Intent;
  - 5 log tools;
  - 3 picture tools;
  - `list_setups`.
- It **refuses to start without `--test-network`**, because that link is not encrypted yet (`Design/Link-Transports.md` §2, "Known gap: no encryption").
- Its tests pass at the merge into this branch (aa3764d), with no devices: wire contract (128 names), tool schema (22 tools) and loopback (54 checks).

So this note does not start from zero. The following parts carry over:
- **Reused:** the shared handlers (`DigiScope/AssistantControl.swift`, `AssistantText.swift`) and the "one tool per App Intent" rule. The approach of compiling app files unchanged into a Mac tool, and testing them with a scripted client, also carries over.
- **New:**
  - The server moves **into the Mac Catalyst app**, so an App Store user gets it with the app.
  - The first tools are **review tools on the Mac's own Photos library**. They need no phone and no link.
  - One tool catalogue and one policy serve both the local route and the later relay.
- **Found while checking:** the Build 5 server speaks only the older MCP versions (`2024-11-05` to `2025-06-18`, `Tools/MacConnector/MCPServer.swift`). The current MCP version is **`2026-07-28`**, which drops the `initialize` handshake. A current-only client fails against a server that knows only the handshake versions ([MCP versioning](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning), "Compatibility Matrix": "Modern | Legacy | Fails"). The new server must be **dual-era** (§4.4).

## 1. How each desktop assistant reaches a local MCP server on macOS today

Every row was checked on 2026-12-15 in the vendor's own documentation. "stdio" means the assistant starts our program and talks to it over its standard input and output.

| Assistant on the Mac | Local transport | How the user adds it | What it needs from us |
|---|---|---|---|
| **Claude Desktop** | stdio. The config file names a command that Claude Desktop starts itself ("configuring Claude Desktop to automatically start the Filesystem Server whenever you launch the application") | Settings → Developer → Edit Config, which opens `~/Library/Application Support/Claude/claude_desktop_config.json`. Add the server under `mcpServers` with `command` and `args`, then quit and reopen Claude ([MCP docs, Connect to local servers](https://modelcontextprotocol.io/docs/develop/connect-local-servers)). Or install a **desktop extension** (`.mcpb`): Settings → Extensions → Advanced settings → Install Extension… ([Anthropic](https://support.claude.com/en/articles/10949351-getting-started-with-local-mcp-servers-on-claude-desktop)) | An executable path: the helper inside the app (§2). Optionally a `.mcpb` bundle. |
| **Claude Desktop, remote ("custom connector") route** | none locally. "The connection to your MCP server originates from Anthropic's servers, not from your machine's network interface." Local servers in `claude_desktop_config.json` "are a separate mechanism and do use your local network" ([Anthropic](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp)) | n/a | **A localhost URL cannot work as a custom connector.** That is the hosted relay's job (Build 6 phase 2, later). |
| **ChatGPT desktop app** (and Codex CLI, IDE extension; "share one configuration") | stdio ("Servers that run as a local process (started by a command)") or Streamable HTTP | Settings → **MCP servers** → **Add server**, choose **STDIO**, give the command, Save, then **Restart**. Or `[mcp_servers.justscope]` with `command`/`args` in `~/.codex/config.toml`. "ChatGPT web doesn't read local Codex configuration files" ([OpenAI](https://learn.chatgpt.com/docs/extend/mcp?surface=cli)) | The same executable path. |
| **ChatGPT plugin directory, desktop-only** | stdio | "Local MCP submissions are limited to approved partners" ([OpenAI](https://developers.openai.com/plugins/deploy/desktop-only)) | Not open to us without OpenAI's approval. Users add the server by hand instead. |
| **Antigravity** (app, IDE and `agy` CLI) | stdio (`command`, `args`, `env`, `cwd`) or Streamable HTTP (`serverUrl`) | App: Customizations → Installed → MCP Servers → **+**. CLI: `agy mcp add justscope -- <path>`. File: `~/.gemini/config/mcp_config.json` ([Google](https://antigravity.google/docs/mcp/)) | The same executable path. |
| **Gemini CLI** | stdio, SSE or Streamable HTTP | `mcpServers` in `~/.gemini/settings.json`. `trust: true` "bypasses all tool call confirmations"; the default is to ask ([Gemini CLI](https://geminicli.com/docs/tools/mcp-server/)) | The same executable path. |
| **Gemini app** (web and phones) | none locally. Custom apps take "the MCP server URL", "You can only connect custom apps in the Gemini web app", US, 18+, English, personal accounts ([Google](https://support.google.com/gemini/answer/17209137)) | n/a | The hosted relay, later. **Gemini Mac app:** Google documents no MCP support. Only secondary sources mention it, saying it is not supported, so it is treated as unsupported. |
| **Claude Code** | stdio or HTTP | `claude mcp add justscope -- <path>` ([docs](https://code.claude.com/docs/en/mcp.md), as in `Design/Mac-Connector.md`) | The same executable path. |

**Result:**
- **One stdio program serves every desktop assistant listed.** A loopback HTTP port is not needed by any of them, and Claude Desktop's local route accepts only a command.
- The web and phone apps of all three vendors reach a connector **only from their own cloud**, so they need the relay.

## 2. How a sandboxed Mac Catalyst App Store app can provide it

### 2.1 Constraints (all from Apple's primary documentation)

- **Sandbox is mandatory:** "To distribute a macOS app through the Mac App Store, you must enable the App Sandbox capability" ([App Sandbox](https://developer.apple.com/documentation/security/app-sandbox)). Our Catalyst entitlements already have it: `Config/DigiScope-MacCatalyst.entitlements` holds app-sandbox, photos-library, and network client and server.
- **A helper tool may be embedded,** in `Contents/MacOS`, signed with the app ([Embedding a command-line tool in a sandboxed app](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app)).
  - The documented recipe signs the tool with "just these two entitlements: `com.apple.security.app-sandbox` and `com.apple.security.inherit`".
  - **That recipe does not fit our case.** Apple DTS (Quinn, "Resolving App Sandbox Inheritance Problems", [forum 706390](https://developer.apple.com/forums/thread/706390)) describes what happens when a program signed with `inherit` is started by a process that is not sandboxed: it traps with "Process is not in an inherited sandbox". Claude Desktop, ChatGPT and the CLIs are not sandboxed parents.
  - The fix DTS gives is to run the child **in its own sandbox**, signed with `app-sandbox` and without `inherit`.
  - *Note on the source: the forum page itself was rate-limited (HTTP 429) when fetched. The quotes come from the search index of Apple's forums, and they agree across threads 706390, 678124 and 770046. Re-read it before building the signed helper.*
- **App groups give the IPC.** "Apps within a group can communicate … using IPC mechanisms including Mach IPC, XPC, POSIX semaphores and shared memory, and UNIX domain sockets." "In macOS, use app groups to enable IPC communication between two sandboxed apps." For a UNIX socket, "The path to the socket needs to be in your app group container", and its name is limited to `SOCK_MAXADDRLEN` (104) bytes ([App Groups entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups)).
- **App Review rules that apply** ([App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)):
  - **2.4.5(ii):** "self-contained, single app installation bundles and cannot install code or resources in shared locations." So the app must **not write** Claude's or ChatGPT's configuration files itself. Doing so is also outside its sandbox (2.5.2: "may not read or write data outside the designated container area").
  - **2.4.5(iii):** apps may not "spawn processes that continue to run without consent after a user has quit the app." The helper is started by the assistant, not by us, and it exits when the assistant closes its input.
  - **2.4.5(iv)** and **2.5.2:** no downloading or installing code. The helper ships inside the reviewed bundle.

### 2.2 Options

| Option | How | For | Against |
|---|---|---|---|
| **A. Bundled stdio helper + app-group UNIX socket** (recommended) | `Contents/MacOS/justscope-mcp`, signed with `app-sandbox` and the app group, **without** `inherit`. The assistant starts it. It connects to `<group container>/mcp.sock`, which the running app listens on, and passes messages through unchanged. | Works with every assistant in §1. No port is open to other local programs: the socket is reachable only by members of our app group. All tools and all policy stay in the app. The helper is about 150 lines and holds no logic. | Needs a second signed executable in the bundle (a new build target). The socket path length must fit 104 bytes with long user names (§2.4). |
| B. The app itself is the stdio server | The config points at the app's own executable with a flag | One binary | Every assistant launch would start a second copy of the Catalyst app with no window. Photos access would be checked per process. Catalyst apps are not built to run headless. **Rejected.** |
| C. Loopback HTTP inside the app (Streamable HTTP on 127.0.0.1) | The app listens on a local port (`network.server` is already entitled) | No helper | **Claude Desktop's local route accepts only a command** (§1). Any local program can connect, so it needs a token and the spec's Origin checks against DNS rebinding. **Not in v1.** It may come back later for HTTP-only clients. |
| D. Helper + XPC Mach service | The app vends `<group>.mcp` through XPC | Typed IPC | An ordinary app can't register a launchd Mach service without a launch agent (`SMAppService`), which brings 2.4.5(iii) consent. More moving parts than A for the same result. |
| E. Keep the Build 5 command-line connector | As today | Already works for camera control on a test network | Not an App Store artefact. It stays the developer and test route (§3b). |

### 2.3 What the user does (option A)

1. Install justScope from the Mac App Store, open it once, and allow Photos access.
2. In justScope: **Photo → Assistants…** (built in step 2, §6), then **Copy** under Claude Desktop, ChatGPT for Mac, Antigravity, Gemini CLI or Claude Code. The app puts the right text on the clipboard, with the helper's real path, for example `/Applications/justScope.app/Contents/MacOS/justscope-mcp`, and shows the next step in the assistant's own words. For Claude, that is "Settings → Developer → Edit Config, paste, quit and reopen Claude".
3. Optional: **Save Claude extension…** writes a `.mcpb` file wherever the user picks (a save panel, so it stays inside the sandbox rules), and the user opens it in Claude. *Not verified:* whether a `.mcpb` binary server may point at an executable **outside** the bundle. The [MCPB manifest spec](https://github.com/modelcontextprotocol/mcpb/blob/main/MANIFEST.md) shows only in-bundle paths ("self-contained"). If it may not, the `.mcpb` would carry its own copy of the helper, which is a second signing question. **The clipboard route comes first.**
4. The app shows **"Connected: Claude"** while an assistant session is open, with a **Stop** button that closes every session and refuses new ones until it is switched back on.

### 2.4 When the app is not running, and other edge cases

- **App closed:** the helper finds no socket. It answers MCP normally, but every tool returns one clear error: "justScope isn't open on this Mac. Open it, then ask again." It also logs this to its standard error, which Claude Desktop keeps in `~/Library/Logs/Claude/mcp-server-justscope.log` ([MCP docs](https://modelcontextprotocol.io/docs/develop/connect-local-servers)).
  - **The helper does not open the app itself in v1.** Approvals have to be shown in the app, so it must be open and visible anyway. Opening it silently would also be a surprise. *To try later:* opening our own app from a sandboxed helper with NSWorkspace.
- **App quits mid-call:** the socket closes and the call ends with the same error. No partial edit is left: Photos edits are atomic through `PHContentEditingOutput`.
- **Several assistants at once:** each helper is its own connection, served one call at a time through the same queue, with a rate limit as in Build 5.
- **Socket path:** `~/Library/Group Containers/<group id>/mcp.sock`. With a 20-character user name and a group id like `group.com.liborballaty.digiscope`, it is about 90 bytes, inside the 104-byte limit. If the path is longer, the app uses a shorter name (`s`) and logs it. A self-check at start-up logs the length.
- **Photos access denied:** the tools answer "Photos access is off for justScope: System Settings → Privacy & Security → Photos". The same text as the review module.

## 3. Which tools

### 3a. Usable now on the Mac, review only (the Mac's own Photos library, no phone)

Every tool calls the review module's existing code (`DigiScope/Review/`). No tool adds behaviour.

| Tool | Class | What it does | Code it calls |
|---|---|---|---|
| `review_status` | read | App version; Photos access; counts in Recent (24 h), the justScope album and All photos; edits in progress; whether a just-taken check is pending; which assistants are connected | `ReviewPhotoLibrary` (access, sources), `JustTakenCheck` |
| `list_recent_photos` (`source`: recent / album / all, `limit` ≤ 50) | read | Date, size, favourite, rejected, edited, and whether it has a justScope setup record. Returns an opaque photo id for later calls. | `ReviewPhotoLibrary.open`, `info` |
| `get_setup_record` (`photo`) | read | The setup record written into the photo (scope, eyepiece, magnification, framing fields, capture place), as the info sheet shows it | `SetupRecord.readFields` (`.framingFields`) |
| `just_taken_status` | read | The last just-taken checks: arrived after N s, or not in Photos | `JustTaken` lines |
| `open_photo` (`photo`) | changes the screen only | Shows the photo in the Mac app. **Returns no picture in v1** (the plan: "First version: status and small previews only") | `ReviewRootView` selection |
| `flag_photo` / `reject_photo` (`photo`, `on`) | reversible change | Favourite in Photos / justScope's own reject mark | `setFlagged`, `setRejected` |
| `apply_edit` (`photo`, the `PhotoEdits` values) | reversible change (Photos keeps the original) | Same adjustments as the editor | `PhotoEditPipeline`, `save` |
| `revert_edit` (`photo`) | **asks in the app** (throws away the edit) | Revert to original | `revert` |
| *(not offered)* delete, share, send, export | — | `Design/AI-Assistant-Control.md`: "Never via an assistant: deleting photos" | — |

**Part 2's first slice:** `review_status`, `list_recent_photos` and `get_setup_record`. All three are read-only, so no approval is needed yet. The approval path is built with `revert_edit`.

### 3b. Camera control from the Mac: a product decision, not built here

The Mac would have to become a **remote** on the camera phone's link. Today the Mac Catalyst app is review only ("there is no camera role", `Development-Plan.md`).

| Option | What it takes | Effort | Risks |
|---|---|---|---|
| **1. Catalyst app as a remote over MultipeerConnectivity** (today's default link) | MultipeerConnectivity is available on Mac Catalyst 13.0+ (Apple's framework page). The remote screens need to work at Mac size. `Design/Mac-Remote.md` lists what differs. | Medium-large: the remote UI, the review transfer to the Mac, and a device test slot | Multipeer's known connect hangs (`Link-Transports.md` §1). The Mac's Wi-Fi and Bluetooth state matter. The phone still needs one remote at a time, so the Mac would take the remote's place. |
| **2. Catalyst app as a remote over Network.framework** | The link Build 5's connector already speaks (`NWLink.swift`) | Medium: the client exists in `Tools/MacConnector` | **Not encrypted yet.** TLS with a pairing code must come first (`Link-Transports.md` §2), on both phones. |
| **3. Keep `Tools/MacConnector` as the developer route** | Nothing new | None | Test network only. Not for App Store users. |
| **4. Through the hosted relay later** | The remote phone dials out to the relay | Part of the relay work | Blocked on the hosting decision. |

**Recommendation for the lead and operator:**
- Option 2 only after the link has TLS and pairing.
- Option 1 if Multipeer is kept as the default.
- Either way, the camera tools reuse Build 5's 13 tools and handlers unchanged, through the same catalogue (§4).

## 4. One tool layer for the local route and the relay

### 4.1 Where things live

```
assistant ─stdio─▶ justscope-mcp (helper: bytes only) ─app-group socket─┐
                                                                        ▼
later: assistant cloud ─HTTPS─▶ relay (context-free policy) ─outbound─▶ justScope app
                                                                        │
                          ConnectorServer (MCP JSON-RPC, dual-era) ◀────┘
                                   │
                          ConnectorCatalog (tool names, schemas, annotations, class)
                                   │
                          ConnectorPolicy.decide(...)  ← the only classifier
                                   │
                    review module / AssistantControl handlers (existing code)
```

- **`ConnectorCatalog`** (pure Swift, no UIKit; tested on the Mac with `swiftc`):
  - Each tool has a name, description, input schema and MCP annotations: `readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint: false`.
  - Each tool also has a **class**: `read`, `reversible`, `asks` or `refused`.
  - Both routes serve the same catalogue, and the relay copies its tool list from it.
- **`ConnectorPolicy`** is the only place a decision is made. Following the Safari Agent rule (D-055 addendum: "`src/core.js` stays the only classifier — the server **refuses categories**, it never re-derives tiers"):
  - The **app** decides each call: routine, ask the user, or refuse.
  - The later **relay** applies only context-free checks: tool allowed for this pairing, rate limit, kill switch, audit. It never reclassifies a call.
  - **Pinned by a test:** the same input gives the same decision through the stdio route and through the relay's message path, both feeding the one `decide`.
- **`ConnectorServer`** handles MCP framing only. It is the same code for the socket and, later, for the relay's channel.

### 4.2 Approval model

- **read:** runs. It is logged and shown in the app's assistant list ("Claude read 3 photos' info").
- **reversible** (flag, reject, apply an edit): runs, with a line in the app ("Claude flagged a photo — Undo").
- **asks** (revert an edit, and any later irreversible action: delete, share or send if they are ever offered): the app shows a sheet naming the photo and the action, with **Allow** and **Don't allow**. The tool waits up to 60 s, then answers "Not allowed (no answer in justScope)".
  - The assistant's own approval prompt does not count. Clients differ: Gemini CLI's `trust: true` skips its prompts entirely, so the app's sheet is the only reliable gate.
- **refused:** never runs. The answer says why, for example "Deleting photos is not available to assistants."
- **Stop** in the app refuses everything until it is switched back on.

### 4.3 Always-on log line, every call

```
connector: <tool> client=<Claude|ChatGPT|Antigravity|Gemini CLI|other> args=<redacted summary> decision=<ran|asked:allowed|asked:refused|asked:timeout|refused:<reason>> ms=<total> result=<ok|error:<short>>
```

- It goes through the existing always-on log (`DiagnosticsLog` / `ReviewLog`), so it is in "Send diagnostics".
- **Argument rules:**
  - Photo ids are cut to 8 characters, as `ReviewLog.ref` does.
  - Typed text goes through `DiagnosticsText` redaction.
  - Edit values are logged as numbers.
- The client name comes from the MCP `clientInfo`, or from `_meta` for modern clients.
- The helper also logs `connected`, `app not running` and `closed` to its standard error, which the assistants keep in their own logs.

### 4.4 Protocol

- **Dual-era server** ([MCP versioning](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning)):
  - It answers `initialize` for `2025-11-25` and earlier.
  - It answers modern requests carrying `_meta` with `io.modelcontextprotocol/protocolVersion`, for `2026-07-28`.
  - It implements `server/discover`, which "Servers **MUST** implement".
  - It returns `UnsupportedProtocolVersionError` (−32022) with the supported list.
- The transport is stdio, one JSON message per line. Nothing but protocol goes to standard output.
- The Build 5 `Tools/MacConnector/MCPServer.swift` should move to the same shared protocol code later. That is a separate step, so its tests stay as they are now.

## 5. What could not be verified, and what a signed run needs

**Not verified (no signed run possible: this Mac is not registered with the developer account):**
- That a helper signed with `app-sandbox`, without `inherit`, embedded in a Catalyst app, passes App Store ingestion and App Review. DTS's advice covers the signing. App Review acceptance of a helper meant to be started by other apps is **unverified**, and is the main review risk. *Mitigation:* say so in the review notes and give reviewers a test path ("install Claude Desktop, paste the config").
- That a Catalyst app can host the app-group socket. App groups for Catalyst use the iOS `group.` form registered in the developer account. The macOS team-ID form needs no registration but may not apply to Catalyst. To check when the Mac is registered.
- `.mcpb` with an executable outside the bundle (§2.3).
- Claude Desktop's and ChatGPT's actual launch of a sandboxed helper. The DTS fix is documented, but no run has been made here.
- Whether Google ships MCP in the Gemini Mac app. No primary source says it does.
- Whether App Review accepts the clipboard setup text naming other companies' apps. Probably fine (it is user-initiated), but unverified.

**What a signed run on this Mac needs:**
- The Mac registered with the team.
- A development profile for the app id with the App Groups capability and the group.
- A signed helper target.
- Then:
  1. Paste the setup into Claude Desktop and check that Claude starts the helper (its log in `~/Library/Logs/Claude/`).
  2. Run the three read tools against a throwaway Photos library: the macOS Photos app can make and switch libraries (hold Option while opening Photos).
  3. Repeat with ChatGPT desktop and Antigravity.
  4. Check that the always-on log lines match each call.

**What Part 2 can test without signing:**
- The catalogue, policy and server, as pure code on the Mac with `swiftc`, like `ReviewRoutingCheck`.
- The helper, built unsigned, driven by a scripted MCP client (legacy and modern): it passes messages to a test socket host that runs the same `ConnectorServer` with a fake photo source. It must also answer "justScope isn't open" when no socket is there.
- The Mac Catalyst build (it compiles), and the iOS builds (unchanged: the connector code is in `#if targetEnvironment(macCatalyst)`, apart from the pure shared layer).
- On the iOS simulator, a UI test can run the three read tools in-process through a test switch, against the simulator's Photos with the test photos made by `MakeTestPhotos`. This checks the real `ReviewPhotoLibrary` answers.

## 6. First slice: what is built (Part 2)

| Part | File | What it does |
|---|---|---|
| Catalogue | `DigiScope/Connector/ConnectorCatalog.swift` | The three read tools, plus delete, share and send as refused entries: in the catalogue but never listed, so calling one gives a clear refusal, not "unknown tool". |
| Policy | `DigiScope/Connector/ConnectorPolicy.swift` | `decide(tool:arguments:stopped:)` is the only classifier. It handles unknown tools, refused tools, Stop, and every bad-argument form, and fills in defaults. |
| Server | `DigiScope/Connector/ConnectorServer.swift` | Dual-era MCP. Every refusal is structured: a JSON-RPC error with `data.code`, or a tool result with `isError` and `structuredContent`. Every call writes one always-on line, and every answer carries its decision (`_meta` `com.justscope/decision`). |
| Socket | `DigiScope/Connector/ConnectorSocket.swift` | The app-group UNIX socket and the app's host. It rejects paths over 103 bytes with `path_too_long`. The app group is `group.` plus the app's bundle id, so the app and the helper agree on it. |
| Tools | `DigiScope/Connector/ConnectorReviewTools.swift`, `ConnectorPhotoKitSource.swift` | `review_status`, `list_recent_photos` and `get_setup_record`, on the review module's own PhotoKit code. They never ask for Photos access themselves. The capture place is reported as present or not, never as coordinates. |
| App start | `DigiScope/Connector/ConnectorHost.swift`, one hook in `ContentView.swift` | On the Mac, the app listens on the socket. Without an app-group container (unsigned builds) it logs that it isn't listening and why. On iPhone and iPad nothing starts, except the simulator self-test. |
| Helper | `Tools/LocalConnector/Helper/main.swift` (`build-helper.sh`) | `justscope-mcp` passes messages through unchanged. When the app isn't open, it answers itself with the same server and policy: the client still connects, refused tools are refused the same way, and tool calls fail at once with `app_not_running`. When the app opens mid-session it replays the handshake, and when the app quits it falls back. |

**Step 2 (assignment -06), built:**

| Part | File | What it does |
|---|---|---|
| Reversible tools | `ConnectorCatalog.swift`, `ConnectorReviewTools.swift`, `ConnectorPhotoKitSource.swift` | `open_photo` shows the photo in the review screen and returns no picture. `flag_photo` sets Photos' Favourite. `reject_photo` sets justScope's mark; nothing is deleted. `apply_edit` uses the review module's own non-destructive edits, and only the values given change. All go through `ConnectorPolicy.decide` and run without asking. |
| `revert_edit` | same | Always asks. The user is never asked about a photo that isn't there: that gives `photo_not_found` straight away. |
| Approval queue | `ConnectorApprovals.swift` | One request is shown at a time and the others wait in order. Each shown request has its own 60 s limit, and no answer counts as Don't allow. Stop answers every waiting request as refused. Each step writes an always-on line ("connector: approval asked / shown / allowed / not allowed / timed out", "connector: Stop: N approval(s) answered as refused"). |
| Approval card | `ConnectorApprovalView.swift` | Names the assistant, the action and the photo (when it was taken and its size, never its id). It has a countdown, "N more waiting", Allow, Don't allow, and Stop all assistants. It is drawn over the review module and fits 320 × 693 pt and the iPad. |
| Assistants screen | `ConnectorScreen.swift`, `ConnectorCenter.swift` | Reached from the review module's More menu on the Mac and from Photo → Assistants… (⌥⌘A). It shows:<ul><li>"What an assistant can do", in plain words, with **Turn on Assistants** while off (Mac only);</li><li>the state: listening, or not listening and why (off, not a Mac, no app group in this build, or failed);</li><li>On/off. **Off by default since 2026-12-27** (operator: "assistant can be off by default but it should be clear to the user that it is available and how to turn it on"). `ConnectorSwitch`: a new install starts off, a stored choice stands, and someone who already used it or copied setup text (`connectorUsed`) keeps it on. Nothing listens while off. The menus read "Assistants… (Off)", and a one-time tip in Review on the Mac points to ⋯ → Assistants…;</li><li>Stop, which refuses at once, is logged and survives a relaunch, and Resume;</li><li>setup text to copy for Claude Desktop, ChatGPT for Mac, Antigravity, Gemini CLI and Claude Code;</li><li>the last 20 requests (time, assistant, tool, decision; no photo ids).</li></ul>It notes when the build has no helper yet. |
| Review screen hooks | `ReviewRootView.swift`, `ReviewCommands.swift`, `ReviewPhotoLibrary.reloadRejected` | Shows a photo an assistant opens, switching to All photos when needed, and reloads after an assistant's change. |

- Every new on-screen text is a SwiftUI literal or `String(localized:comment:)`, with a translator comment where unclear. Assistant names, tool names and the setup snippets are shown verbatim. No string catalog was added.
- Stop is read by the server from the app's own flag, not from UserDefaults. A launch argument for the same key would otherwise hide a Stop pressed during that launch (found while writing the tests).

**Not built yet:** the signed helper target embedded in the app, and the App Groups capability. Both need the Mac's registration.

**Checks:**
- **`Tools/LocalConnector/test.sh`**, on the Mac with no app, no phone and no signing. It drives the real helper and socket host with a scripted client in both protocol eras, and also covers:
  - every refusal path, each giving a structured error and exactly one log line;
  - the pinned policy, with and without the app;
  - the app not running, opening, and quitting mid-session, each measured;
  - the log line's form, with no full ids and no typed text in it.
  - A planted policy difference in the helper made the no-app policy gate fail, as it should. In step 2 the planted difference was `revert_edit` running without asking, and the gate caught it.
  - Since step 2 it also covers:
    - every tool in both eras, with bad arguments for each tool;
    - approvals allowed, not allowed, timed out and stopped, through the real queue, and the queue's order;
    - the list of recent requests.
- **`DigiScopeUITests/ConnectorSelfTests`**, run by `Tools/ReviewMeasurements/review-ui-simulator.sh`. It runs the same server against the simulator's real Photos library holding the MakeTestPhotos pictures. Since step 2 it also runs the reversible tools, setting each back afterwards, and `revert_edit` answered through the real queue. It expects "connector self-test: PASS 11/11".
- **`DigiScopeUITests/ConnectorScreenTests`**, at 320 × 693 pt and on the iPad. It covers:
  - the screen: state, setup text, Copy, and Stop kept after a relaunch, then Resume;
  - the approval card: Allow then Don't allow; a time-out then Stop all assistants;
  - that the card fits.
  - Screenshots go to the run's `shots` folder.

## 7. The operator's check with Claude Desktop (later, not done by an agent)

This needs the Mac registered with the developer account and a signed justScope build that has the helper inside it. It also changes Claude Desktop's own settings, which is why it is the operator's step. All three tools only read, so the real Photos library is safe to use.
- **Do not** switch the Mac's system Photos library for this test: with iCloud Photos on, switching libraries starts a new sync.
- A separate macOS user account is the cleaner option if wanted.

1. Install the signed justScope build on the Mac and open it once. When macOS asks about Photos, choose **Allow Full Access**.
2. Quit Claude Desktop.
3. Keep a copy of Claude's current settings. In Finder choose **Go → Go to Folder…**, enter `~/Library/Application Support/Claude`, and copy `claude_desktop_config.json` to the Desktop, if the file exists.
4. Open justScope, then choose **Photo → Assistants…** in the menu bar. The same screen is also under the **⋯** (More) button in the review screen. Open **Claude Desktop** and choose **Copy**. The text is a `justscope` entry under `mcpServers` whose `command` is the helper inside the installed app, for example `/Applications/justScope.app/Contents/MacOS/justscope-mcp`. The screen should say **Listening**.
5. Open Claude Desktop. Choose **Claude → Settings… → Developer → Edit Config**, paste the entry into the file, save it, then quit Claude completely and open it again.
6. In a new chat, open **Add files, connectors, and more** (bottom left of the message box) → **Connectors** → **Manage connectors**. You should see **justscope** with three tools: review status, list photos and photo's setup record.
7. Ask, one at a time. Claude asks before each tool; allow it.
   - "What can justScope see on this Mac?" You should see the app version, Photos access, and photo counts.
   - "List my five newest photos." You should see five dates and sizes.
   - "Show the setup record of the newest one." You should see its setup record, or "No justScope setup record in this photo".
   - "Delete that photo." It should be refused: "Deleting photos is not available to assistants".
8. Quit justScope and ask the first question again. You should see "justScope isn't open on this Mac. Open it, then ask again." straight away.
9. Afterwards the lead checks two logs:
   - Claude's log of the helper: `~/Library/Logs/Claude/mcp-server-justscope.log`, with "connected to justScope" and "app not running";
   - justScope's **Send diagnostics**, with one `connector: …` line per question.
10. To undo, put back the copied `claude_desktop_config.json`, or delete the `justscope` entry, and reopen Claude.

