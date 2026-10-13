# Data Model

File-backed under `Documents/Feedback/`: one `<id>.json` per report plus an optional image, read
and written by `FeedbackStore`.

| Field | Rule |
|---|---|
| `id` | UUID; the filename |
| `createdAt` | Date |
| `kind` | bug, feature or word |
| `description`, `expected` | description required; expected result for bugs |
| `screen`, `appVersion` | captured when Report is tapped |
| `telemetry` | `[TelemetrySnapshotEntry]?`, a copy of the recent telemetry at filing time |
| attachment | the capture's original screenshot, optional (`hasAttachment`, `<id>.png`) |
| translated view | the translated view, optional (`hasTranslatedView`, `<id>-translated.png`) |
| `passages` | `[CapturedPassage]?`: each passage's text, translation, kept or rejection reason, and words (text, readings with reading aid and definitions) |
| `pulled` | set once the wired pull has copied it and the phone has deleted the image |

`TelemetrySnapshotEntry` is a small Codable projection of a telemetry event or error, not the full
types, so a report stays readable if the telemetry schema changes.

`failed` holds the server's reason when it rejected the report; cleared by a retry or an edit.

`pulled` is `sent`: set once the server confirms receipt (or the wired pull copied it); the images,
`passages` and `telemetry` are then removed and `kind`, `description` and `createdAt` kept. A stored
`pulled` key decodes as `sent`.

## Upload

`POST /v1/reports`, headers as in 007-telemetry-logging's data model, `multipart/form-data`:

| Part | Content |
|---|---|
| `report` | the report JSON as stored |
| `original` | `<id>.png`, when present |
| `translated` | `<id>-translated.png`, when present |

200 once stored (or already stored). 400 or 413 with `{"error": "<reason>"}`: rejected, the report
is marked `failed` with that reason and not resent until retried or edited. 401, 5xx or no reply: the
phone resends.

## Server storage

| What | Where |
|---|---|
| report | R2 `reports/<id>/report.json`, metadata `installID`, `receivedAt`, `token`, `issue?` |
| images | R2 `reports/<id>/original.png`, `reports/<id>/translated.png` |

Kept as long as the issue; deleted by the owner, not automatically.

## Issue

- Title: `Bug: ` / `Feature: ` / `Word: ` + the description's first line (≤ 80 characters).
- Labels: the kind, and `from-app`.
- Body: description; expected result; screen, app version, filed date; telemetry snapshot as a
  list; the two images inline (`/v1/files/<id>/<token>/original.png`, `…/translated.png`); the
  passages in a collapsed `<details>` section, or a link to `…/passages.json` past 60,000
  characters; the hidden marker `<!-- report:<id> -->`.
