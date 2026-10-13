# Data Model 020: Progress Report

## WeekSummary (new, in the To Learn store; lightweight migration)

| Field | Meaning |
|---|---|
| `languageRaw`, `nativeRaw` | The list it belongs to. |
| `weekStart` | Monday 00:00 local; unique with the pair. |
| `levelCounts` | Words at familiarity 1–5 when the week closed. |
| `wordsMet`, `newWords`, `wordsPractised`, `answers`, `answersRight` | The week's numbers. |
| `coverage` | Share of words in the week's passages at familiarity ≥ 3. |
