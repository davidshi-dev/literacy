# Data Model

No stored model beyond two settings. The language key on To Learn entries is defined in
`001-screenshot-translate-and-capture` (`data-model.md`).

## LanguagePair (UserDefaults)

| Field | Key | Default | Rule |
|---|---|---|---|
| `learning` | `language.learning` | `"zh-Hans"` | Must be in `LearningLanguages.supported`, else the default |
| `native` | `language.native` | `"en"` | Never the learning language; reset to `en` if translation reports it unsupported |

`language.fellBack` (Bool): set on reset to `en`, cleared once the Languages screen shows it.

## LearningLanguage (code, not stored)

| Member | Simplified Chinese |
|---|---|
| `id` | `"zh-Hans"` |
| `displayName` | "Chinese (Simplified)" |
| `recognitionLanguages` | `[zh-Hans]` |
| `containsLearnableText(_:)` | any Han character |
| `isLearnable(_:)` | all Han and at least one reading |
| `segmenter` | the segmenter over CC-CEDICT |
| `definitionLanguage` | `en` |
| `dictionaryAttribution` | CC-CEDICT notice |
| `matches(query:text:readings:)` | characters, toneless pinyin, definitions |
