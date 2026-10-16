# Tasks 009: Capture Card

Only open tasks remain; the card is built; the owner saw the card checks pass on the phone and they are Sim checks now, not automated yet.

- [x] Story 1 (#11): the overlay opened from "Open in literacy" has no close button (`CaptureRouter.Capture.fromCard`, `TranslatedScreenView(showsClose:)`), VoiceOver escape closes it; `CaptureCardFlowsUITests` covers it and an overlay that keeps Close.
- [ ] Run the capture flows with the overlay trigger selected (Story 4).
- [x] Story 2: `CaptureCard.show` returns once recognition has finished and the first page's crops and readings are prepared (`canShow` no longer needs every passage's); later pages prepare in the background and redraw. Test the session's prepared-per-page order in `CaptureSessionTests`.
- [ ] Story 5: spike on the simulator to find why 30+ passages came back blank on the phone (archived snippet size with the crops, passage count, redraw rate?) and record the largest size that renders in `research.md`; then set the page size and crop size from it, and make a page that would exceed the payload drop its crops instead of going blank.
- [x] Story 1: replace `CaptureCard.shared`'s single session with the card's own capture id: the snippet and its Open and page intents carry the id, and an id that is no longer current says it was replaced or expired. Test the id check in `CaptureRouter`/`CaptureCard` logic where the kit can hold it.
- [x] Story 2: the card redraws a re-read's changed passage in place (same coalesced redraw, same page).
- [x] Story 1 (#11): after the source app was in front, a capture opened from the card is cleared so literacy opens on To Learn (`CaptureRouter.sceneWentToBackground`/`sceneBecameActive`, driven by `scenePhase` in `RootView`); `CaptureCardFlowsUITests` test02 covers it, the word listed once, and an overlay opened another way surviving the round trip.
- [ ] Write and run every Sim check (see "Checks still to automate" below); record results. Never mark one passed without running it.

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Stories 1, 4] Simulator: Launch Settings; start the card with `-uitest-card` and a drawn screen; read; dismiss → Card over the app, literacy not in front; lists every passage in order with crop, text, reading, translation; dismissing leaves the same screen. (seen on the phone earlier)
- [ ] [Story 1] Simulator: Repeat the card-over-Settings check ten times in one run → The source app is in front on the same screen every time, no extra gesture. (seen on the phone earlier)
- [ ] [Story 1] Simulator: Drawn screens of 12 and 75 passages → Pages of 10 with previous/next and position; all 75 shown, none truncated, never blank. (seen on the phone earlier)
- [ ] [Story 1] Simulator: Tap "Open in literacy" while scrolled and paged → Card closes; overlay shows the same capture with word sheet within 1 s; telemetry has one recognize and one collect step. (seen on the phone earlier)
- [ ] [Story 1] Simulator: Card on a drawn screen with no learning-language text → Card says so; nothing collected. (seen on the phone earlier)
- [ ] [Story 1] Simulator: Card with `-uitest-translator missing` → Card shows text and readings, says data is missing and is downloaded in literacy; words still collected. (seen on the phone earlier)
- [ ] [Story 1] Simulator: Start the card trigger while a card is shown → The new card replaces it. (seen on the phone earlier)
- [ ] [Story 1] Simulator: Capture screen A as a card, then screen B while A's card is still up; tap Open on A's card, then on B's; wait out the shortened expiry and tap Open again → Each Open shows its own capture or says it was replaced; after the expiry it says expired.
- [ ] [Story 2] Simulator: Card on a ~20-passage drawn screen; time from capture to card, debug timing → ≤ 0.5 s. (seen on the phone earlier: 311 ms, 19 passages)
- [ ] [Story 2] Simulator: Watch the card with the stand-in translator at 30 ms per passage; one passage failing → Each passage shows "translating", then its translation, on whichever page is shown; a failed one shows "no translation". (seen on the phone earlier)
- [ ] [Story 2] Simulator: Time until all translations are filled, card vs overlay, same drawn screen, same stand-in → Within 0.5 s of the overlay. (seen on the phone earlier)
- [ ] [Stories 2, 3] Simulator: The same drawn screen once per mode from an empty list → Identical entries and sighting counts; summary shown on the card. (seen on the phone earlier)
- [ ] [Story 2] Simulator: Card on a 75-passage drawn screen; time from capture to card → Card ≤ 1 s with the first page filled; later pages fill in without delaying it.
- [ ] [Story 2] Simulator: Card on a drawn screen where a re-read changes a passage (`-uitest-reread`, as in spec 008) → The passage's text, reading and translation change in place on its page; other rows do not jump.
- [ ] [Story 3] Simulator: Read the container's telemetry after captures in both modes → Every event has a mode; card events have a startup time. (seen on the phone earlier)
- [ ] [Story 3] Simulator: Dismiss the card before translations finish (stand-in latency raised); open the word later → The sighting has the translations that arrived. (seen on the phone earlier)
- [ ] [Story 3] Simulator: Run the stored-image scan after captures; wait 5 minutes (the expiry is a setting the flow shortens with `-uitest-card-expiry 5`) and tap "Open in literacy" → No full screenshot on disk or in the photo library; the card says the capture expired. (seen on the phone earlier)
- [ ] [Story 4] Simulator: Run the capture flows with the overlay trigger selected → Same results as before the card existed. (the capture flows are the overlay's checks)
- [ ] [Story 5] Simulator: Card spike with the drawn 75-passage screen: raise the page and crop size step by step until a page is blank; then run the shipped size → The limit is recorded in `research.md`; the shipped size is at most half of it; a page over the payload shows text without crops, never blank. The simulator's limit stands in for the phone's: record both if the owner measures it. (the card is shown by a system surface the simulator may size differently; if it does not blank, the shipped size is held by a unit test on the payload size)
