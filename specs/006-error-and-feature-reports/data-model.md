# Data Model: Error and Feature Reports

File-backed under `Documents/Feedback/`: one JSON file per report plus its images, read and written
by `FeedbackStore`.

## FeedbackReport (FR-001–FR-006)

| Field | Type | Rule |
|---|---|---|
| `id` | UUID | primary key / filename |
| `createdAt` | Date | |
| `kind` | bug / feature | |
| `text`, `expected` | String, String? | description required; expected result for bugs |
| `screen`, `appVersion` | String | captured when Report is tapped |
| `telemetry` | `[TelemetrySnapshotEntry]?` | copy of `TelemetryStore.recent(_:)` (007), FR-004 |
| images | files | translated view and original screenshot, both optional (FR-005) |
| delivery state | waiting / sent | FR-006 |

Snapshots are copied, not referenced, so a filed report stays meaningful after the telemetry store
later evicts the originals (research R1).
