# Checks

Run `tools/test.sh` (unit tests plus every simulator flow; `docs/testing.md`). Each story below lists its checks and whether they are automated yet. Nothing needs the phone: what the owner saw there is history, and phone checks are advisory.

The card is the app's own UI, so the flow starts it with `-uitest-card` and a drawn screen as the capture (the trigger is a Shortcut the app does not own). "Over the source app" means the card is presented while another app is in front: the flow launches Safari or the simulator's Settings, then the card, then dismisses it and checks the source app is in front again. The card's own times are on the simulator against the stand-in translator's fixed latency. Core logic is covered by `swift test`.

## Story 1: Read a screen without leaving the app

- Not automated (simulator): Launch Settings; start the card with `-uitest-card` and a drawn screen; read; dismiss → Card over the app, literacy not in front; lists every passage in order with crop, text, reading, translation; dismissing leaves the same screen. (seen on the phone earlier)
- Not automated (simulator): Repeat the card-over-Settings check ten times in one run → The source app is in front on the same screen every time, no extra gesture. (seen on the phone earlier)
- Not automated (simulator): Drawn screens of 12 and 75 passages → Pages of 10 with previous/next and position; all 75 shown, none truncated, never blank. (seen on the phone earlier)
- Not automated (simulator): Tap "Open in literacy" while scrolled and paged → Card closes; overlay shows the same capture with word sheet within 1 s; telemetry has one recognize and one collect step. (seen on the phone earlier)
- Not automated (simulator): Card on a drawn screen with no learning-language text → Card says so; nothing collected. (seen on the phone earlier)
- Not automated (simulator): Card with `-uitest-translator missing` → Card shows text and readings, says data is missing and is downloaded in literacy; words still collected. (seen on the phone earlier)
- Not automated (simulator): Start the card trigger while a card is shown → The new card replaces it. (seen on the phone earlier)
- Not automated (simulator): Capture screen A as a card, then screen B while A's card is still up; tap Open on A's card, then on B's; wait out the shortened expiry and tap Open again → Each Open shows its own capture or says it was replaced; after the expiry it says expired.

## Story 2: See the card at once, with translations filling in

- Not automated (simulator): Card on a ~20-passage drawn screen; time from capture to card, debug timing → ≤ 0.5 s. (seen on the phone earlier: 311 ms, 19 passages)
- Not automated (simulator): Watch the card with the stand-in translator at 30 ms per passage; one passage failing → Each passage shows "translating", then its translation, on whichever page is shown; a failed one shows "no translation". (seen on the phone earlier)
- Not automated (simulator): Time until all translations are filled, card vs overlay, same drawn screen, same stand-in → Within 0.5 s of the overlay. (seen on the phone earlier)
- Not automated (simulator): The same drawn screen once per mode from an empty list → Identical entries and sighting counts; summary shown on the card. (seen on the phone earlier)
- Not automated (simulator): Card on a 75-passage drawn screen; time from capture to card → Card ≤ 1 s with the first page filled; later pages fill in without delaying it.
- Not automated (simulator): Card on a drawn screen where a re-read changes a passage (`-uitest-reread`, as in spec 008) → The passage's text, reading and translation change in place on its page; other rows do not jump.

## Story 3: The card collects and records like the overlay

- Not automated (simulator): The same drawn screen once per mode from an empty list → Identical entries and sighting counts; summary shown on the card. (seen on the phone earlier)
- Not automated (simulator): Read the container's telemetry after captures in both modes → Every event has a mode; card events have a startup time. (seen on the phone earlier)
- Not automated (simulator): Dismiss the card before translations finish (stand-in latency raised); open the word later → The sighting has the translations that arrived. (seen on the phone earlier)
- Not automated (simulator): Run the stored-image scan after captures; wait 5 minutes (the expiry is a setting the flow shortens with `-uitest-card-expiry 5`) and tap "Open in literacy" → No full screenshot on disk or in the photo library; the card says the capture expired. (seen on the phone earlier)

## Story 4: Choose the mode per capture

- Not automated (simulator): Launch Settings; start the card with `-uitest-card` and a drawn screen; read; dismiss → Card over the app, literacy not in front; lists every passage in order with crop, text, reading, translation; dismissing leaves the same screen. (seen on the phone earlier)
- Not automated (simulator): Run the capture flows with the overlay trigger selected → Same results as before the card existed. (the capture flows are the overlay's checks)

## Story 5: The card stays fast and honest on busy screens

- Not automated (simulator): Card spike with the drawn 75-passage screen: raise the page and crop size step by step until a page is blank; then run the shipped size → The limit is recorded in `research.md`; the shipped size is at most half of it; a page over the payload shows text without crops, never blank. The simulator's limit stands in for the phone's: record both if the owner measures it. (the card is shown by a system surface the simulator may size differently; if it does not blank, the shipped size is held by a unit test on the payload size)
