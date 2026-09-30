# Data model 004: Keyboard Translate & Capture

The To Learn schema (`SchemaV2`) does not change. What is new is how a keyboard sighting fills it.

## Keyboard sighting (an `Occasion`)

| Field | Value |
|---|---|
| `origin` | `.keyboard` |
| `text` | the inserted text (a word, phrase or sentence), FR-016 |
| `reading` | `language.sentenceReading` of the inserted text |
| `translation` | the text the user typed in the native language, FR-016 |
| `cropJPEG` | nil |
| `capturedAt` | insertion time |
| `entries` | one per dictionary word in `text` that the language finds learnable, FR-015 |

Unlike a screenshot passage, an occasion whose text is already in the list is still recorded, so a
repeat insertion adds a sighting (`VocabularyStore.collect` skips duplicate text only for
`.screenshot`). Deleting an entry follows the existing orphan rule.

## Dictionary database (`cedict.sqlite`)

- `entries` gains `frequency INTEGER NOT NULL DEFAULT 0`.
- `entries` also gains `sense_count INTEGER NOT NULL DEFAULT 0` (used to rank).
- `sense_fts`: one FTS5 row per lowercase sense, `(sense, entry_id UNINDEXED)`, `tokenize='porter unicode61'`,
  `columnsize=0`. Exact, prefix and stemmed whole-word matches all query it; there is no second copy.
- `meta` records the frequency source and release.

## Shared settings

The group's `UserDefaults` suite (`group.com.davidshi.literacy`) holds `language.learning`,
`language.native` and `language.fellBack`, the keys `LanguageSettingsStore` already uses. On the
first launch with the group, the old values are copied over once.

## Store migration

`StoreMigration.run(legacy:, group:)`: if the group has no store file and the legacy folder has one,
move the store, `-wal`, `-shm` and `.Vocabulary_SUPPORT`; open the result and compare entry and
occasion counts with the legacy store before deleting the legacy files. States: `notNeeded`,
`moved(entries:, occasions:)`, `kept` (counts differ, legacy files left in place).
