# Spec 009: Capture Card (Stay in the Source App)

**Status**: Implemented · Partly met (0 of 5 stories met). The owner ran the card flows on the phone
and they passed; the matching simulator flows are not written yet.
**Depends on**: screenshot capture (the overlay and the collection rules) and telemetry.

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

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Read a screen without leaving the app (P1) · Partly met

- The result appears over the source app without bringing literacy to the front, and dismissing it
  leaves the source app in front, on the screen it showed. In 10 of 10 card captures nothing more
  than the dismissal is needed.
- The card lists every recognized passage in screen order: crop, text, reading when the language has
  one, and translation in the native language.
- Passages are never summarized, omitted or truncated. The card shows 10 per page with previous/next
  controls and its position ("Page 2 of 8") when there is more than one page; a page scrolls when
  taller than the screen. A 75-passage screen shows all 75 across the pages, and the card is never
  blank.
- A new capture replaces a card still shown.
- An "Open in literacy" action brings literacy to the front showing this same capture in the overlay
  with its word sheet, without reading or translating the screen again or collecting its words
  twice. It stays visible while the card is scrolled or paged, and using it dismisses the card. After
  it the overlay shows the capture within 1 s. That overlay shows no close button: the system's
  back-to-app control or the app switcher returns to the source app. Once the source app has been in
  front again, literacy next opens on To Learn, not on that capture. Every other way into the overlay
  keeps its close button and survives leaving and returning. For VoiceOver, which has no button to find,
  the escape gesture does what Close did.
- "Open in literacy" opens the capture its own card shows; when a newer capture has replaced that
  card or the screenshot has expired, it says so and opens nothing.
- With no learning-language text, the card says so. With translation data missing, the card says
  which is missing and that it is downloaded from literacy; the card does not run the download.

**Open:** the owner saw all of this on the phone, except the missing close button and the return to To Learn (simulator-checked only);
the other simulator flows are not written. The capture-id check for "Open in literacy" is built and
unit-tested, its simulator check not written.

### Story 2: See the card at once, with translations filling in (P1) · Partly met

- The card appears once recognition finishes, without waiting for translation. For 20 passages or
  fewer it appears within 0.5 s of the screenshot being received (311 ms measured for 19 passages).
- The first page appears once recognition finishes and that page's crops and readings are ready;
  later pages' crops and readings are prepared afterwards and never delay it. On a 75-passage screen
  the card appears within 1 s.
- Each passage shows a "translating" placeholder until its translation arrives; a failed translation
  shows "no translation". All translations are filled within 0.5 s of the overlay's time for the same
  screen.
- The card shows the collection summary once collection finishes.
- A passage whose text a re-read changes shows its new text, reading and translation on the card in
  place, on whichever page it is.

**Open:** the 75-passage timing is unmeasured; the late-page preparation and re-read redraw are built
and unit-tested, their simulator checks not written.

### Story 3: The card collects and records like the overlay (P1) · Partly met

- Both modes run the same capture: recognition, translation, collection and telemetry behave
  identically; only the presentation differs. The same screen captured in each mode yields
  identical To Learn entries and sighting counts.
- Card captures are collected like overlay captures, including translations that arrive after the
  card is dismissed while work is still running.
- Every capture's telemetry event records its mode (overlay / card) and its startup time: screenshot
  received → result first shown. 100% of pulled events carry a mode, and card events a startup time.
- The full screenshot is never written to disk or the photo library, in either mode. In card mode it
  is discarded when the next capture replaces it or 5 minutes after capture, whichever comes first
  (the app is not told when a card is dismissed, so "discard on leaving the view" cannot hold).
- Nothing captured leaves the device except as the overlay allows; the card only adds the telemetry
  fields telemetry allows.

**Open:** met on the phone; the simulator flows are not written.

### Story 4: Choose the mode per capture (P2) · Partly met

- Two presentation modes exist, overlay and card; the existing trigger stays overlay.
- Each mode has its own capture trigger, and a capture is shown in the mode of the trigger that
  started it.
- With overlay mode selected, the overlay's flows give the same results as before the card existed.

**Open:** the overlay flows run with the overlay trigger selected are not written.

### Story 5: The card stays fast and honest on busy screens (P2) · Partly met

- A page never comes back blank: when its crops would exceed the largest size measured to render, the
  page shows text, reading and translation without crops.
- The largest page size and crop payload that render on the phone are measured, and the shipped page
  size is at most half of the largest size that rendered.

**Open:** the blank-page fallback and first-page timing are built; the measurement is unmeasured
(10 per page rendered, 30+ came back blank) and needs a simulator spike.

## Edge Cases

- No learning-language text → the card says so; nothing collected.
- Translation data missing → the card shows text and readings, says the data is missing and is
  downloaded from literacy; words are still collected.
- Card dismissed before translations finish → work continues if the system allows it; translations
  that arrive are saved to sightings.
- Private content on screen → passage text and crops are stored as the overlay does.
- "Open in literacy" after the screenshot is discarded → the card says the capture has expired.

## Key Entities

- **Presentation mode**: overlay or card, set by the trigger that started the capture.
- **Card passage** (transient): crop, text, reading?, translation state (translating / translated
  / none). Lives only while the card may be shown.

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
  dismissed, hence the 5-minute bound. It may stop the background intent after the snippet shows
  (one 77-passage run never finished translating).
