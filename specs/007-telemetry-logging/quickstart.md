# Device Checklist

Unit tests (`TelemetryStoreTests`, `CaptureSessionTests`) cover FR-001–FR-003, FR-005, FR-007,
FR-010, FR-011, FR-013, SC-004. Content check for FR-005:
`grep -n "Passage\|CGImage" Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/*.swift` should match
nothing.

| # | Check | Expected | Covers | Result |
|---|---|---|---|---|
| D1 | Normal capture on a Chinese screen; force-quit; relaunch; `tools/pull_telemetry.sh` | One event: pair, passage count, every step `succeeded` with times and counts, words collected and new, overall `succeeded`; output filterable | FR-006, FR-009 | Open |
| D2 | Capture a screen with no Chinese | Outcome `noLearnableText`, 0 passages, translate `skipped` | FR-001 | Open |
| D3 | Force a failure (airplane mode mid-translation) | Error entry written before the UI shows the failure; still pulled after a force-quit | FR-002, FR-003, FR-012 | Open |
| D4 | Push activity past the cap, leave To Learn open | Exactly the cap of events, newest kept | FR-007, SC-004 | Open |
| D5 | Compare capture-to-view timing with the same screen before telemetry | No perceptible regression | FR-004, SC-003 | Open |
| D6 | Inspect the pulled folder directly | No screenshots, crops or full sentences | SC-005 | Open |
| D7 | Close a capture while it translates | Translate `cancelled`, overall `cancelled`, no error entry | FR-013 | Open |
| D8 | Force-quit mid-translation; relaunch | That event is `interrupted` | FR-013 | Open |
| D9 | Debug mode off: no timing line, no benchmark in Setup. On: both appear; run the benchmark and pull | Benchmark in telemetry | FR-014 | Open |
| D10 | Over ~20 captures with the pack installed | No download banner; any `downloadable` availability note still has translate `succeeded` | FR-001 | Open |
| D11 | A week of use | Every capture and error present; a problem diagnosable from the pull in < 5 minutes | SC-001, SC-002 | Open |
