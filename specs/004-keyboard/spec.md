# Feature Specification: literacy Keyboard

**Feature Branch**: `004-keyboard`

**Created**: 2026-09-28

**Status**: Draft

**Input**: User description: "003-keyboard" (renumbered 004) — the second capture channel named in the constitution
(III, V) and deferred by 001 (FR-017, research R5). Scope confirmed with the owner on 2026-09-28:
both an English → Chinese mode and a pinyin mode; words only (no sentence translation); every
word inserted, in either mode, is collected into To Learn automatically, with what the user typed
as its sighting. Builds on 003 (auto-collect: sightings and familiarity replace 001's single
source and tiers).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Type English, insert the Chinese word (Priority: P1)

While writing a message in any app, the user knows what they want to say but not the Chinese
word. They switch to the literacy keyboard, type the English ("train station"), and a row of
Chinese candidates appears, each with its characters, pinyin and a short English definition so
they can tell near-synonyms apart. They tap 火车站 and it is inserted into the text field.

**Why this priority**: This is the reason the keyboard exists: it lets the user write Chinese
they can't yet produce, from any app, without switching to a dictionary app and copying.

**Independent Test**: With the keyboard enabled, open Notes, switch to the literacy keyboard,
type "train station", confirm 火车站 appears among the candidates with pinyin and definition, tap
it, and confirm 火车站 is in the note.

**Acceptance Scenarios**:

1. **Given** the literacy keyboard is active in English mode, **When** the user types English
   letters, **Then** the typed text is shown in a composition bar above the keys and Chinese
   candidates matching it are shown, each with characters, pinyin and a short definition.
2. **Given** candidates are shown, **When** the user taps one, **Then** its characters are
   inserted at the cursor, the composition bar clears, and the candidates disappear.
3. **Given** the user typed a multi-word English phrase ("train station"), **When** candidates
   are shown, **Then** words whose definitions match the whole phrase rank above words matching
   only one of its words.
4. **Given** candidates are shown, **When** the user long-presses a candidate, **Then** its full
   dictionary definitions are shown without inserting it.
5. **Given** English text in the composition bar, **When** the user presses space or return
   without choosing a candidate, **Then** the English text is inserted as typed (so ordinary
   English can still be written with this keyboard).
6. **Given** English text with no matching Chinese word, **When** candidates would be shown,
   **Then** the bar says "No match" and the English can still be inserted as typed.
7. **Given** the device is offline, **When** the user uses the keyboard, **Then** lookup and
   insertion work unchanged.

---

### User Story 2 - Inserted words are collected into To Learn (Priority: P2)

Every Chinese word the user inserts, in either mode, is collected into To Learn automatically,
as 003 does for screenshots: a new word becomes an entry, a known word gets another sighting whose
context is what the user typed. In the literacy app the word sits in the same list as words
collected from screenshots, its keyboard sightings marked as such.

**Why this priority**: Turns everyday writing into vocabulary with zero extra taps; feeds the
same To Learn list as the screenshot channel (constitution III). Needs Story 1 to exist.

**Independent Test**: Insert 火车站 and 便宜 via English mode, open literacy, and confirm both
are in the To Learn list with pinyin, definitions, and a keyboard sighting showing "train station"
/ "cheap" and the date; insert 火车站 again and confirm it shows 2 sightings.

**Acceptance Scenarios**:

1. **Given** Full Access is allowed, **When** the user inserts a candidate (either mode),
   **Then** a word not yet in To Learn becomes an entry with pinyin, definitions, familiarity
   "Unfamiliar", and one sighting recording what was typed (English or pinyin), the mode, capture
   origin "keyboard" and the date.
2. **Given** the word is already in To Learn, **When** it is inserted again, **Then** it gains a
   sighting; its familiarity is unchanged.
3. **Given** candidates are shown, **When** a candidate is already in To Learn, **Then** it shows
   its familiarity level.
4. **Given** a new word was just collected, **When** it is inserted, **Then** the keyboard briefly
   shows "New word" without blocking typing.
5. **Given** Full Access is not allowed, **When** the user inserts a candidate, **Then** it is
   inserted but not collected, and the keyboard shows a one-line note that collecting needs Full
   Access.
6. **Given** keyboard-collected entries, **When** the user opens one in the literacy app,
   **Then** each keyboard sighting shows what was typed, the mode and the date, and no image
   (there is none).

---

### User Story 3 - Pinyin mode (Priority: P3)

When the user knows how a word sounds but not how to write it, they switch the keyboard to
pinyin mode, type "pengyou" (no tones), and pick 朋友 from the candidates. Unlike the system
pinyin keyboard, each candidate also shows its English definition, so the user can confirm they
picked the right characters. One keyboard covers all their Chinese writing.

**Why this priority**: Lets the literacy keyboard replace the system Chinese keyboard for daily
use, which keeps it on screen for Stories 1–2. The system keyboard already covers pinyin input,
so it follows the English mode.

**Independent Test**: In pinyin mode type "pengyou", confirm 朋友 appears with pinyin and
English, insert it, then type "wo xiang qu" and build 我想去 by choosing candidates in sequence.

**Acceptance Scenarios**:

1. **Given** the keyboard is in pinyin mode, **When** the user types pinyin letters (no tones),
   **Then** Chinese candidates are shown, each with characters, tone-marked pinyin and a short
   English definition, ordered with common words first.
2. **Given** the typed pinyin spans several words, **When** the user picks a candidate covering
   only the start, **Then** it is inserted and candidates for the remaining pinyin are shown.
3. **Given** pinyin in the composition bar, **When** the user presses space, **Then** the first
   candidate is inserted; **When** they press return, **Then** the pinyin letters are inserted
   as typed.
4. **Given** pinyin mode, **When** the user types punctuation, **Then** Chinese punctuation
   (，。？！) is inserted.
5. **Given** a word inserted in pinyin mode, **When** it is inserted, **Then** it is collected
   like an English-mode insertion (User Story 2), with the pinyin typed as its sighting context.
   Common words the user knows are handled by marking them familiar (003), not by skipping them.

---

### User Story 4 - Keyboard setup (Priority: P4)

The literacy app's setup gains a keyboard step: it explains how to add the literacy keyboard in
Settings and why Full Access is requested (to save words to the To Learn list, which the app
shares with the keyboard), states plainly that nothing typed leaves the phone, and links to the
right Settings screen.

**Why this priority**: Needed by anyone but the developer; for personal use the steps can be done
by hand first.

**Independent Test**: On a fresh install, follow the keyboard step, add the keyboard and allow
Full Access, then insert a word in English mode and confirm it appears in To Learn.

**Acceptance Scenarios**:

1. **Given** the setup screen, **When** the user reaches the keyboard step, **Then** it explains
   adding the keyboard and allowing Full Access, with the privacy statement, and links to
   Settings.
2. **Given** the keyboard is enabled, **When** the user returns to setup, **Then** the step shows
   as complete where the system allows the app to tell.
3. **Given** setup is complete, **When** the user opens setup later from settings, **Then** the
   keyboard step is still reachable.

---

### Edge Cases

- **Password and other secure fields**: the system replaces third-party keyboards; nothing to do.
- **Apps that block third-party keyboards**: the system keyboard is used; nothing to do.
- **Switching keyboards**: a globe key moves to the next keyboard as system keyboards do.
- **Composition bar abandoned** (user switches app or keyboard): the uncommitted text is
  discarded, not inserted and not stored.
- **Very long input** (more than 40 characters in the composition bar): lookup uses the text as
  typed; if nothing matches, "No match" is shown.
- **English with a typo** ("stattion"): no fuzzy matching in this feature; shows "No match".
- **Inflected English** ("eating", "cheaper"): matches the base word where the dictionary lists
  it; exact behaviour is a planning detail, measured by SC-002.
- **Numbers and symbols**: a numbers/symbols layer inserts them directly in both modes.
- **Keyboard opened while the literacy app is saving a screenshot word**: both saves succeed; the
  word is stored once.
- **Removing a keyboard-collected word**: as for any entry (003 FR-018).
- **Pinyin partially chosen then abandoned**: only words actually inserted are collected.

## Requirements *(mandatory)*

### Functional Requirements

**Keyboard basics**

- **FR-001**: The system MUST provide a custom keyboard usable in any app's text fields where the
  system allows third-party keyboards.
- **FR-002**: The keyboard MUST offer two modes, English and pinyin, switchable with one tap, and
  MUST reopen in the mode last used.
- **FR-003**: The keyboard MUST provide a QWERTY letter layout, shift, delete (with repeat on
  hold), space, return, a numbers/symbols layer, and a key to switch to the next keyboard.
- **FR-004**: Typed letters MUST appear in a composition bar and MUST NOT reach the host text
  field until the user inserts a candidate or commits the typed text.

**English mode**

- **FR-005**: As the user types, the keyboard MUST show Chinese words whose English definitions
  match the typed English, each with characters, tone-marked pinyin and a short definition.
- **FR-006**: Candidates MUST be ranked so that whole-phrase and whole-definition matches come
  before partial matches, and common words before rare ones.
- **FR-007**: Long-pressing a candidate MUST show all its definitions without inserting it.
- **FR-008**: Space or return with no candidate chosen MUST insert the typed English as is.

**Pinyin mode**

- **FR-009**: As the user types toneless pinyin, the keyboard MUST show Chinese candidates, each
  with characters, tone-marked pinyin and a short English definition, common words first.
- **FR-010**: Choosing a candidate that covers only part of the typed pinyin MUST insert it and
  show candidates for the remainder.
- **FR-011**: Space MUST insert the first candidate; return MUST insert the typed letters.
- **FR-012**: Punctuation typed in pinyin mode MUST be inserted as Chinese punctuation.

**Collecting into To Learn** (per 003)

- **FR-013**: A word inserted in either mode that is not in To Learn MUST become an entry with
  pinyin, definitions, familiarity 1 "Unfamiliar", learning status "new", and one sighting.
- **FR-014**: A word already in To Learn MUST gain one sighting per insertion; its familiarity
  MUST NOT change.
- **FR-015**: A keyboard sighting MUST record the text typed (English query or pinyin), the mode,
  capture origin "keyboard", and the date; it has no passage and no image.
- **FR-016**: Candidates already in To Learn MUST show their familiarity level; the keyboard MUST
  briefly mark a newly collected word without interrupting typing.
- **FR-017**: Without Full Access, the keyboard MUST still look up and insert, MUST NOT attempt to
  collect, and MUST say once per session that collecting needs Full Access.
- **FR-018**: The keyboard MUST NOT change familiarity; it is set in the app (003).

**To Learn list (app)**

- **FR-019**: Keyboard sightings MUST appear in an entry's detail with the text typed, the mode,
  the date, and a keyboard marker; sightings without an image MUST display cleanly.
- **FR-020**: Keyboard-collected words MUST appear in the To Learn list, search, sorting and
  familiarity filters exactly like screenshot words, and their sightings count towards "Most
  seen".

**Privacy**

- **FR-021**: The keyboard MUST NOT send anything over the network.
- **FR-022**: The keyboard MUST NOT store, log or keep anything typed, except the inserted word and
  what was typed to produce it (FR-015). It MUST NOT read text already in the host field.
- **FR-023**: Lookup MUST work fully offline from a dictionary bundled with the app.

**Setup**

- **FR-024**: The app's setup MUST include a keyboard step explaining how to add the keyboard,
  why Full Access is requested, that nothing typed leaves the device, and linking to Settings.

### Key Entities

- **To Learn Entry**: as defined by 003. Keyboard-collected words become ordinary entries.
- **Sighting** (extended from 003): for keyboard captures, the text typed (in place of a passage),
  the mode (English or pinyin), capture origin "keyboard", date, and no cropped image. The
  cropped image becomes optional; screenshot sightings still always have one.
- **Candidate** (transient): a dictionary word offered for the current input, with characters,
  pinyin, short definition and, if already collected, its familiarity. Exists only while shown.
- **Keyboard Mode** (preference): English or pinyin; the last used mode.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From switching to the keyboard, the owner finds and inserts a known target word
  from English in under 10 seconds.
- **SC-002**: On a reference list of 100 common English words and short phrases (everyday
  nouns, verbs, adjectives), the expected Chinese word appears among the first 5 candidates for
  at least 90%.
- **SC-003**: On a reference list of 100 common words typed as toneless pinyin, the intended word
  appears among the first 5 candidates for at least 95%.
- **SC-004**: Candidates update after each keystroke with no perceptible delay (under 0.2 s on
  the owner's iPhone).
- **SC-005**: The keyboard appears within 1 second of being selected, and is never closed by the
  system during a week of daily use.
- **SC-006**: All keyboard functions work in airplane mode, and the keyboard makes no network
  requests.
- **SC-007**: Inspection of the app's storage after use finds no typed text other than inserted
  words and the text typed to produce them.
- **SC-008**: The owner uses the keyboard daily for one week and it collects at least 20 new
  words without hitting a blocking failure.

## Assumptions

- Same user, device and platform as 001: the owner's iPhone on iOS 26+, Simplified Chinese ↔
  English only.
- The bundled dictionary (CC-CEDICT) supplies both the English → Chinese and pinyin → Chinese
  lookups; its attribution is already shown by the app (001 FR-020). Word frequency for ranking
  comes from a source with a licence compatible with App Store release, recorded in
  `docs/LICENSES.md`.
- Out of scope: sentence or phrase translation beyond dictionary words, fuzzy/typo-tolerant
  English matching, English autocorrect and prediction, learning from the user's typing history,
  handwriting, voice input, swipe typing, Traditional characters, iPad layouts.
- Depends on 003 (auto-collect) being built first: sightings, familiarity and the removal of
  tiers.
- The app shows a keyboard sighting's typed text where it shows a screenshot sighting's passage.
- A word collected from the keyboard and later seen on a screenshot simply gains a screenshot
  sighting, with passage and crop.
