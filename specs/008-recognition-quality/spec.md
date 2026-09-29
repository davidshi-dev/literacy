# Spec 008: Recognition Quality — Pictures Are Not Text

**Status**: Approved (owner, 2026-09-29, including FR-008). **Depends on**: 001 (recognition),
007 (telemetry, debug mode), 009 (card). **Amends**: 009 FR-006/FR-007 for rejected passages only.

Logos, icons and illustrations whose shapes look like characters were recognized as text and
translated (backlog `cad80bb9`: the Taobao, Translate and Facebook icons came out as "Rinse out
gravel, sand…", "Ch a…", "Thousand"). Passages that look like pictures are now rejected: not
translated or collected, and shown as faint outlines the user can still tap.

**Decisions** (owner, 2026-09-29): rejected passages stay tappable as faint outlines (FR-004);
thresholds are balanced against SC-001 and SC-002 (FR-005). Vertical text is out of scope: it
reads correctly on retest.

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

### Edge Cases

- A real large one-character label (a heading, a price) → kept when confidence is high; size and
  isolation alone never reject.
- Every passage rejected → only outlines, with a note that nothing was translated; taps still work.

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

## Success Criteria

- **SC-001**: On the `cad80bb9` screen, 0 passages come from the Taobao, Translate or Facebook
  icons.
- **SC-002**: On the 001 reference set, recognition stays ≥ 90% (001 SC-002) with ≤ 1 real passage
  rejected per screenshot.
- **SC-003**: Filtering adds < 50 ms to a capture.
- **SC-004**: A pulled capture event shows every passage's confidence and decision.

## Assumptions

- The system recognizer can't be trained, so filtering happens after recognition. A custom-trained
  picture classifier is out of scope unless FR-002/FR-003 can't meet SC-001 and SC-002.

## Platform Notes (iOS)

- The recognizer is Vision's text recognition; its per-observation confidence is the FR-001 value.
