# Spec 004: Keyboard Translate & Capture

**Status**: Draft (not planned; needs owner approval). **Depends on**: 001 (collection rules, FR-021–FR-040), 005
(language pair). Blocked until the shared-storage requirement (FR-020) can be met on the platform.

A second capture channel (constitution III, V): a keyboard that finds a word in the language being
learned from its meaning in the user's language, or from its reading, and inserts it into whatever
the user is typing. Every inserted word is collected into To Learn like a screenshot word (001).
Words only; no sentence translation.

Terms: "learning language" and "my language" are the pair chosen in the app (005). Examples use
Chinese, its pinyin reading and English. **Sharing permission** is whatever the platform requires
before a keyboard may write to storage shared with its app.

**Decisions** (owner, 2026-09-28): two modes, lookup and reading; words only; automatic
collection as in 001.

## User Stories

### US1 - Type in my language, insert the learning-language word (P1)

Typing "train station" and tapping 火车站 inserts it. This is why the keyboard exists.

1. **When** the user types, **Then** the text shows in a composition bar and candidates whose
   definitions match appear (word, reading, short definition).
2. **When** a candidate is tapped, **Then** it is inserted and the bar and candidates clear.
3. **Given** "train station", **Then** whole-phrase matches rank above single-word matches.
4. **When** a candidate is long-pressed, **Then** its full definitions show, without inserting.
5. **When** space or return is pressed with no candidate chosen, **Then** the typed text is
   inserted as is.
6. **Given** no match, **Then** the bar says "No match"; the text can still be inserted.
7. **Given** no network, **Then** everything works.
8. **Given** my language differs from the dictionary's (e.g. French vs an English dictionary),
   **Then** the mode is labelled "English → Chinese" and matches English.

### US2 - Inserted words are collected into To Learn (P2)

Every inserted word, in either mode, is collected into the current pair's list as in 001. The
sighting is the phrase inserted, its reading, and (lookup mode) what was typed as its meaning.

1. **Given** sharing permission, **When** a candidate is inserted, **Then** a new word becomes an
   entry (familiarity 1, one keyboard sighting); a known word gains a sighting.
2. **Given** three words chosen in one composition, **Then** one example (the phrase and its
   reading) is shared by all three.
3. **Then** candidates already in the list show their familiarity.
4. **When** a new word is collected, **Then** the keyboard briefly shows "New word".
5. **Given** no sharing permission, **Then** words are inserted but not collected, and the
   keyboard says so once per session.
6. **When** an entry is opened in the app, **Then** keyboard examples show phrase, reading, typed
   meaning, a keyboard marker and date, no image.
7. **Given** the pair changes in the app, **Then** the next word goes to the new pair's list.

### US3 - Reading mode: type the reading (P3)

For Chinese: the user types "pengyou" (no tones) and picks 朋友; unlike the system pinyin keyboard,
each candidate shows its definition. This lets the literacy keyboard replace the system one.

1. **When** a toneless reading is typed, **Then** candidates show the word, its tone-marked reading
   and a short definition, common words first.
2. **When** a candidate covers only the start of the input, **Then** it is inserted and the rest
   gets new candidates.
3. **Then** space inserts the first candidate; return inserts the letters.
4. **Then** typed punctuation becomes the learning language's (，。？！).
5. **Then** inserted words are collected as in US2, with no meaning line.

### US4 - Keyboard setup (P4)

1. **Then** setup has a keyboard step explaining how to enable it, why sharing permission is asked,
   that nothing typed leaves the phone, and a link to the system settings.
2. **Then** the step shows complete where the system lets the app tell.
3. **Then** it stays reachable after setup.

### Edge Cases

- Secure fields and apps that block custom keyboards → the system keyboard is used.
- A key switches to the next keyboard.
- Composition abandoned → uncommitted text discarded; words already inserted still collected.
- Input > 40 characters → looked up as typed.
- Typos → no fuzzy matching; "No match".
- Inflected queries ("eating") → match the base word where the dictionary lists it (SC-002).
- Numbers/symbols → a layer inserts them directly.
- App and keyboard save at once → both succeed; the word is stored once.
- Learning language with no reading system → no reading mode.

## Requirements

**Basics**

- **FR-001**: A custom keyboard usable wherever the system allows third-party keyboards.
- **FR-002**: Lookup mode and, where the language has a reading system, reading mode; one tap to
  switch; reopens in the last mode.
- **FR-003**: QWERTY letters, shift, delete (repeats on hold), space, return, numbers/symbols,
  next-keyboard key.
- **FR-004**: Typed letters stay in the composition bar until a candidate or the text is committed.
- **FR-005**: Uses the app's language pair; follows a change the next time it appears.

**Lookup mode**

- **FR-006**: Show learning-language words whose definitions match, with reading and short
  definition.
- **FR-007**: Rank whole-phrase/whole-definition matches first, then common before rare.
- **FR-008**: Long-press shows all definitions without inserting.
- **FR-009**: Space/return with no candidate inserts the typed text.
- **FR-010**: Search the dictionary's definition language; label the mode with it when it differs
  from my language.

**Reading mode**

- **FR-011**: Toneless reading → candidates with tone-marked reading and short definition, common
  first.
- **FR-012**: A candidate covering part of the input is inserted; the rest gets candidates.
- **FR-013**: Space inserts the first candidate; return inserts the letters.
- **FR-014**: Punctuation is the learning language's.

**Collecting** (001, 005)

- **FR-015**: Every learnable inserted word is collected into the current pair's list (new →
  familiarity 1, status "new"; known → new sighting, familiarity kept).
- **FR-016**: Each composition that inserts a word records one example shared by its words:
  phrase, reading, typed meaning (lookup only), origin "keyboard", date; no image.
- **FR-017**: Candidates in the list show familiarity; a new word is marked briefly without
  interrupting typing.
- **FR-018**: Without sharing permission: look up and insert, don't collect, say so once per
  session.
- **FR-019**: The keyboard never changes familiarity.
- **FR-020**: The list lives where app and keyboard can both read and write it; existing words
  are kept when it moves.

**App**

- **FR-021**: Keyboard examples show phrase, reading, typed meaning, keyboard marker and date, and
  look right without an image.
- **FR-022**: Keyboard words behave like screenshot words in list, search, sort and filters; their
  sightings count toward "Most seen".

**Privacy**

- **FR-023**: No network.
- **FR-024**: Store nothing typed beyond FR-016; never read the host field's text.
- **FR-025**: Lookup works offline from the bundled dictionary.

**Setup**

- **FR-026**: Setup has a keyboard step: enabling, why sharing permission, privacy statement,
  link to system settings.

### Key Entities

- **Sighting** (001): for the keyboard, one composition's phrase, reading, typed meaning?, origin
  "keyboard", date; no image.
- **Candidate** (transient): word, reading, short definition, familiarity if collected.
- **Keyboard mode** (preference): lookup or reading.

## Success Criteria

- **SC-001**: Finding and inserting a known word by meaning takes < 10 s.
- **SC-002**: For 100 common English words/phrases, the expected word is in the top 5 for ≥ 90%.
- **SC-003**: For 100 common words as toneless pinyin, the intended word is in the top 5 for ≥ 95%.
- **SC-004**: Candidates update < 0.2 s after each keystroke.
- **SC-005**: The keyboard appears < 1 s after selection and is never killed by the system in a
  week of daily use.
- **SC-006**: Works in airplane mode; makes no network requests.
- **SC-007**: App storage holds no typed text beyond FR-016 examples.
- **SC-008**: After the list moves to shared storage, every earlier word and example is present.
- **SC-009**: A week of daily use collects ≥ 20 new words with no blocking failure.

## Assumptions

- Other learning languages get the keyboard through the same language layer (005).
- CC-CEDICT (English) supplies meaning and pinyin lookup. Word frequency comes from a source whose
  licence allows commercial release, recorded in `docs/LICENSES.md`.
- When my language isn't English, lookup still searches English, and the example's meaning line
  is in the language typed.
- Out of scope: sentence translation, fuzzy matching, autocorrect/prediction, learning from typing
  history, handwriting, voice, swipe, Traditional characters, tablet layouts.

## Platform Notes (iOS)

- Keyboard extension, iOS 26+. Sharing permission is **Full Access**; the next-keyboard key is
  the globe key.
- Shared storage is an App Group, which needs the paid Apple Developer membership (see
  `project.yml`). Without it the list sits in the app's own container, out of the extension's
  reach.
