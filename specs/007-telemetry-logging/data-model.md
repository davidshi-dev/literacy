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
