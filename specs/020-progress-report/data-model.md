# Data Model 020: Progress Report

## WeekSummary (new, in the To Learn store; `SchemaV6`, lightweight migration from V5)

| Field | Meaning |
|---|---|
| `languageRaw`, `nativeRaw` | The list it belongs to. |
| `weekStart` | Monday 00:00 local; unique together with the pair. |
| `levelCounts` | Words at familiarity 1–5 at the end of the week. |
| `wordsMet`, `newWords`, `wordsPractised`, `answers`, `answersRight` | The week's numbers. |
| `coverage` | Share of the words in the week's passages at familiarity 3 or higher. |

Written once when a week has ended; never updated.
