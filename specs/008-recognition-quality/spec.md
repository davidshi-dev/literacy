# Spec 008: Recognition Quality — Picture Filter, Word Reports, Backtest & Re-read

**Status**: Approved (owner, 2026-09-29). US1–US2 (FR-001–FR-008, SC-001–SC-004): code done,
device checklist open. US3–US4 (FR-009–FR-022, SC-005–SC-010): built. US5 (FR-023–FR-027,
SC-011–SC-014): Approved (owner); code done, device checks D18–D19 open.
**Depends on**: 001 (recognition, collection), 006 (reports), 007 (telemetry, debug mode), 009
(card). **Amends**: 009 FR-006/FR-007 for rejected passages only.

Logos, icons and illustrations whose shapes look like characters were recognized as text and
translated (issue davidshi96/literacy#2: the Taobao, Translate and Facebook icons came out as "Rinse out
gravel, sand…", "Ch a…", "Thousand"). Passages that look like pictures are now rejected: not
translated or collected, and shown as faint outlines the user can still tap. The system recognizer
can't be trained, so every mistake the user reports while reviewing words becomes a backtest case:
recognition changes are checked against all past mistakes so none comes back. Reading a whole
screen in one pass can also misread text a closer look reads correctly (a shop banner read as
`鹤蜜雪冰城！三氏杰装` on the screen but `蜜雪冰城 | 汪氏皮影` from a crop), so uncertain passages are read
again from a crop of their own box.

**Decisions** (owner, 2026-09-29): rejected passages stay tappable as faint outlines (FR-004);
thresholds are balanced against SC-001 and SC-002 (FR-005). Vertical text is out of scope: it
reads correctly on retest. Word reports cover all four mistake kinds (FR-010), can be filed from a
capture and from To Learn (FR-009), and fix To Learn at once (FR-014–FR-017). Word reports and the
backtest are part of this spec, not a separate one. A word report from a capture carries what every
report from a capture carries (006-error-and-feature-reports FR-005). Uncertain passages get a selective re-read, not a
re-read of every passage.

## User Stories

### US1 - Pictures are not treated as text (P1)

1. **Given** a logo with a character-like shape, **When** captured, **Then** it shows only as a
   faint outline, untranslated and not collected.
2. **Given** ordinary text next to pictures, **When** captured, **Then** all of it is still
   translated.
3. **Given** a faint outline over real text, **When** the user taps it, **Then** it is translated
   and its words are collected.

### US2 - Tune the filter from real captures (P2)

In debug mode (007 FR-014) the user sees why each passage was rejected and can pull the same data,
so thresholds come from real screens.

1. **Given** debug mode, **When** the `cad80bb9` screen is captured, **Then** rejected icons show
   reason and confidence.
2. **Then** the pulled event lists every passage's numbers.

### US3 - Report a wrong word while reviewing (P1)

On a capture's word sheet or a word in To Learn, the user reports what kind of mistake it is and,
where they can, what it should be. To Learn is fixed at once.

1. **Given** a word from a picture, **When** reported as not text, **Then** that passage's sighting
   leaves every word it produced, and a word left with no sightings is removed (001 FR-030).
2. **Given** misread characters, **When** the user types the correct characters, **Then** the
   passage text is corrected and its words are collected again from it.
3. **Given** a wrong split, **When** the user merges or splits it (001 FR-009) in the report,
   **Then** the sightings move as 001 FR-029 says.
4. **Given** wrong pinyin or meaning, **When** reported with a note, **Then** the report is saved
   and the word is unchanged.

### US4 - Backtest against every past mistake (P1)

After changing recognition, the picture filter, word splitting or the dictionary, the developer
runs the backtest; it replays every reported mistake and names each one that has come back.

1. **When** the backtest runs, **Then** each case passes, fails or is open, with its kind, the
   expected answer and what the code gave.
2. **Given** a case that once passed, **When** it fails again, **Then** it is a regression and the
   run fails.

### US5 - Uncertain text is read from a closer look (P1)

After the first read, passages that could be wrong are read again from a crop of their own box;
display and positions stay those of the full screen. FR-023–FR-027, SC-011–SC-014.

### Edge Cases

- A real large one-character label (a heading, a price) → kept when confidence is high; size and
  isolation alone never reject.
- Every passage rejected → only outlines, with a note that nothing was translated; taps still work.
- A word with several sightings → a report applies to the sighting being viewed only.
- A keyboard sighting (004) → only pinyin/meaning can be reported; there is no image.
- Not text reported from To Learn → no full screen, so the case can't check the size rule (FR-003);
  it is marked "crop only".
- A correction with no learnable text → treated as not text.
- A report deleted before it is sent → the To Learn fix stays; no case is made.
- The same mistake reported twice → two cases; both count.
- A re-read that reads nothing, has no learnable text or is less confident → the first text stays
  (FR-025).
- A passage the picture filter rejected → not re-read (FR-023).

## Requirements

- **FR-001**: Each recognized passage carries the recognizer's confidence in its reading.
- **FR-002**: A passage below the learning language's confidence threshold is rejected.
- **FR-003**: A passage of ≤ 2 characters that is much larger than the screen's typical text and
  isolated from other text is rejected unless its confidence is high.
- **FR-004**: A rejected passage is not translated or collected and shows as a faint outline.
  Tapping it translates and collects it for that capture only.
- **FR-005**: Thresholds are tuned on device data until SC-001 and SC-002 both pass, then recorded
  here.
- **FR-006**: In debug mode, rejected passages are labelled with reason and confidence.
- **FR-007**: The capture event (007 FR-001) records per passage: confidence, size relative to the
  typical text, character count, kept/rejected and reason. No passage text (007 FR-005).
- **FR-008**: In card mode (009), rejected passages are not listed; the card says how many were
  hidden, and Open shows them as outlines in the overlay.

**Word reports**

- **FR-009**: A Report word action is on the word sheet of a capture and on a word's sighting in
  To Learn.
- **FR-010**: The user picks one kind: not text, misread characters, wrong split, wrong
  pinyin/meaning; an optional note may be added to any kind.
- **FR-011**: Misread characters requires the corrected characters; wrong split requires the
  corrected split.
- **FR-012**: A report keeps: kind, word, passage text and split as captured, the correction, the
  note, the passage's FR-007 numbers when known, the language pair, and an image — the full screen
  from a capture (006-error-and-feature-reports FR-005), else the sighting's crop.
- **FR-013**: Word reports are saved, listed and delivered like other reports (006-error-and-feature-reports FR-002–FR-007, 010-server-delivery),
  with kind "word".
- **FR-014**: Not text removes that sighting from every word it produced; words left without
  sightings are removed (001 FR-030).
- **FR-015**: Misread characters replaces the passage text with the correction and collects its
  words again (001 FR-021).
- **FR-016**: Wrong split applies the merge/split to To Learn (001 FR-029).
- **FR-017**: Wrong pinyin/meaning changes nothing in To Learn.
- **FR-018**: Nothing leaves the phone beyond FR-012, and only through report delivery.

**Re-read**

- **FR-023**: After the whole-screen read and picture filter, each kept passage that has
  learning-language text and is not fully confident is read again from its box plus a margin;
  other passages are never re-read.
- **FR-024**: A re-read never changes a passage's position, size or order.
- **FR-025**: A passage takes the re-read text only if it has learning-language text, confidence
  at least the first read's and no more characters than the first text; otherwise the first text
  stays.
- **FR-026**: Translation, collection and display use the final text; the picture filter's
  decision is not revisited.
- **FR-027**: The re-reads run alongside each other and the capture waits for them; the capture
  event (007-telemetry-logging FR-001) records how many
  passages were re-read and changed and the time spent, never their text.

**Backtest**

- **FR-019**: Every received word report becomes one backtest case: its image, input and expected
  answer — not a learnable passage (not text), the corrected text (misread), the corrected split
  (split), or open until the right reading/meaning is recorded (pinyin/meaning).
- **FR-020**: A run replays each case against the current recognition, picture filter, word
  splitting and dictionary, and reports pass / fail / open per case, grouped by kind.
- **FR-021**: A case that passed in a recorded run and then fails is a regression; any regression
  fails the run.
- **FR-022**: Cases and their images stay in the developer's private, uncommitted data.

## Success Criteria

- **SC-001**: On the `cad80bb9` screen, 0 passages come from the Taobao, Translate or Facebook
  icons.
- **SC-002**: On the 001 reference set, recognition stays ≥ 90% (001 SC-002) with ≤ 1 real passage
  rejected per screenshot.
- **SC-003**: Filtering adds < 50 ms to a capture.
- **SC-004**: A pulled capture event shows every passage's confidence and decision.
- **SC-005**: Reporting a not-text word takes ≤ 3 taps from the word.
- **SC-006**: After a report, To Learn shows the fix without relaunching (yes/no).
- **SC-007**: 100% of received word reports with an expected answer become cases with no hand
  editing.
- **SC-008**: A run over 500 cases finishes in < 5 minutes.
- **SC-009**: Re-introducing a fixed mistake fails the run and names the case (yes/no).
- **SC-010**: No report carries a full screen unless it came from a capture (yes/no).
- **SC-011**: Adding the re-read causes 0 backtest regressions (FR-021).
- **SC-012**: Of misread cases that have a full screen, ≥ 1 more passes than without the re-read.
- **SC-013**: The re-read adds ≤ 300 ms to a typical capture on the phone (median over a day's
  captures, from FR-027). If the gate can't meet it, tighten the gate, not the target.
- **SC-014**: 0 passages differ in position or size from the first read (yes/no).

## Assumptions

- The system recognizer can't be trained, so filtering happens after recognition. A custom-trained
  picture classifier is out of scope unless FR-002/FR-003 can't meet SC-001 and SC-002; the
  backtest cases would be its training data.
- Backtest cases are the reference set for SC-001/SC-002 as they accumulate; hand-added
  screenshots are a quick start.
- The backtest is a developer tool, not shown in the app.
- A To Learn sighting keeps only a crop, never the full screen
  (001-screenshot-translate-and-capture FR-006), so misreads reported from To Learn can't measure
  the re-read; reports from a capture and bug reports with the screen attached can.
- The re-read's margin and the "at least" rule in FR-025 are tuned on the backtest and recorded here.

## Platform Notes (iOS)

- The recognizer is Vision's text recognition; its per-observation confidence is the FR-001 value.
- The backtest runs with the kit's command-line tests on the Mac; images come from pulled reports.
- Each re-read is one Vision text request on the cropped image, with the same languages and level
  as the first.
