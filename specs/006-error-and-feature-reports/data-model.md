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
