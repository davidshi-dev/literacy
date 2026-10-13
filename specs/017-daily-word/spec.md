# Spec 017: Daily Word (Lock Screen and Home Screen)

**Status**: Draft idea, not clarified or approved. **Depends on**: language selection (the language
pair).

Each day the app picks one new word the user has not met and shows it on the lock screen and the
home screen. Practice uses the user's own words; the daily word adds something new, so a glance at
the phone teaches a word they would not otherwise meet.

**Decisions** (owner):
- The daily word is chosen automatically and is never a word already in the To Learn list.

## User Stories

- **US1 (P1) See a new word each day at a glance**: FR-001–FR-005.
- **US2 (P2) Keep a daily word I want to learn**: FR-006, FR-007.

## Edge Cases

- Language pair changed → the next day's word is chosen for the new pair.
- A daily word met later in a capture → it is collected like any word.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | One daily word is chosen per day per language pair, at local midnight. |
| FR-002 | It is the most common dictionary word that is neither in the To Learn list nor an earlier daily word. |
| FR-003 | A lock-screen widget shows the word and its reading aid; a home-screen widget also shows its main meaning and one example sentence. |
| FR-004 | The home-screen meaning can be set to stay hidden until tapped. |
| FR-005 | Tapping a widget opens the word in the app: readings, definitions, example, a speak control, and its character breakdown once that exists. |
| FR-006 | The word's screen offers "Add to To Learn", which adds it with a daily-word sighting holding the example sentence. |
| FR-007 | Past daily words are listed in the app, newest first. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | The widgets show the new word within 5 minutes after midnight; choosing it takes < 50 ms on a 5,000-word list. |
| SC-002 | Over 365 simulated days, no daily word repeats or was already in the list (yes/no). |
| SC-003 | Adding a daily word takes 2 taps from the widget. |

## Assumptions

- Commonness comes from the dictionary's word frequencies; example sentences come from a bundled
  dataset, licensed in `docs/LICENSES.md`, not generated.
- "Add to To Learn" is a new way into the list; the constitution's collection rule must name it
  before approval.
- Nothing is sent.

## Platform Notes (iOS)

- Lock-screen and home-screen widgets (WidgetKit) read the list through the App Group.
