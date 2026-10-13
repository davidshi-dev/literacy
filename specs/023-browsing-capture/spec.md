# Spec 023: Browsing Capture (Web Pages in the Browser)

**Status**: Draft idea, not clarified or approved. **Depends on**: screenshot capture (the capture
rules).

While browsing the web on the phone, the user turns literacy on for a page: learning-language text
gets the reading aid above it, any word can be tapped for its meaning, and words are collected.
Reading real web pages becomes assisted reading without screenshots.

## User Stories

- **US1 (P1) Read a page with the reading aid**: FR-001–FR-003.
- **US2 (P1) Tap a word or sentence to understand it**: FR-004, FR-005.
- **US3 (P2) Collect words from what I read**: FR-006, FR-007.

## Edge Cases

- No learning-language text on the page → the extension says so.
- Text inside images → not read; a screenshot capture handles it.
- Text that loads as the page scrolls → gets the reading aid as it appears.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | literacy is turned on per page from the browser's extension menu and can stay on for a site. |
| FR-002 | Learning-language text shows the reading aid above each word. |
| FR-003 | Words in the To Learn list are highlighted by familiarity; the highlight can be turned off. |
| FR-004 | Tapping a word shows its reading and definitions in a popover. |
| FR-005 | Holding on a sentence shows its translation. |
| FR-006 | Collection: [NEEDS CLARIFICATION: A every word on the page (a long page adds hundreds); B words of sentences the user tapped or translated; C nothing automatic, an "add" button in the popover]. |
| FR-007 | A browsing sighting keeps the sentence, its translation and the site's name; no image and no address. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | The reading aid appears within 1 s on a 5,000-character article; work runs in batches off the page's main thread. |
| SC-002 | The reading aid is right for ≥ 95% of words on a test page. |

## Assumptions

- Page text is processed on-device; nothing is sent and browsing history is not kept.
- Streaming sites' subtitles are not covered (`docs/vision.md`).

## Platform Notes (iOS)

- A Safari web extension; it reaches the dictionary and the To Learn list through the App Group.
