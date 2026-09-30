# Device Checklist

Unit tests (`FeedbackStoreTests`) cover the store.

| # | Check | Expected | Covers | Result |
|---|---|---|---|---|
| R1 | File a bug right after a capture, typing nothing technical; pull | The report's telemetry shows that capture's event | FR-001, FR-003, FR-004, SC-002 | Done |
| R2 | File a bug (with expected result) and a feature, one with the screen attached and one without; pull | Backlog rows added without duplicates; images deleted from the phone; both marked pulled | FR-002, FR-007 | Done |
| R3 | Time filing from tapping Report to saved | < 30 s | SC-001 | Open |
| R5 | File a bug from a capture; pull | The form lists the translated view, the original and the passages, with no way to remove them; the pull holds `<id>.png`, `<id>-translated.png` and the passages in the JSON, each passage with translation and words | FR-005, FR-014, SC-007 | Open |
| R6 | File a word report from a capture's word sheet; pull | It carries the same three items | FR-005 | Open |
| R7 | File a bug from the To Learn list; pull | No images and no passages | FR-005 | Open |
| R4 | Open Reports; read, delete, edit an unpulled one | All work | FR-006 | Done |
| R8 | Phone | With a 70-passage capture and ~700 telemetry events, tap a passage, then Report | The word sheet and the form open ≤ 100 ms after the tap; saved images show the view as it was at the tap | FR-015, SC-008 | Open |
