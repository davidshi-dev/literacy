# Spec 008: Recognition Quality

**Status**: Implemented · Sim and Mac checks open (D1–D21). The re-read as a check after the first render that corrects in place (FR-023, FR-026–FR-030, SC-013, SC-015) is planned, owner-approved, not built. Paragraph joining (FR-031–FR-035, SC-016–SC-018) is built; Sim checks D22 and D23 are open. The
backtest's cases from the owner's server (FR-036, FR-037, SC-019) are approved, not built.
**Depends on**: 001-screenshot-translate-and-capture (recognition, collection),
004-keyboard-translate-and-capture, 006-error-and-feature-reports, 007-telemetry-logging,
009-capture-card.

Logos, icons and illustrations whose shapes look like characters must not be translated or
collected. Passages that look like pictures are rejected and shown as faint outlines the user can
still tap. The system recognizer can't be trained, so every mistake the user reports while
reviewing words becomes a backtest case, and recognition changes are checked against all past
mistakes. Reading a whole screen in one pass can misread text that a closer look reads correctly,
so after the first render, uncertain passages are checked by reading them again from a crop of their
own box, and a passage whose second read is better is corrected in place. A paragraph the screen
wraps over several lines is one passage, not one per line, so it is translated as a whole and reads as
one piece.

**Decisions** (owner):
- Rejected passages stay tappable as faint outlines.
- Thresholds are balanced against SC-001 and SC-002.
- Vertical text is out of scope.
- Word reports cover all four mistake kinds, can be filed from a capture and from To Learn, and fix
  To Learn at once.
- Word reports and the backtest belong to this spec, not to a separate one.
- Only uncertain passages are re-read, not every passage.
- The re-read is a sanity check, not a recognition upgrade: it runs after the first render and never
  delays the first render, the card's first page or the start of translation.
- A passage whose re-read differs is corrected in place: its text, words, reading, translation and
  stored sighting all follow. A passage the owner has touched changes too, including one whose word sheet is open.
- The lines of a paragraph become one passage with one box over the whole paragraph, translated as
  one chunk. Line-by-line positions are not kept.
- A sighting from a paragraph holds one sentence, not the paragraph; the paragraph's crop is its
  image. Each sentence is translated for its sighting in the background.

## User Stories

- **US1 (P1) Pictures are not treated as text**: FR-001–FR-005, FR-008. A logo shows only as a
  faint outline; text beside it is still translated; tapping an outline translates it.
- **US2 (P2) Tune the filter from real captures**: FR-006, FR-007. In debug mode the user sees why
  each passage was rejected and can pull the same data.
- **US3 (P1) Report a wrong word while reviewing**: FR-009–FR-018. The user reports the kind of
  mistake and, where they can, the correction; To Learn is fixed at once.
- **US4 (P1) Backtest against every past mistake**: FR-019–FR-022, FR-036, FR-037. The developer replays every
  reported mistake after a recognition change and sees each one that came back.
- **US5 (P1) Uncertain text is checked from a closer look**: FR-023–FR-030. The first render is not
  delayed; a corrected passage changes in place and keeps its position.
- **US6 (P1) A paragraph is one passage**: FR-031–FR-035. A wrapped paragraph shows as one box with
  one translation instead of a fragment per line.

## Edge Cases

- A real large one-character label (a heading, a price) → kept when confidence is high; size and
  isolation alone never reject.
- Every passage rejected → only outlines, with a note that nothing was translated; taps still work.
- A report applies to the sighting being viewed only, not the word's other sightings.
- A keyboard sighting (004-keyboard-translate-and-capture) has no image → only reading/meaning can
  be reported.
- Not text reported from To Learn has no full screen → its case can't check FR-003 and is marked
  "crop only".
- A correction with no learnable text → treated as not text.
- A report deleted before it is sent → the To Learn fix stays; no case is made.
- The same mistake reported twice → two cases, both counted.
- A re-read that reads nothing, has no learnable text or is less confident → the first text stays
  (FR-025).
- A passage rejected as a picture → not re-read (FR-023).
- An English-only passage → not re-read (FR-023); a passage mixing the learning language with
  English is re-read like any other.
- The capture is closed before the re-read finishes → the re-read is cancelled and nothing changes.
- Side-by-side columns, a heading above body text, or lines of different sizes → not joined
  (FR-031).
- Paragraphs with no gap or indent between them → each ends at a line that ends a sentence and stops short
  of the margin (FR-031); a short line that ends mid-sentence, e.g. before a long word, does not end it.
- Separate items stacked tightly (a menu, a list of messages) may be joined; the thresholds are
  tuned against SC-016.
- A picture-rejected line next to a paragraph → stays its own outline, not joined (FR-034).
- A paragraph's re-read reads the whole joined box (FR-023); the passage never changes position or size
  (FR-024).
- A paragraph of one sentence → one sighting, with the paragraph's translation (FR-035).
- The owner taps a passage before its re-read finishes → the re-read still changes it if its text differs (FR-029).

## Requirements

Status: **Built** = implemented, Sim or Mac check open (named).

**Picture filter**

| ID | Requirement | Status |
|---|---|---|
| FR-001 | Each recognized passage carries the recognizer's confidence in its reading. | Built (D1) |
| FR-002 | A passage below the learning language's confidence threshold is rejected. | Built (D1) |
| FR-003 | A passage of ≤ 2 characters that is much larger than the screen's typical text and isolated from other text is rejected unless its confidence is high. | Built (D1) |
| FR-004 | A rejected passage is not translated or collected and shows as a faint outline; tapping it translates and collects it for that capture only. | Built (D2) |
| FR-005 | Thresholds are tuned on device data until SC-001 and SC-002 both pass, then recorded in `research.md`. | Built (D9) |
| FR-006 | In debug mode, rejected passages are labelled with reason and confidence. | Built (D3) |
| FR-007 | The capture event (007-telemetry-logging FR-001) records per passage: confidence, size relative to the typical text, character count, kept/rejected and reason, never the passage text (007-telemetry-logging FR-005). | Built (D7) |
| FR-008 | In card mode, rejected passages are not listed; the card says how many were hidden, and Open shows them as outlines in the overlay (009-capture-card FR-014). | Built (D5) |

**Word reports**

| ID | Requirement | Status |
|---|---|---|
| FR-009 | A Report word action is on the word sheet of a capture and on a word's sighting in To Learn. | Built (D10, D11) |
| FR-010 | The user picks one kind: not text, misread characters, wrong split, wrong reading/meaning; an optional note may be added to any kind. | Built (D10–D14) |
| FR-011 | Misread characters requires the corrected characters; wrong split requires the corrected split. | Built (D11, D12) |
| FR-012 | A report keeps: kind, word, passage text and split as captured, the correction, the note, the passage's FR-007 numbers when known, the language pair, and an image: the full screen from a capture (006-error-and-feature-reports FR-005), else the sighting's crop. | Built (D10) |
| FR-013 | Word reports are saved, listed and delivered like other reports (006-error-and-feature-reports FR-002–FR-013, FR-017, FR-018), with kind "word". | Built (D10) |
| FR-014 | Not text removes that sighting from every word it produced; words left without sightings are removed (001-screenshot-translate-and-capture FR-030). | Built (D10) |
| FR-015 | Misread characters replaces the passage text with the correction and collects its words again (001-screenshot-translate-and-capture FR-021). | Built (D11) |
| FR-016 | Wrong split applies the merge/split to To Learn (001-screenshot-translate-and-capture FR-029). | Built (D12) |
| FR-017 | Wrong reading/meaning changes nothing in To Learn. | Built (D13) |
| FR-018 | Nothing leaves the phone beyond FR-012, and only through report delivery. | Built (D10) |

**Backtest**

| ID | Requirement | Status |
|---|---|---|
| FR-019 | Every received word report becomes one backtest case: its image, input and expected answer: not a learnable passage (not text), the corrected text (misread), the corrected split (split), or open until the right reading/meaning is recorded. | Built (D15) |
| FR-020 | A run replays each case against the current recognition, picture filter, word splitting and dictionary, and reports pass / fail / open per case, grouped by kind. | Built (D15) |
| FR-021 | A case that passed in a recorded run and then fails is a regression; any regression fails the run. | Built (D16) |
| FR-022 | Cases and their images stay in the developer's private, uncommitted data. | Built (D15) |
| FR-036 | A backtest run first copies every word report the server has received and the developer's computer does not yet have, with its image, into that private data, then replays every case there; with the server unreachable it replays the cases already copied and says so. | Approved, not built |
| FR-037 | The server lists and serves received word reports and their images only to the owner's own key, never to an install key. | Approved, not built |

**Paragraphs**

| ID | Requirement | Status |
|---|---|---|
| FR-031 | Consecutive recognized lines that look like one paragraph (similar text size, same left or right edge, gap between lines smaller than a line, and no line that ends a sentence and stops clearly short of its column's right edge before the next) are joined into one passage: text in reading order, a box covering all its lines. Other lines stay single-line passages. | Built (D22) |
| FR-032 | Lines are joined as the learning language writes continuous text: no added space for a language written without spaces, one space otherwise. | Built (D22) |
| FR-033 | A joined passage is the unit everywhere a passage is: one box in the overlay, one entry in the card, one translation of the whole text. Per-line boxes are not shown or kept. | Built (D22) |
| FR-034 | Joining happens before translation and collection, and after the picture filter: only kept lines are joined; a rejected line stays its own outline. Joining adds no step before the first render other than its own work (SC-017). | Built (D22) |
| FR-035 | A joined passage is collected as one sighting per sentence (001-screenshot-translate-and-capture FR-021–FR-026, FR-040 apply per sentence): the sighting holds only its sentence, with that sentence's words and reading, and the paragraph's crop as its image. A one-sentence paragraph takes the paragraph's translation; otherwise each sentence is translated in the background after the paragraph's translation is shown, and saved with its sighting when ready. A paragraph whose sentences all have a stored translation (001-screenshot-translate-and-capture FR-041) shows them joined as its translation and is not translated again; with only some stored, those sentences are not translated again. A re-read that changes a joined passage keeps the sightings of unchanged sentences and replaces the others as FR-028 does for one. | Built (D23) |

**Re-read**

| ID | Requirement | Status |
|---|---|---|
| FR-023 | After the first render, each kept passage that has learning-language text and is not fully confident is read again from a crop of its box plus a margin (FR-030); other passages (English-only or other-language passages, pictures) are never re-read, re-checked or changed; a passage mixing the learning language with another is re-read. | Planned (D18) |
| FR-024 | A re-read never changes a passage's position, size or order. | Built (D19) |
| FR-025 | A passage takes the re-read text only if it has learning-language text, confidence at least the first read's and no more characters than the first text; otherwise the first text stays. | Built (D18) |
| FR-026 | When a passage takes the re-read text, the overlay and the card show the new text in place; its words, reading and translation are redone for that passage only, and a translation started or shown for the old text is discarded; the picture filter's decision is not revisited. | Planned (D18) |
| FR-027 | The re-reads start after the first render and run at most 4 at a time alongside translation; the first render, the card's first page and the start of translation never wait for them; the capture event records how many passages were re-read and changed and the time spent, never their text (007-telemetry-logging FR-024, FR-025). | Planned (D19) |
| FR-028 | A passage that takes the re-read text updates its stored sighting as a misread-characters word report does (FR-015): text, reading and translation are replaced, sightings move to the new words, words left without sightings are removed, and a text already stored in the list removes the sighting instead (001-screenshot-translate-and-capture FR-040). Collection that has not finished is left to finish first, then the update is applied. | Planned (D20) |
| FR-029 | A re-read that differs changes the passage whether or not the owner has tapped it, opened its word sheet, merged, split, corrected or reported it. An open word sheet shows the new text and words at once. A manual merge/split or word correction on that passage is replaced by the words of the new text. | Planned (D20) |
| FR-030 | The margin around a passage's box is 12 px, for the re-read crop and for the stored crop. | Planned (D21) |

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | On the logo reference screen (issue davidshi96/literacy#2), 0 passages come from the Taobao, Translate or Facebook icons. | Built (D1) |
| SC-002 | On the reference set, recognition stays ≥ 90% (001-screenshot-translate-and-capture SC-002) with ≤ 1 real passage rejected per screenshot. | Built (D4) |
| SC-003 | Filtering adds < 50 ms to a capture. | Built (D8) |
| SC-004 | A pulled capture event shows every passage's confidence and decision. | Built (D7) |
| SC-005 | Reporting a not-text word takes ≤ 3 taps from the word. | Built (D10) |
| SC-006 | After a report, To Learn shows the fix without relaunching (yes/no). | Built (D10) |
| SC-007 | 100% of received word reports with an expected answer become cases with no hand editing. | Built (D15) |
| SC-008 | A run over 500 cases finishes in < 5 minutes. | Built (D15) |
| SC-009 | Re-introducing a fixed mistake fails the run and names the case (yes/no). | Built (D16) |
| SC-010 | No report carries a full screen unless it came from a capture (yes/no). | Built (D11) |
| SC-011 | Adding the re-read causes 0 backtest regressions (FR-021). | Built (D15) |
| SC-012 | Of misread cases that have a full screen, ≥ 1 more passes than without the re-read. | Built (D18); re-run after FR-030 (D21) |
| SC-013 | The re-read adds 0 ms to the first render and to the start of translation (yes/no), and its corrections are applied ≤ 1 s after the first render on a typical screen (median over a day's captures, from FR-027). If the gate can't meet it, tighten the gate, not the target. | Planned (D19): the blocking re-read took 0.56–0.6 s on the Mac simulator and 0.5–0.7 s on the phone (`research.md` R10); the 1 s is unmeasured with the cap of 4 and the 12 px margin |
| SC-014 | 0 passages differ in position or size from the first read (yes/no). | Built (D19) |
| SC-015 | Every passage a re-read changed shows the same text on screen, in an open word sheet and in its stored sighting (yes/no). | Planned (D20) |
| SC-016 | On the reference set, every wrapped paragraph on screen shows as one box and one translation, with ≤ 1 wrong join (two unrelated texts joined, or one paragraph split) per screenshot. | Built (D22) |
| SC-017 | Joining adds < 50 ms to a capture (yes/no). | Built (D22) |
| SC-018 | A paragraph of N sentences stores N sightings, each holding one sentence with its own translation once translated; collection and sentence translation add 0 ms to the first render and the paragraph's translation; capturing the same paragraph again makes 0 translation calls (yes/no). | Built (D23) |
| SC-019 | A word report filed on the phone is a case in the next backtest run once sent, with no cable and no script (yes/no). | Approved, not built |

## Assumptions

- The system recognizer can't be trained, so filtering happens after recognition. A custom-trained
  picture classifier is out of scope unless FR-002/FR-003 can't meet SC-001 and SC-002; the
  backtest cases would be its training data.
- Backtest cases become the reference set for SC-001/SC-002 as they accumulate.
- The backtest is a developer tool, not shown in the app.
- A To Learn sighting keeps only a crop, never the full screen
  (001-screenshot-translate-and-capture FR-006), so misreads reported from To Learn can't measure
  the re-read; reports from a capture can.
- The FR-030 margin and the FR-025 rule are tuned on the backtest and recorded in `research.md`.
- A re-read's new text replaces the old one wherever it is stored; the old text is not kept.
- The join thresholds (FR-031) are tuned on the reference set and recorded in `research.md`.
- Sentence boundaries come from the learning language's own rules (a system sentence splitter).

## Platform Notes (iOS)

- The recognizer is Vision's text recognition; its per-observation confidence is the FR-001 value.
- The backtest runs with the kit's command-line tests on the Mac; cases come from the Worker of
  007-telemetry-logging and are kept in the gitignored `backlog/inbox/`.
- Each re-read is one Vision text request on the cropped image, with the same languages and level
  as the first.
