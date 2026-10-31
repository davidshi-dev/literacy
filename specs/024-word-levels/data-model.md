# Data Model 024: Word Levels

No change to the To Learn store: no schema version, no migration (research R2). A word's level is looked up
from the dictionary by the entry's dictionary form, so words collected before this feature have levels at once.

## Dictionary file (`cedict.sqlite`, build output)

| Column | Type | Meaning |
|---|---|---|
| `entries.hsk_level` | `INTEGER` | 1-6, or 7 for the 7-9 band; NULL when the word is not on the list. One word in several readings carries the lowest level on every row. |
| `meta.level_source` | text | `hsk30 (ivankra/hsk30)` or `none`, like `frequency_source`. |

An older dictionary file without the column is not supported: the file is a build output replaced with the app.

## In memory

| Type | Meaning |
|---|---|
| `LearningLanguage.levels(of:)` | `[word: level]` for the words that have one; absent means beyond the list. |
| `EntryListItem.level` | `Int?`, read once when the list is built off the main actor (a row decodes nothing). |
