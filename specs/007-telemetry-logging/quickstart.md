# Checklist

Every row is a Unit or Sim check (`tools/test.sh sim`, docs/testing.md); nothing needs the phone. Failure and
cancellation are driven by the stand-in translator's modes (`failing`) and by closing the capture. Unit tests
(`TelemetryStoreTests`, `CaptureSessionTests`) cover FR-001–FR-003, FR-005, FR-007,
FR-010, FR-011, FR-013, SC-004. Content check for FR-005:
`grep -n "Passage\|CGImage" Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/*.swift` should match
nothing.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Sim | Capture a drawn Chinese screen; force-quit; relaunch; read the container's telemetry (`tools/test.sh` scan; `pull_telemetry.sh` against the container) | One event: pair, passage count, every step `succeeded` with times and counts, words collected and new, overall `succeeded`; output filterable | FR-006, FR-009 | Open (the telemetry scan reads the container; the event's fields are not all asserted) |
| D2 | Sim | Capture a screen with no Chinese | An event with outcome `noLearnableText` is recorded | FR-001 | Sim ✓ (passage count and skipped translate not asserted) |
| D3 | Sim | `-uitest-translator failing`; capture; force-quit; relaunch | Error entry written before the UI shows the failure; still in the container after a force-quit | FR-002, FR-003, FR-012 | Open |
| D4 | Sim | Push activity past the cap, leave To Learn open | Exactly the cap of events, newest kept | FR-007, SC-004 | Open |
| D5 | Sim | The same drawn screen with telemetry on and off, debug timings, translator latency fixed | Capture-to-view differs by ≤ 50 ms | FR-004, SC-003 | Open |
| D6 | Sim | Scan the telemetry folder after the captures | No image and no Han characters in any file | SC-005 | Sim ✓ |
| D7 | Sim | Close a capture while it translates | Translate `cancelled`, overall `cancelled`, no error entry | FR-013 | Open |
| D8 | Sim | Force-quit mid-translation; relaunch | That event is `interrupted` | FR-013 | Open |
| D9 | Sim | Debug mode off: no timing line, no benchmark in Setup. On: both appear; run the benchmark and pull | Benchmark in telemetry | FR-014 | Open |
| D10 | Sim | 20 drawn captures with `-uitest-translator installed` | No download banner; any `downloadable` availability note still has translate `succeeded` | FR-001 | Open |
| D11 | Sim | 30 drawn captures, some failing, then read the container's telemetry | Every capture and error present; the failing ones are identifiable from the file alone | SC-001, SC-002 | Open (replaces "a week of use"; "< 5 minutes" is a person's time and is advisory) |
| D12 | Sim | Seed ~700 events (`-uitest-seed`), tap Report | The form opens at once; reading the 10 newest events ≤ 50 ms (debug timing) | FR-023, SC-012 | Open |
| D13 | Sim | 30 drawn captures with the re-read on (`-uitest-reread`), read the telemetry | Every step has a duration; each event has the first-shown time; the re-read's per-passage numbers show attempted, changed and refused counts and no text | FR-024, FR-025 | Open |
