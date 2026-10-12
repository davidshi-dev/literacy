# Checks

Run `tools/test.sh` (unit tests plus every simulator flow; `docs/testing.md`). Each story below lists its checks and whether they are automated yet. Nothing needs the phone: what the owner saw there is history, and phone checks are advisory.

Failure and cancellation are driven by the stand-in translator's modes (`failing`) and by closing the capture. Unit tests (`TelemetryStoreTests`, `CaptureSessionTests`) cover Stories 1 and 2. Content check for Story 2: `grep -n "Passage\|CGImage" Packages/LiteracyKit/Sources/LiteracyKit/Telemetry/*.swift` should match nothing.

## Story 1: Diagnose a bad capture after the fact

- Not automated (simulator): Capture a drawn Chinese screen; force-quit; relaunch; read the container's telemetry (`tools/test.sh` scan; `pull_telemetry.sh` against the container) → One event: pair, passage count, every step `succeeded` with times and counts, words collected and new, overall `succeeded`; output filterable. (the telemetry scan reads the container; the event's fields are not all asserted)
- Automated (simulator): Capture a screen with no Chinese → An event with outcome `noLearnableText` is recorded. (passage count and skipped translate not asserted)
- Not automated (simulator): Push activity past the cap, leave To Learn open → Exactly the cap of events, newest kept.
- Not automated (simulator): The same drawn screen with telemetry on and off, debug timings, translator latency fixed → Capture-to-view differs by ≤ 50 ms.
- Not automated (simulator): Close a capture while it translates → Translate `cancelled`, overall `cancelled`, no error entry.
- Not automated (simulator): Force-quit mid-translation; relaunch → That event is `interrupted`.
- Not automated (simulator): 20 drawn captures with `-uitest-translator installed` → No download banner; any `downloadable` availability note still has translate `succeeded`.
- Not automated (simulator): 30 drawn captures, some failing, then read the container's telemetry → Every capture and error present; the failing ones are identifiable from the file alone. (replaces "a week of use"; "< 5 minutes" is a person's time and is advisory)

## Story 2: Errors are never lost

- Not automated (simulator): `-uitest-translator failing`; capture; force-quit; relaunch → Error entry written before the UI shows the failure; still in the container after a force-quit.
- Automated (simulator): Scan the telemetry folder after the captures → No image and no Han characters in any file.

## Story 3: Judge whether a slow step earns its time

- Not automated (simulator): Debug mode off: no timing line, no benchmark in Setup. On: both appear; run the benchmark and pull → Benchmark in telemetry.
- Not automated (simulator): Seed ~700 events (`-uitest-seed`), tap Report → The form opens at once; reading the 10 newest events ≤ 50 ms (debug timing).
- Not automated (simulator): 30 drawn captures with the re-read on (`-uitest-reread`), read the telemetry → Every step has a duration; each event has the first-shown time; the re-read's per-passage numbers show attempted, changed and refused counts and no text.
