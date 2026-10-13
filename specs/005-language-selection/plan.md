# Plan: Language Selection

**Spec**: [spec.md](spec.md)

## Approach

Every Chinese-specific decision sits behind a `LearningLanguage` protocol in LiteracyKit;
`SimplifiedChinese` is the only conformer and wraps the segmenter, CC-CEDICT, Han and Pinyin code.
A `LanguagePair` (learning id + native language) is stored in UserDefaults, defaulting to
zh-Hans / en regardless of the phone's language. The translator, recognizer and pipeline take the
pair; the app builds the pipeline per capture from current settings. A Languages screen (More menu
of the To Learn list) picks the native language from what Apple Translation supports. The store,
collector and search call the language for learnability and matching, and take the pair as a
parameter.

## Constitution Check

| Principle | Status | Evidence |
|---|---|---|
| I. On-device & private | ✅ | Only the system's pack download; two setting strings persisted |
| II. Apple frameworks first | ✅ | Translation, Vision, Foundation |
| III. Shared core | ✅ | Language layer, settings and options in LiteracyKit; the app wires and renders |
| IV. Test-first core | ✅ tests pass; Sim and Unit checks open | `quickstart.md` |
| V. One channel at a time | ✅ | One language implemented; the protocol is a package boundary |

## Layout

- `Languages/`: `LearningLanguage` (protocol, `WordSegmenting`, registry), `SimplifiedChinese`,
  `LanguagePair` + `LanguageSettingsStore`, `NativeLanguageOptions` (with `TranslationCatalog` and
  `LanguageNames`).
- `AppleTranslator` and `VisionTextRecognizer` take the pair; `CapturePipeline` reports
  `.noLearnableText`.
- App: `LanguageSettings` (observable wrapper), `LanguagesView`, `LanguagePackRow`; screens name
  the languages and show "Definitions in English" when native differs.
