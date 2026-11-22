# Tasks 022: Character Breakdown and Memory Hooks

## Unit A: data build (Story 1 data, Story 3 ranking)

- [x] T001 `tools/cjkdecomp.lock` pin (commit, sha256) and download with checksum check; licence entry in `docs/LICENSES.md`.
- [x] T002 `characters` table: top-level layout and direct parts; no row for strokes-only or non-character parts; tests on fixture lines.
- [x] T003 Roles: sound by matching final (any reading, any tone), else CC-CEDICT gloss following variant/radical entries, else shape; tests.
- [x] T004 `parts` table: meaning, rank over the first 5,000 words in practice order, examples.

## Unit B: kit (Story 1)

- [x] T005 `LearningLanguage.breakdown(of:)`; Simplified Chinese reads `characters`; other languages nil.
- [x] T006 Coverage test: every character the build's rule shows, in the first 5,000 words, has a breakdown (`tools/test_build_characters.py` against cjk-decomp; the kit test holds the 0.2 s lookup and each row's shape).
- [x] T007 `PartIndex`: To Learn words containing a part, one store-worker query, off the main actor.

## Unit C: screens (Story 1)

- [x] T008 `CharacterBreakdownView` in To Learn's `EntryDetailView`, the capture `WordSheetView` and on practice cards after a wrong answer; "no breakdown known".
- [x] T009 Tapping a part lists the To Learn words containing it; VoiceOver labels; large Dynamic Type; a flow.

## Unit D: hooks (Story 2; after 020's schema merges)

- [ ] T010 `TextGenerating`, a FoundationModels adapter, a stand-in in `UITestProfile`. (Kit side done: `Characters/TextGenerating.swift`; the stand-in comes with T013.)
- [x] T011 `HookWriter`: clean, check, one retry, refusal/unavailable → "Write your own"; off the main actor; tests with a fake.
- [ ] T012 `CharacterHook` in the next schema version, migration test; edits kept.
- [ ] T013 `HookView` (edit, new hook), shown under the breakdown without delaying it; a flow with the stand-in.

## Unit E: parts (Story 3; after Unit D's schema)

- [ ] T014 `PartsListView` from "All parts": the ranked parts, meanings, examples, the user's parts marked; a flow.
- [ ] T015 `choosePartMeaning` cards with `PartProgress` (schema, migration test), mixed into sessions; tests and a flow.
