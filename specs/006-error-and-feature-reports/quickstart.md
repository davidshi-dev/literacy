# Checks

Run `tools/test.sh` (unit tests plus every simulator flow; `docs/testing.md`). Each story below lists its checks and whether they are automated yet. Nothing needs the phone: what the owner saw there is history, and phone checks are advisory.

The pull tool (`tools/pull_feedback.sh`, over USB) is the one step that reads a device; its logic is checked on the Mac against a folder the simulator's container stands in for (`xcrun simctl get_app_container <udid> <id> data`). `FeedbackStoreTests` cover the store.

## Story 1: Report a bug or idea from any screen

- Not automated (simulator): File a bug right after a drawn capture, typing nothing technical; read the report from the container → The report's telemetry shows that capture's event. (done on the phone; simulator check not written yet)
- Not automated (simulator + Mac): File a bug (with expected result) and a feature, one with the screen attached and one without; run `pull_feedback.sh` against the simulator's container → Backlog rows added without duplicates; images deleted from the container; both marked pulled. (done on the phone; simulator check not written yet)
- Not automated (simulator): Time filing from tapping Report to saved, scripted → < 30 s (the form needs no technical input).
- Not automated (simulator + Mac): File a bug from a drawn capture; pull from the container → The form lists the translated view, the original and the passages, with no way to remove them; the pull holds `<id>.png`, `<id>-translated.png` and the passages in the JSON, each with translation and words.
- Not automated (simulator + Mac): File a word report from a capture's word sheet; pull → It carries the same three items.
- Not automated (simulator + Mac): File a bug from the To Learn list; pull → No images and no passages.
- Not automated (simulator): Open Reports; read, delete, edit an unpulled one → All work. (done on the phone; simulator check not written yet)

## Story 2: Reports carry their technical context

- Not automated (simulator): File a bug right after a drawn capture, typing nothing technical; read the report from the container → The report's telemetry shows that capture's event. (done on the phone; simulator check not written yet)

## Story 3: Reports reach the owner

- Not automated (simulator + Mac): File a bug (with expected result) and a feature, one with the screen attached and one without; run `pull_feedback.sh` against the simulator's container → Backlog rows added without duplicates; images deleted from the container; both marked pulled. (done on the phone; simulator check not written yet)

## Story 4: Reporting never slows the screen

- Not automated (simulator): Seed a 70-passage capture and ~700 telemetry events (`-uitest-seed`), tap a passage, then Report → The word sheet and the form open ≤ 100 ms after the tap (timed in the flow, translator latency excluded); saved images show the view as it was at the tap.
