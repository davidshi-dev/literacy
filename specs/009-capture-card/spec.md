# Spec 009: Capture Card (Stay in the Source App)

**Status**: Implemented · the owner ran D1–D14 on the phone; they are Sim checks now (`quickstart.md`), not automated yet, and D15 needs the overlay's flows. FR-020–FR-023 and SC-010–SC-011 are planned (owner-approved, not built).
**Depends on**: 001-screenshot-translate-and-capture (overlay and collection),
007-telemetry-logging.

A second way to show a capture: a card over the source app, so dismissing it leaves the user where
they were, with no system "previous app" gesture. The overlay stays the primary, fuller view; the
card is a lightweight alternative the user picks per capture.

**Decisions** (owner):
- The user picks the mode with a separate capture trigger for each; there is no in-app setting.
- The card shows every passage in full (crop, text, reading, translation). A summary or first-N
  layout, and a full screenshot with overlay, were rejected.
- The card appears as soon as text is read and fills in translations as they arrive; waiting for
  all of them (~6–7 s for ~20 passages) was rejected as too slow. Choppy redraw while filling in
  is acceptable.
- The card offers "Open in literacy", since the overlay is the better translation view.
- Its full screenshot is kept until the next capture replaces it or 5 minutes pass, whichever
  comes first.
- Passages are paged 10 at a time because a card of 30+ passages came back blank on the device;
  text stays full and untruncated.

## User Stories

- **US1 (P1) Read a screen without leaving the app**: FR-004–FR-007, FR-013, FR-014.
- **US2 (P1) See the card at once, translations fill in**: FR-008, FR-009.
- **US3 (P1) Same collection and telemetry as the overlay**: FR-003, FR-015, FR-016.
- **US4 (P2) Choose the mode per capture**: FR-001, FR-002.
- **US5 (P2) The card stays fast and honest on busy screens**: FR-020–FR-023.

## Edge Cases

- No learning-language text → the card says so; nothing collected.
- Translation data missing → the card shows text and readings, says the data is missing and is
  downloaded from literacy; words are still collected.
- Card dismissed before translations finish → work continues if the system allows it; translations
  that arrive are saved to sightings.
- Private content on screen → passage text and crops are stored as the overlay does.
- "Open in literacy" after the screenshot is discarded → the card says the capture has expired (FR-022).

## Requirements

Status: **Met** = verified by a passed test, simulator check.

| ID | Requirement | Status |
|---|---|---|
| FR-001 | Two presentation modes exist, overlay and card; the existing trigger stays overlay. | Met (D15) |
| FR-002 | Each mode has its own capture trigger, and a capture is shown in the mode of the trigger that started it. | Met (D1) |
| FR-003 | Both modes run the same capture: recognition, translation, collection and telemetry behave identically; only the presentation differs. | Met (D8) |
| FR-004 | In card mode, the result appears over the source app without bringing literacy to the front. | Met (D1) |
| FR-005 | Dismissing the card leaves the source app in front, on the screen it showed. | Met (D1) |
| FR-006 | The card lists every recognized passage in screen order: crop, text, reading when the language has one, and translation in the native language. | Met (D1) |
| FR-007 | Passages are never summarized, omitted or truncated; the card shows 10 per page with previous/next controls and its position ("Page 2 of 8") when there is more than one page; a page scrolls when taller than the screen. | Met (D6) |
| FR-008 | The card appears once recognition finishes, without waiting for translation. | Met (D3) |
| FR-009 | Each passage shows a "translating" placeholder until its translation arrives; a failed translation shows "no translation". | Met (D4) |
| FR-010 | The card shows the collection summary once collection finishes. | Met (D8) |
| FR-011 | With no learning-language text, the card says so. | Met (D10) |
| FR-012 | With translation data missing, the card says which is missing and that it is downloaded from literacy; the card does not run the download. | Met (D11) |
| FR-013 | A new capture replaces a card still shown. | Met (D12) |
| FR-014 | An "Open in literacy" action brings literacy to the front showing this same capture in the overlay with its word sheet, without reading or translating the screen again or collecting its words twice. It stays visible while the card is scrolled or paged, and using it dismisses the card. | Met (D7) |
| FR-015 | Card captures are collected like overlay captures, including translations that arrive after the card is dismissed while work is still running. | Met (D13) |
| FR-016 | Every capture's telemetry event records its mode (overlay / card) and its startup time: screenshot received → result first shown. | Met (D9) |
| FR-017 | The full screenshot is never written to disk or the photo library, in either mode. | Met (D14) |
| FR-018 | In card mode the full screenshot is discarded when the next capture replaces it or 5 minutes after capture, whichever comes first (the app is not told when a card is dismissed, so "discard on leaving the view" cannot hold). | Met (D14) |
| FR-019 | Nothing captured leaves the device except as the overlay allows; the card only adds the telemetry fields telemetry allows. | Met (D14) |
| FR-020 | The card's first page appears once recognition finishes and that page's crops and readings are ready; later pages' crops and readings are prepared afterwards and never delay it. | Planned (D16) |
| FR-021 | A page never comes back blank: when its crops would exceed the largest size measured to render (SC-011), the page shows text, reading and translation without crops. | Planned (D17) |
| FR-022 | "Open in literacy" opens the capture its own card shows; when a newer capture has replaced that card or the screenshot has expired, it says so and opens nothing. | Planned (D18) |
| FR-023 | A passage whose text a re-read changes (008-recognition-quality FR-026) shows its new text, reading and translation on the card in place, on whichever page it is. | Planned (D19) |

### Key Entities

- **Presentation mode**: overlay or card, set by the trigger that started the capture.
- **Card passage** (transient): crop, text, reading?, translation state (translating / translated
  / none). Lives only while the card may be shown.

## Success Criteria

| ID | Criterion | Status |
|---|---|---|
| SC-001 | The card appears ≤ 0.5 s after the screenshot is received, for ≤ 20 passages. | Met (D3): 311 ms, 19 passages |
| SC-002 | In 10 of 10 card captures, dismissing the card leaves the source app in front on the same screen, with no further gesture. | Met (D2) |
| SC-003 | All translations on a card are filled within 0.5 s of the overlay's time for the same screen. | Met (D5) |
| SC-004 | The same screen captured in each mode yields identical To Learn entries and sighting counts. | Met (D8) |
| SC-005 | A 75-passage screen shows all 75 passages across the card's pages, none truncated, and the card is never blank. | Met (D6) |
| SC-006 | 100% of pulled capture events carry a mode, and card events a startup time. | Met (D9) |
| SC-007 | No full screenshot is found in app storage, and none is held longer than FR-018's bound. | Met (D14) |
| SC-008 | With overlay mode selected, the overlay's flows give the same results as before the card existed. | Open (D15) |
| SC-009 | After "Open in literacy", the overlay shows the capture within 1 s and the capture's telemetry has one recognize step and one collect step. | Met (D7) |
| SC-010 | On the 75-passage screen of SC-005, the card appears ≤ 1 s after the screenshot is received. | Planned (D16), unmeasured: 311 ms for 19 passages (SC-001) |
| SC-011 | The largest page size and crop payload that render on the phone are measured, and the shipped page size is at most half of the largest size that rendered. | Planned (D17), unmeasured: 10 per page rendered, 30+ came back blank |

## Assumptions

- The card is read-only apart from paging, scrolling, "Open in literacy" and dismissing; toggling,
  the word sheet and merge/split are reached only through the overlay.
- The card's crops are the passage crops stored in sightings; no new data is persisted.
- The platform may end background work after the card is dismissed; lost translations are
  acceptable (sightings without translation).

## Platform Notes (iOS)

- Triggers: two Shortcuts, each "Take Screenshot → an App Intent": "Translate Screenshot"
  (overlay, foreground) and "Translate Screenshot (Card)" (background mode, returns an interactive
  snippet via SnippetIntent, reloaded as translations arrive). The Action button runs one
  Shortcut; the other can go on Back Tap, Control Center or the Home Screen.
- "Open in literacy" is the system's pinned confirmation button: the card intent calls
  `requestConfirmation(actionName: .open, snippetIntent:)`, so its label is the system's "Open"; on
  confirm it calls `continueInForeground`. Waiting on the confirmation also keeps the app running
  while translations fill in.
- Snippet views are archived like widgets: no ScrollView (drawn as a yellow placeholder); the
  system scrolls tall snippets. Page controls are `Button(intent:)`.
- iOS gives no public API to return to the previous app and does not tell the app when a snippet is
  dismissed, hence FR-018's time bound. It may stop the background intent after the snippet shows
  (one 77-passage run never finished translating).
