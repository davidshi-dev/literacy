# Spec 009: Capture Card (Stay in the Source App)

**Status**: Approved (owner, 2026-09-29) · Implemented (2026-09-29) · device checklist open.
**Depends on**: 001 (overlay and collection), 007 (telemetry). **Amends**: 001 FR-006 for card
mode. **Amended by**: 008 FR-008 (rejected passages are counted, not listed). Relies on constitution v3.0.0. Built spike-first, so there is no `plan.md` or `tasks.md`;
findings are in `research.md`.

Device checks done 2026-09-29 (iPhone 15 Pro Max): US1, FR-007, FR-014, SC-001, SC-006. Open:
SC-002 (10/10 runs), SC-003–SC-005, SC-007–SC-009.

A second way to show a capture: a card over the source app, so dismissing it leaves the user
where they were, with no system "previous app" gesture. The overlay (001) stays the primary,
fuller view; the card is a lightweight alternative the user picks per capture.

**Decisions** (owner, 2026-09-29):
- The user picks the mode with a separate capture trigger for each; there is no in-app setting.
- The card shows every passage in full (crop, text, reading, translation). A summary or
  first-N layout, and a full screenshot with overlay, were rejected.
- The card appears as soon as text is read and fills in translations as they arrive; waiting for
  all of them (~6–7 s for ~20 passages) was rejected as too slow. Choppy redraw while filling in
  is acceptable.
- The card offers "Open in literacy", since the overlay is the better translation view.
- Its full screenshot is kept until the next capture replaces it or 5 minutes pass, whichever
  comes first.
- A card of 30+ passages came back blank on the device while ~20 always showed, so passages are
  paged 10 at a time; text stays full and untruncated.
- Privacy means everything captured stays on the device and is deleted in a reasonable time,
  except telemetry and bug/feature reports, which will go to a server (007).

## User Stories

### US1 - Read a screen without leaving the app (P1)

1. **When** the card trigger is pressed, **Then** a card appears over the source app and literacy
   does not come to the front.
2. **Then** the card lists every recognized passage in screen order: a crop of the passage, its
   text, its reading when the language has one, and its translation.
3. **Given** more than 10 passages, **Then** the card shows 10 per page with previous/next
   controls and its position; nothing is summarized, cut or truncated.
4. **When** the card is dismissed, **Then** the source app is in front on the screen it showed.
5. **When** the overlay trigger is pressed, **Then** 001 behaviour is unchanged.
6. **When** "Open in literacy" is tapped, **Then** literacy comes to the front showing the same
   capture in the overlay, with the translations that arrived so far and the rest filling in.

### US2 - See the card at once, translations fill in (P1)

1. **When** text is recognized, **Then** the card appears before any translation is done.
2. **Given** a passage without its translation yet, **Then** it shows a "translating" placeholder.
3. **When** a translation arrives, **Then** it replaces that placeholder while the card stays
   open, on whichever page is shown.
4. **Given** a passage whose translation fails, **Then** it shows "no translation".

### US3 - Same collection and telemetry as the overlay (P1)

1. **When** a card capture runs, **Then** words are collected per 001 FR-021–FR-026.
2. **Then** a telemetry event is recorded per 007, carrying the mode and the startup time.

### US4 - Choose the mode per capture (P2)

1. **Given** an existing 001 trigger, **Then** after updating it still opens the overlay.
2. **When** the card trigger is pressed, **Then** that capture is shown as a card; **When** the
   overlay trigger is pressed, **Then** as the overlay.

### Edge Cases

- No learning-language text → the card says so (001 FR-005a), nothing collected.
- Translation data missing → the card shows text and readings, says the data is missing and that
  it is downloaded from literacy (005 FR-008); words are still collected.
- Trigger pressed while a card is shown → the new card replaces it; the old screenshot is discarded.
- Card dismissed before translations finish → work continues if the system allows it; translations
  that arrive are saved to sightings (001 FR-026); the event's outcome follows 007 FR-013.
- Private content on screen → passage text and crops are stored as in 001.
- "Open in literacy" after the screenshot is discarded (FR-018) → the card says the capture has
  expired.

## Requirements

**Mode**

- **FR-001**: Two presentation modes exist, overlay (001) and card; the existing 001 trigger stays
  overlay.
- **FR-002**: Each mode has its own capture trigger, and a capture is shown in the mode of the
  trigger that started it.
- **FR-003**: Both modes run the same capture: recognition, translation, collection and telemetry
  behave identically; only the presentation differs.

**Card**

- **FR-004**: In card mode, the result appears over the source app without bringing literacy to
  the front.
- **FR-005**: Dismissing the card leaves the source app in front, on the screen it showed.
- **FR-006**: The card lists every recognized passage in screen order: passage crop, passage text,
  its reading when the language has one (005 FR-005), and its translation in the native language
  (005 FR-006).
- **FR-007**: Passages are never summarized, omitted or truncated; the card shows 10 per page,
  with previous/next controls and its position (e.g. "Page 2 of 8") when there is more than one
  page; a page scrolls when taller than the screen.
- **FR-008**: The card appears once recognition finishes, without waiting for translation.
- **FR-009**: Each passage shows a "translating" placeholder until its translation arrives; a
  failed translation shows "no translation".
- **FR-010**: The card shows the collection summary of 001 FR-027 once collection finishes.
- **FR-011**: With no learning-language text, the card says so.
- **FR-012**: With translation data missing, the card says which is missing and that it is
  downloaded from literacy; the card does not run the download.
- **FR-013**: A new capture replaces a card still shown.
- **FR-014**: The card has an "Open in literacy" action that brings literacy to the front showing
  this same capture in the overlay (001), with its word sheet (001 US2), without reading or
  translating the screen again or collecting its words twice. It stays visible while the card is
  scrolled or paged, and using it dismisses the card.

**Collection & telemetry**

- **FR-015**: Card captures collect per 001 FR-021–FR-026, including translations that arrive
  after the card is dismissed while work is still running.
- **FR-016**: Every capture's telemetry event (007 FR-001) records its mode (overlay / card) and
  its startup time: screenshot received → result first shown.

**Privacy** (amends 001 FR-006 for card mode)

- **FR-017**: The full screenshot is never written to disk or the photo library, in either mode.
- **FR-018**: In card mode the full screenshot is discarded when the next capture replaces it or
  5 minutes after capture, whichever comes first. (The app is not told when a card is dismissed,
  so "discard on leaving the view" cannot hold; constitution v3.0.0 principle I allows this
  bound.)
- **FR-019**: Nothing captured leaves the device except as 001 FR-007 allows; the card only adds
  the telemetry fields allowed by 007 FR-005.

### Key Entities

- **Presentation mode**: overlay or card, set by the trigger that started the capture.
- **Card passage** (transient): crop, text, reading?, translation state (translating / translated /
  none). Lives only while the card may be shown.
- **Telemetry event** (007) gains mode and startup time.

## Success Criteria

- **SC-001**: The card appears ≤ 0.5 s after the screenshot is received, for ≤ 20 passages.
- **SC-002**: In 10 of 10 card captures, dismissing the card leaves the source app in front on the
  same screen, with no further gesture.
- **SC-003**: All translations on a card are filled within 0.5 s of the overlay's time for the same
  screen (001 SC-001).
- **SC-004**: The same screen captured in each mode yields identical To Learn entries and sighting
  counts.
- **SC-005**: A 75-passage screen shows all 75 passages across the card's pages, none truncated,
  and the card is never blank.
- **SC-006**: 100% of pulled capture events carry a mode, and card events a startup time.
- **SC-007**: No full screenshot is found in app storage, and none is held longer than FR-018's
  bound.
- **SC-008**: With overlay mode selected, 001 device checks give the same results as
  before this spec.
- **SC-009**: After "Open in literacy", the overlay shows the capture within 1 s and the capture's
  telemetry has one recognize step and one collect step.

## Assumptions

- The card is read-only apart from paging, scrolling, "Open in literacy" and dismissing; toggling,
  the word sheet and merge/split are reached only through the overlay.
- The card's crops are the passage crops stored in sightings (001 FR-011); no new data is
  persisted.
- The platform may end background work after the card is dismissed; lost translations are
  acceptable (sightings without translation, 001 FR-026).

## Platform Notes (iOS)

- Triggers: two Shortcuts, each "Take Screenshot → an App Intent": "Translate Screenshot"
  (overlay, foreground, 001) and "Translate Screenshot (Card)" (background mode, returns an
  interactive snippet via SnippetIntent, reloaded as translations arrive). The Action button runs
  one Shortcut; the other can go on Back Tap, Control Center or the Home Screen.
- "Open in literacy" is the system's pinned confirmation button: the card intent calls
  `requestConfirmation(actionName: .open, snippetIntent:)`, so its label is the system's "Open"; on
  confirm it calls `continueInForeground`. Waiting on the confirmation also keeps the app running
  while translations fill in.
- Snippet views are archived like widgets: no ScrollView (drawn as a yellow placeholder); the
  system scrolls tall snippets. Page controls are `Button(intent:)`.
- iOS gives no public API to return to the previous app and does not tell the app when a snippet
  is dismissed, hence FR-018's time bound. It may stop the background intent after the snippet
  shows (one 77-passage run never finished translating).
