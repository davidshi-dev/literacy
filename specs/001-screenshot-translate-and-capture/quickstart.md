# Device Checklist

Run on the iPhone (iOS 26+, Action button). Build and unit tests: see CLAUDE.md. Not run yet
unless a Result is given.

| # | Check | Expected | Covers | Result |
|---|---|---|---|---|
| D1 | Fresh install: follow setup; open About | Steps show completion; language pack downloads; attribution shown | FR-019, FR-020 | Open |
| D2 | Bind "Translate Screen" to the Action button; press it on a WeChat/Weibo/web screen; tap nothing | Translated view; "N words · M new" appears; list gains the words | FR-001, FR-003, FR-017, FR-021, FR-027, SC-008 | Open |
| D3 | Press-and-hold / toggle | Original, then translation again | FR-004 | Open |
| D4 | Airplane mode, repeat D2 | Still works and collects | FR-005, SC-006 | Open |
| D5 | Time a ~20-passage screen against a build without collection | View within 0.1 s of before; collection done within 2 s | FR-022, SC-009, SC-010 | Open (SC-001 measured: not met) |
| D6 | Translate the same screen twice | No new entries, counts unchanged, detail shows one sighting per passage, storage does not grow | FR-012, FR-024, FR-040, SC-011 | Open |
| D7 | Tap a passage; merge two words; reopen; split one | No selection/Save controls; rows "new" or "seen N times"; corrected words in list, parts lose the sighting | FR-008, FR-009, FR-028–FR-030 | Open |
| D8 | Set a word's familiarity from the list row; relaunch | ≤ 2 taps; level persists | FR-032, SC-012 | Open |
| D9 | Search by character, pinyin without tones, English; filter by level; sort Most seen | Matching entries; rows show counts | FR-015, FR-033, FR-036, FR-037 | Open |
| D10 | Open an entry; delete it | Sightings show passage, reading, translation, crop, origin, date; confirmation, then gone with unshared crops | FR-038, FR-039 | Open |
| D11 | Capture a screen with no Chinese; remove the language pack and capture | "not detected" prompt; original + download banner, sheet still works | FR-005a, edge cases | Open |
| D12 | Download the app container | No full screenshots, only crops | FR-006, SC-005 | Open |
| D13 | After a week of use | ≥ 30 words, storage < 200 MB, no blocking failure | SC-007, SC-013 | Open |

## Reference set (SC-002, SC-004)

Put 20 real screenshots and an `expected.json` (passage texts, word splits) in
`Packages/LiteracyKit/Tests/LiteracyKitTests/Fixtures/reference/` (gitignored, may hold private
content). `swift test --filter ReferenceSetTests` reports recognition coverage (≥ 90%) and split
accuracy (≥ 85%). Not run: the folder does not exist.

## Unit-tested requirements

FR-002, FR-005a, FR-009, FR-011, FR-012, FR-014, FR-015, FR-021–FR-026, FR-029–FR-031, FR-033,
FR-035, FR-037, FR-039, FR-040, SC-008, SC-011: `swift test`, 172 passing.
