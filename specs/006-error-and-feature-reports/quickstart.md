# Checklist

Every row is a Unit or Sim check (`tools/test.sh sim`, docs/testing.md); nothing needs the phone. The pull tool
(`tools/pull_feedback.sh`, over USB) is the one step that reads a device; its logic is a Mac check on a folder the
simulator's container stands in for (`xcrun simctl get_app_container <udid> <id> data`).

Unit tests (`FeedbackStoreTests`) cover the store.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| R1 | Sim | File a bug right after a drawn capture, typing nothing technical; read the report from the container | The report's telemetry shows that capture's event | FR-001, FR-003, FR-004, SC-002 | Done (on the phone); Sim open |
| R2 | Sim + Mac | File a bug (with expected result) and a feature, one with the screen attached and one without; run `pull_feedback.sh` against the simulator's container | Backlog rows added without duplicates; images deleted from the container; both marked pulled | FR-002, FR-007 | Done (on the phone); Sim open |
| R3 | Sim | Time filing from tapping Report to saved, scripted | < 30 s (the form needs no technical input) | SC-001 | Open |
| R5 | Sim + Mac | File a bug from a drawn capture; pull from the container | The form lists the translated view, the original and the passages, with no way to remove them; the pull holds `<id>.png`, `<id>-translated.png` and the passages in the JSON, each with translation and words | FR-005, FR-014, SC-007 | Open |
| R6 | Sim + Mac | File a word report from a capture's word sheet; pull | It carries the same three items | FR-005 | Open |
| R7 | Sim + Mac | File a bug from the To Learn list; pull | No images and no passages | FR-005 | Open |
| R4 | Sim | Open Reports; read, delete, edit an unpulled one | All work | FR-006 | Done (on the phone); Sim open |
| R8 | Sim | Seed a 70-passage capture and ~700 telemetry events (`-uitest-seed`), tap a passage, then Report | The word sheet and the form open ≤ 100 ms after the tap (timed in the flow, translator latency excluded); saved images show the view as it was at the tap | FR-015, SC-008 | Open |
| R9 | Unit | `FeedbackStoreTests`/`DeliveryQueueTests`: a confirmed report keeps kind, description and date and loses images, passages and telemetry; a failed send changes nothing; unsent reports survive `maintain`; an old `pulled` report reads as sent; editing a waiting report re-enqueues it | Pass | FR-006, FR-011, FR-012, SC-005 | Open |
| R10 | Unit (server) | Miniflare with a stand-in GitHub: post a bug with both images | One issue: title, labels, body with telemetry, inline image links that serve the PNGs, passages collapsed, marker | FR-009, FR-010, FR-017 | Open |
| R11 | Unit (server) | Post the same report twice; then a report whose first issue call succeeds but whose number is not saved, and run the cron | One issue each | FR-018, SC-006 | Open |
| R12 | Unit (server) | Stand-in GitHub down for the first call; run the cron | The phone got 200 at once; the issue appears on the cron run | FR-018 | Open |
| R13 | Sim | `-uitest-server recording`; stand-in offline; file a bug from a drawn capture; force-quit; relaunch; stand-in online | One upload with both images within 1 minute; the list shows Waiting, then Sent; no images left in the container | FR-008, FR-013, SC-003, SC-004, SC-005 | Open |
| R14 | Mac | After deploy: file a bug from the app on the phone | The issue is in `davidshi96/literacy` within 1 minute with its images, and can be triaged from it alone | SC-003, SC-010 | Open (advisory: needs the phone) |
