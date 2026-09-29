# Quickstart & Validation: Auto-collect

> Formerly spec 003 (auto-collect), merged into 001 (2026-09-29). Requirement IDs below are 001's (see `collection-id-map.md`); "US1–US4" of the old spec are 001 US5–US8. Other text is kept as written.

Prerequisites, build and dictionary steps are unchanged from
[001 quickstart](quickstart.md).

## Unit tests (no device)

```sh
cd Packages/LiteracyKit && swift test
```

Expected: all pass, including the new suites for `collect`, `correct`, familiarity, sorting,
`delete`, and `importLegacy` (the last runs against a 001-format store it builds in a temp
folder). The API under test is in [contracts/collection-api.md](contracts/collection-api.md),
and the import rules are in [collection-data-model.md](collection-data-model.md#import-from-001-research-r3).

## Device checklist (constitution IV — run before calling the feature done)

| # | Check | Expected | Spec |
|---|---|---|---|
| D0 | **Before installing this build**: copy the app's store off the phone (`xcrun devicectl device copy from … --domain-type appDataContainer --domain-identifier com.davidshi.literacy --source "Library/Application Support"`, as `tools/pull_diagnostics.sh` does) | Backup folder holds the 001 store | R3 safety |
| D1 | Install, open the To Learn list | Every 001 word present; former Now/Later/Rarely show familiarity 1/3/5; sighting counts equal old source counts; 001 store files gone | FR-040, SC-014 |
| D2 | Translate a Chinese screen; tap nothing | Summary "N words · M new" appears; the list gains the words | US5, SC-008 |
| D3 | Compare the timing line with a 001 capture of the same screen | "to view" and first English within 0.1 s of before; "collect @…" within 2 s of the view | SC-009, SC-010 |
| D4 | Translate the same screen again | No new entries; each word's count +1; detail shows both sightings with passage, crop, date | FR-024, SC-011 |
| D4a | Open an entry after translation finished | Each example shows passage, pinyin, English, crop, date | FR-025, FR-026, FR-038 |
| D4b | Close a translated view immediately after it appears; open one of its words | Example has passage + pinyin; English missing or present only for lines already translated | Spec US8 #4 |
| D5 | Scroll the translated view while collection runs | No visible stutter | R5 risk |
| D6 | Open a word sheet | No checkboxes, Save or Add all; rows show "new" or "seen N×" | FR-028 |
| D7 | Merge two words; close and reopen the sheet; split a word | Merged word shows; list has it with this sighting; parts lost it (and vanished if that was their only one) | US6, FR-029, FR-030 |
| D8 | Set a word's familiarity from the list row | ≤ 2 taps; level shown; persists after relaunch | US7, SC-012 |
| D9 | Filter by familiarity; sort by Most seen | Only that level; ordered by count | FR-033, FR-037 |
| D10 | Delete an entry from its detail | Confirmation, then gone; its crops gone if no other word used them | FR-039, R7 |
| D11 | Airplane mode, repeat D2 | Still collects | FR-020 |
| D12 | After a week, check the app's storage size (Settings → iPhone Storage) | < 200 MB for collected data | SC-013 |

## Results (2026-09-28)

- **D0** ✅ Backup of the 001 store: `~/Dev/literacy-backups/20260928-204030-pre-003/`
  (73 entries, 73 sources, 26 distinct passages, all tier Now).
- **D1** ✅ (read-only pull after first launch) log "import 001 store: 73 words";
  `Vocabulary.store` holds 73 entries (zh-Hans → en, familiarity 1, sightings total 73) and 26
  occasions; `Literacy.store` removed. Found: the list didn't reload after a language-pair
  switch, which made the list look empty (fixed in 296bfd7, not yet on the device).
- D2–D12: not yet run.
