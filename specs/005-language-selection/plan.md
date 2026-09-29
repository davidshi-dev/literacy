# Implementation Plan: Language Selection (Learning & Native Language)

**Branch**: `005-language-selection` | **Date**: 2026-09-28 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/005-language-selection/spec.md`

## Summary

Move every Chinese-specific decision behind a `LearningLanguage` protocol in LiteracyKit, with
`SimplifiedChinese` as the only implementation wrapping today's Segmenter, CC-CEDICT, Han and
Pinyin code. Store a `LanguagePair` (learning id + native language) in UserDefaults, defaulting to
zh-Hans / en regardless of the phone's language. Translator, recognizer and pipeline take the pair;
the app builds the pipeline per capture from current settings. A Languages screen lets the owner
pick the native language from the ones Apple Translation supports. Store-side generalisation waits
for 001 auto-collect (Phase B, after rebase).

## Technical Context

**Language/Version**: Swift 6 (Xcode 27, iOS 27 SDK), strict concurrency

**Primary Dependencies**: Apple only — Translation (`LanguageAvailability.supportedLanguages`),
Vision (`supportedRecognitionLanguages`), NaturalLanguage, Foundation, SwiftUI

**Storage**: UserDefaults (standard; App Group suite later). No SwiftData change here (001 owns it).

**Testing**: Swift Testing in LiteracyKit (`swift test`, macOS host); device checklist in quickstart.md

**Target Platform**: iOS 26+ iPhone; LiteracyKit also macOS 26 for tests

**Project Type**: mobile app + local Swift package

**Performance Goals**: no regression of 001 capture timings; settings change applies to next capture

**Constraints**: offline after pack download; app UI English on a Chinese-language phone

**Scale/Scope**: 1 learning language, ~20 native options, 1 new screen

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against the committed constitution (v1.x on `main`) and 001's pending v2.0.0; nothing here
depends on the difference.

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | Only the system's own pack download; nothing new persisted but two setting strings |
| II. Apple frameworks first | ✅ | Translation, Vision, Foundation only |
| III. Shared core | ✅ | Language layer, settings store and options logic in LiteracyKit; app only wires + UI |
| IV. Test-first core | ✅ | Kit tasks are test-first; device checklist D1–D7 in quickstart.md |
| V. Simplicity | ✅ | One language implemented; protocol is a package boundary, the kind of hook V allows. Share Sheet deferred |
| Constraints: "language-specific logic behind LiteracyKit interfaces" | ✅ | This feature is exactly that; the constraint's "no other pair until specified" is honoured (native choice is specified here) |

Post-design re-check: ✅ no violations.

## Project Structure

### Documentation (this feature)

```text
specs/005-language-selection/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/literacykit-api.md
└── tasks.md
```

### Source Code

```text
Packages/LiteracyKit/Sources/LiteracyKit/
├── Languages/
│   ├── LearningLanguage.swift        # protocol, WordSegmenting, LearningLanguages registry
│   ├── SimplifiedChinese.swift       # the only conformer
│   ├── LanguagePair.swift            # LanguagePair, LanguageSettingsStore
│   ├── NativeLanguageOptions.swift   # TranslationCatalog, options filter, LanguageNames
├── Translation/AppleTranslator.swift # source/target injected
├── Recognition/VisionTextRecognizer.swift  # language + native injected
├── Recognition/CapturePipeline.swift # .noLearnableText
└── Dictionary/Reading.swift          # + pronunciation
Packages/LiteracyKit/Tests/LiteracyKitTests/
├── LanguageSettingsStoreTests.swift
├── NativeLanguageOptionsTests.swift
├── SimplifiedChineseTests.swift
└── (updated) VisionTextRecognizerTests, TranslationTests, CapturePipelineTests

App/
├── AppServices.swift                 # settings, language, per-capture pipeline
├── Languages/LanguageSettings.swift  # @Observable wrapper
├── Languages/LanguagesView.swift     # "I'm learning" / "My language"
├── Setup/SetupView.swift, TranslationBenchmark.swift, AboutView.swift
├── Overlay/TranslatedScreenView.swift, CaptureViewModel.swift
├── WordSheet/WordSheetView.swift, ToLearn/*.swift   # names + pronunciation + definitions label
└── Capture/TranslateScreenshotIntent.swift          # neutral description
```

**Structure Decision**: existing app + package layout; new `Languages/` folders on both sides.

## Build Order (feeds /speckit-tasks)

Phase A (now, based on `main`):
1. Kit: `WordSegmenting`, `LearningLanguage`, `SimplifiedChinese`, registry — tests first.
2. Kit: `LanguagePair` + `LanguageSettingsStore` — tests first.
3. Kit: `TranslationCatalog`, `NativeLanguageOptions`, `LanguageNames` — tests first.
4. Kit: inject pair into `AppleTranslator`, `VisionTextRecognizer`; `.noLearnableText`; stand-in
   language recognizer test (SC-004).
5. App: `LanguageSettings`, `AppServices` wiring, per-capture pipeline, warm-up on change, fallback.
6. App: `LanguagesView` + More menu entry; Setup/overlay/word sheet/list text uses language names;
   definitions label; attribution from the language.
7. Build for device, run quickstart D1–D7.

Phase B (after 001 merges, rebase):
8. Store search via `LearningLanguage.matches`; collect check via `isLearnable`; pass `language.id`
   to `collect(_:language:)` and `entries(language:…)`; re-run SC-003 grep.

## Complexity Tracking

Not needed.

## Contracts with 001 auto-collect

Moved from the spec's Assumptions (2026-09-29). 001 relies on these (from literacy-4e,
2026-09-28); 005 keeps or coordinates them: `Segmenter` stays `Sendable` and keeps `words(in:)`,
`merge(_:at:)`, `split(_:at:)`, `tokens(_:)`; `WordToken.text` / `readings` unchanged; 001's "all
Han + has readings" collect check is the spot 005 generalizes to the learning language's
learnable-word rule; `Passage.id` stays a fresh UUID per capture, stable across translation
updates; the first `.ready` from `CapturePipeline.updates` still arrives before any translation.
