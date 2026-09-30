# Research

## Why a card

The owner wants to land back on the screen they captured (e.g. a shopping app) after reading, not
on literacy's own page. Closing the overlay leaves the user inside literacy and the platform gives
apps no way to return to the previous app, so the result is shown over the source app instead.

## Spike findings (iPhone 15 Pro Max)

- The card appears over the source app without switching apps; dismissing it returns to the
  source app. No "◀" breadcrumb appears after an Action-button run.
- The card appeared ~0.3 s after the screenshot arrived (311 ms for 19 passages); full translation
  took ~6–7 s for ~20 passages in both modes.
- Snippets holding 30+ passages rendered blank while ~20 always showed, hence pages of 10.
- The background intent runs in the app's own process (~30 MB measured), not under extension
  memory limits.

## Owner clarifications

"Open in literacy" was first declined, then wanted, because the overlay is the better translation
view. Retention until the next capture or 5 minutes, and pages of 10 with previous/next controls
and untruncated text, are in the spec's Decisions.

## Card page size limit

Cards of 30+ passages rendered blank and ~20 always rendered, so the page is 10 (spike above); the
cause (archived size, passage count or redraw rate) is not known. FR-021 and SC-011 need it measured.
