# Plan: Telemetry

**Spec**: [spec.md](spec.md)

## Approach

`TelemetryStore` in LiteracyKit keeps one small JSON file per capture event and per error entry
under `Documents/Telemetry/`, written in every build, capped by count with oldest-first eviction.
`CapturePipeline` reports stage timings and, through an error hook, handled failures.
`CaptureSession` assembles the event (steps, passage count, language pair) and writes it; the
pipeline stays free of the language pair and the store. `TelemetryStore.recent(_:)` returns
snapshot entries for anything that attaches them. `tools/pull_telemetry.sh` copies the folder to
the Mac. No network code.

## Constitution Check

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | No network; no images or captured sentences (structural, research R3) |
| II. Apple frameworks first | ✅ | Foundation, `os.Logger` |
| III. Shared core | ✅ | Store and event types in LiteracyKit |
| IV. Test-first core | ✅ `TelemetryStoreTests`; Sim checks partly automated | `quickstart.md` |
| V. One channel at a time | ✅ | Delivery waits for the server spec |

## Layout

- `Telemetry/`: `TelemetryStore`, `TelemetryEvent`, `CaptureTelemetry` (assembles an event from
  steps).
- App: debug mode toggle, timing line, benchmark recording.
- `tools/pull_telemetry.sh`.
