# Spec 008: Recognition Quality

**Status**: Implemented · device checklist open (D1–D19).
**Depends on**: 001-screenshot-translate-and-capture (recognition, collection),
004-keyboard-translate-and-capture, 006-error-and-feature-reports, 007-telemetry-logging,
009-capture-card.

Logos, icons and illustrations whose shapes look like characters must not be translated or
collected. Passages that look like pictures are rejected and shown as faint outlines the user can
still tap. The system recognizer can't be trained, so every mistake the user reports while
reviewing words becomes a backtest case, and recognition changes are checked against all past
mistakes. Reading a whole screen in one pass can misread text that a closer look reads correctly,
so uncertain passages are read again from a crop of their own box.

**Decisions** (owner):
- Rejected passages stay tappable as faint outlines.
- Thresholds are balanced against SC-001 and SC-002.
- Vertical text is out of scope.
- Word reports cover all four mistake kinds, can be filed from a capture and from To Learn, and fix
  To Learn at once.
- Word reports and the backtest belong to this spec, not to a separate one.
- Only uncertain passages are re-read, not every passage.

## User Stories

- **US1 (P1) Pictures are not treated as text**: FR-001–FR-005, FR-008. A logo shows only as a
  faint outline; text beside it is still translated; tapping an outline translates it.
- **US2 (P2) Tune the filter from real captures**: FR-006, FR-007. In debug mode the user sees why
  each passage was rejected and can pull the same data.
- **US3 (P1) Report a wrong word while reviewing**: FR-009–FR-018. The user reports the kind of
  mistake and, where they can, the correction; To Learn is fixed at once.
- **US4 (P1) Backtest against every past mistake**: FR-019–FR-022. The developer replays every
  reported mistake after a recognition change and sees each one that came back.
- **US5 (P1) Uncertain text is read from a closer look**: FR-023–FR-027. Display and positions stay
  those of the full screen.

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

## Requirements

Status: **Built** = implemented, device check open (named).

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
| FR-013 | Word reports are saved, listed and delivered like other reports (006-error-and-feature-reports FR-002–FR-013), with kind "word". | Built (D10) |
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

**Re-read**

| ID | Requirement | Status |
|---|---|---|
| FR-023 | After the whole-screen read and picture filter, each kept passage that has learning-language text and is not fully confident is read again from its box plus a margin; other passages are never re-read. | Built (D18) |
| FR-024 | A re-read never changes a passage's position, size or order. | Built (D19) |
| FR-025 | A passage takes the re-read text only if it has learning-language text, confidence at least the first read's and no more characters than the first text; otherwise the first text stays. | Built (D18) |
| FR-026 | Translation, collection and display use the final text; the picture filter's decision is not revisited. | Built (D18) |
| FR-027 | The re-reads run alongside each other and the capture waits for them; the capture event records how many passages were re-read and changed and the time spent, never their text. | Built (D19) |

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | On the logo reference screen (backlog `cad80bb9`), 0 passages come from the Taobao, Translate or Facebook icons. | Built (D1) |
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
| SC-012 | Of misread cases that have a full screen, ≥ 1 more passes than without the re-read. | Built (D18) |
| SC-013 | The re-read adds ≤ 300 ms to a typical capture on the phone (median over a day's captures, from FR-027). If the gate can't meet it, tighten the gate, not the target. | Built (D19) |
| SC-014 | 0 passages differ in position or size from the first read (yes/no). | Built (D19) |

## Assumptions

- The system recognizer can't be trained, so filtering happens after recognition. A custom-trained
  picture classifier is out of scope unless FR-002/FR-003 can't meet SC-001 and SC-002; the
  backtest cases would be its training data.
- Backtest cases become the reference set for SC-001/SC-002 as they accumulate.
- The backtest is a developer tool, not shown in the app.
- A To Learn sighting keeps only a crop, never the full screen
  (001-screenshot-translate-and-capture FR-006), so misreads reported from To Learn can't measure
  the re-read; reports from a capture can.
- The re-read's margin and the FR-025 rule are tuned on the backtest and recorded in `research.md`.

## Platform Notes (iOS)

- The recognizer is Vision's text recognition; its per-observation confidence is the FR-001 value.
- The backtest runs with the kit's command-line tests on the Mac; images come from pulled reports.
- Each re-read is one Vision text request on the cropped image, with the same languages and level
  as the first.
