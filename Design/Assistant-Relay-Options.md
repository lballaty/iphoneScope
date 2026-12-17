# Assistant relay: options for the hosting decision

**File:** Design/Assistant-Relay-Options.md
**Description:** For the operator's decision on hosting and running cost of the hosted relay (Build 6 phase 2). It covers:
- what Claude, ChatGPT and Gemini require of a remote connector;
- four hosting options, with how the remote phone dials out, time limits against the 60 s approval wait, TLS and what the host sees, EU data residency, and monthly cost at 10, 1,000 and 10,000 active users;
- the design reused from Safari Agent;
- a recommendation.

Research only: no accounts, sign-ups or deployments. Every vendor fact was checked on the vendor's own pages on 2026-12-15 and is linked. Anything not found there is marked **not verified**.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07)
**Created:** 2026-12-15
**Last Updated:** 2026-12-15
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07)

## 0. The decision, in one paragraph

The web and phone apps of Claude, ChatGPT and Gemini call a connector **from their own clouds**, so justScope needs one public HTTPS address that we run. The remote phone holds an outbound connection to it, and the relay passes each tool call to that phone. The Mac app's local connector covers desktop assistants with no hosting (`Design/Mac-Local-Connector.md`).

**Recommendation (§5): Cloudflare Workers with Durable Objects.** It is the cheapest at every size, about **$5 a month up to 1,000 active users and about $10 at 10,000**. It has no time limit that conflicts with the 60 s approval, it can keep data in the EU, and it has an OAuth library that supports the current MCP version.

**Supabase** is the close second, at about $25 a month flat at these sizes. Choose it instead if the operator wants Postgres with a dashboard, or already runs Supabase.

The repository's own documents record **no existing hosting account**. They record only the planned website `justscope.searchingfool.com` and the support address (`Design/Development-Plan.md`).

## 1. What each assistant requires of a remote connector

| | **Claude** (custom connectors and the Connectors Directory) | **ChatGPT** (apps / plugins, and the directory) | **Gemini app** (custom apps) |
|---|---|---|---|
| Who can add it | Any plan; Free is limited to one custom connector ([Anthropic](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp)) | Users add it in ChatGPT; directory listing after review ([OpenAI](https://developers.openai.com/apps-sdk/deploy/submission)) | Adult users in the US, personal Google accounts, English, set up on gemini.google.com and then usable on phones too ([Google](https://support.google.com/gemini/answer/17209137)) |
| Where calls come from | "from Anthropic's servers, not from your machine's network interface"; reachable "on the standard HTTPS port (443)" (same page) | Public HTTPS: "For a remote MCP server, include its stable, public HTTPS URL" (submission page) | A server URL Google calls; the server "must follow the standard MCP specifications" (same page) |
| Transport | Streamable HTTP; the older HTTP+SSE "is being deprecated" ([Anthropic](https://claude.com/docs/connectors/building/index#choose-where-the-server-runs)) | "Support the MCP streamable HTTP transport" ([OpenAI](https://developers.openai.com/apps-sdk/deploy)) | Not stated for consumer custom apps. Gemini Enterprise "exclusively supports" Streamable HTTP (secondary; **not verified** for the consumer app) |
| Auth | OAuth 2.0 with DCR or CIMD by default, or Anthropic-held client credentials. Static header (API key) for custom connectors on all plans. No-auth allowed. PKCE S256 on every request. Callback `https://claude.ai/api/mcp/auth_callback`. 10 s limit on discovery, registration and token endpoints, 30 s on refresh ([Anthropic](https://claude.com/docs/connectors/building/authentication)) | OAuth 2.1 code flow with PKCE (S256 required). CIMD, DCR or a fixed client. No machine-to-machine grants. Redirect `https://chatgpt.com/connector_platform_oauth_redirect` ([OpenAI](https://developers.openai.com/apps-sdk/build/auth)). "Public remote MCP submissions don't support API keys, fixed bearer tokens, or nonempty server headers" (submission page) | DCR, or OAuth credentials entered under "Advanced features" (support page). PKCE and published OAuth metadata (Google's guide as reported by search; **not verified** on the page itself) |
| Directory requirements | Every tool has a `title` and `readOnlyHint` or `destructiveHint`. OAuth for authenticated services. Documentation URL, privacy policy URL, support contact, icon. Tested as a custom connector. Seven policy acknowledgments. Any paid plan can submit. Listed as Community by default; Verified review asks for a test account ([Anthropic](https://claude.com/docs/connectors/building/submission)) | Individual or business verification. Domain verification (a token served at a URL). Website, support, privacy and terms URLs, all HTTPS. Exactly 5 positive and 3 negative test cases. A test account with no MFA. A demo video. A country allowlist (submission page) | No public developer listing process found. The page mentions the "Connected Apps Platform" and Developer Mode for testing only (**not verified** beyond that) |
| Limits | Tool call **240 s**; result about 150,000 characters ([Anthropic](https://claude.com/docs/connectors/building/index#design-within-the-size-and-timeout-limits)) | No tool-call time limit published (**not verified**) | None published |

What this means for justScope:
- **OAuth is required** for directory listings in both Claude and ChatGPT, because tools act on a user's own devices. ChatGPT refuses fixed keys for public apps. So the relay also runs an **OAuth 2.1 authorization server** with PKCE, plus DCR or CIMD, and a consent page.
- Each user signs in with a justScope account. That account is the link between "this assistant" and "my paired remote".
- **Required pages:** privacy policy, terms, support and website, all needed by ChatGPT; Claude needs privacy, documentation and support. These belong on `justscope.searchingfool.com`.
- **The 60 s approval fits** Claude's 240 s per call. ChatGPT publishes no limit, so measure it in the first test.

## 2. How the relay works (the same for every host)

```
Claude / ChatGPT / Gemini cloud ──HTTPS POST /mcp (OAuth token)──▶ relay ◀──WSS, dialled out by the remote phone (device token)──┐
                                                                    │                                                         │
                                                         context-free checks                                     justScope remote (iPhone/iPad/Mac)
                                                                    │                                                         │ existing link
                                                         forwards the call to that user's device ─────────────────────────────┘ camera phone
```

- **The remote dials out.** It opens a WebSocket to the relay when justScope is open, and keeps it alive with a ping. The relay never connects to the phone. This is how a phone on any network is reached: the Safari Agent's D-055 addendum says a relay is "APNs for your MCP server".
- **iOS limit:** as `Design/AI-Assistant-Control.md` records, iOS suspends background apps, so a phone or iPad bridge must keep justScope on screen. A Mac remote has no such limit.
  - When no remote is connected, the relay answers at once: "Your justScope remote isn't connected: open justScope on it".
  - The same fast failure as the Mac helper's `app_not_running`.
- **A call:** the assistant POSTs `tools/call`. The relay checks the token, the pairing, rate limits and the kill switch, then forwards the JSON-RPC message to the device. The device runs it through the same `ConnectorServer` and `ConnectorPolicy.decide` as the Mac app, including the approval card. The relay returns the device's answer unchanged.
- **The longest wait is the approval:** up to 60 s for the user, plus the network round trips. The host must keep the assistant's HTTP request open that long.

## 3. Hosting options

### 3.1 Summary

| | **A. Cloudflare Workers + Durable Objects** | **B. Supabase (Edge Functions + Realtime + Postgres)** | **C. Fly.io (a small always-on app)** | **D. AWS (Lambda function URL + API Gateway WebSocket + DynamoDB)** |
|---|---|---|---|---|
| Device connection | WebSocket to the device's own Durable Object, with **hibernation**: idle time is "not billed for duration" ([Cloudflare](https://developers.cloudflare.com/durable-objects/platform/pricing/)) | Realtime channel (WebSocket); the relay function publishes to it | A WebSocket on our own server process | API Gateway WebSocket: connections last at most **2 hours**, idle timeout **10 minutes** ([AWS](https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-execution-service-websocket-limits-table.html)), so the device reconnects and pings |
| Time limits vs the 60 s wait | "There is no hard limit on duration for HTTP-triggered Workers" while the client stays connected ([Cloudflare](https://developers.cloudflare.com/workers/platform/limits/)) ✔ | Edge Function idle timeout 150 s, then 504; wall clock 150 s on Free, 400 s on Pro ([Supabase](https://supabase.com/docs/guides/functions/limits)) ✔ | None: our own process ✔ | API Gateway HTTP API integration limit **30 s** ([AWS](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-quotas.html)) ✘. So use a **Lambda function URL**: function timeout up to 1,800 s ([AWS](https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html)) ✔. The WebSocket integration limit of 29 s applies to the device side only |
| OAuth server | `@cloudflare/workers-oauth-provider` v1: an authorization server and resource server, "full support for MCP 2026-07-28" ([Cloudflare changelog](https://developers.cloudflare.com/changelog/post/2026-10-01-workers-oauth-provider-1x/)) | Supabase Auth as an OAuth 2.1 server with dynamic client registration ([Supabase](https://supabase.com/docs/guides/auth/oauth-server)). Launched as a public beta ([changelog](https://supabase.com/changelog/38022-oauth-2-1-server-capabilities-for-supabase-auth)); current status **not verified** | We run an OAuth server library ourselves | We build or buy one (Cognito not researched) |
| EU data residency | Durable Objects: `jurisdiction("eu")` makes objects "only run and store data within a region" ([Cloudflare](https://developers.cloudflare.com/durable-objects/reference/data-location/)). The Worker (TLS end) runs at the nearest edge, possibly outside the EU; EU-only TLS termination **not verified** | Project region chosen at creation, e.g. Frankfurt, Ireland, Paris or Stockholm, and fixed afterwards ([Supabase](https://supabase.com/docs/guides/platform/regions)) | Regions ams, arn, cdg, fra, lhr ([Fly.io](https://docs.fly.io/reference/regions/)) | Any EU region, e.g. eu-central-1 |
| Lock-in | Medium: Workers and Durable Objects APIs | Medium: Supabase APIs on standard Postgres | Low: a container | High: several AWS services |
| Work for us | Low to medium: one TypeScript Worker plus a Durable Object class | Low to medium: an Edge Function (TypeScript, Deno) and SQL with RLS | Medium plus operations: server, patching, monitoring, failover | Highest: four services and their permissions |

### 3.2 Monthly cost (prices from the vendors' pages, 2026-12-15; USD, before tax)

**Assumptions, the same for every option:**
- An *active user* is one whose remote connected at least once that month.
- Each active user makes **200 tool calls** a month.
- The remote is connected **10 hours** a month.
- There are **400 relay messages** a month (a command down and a result up per call), plus **120 keep-alive pings** (one per 5 minutes while connected).
- About 30 OAuth token refreshes and 20 device connections a month.
- Messages are under 4 KB: status and small previews only, no photos (§4).
- At peak, 5% of active users are connected at once.
- A call keeps relay compute busy about 3 s on average. Approval waits up to 60 s are rare.

| Option | 10 users | 1,000 users | 10,000 users | How it was worked out |
|---|---|---|---|---|
| **A. Cloudflare** | **$5** | **$5** | **≈ $10** | Workers Paid minimum $5 a month, including 10 M requests and 30 M CPU ms ([pricing](https://developers.cloudflare.com/workers/platform/pricing/)). Durable Objects ([pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/)): 1 M requests included, then $0.15 per M, with incoming WebSocket messages counted at 20:1. 400,000 GB-s included, then $12.50 per M GB-s; hibernated idle time is free. At 10,000 users: about 2.5 M Worker requests (included); about 2.5 M Durable Object requests (1.5 M over, about $0.22); 10,000 × 200 × 3 s × 0.128 GB ≈ 768,000 GB-s (368,000 over, about $4.60). |
| **B. Supabase Pro** | **$25** | **$25** | **≈ $26** | Pro from $25 a month, with one Micro compute covered by the included $10 credit. 2 M Edge Function calls included, then $2 per M. 500 peak Realtime connections included, then $10 per 1,000. 5 M Realtime messages included, then $2.50 per M ([pricing](https://supabase.com/pricing)). At 10,000 users: about 2.3 M calls (0.3 M over, $0.60); about 5.2 M messages (0.2 M over, $0.50); 500 peak connections (included). The Free plan (500,000 calls, 200 connections) would cover 10 users; whether it suits production is **not verified**. |
| **C. Fly.io** | **≈ $7.50** | **≈ $7.50** | **≈ $8–15** | Two `shared-cpu-1x` 512 MB machines at $3.69 each for redundancy. Egress $0.02 per GB in North America and Europe; the first 10 single-hostname certificates are free ([pricing](https://docs.fly.io/about/pricing)). At 10,000 users egress is about 16 GB ($0.32); larger machines may be needed (their price was not taken from the page). Our own time running the server is not counted. |
| **D. AWS** | **≈ $0–1** | **≈ $2** | **≈ $15 + DynamoDB** | Lambda: $0.20 per M requests and $0.0000166667 per GB-s (x86); free tier 1 M requests and 400,000 GB-s a month ([pricing](https://aws.amazon.com/lambda/pricing/)). WebSocket: $1.00 per M messages metered in 32 KB units, $0.25 per M connection minutes; first-year free tier 1 M messages and 750,000 minutes ([pricing](https://aws.amazon.com/api-gateway/pricing/)). At 10,000 users: about 5.2 M messages ($5.20), 6 M connection minutes ($1.50), 2.3 M Lambda requests ($0.26 after the free tier), and about 0.88 M GB-s (0.48 M over, about $8). Approval waits are billed as Lambda time. DynamoDB not priced. |

Not included anywhere:
- the domain and the website pages (the SearchingFool site);
- an Apple developer account;
- email for sign-in, if used;
- our time.

Previews would add egress if they are ever turned on (§4). Every figure scales linearly with the call count, so doubling the calls per user doubles the variable part.

### 3.3 TLS and what the host can see

On every option the relay **ends TLS**: the Safari Agent's D-055 addendum calls this the "unavoidable cost of any relay". So the host and the relay code see:
- tool names and arguments;
- answers (status text, setup records, photo ids);
- the user's account id.

They do not see photos, because none are sent by default (§4). They do not see the camera link, which stays between the phones.

Self-hosting on the user's own computer avoids the third party, but needs an always-on box and a public address for each user. The plan lists it as "Optional later, for privacy" (`Design/Development-Plan.md`, Safari Agent variants table).

## 4. The design reused from Safari Agent

From Safari Agent's D-055 addendum and `Design/Development-Plan.md`:

1. **A thick relay with context-free policy only.** The relay enforces:
   - the token and the pairing;
   - which tools a pairing may call (an allowlist of tool names);
   - rate limits;
   - a kill switch for each account and for everyone;
   - the audit log.

   It **never classifies a call.** The safety decisions stay on the device: `ConnectorPolicy.decide` is the one classifier, and the approval card and Stop live in the app. In Safari Agent's words, the server "refuses categories, it never re-derives tiers".
2. **The same decision on both routes, pinned by a test.** The local route (the Mac helper) and the relay deliver the same JSON-RPC message to the same `ConnectorServer`. `Tools/LocalConnector/test.sh` already pins this:
   - 41 of 41 decisions match through the helper, and 41 of 41 with the app closed;
   - a planted mutation fails the gate.

   The relay gets the same gate: a scripted client through a local copy of the relay must give byte-identical answers.
3. **Pairing and revocation.**
   - The user signs in to justScope (OAuth) in the assistant.
   - On the remote, **Pair with assistant** shows a one-time code that the user types in the consent page. This binds the account to that device's token.
   - The remote's assistants screen lists the pairings and can revoke each one, and Stop refuses everything at once.
   - Revoking deletes the device token on the relay, and the next call fails with a clear error.
4. **No full photos by default.** Only status and small facts pass. The plan's later "let the assistant see the picture" is off by default, and when switched on the screen says that the relay host and the assistant's provider both see the picture.
5. **Conversation data:** the relay stores no prompts or answers. The audit log keeps the time, tool, decision and result code, without arguments that carry user text. This matches Anthropic's directory policy as quoted in `Design/AI-Assistant-Control.md`.

## 5. Recommendation

**Cloudflare Workers with Durable Objects**, with Durable Objects in the `eu` jurisdiction:
- **One Durable Object per paired remote.** It holds that phone's WebSocket and, while idle, hibernates at no duration cost. Calls to the same phone are handled one at a time without extra locking.
- **No time limit that conflicts with the 60 s approval.** Supabase allows 150 s, but its limit sits close to a slow network; the AWS gateway's 30 s would need a workaround.
- **Lowest cost at every size:** about $5–10 a month up to 10,000 active users, against about $25 for Supabase.
- **An OAuth server library at v1** that supports MCP 2026-07-28, so the relay speaks the same protocol versions as our `ConnectorServer`.
- **Downsides:**
  - The relay is TypeScript, a second language. That is acceptable because it holds no classification: the policy stays in Swift on the device.
  - EU-only TLS termination is not verified. The Worker runs at the nearest edge even when the Durable Object is in the EU.

**What would change the recommendation:**
- **The operator already uses, or prefers, Supabase:** Postgres with RLS, a dashboard, and SQL audit queries make it worth about $20 a month more. Its Auth OAuth server was in beta, so check its status first.
- **A strict "EU only, including TLS" requirement:** use Supabase in Frankfurt or Paris, or Fly.io in fra or cdg, unless Cloudflare's EU options are confirmed.
- **No third party at all:** self-hosting, later.
- **ChatGPT turns out to cut tool calls short of 60 s:** measure in the first test. A shorter approval or a "pending, ask again" pattern would then be needed on every option.

**Before building, on the operator's go:**
1. Create the account.
2. Deploy a test relay on a test domain.
3. Run the same-decision gate through it.
4. Measure the round trip and the approval wait with Claude's custom connector, then ChatGPT's developer mode, then Gemini's custom app.
5. Put the privacy, terms and support pages on the website before any submission.

Each live deployment and each submission needs the operator's go.
