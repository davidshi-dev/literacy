# Tasks

Filing, listing, telemetry and the wired pull are done.

- [ ] T001 ⚑ Time filing a report (R3, SC-001)
- [ ] T002 The sent state and delivery: T014–T031 below.
- [x] T003 Failing tests in `FeedbackStoreTests`: a report saves an original and a translated view
  and passages, both images are deleted with the report and when pulled, an old report without them
  still decodes (FR-005, FR-014).
- [x] T004 `CapturedPassage`/`CapturedWord` (Codable), `FeedbackReport.passages` and
  `hasTranslatedView`, `FeedbackStore.add(_:attachment:translatedView:)` and
  `translatedView(for:)`, until T003 passes.
- [x] T005 Failing tests in `CaptureSessionTests`: `reportContent()` lists every passage with
  translation, kept or rejection reason, words with readings and definitions for kept ones, and the
  original as PNG (FR-014); then implement it.
- [x] T006 `WordReporter.file` also saves passages and the translated view (FR-005): failing test in
  `WordReporterTests`, then implement.
- [x] T007 App: `ReportButton` takes the `CaptureSession`; no attach toggle; the form lists the three
  attachments; no capture → no images or text. `ReportsListView` shows both images. The word sheet
  files with the same content; `TranslatedScreenView` snapshots the translated view when a passage
  is tapped.
- [ ] T009 Sim checks R5–R7 in quickstart.md; record each result there. Never mark one passed
  without running it.

**Speed** (FR-015, SC-008)

- [x] T010 FR-015, SC-008: `ReportButton.snapshot()` and `Crop.png(image)` stop encoding PNGs on the main thread: keep the rendered image (or the `CGImage`) at the tap, open the form or word sheet, and encode in a detached task when saving; `TranslatedScreenView` does the same for the passage tap. Test the encode is not on the main actor and that the saved PNG still equals the view at the tap.
- [x] T011 FR-015: telemetry snapshot for a report is read through 007-telemetry-logging FR-023, off the UI thread.
- [x] T012 Removed with FR-016 (no backup exclusion or age cap; delivery replaces retention).
- [ ] T013 Sim check R8 in `quickstart.md`; record results.

**Delivery and issues** (US3: FR-006, FR-008–FR-013, FR-017, FR-018, SC-003–SC-006, SC-010; and
008-recognition-quality FR-036, FR-037, SC-019). Needs 007-telemetry-logging T007–T017 (queue,
transport, server skeleton). LiteracyKit code test-first.

*On the phone*

- [ ] T014 [US3] Failing tests in `FeedbackStoreTests`: `markSent(ids)` deletes `<id>.png` and `<id>-translated.png`, clears `passages` and `telemetry`, sets `sent`, keeps `kind`, `description`, `createdAt`; `applyPulledManifest` does the same through `markSent`; a stored report with `"pulled": true` decodes with `sent == true`; `unsent()` lists reports with `sent == false`, oldest first (FR-011, FR-012, R4).
- [ ] T015 [US3] Implement T014 in `Packages/LiteracyKit/Sources/LiteracyKit/Feedback/FeedbackStore.swift` (`pulled` renamed `sent`, decoding the old key; `telemetry` becomes `var`).
- [ ] T016 [US3] Failing tests in `DeliveryQueueTests`: `pending()` also yields one item per unsent report, after telemetry; its body is `multipart/form-data` with parts `report` (the JSON as stored), `original` and `translated` (only when present); `confirm` calls `markSent`; `requeue(report id)` cancels an in-flight upload for it (fake transport records the cancel) and returns the new version on the next `pending()` (FR-006, FR-008, R1).
- [ ] T017 [US3] Implement T016: `DeliveryQueue` takes the `FeedbackStore`; `DeliveryItem` gains the report kind; `Delivery/Multipart.swift` builds the body; `BackgroundTransport` posts reports to `/v1/reports` and implements `cancel(id)`.
- [ ] T018 [P] [US3] App: `ReportsListView` shows "Waiting" or "Sent" (replacing "Pulled"); `ReportButton`'s note reads "These are always included and may show private content. They stay on this iPhone until the report is sent, then they're deleted."; saving or editing a report calls `DeliveryQueue.requeue` and `flush()` off the main actor; editing is offered only while waiting (FR-006).

*On the server*

- [ ] T019 [US3] Failing tests in `server/test/reports.test.ts` (stand-in GitHub via `fetchMock`): a multipart post stores `reports/<id>/report.json`, `original.png`, `translated.png` with metadata `installID`, `receivedAt`, a 128-bit hex `token`, and replies 200 before GitHub is called; posting the same id again replies 200 and stores nothing; a body without a `report` part → 400 (FR-018, FR-022).
- [ ] T020 [US3] Implement T019 in `server/src/reports.ts`, opening the issue in `ctx.waitUntil`.
- [ ] T021 [US3] Failing tests in `server/test/issue.test.ts`: title `Bug: ` / `Feature: ` / `Word: ` + the description's first line (≤ 80 characters); labels the kind and `from-app`; body holds the description, expected result, screen, app version, filed date, the telemetry snapshot as a list, both images as `![…](<origin>/v1/files/<id>/<token>/original.png)` and `…/translated.png` when present, the passages in a collapsed `<details>` or a link to `…/passages.json` past 60,000 characters, and `<!-- report:<id> -->`; the issue number is saved to the report's metadata (FR-009, FR-010, FR-017).
- [ ] T022 [US3] Implement T021 in `server/src/issue.ts`, using the `GITHUB_TOKEN` secret against `davidshi96/literacy` (`GITHUB_REPO` var in `wrangler.toml`).
- [ ] T023 [US3] Failing tests, then `server/src/files.ts`: `GET /v1/files/<id>/<token>/<name>` serves `original.png`, `translated.png` or `passages.json` from R2 only when the token matches (404 otherwise, same response for a wrong id or token); no install key needed, since GitHub's image proxy fetches it (FR-017, R3).
- [ ] T024 [US3] Failing tests, then the retry: a `scheduled` handler (cron `*/5 * * * *` in `wrangler.toml`) finds reports stored more than 2 minutes ago without an issue number and opens them; before creating, it lists issues labelled `from-app` updated since `receivedAt` and adopts one whose body has the marker; tests: GitHub down on the first call → the cron run opens it; a first call that created the issue but whose number was never saved → the cron adopts it, no second issue (FR-018, SC-006, R2).
- [ ] T025 [US3] Failing tests, then `server/src/owner.ts`: `GET /v1/word-reports?since=<ISO date>` lists word report ids and dates; `GET /v1/word-reports/<id>` returns the stored report as multipart; both need `Authorization: Bearer <OWNER_KEY>`; an install key, a wrong key or none → 401 (008-recognition-quality FR-037, R5).
- [ ] T026 [US3] `BacktestTests.runsEveryPulledReport`: before the run, with `LITERACY_API_URL` and `LITERACY_OWNER_KEY` in the environment, download the word reports not yet in `backlog/inbox/` as `<id>.json` and `<id>.png`; without them or offline, replay what is there and print why; test the download step with a `URLProtocol` stub (008-recognition-quality FR-036, SC-019). The test is enabled when the inbox has cases or the variables are set.

*Checks and clean-up*

- [ ] T027 [US3] Sim flow for R13 with `-uitest-server recording` / `offline` (007-telemetry-logging T021): offline, file a bug from a drawn capture, force-quit, relaunch, online; one upload with both images; the list shows Waiting then Sent; no report images left in the container (FR-008, FR-013, SC-004, SC-005).
- [ ] T028 ⚑ Owner, once: Worker secret `OWNER_KEY` = `openssl rand -hex 32`, kept in the password manager and exported as `LITERACY_OWNER_KEY` on the Mac. Add the step to 007-telemetry-logging `quickstart.md` "Server setup".
- [ ] T029 Run R9–R13 and record results; after deploy, R14 (advisory, needs the phone). Never mark a check passed without running it.
- [ ] T030 When R13 and R14 pass: set FR-006, FR-008–FR-012, FR-017, FR-018 and their SCs, and 008-recognition-quality FR-036, FR-037, SC-019 to Met or Built; remove `tools/pull_feedback.sh`, FR-007, `applyPulledManifest`, `pulled.json` handling and every reference (CLAUDE.md, quickstart R2, 008 quickstart D15, code comments).
- [ ] T031 [P] Update 008-recognition-quality `quickstart.md` D15 to fetch from the server instead of `tools/pull_feedback.sh`, and its T062 to point at T025–T026.

