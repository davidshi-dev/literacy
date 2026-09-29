# Device checklist: Capture Card

Run on the iPhone with both Shortcuts set up (overlay and card; see 009 Platform Notes). Core
logic is covered by `cd Packages/LiteracyKit && swift test`. Status is as recorded in the spec
(2026-09-29, iPhone 15 Pro Max); update it here when a check is run.

| # | Check | Expected | Covers | Status |
|---|---|---|---|---|
| D1 | In another app on a learning-language screen, press the card trigger; read; dismiss | Card over the app, literacy not in front; lists every passage in order with crop, text, reading, translation; dismissing leaves the same screen | US1, US4, FR-001, FR-002, FR-004, FR-005, FR-006 | Done |
| D2 | Repeat D1 ten times | The source app is in front on the same screen every time, no extra gesture | SC-002 | Open |
| D3 | Card on a ~20-passage screen; time from screenshot to card | ≤ 0.5 s | US2, FR-008, SC-001 | Done (311 ms, 19 passages) |
| D4 | Watch a card while translations arrive | Each passage shows "translating", then its translation, on whichever page is shown; a failed one shows "no translation" | US2, FR-009 | Open |
| D5 | Time until all translations are filled, card vs overlay, same screen | Within 0.5 s of the overlay | SC-003 | Open |
| D6 | Capture a screen with > 10 passages, then a 75-passage screen | Pages of 10 with previous/next and position; all 75 shown, none truncated, never blank | US1 #3, FR-007, SC-005 | FR-007 done; SC-005 open |
| D7 | Tap "Open in literacy" while scrolled and paged | Card closes; overlay shows the same capture with word sheet within 1 s; telemetry has one recognize and one collect step | US1 #6, FR-014, SC-009 | FR-014 done; SC-009 open |
| D8 | Capture the same screen once per mode from an empty list | Identical entries and sighting counts; summary shown on the card | US3, FR-003, FR-010, FR-015, SC-004 | Open |
| D9 | Pull telemetry after captures in both modes | Every event has a mode; card events have a startup time | FR-016, SC-006 | Done |
| D10 | Card on a screen with no learning-language text | Card says so; nothing collected | FR-011 | Open |
| D11 | Card with translation data missing | Card shows text and readings, says data is missing and is downloaded in literacy; words still collected | FR-012 | Open |
| D12 | Press the card trigger while a card is shown | The new card replaces it | FR-013 | Open |
| D13 | Dismiss the card before translations finish; open the word later | The sighting has the translations that arrived | FR-015 | Open |
| D14 | Inspect app storage after captures; wait 5 minutes and tap "Open in literacy" | No full screenshot on disk or in Photos; after 5 minutes the card says the capture expired | FR-017, FR-018, FR-019, SC-007 | Open |
| D15 | With the overlay trigger, run the 001 and 003 device checklists | Same results as before this spec | US1 #5, US4, SC-008 | Open |
