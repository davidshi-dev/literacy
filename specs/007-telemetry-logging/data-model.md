# Data Model

File-backed under `Documents/Telemetry/`, one `<uuid>.json` per instance, read and written by
`TelemetryStore`.

## TelemetryEvent (one per capture)

| Field | Rule |
|---|---|
| `id`, `createdAt` | UUID (filename); ISO-8601 date |
| `languagePairID` | e.g. `"zh-Hans>en"`; identifiers only |
| steps | recognize, availability, engine (ready time), translate, crop, collect: outcome, end time, done/total |
| `passageCount` | 0 for `noLearnableText` |
| `outcome` | succeeded, partial, noLearnableText, failed, cancelled or interrupted; derived from the steps |
| `appVersion` | same format as a report's |
| `mode` | how the capture started: overlay, card or share |
| collection | words collected and new |

## TelemetryErrorEntry (one per handled error)

`id`, `createdAt`, `stage?`, `message` (the error's domain or type and its code, ≤ 200 characters), `languagePairID`,
`appVersion`.

## TelemetrySnapshotEntry (read API, not a file)

`createdAt` and a one-line `summary`, e.g. `"capture recognize 210ms translate 640ms · 4 passages ·
succeeded"` or `"error @translate: <message>"`.

Cap: at most 500 events and 200 errors; the oldest of a kind is evicted first.

Sent entries live in `Telemetry/Sent/` and entries the server rejected in `Telemetry/Rejected/` (same
file names). The cap applies to those two folders only; unsent files are never evicted. With no
server in the build, the cap applies to every file.

## Install identity

| Item | Where | Rule |
|---|---|---|
| install id | App Group `UserDefaults`, key `installID` | random UUID, created on first launch, never changes |
| install key | build setting `LITERACY_INSTALL_KEY` (gitignored `Config/Server.xcconfig`) | 32 random bytes, hex; absent → nothing is sent |
| server URL | build setting `LITERACY_API_URL` | e.g. `https://literacy-api.<subdomain>.workers.dev` |

## Wire format

Every request: `Authorization: Bearer <install key>`, `X-Install-ID: <uuid>`, `X-App-Version`.
401 if the key is not in `INSTALL_KEYS`; nothing is read or stored.

`POST /v1/telemetry`, `Content-Type: application/json`, at most 100 entries:

```json
{ "entries": [ { "kind": "event", "id": "<uuid>", "body": { …TelemetryEvent… } } ] }
```

200 `{ "stored": n, "new": m }` once every entry is in R2 (`new` counts entries not seen before).

| Status | When | Phone |
|---|---|---|
| 200 | stored, or already stored | moves the batch to `Sent/` |
| 400 `{"error"}` | not JSON, an unknown kind, an id that is not a UUID, a body that is not an object, a missing `X-Install-ID` | moves the batch to `Rejected/`, records one error entry |
| 401 | key missing or not in `INSTALL_KEYS` | keeps the batch; resends later |
| 413 `{"error"}` | more than 100 entries, or a body over 1 MB | as 400 |
| 429 | an install's daily limit (1,000 entries) | keeps the batch; sends no more telemetry until the next UTC day |
| 5xx, no reply | | keeps the batch; resends later |

## Server storage

| What | Where | Lifetime |
|---|---|---|
| raw entry | R2 `telemetry/<kind>/<id>.json`, metadata `installID`, `receivedAt` | 90 days (lifecycle rule) |
| data point | Analytics Engine dataset `literacy_telemetry` (R10) | three months |

## Data point

One per new entry; `index1` is the install id. Steps are in this order: recognize, reread,
availability, engine, translate, crop, collect. A field the entry lacks is `""` or `0`.

| Column | event | error | benchmark |
|---|---|---|---|
| `blob1` | `event` | `error` | `benchmark` |
| `blob2` | outcome | stage | |
| `blob3` | language pair | language pair | |
| `blob4` | app version | app version | app version |
| `blob5` | mode (`overlay`, `card`, `share`) | | |
| `blob6`–`blob12` | each step's outcome | | |
| `blob13` | | message (≤ 200 characters) | |

A `usage` entry uses `blob1` `usage`, `blob2` the event name, `blob4` the app version and `blob13` its values as JSON.
| `double1` | passage count | | |
| `double2`, `double3` | words collected, words new | | |
| `double4`, `double5`, `double6` | first shown, first translation, startup (ms) | | |
| `double7`–`double13` | each step's duration (ms) | | |
| `double14` | the last step's end time (ms) | | |

Per-passage records and re-read details stay in the R2 copy only.
