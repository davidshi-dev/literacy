# Tasks

The earlier implementation is done and tested. What remains is verification, one gap and the translation-speed work.

- [ ] T001 ⚑ Run the device checklist D1–D13 in `quickstart.md`; record results there and in the spec's Status column
- [ ] T002 ⚑ Collect 20 reference screenshots with the owner and run `ReferenceSetTests` (SC-002, SC-004); tune paragraph grouping if under target
- [ ] T003 SC-001, SC-014: translation speed. Built by T005–T012; tick it only after T013 passes.

**Translation speed** (plan.md "Translation speed"). Tests first, in `Packages/LiteracyKit/Tests/LiteracyKitTests`, with the fakes there.

- [x] T005 [P] Test `LocalTranslations` (FR-041, FR-042, FR-044): a stored translation and a single-word gloss are yielded before the engine is called; the engine gets only the rest, in recognition order; passages with none of these behave as today. New `TranslationSpeedTests.swift`.
- [x] T006 [P] Test `VocabularyStore.translations(forPassages:)` (FR-041): one call returns the stored translation by passage text for this list only, none for another language pair's list or for an occasion without a translation.
- [x] T007 [P] Test `LearningLanguage.gloss(for:)` in `SimplifiedChineseTests.swift` (FR-042): the first definition for exactly one dictionary word, nil for two words, mixed text or an unknown word, and nil when the native language is not the definition language.
- [x] T008 Add `VocabularyStore.translations(forPassages:)` in `Vocabulary/VocabularyStore.swift` (one batch query by passage text).
- [x] T009 Add `gloss(for:native:)` to `LearningLanguage` and `SimplifiedChinese` in `Languages/`.
- [x] T010 Add `LocalTranslations`, a `PassageTranslating` wrapper in `Translation/`, taking the store lookup and `gloss`; use it in `CapturePipeline` for `updates` and `retranslate`, and pass the store when `AppServices` builds the pipeline.
- [x] T011 FR-043: `CapturePipeline.updates` starts `translator.warmUp()` beside the availability check, and `AppleTranslator` becomes a class with one shared session (plan.md), and `AppServices` keeps one `CapturePipeline`, rebuilt on a language change. Add an `engine` telemetry step (ready time) in `Telemetry/TelemetryEvent.swift`; `AppServices.pipeline` must not build a new translator per read.
- [x] T012 Delete what this leaves unused (a warm-up nobody reaches, a duplicate session) and run `swift test`.
- [ ] T013 ⚑ Device check D5b on a release build (`quickstart.md`); record the times in `research.md` R4b. If SC-001 or SC-014 fails, report the numbers and decide with the owner.
