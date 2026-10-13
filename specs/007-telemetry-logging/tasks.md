# Tasks

All on-device telemetry is implemented.

- [ ] T001 Write and run the Sim checks D1, D3, D5, D10, D11 in `quickstart.md` and record results
- [ ] T002 After owner approval and the server spec: automatic delivery (FR-020–FR-022, SC-008, SC-009, SC-011)

**Cost and benefit fields, and cheap reads** (FR-023–FR-025, SC-012)

- [x] T003 FR-023, SC-012: `TelemetryStore.recent(_:)` lists files with their modification date, decodes only the newest few, and runs off the main actor; `flush()` is not called from the main thread on the Report path. Test with 700 fixture events: only 10 decoded.
- [x] T004 FR-024: `TelemetryStep` gains a duration (optional, older events still decode); `TelemetryEvent` gains the first-shown time; `CapturePipeline` and `CaptureSession` record them. Tests in `TelemetryStoreTests` and `CapturePipelineTests`.
- [x] T005 FR-025: a numbers-only `RereadRecord` per considered passage on the event (outcome, reason when not attempted, confidence and character counts before and after); test it holds no text (the `Passage`/`CGImage` grep in `quickstart.md` still matches nothing).
- [ ] T006 ⚑ Run D12–D13 in `quickstart.md`.
