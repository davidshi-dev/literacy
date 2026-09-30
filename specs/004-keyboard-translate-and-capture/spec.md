# Spec 004: Keyboard Translate & Capture

**Status**: Approved.
**Depends on**: 001-screenshot-translate-and-capture (collection rules), 005-language-selection
(language pair).

A capture channel for writing: a basic keyboard in the native language that suggests the
learning-language words, or the translation of a phrase or sentence, for what the user is typing,
each with its reading aid (pinyin), and inserts the chosen suggestion into whatever the user is
typing. The words in every inserted suggestion are collected into To Learn. Typing the learning
language directly is left to the system keyboard for that language.

The **native language** and **learning language** are the pair chosen in settings. Examples use
Chinese, its reading aid (pinyin) and English. **Sharing permission** is whatever the platform
requires before a keyboard may write to storage shared with its app.

**Decisions** (owner): suggestions only (no typing in the learning language); a typed word, few
words or sentence all work the same way; automatic collection; space extends the composition and
return inserts it.

## User Stories

- **US1 (P1) Type in my native language, insert the learning language** ("train station" → tap
  火车站; "where is the station?" → tap the translation): FR-001–FR-010, FR-027.
- **US2 (P2) The words I insert are collected into To Learn**: FR-015–FR-022.
- **US4 (P4) Keyboard setup**: FR-026.

## Edge Cases

- Secure fields and apps that block custom keyboards → the system keyboard is used.
- Composition abandoned → uncommitted text discarded; words already inserted stay collected.
- Inflected queries ("eating") match the base word where the dictionary lists it (SC-002).
- Numbers and symbols come from a layer that inserts them directly.
- App and keyboard save at once → both succeed; the word is stored once.
- Translation data for the pair not installed → word suggestions only, and the bar says so.

## Requirements

**Basics**

- **FR-001**: A custom keyboard usable wherever the system allows third-party keyboards.
- **FR-003**: QWERTY letters, shift, delete (repeats on hold), space, return, numbers/symbols,
  next-keyboard key.
- **FR-004**: Typed letters stay in a composition bar until a suggestion or the text is inserted.
- **FR-005**: Uses the current native and learning language; follows a change the next time the
  keyboard appears.

- **FR-027**: Each key tap gives tactile feedback, and the keyboard click sound where the system's
  keyboard clicks are on; a setting in the app turns the tactile feedback off.

**Suggestions**

- **FR-006**: Show suggestions for the typed text, each with its reading aid: its translation first,
  requested once typing has paused for 1 s and shown with a loading indicator meanwhile, then learning-language words whose
  definitions match (with a short definition; none for a text longer than four words). With no suggestion the bar
  says "No match" and the text can still be inserted.
- **FR-007**: Rank whole-phrase or whole-definition matches first, then common before rare.
- **FR-008**: Long-press on a word suggestion shows all its definitions without inserting.
- **FR-009**: Space adds a space to the composition, so multi-word meanings can be typed; return
  inserts the typed text; tapping a suggestion inserts it and clears the bar.
- **FR-010**: Search the dictionary's definition language; label the suggestions with it when it
  differs from the native language ("English → Chinese").

**Collecting**

- **FR-015**: An inserted suggestion is split into dictionary words by the usual word splitting
  (001-screenshot-translate-and-capture), and each word is collected into the current pair's list.
- **FR-016**: Each insertion records one example shared by its words: the inserted text, its
  reading aid, the typed native-language text, origin "keyboard", date; no image.
- **FR-017**: Word suggestions show familiarity; newly collected words are marked briefly without
  interrupting typing.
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

- **FR-023**: Works offline from the bundled dictionary and makes no network requests.
- **FR-024**: Store nothing typed beyond FR-016; never read the host field's text.

**Setup**

- **FR-026**: Setup has a keyboard step: how to enable it, why sharing permission is asked, that
  nothing typed leaves the phone, and a link to system settings; it shows complete where the
  system lets the app tell, and stays reachable after setup.

## Success Criteria

- **SC-001**: Finding and inserting a known word by meaning takes < 10 s.
- **SC-002**: For 100 common English words/phrases, the expected word is in the top 5 for ≥ 90%.
- **SC-004**: Word suggestions update < 0.2 s after each keystroke, and typing a 10-word sentence never drops or delays a key tap.
- **SC-005**: The keyboard appears < 1 s after selection and is never killed by the system in a
  week of daily use.
- **SC-006**: Works in airplane mode.
- **SC-010**: A translation appears < 2 s after typing pauses (the 1 s wait included).
- **SC-008**: After the list moves to shared storage, every earlier word and example is present.
- **SC-009**: A week of daily use collects ≥ 20 new words with no blocking failure.

## Assumptions

- Other learning languages get the keyboard through the same language layer.
- CC-CEDICT (English) supplies meaning and reading-aid lookup. Word frequency comes from a source
  whose licence allows commercial release, recorded in `docs/LICENSES.md`.
- Translating a phrase or sentence uses the same on-device translation and installed translation
  data as 001-screenshot-translate-and-capture.
- When the native language isn't English, lookup still searches English, and the example's meaning
  line is in the language typed.
- Out of scope: fuzzy matching, autocorrect/prediction, learning from typing
  history, handwriting, voice, swipe, Traditional characters, tablet layouts.

## Platform Notes (iOS)

- Keyboard extension, iOS 26+. Sharing permission is **Full Access**; the next-keyboard key is the
  globe key. Tactile feedback is a haptic and needs Full Access; the click sound follows the
  system's Keyboard Clicks setting.
- Shared storage is an App Group (paid Developer Program team, `project.yml`); the list must live
  there for the extension to reach it.
