# Spec 017: Word of the Hour (Lock Screen and Home Screen)

**Status**: Approved · Met (1 of 1 stories met)
**Depends on**: language selection (the language pair), word levels (the order words come in), word practice (the
bundled example sentences and the good-example rule).

Each month the app releases a set of new words the user has not met and shows one of them every waking
hour on the lock screen and the home screen, shuffled, so each comes back a few times in the month. Practice uses the user's own words; the word of the hour adds something new,
so a glance at the phone teaches a word they would not otherwise meet.

**Decisions** (owner):
- Each month brings a new set of words not yet in the To Learn list, easiest level first like new words
  in practice; within the month they repeat in shuffled order, as reinforcement.
- Words per month is 50 to 300 in steps of 50, default 150, so words repeat.
- A next control on the home-screen widget moves on to a new word at once.
- The example sentence comes from the bundled sentences read cards fall back on; there is no second dataset.
- Every word of the hour that is shown goes into the To Learn list.

## User Stories

### Story 1: See a new word every hour at a glance (P1) · Met

- On the 1st of each month, or when a word widget is first placed, a set of words is made per language
  pair: the words-per-month setting's number (a set made mid-month is cut to the share of the month
  left), lowest level first, most common first within it, none already in the To Learn list; words
  beyond the level list come after the highest level. A changed setting applies from the next month.
- During waking hours (8:00 to 22:00 by default, set in settings), while a word widget is placed, each
  hour shows the next word of the set played as a shuffled deck: every word once before any repeats,
  then shuffled again. Outside waking hours the last word stays.
- A word is collected into the To Learn list the first time it is shown, with one word-of-the-hour
  sighting holding its example sentence, so it enters practice like any new word; later showings add
  nothing. It is collected the next time the app or a widget runs, and always before the list or
  practice opens; a collected word the user deletes leaves the month's set and is not collected again.
- A lock-screen widget and a home-screen widget each show the word, its reading aid and its main
  meaning. On the lock-screen widget the word gets a square as
  tall as the widget, on the left, and is drawn as large as fits in it: one character fills the square,
  two to four characters wrap onto two lines at half its height, and a longer word wraps onto more
  lines at the size that fits. The reading aid and the meaning are in small text in the rest of the
  width, and a meaning too long for the room ends in an ellipsis. The word's size never depends on the text
  size; the small text follows the text size as far as the reading shows in full on one line with a line of
  the meaning under it inside the widget, and stays at the largest size that fits beyond that. The home-screen widget also shows one good example sentence holding
  it, or none when the bundled sentences have none.
- The home-screen widget has a next control that shows the deck's next word in its place at once; that
  word is shown and collected, and the hour's schedule carries on from it.
- Tapping the word on a widget opens it in the app: readings, definitions, example, a speak control, and
  its character breakdown once that exists.
- Targets:
  - The widgets show the new word within 5 minutes of the hour; the next control shows its word within
    1 s (unmeasured until the phone); making the month's set takes < 50 ms on a 5,000-word list.
  - Within a month, no word of the set comes twice before every word of the set has come once
    (yes/no); every word shown is in the list before the list opens (yes/no).
  - Getting the next word takes 1 tap.

**Open** (phone only, advisory): placing the widgets and their fit at 160 x 72, and that nothing but a long meaning is cut
off on the real lock screen at the default and the largest text sizes; the new word within 5 minutes of the
hour and the next control within 1 s; the widget extension's memory (linking LiteracyKit took it from 0.30 to 5.3 MiB on
device). The simulator flows draw the widgets' views in a gallery, not a placed widget.

## Edge Cases

- Language pair changed → the next hour's word comes from that pair's set, made then if it has none.
- Fewer words left to learn than the setting → the set holds what is left.
- A word of the hour met later in a capture → the capture adds a sighting to its entry, like any word.

## Assumptions

- Levels and commonness come from the dictionary; example sentences are the bundled ones, not generated.
- Nothing is sent.

## Platform Notes (iOS)

- Lock-screen (rectangular accessory) and home-screen widgets (WidgetKit) read the list through the App
  Group. The next control is an interactive widget button (App Intents); lock-screen buttons only act
  after unlocking, so it is on the home-screen widget. WidgetKit runs no code when a timeline entry
  becomes current, so shown words are collected when the app, a widget timeline or the next control runs.
