# Research: Language Selection

## R1 — Shape of the language layer

**Decision**: a `LearningLanguage` protocol in LiteracyKit (`Languages/`) that owns everything
language-specific: identifier, English display name, Vision recognition languages, "contains
learnable text", "is a learnable word", a `WordSegmenting` segmenter, dictionary attribution, the
definitions' language, and reading search. `SimplifiedChinese` is the only conformer and wraps the
existing `Segmenter`, `CEDICTDictionary`, `Han` and `Pinyin` unchanged. `LearningLanguages` is the
registry (`supported` ids + `load(id:)`).

`WordSegmenting` (`words(in:)`, `tokens(_:)`, `merge(_:at:)`, `split(_:at:)`, `Sendable`) is
extracted from `Segmenter`'s existing API so screens and 001's Collector keep calling the same
methods through `services.segmenter`.

**Rationale**: the owner asked for code ready for more languages without building them (spec
FR-005, constitution V: hooks limited to boundaries). Wrapping rather than moving keeps 001's
dependencies (`Segmenter` Sendable, same methods, `WordToken`) untouched.

**Alternatives**: generic `Segmenter<L>` (more type noise, no benefit with one language); moving
Dictionary/Segmentation files into `Languages/SimplifiedChinese/` (rename churn during 001's
parallel work — the directories stay and count as part of the Chinese implementation for SC-003).

## R2 — Settings storage and defaults

**Decision**: `LanguageSettingsStore` in LiteracyKit reads/writes a `LanguagePair` in an injected
`UserDefaults` (keys `language.learning`, `language.native`, BCP-47 strings). Missing values
default to `zh-Hans` / `en`. The phone's locale is never consulted. The app wraps it in an
`@Observable` `LanguageSettings`.

**Rationale**: FR-001/FR-002, User Story 1 scenario 3. UserDefaults moves to the App Group suite
with the rest of the data later. Injected defaults make it unit-testable.

**Alternatives**: SwiftData settings row (overkill, couples to 001's schema); `@AppStorage` only
(untestable in the kit).

## R3 — Native language options

**Decision**: `NativeLanguageOptions.load(for:catalog:)` returns `LanguageAvailability().supportedLanguages`
whose status from the learning language is not `.unsupported`, excluding languages with the same
language code **and** script as the learning language (compared on maximal identifiers, so `zh`
and `zh-Hans` are excluded for a Simplified learner, while `zh-Hant` remains), sorted by English
name. A `TranslationCatalog` protocol wraps `LanguageAvailability` so the filter is unit-tested.

**Rationale**: FR-003 and the "equals learning language" edge case.

## R4 — Language names in English

**Decision**: `LanguageNames.english(_:)` uses `Locale(identifier: "en").localizedString(forIdentifier:)`.
`SimplifiedChinese.displayName` is the fixed "Chinese (Simplified)".

**Rationale**: `Locale.current` follows the phone, so on a Chinese phone "French" would be 法语,
violating FR-010. Foundation's English name for `zh-Hans` is "Chinese, Simplified"; the spec's
"Chinese (Simplified)" comes from the protocol instead.

## R5 — Recognition languages

**Decision**: Vision gets the learning language's recognition languages first, then the native
language if `RecognizeTextRequest().supportedRecognitionLanguages` contains a language with the
same language code (using that supported entry, e.g. `en-US` for `en`). Passages are kept when
`language.containsLearnableText(_:)`.

**Rationale**: today's list is `[zh-Hans, en-US]`; with English native the behaviour is identical
(SC-001). Native-language recognition exists only so mixed screens group correctly (spec
Assumptions); unsupported natives are skipped rather than failing.

## R6 — Applying a change without restart

**Decision**: `AppServices` builds `CapturePipeline` from the current pair for each capture (it is
two small structs) and re-runs `warmUp()` when the native language changes. The loaded
`LearningLanguage` is kept and reloaded only if the learning id changes.

**Rationale**: FR-007. Translation sessions are per call already.

## R7 — Definitions language

**Decision**: `LearningLanguage.definitionLanguage` (`en` for CC-CEDICT). Word sheet and entry
detail show "Definitions in English" under the definitions when the native language code differs.
`Reading` gains a computed `pronunciation` (= `pinyin`) used by screens; the stored `pinyin` field is
not renamed (it is Codable inside saved entries).

## R8 — Native language becomes unsupported

**Decision**: on launch and when Settings opens, if the pair's status is `.unsupported`, reset
native to `en` and set a one-shot `language.fellBack` flag the Languages screen shows once.

## R9 — Deferred to the rebase onto 001

The store's search (`Pinyin.plain`, `simplified`), the save/collect "all Han + readings" check, and
`VocabularyStore`'s language parameter live in code 001 is rewriting. After 001 merges, 005 rebases
and (a) routes search through `LearningLanguage.matches(query:text:readings:)`, (b) routes the
collect check through `isLearnable(_:)`, (c) passes `language.id` to `collect(_:language:)`.
Tasks for these are in Phase B of tasks.md; until then SC-003 is met except for these two store call
sites.

## R10 — Where the settings live in the UI

**Decision**: a "Languages" item in the To Learn list's More menu opens `LanguagesView` (two rows:
"I'm learning", "My language"). Setup step 3 names the pair and downloads it.
