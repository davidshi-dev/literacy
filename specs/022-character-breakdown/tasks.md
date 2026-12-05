# Tasks 022: Character Breakdown and Memory Hooks

## Unit A: data build (Story 1 data, Story 3 ranking)

- [x] T001 `tools/cjkdecomp.lock` pin (commit, sha256) and download with checksum check; licence entry in `docs/LICENSES.md`.
- [x] T002 `characters` table: top-level layout and direct parts; no row for strokes-only or non-character parts; tests on fixture lines.
- [x] T003 Roles: sound by matching final (any reading, any tone), else CC-CEDICT gloss following variant/radical entries, else shape; tests.
- [x] T004 `parts` table: meaning, rank over the first 5,000 words in practice order, examples.
- [x] T016 Owner answer 2026-11-22: a bare stroke among a character's parts hides its breakdown; a radical form stands for the character Unicode's `EquivalentUnifiedIdeograph.txt` links it to (new pinned input `tools/ucd-equivalent.lock`, Unicode licence in `docs/LICENSES.md`, the app's credits and `tools/licences.lock`); one rule, `shows_no_breakdown`; tests; tables regenerated (1,447 of 1,756 characters of the first 5,000 words have a breakdown).

## Unit B: kit (Story 1)

- [x] T005 `LearningLanguage.breakdown(of:)`; Simplified Chinese reads `characters`; other languages nil.
- [x] T006 Coverage test: every character the build's rule shows, in the first 5,000 words, has a breakdown (`tools/test_build_characters.py` against cjk-decomp; the kit test holds the 0.2 s lookup and each row's shape).
- [x] T007 `PartIndex` (cut 2026-12-05 with the part-to-words list).

## Unit C: screens (Story 1)

- [x] T008 `CharacterBreakdownView` in To Learn's `EntryDetailView`, the capture `WordSheetView` and on practice cards after a wrong answer; "no breakdown known".
- [x] T009 (cut 2026-12-05) Tapping a part lists the To Learn words containing it; VoiceOver labels; large Dynamic Type; a flow.

## Unit D: hooks (Story 2; after 020's schema merges)

- [x] T010 `TextGenerating` (writes the hook, the extra under the line), a FoundationModels adapter, a stand-in in `UITestProfile`. (Kit side done: `Characters/TextGenerating.swift`; the stand-in comes with T013.)
- [x] T011 `HookWriter`: clean, check, one retry, refusal/unavailable → "Write your own"; off the main actor; tests with a fake.
- [x] T012 `CharacterHook` (the extra hook; the line is not stored) in the next schema version, migration test; edits kept.
- [x] T013 `HookView` (edit, new hook), shown as the extra under the line, without delaying the breakdown or the line; a flow with the stand-in.

- [x] T017 The line from the parts, `LearningLanguage.breakdownLine(of:)` (kit, no model call, within the breakdown's 0.2 s); a shape-only part is left out of the line (owner, 2026-12-05; a test); test over the 50-character trial set: no line names a part meaning other than the listed one (`BreakdownLineTests`). The line view comes with T013.

## Unit E: parts (Story 3; after Unit D's schema)

- [x] T014 (cut 2026-12-05) `PartsListView` from "All parts": the ranked parts, meanings, examples, the user's parts marked; a flow.
- [x] T015 (cut 2026-12-05; `PartProgress` dropped in SchemaV10, test `SchemaV10MigrationTests`) `choosePartMeaning` cards with `PartProgress` (schema, migration test), mixed into sessions; tests and a flow. T015b done (kit: part cards in `PracticeSession`, `PartCard`, store `dueParts`/`recordPart`). T015a done: `PartProgress` (SchemaV8, lightweight stage, migration test).
