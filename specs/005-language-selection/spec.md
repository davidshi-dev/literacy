# Feature Specification: Language Selection (Learning & Native Language)

**Feature Branch**: `005-language-selection`

**Created**: 2026-09-28

**Status**: Draft

**Input**: User description: "I will be changing my phone language to Chinese natively, and I want
the option to define my native language and define the language I want to learn. I want a real
choice of language to learn to expand it in the future, and the code should support multiple
languages in the future, but for now leave it on Chinese. Native language: selectable now."

Decisions confirmed with the owner on 2026-09-28:

- The language to learn is a real, stored setting backed by a pluggable language layer; Simplified
  Chinese is the only language offered in this feature.
- The native language is selectable now, from the languages on-device translation supports for
  the learning language.
- The app does not infer either language from the phone's system language, because the owner is
  switching the phone to Chinese.
- The language key on saved words ships in 003-auto-collect's data migration (one migration for
  the owner's data), not in a separate migration here.
- Amendment (owner, 2026-09-28): **each language pair has its own To Learn list.** Switching the
  native language (e.g. English → French) shows a separate list for the new pair; the previous
  list is kept, untouched, and returns when the owner switches back. Saved phrases are never
  converted between native languages. The pair key ships in 003's SchemaV2 alongside the
  learning-language key.
- A share-sheet capture channel is deferred until the paid Developer Program membership is active
  (App Groups); see `docs/backlog.md`.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The app keeps working after the phone switches to Chinese (Priority: P1)

The owner changes the iPhone's system language to Chinese. Nothing about literacy changes:
screenshots of Chinese screens are still translated into the owner's chosen native language
(English), words are still split and looked up, the To Learn list is intact, and the app's own
screens stay in English.

**Why this priority**: This is the owner's immediate need and the reason for the feature; a
regression here breaks the only capture channel.

**Independent Test**: With native language English, set the phone's system language to 简体中文,
trigger the Translate Screen shortcut on a Chinese web page, and confirm the translated view shows
English, word sheets show pinyin and English definitions, and the To Learn list still holds every
earlier word.

**Acceptance Scenarios**:

1. **Given** native language English and the phone set to Chinese, **When** a screenshot is
   translated, **Then** passages are translated into English.
2. **Given** the phone set to Chinese, **When** the app is opened, **Then** the app's own labels
   are in English (system-provided controls may follow the phone's language).
3. **Given** a first launch after this update on a phone already set to Chinese, **When** no
   language has been chosen yet, **Then** the learning language is Simplified Chinese and the
   native language is English, not Chinese.

---

### User Story 2 - Choose my native language (Priority: P2)

In Settings the owner sees "I'm learning: Chinese (Simplified)" and "My language: English". They
tap "My language", pick another language from the list (for example French), download that
language pack if prompted, and from then on screenshot translations appear in that language.

**Why this priority**: Makes the app usable for learners whose native language isn't English and
is the visible half of the language layer.

**Independent Test**: Change the native language to French, download the pack when prompted,
translate a Chinese screenshot, and confirm passages appear in French; change back to English and
confirm English returns without a new download.

**Acceptance Scenarios**:

1. **Given** Settings, **When** the owner opens "My language", **Then** the list shows each
   language on-device translation supports from the learning language, by its name, excluding the
   learning language itself, with the current choice marked.
2. **Given** the owner picks a language whose translation pack isn't downloaded, **When** the
   choice is saved, **Then** the app offers the system download for that pair; until it finishes,
   the translated view shows the original text with a "download in Settings" notice (as 001 does
   today).
3. **Given** the native language changed, **When** the next screenshot is translated, **Then** it
   uses the new language; entries already in To Learn are unchanged.
3a. **Given** a To Learn list for Chinese → English, **When** the owner switches the native
   language to French, **Then** To Learn shows the Chinese → French list (empty at first) and new
   words go there; **When** they switch back to English, **Then** the Chinese → English list
   returns exactly as it was.
3b. **Given** the owner opens "My language", **When** the options are shown, **Then** the screen
   says that each language has its own To Learn list and that switching keeps the current one.
4. **Given** any native language, **When** a word sheet or entry is shown, **Then** dictionary
   definitions appear in the dictionary's language (English for CC-CEDICT), labelled as such when
   the native language isn't English.

---

### User Story 3 - See which language I'm learning (Priority: P3)

In Settings the owner sees "I'm learning" with Simplified Chinese selected and a note that more
languages are coming. Text that today says "Chinese" or "English" names the chosen languages
instead (for example "No Chinese text found", "Show English", "Download Chinese → English").

**Why this priority**: The learning choice has a single option today; its value is structural
(future languages), so its visible part is small.

**Independent Test**: Open Settings and confirm the learning language row shows Chinese
(Simplified) as the only option; set native language to French and confirm the translated view's
toggle reads "Show French" and setup reads "Download Chinese (Simplified) → French".

**Acceptance Scenarios**:

1. **Given** Settings, **When** the owner opens "I'm learning", **Then** exactly one language,
   Chinese (Simplified), is listed and selected.
2. **Given** any language pair, **When** the translated view, setup and empty states are shown,
   **Then** they name the chosen learning and native languages rather than fixed words.

---

### Edge Cases

- **Native language pack removed** in iOS Settings after being chosen: behaves like a missing pack
  (original text + download notice), never crashes.
- **Native language no longer supported** by translation (e.g., after an OS change): the app falls
  back to English and tells the owner once.
- **Chosen native language equals the learning language**: impossible; it is excluded from the
  list.
- **Screens mixing the native language and the learning language** (e.g., an English app with a
  Chinese comment): only learning-language text is offered as words; recognition of native-language
  text must not break recognition of the learning language.
- **Phone language set to the learning language**: default native language is English (User
  Story 1, scenario 3); the owner can still change it.
- **A future second learning language**: words from different learning languages that are spelled
  identically are separate entries (enabled by the language key on saved words).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST store a learning language and a native language as app settings,
  independent of the phone's system language.
- **FR-002**: On first launch after this update, the learning language MUST default to Simplified
  Chinese and the native language to English.
- **FR-003**: Users MUST be able to choose the native language from the languages on-device
  translation supports from the current learning language, excluding the learning language.
- **FR-004**: Users MUST be able to see and choose the learning language from the supported
  learning languages; this feature supports exactly one, Simplified Chinese.
- **FR-005**: Text recognition, translation, word splitting, dictionary lookup, reading search and
  "is this a learnable word" decisions MUST be taken from the current learning language rather
  than fixed to Chinese, so that adding a language requires adding one language implementation
  and its data, not changing the capture pipeline or screens.
- **FR-006**: Screenshot translations MUST be produced in the current native language.
- **FR-007**: Changing the native language MUST take effect for the next translation without
  restarting the app and MUST NOT change or convert saved entries.
- **FR-007a**: Each (learning language, native language) pair MUST have its own To Learn list.
  To Learn, search, collection and de-duplication MUST use only the current pair's list; other
  pairs' lists MUST be kept unchanged and MUST return when their pair is chosen again.
- **FR-008**: When the translation pack for the current pair is missing, the system MUST offer the
  system download from Settings and setup, naming both languages.
- **FR-009**: User-visible text that names a language MUST use the current languages' names.
- **FR-010**: The app's own interface MUST remain in English regardless of the phone's system
  language (interface localization is out of scope).
- **FR-011**: Every saved word MUST record the learning language and native language it belongs
  to, and a word MUST be unique per (learning language, native language) pair. (Delivered by
  003-auto-collect's schema; this feature passes the pair when saving and querying.)
- **FR-012**: All processing MUST stay on-device (constitution principle I); choosing a language
  may trigger only the system's own language-pack download.

### Key Entities

- **Learning language**: a language the app can teach. Carries its identifier, display name, how
  its text is recognized, how its text splits into words, its dictionary and reading search, and
  what counts as a learnable word. One exists: Simplified Chinese.
- **Language pair (setting)**: the chosen learning language plus the chosen native language.
- **To Learn entry** (from 003): gains the learning language and native language (the pair, i.e.
  the list) it belongs to. Words saved before this feature belong to Chinese (Simplified) →
  English.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: With the phone set to Chinese and native language English, the 001 reference set of
  screenshots produces the same passages, translations language and word splits as with the phone
  set to English.
- **SC-002**: Switching the native language between two installed languages takes at most 3 taps
  from Settings and the next translation uses the new language.
- **SC-003**: No source file outside the Simplified Chinese language implementation refers to
  Chinese-specific behaviour (Han characters, pinyin, CC-CEDICT, `zh-Hans`), verified by search.
- **SC-004**: All existing LiteracyKit tests pass unchanged in meaning, plus tests proving the
  pipeline works with a stand-in second learning language.
- **SC-005**: The owner uses the app for one week with the phone set to Chinese without a
  language-related problem.

## Assumptions

- Definitions stay in English: CC-CEDICT has no other gloss language. Other-language dictionaries
  are future work.
- The app interface is not localized; only language names in text change.
- Settings are stored in the app container now and move to the App Group with the rest of the
  data when the paid membership is active.
- Depends on 003-auto-collect for the language key on saved entries; this feature is rebased onto
  003 before merging. Until then it saves with the learning language only where 003's API allows.
- Contracts 003-auto-collect relies on (from literacy-4e, 2026-09-28), which 005 must keep or
  coordinate: `Segmenter` stays `Sendable` and keeps `words(in:)`, `merge(_:at:)`,
  `split(_:at:)`, `tokens(_:)`; `WordToken.text` / `readings` unchanged; 003's "all Han + has
  readings" collect check is the spot 005 generalizes to the learning language's learnable-word
  rule; `Passage.id` stays a fresh UUID per capture, stable across translation updates; the first
  `.ready` from `CapturePipeline.updates` still arrives before any translation.
- Vision may not recognize every native language; native-language recognition is included only
  where supported and exists solely so mixed screens are grouped correctly.
