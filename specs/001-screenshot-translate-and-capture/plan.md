# Implementation Plan: Screenshot Translate & Save to "To Learn"

**Branch**: `001-screenshot-translate` | **Date**: 2026-09-28 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/001-screenshot-translate-and-capture/spec.md`

## Summary

A Shortcut (Take Screenshot → literacy's *Translate Screenshot* App Intent) hands a screenshot to
the foreground app in memory. Vision recognizes Simplified Chinese lines; Apple's Translation
framework translates them on-device; SwiftUI draws English over each line with an
original/translated toggle. Tapping a line segments it (NLTokenizer + CC-CEDICT fallback) into
words with pinyin and definitions; selected words are saved to a SwiftData store in an App Group
with the sentence and a small crop. The To Learn list supports search and Now/Later/Rarely
priority tiers — no deletion. All domain logic lives in the `LiteracyKit` package, tested on the
Mac with `swift test`.

## Technical Context

**Language/Version**: Swift 6 (Xcode 27), strict concurrency

**Primary Dependencies**: Apple only — Vision, Translation, NaturalLanguage, AppIntents,
SwiftData, SwiftUI, SQLite3. Dev-time: XcodeGen, Python 3 (dictionary build).

**Storage**: SwiftData in App Group container; bundled read-only `cedict.sqlite`

**Testing**: Swift Testing in LiteracyKit (`swift test`, macOS host); device checklist in
quickstart.md

**Target Platform**: iOS 26+ (iPhone). LiteracyKit also builds for macOS 26 for testing.

**Project Type**: mobile app + local Swift package

**Performance Goals**: trigger → translated view < 3 s for ≤ 20 passages (SC-001); word sheet
opens < 300 ms

**Constraints**: fully offline after setup; no screenshot persisted; no network use for captured
content

**Scale/Scope**: single user; thousands of entries; ~8 screens

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | Intent → in-memory `CaptureRouter`; Vision/Translation/NLTokenizer on-device; only crop + sentence saved (R1, R7) |
| II. Apple frameworks first | ✅ | No third-party runtime deps. XcodeGen is dev-only (R8) |
| III. Shared core (LiteracyKit) | ✅ | Recognition, translation, dictionary, segmentation, store, imaging in package; store in App Group (R6) |
| IV. Test-first core | ✅ | All LiteracyKit units test-first on the Mac; device checklist D1–D12 |
| V. One channel at a time | ✅ | Only screenshot channel; `CaptureOrigin.keyboard` and `learningStatus` are data-model hooks only |
| Licensing | ✅ | CC-CEDICT CC BY-SA 4.0, attribution screen; `docs/LICENSES.md` |

Post-design re-check: ✅ no violations; Complexity Tracking not needed.

## Project Structure

### Documentation (this feature)

```text
specs/001-screenshot-translate-and-capture/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── literacykit-api.md
│   └── app-intent.md
└── tasks.md             # /speckit-tasks
```

### Source Code (repository root)

```text
project.yml                         # XcodeGen: Literacy app target, App Group, entitlements
App/
├── LiteracyApp.swift               # scene, model container, CaptureRouter injection
├── Capture/
│   ├── TranslateScreenshotIntent.swift
│   ├── LiteracyShortcuts.swift     # AppShortcutsProvider
│   └── CaptureRouter.swift         # in-memory current capture
├── Overlay/
│   ├── TranslatedScreenView.swift  # screenshot + overlays + toggle
│   └── CaptureViewModel.swift      # recognize → translate pipeline state
├── WordSheet/
│   ├── WordSheetView.swift
│   └── WordSheetModel.swift        # tokens, selection, merge/split, save
├── ToLearn/
│   ├── ToLearnListView.swift       # search, tier filter, push back / bring forward
│   └── EntryDetailView.swift       # readings + sources with crops
├── Setup/
│   ├── SetupView.swift             # shortcut steps, language pack (translationTask)
│   └── AboutView.swift             # CC-CEDICT attribution
└── Resources/                      # Assets, Info.plist, entitlements

Packages/LiteracyKit/
├── Package.swift                   # iOS 26, macOS 26
├── Sources/LiteracyKit/
│   ├── Recognition/  (Passage, TextRecognizing, VisionTextRecognizer, Geometry)
│   ├── Translation/  (PassageTranslating, AppleTranslator)
│   ├── Dictionary/   (Reading, DictionaryLookup, CEDICTDictionary, Pinyin)
│   ├── Segmentation/ (WordToken, Segmenter)
│   ├── Vocabulary/   (VocabEntry, VocabSource, enums, VocabularyStore)
│   ├── Imaging/      (Crop)
│   └── Resources/cedict.sqlite
└── Tests/LiteracyKitTests/
    ├── Fixtures/     (rendered-text PNGs, mini cedict, reference/ gitignored)
    └── *Tests.swift

tools/build_dict.py                 # CC-CEDICT → cedict.sqlite
docs/LICENSES.md
```

**Structure Decision**: one iOS app target plus the local `LiteracyKit` package. The keyboard
extension (spec 004) will be a second target linking the same package; nothing in this layout
changes for it.

## Build Order (feeds /speckit-tasks)

0. **Device spike** (throwaway): confirm *Take Screenshot* from the Action button captures the
   underlying app and passes to an App Intent in < 1 s. Blocks US1 design if it fails.
1. **Foundation**: repo scaffolding, XcodeGen project, LiteracyKit package, dictionary build
   script + committed `cedict.sqlite`, LICENSES.
2. **US1 (P1)**: Geometry → VisionTextRecognizer → PassageTranslating (fake + Apple) →
   intent/router → overlay + toggle → offline check.
3. **US2 (P2)**: CEDICTDictionary → Segmenter (+ merge/split) → Crop → VocabularyStore.save /
   savedSet → WordSheet.
4. **US3 (P3)**: store queries (search, tier filter, pushBack/bringForward) → list + detail.
5. **US4 (P4)**: Setup screens, language-pack download, attribution.
6. **Polish**: reference-set test, device checklist D1–D12, performance pass on SC-001.

## Risks

| Risk | Mitigation |
|---|---|
| Shortcut screenshot captures the wrong screen or is slow | Step 0 spike before anything else |
| Line-level passages split paragraphs, hurting translation | Measure on reference set; switch to `RecognizeDocumentsRequest` paragraphs (R2) |
| Translation latency > 3 s | Batch requests; try `.lowLatency` strategy (R3) |
| Tokenizer splits poorly on slang/names | Dictionary fallback + manual merge/split; measure SC-004 |
| SwiftData unique constraint blocks future CloudKit sync | Recorded in R6; out of scope for v1 |

## Complexity Tracking

Not needed — no constitution violations.
