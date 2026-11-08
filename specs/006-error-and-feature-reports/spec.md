# Spec 006: Error and Feature Reports

**Status**: Approved · Partly met (0 of 4 stories met). Filing, listing, the captured views and text,
delivery to the server and the repository, image retention and the daily limit are built and checked
without the network; the wired pull is still in use. Not done: the deployed Worker with live checks, the
1-minute and 20-trial targets, the 100 ms target, and simulator checks for filing and the list.
**Depends on**: telemetry (recent telemetry is attached to a report; the server and how sending
works).

A user can file a bug report or a feature idea from any screen, with the context needed to act
on it already attached. A saved report is sent on its own and becomes an issue in the project's
private repository, so the owner triages it there with no cable or script. Reports are held on the
phone until the server confirms receipt; a wired pull tool is the interim route. Word reports, filed
from the word sheet and To Learn, are defined in recognition quality and delivered like the others.

**Decisions** (owner): a report always carries the translated view, the untranslated view and the
text of the capture, and the form only tells the user what is attached; a network connection is the
normal case when submitting, and being offline is a temporary gap to ride out, not a mode to design
for; the phone has no backup exclusion or age cap for reports. Each report becomes one issue in the
project's private repository, created by the owner's server so the app never holds a repository
credential, with its images shown inline from the owner's server through unguessable links and
never committed to the repository; a bug or feature report's images are deleted from the server 30
days after the issue is closed, a word report's are kept.
Reports come from every install, and nobody can remove an attachment: the form lists what goes and
filing is voluntary. A reporter gives no contact details and hears nothing back; the app never learns
what became of a report. What the user voluntarily submits is exempt from keeping captured content
on-device.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Report a bug or idea from any screen (P2) · Partly met

The user taps Report, picks Bug or Feature, describes it (plus the expected result for a bug), and
saves; if a capture is showing, its views and its text go with the report.

- A Report entry point is on the translated view and the To Learn list.
- Fields: kind (bug or feature), description (required), expected result (bugs). Date, screen name
  and app version/build are added automatically. The description and the expected result take at
  most 2,000 characters each; a counter shows as the limit nears and typing stops at it. A report
  attaches at most the last 20 telemetry lines, so every report fits in one issue.
- When a capture is showing, the report always carries the translated view, the original screenshot
  and the capture's text as they were when Report was tapped; the form lists them and warns they may
  show private content. With no capture showing there are no images or text.
- The capture's text is every recognized passage's text and translation, marked kept or rejected,
  with each kept passage's word breakdown: every word with its reading aid and definition. A passage
  still without a translation is included without one.
- An in-app list reads and deletes reports, and edits those not yet sent, each marked waiting, sent
  or failed.
- Targets: filing takes under 30 s; a report filed with a capture showing carries all three
  attachments with nothing typed and the form lists them before saving.

**Open:**
- Built and seen on the phone; the simulator checks for the attachments and the form are not written.
- The list's waiting, sent and failed states are built and one flow covers waiting then sent; failed and
  Retry have no simulator check yet.
- Filing time is unmeasured.

### Story 2: Reports carry their technical context (P2) · Partly met

- Filing attaches recent telemetry, copied so the report stays meaningful after the telemetry is
  evicted. A report filed after a failing capture includes that capture's telemetry with nothing typed.
- Telemetry that is empty or unreadable files the report without telemetry.

**Open:** built and seen on the phone; the simulator check is not written.

### Story 3: A filed report becomes an issue (P1) · Partly met

A user saves, and the owner later finds the issue with its images, telemetry and capture text in
the repository.

- A saved report is sent to the owner's server automatically when the phone is online, with no user
  action; it waits, retries and is never doubled as telemetry describes for everything the phone
  sends.
- Unsent reports are never evicted to make room. After confirmed receipt, a report's images, capture
  text and telemetry are removed from the phone; its kind, description and date stay, marked sent.
- A report the server rejects is marked failed in the list with the server's reason, recorded as a
  telemetry error, and not sent again until the user retries or edits it.
- The server confirms a report once it holds it durably, then opens its issue within 5 minutes,
  retrying until it succeeds; a retry never opens a second issue. Retrying stops when GitHub refuses
  the report itself (bad request, unprocessable): the server records the refusal on the stored
  report and does not try again, and the phone still sees the report as delivered. The server
  rejects a report over these limits with a reason the phone shows.
- Each report becomes exactly one issue in the project's private repository, titled from its kind
  and the first line of its description, and labelled with its kind (bug, feature or word) and as
  filed from the app.
- The issue body holds the description, expected result, screen, app version and build, the
  telemetry snapshot, the capture's passages, and the translated view and original screenshot shown
  inline; neither image is committed to the repository.
- The server deletes a bug or feature report's images 30 days after its issue is closed, and the
  issue then shows that they were removed; word reports keep theirs for the recognition backtest.
- The server opens at most 20 issues per install per day; a report past that is refused, stays
  waiting on the phone, and is retried the next day.
- Reports are the only place a captured screenshot or recognized text may leave the phone, only when
  attached as in Story 1, and only to the owner's server and the issue it opens.
- Until delivery is built, a tool copies all reports (with images) off the phone over a wired
  connection without foregrounding the app, and tells the phone which were copied so it removes
  them as after receipt.
- Targets: online, 95% of reports appear as issues within 1 minute of saving over 20 trials; a report
  filed offline appears within 1 minute of the connection returning, with none lost in 20 trials that
  include a force-quit; no duplicate issues across 20 sends whose confirmation was dropped; no report
  images remain on the phone once sent; the owner can triage a report from its issue alone (yes/no);
  the 21st report from one install in a day opens no issue and the first 20 do; a bug report's images
  return 404 from 30 days after its issue is closed, and a word report's do not.

**Open:** built and checked without the network: the phone's upload, sent and failed states, the Worker's
storage, issue creation, retry, image links, retention and daily limit, and a simulator flow in which a
report filed offline survives a force-quit and arrives once with its images deleted afterwards. Not done:
the deployed Worker with its GitHub token, the 1-minute and 20-trial targets against it, live checks of
the issue and its inline images, and removing the wired pull.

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
- A report is deleted in the app before it is sent → it is never sent; after → the issue stays.
- A report is too large for the server → it is rejected and marked failed (Story 3).
- The repository host is down → the server keeps the report and opens the issue later.
- A report is refused for the daily limit → it shows as waiting, not failed, and goes next day.

## Key Entities

- **Report**: id, created date, kind, description, expected result?, screen, app version,
  telemetry snapshot, translated image?, original image?, captured passages?, delivery state
  (waiting / sent / failed, with the server's reason).

## Assumptions

- Every install can file reports, the owner's and everyone else's. There is no account; the form's
  list of attachments is the disclosure, and telemetry's "what is sent" screen repeats it.
- The repository is private, and its issue list is where reports are triaged.
- A report carries no contact details, and the list never shows an issue's state beyond waiting, sent or
  failed.
- A report's text and metadata stay on the server with its issue; only its images expire.
- Until delivery is built, the wired pull is the only route; the pull tool is removed once it is.
- A build with no server set up sends nothing: reports stay on the phone, waiting.
- The report list is available in every build.

## Platform Notes (iOS)

- Pull tool: `tools/pull_feedback.sh` over USB via `xcrun devicectl`. `backlog/inbox/` may hold
  private images and is gitignored.
- Reports are stored in `Documents/Feedback/` (JSON plus images).
- The server is the Cloudflare Worker described by telemetry; it holds the GitHub credential as a
  secret. GitHub has no public API for issue attachments, so the images are served from R2.
