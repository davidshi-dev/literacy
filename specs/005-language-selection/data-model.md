# Data Model: Language Selection

No stored model is added here. The language key on To Learn entries (`VocabEntry.languageRaw`,
`#Unique([\.languageRaw, \.nativeRaw, \.text])`) is defined in 001 (see
`specs/001-screenshot-translate-and-capture/data-model.md`).

## LanguagePair (setting, UserDefaults)

| Field | Key | Type | Default | Rule |
|---|---|---|---|---|
| `learning` | `language.learning` | String (BCP-47) | `"zh-Hans"` | Must be in `LearningLanguages.supported`; otherwise the default. |
| `native` | `language.native` | `Locale.Language` stored as BCP-47 | `"en"` | Never the learning language (R3). Reset to `en` if translation reports it unsupported (R8). |

Also `language.fellBack` (Bool): set on reset to `en`, cleared once the Languages screen shows it.

## LearningLanguage (code, not stored)

| Member | Simplified Chinese |
|---|---|
| `id` | `"zh-Hans"` |
| `locale` | `Locale.Language("zh-Hans")` |
| `displayName` | "Chinese (Simplified)" |
| `recognitionLanguages` | `[zh-Hans]` |
| `containsLearnableText(_:)` | any Han character |
| `isLearnable(_:)` | all Han and at least one reading |
| `segmenter` | existing `Segmenter` over CC-CEDICT |
| `definitionLanguage` | `en` |
| `dictionaryAttribution` | CC-CEDICT notice (moved from AboutView) |
| `matches(query:text:readings:)` | characters, toneless pinyin, definitions (today's store search) |
