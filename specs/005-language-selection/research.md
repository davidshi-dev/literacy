# Research

## R1. Shape of the language layer

`LearningLanguage` owns everything language-specific: identifier, English display name, Vision
recognition languages, "contains learnable text", "is a learnable word", a `WordSegmenting`
segmenter, dictionary attribution, the definitions' language, and search matching.
`SimplifiedChinese` wraps the existing segmenter, dictionary, `Han` and `Pinyin` unchanged.
`LearningLanguages` is the registry (`supported` ids + `load(id:)`). `WordSegmenting` (`words(in:)`,
`tokens(_:)`, `merge(_:at:)`, `split(_:at:)`, `Sendable`) lets screens and the collector call the
same methods for any language. A generic `Segmenter<L>` was rejected (type noise, no benefit with
one language).

## R2. Settings

`LanguageSettingsStore` reads/writes a `LanguagePair` in an injected `UserDefaults` (keys
`language.learning`, `language.native`, BCP-47). Missing values default to `zh-Hans` / `en`; the
phone's locale is never consulted. Injection makes it unit-testable.

## R3. Native language options

`NativeLanguageOptions.load(for:catalog:)` returns the system's supported languages whose status
from the learning language is not `.unsupported`, excluding those with the same language code and
script as the learning language (compared on maximal identifiers: `zh` and `zh-Hans` are excluded
for a Simplified learner, `zh-Hant` remains), sorted by English name. `TranslationCatalog` wraps
`LanguageAvailability` so the filter is unit-tested.

## R4. Language names

`LanguageNames.english(_:)` uses an English locale, since `Locale.current` would show "法语" on a
Chinese phone. `SimplifiedChinese.displayName` is the fixed "Chinese (Simplified)".

## R5. Recognition languages

Vision gets the learning language's recognition languages first, then the native language if
`supportedRecognitionLanguages` has one with the same language code. Unsupported natives are
skipped, not failed. Passages are kept when `containsLearnableText` holds.

## R6. Applying a change without restart

`AppServices` builds the pipeline per capture from the current pair and re-runs `warmUp()` when the
native language changes.

## R7. Definitions language and readings

`LearningLanguage.definitionLanguage` is `en` for CC-CEDICT. `Reading.pronunciation` (= `pinyin`)
is what screens show; the stored `pinyin` field keeps its name because it is Codable in saved
entries.

## R8. Native language becomes unsupported

On launch and when Settings opens, an unsupported native resets to `en` and sets a one-shot
`language.fellBack` flag the Languages screen shows once.
