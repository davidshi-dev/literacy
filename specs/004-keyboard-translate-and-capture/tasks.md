# Tasks 004: Keyboard Translate & Capture

Kit tasks are test-first: write the failing test named in the task, then the code. Paths are from
the repo root; `Kit` = `Packages/LiteracyKit/Sources/LiteracyKit`, `KitTests` =
`Packages/LiteracyKit/Tests/LiteracyKitTests`.

## Phase 1: Setup

- [x] T001 Fetch jieba `dict.txt` (MIT) into `tools/.cache/`; record its licence and the frequency use in `docs/LICENSES.md`
- [x] T002 Extend `tools/build_dict.py`: `entries.frequency INTEGER NOT NULL DEFAULT 0`, `senses(entry_id, sense)` indexed, `sense_fts` FTS5 `tokenize='porter unicode61'`, `meta` frequency source; rebuild `Kit/Resources/cedict.sqlite`; update its docstring and `specs/001-screenshot-translate-and-capture/data-model.md` if it lists the schema

## Phase 2: Foundational (blocks every story)

- [x] T003 [P] `KitTests/StoreMigrationTests.swift` (nothing to move; moves store + `-wal` + `-shm` + `.Vocabulary_SUPPORT`; counts differ keeps legacy; group already has a store) then `Kit/Vocabulary/StoreMigration.swift` (FR-020, SC-008)
- [x] T004 [P] `KitTests/LanguageSettingsStoreTests.swift`: values copied once from the old defaults into the group's; then `LanguageSettingsStore.migrate(from:to:)`
- [x] T005 Wire the App Group: `AppServices.makeStore()` opens the group store after `StoreMigration`; `LanguageSettings` uses the group's defaults; delete the Personal-Team fallback and `VocabularyStore.local` if nothing else calls it (grep)
- [x] T006 [P] `KitTests/CEDICTMeaningTests.swift` (exact sense, "to " verbs, prefix, whole word, stemmed "eating", frequency order, SC-002 sample of 100 in a fixture, SC-004: a query over the full dictionary returns in < 0.2 s) then `CEDICTDictionary.words(meaning:limit:)`, `DictionaryLookup.words(meaning:limit:)` (update `FakeDictionary`), `LearningLanguage.words(meaning:limit:)` in `SimplifiedChinese` (FR-006, FR-007, FR-010)
- [x] T007 [P] `KitTests/TranslationTests.swift`: `TextTranslating` with a fake; then `Kit/Translation/TextTranslating.swift` and `AppleTranslator` conforming, reversed pair (source = native, target = learning)
- [x] T008 `KitTests/VocabularyStoreTests.swift`: a `.keyboard` occasion with text already in the list still adds a sighting; `NewOccasion.translation` stored; `familiarities(for:)`; then `VocabularyStore.collect` (skip duplicate text only for `.screenshot`), `NewOccasion.translation`, `familiarities(for:)` (FR-015, FR-016, FR-017)

## Phase 3: US1 (P1) Type in the native language, insert the learning language

- [x] T009 [US1] `KitTests/KeyboardSessionTests.swift`: composition and delete; space extends, return returns typed text (FR-009); word suggestions per keystroke (FR-006); phrase gets a translation after the pause and a late one never replaces newer suggestions; missing pack gives `.translationUnavailable`; no match gives `.noMatch`; `directionLabel` (FR-010); `definitions(of:)` (FR-008)
- [x] T010 [US1] `Kit/Keyboard/KeyboardSession.swift`, `Suggestion.swift` per `contracts/keyboard-session.md`
- [x] T011 [US1] Add target `LiteracyKeyboard` to `project.yml` (extension, `RequestsOpenAccess: true`, App Group entitlement, `Keyboard/` sources, embedded in `Literacy`); `xcodegen generate`; build signed
- [ ] T015 [US1] Device spike right after T011 builds: a bare keyboard with one button that translates a fixed phrase, for D1 and the memory half of D2; if D1 fails, stop and tell the owner before T012
- [x] T012 [US1] `Keyboard/KeyboardViewController.swift`: hosts the SwiftUI view, inserts `choose`/`commitTyped` text through `textDocumentProxy`, globe key via `handleInputModeList`, reads `hasFullAccess` (FR-001, FR-018)
- [x] T013 [US1] `Keyboard/KeyboardView.swift`: QWERTY, shift, delete repeating on hold, space, return, numbers/symbols layer, composition bar, suggestion strip with long-press (FR-003, FR-004, FR-008)
- [x] T014 [US1] Pair follows settings each time the keyboard appears (FR-005); extend `NoNetworkTests` to scan `Keyboard/` (FR-023)

## Phase 4: US2 (P2) Inserted words are collected into To Learn

- [x] T016 [US2] `KitTests/CollectorTests.swift`: keyboard occasion has the inserted text, reading, typed text as translation, no crop, one entry per learnable word, unlearnable words skipped; then `Collector.occasion(inserting:typed:language:at:)` (FR-015, FR-016)
- [x] T017 [US2] `KitTests/KeyboardSessionTests.swift`: `choose` collects; collector nil or throwing still returns the text and sets `.notSaving` once per session; familiarity shown on word suggestions; nothing else stored (FR-017, FR-018, FR-019, FR-024)
- [x] T018 [US2] Collect in `KeyboardSession.choose` through `KeyboardCollecting`; `VocabularyStore` conforms via a small adapter in `Kit/Keyboard/`
- [x] T019 [US2] Keyboard marks a newly collected word briefly (FR-017) in `Keyboard/KeyboardView.swift`
- [x] T020 [US2] `App/ToLearn/EntryDetailView.swift` and the To Learn list: keyboard examples show inserted text, reading, typed text, keyboard marker, date, no image; list refetches when the app becomes active (FR-021, FR-022)

## Phase 5: US4 (P4) Keyboard setup

- [x] T021 [US4] `App/Setup/SetupView.swift`: keyboard step (how to enable, why Full Access, nothing leaves the phone, link to Settings, complete when the keyboard is among the active input modes, reachable after setup) (FR-026)

## Phase 5b: Keyboard feels right (device feedback)

- [ ] T027 [US1] `KitTests/KeyboardSessionTests.swift`: word lookups run off the main thread and a newer keystroke discards a stale result; text over 4 words looks up no words; a one-letter query finds no prefix matches; then `KeyboardSession.refresh` and `CEDICTDictionary.words` (SC-004)
- [ ] T028 [US1] `Keyboard/KeyboardView.swift`: split the suggestion bar from the key grid so a keystroke redraws only the bar; keys fire on touch-down; a spinner instead of "Translating…" (FR-006)
- [ ] T029 [US1] `KitTests/KeyboardSettingsStoreTests.swift` (haptics default on, persists) then `KeyboardSettingsStore` in the group defaults (FR-027)
- [ ] T030 [US1] Haptic tap and click sound on every key and suggestion tap in `Keyboard/`; a haptics toggle in `App/Setup/SetupView.swift`'s keyboard step (FR-027)

## Phase 6: Polish

- [x] T022 Dead code: grep for what the change orphaned (`VocabularyStore.local`, the fallback comment in `AppServices`, unused parameters) and delete it
- [x] T023 `tools/spec_coverage.py`; `swift test`; build the app and the extension from the worktree
- [x] T024 Update `docs/backlog.md` (share-sheet entry no longer blocked) and `docs/vision.md` if they mention the block
- [x] T026 Constitution principle I amended (4.3.0, owner-approved): a keyboard sighting keeps the typed text and the inserted text
- [ ] T025 Run the device checks D0–D13 in `quickstart.md` on the phone (open until run)

## Dependencies

T001 → T002 → T006. T003, T004 → T005. T006, T007, T008 → T009 → T010 → T012–T014. T008 → T016 →
T017 → T018. T011 needs T005. T015 needs T011. T020 needs T018. T021 needs T011.

## Parallel

T003, T004, T006, T007 touch different files. T021 can run beside Phase 4.

## Strategy

MVP is Phase 1–3 (the keyboard suggests and inserts), then Phase 4 (collection). Do T015 as soon as
T011 builds, because D1 decides whether sentence translation survives.
