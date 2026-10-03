# Spec 004: Keyboard Translate & Capture

**Status**: Approved.
**Depends on**: 001-screenshot-translate-and-capture (collection rules), 005-language-selection
(language pair).

A capture channel for writing: a basic keyboard in the native language that suggests, for what the
user is typing, its translation into the learning language first and then learning-language words
with a matching meaning, each with its reading aid (pinyin), and inserts the tapped one into
whatever the user is typing. The words in every inserted suggestion are
collected into To Learn. Typing the learning language directly is left to the system keyboard for
that language.

The **native language** and **learning language** are the pair chosen in settings. Examples use
Chinese, its reading aid (pinyin) and English. **Sharing permission** is whatever the platform
requires before a keyboard may write to storage shared with its app.

**Decisions** (owner): suggestions only (no typing in the learning language); a typed word, few
words or sentence all work the same way; suggestions are Apple's on-device translation first, then up to five
dictionary matches; automatic collection; space extends the composition and return inserts it.

## User Stories

- **US1 (P1) Type in my native language, insert the learning language** ("train station" or "where
  is the station?" → tap a suggestion): FR-001–FR-010, FR-027, FR-028.
- **US2 (P2) The words I insert are collected into To Learn**: FR-015–FR-022.
- **US4 (P4) Keyboard setup**: FR-026.

## Edge Cases

- Secure fields and apps that block custom keyboards → the system keyboard is used.
- Composition abandoned → uncommitted text discarded; words already inserted stay collected.
- Numbers and symbols come from pages (numbers, then the `#+=` symbols page); with text in the bar they join it, like space, and with the bar empty they are inserted directly. Nothing is inserted until return or a suggestion is tapped.
- App and keyboard save at once → both succeed; the word is stored once.
- Translation data for the pair not installed, or translation fails → the bar says so, dictionary
  matches are still suggested, and the typed text can still be inserted.
- Inflected queries ("eating") match the base word where the dictionary lists it (SC-002).

## Requirements

**Basics**

- **FR-001**: A custom keyboard usable wherever the system allows third-party keyboards.
- **FR-003**: QWERTY letters, shift, delete (repeats on hold), space, return, numbers/symbols,
  next-keyboard key. As on the system keyboard, the numbers page (`123`) has a `#+=` key at the left
  of its bottom letter row that opens a second symbols page (`[ ] { } # % ^ * + = _ \ | ~ < > € £ ¥ •`,
  then `. , ? ! '`), whose matching key is `123` and goes back to the numbers page; `ABC` returns to
  the letters from the numbers page.
- **FR-004**: Typed letters stay in a composition bar until a suggestion or the text is inserted.
- **FR-005**: Uses the current native and learning language; follows a change the next time the
  keyboard appears.
- **FR-027**: Each key tap gives tactile feedback, and the keyboard click sound where the system's
  keyboard clicks are on; a setting in the app turns the tactile feedback off.

- **FR-028**: The keyboard looks like the system keyboard: the same key shapes, spacing, colours in
  light and dark appearance, a preview bubble above a pressed letter, and a bar above the keys where
  the typed text and the suggestions sit side by side, divided by thin lines.
- **FR-029**: The bar shows the suggestions that fit and never scrolls sideways. While there are
  suggestions, an arrow at its far right opens a list of all of them in place of the keys, without making
  the keyboard taller; the arrow then points back up and closes it. Tapping a suggestion in the
  list inserts it and closes the list, long-press shows its definitions as in FR-008, and the list also
  closes when the bar is empty.

**Suggestions**

- **FR-006**: Suggestions come once typing has paused for 1 s, with a loading indicator from the
  first keystroke until they arrive: the translation of the typed text first, then up to five
  learning-language words whose definitions match (none for a text longer than four words), each
  with its reading aid and, for a word, its short definition.
- **FR-007**: Dictionary matches rank whole-definition matches first, then common before rare.
- **FR-008**: Long-press on a suggestion that is one dictionary word shows all its definitions
  without inserting.
- **FR-009**: Space, numbers and symbols add to the composition, so phrases and sentences can be typed; return
  inserts the typed text; tapping a suggestion inserts it and clears the bar.
- **FR-010**: Dictionary matches search the dictionary's definition language (English today),
  whatever the native language.

**Collecting**

- **FR-015**: An inserted suggestion is split into dictionary words by the usual word splitting
  (001-screenshot-translate-and-capture), and each word is collected into the current pair's list.
- **FR-016**: Each insertion records one example shared by its words: the inserted text, its
  reading aid, the typed native-language text, origin "keyboard", date; no image.
- **FR-017**: A suggestion that is a word already in the list shows its familiarity; newly
  collected words are marked briefly without interrupting typing.
- **FR-018**: Without sharing permission, or when a word can't be saved: suggest and insert, don't
  collect, say so once per session. Nothing is queued for later.
- **FR-019**: The keyboard never changes familiarity.
- **FR-020**: The list lives where app and keyboard can both read and write it; existing words are
  kept when it moves.

**App**

- **FR-021**: Keyboard examples show the inserted text, reading aid, typed text, keyboard marker and
  date, and look right without an image.
- **FR-022**: Keyboard words behave like screenshot words in list, search, sort and filters; their
  sightings count toward "Most seen".

**Privacy**

- **FR-023**: Makes no network requests; translation, lookup and word splitting run on the phone.
- **FR-024**: Store nothing typed beyond FR-016; never read the host field's text.

**Setup**

- **FR-026**: Setup has a keyboard step: how to enable it, why sharing permission is asked, that
  nothing typed leaves the phone, and a link to system settings; it shows complete where the
  system lets the app tell, and stays reachable after setup.

## Success Criteria

- **SC-001**: Typing a word or phrase and inserting a suggestion takes < 10 s.
- **SC-002**: For 100 common English words/phrases, the expected word is in the top 5 dictionary
  matches for ≥ 90%.
- **SC-004**: Typing a 10-word sentence never drops or delays a key tap.
- **SC-005**: The keyboard appears < 1 s after selection and is never killed by the system in a
  week of daily use.
- **SC-006**: Works in airplane mode; the translation needs the pair's data installed.
- **SC-008**: After the list moves to shared storage, every earlier word and example is present.
- **SC-009**: A week of daily use collects ≥ 20 new words with no blocking failure.
- **SC-010**: A translation appears < 2 s after typing pauses (the 1 s wait included).

## Assumptions

- Other learning languages get the keyboard through the same language layer.
- Translation uses the same on-device translation and installed translation data as
  001-screenshot-translate-and-capture. CC-CEDICT (English) supplies meaning lookup, readings and
  word splitting; word frequency comes from a source whose licence allows commercial release,
  recorded in `docs/LICENSES.md`.
- Out of scope: fuzzy matching,
  autocorrect/prediction, learning from typing history, handwriting, voice, swipe, Traditional
  characters, tablet layouts.

## Platform Notes (iOS)

- Keyboard extension, iOS 26+. Sharing permission is **Full Access**; the next-keyboard key is the
  globe key. Tactile feedback is a haptic and needs Full Access; the click sound follows the
  system's Keyboard Clicks setting.
- Shared storage is an App Group (paid Developer Program team, `project.yml`); the list must live
  there for the extension to reach it.
