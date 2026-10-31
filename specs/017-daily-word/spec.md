# Spec 017: Word of the Hour (Lock Screen and Home Screen)

**Status**: Approved · Not met (0 of 1 stories met)
**Depends on**: language selection (the language pair), word levels (the order words come in), word practice (the
bundled example sentences and the good-example rule).

Every waking hour the app picks one new word the user has not met and shows it on the lock screen
and the home screen. Practice uses the user's own words; the word of the hour adds something new,
so a glance at the phone teaches a word they would not otherwise meet.

**Decisions** (owner):
- The word of the hour is chosen automatically and is never a word already in the To Learn list.
- A new word comes every hour during waking hours, easiest level first, like new words in practice.
- A next control on the home-screen widget moves on to a new word at once.
- The example sentence comes from the bundled sentences read cards fall back on; there is no second dataset.
- Every word of the hour that is shown goes into the To Learn list.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: See a new word every hour at a glance (P1) · Not met

- During waking hours (8:00 to 22:00 by default, set in settings) a new word is chosen per language
  pair on each hour, while a word widget is placed: the word of the lowest level, most common first
  within it, that is neither in the To Learn list nor shown before when it is chosen; words beyond the level list come after the highest level. Outside
  waking hours the last word stays.
- Each word shown is collected into the To Learn list with one word-of-the-hour sighting holding its
  example sentence, so it enters practice like any new word. It is collected the next time the app or
  a widget runs, and always before the list or practice opens; a collected word the user deletes is not
  collected again.
- A lock-screen widget and a home-screen widget each show the word, its reading aid and its main
  meaning; at the largest text sizes the lock-screen widget uses two lines: the word and its reading
  aid, then the meaning. The home-screen widget also shows one good example sentence holding it, or
  none when the bundled sentences have none.
- The home-screen widget has a next control that shows the next word in its place at once; that word
  is shown and collected, and the hour's schedule carries on from it.
- Tapping the word on a widget opens it in the app: readings, definitions, example, a speak control, and
  its character breakdown once that exists.
- Targets:
  - The widgets show the new word within 5 minutes of the hour; the next control shows its word within
    1 s (unmeasured until the phone); choosing a word takes < 50 ms on a 5,000-word list.
  - Over a simulated year of waking hours and next taps, no word repeats or was already in the list
    (yes/no); every word shown is in the list before the list opens (yes/no).
  - Getting the next word takes 1 tap.

## Edge Cases

- Language pair changed → the next hour's word is chosen for the new pair.
- A word of the hour met later in a capture → the capture adds a sighting to its entry, like any word.

## Assumptions

- Levels and commonness come from the dictionary; example sentences are the bundled ones, not generated.
- Nothing is sent.

## Platform Notes (iOS)

- Lock-screen (rectangular accessory) and home-screen widgets (WidgetKit) read the list through the App
  Group. The next control is an interactive widget button (App Intents); lock-screen buttons only act
  after unlocking, so it is on the home-screen widget. WidgetKit runs no code when a timeline entry
  becomes current, so shown words are collected when the app, a widget timeline or the next control runs.
