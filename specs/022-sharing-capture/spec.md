# Spec 022: Sharing Capture (Text From Any App)

**Status**: Draft idea, not clarified or approved. Blocked on shared storage (paid Developer
Program); see `docs/backlog.md` `share-sheet`.
**Depends on**: 001-screenshot-translate-and-capture (capture rules).

The user selects text in any app and shares it to literacy, which shows it translated with its
word breakdown and collects its words. Faster than a screenshot when the text can be selected.
Shared photos are viewing captures (002-viewing-capture).

## User Stories

- **US1 (P1) Share text and see it translated**: FR-001–FR-004.
- **US2 (P1) Collect its words**: FR-005, FR-006.

## Edge Cases

- No learning-language text → says so; nothing collected.
- Very long text (a whole article) → split into passages; the first 50 are shown and collected,
  and a notice says the rest were skipped.
- Translation data missing → text and readings shown, words collected, translations filled in
  later.

## Requirements

- **FR-001**: The app appears in the system share sheet for text and web links' selected text.
- **FR-002**: Shared text is split into passages and shown in the share sheet with reading and
  translation per passage, as the capture card does.
- **FR-003**: The sheet offers "Open in literacy" for the full word sheet.
- **FR-004**: Dismissing the sheet returns to the source app.
- **FR-005**: Every word is collected under the capture rules, with origin "Sharing".
- **FR-006**: A sighting keeps the passage text and its translation; no image.

## Success Criteria

- **SC-001**: From tapping Share to seeing the translation takes ≤ 3 s for ≤ 10 passages.
- **SC-002**: 100% of the shared text's dictionary words are collected (yes/no).

## Assumptions

- Processing stays on-device; nothing is sent.

## Platform Notes (iOS)

- A share extension with its own UI; it reaches the store through an App Group. Watch the
  extension memory limit with the dictionary and translation loaded.
