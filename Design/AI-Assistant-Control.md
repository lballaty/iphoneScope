# AI assistants controlling justScope (design)

**File:** Design/AI-Assistant-Control.md
**Description:** How Claude, ChatGPT, Gemini, Copilot, Siri and other assistants can control the justScope camera: architecture, adapters, security, directory submissions, and phasing. Status: **direction agreed by the operator (2026-12-11); details to be confirmed per phase.**
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
**Created:** 2026-12-11
**Last Updated:** 2026-12-14
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): Decisions — the 10 App Shortcut phrases stay; Set Lucky Target has none

## What the operator asked for (2026-12-11, operator's words in quotes)

- "for someone to use our app with claude I guess we would need to build a connector": the agent should "actually control the sw and we just tell it what we are looking to do".
- "someone going into claude on a phone or ipad or mac or even a windows machine … can then have the agent control the scope phone app via mcp".
- "is it enough though that the remote is on internet, the scope phone doesn't need to be right?": yes, see the remote as bridge below.
- "ideally we want to be compatible with as many as possible", and also check "chatgpt for similar functionality and other LLMs as relevant".
- "I'd like to submit the connector to Anthropic as soon as the app is live with the build that supports the function".

## Facts this design rests on (checked 2026-12-11; re-check before each phase)

- **Cloud chat apps call connectors from their own servers, never from the user's device.** Claude: "Claude connects to your remote MCP server from Anthropic's cloud infrastructure, rather than from your local device. This is true across every Claude client, including claude.ai, Claude Desktop, Cowork, and the mobile apps." Remote servers must be public HTTPS on port 443 ([Anthropic](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp)). ChatGPT likewise connects to remote MCP servers, and adding a custom server is web-only ([OpenAI](https://help.openai.com/en/articles/12584461)). The Gemini app takes a hosted MCP URL ([Google](https://support.google.com/gemini/answer/17209137)), Le Chat takes custom remote connectors ([Mistral](https://docs.mistral.ai/le-chat/knowledge-integrations/connectors/mcp-connectors)), and Copilot Studio must reach the server from Microsoft's cloud.
- **Desktop tools can run a local MCP server** and reach the local network: Claude Code (HTTP or stdio, [docs](https://code.claude.com/docs/en/mcp.md)), Claude Desktop through plugins and extensions ([Anthropic](https://support.claude.com/en/articles/10949351-getting-started-with-local-mcp-servers-on-claude-desktop)), Gemini CLI ([docs](https://geminicli.com/docs/tools/mcp-server/)), LM Studio ([blog](https://lmstudio.ai/blog/lmstudio-v0.3.17)), Windows' on-device agent registry (prerelease, [Microsoft](https://learn.microsoft.com/en-us/windows/ai/mcp/overview)), and the Codex side of the ChatGPT desktop app (secondary sources).
- **Directories accept only public HTTPS servers, mostly with OAuth.**
  - Anthropic: the Connectors Directory takes remote servers with OAuth, tool annotations (`title` plus `readOnlyHint`/`destructiveHint`), a privacy policy, docs and a test account. Local servers go in a **plugin** submitted from a public GitHub repository at claude.ai/directory/manage ([connectors](https://claude.com/docs/connectors/building/submission), [plugins](https://claude.com/docs/plugins/submit), [review criteria](https://claude.com/docs/connectors/building/review-criteria), [policy](https://support.claude.com/en/articles/13145358-anthropic-software-directory-policy)).
  - OpenAI: stable public HTTPS, OAuth or no auth, domain verification, website, support, privacy and terms URLs, test cases and a video ([OpenAI](https://developers.openai.com/apps-sdk/deploy/submission)).
  - Google: the Connected Apps platform is in preview (secondary source).
- **Apple:** Siri, Shortcuts and Spotlight drive apps through **App Intents** plus Siri **app skills** (iOS 27.3 developer preview; App Store submission from spring, per secondary sources). Apple has not announced native MCP. Another app (ChatGPT, Claude) cannot call our App Intents directly, but a user's Shortcut can chain "Ask ChatGPT/Claude" with our actions. ChatGPT is a named Siri extension ([Apple](https://support.apple.com/en-mide/guide/iphone/iph0193a9d54/27/ios/27)).

## Architecture: one command layer, thin adapters

The app already turns every remote button into a `RemoteCommand` and every state change into a `RemoteState` (see `RemoteLink.swift`). That command set **is** the assistant API. Every adapter below maps onto it; no adapter adds camera behaviour of its own.

```
                         justScope command layer (RemoteCommand / RemoteState)
           ┌──────────────────────┬───────────────────────────┬───────────────────────────────┐
   (1) App Intents + app skills   (2) local MCP server         (3) online MCP connector
   on the phone/iPad: Siri,        on a computer: Claude Code,  (relay, HTTPS + OAuth): Claude,
   Shortcuts, Spotlight; via       Claude Desktop plugin,       ChatGPT, Gemini app, Le Chat,
   Shortcuts also ChatGPT/Claude   Gemini CLI, LM Studio,       Perplexity, Copilot, on any
                                   VS Code Copilot, Windows ODR device incl. phone and iPad
```

### The remote is the bridge; the scope phone never needs the internet

```
assistant (any device) → its cloud → (3) our relay ←─ internet ── remote (iPhone, iPad or Mac running justScope)
                                                                       │ direct link (MultipeerConnectivity), no network
Claude Code / Desktop on a Mac → (2) local MCP ─→ Mac remote ─────────┤
                                                                       ▼
                                                                  scope phone (camera)
```

- The scope phone keeps exactly what it has today: one paired, encrypted link to one remote. Nothing internet-facing runs on it.
- The **remote** relays commands from the assistant exactly as it relays taps. It needs internet only for adapter (3).
- iOS suspends background apps, so a phone or iPad bridge must keep justScope on screen. A **Mac remote** has no such limit and is the preferred bridge (it depends on the Mac-remote work in build 4).
- **Windows** has no Apple direct link. It reaches the scope either through (3), with an iPhone or iPad remote as the bridge, or through an optional LAN command server on the scope phone (same Wi-Fi; paired; off by default). The LAN server is decided in phase 2 and is not part of phase 1. It should be built as the general **cross-platform link** that the planned Android and Windows apps also need (operator: "eventually we need to also do android anyway and windows for laptops too"), not as a separate mechanism.

### Tools (first cut, mirrors existing commands)

- **Read-only** (`readOnlyHint`): camera state (zoom, focus, exposure, white balance, mode, trigger, picture adjustments, warnings, battery, temperature), shake level, the setups list, the last photo's review image and its setup metadata.
- **Changes settings** (non-destructive): set zoom, focus (auto, tap point, lock), exposure, white balance, mode (Single, Burst, Stack, Video), picture adjustments, loupe area, load a configuration or framing.
- **Takes action:** shutter (with Steady or a timer), start or stop video, arm or disarm the motion trigger, start or stop Repeat.
- **Never via an assistant:** deleting photos, clearing setups, changing where photos are saved (it needs a person at the device for permissions).
- One tool per action (catch-all tools are rejected by Anthropic's review). Every error is specific, for example "Camera phone is hot: Enhanced view paused".

## Security and privacy

- **Pairing:** an assistant gets control only through a remote that the user paired and has open. The relay needs the user to sign in (OAuth) and a one-time pairing code shown on the remote. Control can be revoked on the remote.
- **Visible:** while an assistant is connected, both screens say so ("Controlled by Claude") and log each command with its source (the existing `from the …` marks).
- **Data:** the relay forwards commands and small state, plus review images only when a tool asks for one. It stores no photos and keeps no conversation data (Anthropic policy: "must not collect extraneous conversation data, even for logging purposes"). The privacy policy on justscope.searchingfool.com states this.
- **Latency:** cloud round-trips are too slow for live framing, so tools act on whole intents ("take a stack when steady"), not on continuous movement.

## Phases (see `Design/Development-Plan.md`)

1. **Phase 1, build 5 (after the Mac remote in build 4):**
   - The command layer exposed as **App Intents and Siri app skills** in the app.
   - A **local MCP server inside the Mac remote**, plus a **Claude plugin** in this repository.
   - Tested with Claude Code, Claude Desktop, Gemini CLI and LM Studio.
   - **Submit the Claude plugin to Anthropic as soon as build 5 is live on the App Store** (operator's goal).
2. **Phase 2, build 6:**
   - The **online relay connector** (HTTPS, OAuth, pairing), with the iPhone, iPad or Mac remote as the bridge.
   - Optional Windows LAN server.
   - Submit to Anthropic's Connectors Directory, OpenAI's app directory, Google Connected Apps and others as each requires.
   - Needs: hosting and its running cost, accounts, the website's privacy, terms and support pages, reviewer test accounts, and the operator's go for each live deployment and each submission.

## Decisions

- **Siri phrases stay at the existing 10 App Shortcuts** (lead-f0f2ba, 2026-12-14 21:51 UTC, on the operator's autonomous-work authorisation). Apple allows 10 App Shortcuts per app and justScope has 10. Later actions are App Intents without a built-in phrase. "Set Lucky Target" (Moon or Planet, build 5) is one: it runs from the Shortcuts app and Spotlight, and from Siri through a shortcut the user makes. A built-in phrase for it would mean replacing one of the 10.

## Open points

- Whether a Claude plugin's local MCP server works in Claude Desktop only or also in chat and Cowork. Docs say plugins are usable "in chat, Cowork, and Claude Code"; a local server presumably only where it runs on the user's machine. Verify in phase 1.
- Apple: whether app skills reach App Store review in time for build 5, and whether Apple ships native MCP.
- Windows: the on-device agent registry is still prerelease. Decide in phase 2 whether a Windows bridge app is worth it.
- Re-check every fact above before building each phase. This area changes monthly.
