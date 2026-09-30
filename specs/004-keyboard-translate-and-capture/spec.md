# Spec 004: Keyboard Translate & Capture

**Status**: Draft.
**Depends on**: 001-screenshot-translate-and-capture (collection rules), 005-language-selection
(language pair).

A capture channel for writing: a keyboard that finds a word in the learning language from its
meaning in the native language, or from its reading aid, and inserts it into whatever the user is
typing. Reading mode is ordinary typing in the learning language, so it collects nothing; every
word inserted from its native-language meaning is collected into To Learn. Words only; no sentence
translation.

The **native language** and **learning language** are the pair chosen in settings. Examples use
Chinese, its reading aid (pinyin) and English. **Sharing permission** is whatever the platform
requires before a keyboard may write to storage shared with its app.

**Decisions** (owner): two modes, lookup and reading; words only; only lookup-mode words are
collected, automatically; space extends the composition and return inserts it.

## User Stories

- **US1 (P1) Type in my native language, insert the learning-language word** ("train station" →
  tap 火车站): FR-001–FR-010.
- **US2 (P2) Words inserted by meaning are collected into To Learn**: FR-015–FR-022.
- **US3 (P3) Reading mode: type "pengyou", pick 朋友, with each candidate's definition shown**:
  FR-011–FR-014.
- **US4 (P4) Keyboard setup**: FR-026.

## Edge Cases

- Secure fields and apps that block custom keyboards → the system keyboard is used.
- Composition abandoned → uncommitted text discarded; words already inserted stay collected.
- Input > 40 characters is looked up as typed. No fuzzy matching.
- Inflected queries ("eating") match the base word where the dictionary lists it (SC-002).
- Numbers and symbols come from a layer that inserts them directly.
- App and keyboard save at once → both succeed; the word is stored once.
- Learning language with no reading aid → no reading mode.

## Requirements

**Basics**

- **FR-001**: A custom keyboard usable wherever the system allows third-party keyboards.
- **FR-002**: Lookup mode and, where the learning language has a reading aid, reading mode; one tap
  to switch; reopens in the last mode.
- **FR-003**: QWERTY letters, shift, delete (repeats on hold), space, return, numbers/symbols,
  next-keyboard key.
- **FR-004**: Typed letters stay in a composition bar until a candidate or the text is inserted.
- **FR-005**: Uses the current native and learning language; follows a change the next time the
  keyboard appears.

**Lookup mode**

- **FR-006**: Show learning-language words whose definitions match, each with reading and short
  definition; with no match the bar says "No match" and the text can still be inserted.
- **FR-007**: Rank whole-phrase or whole-definition matches first, then common before rare.
- **FR-008**: Long-press shows all definitions without inserting.
- **FR-009**: Space adds a space to the composition, so multi-word meanings can be typed; return
  inserts the typed text; tapping a candidate inserts it and clears the bar.
- **FR-010**: Search the dictionary's definition language; label the mode with it when it differs
  from the native language ("English → Chinese").

**Reading mode**

- **FR-011**: A toneless reading → candidates with tone-marked reading and short definition, common
  first.
- **FR-012**: A candidate covering part of the input is inserted; the rest gets candidates.
- **FR-013**: Space inserts the first candidate; return inserts the letters.
- **FR-014**: Punctuation is the learning language's (，。？！).

**Collecting**

- **FR-015**: Every candidate inserted in lookup mode, and only the candidate (not the words inside
  it), is collected into the current pair's list. Nothing typed in reading mode is collected.
- **FR-016**: Each collected word records one example: the word, its reading, the typed meaning,
  origin "keyboard", date; no image.
- **FR-017**: Lookup candidates show familiarity; a new word is marked briefly without interrupting
  typing.
- **FR-018**: Without sharing permission, or when a word can't be saved: look up and insert, don't
  collect, say so once per session. Nothing is queued for later.
- **FR-019**: The keyboard never changes familiarity.
- **FR-020**: The list lives where app and keyboard can both read and write it; existing words are
  kept when it moves.

**App**

- **FR-021**: Keyboard examples show the word, reading, typed meaning, keyboard marker and date, and
  look right without an image.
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
- **SC-003**: For 100 common words as toneless pinyin, the intended word is in the top 5 for ≥ 95%.
- **SC-004**: Candidates update < 0.2 s after each keystroke.
- **SC-005**: The keyboard appears < 1 s after selection and is never killed by the system in a
  week of daily use.
- **SC-006**: Works in airplane mode.
- **SC-008**: After the list moves to shared storage, every earlier word and example is present.
- **SC-009**: A week of daily use collects ≥ 20 new words with no blocking failure.

## Assumptions

- Other learning languages get the keyboard through the same language layer.
- CC-CEDICT (English) supplies meaning and reading lookup. Word frequency comes from a source whose
  licence allows commercial release, recorded in `docs/LICENSES.md`.
- When the native language isn't English, lookup still searches English, and the example's meaning
  line is in the language typed.
- Out of scope: sentence translation, fuzzy matching, autocorrect/prediction, learning from typing
  history, handwriting, voice, swipe, Traditional characters, tablet layouts.

## Platform Notes (iOS)

- Keyboard extension, iOS 26+. Sharing permission is **Full Access**; the next-keyboard key is the
  globe key.
- Shared storage is an App Group (paid Developer Program team, `project.yml`); the list must live
  there for the extension to reach it.
