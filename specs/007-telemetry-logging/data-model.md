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
| collection | words collected and new |

## TelemetryErrorEntry (one per handled error)

`id`, `createdAt`, `stage?`, `message` (≤ 200 characters, from the error only), `languagePairID`,
`appVersion`.

## TelemetrySnapshotEntry (read API, not a file)

`createdAt` and a one-line `summary`, e.g. `"capture recognize 210ms translate 640ms · 4 passages ·
succeeded"` or `"error @translate: <message>"`.

Cap: at most 500 events and 200 errors; the oldest of a kind is evicted first.

Sent entries live in `Telemetry/Sent/` (same file names). The cap applies to `Sent/` only; unsent
files are never evicted (FR-030).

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

200 `{ "stored": n }` once every entry is in R2. Any other status: the phone resends the whole batch.

## Server storage

| What | Where | Lifetime |
|---|---|---|
| raw entry | R2 `telemetry/<kind>/<id>.json`, metadata `installID`, `receivedAt` | 90 days (lifecycle rule) |
| data point | Analytics Engine dataset `literacy_telemetry` (R10) | three months |
