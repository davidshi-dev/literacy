# Research

## R1. One JSON file per entry

Each event and error is one small file, `<uuid>.json`, written atomically. A crash right after an
event keeps it, a pull sees a consistent snapshot even mid-write, and capping evicts whole entries.
A single append-only log has no atomic per-entry write and no entry-level cap; SwiftData is
unnecessary because the only queries are "recent N" and "all".

## R2. Cap by count

At most 500 events and 200 errors, oldest evicted first. Count bounds storage predictably (a few
hundred bytes each, well under 1 MB) where an age window would not, and 500 events is roughly a
week of heavy use. Eviction is a separate maintenance pass while the app is open and idle, never
during recording.

## R3. Content restriction is structural

`TelemetryEvent` and `TelemetryErrorEntry` have no field that could hold passage text, a crop or a
screenshot. Their strings are a stage name, a language-pair id (`"zh-Hans>en"`) and a message
capped at 200 characters built from the error type. A free-form metadata bag was rejected because
nothing would stop a call site from putting text in it.

## R4. Where the event is written

`CapturePipeline` stays a recognize → translate stream and reports through callbacks;
`CaptureSession` already sees the whole capture, so it builds and writes the event.

## R5. Pull mechanism

`tools/pull_telemetry.sh` copies `Documents/Telemetry` with `devicectl device copy from` and
summarizes it, matching the other pull script. Debug-mode benchmark results are recorded as
telemetry rather than a second log.
