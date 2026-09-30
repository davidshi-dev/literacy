# Tasks 009: Capture Card

Only open tasks remain; the card is built and its device checks D1–D14 passed.

- [ ] T001 ⚑ D15: run the overlay's own Phone checks (SC-008).
- [ ] T002 FR-020, SC-010: `CaptureCard.show` returns once recognition has finished and the first page's crops and readings are prepared (`canShow` no longer needs every passage's); later pages prepare in the background and redraw. Test the session's prepared-per-page order in `CaptureSessionTests`.
- [ ] T003 SC-011, FR-021: spike on the phone to find why 30+ passages came back blank (archived snippet size with the crops, passage count, redraw rate?) and record the largest size that renders in `research.md`; then set the page size and crop size from it, and make a page that would exceed the payload drop its crops instead of going blank.
- [ ] T004 FR-022: replace `CaptureCard.shared`'s single session with the card's own capture id: the snippet and its Open and page intents carry the id, and an id that is no longer current says it was replaced or expired. Test the id check in `CaptureRouter`/`CaptureCard` logic where the kit can hold it.
- [ ] T005 FR-023: the card redraws a re-read's changed passage in place (same coalesced redraw, same page).
- [ ] T006 ⚑ Run device checks D16–D19 in `quickstart.md`; record results. Never mark one passed without running it.
