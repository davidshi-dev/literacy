# Spec 023: Browsing Capture (Web Pages in the Browser)

**Status**: Draft idea, not clarified · Not met (0 of 3 stories met)
**Depends on**: screenshot capture (the capture rules).

While browsing the web on the phone, the user turns literacy on for a page: learning-language text
gets the reading aid above it, any word can be tapped for its meaning, and words are collected.
Reading real web pages becomes assisted reading without screenshots.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Read a page with the reading aid (P1) · Not met

- literacy is turned on per page from the browser's extension menu and can stay on for a site.
- Learning-language text shows the reading aid above each word.
- Words in the To Learn list are highlighted by familiarity; the highlight can be turned off.
- Targets:
  - The reading aid appears within 1 s on a 5,000-character article; work runs in batches off the
    page's main thread.
  - The reading aid is right for ≥ 95% of words on a test page.

### Story 2: Tap a word or sentence to understand it (P1) · Not met

- Tapping a word shows its reading and definitions in a popover.
- Holding on a sentence shows its translation.

### Story 3: Collect words from what I read (P2) · Not met

- Collection: [NEEDS CLARIFICATION: A every word on the page (a long page adds hundreds); B words of
  sentences the user tapped or translated; C nothing automatic, an "add" button in the popover].
- A browsing sighting keeps the sentence, its translation and the site's name; no image and no
  address.

## Edge Cases

- No learning-language text on the page → the extension says so.
- Text inside images → not read; a screenshot capture handles it.
- Text that loads as the page scrolls → gets the reading aid as it appears.

## Assumptions

- Page text is processed on-device; nothing is sent and browsing history is not kept.
- Streaming sites' subtitles are not covered (`docs/vision.md`).

## Platform Notes (iOS)

- A Safari web extension; it reaches the dictionary and the To Learn list through the App Group.
