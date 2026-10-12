# Spec 016: Daily Word (Lock Screen and Home Screen)

**Status**: Draft idea, not clarified or approved.
**Depends on**: 005-language-selection (the language pair).

Each day the app picks one new word the user has not met and shows it on the lock screen and the
home screen. Unlike practice, which uses the user's own words, the daily word adds something new,
so a glance at the phone teaches a word they would not otherwise meet.

**Decisions** (owner):
- The daily word is chosen automatically and is never a word already in the To Learn list.

## User Stories

- **US1 (P1) See a new word each day at a glance**: FR-001–FR-005.
- **US2 (P2) Keep a daily word I want to learn**: FR-006, FR-007.

## Edge Cases

- Every common word already in the list → the next less common word is chosen.
- Language pair changed → the word is chosen for the new pair from the next day.
- A daily word met later in a capture → it is collected like any word; nothing special happens.

## Requirements

- **FR-001**: One daily word is chosen per day per language pair, at local midnight.
- **FR-002**: It is the most common dictionary word not in the To Learn list and not shown as a
  daily word before.
- **FR-003**: A lock-screen widget shows the word and its reading aid; a home-screen widget also
  shows its main meaning and one example sentence.
- **FR-004**: The meaning on the home-screen widget is hidden until tapped, if the user turns that
  on.
- **FR-005**: Tapping the widget opens the word's detail in the app: readings, definitions,
  example, and its character breakdown when 021-character-breakdown exists.
- **FR-006**: The detail offers "Add to To Learn", which adds the word with a "daily word"
  sighting holding the example sentence.
- **FR-007**: Past daily words are listed in the app, newest first.

## Success Criteria

- **SC-001**: The widget shows the new word within 5 minutes after midnight.
- **SC-002**: Over 30 days, no daily word repeats or was already in the list (yes/no).

## Assumptions

- Commonness comes from a word-frequency list bundled with the dictionary (a new dataset, to be
  licensed in `docs/LICENSES.md`); example sentences come from a bundled dataset, not generated.
- "Add to To Learn" is a new way a word enters the list; the constitution's collection rule
  (principle I) must name it before this is approved.
- Nothing is sent.

## Platform Notes (iOS)

- Lock-screen and home-screen widgets (WidgetKit); they read the list through an App Group (paid
  Developer Program).
