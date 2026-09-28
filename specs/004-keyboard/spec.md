# Feature Specification: literacy Keyboard

**Feature Branch**: `004-keyboard`

**Created**: 2026-09-28

**Updated**: 2026-09-28 — rebased on 003 (auto-collect: shared examples with reading and
translation, familiarity) and 005 (learning/native languages, one To Learn list per pair).

**Status**: Draft

**Input**: The second capture channel named in the constitution (III, V) and deferred by 001
(FR-017). Scope confirmed with the owner on 2026-09-28: a lookup mode (type in your language,
insert the word in the language you're learning) and a reading mode (pinyin for Chinese); words
only, no sentence translation; every word inserted, in either mode, is collected into To Learn
automatically, as screenshots are (003).

Throughout, "learning language" and "my language" are the pair chosen in the app's Languages
screen (005). Today the only learning language is Simplified Chinese, so examples use Chinese,
pinyin and English.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Type in my language, insert the word in the language I'm learning (Priority: P1)

While writing a message in any app, the user knows what they want to say but not the Chinese
word. They switch to the literacy keyboard, type "train station", and a row of candidates
appears, each with its characters, pinyin and a short definition so they can tell near-synonyms
apart. They tap 火车站 and it is inserted into the text field.

**Why this priority**: This is the reason the keyboard exists: it lets the user write words they
can't yet produce, from any app, without switching to a dictionary app and copying.

**Independent Test**: With the keyboard enabled, open Notes, switch to the literacy keyboard,
type "train station", confirm 火车站 appears among the candidates with pinyin and definition, tap
it, and confirm 火车站 is in the note.

**Acceptance Scenarios**:

1. **Given** the keyboard is in lookup mode, **When** the user types, **Then** the typed text is
   shown in a composition bar above the keys and candidates whose definitions match it are
   shown, each with the word, its reading and a short definition.
2. **Given** candidates are shown, **When** the user taps one, **Then** it is inserted at the
   cursor, the composition bar clears, and the candidates disappear.
3. **Given** a multi-word query ("train station"), **When** candidates are shown, **Then** words
   whose definitions match the whole phrase rank above words matching only one of its words.
4. **Given** candidates are shown, **When** the user long-presses one, **Then** its full
   definitions are shown without inserting it.
5. **Given** text in the composition bar, **When** the user presses space or return without
   choosing a candidate, **Then** the text is inserted as typed, so the keyboard can still write
   ordinary sentences in the user's language.
6. **Given** a query with no match, **When** candidates would be shown, **Then** the bar says
   "No match" and the text can still be inserted as typed.
7. **Given** the device is offline, **When** the keyboard is used, **Then** lookup and insertion
   work unchanged.
8. **Given** the user's language is not the dictionary's definition language (e.g. French, while
   CC-CEDICT defines in English), **When** the keyboard is in lookup mode, **Then** the mode is
   labelled with the definition language ("English → Chinese") and matches English queries.

---

### User Story 2 - Inserted words are collected into To Learn (Priority: P2)

Every word the user inserts, in either mode, is collected into the To Learn list for the current
language pair, as 003 does for screenshots: a new word becomes an entry, a known word gets another
sighting. The sighting is an example like a screenshot's: the words inserted, their pinyin, and
(in lookup mode) what the user typed as the meaning.

**Why this priority**: Turns everyday writing into vocabulary with no extra taps, feeding the
same list as screenshots (constitution III). Needs Story 1.

**Independent Test**: Insert 火车站 and 便宜 via lookup mode, open literacy, and confirm both are in
the To Learn list, each with a keyboard example showing the word, its pinyin, "train station" /
"cheap" and the date; insert 火车站 again and confirm it shows 2 sightings.

**Acceptance Scenarios**:

1. **Given** Full Access is allowed and the keyboard can reach the To Learn list, **When** the
   user inserts a candidate, **Then** a word not yet in the current pair's list becomes an entry
   with its readings, definitions, familiarity "Unfamiliar", and one keyboard sighting.
2. **Given** the word is already in the list, **When** it is inserted again, **Then** it gains a
   sighting; its familiarity is unchanged.
3. **Given** the user builds a phrase from several candidates in one composition (我 + 想 + 去),
   **When** the composition ends, **Then** one example is recorded for the whole phrase ("我想去",
   "wǒ xiǎng qù"), shared by each word in it, as a screenshot passage is shared (003).
4. **Given** candidates are shown, **When** a candidate is already in the list, **Then** it shows
   its familiarity level.
5. **Given** a new word was just collected, **When** it is inserted, **Then** the keyboard briefly
   shows "New word" without blocking typing.
6. **Given** Full Access is not allowed, **When** the user inserts a candidate, **Then** it is
   inserted but not collected, and the keyboard says once per session that collecting needs Full
   Access.
7. **Given** keyboard-collected entries, **When** the user opens one in the app, **Then** each
   keyboard example shows the phrase inserted, its pinyin, what was typed in lookup mode (as the
   meaning), a keyboard marker and the date, with no image.
8. **Given** the user switches language pair in the app, **When** they next insert a word,
   **Then** it is collected into the new pair's list (005 FR-007a).

---

### User Story 3 - Reading mode: pinyin (Priority: P3)

When the user knows how a word sounds but not how to write it, they switch to reading mode, type
"pengyou" (no tones), and pick 朋友. Unlike the system pinyin keyboard, each candidate also shows
its definition, so the user can confirm they picked the right characters.

**Why this priority**: Lets the literacy keyboard replace the system Chinese keyboard for daily
use, which keeps it on screen for Stories 1–2. The system keyboard already covers pinyin, so this
follows lookup mode.

**Independent Test**: In reading mode type "pengyou", confirm 朋友 appears with pinyin and a
definition, insert it; then type "wo xiang qu" and build 我想去 by choosing candidates in sequence.

**Acceptance Scenarios**:

1. **Given** reading mode, **When** the user types toneless pinyin, **Then** candidates are shown,
   each with characters, tone-marked pinyin and a short definition, common words first.
2. **Given** the pinyin spans several words, **When** the user picks a candidate covering only the
   start, **Then** it is inserted and candidates for the remaining pinyin are shown.
3. **Given** pinyin in the composition bar, **When** the user presses space, **Then** the first
   candidate is inserted; **When** they press return, **Then** the letters are inserted as typed.
4. **Given** reading mode, **When** the user types punctuation, **Then** the learning language's
   punctuation (，。？！) is inserted.
5. **Given** a word inserted in reading mode, **When** it is inserted, **Then** it is collected as
   in Story 2; its example has the phrase and its pinyin but no meaning line. Common words the
   user already knows are handled by marking them familiar (003), not by skipping them.

---

### User Story 4 - Keyboard setup (Priority: P4)

The app's setup gains a keyboard step: how to add the literacy keyboard in Settings, why Full
Access is requested (so the keyboard can add words to the To Learn list it shares with the app),
a plain statement that nothing typed leaves the phone, and a link to the right Settings screen.

**Why this priority**: Needed by anyone but the developer; for personal use the steps can be done
by hand first.

**Independent Test**: On a fresh install, follow the keyboard step, add the keyboard and allow
Full Access, then insert a word in lookup mode and confirm it appears in To Learn.

**Acceptance Scenarios**:

1. **Given** the setup screen, **When** the user reaches the keyboard step, **Then** it explains
   adding the keyboard and allowing Full Access, with the privacy statement, and links to
   Settings.
2. **Given** the keyboard is enabled, **When** the user returns to setup, **Then** the step shows
   as complete where the system allows the app to tell.
3. **Given** setup is complete, **When** the user opens setup later, **Then** the keyboard step is
   still reachable.

---

### Edge Cases

- **Password and other secure fields**: the system replaces third-party keyboards; nothing to do.
- **Apps that block third-party keyboards**: the system keyboard is used; nothing to do.
- **Switching keyboards**: a globe key moves to the next keyboard, as system keyboards do.
- **Composition abandoned** (user switches app or keyboard): uncommitted text is discarded, not
  inserted and not stored; words already inserted in that composition are still collected.
- **Very long input** (more than 40 characters): lookup uses the text as typed; "No match" if
  nothing matches.
- **Typo** ("stattion"): no fuzzy matching in this feature; "No match".
- **Inflected query** ("eating", "cheaper"): matches the base word where the dictionary lists it;
  measured by SC-002.
- **Numbers and symbols**: a numbers/symbols layer inserts them directly in both modes.
- **The app and keyboard save at the same moment**: both saves succeed and the word is stored
  once.
- **Learning language without a reading system** (none today): reading mode is not offered.
- **Removing a keyboard-collected word**: as for any entry (003 FR-018).

## Requirements *(mandatory)*

### Functional Requirements

**Keyboard basics**

- **FR-001**: The system MUST provide a custom keyboard usable in any app's text fields where the
  system allows third-party keyboards.
- **FR-002**: The keyboard MUST offer lookup mode and, when the learning language has a reading
  system, reading mode; switchable with one tap, reopening in the mode last used.
- **FR-003**: The keyboard MUST provide a QWERTY letter layout, shift, delete (repeating on hold),
  space, return, a numbers/symbols layer, and a key to switch to the next keyboard.
- **FR-004**: Typed letters MUST appear in a composition bar and MUST NOT reach the host text field
  until the user inserts a candidate or commits the typed text.
- **FR-005**: The keyboard MUST use the learning and native languages chosen in the app (005), and
  follow a change the next time it appears.

**Lookup mode**

- **FR-006**: As the user types, the keyboard MUST show learning-language words whose definitions
  match the query, each with the word, its reading and a short definition.
- **FR-007**: Candidates MUST rank whole-phrase and whole-definition matches before partial
  matches, and common words before rare ones.
- **FR-008**: Long-pressing a candidate MUST show all its definitions without inserting it.
- **FR-009**: Space or return with no candidate chosen MUST insert the typed text as is.
- **FR-010**: Lookup MUST search definitions in the dictionary's definition language; when that
  differs from the user's language, the mode MUST be labelled with the definition language.

**Reading mode**

- **FR-011**: As the user types a toneless reading (pinyin), the keyboard MUST show candidates,
  each with the word, its tone-marked reading and a short definition, common words first.
- **FR-012**: Choosing a candidate that covers only part of the typed reading MUST insert it and
  show candidates for the remainder.
- **FR-013**: Space MUST insert the first candidate; return MUST insert the typed letters.
- **FR-014**: Punctuation typed in reading mode MUST be inserted as the learning language's
  punctuation.

**Collecting into To Learn** (per 003 and 005)

- **FR-015**: Every learnable word inserted, in either mode, MUST be collected into the To Learn
  list of the current language pair: a new word becomes an entry at familiarity 1 "Unfamiliar"
  with learning status "new"; a word already in the list gains a sighting and keeps its
  familiarity.
- **FR-016**: Each composition that inserts at least one word MUST record one example, shared by
  every word inserted in it: the phrase inserted, its reading (pinyin), the text typed in lookup
  mode as its meaning (none in reading mode), origin "keyboard", and the date. It has no image.
- **FR-017**: Candidates already in the list MUST show their familiarity; the keyboard MUST
  briefly mark a newly collected word without interrupting typing.
- **FR-018**: Without Full Access, the keyboard MUST still look up and insert, MUST NOT attempt to
  collect, and MUST say once per session that collecting needs Full Access.
- **FR-019**: The keyboard MUST NOT change familiarity; it is set in the app (003).
- **FR-020**: The To Learn list MUST be stored where both the app and the keyboard can read and
  write it; words collected before this feature MUST be kept when it moves there.

**To Learn list (app)**

- **FR-021**: Keyboard examples MUST appear in an entry's detail with the phrase, its reading,
  the meaning typed (when present), a keyboard marker and the date, and display cleanly without an
  image.
- **FR-022**: Keyboard-collected words MUST appear in the list, search, sorting and familiarity
  filters exactly like screenshot words, and their sightings count towards "Most seen".

**Privacy**

- **FR-023**: The keyboard MUST NOT send anything over the network.
- **FR-024**: The keyboard MUST NOT store, log or keep anything typed except what FR-016 records
  for inserted words. It MUST NOT read text already in the host field.
- **FR-025**: Lookup MUST work fully offline from the dictionary bundled with the app.

**Setup**

- **FR-026**: The app's setup MUST include a keyboard step explaining how to add the keyboard, why
  Full Access is requested, that nothing typed leaves the device, and linking to Settings.

### Key Entities

- **To Learn Entry**: as defined by 003 and 005 — one word in one language pair's list.
- **Sighting / example** (003's shared record): for the keyboard, the phrase inserted in one
  composition, its reading, the lookup text as its meaning (optional), origin "keyboard", date,
  no image. Shared by every word inserted in that composition.
- **Candidate** (transient): a dictionary word offered for the current input, with the word, its
  reading, a short definition and, if already collected, its familiarity.
- **Keyboard Mode** (preference): lookup or reading; the last used mode.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: From switching to the keyboard, the owner finds and inserts a known target word by
  meaning in under 10 seconds.
- **SC-002**: On a reference list of 100 common English words and short phrases (everyday nouns,
  verbs, adjectives), the expected Chinese word appears among the first 5 candidates for at
  least 90%.
- **SC-003**: On a reference list of 100 common words typed as toneless pinyin, the intended word
  appears among the first 5 candidates for at least 95%.
- **SC-004**: Candidates update after each keystroke with no perceptible delay (under 0.2 s on the
  owner's iPhone).
- **SC-005**: The keyboard appears within 1 second of being selected and is never closed by the
  system during a week of daily use.
- **SC-006**: All keyboard functions work in airplane mode, and the keyboard makes no network
  requests.
- **SC-007**: Inspection of the app's storage after use finds no typed text other than the
  examples FR-016 records.
- **SC-008**: After the To Learn list moves to shared storage, every word and example collected
  before is still present.
- **SC-009**: The owner uses the keyboard daily for one week and it collects at least 20 new words
  without a blocking failure.

## Assumptions

- Same user, device and platform as 001: the owner's iPhone on iOS 26+. Simplified Chinese is the
  only learning language (005); other languages get the keyboard when they are added, through the
  same language layer.
- **Shared storage needs the paid Apple Developer membership.** The app currently signs with the
  Personal Team and keeps the To Learn list in its own container, which a keyboard cannot reach.
  This feature depends on the paid membership (App Group) and on moving the existing list into
  the shared container (FR-020), with a backup first, as 003 did.
- The bundled dictionary (CC-CEDICT, English definitions) supplies both the meaning lookup and
  the pinyin lookup. Word frequency for ranking comes from a source with a licence compatible with
  App Store release, recorded in `docs/LICENSES.md`.
- When the user's language isn't English, lookup still searches English definitions (FR-010), and
  a keyboard example's meaning line is in the language typed, which may differ from the list's
  native language.
- Out of scope: sentence translation, fuzzy or typo-tolerant matching, autocorrect and prediction
  in the user's language, learning from typing history, handwriting, voice, swipe typing,
  Traditional characters, iPad layouts.
- A word collected from the keyboard and later seen on a screenshot simply gains a screenshot
  example, and vice versa.
