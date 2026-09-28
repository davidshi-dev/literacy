# Tasks: Language Selection

**Input**: plan.md, research.md, data-model.md, contracts/literacykit-api.md

Kit tasks are test-first (constitution IV): write the failing test, see it fail, implement.

## Phase A1: Foundational — language layer (blocks everything)

- [x] T001 [US3] Test + add `WordSegmenting`, `LearningLanguage`, `LearningLanguages` in `Languages/LearningLanguage.swift`; `Segmenter: WordSegmenting`
- [x] T002 [US3] Test + add `SimplifiedChinese` (recognition langs, containsLearnableText, isLearnable, matches, attribution, definitionLanguage) in `Languages/SimplifiedChinese.swift`
- [x] T003 [P] Test + add `Reading.pronunciation`

## Phase A2: US1 — keeps working on a Chinese-language phone (P1)

- [x] T004 [US1] Test + add `LanguagePair`, `LanguageSettingsStore` (defaults zh-Hans/en, never phone locale, invalid learning id → default)
- [x] T005 [US1] `AppleTranslator(source:target:)`; update TranslationTests
- [x] T006 [US1] `VisionTextRecognizer(language:native:)` + native recognition resolution; stand-in language test (SC-004)
- [x] T007 [US1] `CapturePipeline.Result.noLearnableText`; update tests
- [x] T008 [US1] App: `LanguageSettings` (@Observable), `AppServices` holds language + builds pipeline per capture; `services.segmenter` = language segmenter
- [x] T009 [US1] App: SetupView download + TranslationBenchmark use the pair

## Phase A3: US2 — choose native language (P2)

- [x] T010 [US2] Test + add `TranslationCatalog`, `SystemTranslationCatalog`, `NativeLanguageOptions`, `LanguageNames`
- [x] T011 [US2] App: `LanguagesView` (native picker, download prompt via translationTask, fell-back notice) + More menu item
- [x] T012 [US2] App: warm-up on native change; unsupported → reset to en + fellBack (R8)
- [x] T013 [US2] App: "Definitions in English" label in word sheet and entry detail

## Phase A4: US3 — named languages everywhere (P3)

- [x] T014 [US3] App: learning row (single option, "more coming") in LanguagesView
- [x] T015 [US3] App: overlay toggle/empty/notice, setup, list empty state, search prompt, intent description use language names; pronunciation instead of pinyin; About attribution from the language

## Phase A5: Polish

- [x] T016 `swift test` green; `xcodebuild` app build green
- [x] T017 SC-003 grep; record remaining (Phase B) call sites
- [ ] T018 Device checklist D1–D7 (owner's iPhone)

## Phase B: after 003-auto-collect merges (rebase)

- [X] T019 Rebase onto 003; resolve `CaptureViewModel`/`WordSheetModel` conflicts — done in 003's integration (merge 5191b96, on main as 1b336ef)
- [X] T020 Store search via `LearningLanguage.matches`; collect check via `isLearnable`; pass `language.id` to store APIs — done in 003's integration (5191b96)
- [ ] T021 Re-run tests, SC-003 grep, D3 — tests re-run in 003 (93 pass); SC-003 grep and D3 still open
- [X] T022 Per-pair lists (FR-007a, owner 2026-09-28): SchemaV2 `nativeRaw` + unique — done in 003 (adccc87; reload fix 296bfd7)
  (languageRaw, nativeRaw, text); 001 import → `en`; every store call takes the pair; To Learn
  title shows the pair; "My language" footer: "Each language has its own To Learn list. Switching
  keeps your current list." Device check: switch en → fr → en and the English list returns intact.

Rebase notes from 003 (fc16b64, 2026-09-28):
- `CaptureViewModel.addAllOnScreen` is gone (auto-collect); rename its `.noChinese` match to
  `.noLearnableText`. It reads `services.pipeline` once per `load()`, so the per-capture pipeline fits.
- `Collector.occasions(for:in:segmenter:at:)` takes a concrete `Segmenter` inside `Task.detached`:
  change to `any WordSegmenting` (already `Sendable`).
- Learnability check lives in `VocabularyStore.collect` (`!readings.isEmpty && Han.isAllHan`) →
  `LearningLanguage.isLearnable`. `correct(...)` intentionally skips it (merged words, 003 R4) — keep.
- `WordSheetModel` works with `any WordSegmenting` unchanged.
- `ToLearnListView`: 003 adds a leading Sort menu; put Languages in its More menu next to Setup.

## Status (2026-09-28)

- Kit: 69 tests pass (`swift test`), incl. a stand-in second language (SC-004).
- App builds. Simulator UI tests: 001 capture flow passes; `LanguagesUITests` passes on a
  zh-Hans-locale simulator up to the native picker, then skips — the simulator reports no
  translation languages, so the picker is checked on device (D4). No reference screenshots exist,
  so SC-001 is checked by D3.
- SC-003 grep leftovers: `LearningLanguages` registry ids (by design); `VocabularyStore` Han check
  and pinyin search (T020, Phase B); debug-only `TranslationBenchmark` (benchmarks the Chinese pair).
- Remaining: T018 device checklist, Phase B.
