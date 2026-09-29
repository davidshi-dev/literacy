# Feature Specification: Capture Card (Stay in the Source App)

**Feature Branch**: `009-capture-card` (developed on `return-to-source`; numbered 008 until
`008-recognition-quality` landed first) · **Created**: 2026-09-29

**Status**: Approved (owner, 2026-09-29) · Implemented (2026-09-29) · device checklist open. Amended by 008 FR-008.
Adds a second presentation beside 001's overlay; amends 001 FR-006 for card mode only. Relies on
constitution v3.0.0 (principle I amended 2026-09-29). Built spike-first, so there is no plan.md or
tasks.md. Device checks done 2026-09-29 (owner, iPhone 15 Pro Max): card over the source app and
dismiss returns to it (US1), paging (FR-007), Open closes the card and shows the overlay (FR-014);
SC-001 met (card at 311 ms for 19 passages); SC-006 met (every pulled event since has a mode).
Open: SC-002 (10/10 runs), SC-003–SC-005, SC-007–SC-009.

**Input**: backlog `return-to-source`: "When I exit the translated screenshot, I want to land back
where I took the screenshot (e.g. Taobao), not on literacy's own page." Owner, 2026-09-29: the card
is "essentially a compromise to allow users to quickly return to the screen they were on before
without having to rely on the system swipe along the bottom of the screen -> user preference
really".

Background: the capture trigger brings literacy to the front with 001's full-screen overlay.
Closing it leaves the owner inside literacy; the only way back is the system's previous-app
gesture, and the platform gives apps no way to return to the previous app. The card shows the
result over the source app instead, so dismissing it leaves the owner where they were. Both modes
coexist; which one runs is the owner's preference. The overlay is the primary, better experience;
the card is a lightweight alternative for when the owner doesn't want to switch apps.

Owner decisions (2026-09-29):
- Card content is every passage in full (crop, text, reading, translation). A summary / first-N
  layout and a full-screenshot-with-overlay layout were both rejected.
- The card appears as soon as text is read and fills in translations as they arrive; waiting for
  all translations (~6–7 s for ~20 passages) was rejected as too slow.
- Choppy redraw while scrolling as translations fill in is acceptable.
- Privacy: "privacy is just to make sure everything captured remains on device and deleted in a
  reasonable timeframe, with the exception of telemetry and bug / feature reports which will go to
  a cloud server in the future."

Spike findings (on device, 2026-09-29): the card appears over the source app without switching
apps, and dismissing it returns to the source app; the card appeared ~0.3 s after the screenshot
arrived; full translation took ~6–7 s for ~20 passages in both modes.

## Clarifications

### Session 2026-09-29

- Q: How does the owner choose between overlay and card? → A: A separate capture trigger for each
  mode; no in-app setting.
- Q: Should the card offer "Open in literacy" to show the capture in the overlay? → A: Yes
  (owner, 2026-09-29, after first answering no): the overlay is the better translation view, so the
  card offers a way into it for this capture.
- Q: How long may the card's full screenshot be kept? → A: Until the next capture replaces it or
  5 minutes after capture, whichever comes first.
- Q: What if a screen has more passages than one card can hold? → A: Cards holding 30+ passages
  came back empty on the phone while ~20 always showed (device finding), so the card shows
  passages in pages of 10 with previous/next controls; text stays full and untruncated.

## User Scenarios & Testing

### US1 - Read a screen without leaving the app (P1)

In card mode, the owner presses the capture trigger in any app; a card appears over that app
listing each passage with its translation. Dismissing the card leaves the owner on the same screen
of the same app.

**Independent Test**: Open a learning-language page in another app, press the card trigger, read
the card, dismiss it; the other app is in front on the same screen, no extra gesture.

1. **When** the card trigger is pressed, **Then** a card appears over the source
   app and literacy does not come to the front.
2. **Then** the card lists every recognized passage in screen order, each with a crop of that
   passage, its text, its reading when the learning language has one, and its translation.
3. **Given** more than 10 passages, **Then** the card shows them 10 per page with previous/next
   controls and its page position; nothing is summarized, cut or truncated.
4. **When** the card is dismissed, **Then** the source app is in front on the screen it showed.
5. **When** the overlay trigger is pressed, **Then** 001 behaviour is unchanged.
6. **When** "Open in literacy" is tapped on the card, **Then** literacy comes to the front showing
   the same capture in the overlay, with translations that arrived so far and the rest filling in.

### US2 - See the card at once, translations fill in (P1)

The card appears as soon as the text is read; each passage shows a "translating" placeholder until
its translation arrives.

**Independent Test**: Capture a ~20-passage screen; the card with text and placeholders appears
within SC-001; placeholders are replaced one by one.

1. **When** text is recognized, **Then** the card appears before any translation is done.
2. **Given** a passage without its translation yet, **Then** it shows a "translating" placeholder.
3. **When** a translation arrives, **Then** it replaces that passage's placeholder while the card
   stays open, on whichever page is shown.
4. **Given** a passage whose translation fails, **Then** it shows "no translation" instead of the
   placeholder.

### US3 - Same collection and telemetry as the overlay (P1)

A card capture collects words and records telemetry exactly as an overlay capture does, so the
To Learn list and pulled logs don't depend on the mode.

**Independent Test**: Capture the same screen once per mode from an empty list; both give the same
entries and sighting counts; both telemetry events are pulled, marked with their mode.

1. **When** a card capture runs, **Then** words are collected per 003 FR-001–FR-005b.
2. **Then** a telemetry event is recorded per 007, carrying the mode and the startup time.

### US4 - Choose the mode per capture (P2)

Each mode has its own capture trigger; the owner sets up either or both and presses the one they
want.

**Independent Test**: With both triggers set up, press the card trigger (card appears), then the
overlay trigger (overlay appears).

1. **Given** an existing 001 trigger, **Then** after updating it still opens the overlay.
2. **When** the card trigger is pressed, **Then** that capture is shown as a card; **When** the
   overlay trigger is pressed, **Then** as the overlay.

### Edge Cases

- No learning-language text → the card says so (001 edge case wording), nothing collected.
- Translation data missing → the card shows text and readings, says the pack is missing, and tells
  the owner to open literacy to download it (005 FR-008); words are still collected.
- Trigger pressed while a card is shown → the new card replaces it; the old screenshot is discarded.
- Card dismissed before translations finish → work continues if the system allows it; translations
  that arrive are saved to sightings (003 FR-005b); the event's outcome follows 007 FR-013.
- Many passages → pages of 10 (FR-007); slower redraw while filling in is acceptable.
- Private content on screen → passage text and crops are stored as in 003 (constitution I trade-off).

## Requirements

**Mode**

- **FR-001**: Two presentation modes exist, overlay (001) and card; the existing 001 trigger stays
  overlay.
- **FR-002**: Each mode has its own capture trigger, and a capture is shown in the mode of the
  trigger that started it; there is no in-app mode setting.
- **FR-003**: Both modes run the same capture: recognition, translation, collection and telemetry
  behave identically; only the presentation differs.

**Card**

- **FR-004**: In card mode, the result appears over the source app without bringing literacy to
  the front.
- **FR-005**: Dismissing the card leaves the source app in front, on the screen it showed.
- **FR-006**: The card lists every recognized passage in screen order: passage crop, passage text,
  its reading when the learning language has one (005 FR-005), and its translation in the native
  language (005 FR-006).
- **FR-007**: Passages are never summarized, omitted or truncated; the card shows them 10 per page,
  with previous/next controls and its position (e.g. "Page 2 of 8") when there is more than one
  page; a page scrolls when taller than the screen.
- **FR-008**: The card appears once recognition finishes, without waiting for translation.
- **FR-009**: Each passage shows a "translating" placeholder until its translation arrives, then
  the translation; a failed translation shows "no translation".
- **FR-010**: The card shows the collection summary of 003 FR-006 once collection finishes.
- **FR-011**: With no learning-language text, the card says so.
- **FR-012**: With the pack missing, the card says which pack is missing and that it is downloaded
  from literacy; the card does not run the download.
- **FR-013**: A new capture replaces a card still shown.
- **FR-014**: The card has an "Open in literacy" action that brings literacy to the front showing
  this same capture in the overlay (001), with its word sheet (001 US2), without reading or
  translating the screen again or collecting its words twice. The action stays visible while the
  card is scrolled or paged, and using it dismisses the card (owner, 2026-09-29).

**Collection & telemetry**

- **FR-015**: Card captures collect per 003 FR-001–FR-005b, including translations that arrive
  after the card is dismissed while work is still running.
- **FR-016**: Every capture's telemetry event (007 FR-001) records its mode (overlay / card) and
  its startup time: screenshot received → result first shown.

**Privacy** (amends 001 FR-006 for card mode)

- **FR-017**: The full screenshot is never written to disk or the photo library, in either mode.
- **FR-018**: In card mode the full screenshot is discarded when the next capture replaces it or
  5 minutes after capture, whichever comes first.
- **FR-019**: Nothing captured leaves the device (001 FR-007); the card only adds telemetry fields
  allowed by 007 FR-005.

literacy is not told when the card is dismissed (unlike the overlay), so "discard when the user leaves
the view" (constitution I, 001 FR-006) cannot hold in card mode; FR-018 replaces it with a time
bound, as constitution v3.0.0 principle I allows (amended 2026-09-29 to the owner's wording).

### Key Entities

- **Presentation mode**: overlay or card, set by the trigger that started the capture.
- **Card passage** (transient): crop, text, reading?, translation state (translating / translated /
  none). Lives only while the card may be shown; shown 10 per page.
- Telemetry Event (007) gains **mode** and **startup time**.

## Success Criteria

- **SC-001**: The card appears ≤ 0.5 s after the screenshot is received, for ≤ 20 passages.
- **SC-002**: In 10 of 10 card captures, dismissing the card leaves the source app in front on the
  same screen, with no further gesture.
- **SC-003**: All translations on a card are filled within 0.5 s of the overlay's time for the same
  screen (001 SC-001).
- **SC-004**: The same screen captured in each mode yields identical To Learn entries and sighting
  counts (yes/no).
- **SC-005**: A 75-passage screen shows all 75 passages across the card's pages, none truncated,
  and the card is never blank (yes/no).
- **SC-006**: 100% of pulled capture events carry a mode, and card events a startup time.
- **SC-007**: No full screenshot is ever found in app storage, and none is held longer than the
  FR-018 bound (yes/no).
- **SC-008**: With overlay mode selected, 001 and 003 device checks give the same results as
  before this feature (yes/no).
- **SC-009**: After "Open in literacy", the overlay shows the capture within 1 s and the
  capture's telemetry has one recognize step and one collect step (yes/no).

## Assumptions

- Owner preference, not a replacement: the overlay is the primary experience and stays for
  toggling, the word sheet and merge/split (001 US2, 003 US2); the card reaches them only through
  "Open in literacy" (FR-014).
- The card is read-only apart from paging, scrolling, "Open in literacy" and dismissing.
- "Open in literacy" works while the card's screenshot is still kept (FR-018); after that the card
  says the capture has expired.
- The card's crops are the same passage crops stored in sightings (003 FR-005); no new kind of data
  is persisted.
- Passage order is the same reading order 001 recognizes.
- The platform may end background work after the card is dismissed; lost translations are
  acceptable (sightings without translation per 003 FR-005b).

## Platform Notes (iOS)

- "Open in literacy" is the system's pinned confirmation button: the card intent calls
  `requestConfirmation(actionName: .open, snippetIntent:)`, so the label is the system's "Open" and
  it sits beside the dismiss button; on confirm it calls `continueInForeground` (intent modes
  background + foreground dynamic). Waiting on the confirmation also keeps the app running while
  translations fill in.
- Capture triggers: two Shortcuts, each "Take Screenshot → an App Intent": "Translate Screenshot"
  (overlay, foreground, 001) and "Translate Screenshot (Card)" (background mode, returns an
  interactive snippet via SnippetIntent, reloaded as translations arrive). The Action button runs
  one Shortcut; the other can go on Back Tap, Control Center or the Home Screen.
- The system's previous-app gesture is the swipe along the bottom edge; iOS offers no public API to
  return to the previous app, and no "◀" breadcrumb appears after an Action-button run (backlog
  `return-to-source`, 2026-09-29).
- Snippet views are archived like widgets: no ScrollView (drawn as a yellow placeholder); the
  system scrolls tall snippets. Snippets holding 30+ passages rendered blank on the iPhone 15 Pro
  Max while ~20 always showed, hence pages of 10; page controls are `Button(intent:)`.
- The background intent runs in the app's own process (~30 MB measured), not under extension
  memory limits; iOS may still stop it after the snippet shows (one 77-passage run never finished
  translating).
- iOS does not tell the app when a snippet is dismissed, hence FR-018's time bound.
- Measured 2026-09-29: snippet shown ~0.3 s after the screenshot arrived; ~6–7 s for ~20
  translations in both modes.
