# Plan: Telemetry

**Spec**: [spec.md](spec.md)

## Approach

### On the phone (built)

`TelemetryStore` in LiteracyKit keeps one small JSON file per capture event and per error entry
under `Documents/Telemetry/`, written in every build, capped by count with oldest-first eviction.
`CapturePipeline` reports stage timings and, through an error hook, handled failures.
`CaptureSession` assembles the event (steps, passage count, language pair) and writes it; the
pipeline stays free of the language pair and the store. `TelemetryStore.recent(_:)` returns
snapshot entries for anything that attaches them. `tools/pull_telemetry.sh` copies the folder to
the Mac.

### Delivery on the phone (Story 4)

One queue carries telemetry and reports; `006-error-and-feature-reports` adds reports to it.

- **Sent state is where the file lives** (R6). Unsent telemetry stays in `Telemetry/`; once the
  server confirms it, the file moves to `Telemetry/Sent/`. `maintain` trims only `Sent/`;
  `recent(_:)` reads both. Nothing is rewritten, so a crash mid-send leaves the item unsent and it
  is sent again. An event still `inProgress` is never sent: it goes once it finishes, or once `maintain` marks it `interrupted`.
- **No server in the build.** With no install key or URL (tests, a fresh clone, a build made before
  the server existed) `InstallIdentity` returns no config, the queue sends nothing, and `maintain`
  caps every file as it does today, so telemetry never grows without bound.
- **Rejected batch.** A 400 or 413 means the phone wrote something the server will never accept.
  The batch's files move to `Telemetry/Rejected/` (capped like `Sent/`, read by `recent(_:)`) and one
  error entry records the reply's `error` text, so the failure shows in the next send and nothing
  loops. 401, 429, 5xx and network errors leave the batch unsent for the next attempt.
- **`DeliveryQueue`** (LiteracyKit `Delivery/`) owns no state of its own: `pending()` lists unsent
  telemetry from the app and group stores (oldest first, in batches of up to 100) and unsent
  reports; `confirm(_:)` moves or strips them; `reject(_:reason:)` sets them aside. It takes a
  `DeliveryTransport` in its initializer.
- **`BackgroundTransport`** wraps one background `URLSession` (R7). Each batch is written to a file
  in `Caches/Delivery/` and handed to an upload task whose `taskDescription` lists the ids it
  carries. The system holds the task until the network returns and finishes it with the app
  closed; the delegate reads the status (and the `error` text of a 400 or 413) and calls `confirm`
  or `reject`. Force-quit cancels background tasks, so at launch and on every return to the
  foreground the queue asks the session for its tasks and enqueues whatever is unsent and not in
  flight. A batch is never sent while an identical one is in flight.
- **Install identity**: a random UUID in the App Group's `UserDefaults` on first launch; the
  install key and server URL come from the build (`Config/Server.xcconfig`, gitignored, read
  through Info.plist).
- **Triggers**: launch, foreground, and after each recorded capture or saved report. No timers.

### Event library (Stories 6 and 7)

Declarations live in LiteracyKit next to the recorder; a declaration is a name and an ordered list of typed
fields (number, flag, choice, id). Recording validates against it, writes the event JSON through
`TelemetryStore` (so the folders, caps and delivery are unchanged) and returns at once. The "what is sent"
screen reads the same declarations. On the server, `telemetry.ts` keeps the raw event in R2 and passes each
new event to a `Backend` (`write(event, installID)`); Analytics Engine is the first, filling its columns from
fields in declaration order. A ClickHouse or InfluxDB adapter implements the same interface, so the choice
is a Worker change, never an app release.

### Server (`server/`, Worker `literacy-api`)

A TypeScript Cloudflare Worker, deployed by a GitHub Action when `server/` changes on `main`.

- **Routes.** `src/index.ts` routes and authenticates; each route is its own module.

  | Route | Key | Module | Spec |
  |---|---|---|---|
  | `POST /v1/telemetry` | install | `telemetry.ts` | this spec, Story 4 |
  | `POST /v1/reports` | install | `reports.ts` | `006-error-and-feature-reports` Story 3 |
  | `GET /v1/files/<id>/<token>/<name>` | none (the token) | `files.ts` | `006-error-and-feature-reports` Story 3 |
  | `GET /v1/word-reports`, `GET /v1/word-reports/<id>` | owner | `owner.ts` | `008-recognition-quality` Story 3 |
  | cron every 5 minutes | n/a | `issue.ts` | `006-error-and-feature-reports` Story 3 |

  Anything else is 404. Replies are JSON; errors are `{"error": "<reason>"}` (`data-model.md`).
- **Keys.** An install route needs `Authorization: Bearer <key>` with the key in the
  `INSTALL_KEYS` secret (comma-separated, so a new key can go in before the old one comes out) and
  an `X-Install-ID` UUID. The owner routes need the `OWNER_KEY` secret; an install key is refused
  there. Keys are compared in constant time, before the body is read. Anything else gets 401 and
  nothing is stored.
- **`POST /v1/telemetry`** (R8): validates the whole batch first (1 to 100 entries, a known kind, a
  UUID id, an object body; otherwise 400 or 413 and nothing stored). Then, for each entry, writes
  `telemetry/<kind>/<id>.json` to R2 unless that key exists, and only for a new key one Analytics
  Engine data point (`data-model.md`), so a resent entry is stored and counted once. Replies 200
  once all are stored.
- **Retention**: R2 deletes `telemetry/` 90 days after upload through a bucket lifecycle rule;
  Analytics Engine keeps three months (R9).
- **Daily limits** (`limits.ts`, used by telemetry and reports): per install and UTC day, 1,000
  telemetry entries and 20 reports. The phone counts what it has sent today (UTC day, in the
  group `UserDefaults`) and `DeliveryQueue.pending()` stops handing out telemetry at 1,000, so
  the server's limit is a backstop for a build that misbehaves. A count that must not race needs one atomic counter per
  install id: a Durable Object keyed by install id (R13). Past the
  limit the Worker replies 429 and stores nothing; the phone keeps the item unsent and sends no
  more of that kind until the next UTC day, so it does not hit the limit again on every trigger. A key shipped in the build is not secret, so the limit, not the key, is
  what bounds a stranger; per-device attestation is not planned.
- **Privacy**: the Worker stores no IP address, no `CF-Connecting-IP` and no request headers
  besides the install id and app version; Workers Logs and Logpush stay off (`[observability]
  enabled = false`).
- **Querying**: the owner reads Analytics Engine from Grafana Cloud (R10) by time, install, stage
  and outcome, and full entries from R2 in the dashboard.

## Server setup (owner, once)

1. **Worker** `literacy-api` exists (created as a placeholder). Secrets, under Settings →
   Variables and Secrets, type Secret:
   - `GITHUB_TOKEN`: fine-grained token, `davidshi96/literacy` only, Issues read and write (set).
   - `INSTALL_KEYS`: one key from `openssl rand -hex 32`; the same key goes in
     `Config/Server.xcconfig` as `LITERACY_INSTALL_KEY`.
   - `OWNER_KEY`: another `openssl rand -hex 32`, kept in the password manager and exported on the
     Mac as `LITERACY_OWNER_KEY` for the backtest.
2. **R2** bucket `literacy-r2` (created). Lifecycle rule: prefix `telemetry/`, delete objects 90
   days after upload. No rule for `reports/`.
3. **Deploys**: a Cloudflare API token from the "Edit Cloudflare Workers" template, scoped to the
   account, saved as GitHub repository secret `CLOUDFLARE_API_TOKEN`, and the account id as
   `CLOUDFLARE_ACCOUNT_ID`.
4. **App build**: `Config/Server.xcconfig` with `LITERACY_API_URL =
   https:/$()/literacy-api.<subdomain>.workers.dev` (the `$()` keeps xcconfig from reading `//` as a
   comment) and `LITERACY_INSTALL_KEY`.
5. **Grafana Cloud** (free): add a ClickHouse data source pointing at
   `https://api.cloudflare.com/client/v4/accounts/<account id>/analytics_engine/sql`, with a
   Cloudflare API token scoped to Account Analytics: Read as the bearer token.

## Grafana starter queries

Each runs on the `literacy_telemetry` dataset (columns in `data-model.md`); `$timeFilter` and
`$__interval_s` are Grafana's.

```sql
-- Captures by outcome
SELECT toStartOfInterval(timestamp, INTERVAL '1' HOUR) AS t, blob2 AS outcome, SUM(_sample_interval) AS captures
FROM literacy_telemetry WHERE blob1 = 'event' AND $timeFilter GROUP BY t, outcome ORDER BY t

-- Time to first shown and per-step durations, p50 and p95
SELECT quantileWeighted(0.5)(double4, _sample_interval) AS first_shown_p50,
       quantileWeighted(0.95)(double4, _sample_interval) AS first_shown_p95,
       quantileWeighted(0.95)(double7, _sample_interval) AS recognize_p95,
       quantileWeighted(0.95)(double11, _sample_interval) AS translate_p95
FROM literacy_telemetry WHERE blob1 = 'event' AND $timeFilter

-- Errors by stage
SELECT blob2 AS stage, blob13 AS message, SUM(_sample_interval) AS errors
FROM literacy_telemetry WHERE blob1 = 'error' AND $timeFilter GROUP BY stage, message ORDER BY errors DESC

-- One install
... AND index1 = '<install id>'
```

## Constitution Check

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | Sends exactly: telemetry events, error entries and benchmarks as stored (counts, timings, language ids, short error strings, no text or images, R3), the install id and the app version. Goes only to the owner's Worker and its Cloudflare storage; no IP address is stored. No account. |
| II. Apple frameworks first | ✅ | App: Foundation `URLSession` only. Server: Workers runtime; dev-only `wrangler`, `vitest`, `@cloudflare/vitest-plugin`, `typescript` (R11, `docs/LICENSES.md`). Nothing ships in the app. |
| III. Shared core | ✅ | `DeliveryQueue` and `BackgroundTransport` in LiteracyKit; the app only wires triggers and the background-session callback |
| IV. Test-first core | ✅ planned | `DeliveryQueueTests` with a fake transport; server tests in Miniflare; Sim flow with the recording stand-in (`tasks.md`) |
| V. One channel at a time | ✅ | Delivery and the "what is sent" screen; no new capture behaviour |
| VI. Fewest taps | ✅ | Sending takes zero taps; the "what is sent" screen is one tap from More |
| Performance | ✅ | All sending is off the main actor; batches of 100; the background session uploads from files, so a capture never waits on the network; `maintain` stays a directory listing |

## Layout

```
Packages/LiteracyKit/Sources/LiteracyKit/
  Telemetry/      TelemetryStore (Sent/ and Rejected/ folders, trim), TelemetryEvent, CaptureTelemetry
  Delivery/       DeliveryQueue, DeliveryItem, DeliveryTransport, BackgroundTransport, InstallIdentity
Packages/LiteracyKit/Tests/LiteracyKitTests/
  DeliveryQueueTests, TelemetryStoreTests (+ Sent/, Rejected/, no config), Support/FakeTransport
App/
  AppServices        builds the queue and transport
  LiteracyApp        triggers on launch/foreground; background-session completion handler
  Testing/UITestProfile  -uitest-server recording | offline: a transport that writes requests to the container
Config/Server.xcconfig.example   LITERACY_API_URL, LITERACY_INSTALL_KEY (the real file is gitignored)
server/
  wrangler.toml      name literacy-api; R2 literacy-r2; Analytics Engine literacy_telemetry; cron */5; observability off
  src/index.ts       routing and keys
  src/telemetry.ts   POST /v1/telemetry and the data point
  src/reports.ts, issue.ts, files.ts, owner.ts   (006-error-and-feature-reports plan)
  test/              vitest in Miniflare; GitHub and Analytics Engine stood in for
.github/workflows/server.yml   test, then wrangler deploy (main only)
tools/test.sh server           runs the server tests
```

`tools/pull_telemetry.sh` reads `Sent/` and `Rejected/` as well, until it is removed once delivery is
built.
