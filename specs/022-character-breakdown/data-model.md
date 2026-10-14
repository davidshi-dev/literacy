# Data Model 022: Character Breakdown

## characters (bundled dictionary table, read-only)

| Column | Meaning |
|---|---|
| `character` | One character. |
| `layout` | left-right, top-bottom, enclosing, single. |
| `parts` | Ordered parts, each with its role (meaning, sound, shape), gloss or reading. |

## CharacterHook (new, in the To Learn store; lightweight migration)

| Field | Meaning |
|---|---|
| `character`, `languageRaw`, `nativeRaw` | Unique together. |
| `text` | The hook. |
| `edited` | The user wrote or changed it; never regenerated. |
