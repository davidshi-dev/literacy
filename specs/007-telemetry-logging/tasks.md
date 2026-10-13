# Tasks

All on-device telemetry is implemented.

- [ ] Write and run the not-yet-automated Sim checks (Stories 1 and 2) (see "Checks still to automate" below) and record results
- [ ] After owner approval and the server spec: automatic delivery (Story 4)

**Cost and benefit fields, and cheap reads** (Story 3)

- [x] Story 3: `TelemetryStore.recent(_:)` lists files with their modification date, decodes only the newest few, and runs off the main actor; `flush()` is not called from the main thread on the Report path. Test with 700 fixture events: only 10 decoded.
- [x] Story 3: `TelemetryStep` gains a duration (optional, older events still decode); `TelemetryEvent` gains the first-shown time; `CapturePipeline` and `CaptureSession` record them. Tests in `TelemetryStoreTests` and `CapturePipelineTests`.
- [x] Story 3: a numbers-only `RereadRecord` per considered passage on the event (outcome, reason when not attempted, confidence and character counts before and after); test it holds no text (the `Passage`/`CGImage` grep (see "Checks still to automate" below) still matches nothing).
- [ ] ⚑ Run Story 3's checks (see "Checks still to automate" below).

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Story 1] Simulator: Capture a drawn Chinese screen; force-quit; relaunch; read the container's telemetry (`tools/test.sh` scan; `pull_telemetry.sh` against the container) → One event: pair, passage count, every step `succeeded` with times and counts, words collected and new, overall `succeeded`; output filterable. (the telemetry scan reads the container; the event's fields are not all asserted)
- [ ] [Story 1] Simulator: Push activity past the cap, leave To Learn open → Exactly the cap of events, newest kept.
- [ ] [Story 1] Simulator: The same drawn screen with telemetry on and off, debug timings, translator latency fixed → Capture-to-view differs by ≤ 50 ms.
- [ ] [Story 1] Simulator: Close a capture while it translates → Translate `cancelled`, overall `cancelled`, no error entry.
- [ ] [Story 1] Simulator: Force-quit mid-translation; relaunch → That event is `interrupted`.
- [ ] [Story 1] Simulator: 20 drawn captures with `-uitest-translator installed` → No download banner; any `downloadable` availability note still has translate `succeeded`.
- [ ] [Story 1] Simulator: 30 drawn captures, some failing, then read the container's telemetry → Every capture and error present; the failing ones are identifiable from the file alone. (replaces "a week of use"; "< 5 minutes" is a person's time and is advisory)
- [ ] [Story 2] Simulator: `-uitest-translator failing`; capture; force-quit; relaunch → Error entry written before the UI shows the failure; still in the container after a force-quit.
- [ ] [Story 3] Simulator: Debug mode off: no timing line, no benchmark in Setup. On: both appear; run the benchmark and pull → Benchmark in telemetry.
- [ ] [Story 3] Simulator: Seed ~700 events (`-uitest-seed`), tap Report → The form opens at once; reading the 10 newest events ≤ 50 ms (debug timing).
- [ ] [Story 3] Simulator: 30 drawn captures with the re-read on (`-uitest-reread`), read the telemetry → Every step has a duration; each event has the first-shown time; the re-read's per-passage numbers show attempted, changed and refused counts and no text.
