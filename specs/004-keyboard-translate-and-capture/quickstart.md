# Device checklist: Keyboard Translate & Capture

Core logic is covered by `swift test` (`KeyboardSessionTests`, `StoreMigrationTests`,
`CEDICTMeaningTests`). The keyboard itself needs the phone. Order matters: run D0, D1 and D2
before anything else, and D3 before D4.

| # | Where | Check | Expected | Covers | Result |
|---|---|---|---|---|---|
| D0 | Phone | Install over the current build, open the app, open To Learn | Every earlier word and its examples are there, counts unchanged | FR-020, SC-008 | Phone ✓ |
| D1 | Phone | Add the keyboard, allow Full Access, type "where is the station" in Notes | A Chinese translation with pinyin appears within 2 s and is inserted on tap | FR-006, SC-010 | Open |
| D2 | Phone | Use it for a minute; note whether the system ever kills it | Appears in < 1 s; suggestions update < 0.2 s per key; no crash or blank keyboard | SC-004, SC-005 | Open |
| D3 | Phone | Type "train station"; tap 火车站; open the app | 火车站 in To Learn, sighting shows the word, pinyin, "train station", keyboard marker; word found and inserted in < 10 s | FR-015, FR-016, FR-021, SC-001 | Open |
| D4 | Phone | Insert a sentence translation | Its words are collected once each; one example lists them | FR-015, FR-016 | Open |
| D5 | Phone | Type "eating", "friend", a word with no match | Base-word matches; "No match" and return inserts the text | FR-006, FR-007, SC-002 | Open |
| D6 | Phone | Turn Full Access off; type and insert | Suggestions and insertion work, one notice, nothing collected; note which language pair it used | FR-018 | Open |
| D7 | Phone | Airplane mode | Word suggestions work; translation works if the pack is installed | FR-023, SC-006 | Open |
| D8 | Phone | Long-press a word suggestion | All definitions, nothing inserted | FR-008 | Open |
| D9 | Phone | A password field and a banking app | System keyboard used | Edge cases | Open |
| D10 | Phone | Change the native language in the app, come back to the keyboard | Follows the change | FR-005 | Open |
| D11 | Phone | Setup screen before and after enabling the keyboard | Step explains Full Access, shows complete once enabled, stays reachable | FR-026 | Open |
| D12 | Phone | Insert the same word twice; delete a word in the app | Two sightings, one entry; deleting removes both | FR-015, FR-022 | Open |
| D14 | Phone | Type a 10-word sentence quickly, then a long one; turn haptics off in Setup → keyboard and type | Keys respond at once with a tap each and the click if system clicks are on; a spinner (not text) shows while translating; no lag or dropped keys; no taps when off | FR-006, FR-027, SC-004 | Open |
| D13 | Phone | A week of daily use | ≥ 20 new words, no blocking failure | SC-009 | Open |
