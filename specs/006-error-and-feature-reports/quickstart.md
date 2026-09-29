# Quickstart: Error and Feature Reports

## Automated

```sh
cd Packages/LiteracyKit && swift test
```

Expected: all tests pass, including `FeedbackStoreTests` (add, list newest first, update, delete,
apply pulled manifest).

## Manual device checklist (constitution IV)

- R1 File a bug report (More → Report) right after a capture, typing nothing technical → the saved
  report's telemetry field shows that capture's event; confirm via `tools/pull_feedback.sh`
  (FR-004, SC-002).
- R2 File two reports (one bug with expected result, one feature), one with the capture's images
  attached and one with them removed → pull; backlog rows added without duplicates, images deleted
  from the phone, both reports show as pulled (FR-001, FR-002, FR-005, FR-007).
- R3 Time filing a report from tapping Report to saved → < 30 s (SC-001).
- R4 Open Reports → read, delete; edit a report not yet sent (FR-006).
