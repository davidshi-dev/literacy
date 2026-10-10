# Checklist

**Sim** checks run with `tools/simulator_checks.sh` (simulator set to Chinese); **Phone** checks need real timing, airplane mode
or a week of use. Unit tests (`TelemetryStoreTests`, `CaptureSessionTests`) cover FR-001–FR-003, FR-005, FR-007,
FR-010, FR-011, FR-013, SC-004. Content check for FR-005:
`grep -n "Passage\|CGImage" Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/*.swift` should match
nothing.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Phone | Normal capture on a Chinese screen; force-quit; relaunch; `tools/pull_telemetry.sh` | One event: pair, passage count, every step `succeeded` with times and counts, words collected and new, overall `succeeded`; output filterable | FR-006, FR-009 | Open |
| D2 | Sim | Capture a screen with no Chinese | An event with outcome `noLearnableText` is recorded | FR-001 | Sim ✓ (passage count and skipped translate not asserted) |
| D3 | Phone | Force a failure (airplane mode mid-translation) | Error entry written before the UI shows the failure; still pulled after a force-quit | FR-002, FR-003, FR-012 | Open |
| D4 | Sim | Push activity past the cap, leave To Learn open | Exactly the cap of events, newest kept | FR-007, SC-004 | Open |
| D5 | Phone | Compare capture-to-view timing with the same screen before telemetry | No perceptible regression | FR-004, SC-003 | Open |
| D6 | Sim | Scan the telemetry folder after the captures | No image and no Han characters in any file | SC-005 | Sim ✓ |
| D7 | Sim | Close a capture while it translates | Translate `cancelled`, overall `cancelled`, no error entry | FR-013 | Open |
| D8 | Sim | Force-quit mid-translation; relaunch | That event is `interrupted` | FR-013 | Open |
| D9 | Sim | Debug mode off: no timing line, no benchmark in Setup. On: both appear; run the benchmark and pull | Benchmark in telemetry | FR-014 | Open |
| D10 | Phone | Over ~20 captures with the pack installed | No download banner; any `downloadable` availability note still has translate `succeeded` | FR-001 | Open |
| D11 | Phone | A week of use | Every capture and error present; a problem diagnosable from the pull in < 5 minutes | SC-001, SC-002 | Open |
| D12 | Phone | With ~700 stored events, tap Report | The form opens at once; reading the 10 newest events ≤ 50 ms (debug timing) | FR-023, SC-012 | Open |
| D13 | Phone | Pull telemetry after ~30 captures with the re-read on | Every step has a duration; each event has the first-shown time; the re-read's per-passage numbers show attempted, changed and refused counts and no text | FR-024, FR-025 | Open |
