# Tasks

All on-device telemetry is implemented.

- [ ] T001 Write and run the Sim checks D1, D3, D5, D10, D11 in `quickstart.md` and record results
- [ ] T002 Delivery: T007–T028 below.

**Cost and benefit fields, and cheap reads** (FR-023–FR-025, SC-012)

- [x] T003 FR-023, SC-012: `TelemetryStore.recent(_:)` lists files with their modification date, decodes only the newest few, and runs off the main actor; `flush()` is not called from the main thread on the Report path. Test with 700 fixture events: only 10 decoded.
- [x] T004 FR-024: `TelemetryStep` gains a duration (optional, older events still decode); `TelemetryEvent` gains the first-shown time; `CapturePipeline` and `CaptureSession` record them. Tests in `TelemetryStoreTests` and `CapturePipelineTests`.
- [x] T005 FR-025: a numbers-only `RereadRecord` per considered passage on the event (outcome, reason when not attempted, confidence and character counts before and after); test it holds no text (the `Passage`/`CGImage` grep in `quickstart.md` still matches nothing).
- [ ] T006 ⚑ Run D12–D13 in `quickstart.md`.

**Delivery** (US5: FR-020–FR-022, FR-026–FR-030, SC-008, SC-009, SC-011, SC-013). The shared queue
and server; 006-error-and-feature-reports T014–T031 add reports on top. LiteracyKit code test-first.

*Setup*

- [ ] T007 [P] `server/`: `package.json` (dev-only `wrangler`, `vitest`, `@cloudflare/vitest-pool-workers`, `typescript`, exact versions), `tsconfig.json`, `vitest.config.ts` using the Workers pool, `wrangler.toml` with `name = "literacy-api"`, R2 binding `BUCKET` → `literacy-r2`, Analytics Engine binding `TELEMETRY` → dataset `literacy_telemetry`, and a placeholder `src/index.ts` returning 404. `npm test` passes with no tests run. Add the three tools to `docs/LICENSES.md` (dev-only, not shipped) (R11).
- [ ] T008 [P] `tools/test.sh`: a `server` group (`cd server && npm ci && npm test`), included in `all`; `docs/testing.md` names it.
- [ ] T009 [P] `Config/Server.xcconfig.example` with `LITERACY_API_URL` and `LITERACY_INSTALL_KEY` (empty); `Config/Server.xcconfig` gitignored; `project.yml` uses it as the app target's config file (optional include, so a fresh clone builds); `App/Resources/Info.plist` gains `LiteracyAPIURL` and `LiteracyInstallKey` from those settings (R12). `xcodegen generate` and the build pass with the file absent.

*Foundational: on the phone*

- [ ] T010 Failing tests in `TelemetryStoreTests`: `markSent(ids)` moves `<id>.<kind>.json` into `Sent/`; `unsent()` lists only top-level files, oldest first by `createdAt`, skipping events `inProgress` in `currentSession`; `recent(_:)` reads both folders; `maintain` trims `Sent/` only and never removes an unsent file even past the cap (FR-030, R6).
- [ ] T011 Implement T010 in `Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/TelemetryStore.swift`.
- [ ] T012 [P] Failing tests, then `Delivery/InstallIdentity.swift`: the id is a UUID created on first read and stable after (stored in a `UserDefaults` passed in; the app passes the App Group suite); key and URL are read from a bundle info dictionary; empty key or URL → `nil` config (FR-027).
- [ ] T013 Failing `DeliveryQueueTests` with `Support/FakeTransport`: `pending()` returns telemetry batches of ≤ 100 entries from every store given (app and group), oldest first; `confirm(batch)` calls `markSent` on the right store; a failed send changes nothing; a batch already in flight (per the transport's `inFlight()` ids) is not returned; a `nil` config returns nothing (FR-020, FR-021).
- [ ] T014 Implement `Delivery/DeliveryItem.swift` (a batch: kind, ids, request body), `Delivery/DeliveryTransport.swift` (protocol: `send(_:)`, `inFlight() async -> Set<UUID>`) and `Delivery/DeliveryQueue.swift` (`flush()` sends everything pending; `confirm`) until T013 passes. Body as in `data-model.md` (`{"entries":[{"kind","id","body"}]}`).
- [ ] T015 Failing tests, then `Delivery/BackgroundTransport.swift`: builds the `URLRequest` (`POST <url>/v1/telemetry`, `Authorization: Bearer <key>`, `X-Install-ID`, `X-App-Version`), writes the body to `Caches/Delivery/<batch id>`, starts an upload task on a background `URLSession` (identifier `com.davidshi.literacy.delivery`, `sessionSendsLaunchEvents = true`, `isDiscretionary = false`) with the ids in `taskDescription`; on completion with 200 calls back `confirm`, deletes the body file either way; `inFlight()` reads `getAllTasks`. Test request building, the description round trip and status handling with a stubbed completion (R7).

*Foundational: server*

- [ ] T016 Failing tests in `server/test/auth.test.ts`: no header, wrong key, a key not in `INSTALL_KEYS`, an empty key and the key in another header → 401, nothing written to R2 or Analytics Engine; a key in the comma-separated list → passes to the route (FR-026, SC-013).
- [ ] T017 Implement T016 in `server/src/index.ts`: routing, the key check before the body is read, `X-Install-ID` required (400 without).

*US5: telemetry*

- [ ] T018 [US5] Failing tests in `server/test/telemetry.test.ts`: a batch is stored as `telemetry/<kind>/<id>.json` with metadata `installID`, `receivedAt`, and one data point per new entry (index install id; blobs and doubles as in research R10); posting the same batch again stores and counts nothing new, both reply 200 `{"stored": n}`; more than 100 entries → 413; a malformed entry → 400 and nothing stored (FR-020, FR-022, SC-011).
- [ ] T019 [US5] Implement T018 in `server/src/telemetry.ts`: `head` before `put`, data point only for new keys.
- [ ] T020 [US5] App wiring: `AppServices` builds `InstallIdentity`, `BackgroundTransport` and one `DeliveryQueue` over `TelemetryStore.app` and `.group`; `LiteracyApp` calls `flush()` at launch and on each return to `.active`, and after a capture's event is final; an app delegate adaptor forwards `handleEventsForBackgroundURLSession` to the transport. No work on the main actor beyond starting the task.
- [ ] T021 [US5] `UITestProfile`: `-uitest-server recording` replaces the transport with one that writes each request to `Documents/UITestServer/` and replies 200, and `-uitest-server offline` holds requests until the flow toggles it online (the stand-in for the network the simulator can't drop).
- [ ] T022 [US5] Sim flow for D17 in `quickstart.md` (offline, 5 captures, force-quit, relaunch, online: each event once, with the install id, no Han characters).
- [ ] T023 [US5] `tools/pull_telemetry.sh` also reads `Sent/` (keep it working until FR-020 is met; no polish).

*Deploy and query*

- [ ] T024 `.github/workflows/server.yml`: on push to `main` touching `server/**`, run `npm ci && npm test` in `server/`, then `npx wrangler deploy` with `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` repository secrets. Does not run on other branches.
- [ ] T025 ⚑ Owner, once: (1) Cloudflare API token from the "Edit Cloudflare Workers" template, account-scoped, as repository secret `CLOUDFLARE_API_TOKEN`, plus `CLOUDFLARE_ACCOUNT_ID`; (2) Worker secret `INSTALL_KEYS` = a key from `openssl rand -hex 32`, the same key in `Config/Server.xcconfig`; (3) R2 `literacy-r2` lifecycle rule: delete prefix `telemetry/` after 90 days; (4) Grafana Cloud: a ClickHouse data source on the Analytics Engine SQL API with a token scoped to Account Analytics: Read. Write these steps into `quickstart.md` under "Server setup".
- [ ] T026 [US5] A starter Grafana query set in `quickstart.md` (events by outcome over time, step durations p50/p95, errors by stage, filter by install), checked against Analytics Engine's SQL in the Miniflare test data (FR-028).
- [ ] T027 Run D14–D17 and record results; after the first deploy, D18–D19 (Mac). Never mark a check passed without running it.
- [ ] T028 When D17 and D18 pass: set FR-020–FR-022, FR-026–FR-030 and their SCs to Met or Built in `spec.md`; remove `tools/pull_telemetry.sh`, FR-006, FR-009 and every reference to them (CLAUDE.md, quickstart D1, plan, code comments).

