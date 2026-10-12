# Spec 006: Error and Feature Reports

**Status**: Approved · Partly met (0 of 4 stories met). Filing, listing, the captured views and text,
and the wired pull are built and passed the owner's phone check; their simulator checks are not
written. Automatic delivery waits for the server spec.
**Depends on**: telemetry (recent telemetry is attached to a report).

The owner can file a bug report or a feature idea from any screen, with the context needed to act
on it already attached. Reports are held on the phone until they reach the owner: automatically
when the phone is online, staged on the phone until then. A wired pull tool is the interim route.
Word reports, filed from the word sheet and To Learn, are defined in recognition quality and
delivered like the others.

**Decisions** (owner): a report always carries the translated view, the untranslated view and the
text of the capture, and the form only tells the user what is attached; a network connection is the
normal case when submitting, and being offline is a temporary gap to ride out, not a mode to design
for. Reports are delivered as soon as the phone is online, so the server spec handles retention: the
phone has no backup exclusion or age cap.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Report a bug or idea from any screen (P2) · Partly met

The owner taps Report, picks Bug or Feature, describes it (plus the expected result for a bug), and
saves; if a capture is showing, its views and its text go with the report.

- A Report entry point is on the translated view and the To Learn list.
- Fields: kind (bug or feature), description (required), expected result (bugs). Date, screen name
  and app version/build are added automatically.
- When a capture is showing, the report always carries the translated view, the original screenshot
  and the capture's text as they were when Report was tapped; the form lists them and warns they may
  show private content. With no capture showing there are no images or text.
- The capture's text is every recognized passage's text and translation, marked kept or rejected,
  with each kept passage's word breakdown: every word with its reading aid and definition. A passage
  still without a translation is included without one.
- An in-app list reads and deletes reports, and edits those not yet sent, each marked waiting or
  sent.
- Targets: filing takes under 30 s; a report filed with a capture showing carries all three
  attachments with nothing typed and the form lists them before saving.

**Open:**
- Built and seen on the phone; the simulator checks for the attachments and the form are not written.
- The list shows "pulled", not "sent", until delivery exists.
- Filing time is unmeasured.

### Story 2: Reports carry their technical context (P2) · Partly met

- Filing attaches recent telemetry, copied so the report stays meaningful after the telemetry is
  evicted. A report filed after a failing capture includes that capture's telemetry with nothing typed.
- Telemetry that is empty or unreadable files the report without telemetry.

**Open:** built and seen on the phone; the simulator check is not written.

### Story 3: Reports reach the owner (P2) · Partly met

- Until automatic delivery exists, a tool copies all reports (with images) off the phone over a
  wired connection without foregrounding the app, adds each to the backlog list without duplicates,
  and tells the phone which were copied so it deletes their images and marks them sent.
- Reports are the only place a captured screenshot or recognized text may leave the phone, and only
  when attached by the owner as above.
- A saved report is sent to the owner's server automatically when the phone is online.
- When offline, unsent reports stay on the phone, survive relaunch and force-quit, and are retried
  when the connection returns and when the app opens. Unsent reports are never evicted to make room.
- Sending is idempotent: a report sent twice arrives once. After confirmed receipt, a report's images
  and data are removed from the phone and it is marked sent.
- Targets: online, a report arrives within 1 minute of saving; one filed offline arrives within 1
  minute of the connection returning, with none lost in 20 trials that include a force-quit; no
  duplicates across 20 sends whose confirmation was dropped; no report images remain on the phone
  after delivery.

**Open:** the wired pull is built and seen on the phone. Automatic delivery, the sent state and
every target above are not built; they wait for the server spec.

### Story 4: Reporting never slows the screen (P2) · Partly met

- Tapping Report, or a passage to open its word sheet, opens the form or sheet at once; the
  translated view and original are kept as they were at the tap and encoded for the report after it
  is open, off the UI thread, and recent telemetry is read the same way.
- On a 70-passage capture with 700 stored telemetry events, the form and a passage's word sheet open
  within 100 ms of the tap.

**Open:** built; the 100 ms is unmeasured and the simulator check is not written.

## Edge Cases

- Empty description → Save disabled.
- A report is edited after it was sent → not allowed; file a new one.
- Server unreachable for a long time → reports stay until sent and are never dropped to make room.

## Key Entities

- **Report**: id, created date, kind, description, expected result?, screen, app version,
  telemetry snapshot, translated image?, original image?, captured passages?, delivery state
  (waiting / sent).

## Assumptions

- Sole owner/developer; no consent UI.
- The server, its API, retention and authentication are specified separately, and that spec amends
  constitution principle I where needed. Until then the wired pull is the only route.
- The report list is available in every build.

## Platform Notes (iOS)

- Pull tools: `tools/pull_feedback.sh` (with `tools/backlog.py`) over USB via `xcrun devicectl`.
  `backlog/inbox/` may hold private images and is gitignored; `docs/backlog.md` is committed.
- Reports are stored in `Documents/Feedback/` (JSON plus images).
- Automatic delivery needs a background-capable upload so reports send when the app isn't open.
