# Tasks: Language Selection

**Input**: plan.md, research.md, data-model.md, contracts/literacykit-api.md

Kit tasks are test-first (constitution IV): write the failing test, see it fail, implement.

## Phase A1: Foundational — language layer (blocks everything)

- [ ] T001 [US3] Test + add `WordSegmenting`, `LearningLanguage`, `LearningLanguages` in `Languages/LearningLanguage.swift`; `Segmenter: WordSegmenting`
- [ ] T002 [US3] Test + add `SimplifiedChinese` (recognition langs, containsLearnableText, isLearnable, matches, attribution, definitionLanguage) in `Languages/SimplifiedChinese.swift`
- [ ] T003 [P] Test + add `Reading.pronunciation`

## Phase A2: US1 — keeps working on a Chinese-language phone (P1)

- [ ] T004 [US1] Test + add `LanguagePair`, `LanguageSettingsStore` (defaults zh-Hans/en, never phone locale, invalid learning id → default)
- [ ] T005 [US1] `AppleTranslator(source:target:)`; update TranslationTests
- [ ] T006 [US1] `VisionTextRecognizer(language:native:)` + native recognition resolution; stand-in language test (SC-004)
- [ ] T007 [US1] `CapturePipeline.Result.noLearnableText`; update tests
- [ ] T008 [US1] App: `LanguageSettings` (@Observable), `AppServices` holds language + builds pipeline per capture; `services.segmenter` = language segmenter
- [ ] T009 [US1] App: SetupView download + TranslationBenchmark use the pair

## Phase A3: US2 — choose native language (P2)

- [ ] T010 [US2] Test + add `TranslationCatalog`, `SystemTranslationCatalog`, `NativeLanguageOptions`, `LanguageNames`
- [ ] T011 [US2] App: `LanguagesView` (native picker, download prompt via translationTask, fell-back notice) + More menu item
- [ ] T012 [US2] App: warm-up on native change; unsupported → reset to en + fellBack (R8)
- [ ] T013 [US2] App: "Definitions in English" label in word sheet and entry detail

## Phase A4: US3 — named languages everywhere (P3)

- [ ] T014 [US3] App: learning row (single option, "more coming") in LanguagesView
- [ ] T015 [US3] App: overlay toggle/empty/notice, setup, list empty state, search prompt, intent description use language names; pronunciation instead of pinyin; About attribution from the language

## Phase A5: Polish

- [ ] T016 `swift test` green; `xcodebuild` app build green
- [ ] T017 SC-003 grep; record remaining (Phase B) call sites
- [ ] T018 Device checklist D1–D7 (owner's iPhone)

## Phase B: after 003-auto-collect merges (rebase)

- [ ] T019 Rebase onto 003; resolve `CaptureViewModel`/`WordSheetModel` conflicts
- [ ] T020 Store search via `LearningLanguage.matches`; collect check via `isLearnable`; pass `language.id` to store APIs
- [ ] T021 Re-run tests, SC-003 grep, D3
