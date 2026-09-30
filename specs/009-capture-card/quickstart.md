# Device checklist: Capture Card

Run on the iPhone with both Shortcuts set up (overlay and card; see the spec's Platform Notes).
Core logic is covered by `swift test`.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D1 | Phone | In another app on a learning-language screen, press the card trigger; read; dismiss | Card over the app, literacy not in front; lists every passage in order with crop, text, reading, translation; dismissing leaves the same screen | FR-001, FR-002, FR-004, FR-005, FR-006 | Phone ✓ |
| D2 | Phone | Repeat D1 ten times | The source app is in front on the same screen every time, no extra gesture | SC-002 | Phone ✓ |
| D3 | Phone | Card on a ~20-passage screen; time from screenshot to card | ≤ 0.5 s | FR-008, SC-001 | Phone ✓ (311 ms, 19 passages) |
| D4 | Phone | Watch a card while translations arrive | Each passage shows "translating", then its translation, on whichever page is shown; a failed one shows "no translation" | FR-009 | Phone ✓ |
| D5 | Phone | Time until all translations are filled, card vs overlay, same screen | Within 0.5 s of the overlay | SC-003 | Phone ✓ |
| D6 | Phone | Capture a screen with > 10 passages, then a 75-passage screen | Pages of 10 with previous/next and position; all 75 shown, none truncated, never blank | FR-007, SC-005 | Phone ✓ |
| D7 | Phone | Tap "Open in literacy" while scrolled and paged | Card closes; overlay shows the same capture with word sheet within 1 s; telemetry has one recognize and one collect step | FR-014, SC-009 | Phone ✓ |
| D8 | Phone | Capture the same screen once per mode from an empty list | Identical entries and sighting counts; summary shown on the card | FR-003, FR-010, FR-015, SC-004 | Phone ✓ |
| D9 | Phone | Pull telemetry after captures in both modes | Every event has a mode; card events have a startup time | FR-016, SC-006 | Phone ✓ |
| D10 | Phone | Card on a screen with no learning-language text | Card says so; nothing collected | FR-011 | Phone ✓ |
| D11 | Phone | Card with translation data missing | Card shows text and readings, says data is missing and is downloaded in literacy; words still collected | FR-012 | Phone ✓ |
| D12 | Phone | Press the card trigger while a card is shown | The new card replaces it | FR-013 | Phone ✓ |
| D13 | Phone | Dismiss the card before translations finish; open the word later | The sighting has the translations that arrived | FR-015 | Phone ✓ |
| D14 | Phone | Inspect app storage after captures; wait 5 minutes and tap "Open in literacy" | No full screenshot on disk or in Photos; after 5 minutes the card says the capture expired | FR-017, FR-018, FR-019, SC-007 | Phone ✓ |
| D15 | Phone | With the overlay trigger, run the overlay's device checklist | Same results as before the card existed | SC-008 | Open |
