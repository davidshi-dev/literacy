# Tasks

All on-device telemetry is implemented.

- [ ] Write and run the not-yet-automated Sim checks (Stories 1 and 2) (see "Checks still to automate" below) and record results
- [ ] Delivery (Story 4): the "Delivery" section below.
- [ ] "What is sent" screen (Story 5): the "Story 5" section below.

**Cost and benefit fields, and cheap reads** (Story 3)

- [x] Story 3: `TelemetryStore.recent(_:)` lists files with their modification date, decodes only the newest few, and runs off the main actor; `flush()` is not called from the main thread on the Report path. Test with 700 fixture events: only 10 decoded.
- [x] Story 3: `TelemetryStep` gains a duration (optional, older events still decode); `TelemetryEvent` gains the first-shown time; `CapturePipeline` and `CaptureSession` record them. Tests in `TelemetryStoreTests` and `CapturePipelineTests`.
- [x] Story 3: a numbers-only `RereadRecord` per considered passage on the event (outcome, reason when not attempted, confidence and character counts before and after); test it holds no text (the `Passage`/`CGImage` grep (see "Checks still to automate" below) still matches nothing).
- [ ] ⚑ Run Story 3's checks (see "Checks still to automate" below).

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Story 1] Simulator: Capture a drawn Chinese screen; force-quit; relaunch; read the container's telemetry (`tools/test.sh` scan; `pull_telemetry.sh` against the container) → One event: pair, passage count, every step `succeeded` with times and counts, words collected and new, overall `succeeded`; output filterable. (the telemetry scan reads the container; the event's fields are not all asserted)
- [ ] [Story 1] Simulator: Push activity past the cap, leave To Learn open → Exactly the cap of events, newest kept.
- [ ] [Story 1] Simulator: The same drawn screen with telemetry on and off, debug timings, translator latency fixed → Capture-to-view differs by ≤ 50 ms.
- [ ] [Story 1] Simulator: Close a capture while it translates → Translate `cancelled`, overall `cancelled`, no error entry.
- [ ] [Story 1] Simulator: Force-quit mid-translation; relaunch → That event is `interrupted`.
- [ ] [Story 1] Simulator: 20 drawn captures with `-uitest-translator installed` → No download banner; any `downloadable` availability note still has translate `succeeded`.
- [ ] [Story 1] Simulator: 30 drawn captures, some failing, then read the container's telemetry → Every capture and error present; the failing ones are identifiable from the file alone. (replaces "a week of use"; "< 5 minutes" is a person's time and is advisory)
- [ ] [Story 2] Simulator: `-uitest-translator failing`; capture; force-quit; relaunch → Error entry written before the UI shows the failure; still in the container after a force-quit.
- [ ] [Story 3] Simulator: Debug mode off: no timing line, no benchmark in Setup. On: both appear; run the benchmark and pull → Benchmark in telemetry.
- [ ] [Story 3] Simulator: Seed ~700 events (`-uitest-seed`), tap Report → The form opens at once; reading the 10 newest events ≤ 50 ms (debug timing).
- [ ] [Story 3] Simulator: 30 drawn captures with the re-read on (`-uitest-reread`), read the telemetry → Every step has a duration; each event has the first-shown time; the re-read's per-passage numbers show attempted, changed and refused counts and no text.

**Delivery** (Story 4). The shared queue and server; `006-error-and-feature-reports/tasks.md` adds
reports on top. LiteracyKit code test-first.

*Setup*

- [x] [P] `server/`: `package.json` (dev-only `wrangler`, `vitest`, `@cloudflare/vitest-plugin`, `@cloudflare/workers-types`, `typescript`, exact versions per research R11), `tsconfig.json`, `vitest.config.ts` using the `cloudflareTest` plugin, `wrangler.toml` with `name = "literacy-api"`, R2 binding `BUCKET` → `literacy-r2`, Analytics Engine binding `TELEMETRY` → dataset `literacy_telemetry`, cron `*/5 * * * *`, `[observability] enabled = false`, and a placeholder `src/index.ts` returning 404. `npm test` passes with no tests run. Add the tools to `docs/LICENSES.md` (dev-only, not shipped) (R11). Also a Durable Object binding `LIMITS` (class `InstallLimits`, SQLite-backed, with its migration) in `wrangler.toml` (R13).
- [x] [P] `tools/test.sh`: a `server` group (`cd server && npm ci && npm test`), included in `all`; `docs/testing.md` names it.
- [x] [P] `Config/Server.xcconfig.example` with `LITERACY_API_URL` and `LITERACY_INSTALL_KEY` (empty); `Config/Server.xcconfig` gitignored; `project.yml` uses it as the app target's config file (optional include, so a fresh clone builds); `App/Resources/Info.plist` gains `LiteracyAPIURL` and `LiteracyInstallKey` from those settings (R12). `xcodegen generate` and the build pass with the file absent.

*Foundational: on the phone*

- [x] Failing tests in `TelemetryStoreTests`: `markSent(ids)` moves `<id>.<kind>.json` into `Sent/`; `unsent()` lists only top-level files, oldest first by `createdAt`, skipping events still `inProgress`; `recent(_:)` reads both folders; `reject(ids)` moves them into `Rejected/`; `maintain` trims `Sent/` and `Rejected/` only and never removes an unsent file even past the cap (R6); with no server set up (`nil` config) `maintain` caps all files as today.
- [x] Implement those tests in `Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/TelemetryStore.swift`.
- [x] [P] Failing tests, then `Delivery/InstallIdentity.swift`: the id is a UUID created on first read and stable after (stored in a `UserDefaults` passed in; the app passes the App Group suite); key and URL are read from a bundle info dictionary; empty key or URL → `nil` config.
- [x] Failing `DeliveryQueueTests` with `Support/FakeTransport`: `pending()` returns telemetry batches of ≤ 100 entries from every store given (app and group), oldest first; `confirm(batch)` calls `markSent` on the right store; a 401, 429, 5xx or network failure changes nothing; a 400 or 413 calls `reject` and records one error entry with the reply's `error` text; a batch already in flight (per the transport's `inFlight()` ids) is not returned; a `nil` config returns nothing.
- [x] Implement `Delivery/DeliveryItem.swift` (a batch: kind, ids, request body), `Delivery/DeliveryTransport.swift` (protocol: `send(_:)`, `inFlight() async -> Set<UUID>`) and `Delivery/DeliveryQueue.swift` (`flush()` sends everything pending; `confirm`) until the queue tests pass. Body as in `data-model.md` (`{"entries":[{"kind","id","body"}]}`).
- [x] Failing tests, then `Delivery/BackgroundTransport.swift`: builds the `URLRequest` (`POST <url>/v1/telemetry`, `Authorization: Bearer <key>`, `X-Install-ID`, `X-App-Version`), writes the body to `Caches/Delivery/<batch id>`, starts an upload task on a background `URLSession` (identifier `com.davidshi.literacy.delivery`, `sessionSendsLaunchEvents = true`, `isDiscretionary = false`) with the ids in `taskDescription`; on completion with 200 calls back `confirm`, deletes the body file either way; `inFlight()` reads `getAllTasks`. Test request building, the description round trip, the session settings and status handling with a stubbed completion (R7).

*Foundational: server*

- [x] Failing tests in `server/test/auth.test.ts`: no header, wrong key, a key not in `INSTALL_KEYS`, an empty key and the key in another header → 401, nothing written to R2 or Analytics Engine; a key in the comma-separated list → passes to the route.
- [x] Implement the auth tests in `server/src/index.ts`: routing, the key check before the body is read, `X-Install-ID` required (400 without).

*Story 4: telemetry*

- [x] [Story 4] Failing tests in `server/test/telemetry.test.ts`: a batch is stored as `telemetry/<kind>/<id>.json` with metadata `installID`, `receivedAt`, and one data point per new entry (index install id; blobs and doubles as in research R10); posting the same batch again stores and counts nothing new, both reply 200 `{"stored": n}`; more than 100 entries → 413; a malformed entry → 400 and nothing stored.
- [x] [Story 4] Implement them in `server/src/telemetry.ts`: `head` before `put`, data point only for new keys.
- [x] [Story 4] App wiring: `AppServices` builds `InstallIdentity`, `BackgroundTransport` and one `DeliveryQueue` over `TelemetryStore.app` and `.group`; `LiteracyApp` calls `flush()` at launch and on each return to `.active`, and after a capture's event is final; an app delegate adaptor forwards `handleEventsForBackgroundURLSession` to the transport. No work on the main actor beyond starting the task.
- [x] [Story 4] `UITestProfile`: `-uitest-server recording` replaces the transport with one that writes each request to `Documents/UITestServer/` and replies 200; `-uitest-server offline` holds requests and never replies (the stand-in for the network the simulator can't drop).
- [ ] [Story 4] `tools/pull_telemetry.sh` also reads `Sent/` and `Rejected/` (keep it working until delivery is built; no polish).

*Story 4: daily limit*

- [x] [Story 4] Failing tests in `server/test/limits.test.ts`: 1,000 entries from one install in a UTC day are stored and the 1,001st gets 429 with nothing stored; another install is unaffected; the count resets at UTC midnight; a resent entry already stored is not counted again.
- [x] [Story 4] Failing `DeliveryQueueTests`: with 1,200 unsent entries and a fake clock, `pending()` yields batches totalling 1,000 and then nothing for the rest of the UTC day; after midnight UTC it yields more; a send that fails does not count; the count survives a relaunch. Implement the counter in `DeliveryQueue` (clock and defaults injected).
- [x] [Story 4] Implement `server/src/limits.ts` and use it in `telemetry.ts`; `DeliveryQueueTests`: a 429 leaves the batch unsent, moves nothing to `Rejected/`, and the queue sends no more telemetry until the next UTC day (no retry on each trigger).

*Story 5: what is sent*

- [x] [Story 5] Failing test in `LiteracyKitTests`: the screen's field list is one Swift constant, and a test checks it names every key of the telemetry event and error entry types (mirrored) plus the install id and app version.
- [x] [Story 5] More gains "What is sent": a plain-words screen listing telemetry fields, the install id and app version, that it is always on, and that a report sends the capture showing. One tap from More.
- [x] [Story 5] Simulator: More → What is sent → every listed field is present, large Dynamic Type passes the accessibility audit, each control has a label.

*Deploy and query*

- [ ] `.github/workflows/server.yml`: on push to `main` touching `server/**`, run `npm ci && npm test` in `server/`, then `npx wrangler deploy` with `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` repository secrets. Does not run on other branches.
- [ ] ⚑ Owner, once: the steps in `plan.md` "Server setup" (secrets, the R2 lifecycle rule, the deploy token, `Config/Server.xcconfig`, Grafana).
- [ ] [Story 4] After the first deploy, run each starter query in `plan.md` in Grafana and fix any that the Analytics Engine SQL dialect rejects.
- [ ] When the delivery checks below pass: set Story 4's status in `spec.md`; remove `tools/pull_telemetry.sh`, the wired-pull behaviour in Story 1 and every reference to it (CLAUDE.md, the phone note, plan, code comments), and reword Story 1's week and 5-minute targets to the server query.

*Delivery checks still to automate* (Story 4)

- [x] Unit: `DeliveryQueueTests` with the fake transport → pending lists only unsent, finished entries from both stores, oldest first, 100 per batch; a 200 moves them to `Sent/`; a failure moves nothing; `maintain` never removes an unsent file; an event still in progress is held back.
- [x] Server (Miniflare): a malformed batch (bad kind, bad id, 101 entries) → 400 or 413 with an `error` reason, nothing stored.
- [x] Server (Miniflare): the same batch posted twice → one R2 object and one data point per entry; both replies 200.
- [x] Server (Miniflare): 5 requests with no key, a wrong key, a revoked key, an empty key and a valid key in the wrong header → 5 × 401; R2 and Analytics Engine untouched.
- [ ] Simulator: `-uitest-server offline`, capture 5 drawn screens, force-quit, relaunch with `-uitest-server recording` → all 5 events reach the recording within 1 minute, once each, with the install id and no Han characters. Run it 20 times for the none-lost target.
- [ ] Mac, after the first deploy: `curl` a batch to the live Worker, then query it in Grafana by install, stage and outcome → queryable within 1 minute; a resend does not double it.
- [ ] Mac: read the `literacy-r2` lifecycle rule → `telemetry/` deleted after 90 days.

## Event library (Stories 6 and 7, and the library parts of Stories 1, 2, 4 and 5)

Not started. The capture, error and benchmark types stay until the library carries them; then they become
declarations and their stored form, delivery and screen are the library's (delete the dedicated types and
their copies of the same rules when that lands).

- [ ] [Story 6] Failing tests in `LiteracyKitTests`: a declared event records with its values, the time, install id and app version added; an undeclared field, a wrong type, a choice outside its list or an id over 64 characters drops the whole event and records one error event naming the declaration and field; there is no free-text field type; recording off the main thread adds under 1 ms on the caller.
- [ ] [Story 6] Implement `Events/EventDeclaration`, `Events/EventValue` and `Events/EventRecorder` in LiteracyKit, storing through the existing `TelemetryStore` folders so durability, caps, the sent/rejected folders and delivery are unchanged.
- [ ] [Story 4] Failing Worker tests, then a `Backend` interface in `server/src/backend.ts` with the Analytics Engine adapter behind it: `telemetry.ts` stores the raw event in R2 and hands each new event to the backend; a fake backend in the tests proves a replacement changes no route code.
- [ ] [Story 4] Query by event name, field value, install and time: extend `tools/telemetry.py` with `--event`, `--where field=value`, `--install`, `--days`; a test with a fixture response checks the SQL it builds.
- [ ] [Story 5] Build `TelemetryDisclosure` from the declarations; the existing test checks every declared field is named, and a new declaration with no other change appears on the screen.
- [ ] [Stories 1, 2, 3] Move capture, error and benchmark events onto declarations; keep their JSON shape so stored and delivered events still decode; delete the dedicated types and the duplicate disclosure list.
- [ ] [Story 7] Declare the usage events listed in the spec and record each at its action; a simulator flow performs each action once and reads the recording stand-in: exactly one event of that name.
- [ ] [Story 4] A second backend adapter (ClickHouse or InfluxDB, when chosen) with its own Worker test, to prove the interface; write it only when one is chosen.

