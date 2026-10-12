# Spec 023: Browsing Capture (Web Pages in the Browser)

**Status**: Draft idea, not clarified or approved. Blocked on shared storage (paid Developer
Program).
**Depends on**: 001-screenshot-translate-and-capture (capture rules).

While browsing the web on the phone, the user turns on literacy for a page: learning-language
text gets the reading aid above it, any word can be tapped for its meaning, and words are
collected. Reading real web pages becomes assisted reading without screenshots.

## User Stories

- **US1 (P1) Read a page with the reading aid**: FR-001–FR-003.
- **US2 (P1) Tap a word to understand it**: FR-004, FR-005.
- **US3 (P2) Collect words from what I read**: FR-006, FR-007.

## Edge Cases

- No learning-language text on the page → the extension says so.
- Text inside images → not read; a screenshot capture handles it.
- Pages that load more text as you scroll → new text gets the reading aid as it appears.

## Requirements

- **FR-001**: The user turns literacy on per page from the browser's extension menu; it can be set
  to stay on for a site.
- **FR-002**: Learning-language text shows the reading aid above each word.
- **FR-003**: Words in the To Learn list are highlighted by familiarity; the highlight can be
  turned off.
- **FR-004**: Tapping a word shows its reading and definitions in a popover.
- **FR-005**: Tapping and holding a sentence shows its translation.
- **FR-006**: Collection: [NEEDS CLARIFICATION: Options: A every word on the page (a long page
  adds hundreds); B words of sentences the user tapped or translated; C nothing automatic, an
  "add" button in the popover].
- **FR-007**: A sighting keeps the sentence, its translation and the page's site name; no image,
  no address.

## Success Criteria

- **SC-001**: The reading aid appears within 1 s on a typical article page.
- **SC-002**: The reading aid is right for ≥ 95% of words on a test page.

## Assumptions

- The page's text is processed on-device; nothing is sent, and the browsing history is not kept.
- Streaming sites' subtitles (Netflix, YouTube) are not covered; see `docs/vision.md`.

## Platform Notes (iOS)

- A Safari web extension; it reaches the dictionary and the store through an App Group.
