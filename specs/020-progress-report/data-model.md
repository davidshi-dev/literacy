# Data Model 020: Progress Report

## PracticeAnswer.familiarityAfterRaw (new optional field, `SchemaV6`)

The word's familiarity (1-5) right after the answer. Nil on answers from before V6. V6 holds copies of the three V5
models with this field added; V5 stays as shipped.

## WeekSummary (new, in the To Learn store; `SchemaV6`, lightweight migration from V5)

| Field | Meaning |
|---|---|
| `languageRaw`, `nativeRaw` | The list it belongs to. |
| `weekStart` | Monday 00:00 local; unique together with the pair. |
| `levelCounts` | Words at familiarity 1–5 at the end of the week. |
| `wordsMet`, `newWords`, `wordsPractised`, `answers`, `answersRight` | The week's numbers. |
| `coverage` | No longer written or read (reading coverage was dropped, 2026-12-05). Kept so the store needs no migration. |

Written once when a week has ended; never updated.
