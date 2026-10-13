# Research

## R1. One JSON file per entry

Each event and error is one small file, `<uuid>.json`, written atomically. A crash right after an
event keeps it, a pull sees a consistent snapshot even mid-write, and capping evicts whole entries.
A single append-only log has no atomic per-entry write and no entry-level cap; SwiftData is
unnecessary because the only queries are "recent N" and "all".

## R2. Cap by count

At most 500 events and 200 errors, oldest evicted first. Count bounds storage predictably (a few
hundred bytes each, well under 1 MB) where an age window would not, and 500 events is roughly a
week of heavy use. Eviction is a separate maintenance pass while the app is open and idle, never
during recording.

## R3. Content restriction is structural

`TelemetryEvent` and `TelemetryErrorEntry` have no field that could hold passage text, a crop or a
screenshot. Their strings are a stage name, a language-pair id (`"zh-Hans>en"`) and a message
capped at 200 characters built from the error type. A free-form metadata bag was rejected because
nothing would stop a call site from putting text in it.

## R4. Where the event is written

`CapturePipeline` stays a recognize → translate stream and reports through callbacks;
`CaptureSession` already sees the whole capture, so it builds and writes the event.

## R5. Pull mechanism

`tools/pull_telemetry.sh` copies `Documents/Telemetry` with `devicectl device copy from` and
summarizes it, matching the other pull script. Debug-mode benchmark results are recorded as
telemetry rather than a second log.

## R6. Sent state is a folder, not a field

A confirmed entry moves from `Telemetry/` to `Telemetry/Sent/`. A move is atomic, needs no decode
or rewrite, and leaves "what is unsent" as a directory listing. The cap applies to `Sent/` only, so
unsent telemetry is never evicted. A `sent` field was rejected: it means rewriting every
file on confirmation and decoding every file to find what is pending.

## R7. A background URLSession, not foreground sends

A background session's upload task is held by the system until the network returns and finishes
with the app suspended or terminated by the system, which is what "retried when the connection
returns" needs with no timer or reachability code. Uploads must come from a file, so each
batch is written to `Caches/Delivery/` first. The one gap is force-quit, which cancels the session's
tasks; launch and foreground re-enqueue anything unsent and not in flight.
The task's `taskDescription` carries the ids it holds and survives relaunch, so the completion
handler knows what to confirm. Success is all or nothing per batch: the server stores every entry
idempotently before it replies 200. Rejected: `BGTaskScheduler` refresh (runs at the system's
discretion, often hours late); foreground `URLSession` with `NWPathMonitor` (nothing sends while the
app is closed).

## R8. Idempotency on the server

The R2 key is the entry's id (`telemetry/<kind>/<id>.json`). The Worker writes the Analytics Engine
data point only when that key did not exist, so a batch resent after a dropped reply is stored and
counted once. Two concurrent copies of the same batch could both miss the check;
the queue never has the same batch in flight twice, and a rare double data point does not affect
the raw R2 copy.

## R9. Retention

R2 bucket lifecycle rule: delete objects under `telemetry/` 90 days after upload. Analytics Engine
keeps data for three months and cannot be shortened, so the queryable copy can outlive the raw copy
by a day or two; both are gone within the 90 days the spec asks for. Free plan: 100,000 data points written and
10,000 read queries a day, and at most 250 data points per request (batches are 100).

Capacity: at the 1,000-entry daily cap, about 100 busy installs use the free plan's 100,000 data
points. Past that the options are the paid Workers plan or a lower cap or sampling. Not decided
until installs approach that; the Worker replies 5xx when a write fails, and the phone retries.

## R10. Querying: Analytics Engine and Grafana

One data point per entry. Index: install id. Blobs: kind (`event`/`error`/`benchmark`), outcome,
language pair, app version, mode, each step's outcome, error stage, error message. Doubles: passage
count, words collected and new, each step's duration in ms, overall duration. That fits the 20 blob
/ 20 double limit with room; per-passage re-read numbers stay in the R2 copy. Grafana Cloud
(free) reads it through the SQL API with a read-only Cloudflare token (Account Analytics: Read).
Grafana Loki was rejected: 14-day retention on the free plan, and a second company holding telemetry
would need a principle I amendment.

## R11. Server stack

TypeScript Worker with `wrangler` for deploy and `vitest` with `@cloudflare/vitest-plugin` (the
renamed `@cloudflare/vitest-pool-workers`, which no longer gets updates), which runs the Worker against local R2 and Analytics Engine stand-ins, so the server tests need no
Cloudflare account or network. All are dev-only (MIT or Apache-2.0) and none ships in the app. Versions are pinned exactly, at
least two weeks old when added, with `wrangler` at the version the plugin depends on. Outbound
calls to GitHub and the Analytics Engine binding are stood in for in tests by passing a test `env`
and a fake `fetch`, so no test touches the network.
A GitHub Action runs the tests and then `wrangler deploy` with a `CLOUDFLARE_API_TOKEN` repository
secret; the owner's PC is never involved.

## R12. Install key

A random 32-byte key generated once, stored in the gitignored `Config/Server.xcconfig` and in the
Worker secret `INSTALL_KEYS` (comma-separated, so a new key can be added before the old is
removed). It is in every build, so it stops casual and automated abuse, not a determined attacker
with the binary. Every install sends, so a stranger can read the key out of the app and use it. That
is accepted: what bounds a stranger is the per-install daily limit (R13), which a stranger can sidestep
by minting install ids, so the limit slows abuse and does not stop it. Per-device attestation is not
planned. Accounts replace the key when a spec adds them.

## R13. Daily limit counter

A count that must not race needs one atomic owner per install id. KV is eventually consistent and R2
has no atomic increment, so a Durable Object keyed by install id (SQLite-backed, one row per kind and
UTC day) holds it. `limits.ts` asks the object to add n entries or one report and gets back whether it
fits; an entry already stored is not added again. Limits: 1,000 telemetry entries and 20 reports per
install per UTC day. Past a limit the Worker replies 429 and stores nothing.
