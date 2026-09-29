# Research: Capture Card

Findings behind spec 009, kept here so the spec stays about behaviour.

## Origin

Backlog `return-to-source`: "When I exit the translated screenshot, I want to land back where I
took the screenshot (e.g. Taobao), not on literacy's own page." The card is a compromise so the
owner can return to the source screen without the system swipe along the bottom (a user preference).
Closing the overlay leaves the owner inside literacy, and the platform gives apps no way to return
to the previous app. The card shows the result over the source app instead.

## Spike (device, 2026-09-29)

- The card appears over the source app without switching apps; dismissing it returns to the source
  app.
- The card appeared ~0.3 s after the screenshot arrived; full translation took ~6–7 s for ~20
  passages in both modes (SC-001 met at 311 ms for 19 passages).
- No "◀" breadcrumb appears after an Action-button run.
- Snippets holding 30+ passages rendered blank on the iPhone 15 Pro Max while ~20 always showed,
  hence pages of 10.
- The background intent runs in the app's own process (~30 MB measured), not under extension
  memory limits.

## Clarifications (owner, 2026-09-29)

- Mode choice: a separate trigger per mode, no in-app setting.
- "Open in literacy": first answered no, then yes, because the overlay is the better translation
  view.
- Screenshot retention: until the next capture or 5 minutes.
- Many passages: pages of 10 with previous/next controls, text untruncated.
