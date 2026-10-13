# Spec 017: Daily Word (Lock Screen and Home Screen)

**Status**: Draft idea, not clarified · Not met (0 of 2 stories met)
**Depends on**: language selection (the language pair).

Each day the app picks one new word the user has not met and shows it on the lock screen and the
home screen. Practice uses the user's own words; the daily word adds something new, so a glance at
the phone teaches a word they would not otherwise meet.

**Decisions** (owner):
- The daily word is chosen automatically and is never a word already in the To Learn list.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: See a new word each day at a glance (P1) · Not met

- One daily word is chosen per day per language pair, at local midnight: the most common dictionary
  word that is neither in the To Learn list nor an earlier daily word.
- A lock-screen widget shows the word and its reading aid; a home-screen widget also shows its main
  meaning and one example sentence.
- The home-screen meaning can be set to stay hidden until tapped.
- Tapping a widget opens the word in the app: readings, definitions, example, a speak control, and
  its character breakdown once that exists.
- Targets:
  - The widgets show the new word within 5 minutes after midnight; choosing it takes < 50 ms on a
    5,000-word list.
  - Over 365 simulated days, no daily word repeats or was already in the list (yes/no).

### Story 2: Keep a daily word I want to learn (P2) · Not met

- The word's screen offers "Add to To Learn", which adds it with a daily-word sighting holding the
  example sentence.
- Past daily words are listed in the app, newest first.
- Targets:
  - Adding a daily word takes 2 taps from the widget.

## Edge Cases

- Language pair changed → the next day's word is chosen for the new pair.
- A daily word met later in a capture → it is collected like any word.

## Assumptions

- Commonness comes from the dictionary's word frequencies; example sentences come from a bundled
  dataset, licensed in `docs/LICENSES.md`, not generated.
- "Add to To Learn" is a new way into the list; the constitution's collection rule must name it
  before approval.
- Nothing is sent.

## Platform Notes (iOS)

- Lock-screen and home-screen widgets (WidgetKit) read the list through the App Group.
