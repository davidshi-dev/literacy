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

### Delivery (FR-020–FR-022, FR-026–FR-030)

The same queue carries telemetry and reports (006-error-and-feature-reports builds on it).

- **Sent state is where the file lives** (R6). Unsent telemetry stays in `Telemetry/`; once the
  server confirms it, the file moves to `Telemetry/Sent/`. `maintain` trims only `Sent/` (FR-030);
  `recent(_:)` reads both. Nothing is rewritten, so a crash mid-send leaves the item unsent and it
  is sent again (FR-021). Events still `inProgress` in this launch are not sent.
- **`DeliveryQueue`** (LiteracyKit `Delivery/`) owns no state of its own: `pending()` lists unsent
  telemetry from the app and group stores (oldest first, in batches of up to 100) and unsent
  reports; `confirm(_:)` moves or strips them. It takes a `DeliveryTransport` in its initializer.
- **`BackgroundTransport`** wraps one background `URLSession` (R7). Each batch is written to a file
  in `Caches/Delivery/` and handed to an upload task whose `taskDescription` lists the ids it
  carries. The system holds the task until the network returns and finishes it with the app
  closed; on a 200 the delegate calls `confirm`. Force-quit cancels background tasks, so at launch
  and on every return to the foreground the queue asks the session for its tasks and enqueues
  whatever is unsent and not in flight. A batch is never sent while an identical one is in flight.
- **Install identity** (FR-026, FR-027): a random UUID in the App Group's `UserDefaults` on first
  launch; the install key and server URL come from the build (`Config/Server.xcconfig`,
  gitignored, read through Info.plist). With no key in the build the queue stays idle and
  everything waits, which is what the tests and a fresh clone get.
- **Triggers**: launch, foreground, and after each recorded capture or saved report. No timers.

### Server (`server/`, Worker `literacy-api`)

A TypeScript Cloudflare Worker, deployed by a GitHub Action when `server/` changes on `main`.

- Every request carries `Authorization: Bearer <install key>` and `X-Install-ID`; the Worker
  checks the key against the `INSTALL_KEYS` secret (a list, so a key can be rotated) before
  reading the body (FR-026). Anything else gets 401 and nothing is stored.
- `POST /v1/telemetry` (R8): for each entry, writes `telemetry/<kind>/<id>.json` to R2 unless that
  key exists, and only then one Analytics Engine data point, so a resent entry is stored and
  counted once (FR-022). Replies 200 once all are stored.
- R2 holds the raw JSON for 90 days through a bucket lifecycle rule; Analytics Engine keeps three
  months (FR-029, R9).
- The owner queries Analytics Engine from Grafana Cloud (R10) by time, install, stage and outcome
  (FR-028), and reads full entries from R2.

## Constitution Check

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | Sends exactly: telemetry events, error entries and benchmarks as stored (counts, timings, language ids, short error strings, no text or images, R3), the install id and the app version. Goes only to the owner's Worker and its Cloudflare storage. No account. |
| II. Apple frameworks first | ✅ | App: Foundation `URLSession` only. Server: Workers runtime; dev-only `wrangler`, `vitest`, `@cloudflare/vitest-pool-workers` (R11, `docs/LICENSES.md`). Nothing ships in the app. |
| III. Shared core | ✅ | `DeliveryQueue` and `BackgroundTransport` in LiteracyKit; the app only wires triggers and the background-session callback |
| IV. Test-first core | ✅ planned | `DeliveryQueueTests` with a fake transport; server tests in Miniflare; Sim flow with the recording stand-in (`quickstart.md`) |
| V. One channel at a time | ✅ | Delivery only; no new capture behaviour |
| VI. Fewest taps | ✅ | Zero taps: nothing to start or confirm |
| Performance | ✅ | All sending is off the main actor; batches of 100; the background session uploads from files, so a capture never waits on the network (FR-004) |

## Layout

```
Packages/LiteracyKit/Sources/LiteracyKit/
  Telemetry/      TelemetryStore (Sent/ folder, trim Sent/ only), TelemetryEvent, CaptureTelemetry
  Delivery/       DeliveryQueue, DeliveryItem, DeliveryTransport, BackgroundTransport, InstallIdentity
Packages/LiteracyKit/Tests/LiteracyKitTests/
  DeliveryQueueTests, TelemetryStoreTests (+ Sent/), Support/FakeTransport
App/
  AppServices        builds the queue and transport
  LiteracyApp        triggers on launch/foreground; background-session completion handler
  Testing/UITestProfile  -uitest-server recording: a transport that writes requests to the container
Config/Server.xcconfig   (gitignored) LITERACY_API_URL, LITERACY_INSTALL_KEY
server/
  wrangler.toml      name literacy-api; R2 bucket literacy-r2, Analytics Engine dataset literacy_telemetry; cron (006)
  src/index.ts       routing and the install-key check
  src/telemetry.ts   POST /v1/telemetry
  test/              vitest in Miniflare
.github/workflows/server.yml   test, then wrangler deploy
tools/test.sh server           runs the server tests
```

`tools/pull_telemetry.sh` reads `Sent/` as well, until it is removed once FR-020 is met.
