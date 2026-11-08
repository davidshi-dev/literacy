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

| Status | When | Phone |
|---|---|---|
| 200 `{"stored": true}` | stored, or already stored | `markSent` |
| 400 `{"error"}` | no `report` part, the report JSON doesn't decode, its id isn't a UUID, an image part isn't a PNG | marks `failed` with the reason; records one telemetry error |
| 401 | key missing or not in `INSTALL_KEYS` | keeps it waiting; resends later |
| 413 `{"error"}` | body over 25 MB | as 400 |
| 429 | an install's daily limit (20 reports) | keeps it waiting; no more reports are sent until the next UTC day |
| 5xx, no reply | | keeps it waiting; resends later |

## Server storage

| What | Where |
|---|---|
| report | R2 `reports/<id>/report.json`, metadata `installID`, `receivedAt`, `token`, `issue?`, `closedAt?`, `imagesRemoved?` |
| images | R2 `reports/<id>/original.png`, `reports/<id>/translated.png` |

Images are deleted 30 days after the issue is closed: the cron records `closedAt` in the report's
metadata, removes `original.png` and `translated.png` once it is more than 30 days old, sets
`imagesRemoved`, and comments once on the issue. Word reports are skipped: their images stay for the
backtest.
`report.json` and the issue stay until the owner deletes them.

## Issue

- Title: `Bug: ` / `Feature: ` + the description's first line, or `Word: <words, comma-separated> (<mistake>)` for a
  word report; at most 80 characters, cut at a word with `…`.
- Labels: the kind, and `from-app`.
- Body: description; expected result; screen, app version, filed date; telemetry snapshot as a
  list; the two images inline (`/v1/files/<id>/<token>/original.png`, `…/translated.png`); the
  passages in a collapsed `<details>` section, or a link to `…/passages.json` past 60,000
  characters; the hidden marker `<!-- report:<id> -->`.

Example body:

```markdown
The 9:30 at the top right corner was detected as "Ri".

**Expected:** the clock is ignored.

| Screen | Version | Filed |
|---|---|---|
| Translated screen | 0.3.0 (12) | 2026-10-13 09:12 UTC |

**Telemetry at filing time**
- `capture succeeded · recognize ok @487ms 59 · translate ok @1.5s 59/59 · 59 passages`

![Translated view](https://<worker>/v1/files/<id>/<token>/translated.png)
![Original screenshot](https://<worker>/v1/files/<id>/<token>/original.png)

<details><summary>59 passages</summary>

| Text | Translation | Kept | Words |
|---|---|---|---|
| 日 | Sun | rejected: picture | |
| 请问火车站在哪里？ | Excuse me, where is the train station? | yes | 请问 qǐngwèn (excuse me) · 火车站 huǒchēzhàn (train station) · … |

</details>

<!-- report:<id> -->
```

## Owner routes (`008-recognition-quality` Story 3)

`Authorization: Bearer <OWNER_KEY>`; an install key or anything else is 401.

- `GET /v1/word-reports?since=<ISO date>` → `{"reports": [{"id", "receivedAt"}], "truncated"}`, oldest first,
  word reports only, up to 1000 per call (`since` pages through more). `"truncated": true` says more
  match than were returned, or the bucket walk stopped at its subrequest budget (900 listing pages).
- `GET /v1/word-reports/<id>` → the stored report as the same `multipart/form-data` the phone sent;
  404 if it isn't a word report.

