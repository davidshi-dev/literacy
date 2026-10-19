# Tasks

Filing, listing, telemetry and the wired pull are done.

- [ ] ⚑ Time filing a report (R3, Story 1)
- [ ] The sent state (Story 1) and delivery (Story 3): the "Delivery and issues" section below.
- [x] Failing tests in `FeedbackStoreTests`: a report saves an original and a translated view
  and passages, both images are deleted with the report and when pulled, an old report without them
  still decodes (Story 1).
- [x] `CapturedPassage`/`CapturedWord` (Codable), `FeedbackReport.passages` and
  `hasTranslatedView`, `FeedbackStore.add(_:attachment:translatedView:)` and
  `translatedView(for:)`, until the tests below pass.
- [x] Failing tests in `CaptureSessionTests`: `reportContent()` lists every passage with
  translation, kept or rejection reason, words with readings and definitions for kept ones, and the
  original as PNG (Story 1); then implement it.
- [x] `WordReporter.file` also saves passages and the translated view (Story 1): failing test in
  `WordReporterTests`, then implement.
- [x] App: `ReportButton` takes the `CaptureSession`; no attach toggle; the form lists the three
  attachments; no capture → no images or text. `ReportsListView` shows both images. The word sheet
  files with the same content; `TranslatedScreenView` snapshots the translated view when a passage
  is tapped.
- [ ] Sim checks R5–R7 (see "Checks still to automate" below). Never mark one passed
  without running it.

**Speed** (Story 4)

- [x] Story 4: `ReportButton.snapshot()` and `Crop.png(image)` stop encoding PNGs on the main thread: keep the rendered image (or the `CGImage`) at the tap, open the form or word sheet, and encode in a detached task when saving; `TranslatedScreenView` does the same for the passage tap. Test the encode is not on the main actor and that the saved PNG still equals the view at the tap.
- [x] Story 4: telemetry snapshot for a report is read through 007-telemetry-logging Story 3, off the UI thread.
- [x] Removed with Story 3 (no backup exclusion or age cap; delivery replaces retention).
- [ ] Sim check R8 (see "Checks still to automate" below); record results.

## Checks still to automate

Each is a check written as a simulator flow, unit test or Mac run (stand-ins in `docs/testing.md`). Never mark one done without running it.

- [ ] [Stories 1, 2] Simulator: File a bug right after a drawn capture, typing nothing technical; read the report from the container → The report's telemetry shows that capture's event. (done on the phone; simulator check not written yet)
- [ ] [Stories 1, 3] Simulator + Mac: File a bug (with expected result) and a feature, one with the screen attached and one without; run `pull_feedback.sh` against the simulator's container → Both copied into `backlog/inbox/` without duplicates; images deleted from the container; both marked sent. (done on the phone; simulator check not written yet)
- [ ] [Story 1] Simulator: Time filing from tapping Report to saved, scripted → < 30 s (the form needs no technical input).
- [ ] [Story 1] Simulator + Mac: File a bug from a drawn capture; pull from the container → The form lists the translated view, the original and the passages, with no way to remove them; the pull holds `<id>.png`, `<id>-translated.png` and the passages in the JSON, each with translation and words.
- [ ] [Story 1] Simulator + Mac: File a word report from a capture's word sheet; pull → It carries the same three items.
- [ ] [Story 1] Simulator + Mac: File a bug from the To Learn list; pull → No images and no passages.
- [ ] [Story 1] Simulator: Open Reports; read, delete, edit an unpulled one → All work. (done on the phone; simulator check not written yet)
- [ ] [Story 4] Simulator: Seed a 70-passage capture and ~700 telemetry events (`-uitest-seed`), tap a passage, then Report → The word sheet and the form open ≤ 100 ms after the tap (timed in the flow, translator latency excluded); saved images show the view as it was at the tap.

**Delivery and issues** (Stories 1 and 3; and `008-recognition-quality` Story 3). Needs the setup and
foundational delivery tasks in `007-telemetry-logging/tasks.md` (queue, transport, server skeleton).
LiteracyKit code test-first.

*On the phone*

- [x] [Story 3] Failing tests in `FeedbackStoreTests`: `markSent(ids)` deletes `<id>.png` and `<id>-translated.png`, clears `passages` and `telemetry`, sets `sent`, keeps `kind`, `description`, `createdAt`; `applyPulledManifest` does the same through `markSent`; a stored report with `"pulled": true` decodes with `sent == true`; `unsent()` lists reports with `sent == false`, oldest first (R4).
- [x] [Story 3] Implement them in `Packages/LiteracyKit/Sources/LiteracyKit/Feedback/FeedbackStore.swift` (`pulled` renamed `sent`, decoding the old key; `telemetry` becomes `var`).
- [x] [Story 3] Failing tests in `DeliveryQueueTests`: `pending()` also yields one item per unsent report, after telemetry; its body is `multipart/form-data` with parts `report` (the JSON as stored), `original` and `translated` (only when present); `confirm` calls `markSent`; `requeue(report id)` cancels an in-flight upload for it (the fake transport records the cancel) and returns the new version on the next `pending()` (R1).
- [x] [Story 3] Failing tests, then a rejected report: a reply of 400 or 413 marks it `failed` with the reply's `error` text, records one telemetry error entry, and `pending()` skips it until `retry(id)` or an edit; 401, 5xx and network errors leave it waiting. Deleting a report cancels its upload in flight.
- [x] [Story 3] Implement them: `DeliveryQueue` takes the `FeedbackStore`; `DeliveryItem` gains the report kind; `Delivery/Multipart.swift` builds the body; `BackgroundTransport` posts reports to `/v1/reports` and implements `cancel(id)`.
- [x] [P] [Story 1] App: `ReportsListView` shows "Waiting", "Sent" or "Failed" with the server's reason and a Retry button (replacing "Pulled"); `ReportButton`'s note reads "These are always included and may show private content. They stay on this iPhone until the report is sent, then they're deleted."; saving or editing a report calls `DeliveryQueue.requeue` and `flush()` off the main actor; editing is offered while waiting or failed.

*On the server*

- [x] [Story 3] Failing tests in `server/test/reports.test.ts` (stand-in GitHub via `fetchMock`): a multipart post stores `reports/<id>/report.json`, `original.png`, `translated.png` with metadata `installID`, `receivedAt`, a 128-bit hex `token`, and replies 200 before GitHub is called; posting the same id again replies 200 and stores nothing; a body without a `report` part, a report that doesn't decode or a non-PNG image part → 400 with an `error` reason; a body over 25 MB → 413.
- [x] [Story 3] Implement them in `server/src/reports.ts`, opening the issue in `ctx.waitUntil`.
- [x] [Story 3] Failing tests in `server/test/issue.test.ts`: title `Bug: ` / `Feature: ` + the description's first line, or `Word: <word> (<mistake>)`, at most 80 characters cut at a word with `…`; a missing label is created once ("already exists" ignored); labels the kind and `from-app`; body holds the description, expected result, screen, app version, filed date, the telemetry snapshot as a list, both images as `![…](<origin>/v1/files/<id>/<token>/original.png)` and `…/translated.png` when present, the passages in a collapsed `<details>` or a link to `…/passages.json` past 60,000 characters, and `<!-- report:<id> -->`; the issue number is saved to the report's metadata.
- [x] [Story 3] Implement them in `server/src/issue.ts`, using the `GITHUB_TOKEN` secret against `davidshi96/literacy` (`GITHUB_REPO` var in `wrangler.toml`).
- [x] [Story 3] Failing tests, then `server/src/files.ts`: `GET /v1/files/<id>/<token>/<name>` serves `original.png`, `translated.png` or `passages.json` from R2 only when the token matches (404 otherwise, the same response for a wrong id or token); no install key needed, since GitHub's image proxy fetches it (R3).
- [x] [Story 3] Failing tests, then the retry: a `scheduled` handler (cron `*/5 * * * *` in `wrangler.toml`) finds reports stored more than 2 minutes ago without an issue number and opens at most 20 per run, oldest first; a 401 or 403 from GitHub leaves the report for the next run; before creating, it lists issues labelled `from-app` updated since `receivedAt` and adopts one whose body has the marker; tests: GitHub down on the first call → the cron run opens it; a first call that created the issue but whose number was never saved → the cron adopts it, no second issue (R2).
- [x] [Story 3] Failing tests, then `server/src/owner.ts`: `GET /v1/word-reports?since=<ISO date>` lists word report ids and dates; `GET /v1/word-reports/<id>` returns the stored report as multipart; both need `Authorization: Bearer <OWNER_KEY>`; an install key, a wrong key or none → 401 (R5).
- [ ] [Story 3] `BacktestTests.runsEveryPulledReport`: before the run, with `LITERACY_API_URL` and `LITERACY_OWNER_KEY` in the environment, download the word reports not yet in `backlog/inbox/` as `<id>.json` and `<id>.png`; without them or offline, replay what is there and print why; test the download step with a `URLProtocol` stub (`008-recognition-quality` Story 3). The test is enabled when the inbox has cases or the variables are set.

*Retention and limits*

- [x] [Story 3] Failing tests in `server/test/retention.test.ts` (stand-in GitHub): the cron records `closedAt` for a report whose issue is closed; images of a report closed more than 30 days ago are deleted from R2 and its files route answers 404; the issue gets one comment saying the images were removed; a reopened issue's images stay deleted; an open or recently closed issue keeps them. A word report closed more than 30 days ago keeps its images and gets no comment.
- [x] [Story 3] Implement them in `server/src/retention.ts`, called from the `scheduled` handler after the issue retry.
- [x] [Story 3] Failing tests in `server/test/limits.test.ts`: the 21st report from one install in a UTC day gets 429, opens no issue and stores nothing; the phone keeps it waiting (not failed) and `DeliveryQueueTests` sends it again the next day. Uses `limits.ts` from `007-telemetry-logging`.
- [x] [Story 3] Use `limits.ts` in `reports.ts` before storing; `DeliveryQueueTests`: a 429 keeps the report waiting and sends no more reports until the next UTC day.
- [x] [Story 3] Failing tests in `server/test/cron.test.ts`, then `issue.ts`/`cron.ts`: a per-report GitHub refusal of the issue create (400, 413, 422 or 451, e.g. 422 body too long) records `issueError` in the report's metadata, logs one `report_rejected` line (id and status only) and is not retried; 404 and 410 (our own config) stay retryable. The phone still shows the report as sent: the owner finds rejected reports by that log line or the stored `issueError` metadata. So it no longer fills the 20-report retry batch (GitHub issue #22).

- [x] [Story 3] (GitHub issue #17, review round 1) Failing tests in `server/test/scan.test.ts`, then `reportStore.ts`/`reports.ts`/`issue.ts`/`cron.ts`/`retention.ts`: a stored report gets a `pending/<id>` marker (written before `report.json`) that `openIssue` deletes once the issue exists, the report is gone or GitHub refused it for good; the retry lists only `pending/` (one listing, the 20 oldest settled markers), so a new report's issue opens on the next run whatever the bucket's size or its key; reports stored before markers are marked by a one-time walk (`cursors/backfill.json`, 5 listing pages and 20 markers a run, then at rest for good). The retention sweep still walks the whole bucket by a cursor kept in R2 (`cursors/retention.json`; 2 listing pages, 20 reports, then an hour's pause), reads each candidate's issue by number, skips and logs (`retention_skipped`, id and status) an issue that fails 3 runs in a row, and starts over, logging `cursor_unreadable`, when its cursor file can't be read. Tests: a late report in a 10,200-object bucket, a marker-less old report, a cursor past the end, a crash before `commit`, the walk wrapping around, an unreadable cursor, a stuck issue. Worst case a run: 80 + 40 GitHub calls (20 issues opened at 4, 20 issues read and commented at 2), about 230 bucket operations; the per-run counts are constants at the top of `cron.ts` and `retention.ts`.
- [x] [Story 3] (GitHub issue #17, review round 2) Failing tests in `server/test/scan.test.ts` and `cron.test.ts`, then `reportStore.ts`/`retention.ts`/`cron.ts`/`issue.ts`/`runCaps.ts`: retention keeps a failure count per issue of the batch (`scan.fail`, kept by `scan.hold`; ids outside the batch are dropped), so one, two or three stuck issues are each skipped after 3 runs and the sweep moves on, with the rest of the batch processed in the same run; the cursor's `pauseMs === 0` branch is gone; each cron step (backfill, retry, retention) runs even if another throws, logging `cron_step_failed` (step and message only); an unreadable `report.json` is recorded as `issueError: unreadable`, its marker deleted and `report_unreadable` logged; a marker with no readable `receivedAt` is retried as the oldest; every per-run cap is exported from `server/src/runCaps.ts`. Worst case a run: 120 GitHub calls (20 issues opened at 4, 20 issues read and commented at 2) and about 230 R2 operations (backfill about 27, retry about 101, retention about 104).
- [x] [Story 3] (owner, 2026-10-17: shortening dropped) Removed the shortening of long issue bodies (`buildBody` cutting, `fullReportLine`, `cut`, their tests, the exported `BODY_LIMIT`). Instead `server/src/reportLimits.ts` rejects a report over its limits at `POST /v1/reports` with `{"error": "<reason>"}` (413 over a limit, 400 for a wrong type): description, expected and word note at most 2,000 characters (grapheme clusters, as Swift `String.count`; also 6,000 UTF-16 units), at most 20 telemetry lines of 300 units, and ceilings on screen, appVersion, createdAt and the word fields. `server/test/reportLimits.test.ts` holds the limits and that the largest valid report's issue body (every field full, `@` and `|` doubling when escaped, passages from none to 20,000) stays under 65,536 characters; the passages are bounded by the existing switch to a link past 60,000.
- [x] [Story 3] Failing test in `server/test/subrequests.test.ts`, then `runCaps.ts`: the free plan allows 50 subrequests an invocation to the outside (GitHub) and 1,000 to Cloudflare's own services (R2, Durable Objects), counted separately; the test counts them separately. Caps: 6 issues a retry run (up to 5 GitHub calls, 6 bucket operations each), retention 6 issues (2 GitHub calls, 3 bucket operations each), backfill 100 markers. Worst case a run is 42 external (8 under) and 145 to 165 internal; the test drives that run through the fakes. A `POST /v1/reports` that opens its own issue is 4 external (one search page) and a few internal (the test holds it under 900); `POST /v1/telemetry` with 100 entries is 201 internal, none external.
- [x] [Story 3] Failing tests in `server/test/cron.test.ts`, then `cron.ts`/`reportStore.ts`: a failed try counts on the report's `pending/` marker (`failures`); after `MAX_FAILED_RUNS` (3) in a row it is tried behind every report that has failed less, so eight broken reports cannot take every run's slots from newer ones. The marker listing follows its cursor (up to 5 pages), since R2 may return fewer objects than asked when metadata is included.
- [x] [Story 3] `retention.ts`: the close time and the image removal are one metadata rewrite (test counts the puts).
- [x] [Story 3] Failing tests in `FeedbackStoreTests`, then `FeedbackReport.limited()` (on add and edit, and in the upload; an old over-long report is kept whole, shown over-limit with a note): description, expected and word note cut at 2,000 Characters, telemetry at its newest 20 lines. App: `LimitedTextField` (counter from 1,800 read by VoiceOver, typing stops at 2,000) in the report form, the report editor and the word report note. Simulator: `DeliveryFlowsUITests.test04` types past the limit and sees the counter and the stop.
- [x] [Story 3] `cron.ts`: `cron_step_failed` logs the step and the error's name only, never its message, which could carry report content.

*Clean-up*

- [ ] ⚑ Owner, once: Worker secret `OWNER_KEY` = `openssl rand -hex 32`, kept in the password manager and exported as `LITERACY_OWNER_KEY` on the Mac. Add the step to `007-telemetry-logging/plan.md` "Server setup".
- [ ] When the delivery checks below pass: set Stories 1 and 3 here and `008-recognition-quality` Story 3; remove `tools/pull_feedback.sh`, the wired-pull behaviour in Story 3, `applyPulledManifest`, `pulled.json` handling and every reference (CLAUDE.md, the phone note, `008-recognition-quality` tasks, code comments).
- [ ] [P] Update the backtest check in `008-recognition-quality/tasks.md` to fetch from the server instead of `tools/pull_feedback.sh`.

*Delivery checks still to automate* (Stories 1 and 3)

- [x] Unit: `FeedbackStoreTests`/`DeliveryQueueTests` → a confirmed report keeps kind, description and date and loses images, passages and telemetry; a failed send changes nothing; unsent reports survive `maintain`; an old `pulled` report reads as sent; editing a waiting report re-enqueues it.
- [x] Server (Miniflare, stand-in GitHub): post a bug with both images → one issue: title, labels, body with telemetry, inline image links that serve the PNGs, passages collapsed, marker.
- [x] Server (Miniflare): post the same report twice; then a report whose first issue call succeeds but whose number is not saved, and run the cron → one issue each. Run 20 times for the no-duplicates target.
- [x] Server (Miniflare): stand-in GitHub down for the first call; run the cron → the phone got 200 at once; the issue appears on the cron run.
- [ ] Simulator: `-uitest-server offline`; file a bug from a drawn capture; force-quit; relaunch with `-uitest-server recording` → one upload with both images within 1 minute; the list shows Waiting, then Sent; no report images left in the container. Run 20 times for the none-lost target.

*Server follow-ups* (#25, #26)

- [x] [Story 3] Failing tests, then `owner.ts`/`reportStore.ts`: `GET /v1/word-reports` follows the bucket listing past 10,000 objects (to `OWNER_LIST_PAGES`, under the 1,000 internal limit) and returns `truncated` when it stops there or more than 1000 match (#25).
- [x] [Story 1] Failing tests, then `issue.ts`: the search for an existing issue reads oldest-created first, up to `ISSUE_SEARCH_PAGES` pages; if it ends before the last page nothing is opened (#26). `RETRY_PER_RUN` is 6 to stay under 50.
